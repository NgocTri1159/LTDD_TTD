import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/question_model.dart';
import '../../services/exam_service.dart';
import '../../widgets/chat/room_chat_sheet.dart';
import '../../widgets/live/live_quiz_panel.dart';

class _RemoteParticipant {
  final String peerId;
  String name;
  bool micOn;
  bool camOn;
  RTCPeerConnection? pc;
  final RTCVideoRenderer renderer = RTCVideoRenderer();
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
  static const Map<String, dynamic> _rtcConfig = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
  };

  final SupabaseClient _supabase = Supabase.instance.client;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  RealtimeChannel? _signalChannel;
  RealtimeChannel? _directoryChannel;

  MediaStream? _localStream;
  MediaStream? _screenStream;
  final Map<String, _RemoteParticipant> _peers = {};

  bool _isInitializing = true;
  bool _micOn = true;
  bool _camOn = true;
  bool _isSharingScreen = false;
  String? _mediaWarning;

  late final String _myPeerId;
  late final String _myName;

  // Trạng thái chơi Quiz đồng bộ ngay trong phòng Live
  bool _quizVisible = false;
  bool _quizLoading = false;
  String? _quizExamId;
  String _quizExamTitle = '';
  List<QuestionModel> _quizQuestions = [];
  int _quizCurrentIndex = 0;
  String? _quizSelectedAnswerId;
  int _quizMyCorrect = 0;
  int _quizMyAnswered = 0;
  bool _quizFinished = false;
  final Map<String, LiveQuizScoreEntry> _quizScores = {};

  @override
  void initState() {
    super.initState();
    _micOn = widget.initialMicOn;
    _camOn = widget.initialCamOn;

    final user = FirebaseAuth.instance.currentUser;
    _myPeerId =
        '${user?.uid ?? 'guest'}_${DateTime.now().millisecondsSinceEpoch % 100000}';
    _myName = (user?.displayName != null && user!.displayName!.trim().isNotEmpty)
        ? user.displayName!.trim()
        : ((user?.email ?? 'Người dùng').split('@').first);

    _initRoom();
  }

  @override
  void dispose() {
    _sendSignal('leave', {'peerId': _myPeerId});
    if (_directoryChannel != null) {
      unawaited(_directoryChannel!.untrack());
      _directoryChannel = null;
    }
    if (_signalChannel != null) {
      unawaited(_signalChannel!.untrack());
      _supabase.removeChannel(_signalChannel!);
      _signalChannel = null;
    }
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

    _subscribeSignaling();
    _announcePresenceInDirectory();

    if (mounted) {
      setState(() => _isInitializing = false);
    }
  }

  void _announcePresenceInDirectory() {
    _directoryChannel = _supabase.channel('live_rooms_directory').subscribe(
      (status, _) {
        if (status == RealtimeSubscribeStatus.subscribed) {
          _directoryChannel?.track({
            'peerId': _myPeerId,
            'roomCode': widget.roomCode.trim(),
            'roomTitle': widget.roomTitle ?? 'Phòng #${widget.roomCode}',
            'isPrivate': widget.isPrivate,
            'password': widget.roomPassword,
            'name': _myName,
          });
        }
      },
    );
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

  void _subscribeSignaling() {
    final cleanCode = widget.roomCode.trim();
    _signalChannel = _supabase
        .channel('live_meet:$cleanCode')
        .onPresenceSync((_) {
          unawaited(_syncPeersFromPresence());
        })
        .onBroadcast(
          event: 'signal',
          callback: (payload) {
            unawaited(_handleSignal(Map<String, dynamic>.from(payload)));
          },
        )
        .subscribe((status, _) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await _signalChannel?.track({
          'peerId': _myPeerId,
          'name': _myName,
          'micOn': _micOn,
          'camOn': _camOn,
        });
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
        if (peerId.isEmpty || peerId == _myPeerId) continue;

        activeIds.add(peerId);
        final name = (data['name'] ?? 'Thành viên').toString();
        final micOn = data['micOn'] != false;
        final camOn = data['camOn'] != false;

        final isNew = !_peers.containsKey(peerId);
        final peer = await _getOrCreatePeer(
          peerId,
          name: name,
          micOn: micOn,
          camOn: camOn,
        );

        // Để tránh cả 2 bên cùng gửi offer (glare), chỉ peer có peerId lớn hơn chủ động gọi.
        if (isNew && _myPeerId.compareTo(peerId) > 0) {
          try {
            await _createAndSendOffer(peer);
          } catch (e) {
            debugPrint('LIVE OFFER ERROR: $e');
          }
        }
      }
    }

    // Xóa các peer đã rời khỏi Presence
    final toRemove =
        _peers.keys.where((id) => !activeIds.contains(id)).toList();
    for (final id in toRemove) {
      final removed = _peers.remove(id);
      if (removed != null) {
        await removed.dispose();
      }
    }

    if (mounted) setState(() {});
  }

  void _sendSignal(String type, Map<String, dynamic> data) {
    _signalChannel?.sendBroadcastMessage(
      event: 'signal',
      payload: {'type': type, ...data},
    );
  }

  Future<void> _handleSignal(Map<String, dynamic> msg) async {
    final fromId = (msg['peerId'] ?? '').toString();
    if (fromId.isEmpty || fromId == _myPeerId) return;

    final targetId = msg['targetId']?.toString();
    if (targetId != null && targetId.isNotEmpty && targetId != _myPeerId) {
      return;
    }

    final type = (msg['type'] ?? '').toString();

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
        break;

      case 'offer':
        final peer = await _getOrCreatePeer(
          fromId,
          name: (msg['name'] ?? 'Thành viên').toString(),
          micOn: msg['micOn'] != false,
          camOn: msg['camOn'] != false,
        );
        final sdp = RTCSessionDescription(
          msg['sdp'].toString(),
          msg['sdpType'].toString(),
        );
        await peer.pc!.setRemoteDescription(sdp);
        final answer = await peer.pc!.createAnswer();
        await peer.pc!.setLocalDescription(answer);
        _sendSignal('answer', {
          'peerId': _myPeerId,
          'targetId': fromId,
          'name': _myName,
          'micOn': _micOn,
          'camOn': _camOn,
          'sdp': answer.sdp,
          'sdpType': answer.type,
        });
        break;

      case 'answer':
        final peer = _peers[fromId];
        if (peer?.pc == null) return;
        peer!.name = (msg['name'] ?? peer.name).toString();
        peer.micOn = msg['micOn'] != false;
        peer.camOn = msg['camOn'] != false;
        final sdp = RTCSessionDescription(
          msg['sdp'].toString(),
          msg['sdpType'].toString(),
        );
        await peer.pc!.setRemoteDescription(sdp);
        if (mounted) setState(() {});
        break;

      case 'ice':
        final peer = _peers[fromId];
        if (peer?.pc == null) return;
        final candidate = RTCIceCandidate(
          msg['candidate']?.toString(),
          msg['sdpMid']?.toString(),
          (msg['sdpMLineIndex'] as num?)?.toInt(),
        );
        await peer!.pc!.addCandidate(candidate);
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

      case 'leave':
        final peer = _peers.remove(fromId);
        if (peer != null) {
          await peer.dispose();
          if (mounted) setState(() {});
        }
        break;

      case 'quiz_start':
        if (msg['fromHost'] != true) return;
        final examId = (msg['examId'] ?? '').toString();
        final examTitle = (msg['examTitle'] ?? 'Quiz phòng Live').toString();
        if (examId.isNotEmpty) {
          await _startQuizLocal(examId: examId, examTitle: examTitle);
        }
        break;

      case 'quiz_progress':
        final scorePeerId = (msg['peerId'] ?? fromId).toString();
        if (scorePeerId.isEmpty) return;
        if (mounted) {
          setState(() {
            _quizScores[scorePeerId] = LiveQuizScoreEntry(
              peerId: scorePeerId,
              name: (msg['name'] ?? 'Thành viên').toString(),
              correct: (msg['correct'] as num?)?.toInt() ?? 0,
              answered: (msg['answered'] as num?)?.toInt() ?? 0,
              total: (msg['total'] as num?)?.toInt() ?? _quizQuestions.length,
              finished: msg['finished'] == true,
            );
          });
        }
        break;
    }
  }

  Future<void> _openQuizPicker() async {
    if (!widget.isHost) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chỉ chủ phòng Live mới có quyền chọn đề Quiz.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final exam = await LiveQuizPickerSheet.show(context);
    if (exam == null) return;

    await _startQuizLocal(examId: exam.id, examTitle: exam.tieuDe);
    _sendSignal('quiz_start', {
      'peerId': _myPeerId,
      'fromHost': true,
      'examId': exam.id,
      'examTitle': exam.tieuDe,
    });
  }

  Future<void> _startQuizLocal({
    required String examId,
    required String examTitle,
  }) async {
    if (!mounted) return;
    setState(() {
      _quizVisible = true;
      _quizLoading = true;
      _quizExamId = examId;
      _quizExamTitle = examTitle;
      _quizQuestions = [];
      _quizCurrentIndex = 0;
      _quizSelectedAnswerId = null;
      _quizMyCorrect = 0;
      _quizMyAnswered = 0;
      _quizFinished = false;
      _quizScores.clear();
    });

    try {
      final questions = await ExamService.getExamQuestions(examId);
      if (!mounted) return;
      setState(() {
        _quizQuestions = questions;
        _quizLoading = false;
        _quizScores[_myPeerId] = LiveQuizScoreEntry(
          peerId: _myPeerId,
          name: _myName,
          correct: 0,
          answered: 0,
          total: questions.length,
          finished: false,
        );
      });
      _broadcastQuizProgress();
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

  void _broadcastQuizProgress() {
    _sendSignal('quiz_progress', {
      'peerId': _myPeerId,
      'name': _myName,
      'correct': _quizMyCorrect,
      'answered': _quizMyAnswered,
      'total': _quizQuestions.length,
      'finished': _quizFinished,
    });
  }

  void _handleQuizAnswer(String answerId, bool isCorrect) {
    if (_quizSelectedAnswerId != null || _quizFinished) return;
    setState(() {
      _quizSelectedAnswerId = answerId;
      _quizMyAnswered += 1;
      if (isCorrect) _quizMyCorrect += 1;
      _quizScores[_myPeerId] = LiveQuizScoreEntry(
        peerId: _myPeerId,
        name: _myName,
        correct: _quizMyCorrect,
        answered: _quizMyAnswered,
        total: _quizQuestions.length,
        finished: false,
      );
    });
    _broadcastQuizProgress();
  }

  void _handleQuizNext() {
    if (_quizCurrentIndex + 1 < _quizQuestions.length) {
      setState(() {
        _quizCurrentIndex += 1;
        _quizSelectedAnswerId = null;
      });
    } else {
      setState(() {
        _quizFinished = true;
        _quizScores[_myPeerId] = LiveQuizScoreEntry(
          peerId: _myPeerId,
          name: _myName,
          correct: _quizMyCorrect,
          answered: _quizMyAnswered,
          total: _quizQuestions.length,
          finished: true,
        );
      });
      _broadcastQuizProgress();
    }
  }

  void _replayQuiz() {
    setState(() {
      _quizCurrentIndex = 0;
      _quizSelectedAnswerId = null;
      _quizMyCorrect = 0;
      _quizMyAnswered = 0;
      _quizFinished = false;
      _quizScores[_myPeerId] = LiveQuizScoreEntry(
        peerId: _myPeerId,
        name: _myName,
        correct: 0,
        answered: 0,
        total: _quizQuestions.length,
        finished: false,
      );
    });
    _broadcastQuizProgress();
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

    if (_localStream != null) {
      for (final audioTrack in _localStream!.getAudioTracks()) {
        await pc.addTrack(audioTrack, _localStream!);
      }
    }
    if (activeVideoStream != null) {
      for (final videoTrack in activeVideoStream.getVideoTracks()) {
        await pc.addTrack(videoTrack, activeVideoStream);
      }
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

    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        peer.renderer.srcObject = event.streams.first;
        if (mounted) setState(() {});
      }
    };

    pc.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        if (mounted && _peers.containsKey(peerId)) {
          final removed = _peers.remove(peerId);
          removed?.dispose();
          setState(() {});
        }
      }
    };

    _peers[peerId] = peer;
    if (mounted) setState(() {});
    return peer;
  }

  Future<void> _createAndSendOffer(_RemoteParticipant peer) async {
    if (peer.pc == null) return;
    final offer = await peer.pc!.createOffer();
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

  void _toggleCam() {
    setState(() => _camOn = !_camOn);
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
    _signalChannel?.track({
      'peerId': _myPeerId,
      'name': _myName,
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
    required RTCVideoRenderer renderer,
    required String name,
    required bool micOn,
    required bool camOn,
    required bool isLocal,
    bool mirror = false,
  }) {
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'U';
    final showVideo = camOn && renderer.srcObject != null;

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
        renderer: _localRenderer,
        name: _myName,
        micOn: _micOn,
        camOn: _camOn || _isSharingScreen,
        isLocal: true,
        mirror: !_isSharingScreen,
      ),
      ..._peers.values.map(
        (p) => _buildVideoTile(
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
                  isLoading: _quizLoading,
                  questions: _quizQuestions,
                  currentIndex: _quizCurrentIndex,
                  selectedAnswerId: _quizSelectedAnswerId,
                  myCorrect: _quizMyCorrect,
                  myAnswered: _quizMyAnswered,
                  isFinished: _quizFinished,
                  leaderboard: _quizScores.values.toList(),
                  myPeerId: _myPeerId,
                  isHost: widget.isHost,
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
                        ? (widget.isHost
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
                    onTap: () => Navigator.pop(context),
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
