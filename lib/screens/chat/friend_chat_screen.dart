import 'dart:async';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../services/chat_service.dart';
import '../../services/exam_service.dart';
import '../../services/notification_service.dart';
import '../../services/rank_service.dart';
import '../../services/voice_message_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/chat/voice_message_bubble.dart';
import '../room/room_lobby_screen.dart';

class FriendChatScreen extends StatefulWidget {
  final String friendEmail;
  final String friendName;
  final String? friendAvatarUrl;
  final String? friendRank;

  const FriendChatScreen({
    super.key,
    required this.friendEmail,
    required this.friendName,
    this.friendAvatarUrl,
    this.friendRank,
  });

  @override
  State<FriendChatScreen> createState() => _FriendChatScreenState();
}

class _FriendChatScreenState extends State<FriendChatScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);

  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<Map<String, dynamic>> _messages = [];
  RealtimeChannel? _channel;
  bool _isLoading = true;
  bool _isSending = false;
  bool _isInviting = false;
  String? _errorMessage;

  // Thu âm tin nhắn thoại
  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecording = false;
  bool _isUploadingVoice = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;

  Future<void> _startVoiceRecording() async {
    if (_isRecording || _isUploadingVoice || _isSending) return;
    try {
      final hasPerm = await _audioRecorder.hasPermission();
      if (!hasPerm) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vui lòng cấp quyền micro để thu âm tin nhắn thoại.'),
            backgroundColor: Color(0xFFD32F2F),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      String recordPath = '';
      if (kIsWeb) {
        await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.opus),
          path: '',
        );
      } else {
        final dir = await getTemporaryDirectory();
        recordPath =
            '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: recordPath,
        );
      }

      if (!mounted) return;
      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
      });

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_isRecording) return;
        setState(() => _recordSeconds++);
        if (_recordSeconds >= 120) {
          _stopAndSendVoiceRecording();
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể bắt đầu thu âm: $e'),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _cancelVoiceRecording() async {
    _recordTimer?.cancel();
    try {
      await _audioRecorder.cancel();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _isRecording = false;
        _recordSeconds = 0;
      });
    }
  }

  Future<void> _stopAndSendVoiceRecording() async {
    if (!_isRecording) return;
    _recordTimer?.cancel();
    final duration = _recordSeconds < 1 ? 1 : _recordSeconds;

    setState(() {
      _isRecording = false;
      _isUploadingVoice = true;
    });

    try {
      final path = await _audioRecorder.stop();
      if (path == null || path.isEmpty) {
        throw Exception('Không thu được file ghi âm.');
      }

      Uint8List bytes;
      String ext;
      String mimeType;
      if (kIsWeb) {
        final resp = await http.get(Uri.parse(path));
        bytes = resp.bodyBytes;
        ext = 'webm';
        mimeType = 'audio/webm';
      } else {
        bytes = await XFile(path).readAsBytes();
        ext = 'm4a';
        mimeType = 'audio/mp4';
      }

      final url = await VoiceMessageService.uploadVoiceBytes(
        bytes: bytes,
        extension: ext,
        mimeType: mimeType,
      );

      final encoded = VoiceMessageService.encode(
        url: url,
        durationSeconds: duration,
      );
      await _sendMessage(encoded);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Không thể gửi ghi âm: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingVoice = false;
          _recordSeconds = 0;
        });
      }
    }
  }

  Future<void> _inviteFriendToChallenge() async {
    if (_isInviting) return;
    final myUser = FirebaseAuth.instance.currentUser;
    if (myUser == null) return;

    setState(() => _isInviting = true);

    try {
      final exams = await ExamService.getPublishedExams(limit: 30);
      final validExams =
          exams.where((e) => (e.soLuongCauHoi ?? 0) > 0).toList();
      final pool = validExams.isNotEmpty ? validExams : exams;
      if (pool.isEmpty) {
        throw Exception('Hiện chưa có đề thi công khai nào để tạo phòng.');
      }

      final random = Random();
      final exam = pool[random.nextInt(pool.length)];
      final roomCode = (100000 + random.nextInt(900000)).toString();
      final supabase = Supabase.instance.client;

      final roomPayload = <String, dynamic>{
        'ma_phong': roomCode,
        'chu_phong_id': myUser.uid,
        'de_thi_id': exam.id,
        'so_nguoi_toi_da': 2,
        'rieng_tu': false,
        'trang_thai': 'dang_cho',
      };

      // Lấy che_do_choi_id (bắt buộc NOT NULL trong bảng phong_thi)
      final modesRes = await supabase
          .from('che_do_choi')
          .select('id, ten_che_do')
          .eq('trang_thai', true);
      final modeList = List<Map<String, dynamic>>.from(modesRes as List);
      if (modeList.isEmpty) {
        throw Exception('Chưa có chế độ chơi nào đang hoạt động trên hệ thống.');
      }
      final duelMode = modeList.firstWhere(
        (m) {
          final name = (m['ten_che_do'] ?? '').toString().toLowerCase();
          return name.contains('1vs1') ||
              name.contains('1v1') ||
              name.contains('đối kháng') ||
              name.contains('thách đấu');
        },
        orElse: () => modeList.first,
      );
      roomPayload['che_do_choi_id'] = duelMode['id'];

      final roomRes = await supabase
          .from('phong_thi')
          .insert(roomPayload)
          .select('*')
          .single();

      final inviteText =
          '🎮 Mình mời bạn thách đấu 1vs1 (${exam.tieuDe})! Mã phòng: #$roomCode — vào DS phòng nhập mã để chơi ngay!';
      await _sendMessage(inviteText);

      final myName = (myUser.displayName != null &&
              myUser.displayName!.trim().isNotEmpty)
          ? myUser.displayName!.trim()
          : _myEmail.split('@').first;
      await NotificationService.sendNotification(
        receiverEmail: widget.friendEmail,
        title: 'Lời mời thách đấu từ $myName',
        content: 'Phòng #$roomCode • ${exam.tieuDe}',
        type: 'room',
      );

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RoomLobbyScreen(
            roomData: Map<String, dynamic>.from(roomRes),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Không thể tạo lời mời: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isInviting = false);
    }
  }

  String get _myEmail =>
      (FirebaseAuth.instance.currentUser?.email ?? '').trim().toLowerCase();

  final List<String> _quickGreetings = const [
    'Chào bạn! 👋',
    'Làm 1 trận không? 🎮',
    'Chúc bạn học tốt! 📚',
    'Hay quá! 🔥',
  ];

  @override
  void initState() {
    super.initState();
    _initChat();
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _audioRecorder.dispose();
    ChatService.unsubscribe(_channel);
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initChat() async {
    try {
      final history = await ChatService.getFriendMessages(
        myEmail: _myEmail,
        friendEmail: widget.friendEmail,
      );

      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(history);
        _isLoading = false;
        _errorMessage = null;
      });
      _scrollToBottom(jump: true);

      await ChatService.markFriendMessagesAsRead(
        myEmail: _myEmail,
        friendEmail: widget.friendEmail,
      );

      _channel = ChatService.subscribeFriendMessages(
        myEmail: _myEmail,
        friendEmail: widget.friendEmail,
        onNewMessage: (msg) {
          if (!mounted) return;
          final id = msg['id']?.toString();
          final alreadyExists =
              id != null && _messages.any((m) => m['id']?.toString() == id);
          if (alreadyExists) return;

          setState(() => _messages.add(msg));
          _scrollToBottom();

          final sender =
              (msg['nguoi_gui_email'] ?? '').toString().trim().toLowerCase();
          if (sender != _myEmail) {
            ChatService.markFriendMessagesAsRead(
              myEmail: _myEmail,
              friendEmail: widget.friendEmail,
            );
          }
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final offset = _scrollController.position.maxScrollExtent;
      if (jump) {
        _scrollController.jumpTo(offset);
      } else {
        _scrollController.animateTo(
          offset,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage([String? presetText]) async {
    final text = (presetText ?? _inputController.text).trim();
    if (text.isEmpty || _isSending) return;

    if (presetText == null) _inputController.clear();
    setState(() => _isSending = true);

    try {
      final inserted = await ChatService.sendFriendMessage(
        senderEmail: _myEmail,
        receiverEmail: widget.friendEmail,
        content: text,
      );

      if (!mounted) return;
      final id = inserted['id']?.toString();
      final exists =
          id != null && _messages.any((m) => m['id']?.toString() == id);
      if (!exists) {
        setState(() => _messages.add(inserted));
        _scrollToBottom();
      }

      // Gửi thông báo chuông cho bạn bè (chạy nền, không chặn UI chat)
      final myUser = FirebaseAuth.instance.currentUser;
      final myName = (myUser?.displayName != null &&
              myUser!.displayName!.trim().isNotEmpty)
          ? myUser.displayName!.trim()
          : _myEmail.split('@').first;
      final voiceParsed = VoiceMessageService.parse(text);
      NotificationService.sendNewMessageNotification(
        receiverEmail: widget.friendEmail,
        senderName: myName,
        messagePreview: voiceParsed != null
            ? '🎤 Tin nhắn thoại (${VoiceMessageService.formatDuration(voiceParsed.durationSeconds)})'
            : text,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Không thể gửi tin nhắn: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  String _formatTime(dynamic rawDate) {
    if (rawDate == null) return '';
    final parsed = DateTime.tryParse(rawDate.toString())?.toLocal();
    if (parsed == null) return '';
    final hh = parsed.hour.toString().padLeft(2, '0');
    final mm = parsed.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.darkBackground : const Color(0xFFF6F7FC);
    final surface = isDark ? AppTheme.darkSurface : Colors.white;
    final textColor =
        isDark ? AppTheme.darkTextPrimary : const Color(0xFF1E1E2C);
    final subColor =
        isDark ? AppTheme.darkTextSecondary : const Color(0xFF6B708D);
    final borderColor =
        isDark ? AppTheme.darkCardBorder : const Color(0xFFE6E9F5);
    final avatarUrl = (widget.friendAvatarUrl ?? '').trim();
    final rankLabel = (widget.friendRank ?? '').trim().toUpperCase();

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: Color(0xFFFFD54F),
                shape: BoxShape.circle,
              ),
              child: ClipOval(
                child: avatarUrl.isNotEmpty
                    ? Image.network(
                        avatarUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Center(
                          child: Text(
                            widget.friendName.isNotEmpty
                                ? widget.friendName[0].toUpperCase()
                                : 'P',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF282B78),
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Text(
                          widget.friendName.isNotEmpty
                              ? widget.friendName[0].toUpperCase()
                              : 'P',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF282B78),
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.friendName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  Row(
                    children: [
                      if (rankLabel.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: RankService.getRankColor(rankLabel),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            rankLabel,
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1E1E2C),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          widget.friendEmail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: subColor),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Mời thách đấu 1vs1',
            onPressed: _isInviting ? null : _inviteFriendToChallenge,
            icon: _isInviting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: primaryPurple,
                    ),
                  )
                : const Icon(
                    Icons.sports_esports_rounded,
                    color: primaryPurple,
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: primaryPurple),
                  )
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 46,
                                color: Colors.grey,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Chưa thể tải tin nhắn.\n${_errorMessage!}',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: subColor, fontSize: 13.5),
                              ),
                              const SizedBox(height: 10),
                              ElevatedButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _isLoading = true;
                                    _errorMessage = null;
                                  });
                                  _initChat();
                                },
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _messages.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.waving_hand_rounded,
                                    size: 46,
                                    color: primaryPurple,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Hãy gửi lời chào tới ${widget.friendName}!',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: textColor,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    alignment: WrapAlignment.center,
                                    children: _quickGreetings.map((g) {
                                      return ActionChip(
                                        label: Text(g),
                                        onPressed: () => _sendMessage(g),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                            itemCount: _messages.length,
                            itemBuilder: (_, idx) {
                              final msg = _messages[idx];
                              final sender = (msg['nguoi_gui_email'] ?? '')
                                  .toString()
                                  .trim()
                                  .toLowerCase();
                              final isMe = sender == _myEmail;
                              final timeText = _formatTime(msg['ngay_tao']);
                              final voiceMsg =
                                  VoiceMessageService.parse(msg['noi_dung']);

                              return Align(
                                alignment: isMe
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  constraints: BoxConstraints(
                                    maxWidth:
                                        MediaQuery.of(context).size.width * 0.74,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isMe ? primaryPurple : surface,
                                    borderRadius: BorderRadius.only(
                                      topLeft: const Radius.circular(16),
                                      topRight: const Radius.circular(16),
                                      bottomLeft: Radius.circular(isMe ? 16 : 4),
                                      bottomRight:
                                          Radius.circular(isMe ? 4 : 16),
                                    ),
                                    border: isMe
                                        ? null
                                        : Border.all(color: borderColor),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: isMe
                                        ? CrossAxisAlignment.end
                                        : CrossAxisAlignment.start,
                                    children: [
                                      if (voiceMsg != null)
                                        VoiceMessageBubble(
                                          url: voiceMsg.url,
                                          durationSeconds:
                                              voiceMsg.durationSeconds,
                                          isMe: isMe,
                                          primaryColor: primaryPurple,
                                          textColor: textColor,
                                          subColor: subColor,
                                        )
                                      else
                                        Text(
                                          (msg['noi_dung'] ?? '').toString(),
                                          style: TextStyle(
                                            color:
                                                isMe ? Colors.white : textColor,
                                            fontSize: 14.5,
                                            height: 1.35,
                                          ),
                                        ),
                                      if (timeText.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          timeText,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: isMe
                                                ? Colors.white70
                                                : subColor,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              12,
              8,
              12,
              MediaQuery.of(context).padding.bottom + 8,
            ),
            decoration: BoxDecoration(
              color: surface,
              border: Border(top: BorderSide(color: borderColor)),
            ),
            child: _isRecording
                ? Row(
                    children: [
                      IconButton(
                        tooltip: 'Hủy ghi âm',
                        onPressed: _cancelVoiceRecording,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Color(0xFFDC2626),
                        ),
                      ),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: Color(0xFFDC2626),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Đang ghi âm... ${VoiceMessageService.formatDuration(_recordSeconds)}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                      Material(
                        color: const Color(0xFF16A34A),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _stopAndSendVoiceRecording,
                          child: const Padding(
                            padding: EdgeInsets.all(11),
                            child: Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Material(
                        color: _isUploadingVoice
                            ? Colors.grey.shade300
                            : primaryPurple.withValues(alpha: 0.12),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _isUploadingVoice
                              ? null
                              : _startVoiceRecording,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: _isUploadingVoice
                                ? const SizedBox(
                                    width: 19,
                                    height: 19,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: primaryPurple,
                                    ),
                                  )
                                : const Icon(
                                    Icons.mic_rounded,
                                    color: primaryPurple,
                                    size: 21,
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _inputController,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendMessage(),
                          minLines: 1,
                          maxLines: 3,
                          decoration: InputDecoration(
                            hintText: 'Nhập tin nhắn...',
                            filled: true,
                            fillColor: bg,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: primaryPurple,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _isSending ? null : () => _sendMessage(),
                          child: Padding(
                            padding: const EdgeInsets.all(11),
                            child: _isSending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.send_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
