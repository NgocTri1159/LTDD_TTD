import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/game_mode_model.dart';
import '../../models/question_model.dart';
import '../../services/backend_service.dart';
import '../../services/exam_service.dart';
import '../../services/live_directory_service.dart';
import '../../widgets/chat/room_chat_sheet.dart';
import '../../widgets/live/live_quiz_panel.dart';

class _RemoteParticipant {
  final String peerId;
  String name;
  bool micOn;
  bool camOn;
  RTCPeerConnection? pc;
  final RTCVideoRenderer renderer = RTCVideoRenderer();
  final List<RTCIceCandidate> pendingIce = [];
  bool hasRemoteDescription = false;
  bool rendererReady = false;

  _RemoteParticipant({
    required this.peerId,
    required this.name,
    this.micOn = true,
    this.camOn = true,
  });

  Future<void> initRenderer() async {
    if (rendererReady) return;
    await renderer.initialize();
    rendererReady = true;
  }

  Future<void> dispose() async {
    try {
      await pc?.close();
    } catch (_) {}
    if (rendererReady) {
      try {
        await renderer.dispose();
      } catch (_) {}
      rendererReady = false;
    }
  }
}

/// Phòng gọi video & học nhóm kiểu Google Meet.
/// Sử dụng `flutter_webrtc` + Google STUN + Supabase Realtime Broadcast làm signaling
/// (không cần tạo thêm bảng hay cấu hình API key trả phí).
class LiveMeetRoomScreen extends StatefulWidget {
  final String roomCode;
  final String? roomTitle;
  final bool isPrivate;
  final String roomPassword;
  final bool initialMicOn;
  final bool initialCamOn;
  final bool isHost;

  const LiveMeetRoomScreen({
    super.key,
    required this.roomCode,
    this.roomTitle,
    this.isPrivate = false,
    this.roomPassword = '',
    this.initialMicOn = true,
    this.initialCamOn = true,
    this.isHost = false,
  });

  @override
  State<LiveMeetRoomScreen> createState() => _LiveMeetRoomScreenState();
}

class _LiveMeetRoomScreenState extends State<LiveMeetRoomScreen> {
  // Mặc định chỉ dùng STUN; được thay bằng danh sách có TURN nếu lấy được
  Map<String, dynamic> _rtcConfig = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
  };

  final SupabaseClient _supabase = Supabase.instance.client;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  RealtimeChannel? _signalChannel;
  final LiveDirectoryService _directory = LiveDirectoryService.instance;
  Timer? _heartbeatTimer;
  final List<StreamSubscription<void>> _directorySubs = [];

  MediaStream? _localStream;
  MediaStream? _screenStream;
  final Map<String, _RemoteParticipant> _peers = {};
  final Map<String, Future<_RemoteParticipant>> _pendingPeers = {};
  final Map<String, Timer> _peerLeaveTimers = {};

  // Những người đã báo rời phòng: bỏ qua Presence cũ còn sót của họ
  final Set<String> _departedPeers = {};
  bool _hasLeft = false;
  Future<void>? _leaving;

  bool _isInitializing = true;
  bool _isDisposed = false;
  bool _micOn = true;
  bool _camOn = true;
  bool _isHost = false;
  bool _hasSeenOtherHost = false;
  bool _hasTransferredHost = false;
  bool _isSharingScreen = false;
  String? _mediaWarning;

  late final String _myPeerId;
  late final String _myName;

  // Trạng thái chơi Quiz đồng bộ ngay trong phòng Live
  bool _quizVisible = false;
  bool _quizLoading = false;
  String? _quizExamId;
  String _quizExamTitle = '';
  GameModeType _quizModeType = GameModeType.chopNhoang;
  List<QuestionModel> _quizQuestions = [];
  int _quizCurrentIndex = 0;
  String? _quizSelectedAnswerId;
  int _quizMyScore = 0;
  int _quizMyCorrect = 0;
  int _quizMyAnswered = 0;
  int _quizMyLives = 3;
  bool _quizEliminated = false;
  bool _quizTimedOut = false;
  int? _quizRemainingSeconds;
  Timer? _quizTimer;
  int _quizRound = 0;
  bool _quizFinished = false;
  final Map<String, LiveQuizScoreEntry> _quizScores = {};

  @override
  void initState() {
    super.initState();
    _micOn = widget.initialMicOn;
    _camOn = widget.initialCamOn;
    _isHost = widget.isHost;

    final user = FirebaseAuth.instance.currentUser;
    _myPeerId =
        '${user?.uid ?? 'guest'}_${DateTime.now().millisecondsSinceEpoch % 100000}';
    _myName = (user?.displayName != null && user!.displayName!.trim().isNotEmpty)
        ? user.displayName!.trim()
        : ((user?.email ?? 'Người dùng').split('@').first);

    _initRoom();
  }

  void _transferHostIfNeeded() {
    if (!_isHost || _hasTransferredHost) return;
    _hasTransferredHost = true;

    if (_peers.isEmpty) {
      // Không còn ai trong phòng: untrack sẽ tự xóa phòng khỏi danh sách Live
      return;
    }

    final peerIds = _peers.keys.toList();
    final newHostId = peerIds[Random().nextInt(peerIds.length)];
    final newHostName = _peers[newHostId]?.name ?? 'Thành viên';

    _sendSignal('host_transfer', {
      'peerId': _myPeerId,
      'fromHost': true,
      'newHostId': newHostId,
      'newHostName': newHostName,
    });
  }

  /// Báo cho cả phòng biết mình rời đi. Tin nhắn được gửi ngay, trước khi
  /// gỡ Presence hoặc đóng kênh. Gọi nhiều lần vẫn chỉ chạy một lần.
  Future<void> _leaveRoom() => _leaving ??= _performLeave();

  Future<void> _performLeave() async {
    _hasLeft = true;
    _isDisposed = true;
    _quizTimer?.cancel();
    _transferHostIfNeeded();
    final channel = _signalChannel;
    final leaveSent = channel?.sendBroadcastMessage(
      event: 'signal',
      payload: {'signal': 'leave', 'peerId': _myPeerId},
    );
    _stopAnnouncing();
    try {
      await leaveSent;
      await channel?.untrack();
    } catch (e) {
      debugPrint('LIVE LEAVE ERROR: $e');
    }
  }

  @override
  void dispose() {
    // Trường hợp thoát bằng nút back: gửi tin rời phòng rồi mới đóng kênh
    final channel = _signalChannel;
    final leaving = _leaveRoom();
    if (channel != null) {
      unawaited(leaving.whenComplete(() => _supabase.removeChannel(channel)));
    }
    _signalChannel = null;
    _isDisposed = true;
    _quizTimer?.cancel();
    for (final t in _peerLeaveTimers.values) {
      t.cancel();
    }
    _peerLeaveTimers.clear();
    for (final p in _peers.values) {
      unawaited(p.dispose());
    }
    _peers.clear();
    _screenStream?.getTracks().forEach((t) => t.stop());
    _screenStream?.dispose();
    _localStream?.getTracks().forEach((t) => t.stop());
    _localStream?.dispose();
    _localRenderer.dispose();
    super.dispose();
  }

  Future<void> _initRoom() async {
    try {
      await _localRenderer.initialize();
      await _acquireLocalMedia();
    } catch (e) {
      _mediaWarning = 'Không thể mở camera/micro: $e';
    }

    await _loadIceServers();
    if (_isDisposed) return; // đã rời phòng trong lúc chờ

    _subscribeSignaling();
    _announcePresenceInDirectory();

    if (mounted) {
      setState(() => _isInitializing = false);
    }
  }

  Future<void> _loadIceServers() async {
    try {
      // Giới hạn thời gian chờ để server đang ngủ không chặn việc vào phòng
      final response = await BackendService.get('/api/live/ice-servers')
          .timeout(const Duration(seconds: 8));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final servers = data['iceServers'];
      if (data['success'] == true && servers is List && servers.isNotEmpty) {
        _rtcConfig = {'iceServers': servers};
      } else {
        debugPrint('LIVE TURN UNAVAILABLE: ${data['message']}');
      }
    } catch (e) {
      debugPrint('LIVE TURN ERROR: $e');
    }
  }

  void _announcePresenceInDirectory() {
    if (_isDisposed) return;
    _directory.connect();
    _directorySubs
      ..add(_directory.ready.listen((_) => _sendRoomPing()))
      ..add(_directory.discovers.listen((_) => _sendRoomPing()));
    _sendRoomPing();
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _sendRoomPing(),
    );
  }

  void _sendRoomPing() {
    if (_isDisposed) return;
    _directory.sendPing({
      'peerId': _myPeerId,
      'roomCode': widget.roomCode.trim(),
      'roomTitle': widget.roomTitle ?? 'Phòng #${widget.roomCode}',
      'isPrivate': widget.isPrivate,
      'name': _myName,
    });
  }

  void _stopAnnouncing() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    for (final sub in _directorySubs) {
      unawaited(sub.cancel());
    }
    _directorySubs.clear();
    _directory.sendLeave(_myPeerId);
  }

  void _showParticipantsSheet() {
    final participants = <Map<String, dynamic>>[
      {
        'name': '$_myName (Bạn)',
        'micOn': _micOn,
        'camOn': _camOn || _isSharingScreen,
        'isMe': true,
      },
      ..._peers.values.map(
        (p) => {
          'name': p.name,
          'micOn': p.micOn,
          'camOn': p.camOn,
          'isMe': false,
        },
      ),
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF202124),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Người trong phòng (${participants.length})',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              ...participants.map(
                (p) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: const Color(0xFF565CEB),
                        child: Text(
                          p['name'].toString().isNotEmpty
                              ? p['name'].toString()[0].toUpperCase()
                              : 'U',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          p['name'].toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      Icon(
                        p['micOn'] == true
                            ? Icons.mic_rounded
                            : Icons.mic_off_rounded,
                        size: 18,
                        color: p['micOn'] == true
                            ? Colors.white70
                            : const Color(0xFFEF4444),
                      ),
                      const SizedBox(width: 10),
                      Icon(
                        p['camOn'] == true
                            ? Icons.videocam_rounded
                            : Icons.videocam_off_rounded,
                        size: 18,
                        color: p['camOn'] == true
                            ? Colors.white70
                            : const Color(0xFFEF4444),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _acquireLocalMedia() async {
    final constraints = <String, dynamic>{
      'audio': true,
      'video': {
        'facingMode': 'user',
        'width': {'ideal': 640},
        'height': {'ideal': 480},
      },
    };

    try {
      _localStream = await navigator.mediaDevices.getUserMedia(constraints);
    } catch (_) {
      // Fallback: thử chỉ mở micro nếu máy không có camera
      try {
        _localStream = await navigator.mediaDevices.getUserMedia({
          'audio': true,
          'video': false,
        });
        _camOn = false;
        _mediaWarning = 'Không tìm thấy camera, đang vào phòng bằng Micro.';
      } catch (_) {
        _micOn = false;
        _camOn = false;
        _mediaWarning = 'Chưa cấp quyền Camera/Micro — bạn đang ở chế độ xem.';
      }
    }

    if (_localStream != null) {
      for (final t in _localStream!.getAudioTracks()) {
        t.enabled = _micOn;
      }
      for (final t in _localStream!.getVideoTracks()) {
        t.enabled = _camOn;
      }
      _localRenderer.srcObject = _localStream;
    }
  }

  Map<String, dynamic> _buildPresencePayload() {
    final payload = <String, dynamic>{
      'peerId': _myPeerId,
      'name': _myName,
      'micOn': _micOn,
      'camOn': _camOn,
      'isHost': _isHost,
    };

    if (_isHost && _quizExamId != null && _quizExamId!.isNotEmpty) {
      payload['activeQuiz'] = {
        'examId': _quizExamId,
        'examTitle': _quizExamTitle,
        'modeCode': GameModeConfig.fromType(_quizModeType).code,
        'round': _quizRound,
      };
    }

    // Điểm quiz không đưa vào Presence: Supabase giới hạn số lần track()
    // và sẽ đóng kênh nếu vượt. Điểm chỉ gửi qua broadcast.

    return payload;
  }

  void _trackPresence() {
    if (_isDisposed) return;
    final channel = _signalChannel;
    if (channel == null) return;
    unawaited(channel.track(_buildPresencePayload()));
  }

  void _subscribeSignaling() {
    final cleanCode = widget.roomCode.trim();
    _signalChannel = _supabase
        .channel(
          'live_meet:$cleanCode',
          opts: const RealtimeChannelConfig(self: false),
        )
        .onPresenceSync((_) {
          unawaited(_syncPeersFromPresence());
        })
        .onBroadcast(
          event: 'signal',
          callback: (payload) {
            final map = Map<String, dynamic>.from(payload);
            final unwrapped =
                (map['signal'] == null && map['payload'] is Map)
                    ? Map<String, dynamic>.from(map['payload'] as Map)
                    : map;
            unawaited(_handleSignal(unwrapped));
          },
        )
        .subscribe((status, _) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await _signalChannel?.track(_buildPresencePayload());
        _sendSignal('join', {
          'peerId': _myPeerId,
          'name': _myName,
          'micOn': _micOn,
          'camOn': _camOn,
        });
      }
    });
  }

  /// Đồng bộ ngay danh sách người trong phòng từ Supabase Presence
  /// để cả 2 bên luôn thấy nhau ngay lập tức kể cả khi WebRTC đang kết nối.
  Future<void> _syncPeersFromPresence() async {
    final channel = _signalChannel;
    if (channel == null || !mounted) return;

    final states = channel.presenceState();
    final activeIds = <String>{};

    for (final state in states) {
      for (final p in state.presences) {
        final data = p.payload;
        final peerId = (data['peerId'] ?? '').toString().trim();
        if (peerId.isEmpty ||
            peerId == _myPeerId ||
            _departedPeers.contains(peerId)) {
          continue;
        }

        activeIds.add(peerId);
        // Hủy timer xóa nếu peer vừa cập nhật lại Presence (tránh rớt người khi track() thay đổi)
        _peerLeaveTimers.remove(peerId)?.cancel();
        final name = (data['name'] ?? 'Thành viên').toString();
        final micOn = data['micOn'] != false;
        final camOn = data['camOn'] != false;

        final known = _peers[peerId];
        final isNew = known == null;
        // Presence chỉ giữ trạng thái mic/cam lúc vào phòng, không ghi đè giá trị mới
        final peer = await _getOrCreatePeer(
          peerId,
          name: name,
          micOn: known?.micOn ?? micOn,
          camOn: known?.camOn ?? camOn,
        );
        if (_departedPeers.contains(peerId)) continue;

        // Để tránh cả 2 bên cùng gửi offer (glare), chỉ peer có peerId lớn hơn chủ động gọi.
        if (isNew && _myPeerId.compareTo(peerId) > 0) {
          try {
            await _createAndSendOffer(peer);
          } catch (e) {
            debugPrint('LIVE OFFER ERROR: $e');
          }
        }

        // Nếu chủ phòng đang mở Quiz, tự đồng bộ cho thành viên vừa vào phòng
        if (isNew && _isHost && _quizExamId != null) {
          _sendQuizStartSignal(targetId: peerId);
        }

        // Thành viên tự đọc trạng thái Quiz trực tiếp từ Presence của chủ phòng
        // (đảm bảo 100% không bao giờ bị hụt broadcast)
        if (!_isHost && data['activeQuiz'] is Map) {
          final aq = Map<String, dynamic>.from(data['activeQuiz'] as Map);
          final examId = (aq['examId'] ?? '').toString().trim();
          final examTitle = (aq['examTitle'] ?? 'Quiz phòng Live').toString();
          final modeCode = (aq['modeCode'] ?? 'chop_nhoang').toString();
          final parsedMode = GameModeConfig.parseType(modeCode);
          final round = (aq['round'] as num?)?.toInt() ?? 0;

          if (examId.isNotEmpty) {
            if (examId != _quizExamId || parsedMode != _quizModeType) {
              _quizRound = round;
              unawaited(
                _startQuizLocal(
                  examId: examId,
                  examTitle: examTitle,
                  modeType: parsedMode,
                ),
              );
            } else if (round > _quizRound) {
              _quizRound = round;
              _resetQuizLocal();
            }
          }
        }
      }
    }

    // Kiểm tra phòng còn chủ phòng nào đang online không (dự phòng khi chủ phòng rời/đóng tab)
    final anyRemoteHost = states.any(
      (s) => s.presences.any((p) {
        final pid = (p.payload['peerId'] ?? '').toString().trim();
        return pid.isNotEmpty && pid != _myPeerId && p.payload['isHost'] == true;
      }),
    );
    if (anyRemoteHost) {
      _hasSeenOtherHost = true;
    }
    if (!_isHost && !anyRemoteHost && (_hasSeenOtherHost || activeIds.isNotEmpty)) {
      final sortedAll = <String>{_myPeerId, ...activeIds}.toList()..sort();
      if (sortedAll.first == _myPeerId) {
        _isHost = true;
        _trackPresence();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Chủ phòng đã rời đi — bạn hiện là chủ phòng Live!'),
              backgroundColor: Color(0xFF565CEB),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }

    // Không xóa peer ngay lập tức khi Presence chập chờn lúc peer gọi track()
    // (đợi 4 giây; nếu peer quay lại sẽ tự hủy timer để không mất kết nối WebRTC)
    final missingIds =
        _peers.keys.where((id) => !activeIds.contains(id)).toList();
    for (final id in missingIds) {
      if (_peerLeaveTimers.containsKey(id)) continue;
      _peerLeaveTimers[id] = Timer(const Duration(seconds: 4), () async {
        _peerLeaveTimers.remove(id);
        final currentStates = _signalChannel?.presenceState() ?? const [];
        final stillPresent = currentStates.any(
          (s) => s.presences.any(
            (p) => (p.payload['peerId'] ?? '').toString().trim() == id,
          ),
        );
        if (stillPresent || !mounted) return;
        await _removePeer(id);
      });
    }

    if (mounted) setState(() {});
  }

  /// Cập nhật giao diện trước, giải phóng kết nối sau để khung video mất ngay.
  Future<void> _removePeer(String peerId) async {
    _peerLeaveTimers.remove(peerId)?.cancel();
    final removed = _peers.remove(peerId);
    _quizScores.remove(peerId);
    if (mounted) setState(() {});
    await removed?.dispose();
  }

  void _sendSignal(String type, Map<String, dynamic> data) {
    _signalChannel?.sendBroadcastMessage(
      event: 'signal',
      // Không dùng khoá 'type' hay 'event': thư viện Realtime ghi đè hai khoá này
      payload: {'signal': type, ...data},
    );
  }

  Future<void> _handleSignal(Map<String, dynamic> msg) async {
    final fromId = (msg['peerId'] ?? '').toString();
    if (fromId.isEmpty ||
        fromId == _myPeerId ||
        _departedPeers.contains(fromId)) {
      return;
    }

    final targetId = msg['targetId']?.toString();
    if (targetId != null && targetId.isNotEmpty && targetId != _myPeerId) {
      return;
    }

    final type = (msg['signal'] ?? '').toString();
    if (type != 'leave') {
      _peerLeaveTimers.remove(fromId)?.cancel();
    }

    switch (type) {
      case 'join':
        final isNewJoin = !_peers.containsKey(fromId);
        final peer = await _getOrCreatePeer(
          fromId,
          name: (msg['name'] ?? 'Thành viên').toString(),
          micOn: msg['micOn'] != false,
          camOn: msg['camOn'] != false,
        );
        if (isNewJoin && _myPeerId.compareTo(fromId) > 0) {
          try {
            await _createAndSendOffer(peer);
          } catch (e) {
            debugPrint('LIVE JOIN OFFER ERROR: $e');
          }
        }
        if (_isHost && _quizExamId != null) {
          _sendQuizStartSignal(targetId: fromId);
        }
        // Gửi trạng thái hiện tại cho người mới vào
        _sendSignal('media_state', {
          'peerId': _myPeerId,
          'targetId': fromId,
          'micOn': _micOn,
          'camOn': _camOn,
        });
        break;

      case 'quiz_sync':
        if (msg['examId'] == _quizExamId && _quizQuestions.isNotEmpty) {
          _broadcastQuizProgress(targetId: fromId);
        }
        break;

      case 'offer':
        try {
          final peer = await _getOrCreatePeer(
            fromId,
            name: (msg['name'] ?? 'Thành viên').toString(),
            micOn: msg['micOn'] != false,
            camOn: msg['camOn'] != false,
          );
          final pc = peer.pc;
          if (pc == null) return;
          final sdp = RTCSessionDescription(
            msg['sdp'].toString(),
            msg['sdpType'].toString(),
          );
          await pc.setRemoteDescription(sdp);
          peer.hasRemoteDescription = true;
          await _flushPendingIce(peer);
          final answer = await pc.createAnswer();
          await pc.setLocalDescription(answer);
          _sendSignal('answer', {
            'peerId': _myPeerId,
            'targetId': fromId,
            'name': _myName,
            'micOn': _micOn,
            'camOn': _camOn,
            'sdp': answer.sdp,
            'sdpType': answer.type,
          });
        } catch (e) {
          debugPrint('LIVE OFFER HANDLE ERROR: $e');
        }
        break;

      case 'answer':
        try {
          final peer = _peers[fromId];
          final pc = peer?.pc;
          if (peer == null || pc == null) return;
          peer.name = (msg['name'] ?? peer.name).toString();
          peer.micOn = msg['micOn'] != false;
          peer.camOn = msg['camOn'] != false;
          final sdp = RTCSessionDescription(
            msg['sdp'].toString(),
            msg['sdpType'].toString(),
          );
          await pc.setRemoteDescription(sdp);
          peer.hasRemoteDescription = true;
          await _flushPendingIce(peer);
          if (mounted) setState(() {});
        } catch (e) {
          debugPrint('LIVE ANSWER HANDLE ERROR: $e');
        }
        break;

      case 'ice':
        try {
          final candidate = RTCIceCandidate(
            msg['candidate']?.toString(),
            msg['sdpMid']?.toString(),
            (msg['sdpMLineIndex'] as num?)?.toInt(),
          );
          final peer = _peers[fromId];
          if (peer == null || peer.pc == null || !peer.hasRemoteDescription) {
            peer?.pendingIce.add(candidate);
            return;
          }
          await peer.pc!.addCandidate(candidate);
        } catch (e) {
          debugPrint('LIVE ICE HANDLE ERROR: $e');
        }
        break;

      case 'media_state':
        final peer = _peers[fromId];
        if (peer == null) return;
        if (mounted) {
          setState(() {
            peer.micOn = msg['micOn'] != false;
            peer.camOn = msg['camOn'] != false;
          });
        }
        break;

      case 'host_transfer':
        final newHostId = (msg['newHostId'] ?? '').toString().trim();
        final newHostName = (msg['newHostName'] ?? 'Thành viên').toString();
        if (newHostId.isEmpty) return;
        if (newHostId == _myPeerId && !_isHost) {
          if (mounted) {
            setState(() => _isHost = true);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Chủ phòng đã rời đi — bạn hiện là chủ phòng Live!',
                ),
                backgroundColor: Color(0xFF565CEB),
                behavior: SnackBarBehavior.floating,
              ),
            );
          } else {
            _isHost = true;
          }
          _trackPresence();
        } else if (newHostId != _myPeerId && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Chủ phòng đã rời đi — $newHostName hiện là chủ phòng Live.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        break;

      case 'leave':
        _departedPeers.add(fromId);
        await _removePeer(fromId);
        break;

      case 'quiz_start':
        if (msg['fromHost'] != true) return;
        final examId = (msg['examId'] ?? '').toString();
        final examTitle = (msg['examTitle'] ?? 'Quiz phòng Live').toString();
        final modeCode = (msg['modeCode'] ?? 'chop_nhoang').toString();
        final parsedMode = GameModeConfig.parseType(modeCode);
        final round = (msg['round'] as num?)?.toInt() ?? _quizRound;
        if (examId.isNotEmpty &&
            (msg['force'] == true ||
                examId != _quizExamId ||
                parsedMode != _quizModeType)) {
          _quizRound = round;
          await _startQuizLocal(
            examId: examId,
            examTitle: examTitle,
            modeType: parsedMode,
          );
        } else if (round > _quizRound) {
          _quizRound = round;
          _resetQuizLocal();
        }
        break;

      case 'quiz_replay':
        if (msg['fromHost'] != true) return;
        final round = (msg['round'] as num?)?.toInt();
        if (round != null) _quizRound = round;
        _resetQuizLocal();
        break;

      case 'quiz_progress':
        final scorePeerId = (msg['peerId'] ?? fromId).toString();
        if (scorePeerId.isEmpty) return;
        if (mounted) {
          setState(() {
            _quizScores[scorePeerId] = LiveQuizScoreEntry(
              peerId: scorePeerId,
              name: (msg['name'] ?? 'Thành viên').toString(),
              score: (msg['score'] as num?)?.toInt() ?? 0,
              correct: (msg['correct'] as num?)?.toInt() ?? 0,
              answered: (msg['answered'] as num?)?.toInt() ?? 0,
              total: (msg['total'] as num?)?.toInt() ?? _quizQuestions.length,
              lives: (msg['lives'] as num?)?.toInt() ?? 3,
              eliminated: msg['eliminated'] == true,
              finished: msg['finished'] == true,
            );
          });
        }
        break;
    }
  }

  void _sendQuizStartSignal({String? targetId, bool force = false}) {
    final examId = _quizExamId;
    if (examId == null) return;
    final mode = GameModeConfig.fromType(_quizModeType);
    _sendSignal('quiz_start', {
      'peerId': _myPeerId,
      if (targetId != null && targetId.isNotEmpty) 'targetId': targetId,
      'fromHost': true,
      'force': force,
      'examId': examId,
      'examTitle': _quizExamTitle,
      'modeCode': mode.code,
      'round': _quizRound,
    });
  }

  Future<void> _openQuizPicker() async {
    if (!_isHost) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chỉ chủ phòng Live mới có quyền chọn đề & chế độ chơi.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final selection = await LiveQuizPickerSheet.show(
      context,
      initialMode: _quizModeType,
    );
    if (selection == null) return;

    await _startQuizLocal(
      examId: selection.exam.id,
      examTitle: selection.exam.tieuDe,
      modeType: selection.mode.type,
    );
    _quizRound += 1;
    _trackPresence();
    _sendQuizStartSignal(force: true);
  }

  void _startQuestionTimer() {
    _quizTimer?.cancel();
    final mode = GameModeConfig.fromType(_quizModeType);
    if (!mode.hasTimeLimit ||
        mode.defaultSecondsPerQuestion <= 0 ||
        _quizFinished ||
        _quizQuestions.isEmpty) {
      setState(() {
        _quizRemainingSeconds = null;
        _quizTimedOut = false;
      });
      return;
    }

    setState(() {
      _quizRemainingSeconds = mode.defaultSecondsPerQuestion;
      _quizTimedOut = false;
    });

    _quizTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted ||
          _quizFinished ||
          _quizSelectedAnswerId != null ||
          _quizTimedOut) {
        timer.cancel();
        return;
      }
      final current = _quizRemainingSeconds ?? 0;
      if (current <= 1) {
        timer.cancel();
        _handleQuestionTimeout();
      } else {
        setState(() => _quizRemainingSeconds = current - 1);
      }
    });
  }

  void _handleQuestionTimeout() {
    if (_quizSelectedAnswerId != null || _quizFinished) return;
    final isSurvival = _quizModeType == GameModeType.sinhTon;
    setState(() {
      _quizRemainingSeconds = 0;
      _quizTimedOut = true;
      _quizMyAnswered += 1;
      if (isSurvival) {
        _quizMyLives = (_quizMyLives - 1).clamp(0, 3);
        if (_quizMyLives == 0) {
          _quizEliminated = true;
        }
      }
      _updateMyScoreEntry(finished: false);
    });
    _broadcastQuizProgress();
  }

  void _updateMyScoreEntry({required bool finished}) {
    _quizScores[_myPeerId] = LiveQuizScoreEntry(
      peerId: _myPeerId,
      name: _myName,
      score: _quizMyScore,
      correct: _quizMyCorrect,
      answered: _quizMyAnswered,
      total: _quizQuestions.length,
      lives: _quizMyLives,
      eliminated: _quizEliminated,
      finished: finished,
    );
  }

  Future<void> _startQuizLocal({
    required String examId,
    required String examTitle,
    required GameModeType modeType,
  }) async {
    if (!mounted) return;
    _quizTimer?.cancel();
    setState(() {
      _quizVisible = true;
      _quizLoading = true;
      _quizExamId = examId;
      _quizExamTitle = examTitle;
      _quizModeType = modeType;
      _quizQuestions = [];
      _quizCurrentIndex = 0;
      _quizSelectedAnswerId = null;
      _quizMyScore = 0;
      _quizMyCorrect = 0;
      _quizMyAnswered = 0;
      _quizMyLives = 3;
      _quizEliminated = false;
      _quizTimedOut = false;
      _quizRemainingSeconds = null;
      _quizFinished = false;
      _quizScores.clear();
    });

    try {
      final questions = await ExamService.getExamQuestions(examId);
      if (!mounted) return;
      setState(() {
        _quizQuestions = questions;
        _quizLoading = false;
        _updateMyScoreEntry(finished: false);
      });
      _broadcastQuizProgress();
      // Xin điểm hiện tại của những người đang chơi cùng đề
      _sendSignal('quiz_sync', {'peerId': _myPeerId, 'examId': examId});
      _startQuestionTimer();
    } catch (e) {
      if (!mounted) return;
      setState(() => _quizLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể tải câu hỏi Quiz: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _broadcastQuizProgress({String? targetId}) {
    _sendSignal('quiz_progress', {
      'peerId': _myPeerId,
      'targetId': ?targetId,
      'name': _myName,
      'score': _quizMyScore,
      'correct': _quizMyCorrect,
      'answered': _quizMyAnswered,
      'total': _quizQuestions.length,
      'lives': _quizMyLives,
      'eliminated': _quizEliminated,
      'finished': _quizFinished,
    });
  }

  void _handleQuizAnswer(String answerId, bool isCorrect) {
    if (_quizSelectedAnswerId != null || _quizTimedOut || _quizFinished) return;
    _quizTimer?.cancel();

    final isSpeedMode = _quizModeType == GameModeType.chopNhoang ||
        _quizModeType == GameModeType.dauTruong1vs1;
    final isSurvival = _quizModeType == GameModeType.sinhTon;
    final bonus = isSpeedMode ? ((_quizRemainingSeconds ?? 0) * 10) : 0;

    setState(() {
      _quizSelectedAnswerId = answerId;
      _quizMyAnswered += 1;
      if (isCorrect) {
        _quizMyCorrect += 1;
        _quizMyScore += 100 + bonus;
      } else if (isSurvival) {
        _quizMyLives = (_quizMyLives - 1).clamp(0, 3);
        if (_quizMyLives == 0) {
          _quizEliminated = true;
        }
      }
      _updateMyScoreEntry(finished: false);
    });
    _broadcastQuizProgress();
  }

  void _handleQuizNext() {
    if (!_quizEliminated && _quizCurrentIndex + 1 < _quizQuestions.length) {
      setState(() {
        _quizCurrentIndex += 1;
        _quizSelectedAnswerId = null;
        _quizTimedOut = false;
      });
      _startQuestionTimer();
    } else {
      _quizTimer?.cancel();
      setState(() {
        _quizFinished = true;
        _updateMyScoreEntry(finished: true);
      });
      _broadcastQuizProgress();
    }
  }

  void _resetQuizLocal() {
    _quizTimer?.cancel();
    setState(() {
      _quizVisible = true;
      _quizCurrentIndex = 0;
      _quizSelectedAnswerId = null;
      _quizMyScore = 0;
      _quizMyCorrect = 0;
      _quizMyAnswered = 0;
      _quizMyLives = 3;
      _quizEliminated = false;
      _quizTimedOut = false;
      _quizFinished = false;
      _quizScores.clear();
      _updateMyScoreEntry(finished: false);
    });
    _broadcastQuizProgress();
    _startQuestionTimer();
  }

  void _replayQuiz() {
    if (!_isHost) return;
    _quizRound += 1;
    _resetQuizLocal();
    _trackPresence();
    _sendSignal('quiz_replay', {
      'peerId': _myPeerId,
      'fromHost': true,
      'round': _quizRound,
    });
  }

  Future<void> _flushPendingIce(_RemoteParticipant peer) async {
    final pc = peer.pc;
    if (pc == null || peer.pendingIce.isEmpty) return;
    final items = List<RTCIceCandidate>.from(peer.pendingIce);
    peer.pendingIce.clear();
    for (final c in items) {
      try {
        await pc.addCandidate(c);
      } catch (e) {
        debugPrint('LIVE FLUSH ICE ERROR: $e');
      }
    }
  }

  Future<_RemoteParticipant> _getOrCreatePeer(
    String peerId, {
    required String name,
    bool micOn = true,
    bool camOn = true,
  }) async {
    final existing = _peers[peerId];
    if (existing != null) {
      existing.name = name;
      existing.micOn = micOn;
      existing.camOn = camOn;
      return existing;
    }

    // Khóa theo peerId để tránh tạo trùng 2 RTCPeerConnection khi Presence và Broadcast đến cùng lúc
    final pending = _pendingPeers[peerId];
    if (pending != null) {
      final resolved = await pending;
      resolved.name = name;
      resolved.micOn = micOn;
      resolved.camOn = camOn;
      return resolved;
    }

    final future = _createPeerInternal(
      peerId,
      name: name,
      micOn: micOn,
      camOn: camOn,
    );
    _pendingPeers[peerId] = future;
    try {
      return await future;
    } finally {
      _pendingPeers.remove(peerId);
    }
  }

  Future<_RemoteParticipant> _createPeerInternal(
    String peerId, {
    required String name,
    bool micOn = true,
    bool camOn = true,
  }) async {
    final peer = _RemoteParticipant(
      peerId: peerId,
      name: name,
      micOn: micOn,
      camOn: camOn,
    );
    await peer.initRenderer();

    final pc = await createPeerConnection(_rtcConfig);
    peer.pc = pc;

    final activeVideoStream = _isSharingScreen && _screenStream != null
        ? _screenStream
        : _localStream;

    final audioTracks = _localStream?.getAudioTracks() ?? const [];
    if (audioTracks.isNotEmpty && _localStream != null) {
      for (final audioTrack in audioTracks) {
        await pc.addTrack(audioTrack, _localStream!);
      }
    } else {
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
    }

    final videoTracks = activeVideoStream?.getVideoTracks() ?? const [];
    if (videoTracks.isNotEmpty && activeVideoStream != null) {
      for (final videoTrack in videoTracks) {
        await pc.addTrack(videoTrack, activeVideoStream);
      }
    } else {
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
    }

    pc.onIceCandidate = (candidate) {
      if (candidate.candidate == null) return;
      _sendSignal('ice', {
        'peerId': _myPeerId,
        'targetId': peerId,
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
    };

    pc.onTrack = (event) async {
      if (event.streams.isNotEmpty) {
        peer.renderer.srcObject = event.streams.first;
        if (mounted) setState(() {});
      } else {
        try {
          final existingStream = peer.renderer.srcObject;
          if (existingStream != null) {
            await existingStream.addTrack(event.track);
          } else {
            final newStream = await createLocalMediaStream('remote_$peerId');
            await newStream.addTrack(event.track);
            peer.renderer.srcObject = newStream;
          }
          if (mounted) setState(() {});
        } catch (e) {
          debugPrint('LIVE ON_TRACK FALLBACK ERROR: $e');
        }
      }
    };

    pc.onConnectionState = (state) {
      debugPrint('LIVE PEER $peerId CONNECTION STATE: $state');
    };

    // Người này rời phòng trong lúc đang tạo kết nối
    if (_departedPeers.contains(peerId)) {
      await peer.dispose();
      peer.pc = null;
      return peer;
    }

    _peers[peerId] = peer;
    if (mounted) setState(() {});
    return peer;
  }

  Future<void> _createAndSendOffer(_RemoteParticipant peer) async {
    if (peer.pc == null) return;
    final offer = await peer.pc!.createOffer({
      'offerToReceiveAudio': true,
      'offerToReceiveVideo': true,
    });
    await peer.pc!.setLocalDescription(offer);
    _sendSignal('offer', {
      'peerId': _myPeerId,
      'targetId': peer.peerId,
      'name': _myName,
      'micOn': _micOn,
      'camOn': _camOn,
      'sdp': offer.sdp,
      'sdpType': offer.type,
    });
  }

  void _toggleMic() {
    setState(() => _micOn = !_micOn);
    for (final t in (_localStream?.getAudioTracks() ?? [])) {
      t.enabled = _micOn;
    }
    _broadcastMediaState();
  }

  Future<void> _toggleCam() async {
    final nextCamOn = !_camOn;
    final existingVideoTracks = _localStream?.getVideoTracks() ?? const [];

    // Nếu người dùng vào phòng khi chưa có track camera mà nay bấm bật lại -> xin lại camera thật
    if (nextCamOn && existingVideoTracks.isEmpty) {
      try {
        final newStream = await navigator.mediaDevices.getUserMedia({
          'video': {
            'facingMode': 'user',
            'width': {'ideal': 640},
            'height': {'ideal': 480},
          },
          'audio': false,
        });
        final newVideoTracks = newStream.getVideoTracks();
        if (newVideoTracks.isNotEmpty) {
          final videoTrack = newVideoTracks.first;
          if (_localStream == null) {
            _localStream = newStream;
          } else {
            await _localStream!.addTrack(videoTrack);
          }
          _localRenderer.srcObject = _localStream;

          for (final peer in _peers.values) {
            final pc = peer.pc;
            if (pc == null) continue;
            final senders = await pc.getSenders();
            RTCRtpSender? videoSender;
            for (final s in senders) {
              if (s.track?.kind == 'video') {
                videoSender = s;
                break;
              }
            }
            if (videoSender != null) {
              await videoSender.replaceTrack(videoTrack);
            } else {
              await pc.addTrack(videoTrack, _localStream!);
            }
            if (_myPeerId.compareTo(peer.peerId) > 0) {
              await _createAndSendOffer(peer);
            }
          }

          if (mounted) {
            setState(() {
              _camOn = true;
              _mediaWarning = null;
            });
          }
          _broadcastMediaState();
          return;
        }
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Không thể bật camera (hãy kiểm tra quyền trên trình duyệt): $e',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    setState(() => _camOn = nextCamOn);
    for (final t in (_localStream?.getVideoTracks() ?? [])) {
      t.enabled = _camOn;
    }
    _broadcastMediaState();
  }

  Future<void> _switchCamera() async {
    final tracks = _localStream?.getVideoTracks() ?? [];
    if (tracks.isEmpty) return;
    try {
      await Helper.switchCamera(tracks.first);
    } catch (_) {}
  }

  Future<void> _toggleScreenShare() async {
    try {
      if (_isSharingScreen) {
        await _stopScreenShare();
        return;
      }

      final screenStream = await navigator.mediaDevices.getDisplayMedia({
        'video': true,
        'audio': false,
      });
      final screenTracks = screenStream.getVideoTracks();
      if (screenTracks.isEmpty) return;

      final screenTrack = screenTracks.first;
      screenTrack.onEnded = () {
        if (mounted && _isSharingScreen) {
          unawaited(_stopScreenShare());
        }
      };

      for (final peer in _peers.values) {
        final senders = await peer.pc?.getSenders() ?? [];
        for (final s in senders) {
          if (s.track?.kind == 'video') {
            await s.replaceTrack(screenTrack);
          }
        }
      }

      _screenStream = screenStream;
      _localRenderer.srcObject = screenStream;
      if (mounted) {
        setState(() {
          _isSharingScreen = true;
          _camOn = true;
        });
      }
      _broadcastMediaState();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể chia sẻ màn hình: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _stopScreenShare() async {
    final camTracks = _localStream?.getVideoTracks() ?? [];
    if (camTracks.isNotEmpty) {
      for (final peer in _peers.values) {
        final senders = await peer.pc?.getSenders() ?? [];
        for (final s in senders) {
          if (s.track?.kind == 'video') {
            await s.replaceTrack(camTracks.first);
          }
        }
      }
      _localRenderer.srcObject = _localStream;
    }

    _screenStream?.getTracks().forEach((t) => t.stop());
    await _screenStream?.dispose();
    _screenStream = null;
    if (mounted) setState(() => _isSharingScreen = false);
    _broadcastMediaState();
  }

  void _broadcastMediaState() {
    _sendSignal('media_state', {
      'peerId': _myPeerId,
      'micOn': _micOn,
      'camOn': _camOn,
    });
  }

  void _copyRoomCode() {
    Clipboard.setData(ClipboardData(text: widget.roomCode));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã sao chép mã phòng Live: #${widget.roomCode}'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildVideoTile({
    required String peerKey,
    required RTCVideoRenderer renderer,
    required String name,
    required bool micOn,
    required bool camOn,
    required bool isLocal,
    bool mirror = false,
  }) {
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'U';
    final stream = renderer.srcObject;
    final hasVideoTrack = stream != null && stream.getVideoTracks().isNotEmpty;
    final showVideo = camOn && hasVideoTrack;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF202124),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isLocal
              ? const Color(0xFF565CEB).withValues(alpha: 0.7)
              : Colors.white.withValues(alpha: 0.08),
          width: isLocal ? 1.8 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showVideo)
            RTCVideoView(
              renderer,
              key: ValueKey('rtc_video_$peerKey'),
              mirror: mirror,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            )
          else
            Center(
              child: Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  color: Color(0xFF565CEB),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 10,
            bottom: 10,
            right: 10,
            child: Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isLocal ? '$name (Bạn)' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: micOn
                        ? Colors.black.withValues(alpha: 0.45)
                        : const Color(0xFFDC2626),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                    color: Colors.white,
                    size: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color bgColor = const Color(0xFF3C4043),
    Color iconColor = Colors.white,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalParticipants = 1 + _peers.length;
    final tiles = <Widget>[
      _buildVideoTile(
        peerKey: 'local_$_myPeerId',
        renderer: _localRenderer,
        name: _myName,
        micOn: _micOn,
        camOn: _camOn || _isSharingScreen,
        isLocal: true,
        mirror: !_isSharingScreen,
      ),
      ..._peers.values.map(
        (p) => _buildVideoTile(
          peerKey: p.peerId,
          renderer: p.renderer,
          name: p.name,
          micOn: p.micOn,
          camOn: p.camOn,
          isLocal: false,
        ),
      ),
    ];

    final crossAxisCount =
        tiles.length == 1 ? 1 : (tiles.length <= 4 ? 2 : 3);

    return Scaffold(
      backgroundColor: const Color(0xFF121316),
      body: SafeArea(
        child: Column(
          children: [
            // Thanh trên kiểu Google Meet
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fiber_manual_record,
                          color: Colors.white,
                          size: 10,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'LIVE',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isHost) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFFFBBF24).withValues(alpha: 0.5),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.star_rounded,
                            color: Color(0xFFFBBF24),
                            size: 13,
                          ),
                          SizedBox(width: 3),
                          Text(
                            'Chủ phòng',
                            style: TextStyle(
                              color: Color(0xFFFDE68A),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: _copyRoomCode,
                      borderRadius: BorderRadius.circular(8),
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.roomTitle ?? 'Phòng #${widget.roomCode}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.copy_rounded,
                            color: Colors.white70,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: _showParticipantsSheet,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.people_alt_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '$totalParticipants',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (_mediaWarning != null)
              Container(
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFFFBBF24),
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _mediaWarning!,
                        style: const TextStyle(
                          color: Color(0xFFFDE68A),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Lưới video (thu nhỏ thành dải ngang khi đang chơi Quiz)
            if (_quizVisible) ...[
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                  itemCount: tiles.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) => SizedBox(
                    width: 144,
                    child: tiles[idx],
                  ),
                ),
              ),
              Expanded(
                child: LiveQuizPanel(
                  examTitle: _quizExamTitle,
                  mode: GameModeConfig.fromType(_quizModeType),
                  isLoading: _quizLoading,
                  questions: _quizQuestions,
                  currentIndex: _quizCurrentIndex,
                  selectedAnswerId: _quizSelectedAnswerId,
                  remainingSeconds: _quizRemainingSeconds,
                  isTimedOut: _quizTimedOut,
                  myScore: _quizMyScore,
                  myCorrect: _quizMyCorrect,
                  myAnswered: _quizMyAnswered,
                  myLives: _quizMyLives,
                  isEliminated: _quizEliminated,
                  isFinished: _quizFinished,
                  leaderboard: _quizScores.values.toList(),
                  myPeerId: _myPeerId,
                  isHost: _isHost,
                  onPickAnotherExam: _openQuizPicker,
                  onClose: () => setState(() => _quizVisible = false),
                  onSelectAnswer: _handleQuizAnswer,
                  onNextQuestion: _handleQuizNext,
                  onReplay: _replayQuiz,
                ),
              ),
            ] else
              Expanded(
                child: _isInitializing
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      )
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                        child: tiles.length == 1
                            ? tiles.first
                            : GridView.builder(
                                itemCount: tiles.length,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                  childAspectRatio: 0.85,
                                ),
                                itemBuilder: (_, idx) => tiles[idx],
                              ),
                      ),
              ),

            // Thanh điều khiển kiểu Google Meet
            Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
              decoration: const BoxDecoration(
                color: Color(0xFF1A1B1F),
                border: Border(
                  top: BorderSide(color: Color(0xFF2B2D33)),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildControlButton(
                    icon: _micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                    tooltip: _micOn ? 'Tắt micro' : 'Bật micro',
                    bgColor: _micOn
                        ? const Color(0xFF3C4043)
                        : const Color(0xFFDC2626),
                    onTap: _toggleMic,
                  ),
                  _buildControlButton(
                    icon: _camOn
                        ? Icons.videocam_rounded
                        : Icons.videocam_off_rounded,
                    tooltip: _camOn ? 'Tắt camera' : 'Bật camera',
                    bgColor: _camOn
                        ? const Color(0xFF3C4043)
                        : const Color(0xFFDC2626),
                    onTap: _toggleCam,
                  ),
                  if (!kIsWeb)
                    _buildControlButton(
                      icon: Icons.cameraswitch_rounded,
                      tooltip: 'Đổi camera',
                      onTap: _switchCamera,
                    ),
                  _buildControlButton(
                    icon: _isSharingScreen
                        ? Icons.stop_screen_share_rounded
                        : Icons.screen_share_rounded,
                    tooltip: _isSharingScreen
                        ? 'Dừng chia sẻ màn hình'
                        : 'Chia sẻ màn hình',
                    bgColor: _isSharingScreen
                        ? const Color(0xFF565CEB)
                        : const Color(0xFF3C4043),
                    onTap: _toggleScreenShare,
                  ),
                  _buildControlButton(
                    icon: Icons.quiz_rounded,
                    tooltip: _quizExamId == null
                        ? (_isHost
                            ? 'Chơi Quiz cùng phòng'
                            : 'Chờ chủ phòng chọn Quiz')
                        : (_quizVisible ? 'Ẩn Quiz' : 'Mở lại Quiz'),
                    bgColor: _quizVisible
                        ? const Color(0xFF565CEB)
                        : const Color(0xFF3C4043),
                    onTap: () {
                      if (_quizExamId != null && !_quizVisible) {
                        setState(() => _quizVisible = true);
                      } else if (_quizVisible) {
                        setState(() => _quizVisible = false);
                      } else {
                        _openQuizPicker();
                      }
                    },
                  ),
                  _buildControlButton(
                    icon: Icons.chat_bubble_outline_rounded,
                    tooltip: 'Chat phòng Live',
                    onTap: () => RoomChatSheet.show(
                      context,
                      roomId: 'live_${widget.roomCode}',
                      roomTitle:
                          widget.roomTitle ?? 'Live #${widget.roomCode}',
                    ),
                  ),
                  _buildControlButton(
                    icon: Icons.call_end_rounded,
                    tooltip: 'Rời phòng Live',
                    bgColor: const Color(0xFFEA4335),
                    onTap: () {
                      if (_hasLeft) return;
                      // Báo rời phòng chạy ngầm, đóng màn hình ngay
                      unawaited(_leaveRoom());
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
