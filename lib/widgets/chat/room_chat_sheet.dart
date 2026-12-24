import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/chat_service.dart';
import '../../theme/app_theme.dart';

/// Bottom sheet chat realtime dùng chung cho Phòng chờ và Trong trận đấu.
class RoomChatSheet extends StatefulWidget {
  final String roomId;
  final String roomTitle;
  final bool isInMatch;

  const RoomChatSheet({
    super.key,
    required this.roomId,
    required this.roomTitle,
    this.isInMatch = false,
  });

  static Future<void> show(
    BuildContext context, {
    required String roomId,
    required String roomTitle,
    bool isInMatch = false,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RoomChatSheet(
        roomId: roomId,
        roomTitle: roomTitle,
        isInMatch: isInMatch,
      ),
    );
  }

  @override
  State<RoomChatSheet> createState() => _RoomChatSheetState();
}

class _RoomChatSheetState extends State<RoomChatSheet> {
  static const Color primaryPurple = Color(0xFF565CEB);

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<Map<String, dynamic>> _messages = [];
  RealtimeChannel? _channel;
  bool _isLoading = true;
  bool _isSending = false;
  String? _errorMessage;

  String get _currentUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  List<String> get _quickChips => widget.isInMatch
      ? const ['Cố lên! 💪', 'Hay quá! 🔥', 'Khó quá 😅', 'GG! 👏', '😂', '❤️']
      : const [
          'Chào mọi người! 👋',
          'Sẵn sàng chưa?',
          'Bắt đầu đi! 🚀',
          'Chúc may mắn! 🍀',
          '🔥',
        ];

  @override
  void initState() {
    super.initState();
    _initRoomChat();
  }

  @override
  void dispose() {
    ChatService.unsubscribe(_channel);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initRoomChat() async {
    try {
      final list = await ChatService.getRoomMessages(roomId: widget.roomId);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(list);
        _isLoading = false;
        _errorMessage = null;
      });
      _scrollToBottom(jump: true);

      _channel = ChatService.subscribeRoomMessages(
        roomId: widget.roomId,
        onNewMessage: (msg) {
          if (!mounted) return;
          final id = msg['id']?.toString();
          final exists =
              id != null && _messages.any((m) => m['id']?.toString() == id);
          if (exists) return;
          setState(() => _messages.add(msg));
          _scrollToBottom();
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
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send({String? quickText}) async {
    final text = (quickText ?? _controller.text).trim();
    if (text.isEmpty || _isSending) return;

    if (quickText == null) _controller.clear();
    setState(() => _isSending = true);

    try {
      final inserted = await ChatService.sendRoomMessage(
        roomId: widget.roomId,
        content: text,
        type: quickText != null ? 'quick' : 'text',
      );
      if (!mounted) return;
      final id = inserted['id']?.toString();
      final exists =
          id != null && _messages.any((m) => m['id']?.toString() == id);
      if (!exists) {
        setState(() => _messages.add(inserted));
        _scrollToBottom();
      }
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
    return '${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkSurface : Colors.white;
    final bgSoft = isDark ? AppTheme.darkBackground : const Color(0xFFF6F7FC);
    final textColor =
        isDark ? AppTheme.darkTextPrimary : const Color(0xFF1E1E2C);
    final subColor =
        isDark ? AppTheme.darkTextSecondary : const Color(0xFF6B708D);
    final borderColor =
        isDark ? AppTheme.darkCardBorder : const Color(0xFFE6E9F5);
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: Container(
        height: MediaQuery.of(context).size.height * (widget.isInMatch ? 0.56 : 0.66),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: primaryPurple.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.forum_rounded,
                      color: primaryPurple,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.isInMatch ? 'Chat trong trận' : 'Chat phòng thi',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: textColor,
                          ),
                        ),
                        Text(
                          widget.roomTitle,
                          style: TextStyle(fontSize: 12, color: subColor),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: subColor),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: borderColor),
            Expanded(
              child: Container(
                color: bgSoft,
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: primaryPurple),
                      )
                    : _errorMessage != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                'Chưa thể tải chat phòng.\n${_errorMessage!}',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: subColor, fontSize: 13),
                              ),
                            ),
                          )
                        : _messages.isEmpty
                            ? Center(
                                child: Text(
                                  'Chưa có tin nhắn nào. Gửi lời chào nhé!',
                                  style: TextStyle(color: subColor, fontSize: 13.5),
                                ),
                              )
                            : ListView.builder(
                                controller: _scrollController,
                                padding: const EdgeInsets.all(12),
                                itemCount: _messages.length,
                                itemBuilder: (_, idx) {
                                  final msg = _messages[idx];
                                  final isMe =
                                      msg['nguoi_gui_id']?.toString() ==
                                          _currentUid;
                                  final senderName =
                                      (msg['nguoi_gui_ten'] ?? 'Người chơi')
                                          .toString();
                                  final timeText = _formatTime(msg['ngay_tao']);

                                  return Align(
                                    alignment: isMe
                                        ? Alignment.centerRight
                                        : Alignment.centerLeft,
                                    child: Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      constraints: BoxConstraints(
                                        maxWidth:
                                            MediaQuery.of(context).size.width *
                                                0.74,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isMe ? primaryPurple : sheetBg,
                                        borderRadius: BorderRadius.only(
                                          topLeft: const Radius.circular(14),
                                          topRight: const Radius.circular(14),
                                          bottomLeft:
                                              Radius.circular(isMe ? 14 : 4),
                                          bottomRight:
                                              Radius.circular(isMe ? 4 : 14),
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
                                          if (!isMe) ...[
                                            Text(
                                              senderName,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: primaryPurple,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                          ],
                                          Text(
                                            (msg['noi_dung'] ?? '').toString(),
                                            style: TextStyle(
                                              color: isMe
                                                  ? Colors.white
                                                  : textColor,
                                              fontSize: 14,
                                            ),
                                          ),
                                          if (timeText.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              timeText,
                                              style: TextStyle(
                                                fontSize: 10,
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
            ),
            // Hàng tin nhắn nhanh (rất tiện khi đang trong trận)
            Container(
              color: sheetBg,
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                itemCount: _quickChips.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final chip = _quickChips[idx];
                  return ActionChip(
                    label: Text(chip, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    onPressed: _isSending ? null : () => _send(quickText: chip),
                  );
                },
              ),
            ),
            // Thanh nhập tin nhắn
            Container(
              padding: EdgeInsets.fromLTRB(
                12,
                6,
                12,
                MediaQuery.of(context).padding.bottom + 10,
              ),
              decoration: BoxDecoration(
                color: sheetBg,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Nhắn tin trong phòng...',
                        filled: true,
                        fillColor: bgSoft,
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
                      onTap: _isSending ? null : () => _send(),
                      child: const Padding(
                        padding: EdgeInsets.all(10),
                        child: Icon(
                          Icons.send_rounded,
                          color: Colors.white,
                          size: 19,
                        ),
                      ),
                    ),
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
