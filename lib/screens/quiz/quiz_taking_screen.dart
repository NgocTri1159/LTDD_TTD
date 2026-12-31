import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/exam_model.dart';
import '../../models/game_mode_model.dart';
import '../../models/question_model.dart';
import '../../models/quiz_attempt_model.dart';
import '../../services/bookmark_service.dart';
import '../../services/chat_service.dart';
import '../../services/exam_service.dart';
import '../../services/quiz_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/chat/room_chat_sheet.dart';
import '../../widgets/chat/voice_message_bubble.dart';
import 'quiz_result_screen.dart';

class QuizTakingScreen extends StatefulWidget {
  final ExamModel exam;
  final String? gameModeId;
  final String? roomId;
  final String? roomTitle;

  const QuizTakingScreen({
    super.key,
    required this.exam,
    this.gameModeId,
    this.roomId,
    this.roomTitle,
  });

  @override
  State<QuizTakingScreen> createState() => _QuizTakingScreenState();
}

class _QuizTakingScreenState extends State<QuizTakingScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color bgLight = Color(0xFFF4F6FC);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  final PageController _pageController = PageController();

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  List<QuestionModel> _questions = [];
  QuizAttemptModel? _attempt;

  int _currentIndex = 0;
  final Map<String, Set<String>> _selectedAnswers = {};

  late int _remainingSeconds;
  DateTime? _startedAt;
  Timer? _timer;
  RealtimeChannel? _roomChatChannel;
  RealtimeChannel? _progressChannel;
  int _unreadRoomChat = 0;
  bool _isChatSheetOpen = false;
  bool _hasSubmitted = false;
  final Map<String, Map<String, dynamic>> _opponentProgress = {};

  final List<String> _optionLabels = ['A', 'B', 'C', 'D', 'E', 'F'];

  String get _myUid => FirebaseAuth.instance.currentUser?.uid ?? '';
  String get _myDisplayName {
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final email = user?.email ?? 'Player';
    return email.split('@').first;
  }

  @override
  void initState() {
    super.initState();
    _initQuiz();
    _subscribeRoomChatBadge();
    _subscribeOpponentProgress();
  }

  void _subscribeOpponentProgress() {
    final rid = (widget.roomId ?? '').trim();
    if (rid.isEmpty) return;

    _progressChannel = Supabase.instance.client
        .channel('pvp_progress:$rid')
        .onBroadcast(
          event: 'progress',
          callback: (payload) {
            final uid = (payload['uid'] ?? '').toString();
            if (uid.isEmpty || uid == _myUid || !mounted) return;
            setState(() {
              _opponentProgress[uid] = Map<String, dynamic>.from(payload);
            });
          },
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            _broadcastMyProgress();
          }
        });
  }

  void _broadcastMyProgress({bool finished = false, bool left = false}) {
    if (_progressChannel == null || _myUid.isEmpty) return;
    _progressChannel!.sendBroadcastMessage(
      event: 'progress',
      payload: {
        'uid': _myUid,
        'name': _myDisplayName,
        'currentQuestion': _currentIndex + 1,
        'answeredCount': _answeredCount,
        'totalQuestions': _questions.length,
        'finished': finished,
        'left': left,
      },
    );
  }

  void _subscribeRoomChatBadge() {
    final rid = (widget.roomId ?? '').trim();
    if (rid.isEmpty) return;
    final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    _roomChatChannel = ChatService.subscribeRoomMessages(
      roomId: rid,
      onNewMessage: (msg) {
        if (!mounted || _isChatSheetOpen) return;
        final senderId = msg['nguoi_gui_id']?.toString() ?? '';
        if (senderId == myUid) return;
        setState(() => _unreadRoomChat++);
      },
    );
  }

  Future<void> _openMatchChat() async {
    final rid = (widget.roomId ?? '').trim();
    if (rid.isEmpty) return;
    setState(() {
      _isChatSheetOpen = true;
      _unreadRoomChat = 0;
    });
    await RoomChatSheet.show(
      context,
      roomId: rid,
      roomTitle: widget.roomTitle ?? widget.exam.tieuDe,
      isInMatch: true,
    );
    if (mounted) setState(() => _isChatSheetOpen = false);
  }

  Future<void> _initQuiz() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        ExamService.getExamQuestions(widget.exam.id),
        QuizService.getActiveGameModes(),
      ]);

      final questions = results[0] as List<QuestionModel>;
      final modes = results[1] as List<GameModeModel>;

      if (questions.isEmpty) {
        throw Exception('Đề thi này chưa có câu hỏi nào.');
      }

      String resolvedModeId = widget.gameModeId ?? '';
      if (resolvedModeId.isEmpty) {
        if (modes.isEmpty) {
          throw Exception('Chưa cấu hình chế độ chơi trên hệ thống.');
        }
        final soloMode = modes.firstWhere(
          (m) =>
              m.tenCheDo.toLowerCase().contains('solo') ||
              m.tenCheDo.toLowerCase().contains('luyện'),
          orElse: () => modes.first,
        );
        resolvedModeId = soloMode.id;
      }

      final attempt = await QuizService.startAttempt(
        examId: widget.exam.id,
        gameModeId: resolvedModeId,
      );

      if (!mounted) return;

      final durationSecs = widget.exam.thoiGianLamBaiGiay > 0
          ? widget.exam.thoiGianLamBaiGiay
          : 900;

      setState(() {
        _questions = questions;
        _attempt = attempt;
        _remainingSeconds = durationSecs;
        _startedAt = DateTime.now();
        _isLoading = false;
      });

      _startTimer();
      _broadcastMyProgress();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 0) {
        setState(() => _remainingSeconds--);
      } else {
        _timer?.cancel();
        _submitQuiz();
      }
    });
  }

  String _formatTime(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  int get _answeredCount =>
      _selectedAnswers.values.where((s) => s.isNotEmpty).length;

  Future<void> _confirmSubmit() async {
    final unanswered = _questions.length - _answeredCount;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.task_alt_rounded,
                color: Color(0xFF16A34A),
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Nộp bài thi',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17.5),
            ),
          ],
        ),
        content: Text(
          unanswered > 0
              ? 'Bạn còn $unanswered/${_questions.length} câu chưa chọn đáp án. Bạn vẫn muốn nộp bài chứ?'
              : 'Bạn đã hoàn thành tất cả ${_questions.length} câu hỏi. Xác nhận nộp bài ngay?',
          style: const TextStyle(color: mutedText, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Làm tiếp',
              style: TextStyle(fontWeight: FontWeight.w700, color: mutedText),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF16A34A),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Nộp bài',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _submitQuiz();
    }
  }

  Future<void> _submitQuiz() async {
    if (_isSubmitting || _attempt == null) return;

    _timer?.cancel();
    setState(() => _isSubmitting = true);

    try {
      final timeSpent = _startedAt != null
          ? DateTime.now().difference(_startedAt!).inSeconds
          : (widget.exam.thoiGianLamBaiGiay - _remainingSeconds);

      final questionDetails = _questions.map((q) {
        final selectedIds = _selectedAnswers[q.id]?.toList() ?? <String>[];
        return {
          'cau_hoi_id': q.id,
          'dap_an_da_chon': selectedIds.map((id) => {'dap_an_id': id}).toList(),
        };
      }).toList();

      final result = await QuizService.submitAttempt(
        attemptId: _attempt!.id,
        timeSpentSeconds: timeSpent,
        totalScore: 0,
        correctCount: 0,
        wrongCount: 0,
        totalQuestions: _questions.length,
        questionDetails: questionDetails,
      );

      if (!mounted) return;
      _hasSubmitted = true;
      _broadcastMyProgress(finished: true);

      // Đóng hộp thoại hoặc bảng đang mở (ví dụ hết giờ lúc đang hỏi nộp bài)
      // để màn kết quả thay đúng màn làm bài
      final quizRoute = ModalRoute.of(context);
      if (quizRoute != null) {
        Navigator.of(context).popUntil((route) => route == quizRoute);
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => QuizResultScreen(
            examId: widget.exam.id,
            exam: widget.exam,
            gameModeId: widget.gameModeId,
            examTitle: widget.exam.tieuDe,
            result: result,
            roomId: widget.roomId,
            roomTitle: widget.roomTitle,
            fallbackQuestions: _questions,
            fallbackSelectedAnswers: _selectedAnswers,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<bool> _confirmExit() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.exit_to_app_rounded, color: Color(0xFFDC2626), size: 24),
            SizedBox(width: 10),
            Text(
              'Thoát bài làm?',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17.5),
            ),
          ],
        ),
        content: const Text(
          'Tiến trình làm bài hiện tại sẽ không được lưu nếu bạn thoát ngay bây giờ.',
          style: TextStyle(color: mutedText, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Ở lại',
              style: TextStyle(fontWeight: FontWeight.w700, color: mutedText),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Thoát',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    return shouldExit ?? false;
  }

  void _showQuestionGrid() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkSurface : Colors.white;
    final borderColor = isDark
        ? AppTheme.darkCardBorder
        : const Color(0xFFE4E7F5);
    final textColor = isDark ? AppTheme.darkTextPrimary : darkText;
    final softBg = isDark ? AppTheme.darkBackground : const Color(0xFFF1F4FC);
    final pillBg = isDark
        ? primaryPurple.withValues(alpha: 0.2)
        : const Color(0xFFEEF2FF);

    showModalBottomSheet(
      context: context,
      backgroundColor: sheetBg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppTheme.darkCardBorder
                        : const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Danh sách câu hỏi',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: pillBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Đã làm: $_answeredCount/${_questions.length}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: primaryPurple,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 5,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 1.25,
                        ),
                    itemCount: _questions.length,
                    itemBuilder: (context, index) {
                      final qId = _questions[index].id;
                      final isAnswered =
                          (_selectedAnswers[qId]?.isNotEmpty ?? false);
                      final isCurrent = index == _currentIndex;
                      return InkWell(
                        onTap: () {
                          Navigator.pop(context);
                          _pageController.jumpToPage(index);
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isAnswered ? primaryPurple : softBg,
                            border: isCurrent
                                ? Border.all(
                                    color: const Color(0xFFF59E0B),
                                    width: 2.2,
                                  )
                                : Border.all(
                                    color: isAnswered
                                        ? primaryPurple
                                        : borderColor,
                                  ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${index + 1}',
                            style: TextStyle(
                              color: isAnswered ? Colors.white : textColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(double topPadding) {
    final progress = _questions.isNotEmpty
        ? ((_currentIndex + 1) / _questions.length).clamp(0.0, 1.0)
        : 0.0;
    final bool isLowTime = _remainingSeconds <= 60;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 18),
      decoration: const BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            children: [
              Row(
                children: [
                  InkWell(
                    onTap: () async {
                      final navigator = Navigator.of(context);
                      if (await _confirmExit() && mounted) {
                        navigator.pop();
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          widget.exam.tieuDe,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Câu ${_currentIndex + 1}/${_questions.length}  •  Đã chọn $_answeredCount/${_questions.length}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFDCE0FF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (widget.roomId != null && widget.roomId!.isNotEmpty) ...[
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        InkWell(
                          onTap: _openMatchChat,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              _unreadRoomChat > 0
                                  ? Icons.mark_chat_unread_rounded
                                  : Icons.chat_bubble_outline_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                        if (_unreadRoomChat > 0)
                          Positioned(
                            right: -3,
                            top: -3,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE53935),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.2,
                                ),
                              ),
                              child: Text(
                                _unreadRoomChat > 9 ? '9+' : '$_unreadRoomChat',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 8),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isLowTime
                          ? const Color(0xFFDC2626)
                          : Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.timer_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _formatTime(_remainingSeconds),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  color: const Color(0xFF34D399),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_hasSubmitted && _progressChannel != null) {
      _broadcastMyProgress(left: true);
    }
    ChatService.unsubscribe(_roomChatChannel);
    ChatService.unsubscribe(_progressChannel);
    _pageController.dispose();
    super.dispose();
  }

  Widget _buildOpponentProgressStrip(bool isDark) {
    if (_opponentProgress.isEmpty) return const SizedBox.shrink();

    final opp = _opponentProgress.values.first;
    final oppName = (opp['name'] ?? 'Đối thủ').toString();
    final oppAnswered = (opp['answeredCount'] as num?)?.toInt() ?? 0;
    final oppTotal =
        (opp['totalQuestions'] as num?)?.toInt() ??
        (_questions.isNotEmpty ? _questions.length : 1);
    final oppFinished = opp['finished'] == true;
    final oppLeft = opp['left'] == true;
    final oppRatio = oppTotal > 0
        ? (oppAnswered / oppTotal).clamp(0.0, 1.0)
        : 0.0;

    final Color accentColor = oppLeft
        ? const Color(0xFFEF4444)
        : (oppFinished ? const Color(0xFF16A34A) : const Color(0xFFF59E0B));
    final String statusText = oppLeft
        ? 'Đã rời trận'
        : (oppFinished
              ? 'Đã nộp bài ($oppAnswered/$oppTotal)'
              : 'Đã chọn $oppAnswered/$oppTotal câu');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppTheme.darkCardBorder : const Color(0xFFE4E7F5),
          ),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Row(
            children: [
              Icon(
                oppLeft
                    ? Icons.person_off_rounded
                    : (oppFinished
                          ? Icons.check_circle_rounded
                          : Icons.sports_kabaddi_rounded),
                size: 16,
                color: accentColor,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  oppName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppTheme.darkTextPrimary : darkText,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: oppFinished ? 1.0 : oppRatio,
                    minHeight: 6,
                    backgroundColor: isDark
                        ? AppTheme.darkCardBorder
                        : const Color(0xFFE8EAFA),
                    valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                statusText,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? AppTheme.darkBackground : bgLight;
    final surfaceBg = isDark ? AppTheme.darkSurface : Colors.white;
    final borderColor = isDark
        ? AppTheme.darkCardBorder
        : const Color(0xFFE4E7F5);
    final textColor = isDark ? AppTheme.darkTextPrimary : darkText;
    final subColor = isDark ? AppTheme.darkTextSecondary : mutedText;
    final selectedBg = isDark
        ? primaryPurple.withValues(alpha: 0.22)
        : const Color(0xFFEEF2FF);
    final pillBg = isDark ? AppTheme.darkBackground : const Color(0xFFF1F4FC);
    final buttonBorder = isDark
        ? AppTheme.darkCardBorder
        : const Color(0xFFD5DCF2);

    if (_isLoading) {
      return Scaffold(
        backgroundColor: pageBg,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: primaryPurple),
              const SizedBox(height: 16),
              Text(
                'Đang chuẩn bị đề thi...',
                style: TextStyle(fontWeight: FontWeight.w700, color: textColor),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: pageBg,
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [primaryPurple, darkPurple],
                ),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(28),
                ),
              ),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.exam.tieuDe,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Container(
                    margin: const EdgeInsets.all(24),
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: surfaceBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: Color(0xFFDC2626),
                          size: 42,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryPurple,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _initQuiz,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text(
                            'Thử lại',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final bool isLastQuestion = _currentIndex == _questions.length - 1;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmExit() && mounted) {
          navigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: pageBg,
        body: Column(
          children: [
            _buildHeader(topPadding),
            _buildOpponentProgressStrip(isDark),
            Expanded(
              child: Stack(
                children: [
                  PageView.builder(
                    controller: _pageController,
                    itemCount: _questions.length,
                    onPageChanged: (index) {
                      setState(() => _currentIndex = index);
                      _broadcastMyProgress();
                    },
                    itemBuilder: (context, qIndex) {
                      final question = _questions[qIndex];
                      final answers = question.danhSachDapAn;
                      final selectedSet = _selectedAnswers[question.id] ?? {};

                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Thẻ câu hỏi
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: surfaceBg,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: borderColor,
                                      width: 1.1,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: primaryPurple.withValues(
                                          alpha: isDark ? 0.08 : 0.045,
                                        ),
                                        blurRadius: 14,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: selectedBg,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              'Câu #${qIndex + 1}',
                                              style: TextStyle(
                                                color: isDark
                                                    ? AppTheme.primaryLight
                                                    : primaryPurple,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            question.loaiCauHoi?.tenLoai ??
                                                'Trắc nghiệm một đáp án',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: subColor,
                                            ),
                                          ),
                                          const Spacer(),
                                          ValueListenableBuilder<
                                            List<QuestionModel>
                                          >(
                                            valueListenable: BookmarkService
                                                .instance
                                                .bookmarksNotifier,
                                            builder: (_, _, _) {
                                              final saved = BookmarkService
                                                  .instance
                                                  .isBookmarked(question.id);
                                              return IconButton(
                                                tooltip: saved
                                                    ? 'Bỏ lưu câu hỏi'
                                                    : 'Lưu câu hỏi',
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(),
                                                onPressed: () {
                                                  BookmarkService.instance
                                                      .toggle(question);
                                                },
                                                icon: Icon(
                                                  saved
                                                      ? Icons.bookmark_rounded
                                                      : Icons
                                                            .bookmark_border_rounded,
                                                  size: 21,
                                                  color: saved
                                                      ? const Color(0xFFF59E0B)
                                                      : subColor,
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        question.noiDung,
                                        style: TextStyle(
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w700,
                                          color: textColor,
                                          height: 1.45,
                                        ),
                                      ),
                                      if (question.amThanhUrl != null &&
                                          question.amThanhUrl!
                                              .trim()
                                              .isNotEmpty) ...[
                                        const SizedBox(height: 14),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 10,
                                          ),
                                          decoration: BoxDecoration(
                                            color: selectedBg,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color: borderColor,
                                            ),
                                          ),
                                          child: VoiceMessageBubble(
                                            key: ValueKey(
                                              'q_audio_${question.id}',
                                            ),
                                            url: question.amThanhUrl!.trim(),
                                            durationSeconds: 30,
                                            isMe: false,
                                            primaryColor: isDark
                                                ? AppTheme.primaryLight
                                                : primaryPurple,
                                            textColor: textColor,
                                            subColor: subColor,
                                            label: 'Nghe âm thanh câu hỏi',
                                            expand: true,
                                          ),
                                        ),
                                      ],
                                      if (question.hinhAnhUrl != null &&
                                          question.hinhAnhUrl!
                                              .trim()
                                              .isNotEmpty) ...[
                                        const SizedBox(height: 14),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: Container(
                                            width: double.infinity,
                                            color: pageBg,
                                            child: Image.network(
                                              question.hinhAnhUrl!,
                                              height: 190,
                                              fit: BoxFit.contain,
                                              errorBuilder: (_, _, _) =>
                                                  const SizedBox.shrink(),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),

                                // Danh sách đáp án
                                ...List.generate(answers.length, (optIndex) {
                                  final answer = answers[optIndex];
                                  final isSelected = selectedSet.contains(
                                    answer.id,
                                  );
                                  final label = optIndex < _optionLabels.length
                                      ? _optionLabels[optIndex]
                                      : '${optIndex + 1}';

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: InkWell(
                                      onTap: () {
                                        setState(() {
                                          _selectedAnswers[question.id] = {
                                            answer.id,
                                          };
                                        });
                                        _broadcastMyProgress();
                                      },
                                      borderRadius: BorderRadius.circular(16),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 160,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 15,
                                          vertical: 14,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? selectedBg
                                              : surfaceBg,
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          border: Border.all(
                                            color: isSelected
                                                ? (isDark
                                                      ? AppTheme.primaryLight
                                                      : primaryPurple)
                                                : borderColor,
                                            width: isSelected ? 1.8 : 1.1,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: primaryPurple.withValues(
                                                alpha: isDark ? 0.06 : 0.03,
                                              ),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 34,
                                              height: 34,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: isSelected
                                                    ? primaryPurple
                                                    : pillBg,
                                              ),
                                              child: Text(
                                                label,
                                                style: TextStyle(
                                                  color: isSelected
                                                      ? Colors.white
                                                      : (isDark
                                                            ? AppTheme
                                                                  .primaryLight
                                                            : primaryPurple),
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              child: Text(
                                                answer.noiDung,
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: isSelected
                                                      ? FontWeight.w700
                                                      : FontWeight.w600,
                                                  color: textColor,
                                                  height: 1.35,
                                                ),
                                              ),
                                            ),
                                            if (isSelected) ...[
                                              const SizedBox(width: 8),
                                              Icon(
                                                Icons.check_circle_rounded,
                                                color: isDark
                                                    ? AppTheme.primaryLight
                                                    : primaryPurple,
                                                size: 21,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  if (_isSubmitting)
                    Container(
                      color: Colors.black26,
                      child: const Center(
                        child: CircularProgressIndicator(color: primaryPurple),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: surfaceBg,
            border: Border(top: BorderSide(color: borderColor)),
            boxShadow: [
              BoxShadow(
                color: primaryPurple.withValues(alpha: isDark ? 0.08 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: SafeArea(
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: textColor,
                          side: BorderSide(color: buttonBorder),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _currentIndex > 0
                            ? () => _pageController.previousPage(
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeInOut,
                              )
                            : null,
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text(
                          'Câu trước',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    InkWell(
                      onTap: _showQuestionGrid,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: selectedBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: buttonBorder),
                        ),
                        child: Icon(
                          Icons.grid_view_rounded,
                          color: isDark ? AppTheme.primaryLight : primaryPurple,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isLastQuestion
                              ? const Color(0xFF16A34A)
                              : primaryPurple,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _isSubmitting
                            ? null
                            : () {
                                if (!isLastQuestion) {
                                  _pageController.nextPage(
                                    duration: const Duration(milliseconds: 250),
                                    curve: Curves.easeInOut,
                                  );
                                } else {
                                  _confirmSubmit();
                                }
                              },
                        icon: Icon(
                          isLastQuestion
                              ? Icons.check_circle_outline_rounded
                              : Icons.arrow_forward_rounded,
                          size: 18,
                        ),
                        label: Text(
                          isLastQuestion ? 'Nộp bài' : 'Câu tiếp',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
