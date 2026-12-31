import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import '../../controllers/game_mode_engine.dart';
import '../../models/game_mode_model.dart';
import '../../models/question_model.dart';
import '../../services/room_game_sync.dart';
import '../../widgets/chat/room_chat_sheet.dart';
import 'quiz_review_screen.dart';

class GameModePlayScreen extends StatefulWidget {
  final GameModeType modeType;
  final List<QuestionModel> questions;
  final String? opponentName;
  final String? quizId;
  final String? quizTitle;
  final String? subjectName;

  /// Có roomId: thi cùng người thật trong phòng
  final String? roomId;
  final String? roomTitle;
  final List<Map<String, String>> roomPlayers;

  const GameModePlayScreen({
    super.key,
    required this.modeType,
    required this.questions,
    this.opponentName,
    this.quizId,
    this.quizTitle,
    this.subjectName,
    this.roomId,
    this.roomTitle,
    this.roomPlayers = const [],
  });

  @override
  State<GameModePlayScreen> createState() => _GameModePlayScreenState();
}

class _GameModePlayScreenState extends State<GameModePlayScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color bgLight = Color(0xFFF4F6FC);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  late final GameModeEngine _engine;
  Timer? _timer;
  double _remainingSeconds = 10;
  int _totalSeconds = 10;

  int? _selectedOptionIndex;
  bool _isRevealing = false;
  RoomGameSync? _room;

  bool get _isTeamMode => widget.modeType == GameModeType.dauDoi;

  @override
  void initState() {
    super.initState();
    final roomId = (widget.roomId ?? '').trim();
    final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final inRoom = roomId.isNotEmpty && myUid.isNotEmpty;
    _engine = GameModeEngine(
      config: GameModeConfig.fromType(widget.modeType),
      rawQuestions: widget.questions,
      opponentName: widget.opponentName ?? 'Đối thủ #204',
      simulateOpponents: !inRoom,
    );
    if (inRoom) {
      _room =
          RoomGameSync(
              roomId: roomId,
              myUid: myUid,
              players: widget.roomPlayers,
            )
            ..addListener(_onRoomChanged)
            ..start();
    }
    if (_engine.questions.isNotEmpty) {
      _startQuestionTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _room?.removeListener(_onRoomChanged);
    _room?.dispose();
    super.dispose();
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  void _reportToRoom() {
    _room?.update(
      score: _engine.score,
      correct: _engine.correctCount,
      answered: _engine.isGameOver
          ? _engine.questions.length
          : _engine.currentIndex,
      finished: _engine.isGameOver,
    );
  }

  /// Đóng hộp thoại hoặc bảng chat đang mở trên màn chơi.
  void _closeOverlays() {
    final route = ModalRoute.of(context);
    if (route != null) {
      Navigator.of(context).popUntil((r) => r == route);
    }
  }

  void _startQuestionTimer() {
    _timer?.cancel();
    _selectedOptionIndex = null;
    _isRevealing = false;

    if (!_engine.config.hasTimeLimit) {
      _totalSeconds = 0;
      _remainingSeconds = 0;
      return;
    }

    _totalSeconds = _engine.secondsForCurrentQuestion;
    _remainingSeconds = _totalSeconds.toDouble();

    _timer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (!mounted) return;
      setState(() {
        _remainingSeconds -= 0.1;
        if (_remainingSeconds <= 0) {
          _remainingSeconds = 0;
          timer.cancel();
          _handleAnswer(null);
        }
      });
    });
  }

  Future<void> _handleAnswer(int? index) async {
    if (_isRevealing || _engine.isGameOver) return;
    _timer?.cancel();

    setState(() {
      _selectedOptionIndex = index;
      _isRevealing = true;
    });

    final delayMs = _engine.config.type == GameModeType.luyenTap ? 1600 : 1100;
    await Future.delayed(Duration(milliseconds: delayMs));
    if (!mounted) return;

    setState(() {
      _engine.submitAnswer(
        selectedIndex: index,
        remainingSeconds: _remainingSeconds,
        totalSeconds: _totalSeconds,
      );
    });
    _reportToRoom();

    if (_engine.isGameOver) {
      _showResultDialog();
    } else {
      _startQuestionTimer();
    }
  }

  Future<void> _confirmExit() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.exit_to_app_rounded, color: Color(0xFFDC2626), size: 24),
            SizedBox(width: 10),
            Text(
              'Thoát màn chơi?',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
          ],
        ),
        content: const Text(
          'Tiến trình và điểm số của lượt chơi hiện tại sẽ không được lưu lại.',
          style: TextStyle(color: mutedText, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Tiếp tục chơi',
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

    if (shouldExit == true && mounted) {
      Navigator.pop(context);
    }
  }

  void _openQuizReview() {
    final targetQuizId = (widget.quizId ?? '').trim();
    if (targetQuizId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Không tìm thấy mã bộ đề để gửi đánh giá.'),
          backgroundColor: const Color(0xFFE53935),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuizReviewScreen(
          quizId: targetQuizId,
          quizTitle: (widget.quizTitle ?? '').trim().isNotEmpty
              ? widget.quizTitle!.trim()
              : _engine.config.title,
          subjectName: widget.subjectName,
          totalQuestions: _engine.questions.length,
        ),
      ),
    );
  }

  void _showResultDialog() {
    final mode = _engine.config;
    final room = _room;
    _closeOverlays();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        scrollable: true,
        contentPadding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
        title: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: mode.color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(mode.icon, color: mode.color, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                mode.type == GameModeType.dauTruong1vs1 && room == null
                    ? _engine.duelOutcomeTitle
                    : 'Kết quả ${mode.title}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17.5,
                  color: darkText,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_engine.endReason != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: bgLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _engine.endReason!,
                  style: const TextStyle(
                    color: mutedText,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            _resultStatRow('Điểm của bạn', '${_engine.score} điểm'),
            _resultStatRow(
              'Số câu đúng',
              '${_engine.correctCount}/${_engine.questions.length}',
            ),
            if (mode.type == GameModeType.xepHang)
              _resultStatRow('Điểm hạng (RP)', '+${_engine.rankPoints} RP'),
            if (mode.type == GameModeType.dauTruong1vs1 && room == null)
              _resultStatRow(
                'Điểm ${_engine.opponentName}',
                '${_engine.opponentScore} điểm',
              ),
            if (mode.type == GameModeType.dauDoi && room == null) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(height: 1, color: Color(0xFFECEFF9)),
              ),
              const Text(
                'Bảng xếp hạng đội',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: darkText,
                ),
              ),
              const SizedBox(height: 8),
              ..._engine.teams.asMap().entries.map((entry) {
                final rank = entry.key + 1;
                final team = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '#$rank ${team.teamName}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: darkText,
                        ),
                      ),
                      Text(
                        '${team.score} đ',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: primaryPurple,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
            if (room != null) ...[
              const SizedBox(height: 12),
              // Cập nhật tiếp khi người khác chơi xong
              ListenableBuilder(
                listenable: room,
                builder: (_, _) => _roomBoard(room, showOutcome: true),
              ),
            ],
          ],
        ),
        actions: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryPurple,
                  side: const BorderSide(color: Color(0xFFC7D2FE), width: 1.5),
                  backgroundColor: const Color(0xFFEEF2FF),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _openQuizReview,
                icon: const Icon(
                  Icons.star_rate_rounded,
                  color: Color(0xFFF59E0B),
                  size: 20,
                ),
                label: const Text(
                  'Đánh giá bộ đề',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: mode.color,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pop(context);
                },
                child: const Text(
                  'Hoàn tất',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _roomBoard(RoomGameSync room, {bool showOutcome = false}) {
    final total = _engine.questions.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showOutcome) ...[
          Text(
            room.outcome(teamMode: _isTeamMode),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: primaryPurple,
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (_isTeamMode) ...[
          Row(
            children: [
              for (var i = 0; i < 2; i++)
                Expanded(
                  child: Text(
                    '${RoomGameSync.teamNames[i]}'
                    '${room.me.team == i ? ' (Bạn)' : ''}: '
                    '${room.teamScore(i)} đ',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: darkText,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        for (final p in room.ranking)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${p.uid == room.myUid ? 'Bạn' : p.name}'
                    '${_isTeamMode ? ' • ${RoomGameSync.teamNames[p.team]}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: p.uid == room.myUid
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: darkText,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  p.quit
                      ? 'Đã rời • ${p.score} đ'
                      : (p.finished
                            ? 'Xong • ${p.score} đ'
                            : '${p.answered}/$total • ${p.score} đ'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: primaryPurple,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _resultStatRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: mutedText,
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: darkText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(double topPadding) {
    final mode = _engine.config;
    final currentStep = _engine.currentIndex + 1;
    final totalSteps = _engine.questions.length;
    final double quizProgress = totalSteps > 0
        ? (currentStep / totalSteps).clamp(0.0, 1.0)
        : 0.0;
    final double timerProgress = _totalSeconds > 0
        ? (_remainingSeconds / _totalSeconds).clamp(0.0, 1.0)
        : 1.0;
    final bool isLowTime = mode.hasTimeLimit && timerProgress <= 0.3;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [primaryPurple, darkPurple],
        ),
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
                    onTap: _confirmExit,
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
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(mode.icon, color: Colors.white, size: 17),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                mode.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Câu $currentStep / $totalSteps',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFDCE0FF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (_room != null) ...[
                    IconButton(
                      tooltip: 'Chat phòng thi',
                      onPressed: () => RoomChatSheet.show(
                        context,
                        roomId: widget.roomId!.trim(),
                        roomTitle: widget.roomTitle ?? mode.title,
                        isInMatch: true,
                      ),
                      icon: const Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (mode.hasTimeLimit)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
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
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${_remainingSeconds.toStringAsFixed(1)}s',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.all_inclusive_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'Tự do',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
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
                  value: mode.hasTimeLimit ? timerProgress : quizProgress,
                  minHeight: 7,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  color: isLowTime
                      ? const Color(0xFFFCA5A5)
                      : const Color(0xFF34D399),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Banner trạng thái riêng biệt cho từng chế độ chơi
  Widget _buildModeStatusBanner() {
    if (_room != null &&
        (widget.modeType == GameModeType.dauTruong1vs1 || _isTeamMode)) {
      return const SizedBox.shrink();
    }
    switch (widget.modeType) {
      case GameModeType.chopNhoang:
        final speedBonusPercent = _totalSeconds > 0
            ? ((_remainingSeconds / _totalSeconds) * 100).clamp(0, 100).round()
            : 0;
        return _bannerBox(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.bolt_rounded,
                      color: Color(0xFFD97706),
                      size: 17,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Thưởng tốc độ: +$speedBonusPercent%',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: Color(0xFFD97706),
                      ),
                    ),
                  ],
                ),
              ),
              _scorePill('${_engine.score} điểm'),
            ],
          ),
        );

      case GameModeType.trieuPhu:
        final targetIdx = _engine.currentIndex.clamp(
          0,
          GameModeEngine.milestoneLadder.length - 1,
        );
        final targetScore = GameModeEngine.milestoneLadder[targetIdx];
        return _bannerBox(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Mốc câu ${_engine.currentIndex + 1}: $targetScore đ',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: primaryPurple,
                      fontSize: 13.5,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Bảo toàn: ${_engine.safeMilestoneScore} đ',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF16A34A),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _lifelineButton(
                      label: '50:50',
                      icon: Icons.filter_2_rounded,
                      used: _engine.usedFiftyFifty,
                      onTap: () => setState(_engine.activateFiftyFifty),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _lifelineButton(
                      label: 'Khán giả',
                      icon: Icons.bar_chart_rounded,
                      used: _engine.usedAudiencePoll,
                      onTap: () => setState(_engine.activateAudiencePoll),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _lifelineButton(
                      label: 'Đổi câu',
                      icon: Icons.swap_horiz_rounded,
                      used: _engine.usedSkipQuestion,
                      onTap: () {
                        setState(() {
                          if (_engine.activateSkipQuestion()) {
                            if (_engine.isGameOver) {
                              _reportToRoom();
                              _showResultDialog();
                            } else {
                              _reportToRoom();
                              _startQuestionTimer();
                            }
                          }
                        });
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

      case GameModeType.dauTruong1vs1:
        return _bannerBox(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _engine.playerName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: mutedText,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_engine.score} đ',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: primaryPurple,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'VS',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _engine.opponentName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: mutedText,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_engine.opponentScore} đ',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_engine.lastRoundDuelNote != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: bgLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _engine.lastRoundDuelNote!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: mutedText,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );

      case GameModeType.sinhTon:
        return _bannerBox(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: List.generate(_engine.maxLives, (i) {
                  final alive = i < _engine.lives;
                  return Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: Icon(
                      alive
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: alive
                          ? const Color(0xFFDC2626)
                          : const Color(0xFFCBD5E1),
                      size: 24,
                    ),
                  );
                }),
              ),
              _scorePill('${_engine.score} điểm'),
            ],
          ),
        );

      case GameModeType.dauDoi:
        return _bannerBox(
          child: Row(
            children: _engine.teams.asMap().entries.map((entry) {
              final rank = entry.key + 1;
              final team = entry.value;
              final isMyTeam = team.teamId == _engine.myTeamId;
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isMyTeam ? const Color(0xFFEEF2FF) : bgLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isMyTeam ? primaryPurple : const Color(0xFFE4E7F5),
                      width: isMyTeam ? 1.4 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '#$rank ${team.teamName.split(' ').take(2).join(' ')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isMyTeam ? primaryPurple : mutedText,
                          fontWeight: isMyTeam
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${team.score} đ',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: darkText,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        );

      case GameModeType.xepHang:
        return _bannerBox(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3E8FF),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  'Chuỗi đúng: ${_engine.streak} • +${_engine.rankPoints} RP',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: Color(0xFF7C3AED),
                  ),
                ),
              ),
              _scorePill('${_engine.score} điểm'),
            ],
          ),
        );

      case GameModeType.luyenTap:
        return _bannerBox(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Text(
                  'Tự do • Xem giải thích ngay',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: Color(0xFF0284C7),
                  ),
                ),
              ),
              _scorePill(
                'Đúng: ${_engine.correctCount}/${_engine.questions.length}',
              ),
            ],
          ),
        );

      case GameModeType.thiThu:
        return _bannerBox(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.assignment_turned_in_rounded,
                    color: primaryPurple,
                    size: 18,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Thi thử tính giờ chuẩn',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: darkText,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
              _scorePill('${_engine.score} điểm'),
            ],
          ),
        );
    }
  }

  Widget _scorePill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 13.5,
          color: primaryPurple,
        ),
      ),
    );
  }

  Widget _bannerBox({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE4E7F5)),
        boxShadow: [
          BoxShadow(
            color: primaryPurple.withValues(alpha: 0.045),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _lifelineButton({
    required String label,
    required IconData icon,
    required bool used,
    required VoidCallback onTap,
  }) {
    final disabled = used || _isRevealing;
    return OutlinedButton.icon(
      onPressed: disabled ? null : onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: primaryPurple,
        side: BorderSide(
          color: disabled ? const Color(0xFFE2E8F0) : const Color(0xFFC7D2FE),
        ),
        backgroundColor: disabled
            ? const Color(0xFFF8FAFC)
            : const Color(0xFFEEF2FF),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      icon: Icon(icon, size: 16),
      label: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    if (_engine.questions.isEmpty) {
      return Scaffold(
        backgroundColor: bgLight,
        body: Column(
          children: [
            _buildHeader(topPadding),
            Expanded(
              child: Center(
                child: Container(
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE4E7F5)),
                  ),
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.quiz_outlined,
                        size: 46,
                        color: Color(0xFFA5B4FC),
                      ),
                      SizedBox(height: 10),
                      Text(
                        'Chưa có câu hỏi cho chế độ này.',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: darkText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final question = _engine.currentQuestion;
    const optionLabels = ['A', 'B', 'C', 'D', 'E', 'F'];

    return Scaffold(
      backgroundColor: bgLight,
      body: Column(
        children: [
          _buildHeader(topPadding),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildModeStatusBanner(),
                      // 1vs1 và đấu đội trong phòng chỉ dùng bảng điểm thật
                      if (_room != null) ...[
                        const SizedBox(height: 10),
                        _bannerBox(child: _roomBoard(_room!)),
                      ],
                      const SizedBox(height: 14),

                      // Thẻ câu hỏi chính
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: const Color(0xFFE4E7F5),
                            width: 1.1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: primaryPurple.withValues(alpha: 0.045),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEEF2FF),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'Câu #${_engine.currentIndex + 1}',
                                    style: const TextStyle(
                                      color: primaryPurple,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  question.loaiCauHoi?.tenLoai ?? 'Trắc nghiệm',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: mutedText,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              question.noiDung,
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                height: 1.45,
                                color: darkText,
                              ),
                            ),
                            if (question.hinhAnhUrl != null &&
                                question.hinhAnhUrl!.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  width: double.infinity,
                                  color: bgLight,
                                  child: Image.network(
                                    question.hinhAnhUrl!,
                                    height: 180,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => const Padding(
                                      padding: EdgeInsets.all(16),
                                      child: Text(
                                        'Không thể tải hình ảnh câu hỏi',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: mutedText),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Danh sách đáp án
                      ...List.generate(question.danhSachDapAn.length, (i) {
                        if (_engine.hiddenAnswerIndices.contains(i)) {
                          return const SizedBox.shrink();
                        }

                        final answer = question.danhSachDapAn[i];
                        final label = i < optionLabels.length
                            ? optionLabels[i]
                            : '${i + 1}';
                        final pollPct = _engine.audiencePercentages?[i];
                        final bool isSelected = _selectedOptionIndex == i;

                        Color borderColor = const Color(0xFFE4E7F5);
                        Color bgColor = Colors.white;
                        Color badgeBg = const Color(0xFFF1F4FC);
                        Color badgeText = primaryPurple;
                        IconData? statusIcon;
                        Color? statusColor;

                        if (_isRevealing) {
                          if (answer.laDung) {
                            borderColor = const Color(0xFF16A34A);
                            bgColor = const Color(0xFFECFDF5);
                            badgeBg = const Color(0xFF16A34A);
                            badgeText = Colors.white;
                            statusIcon = Icons.check_circle_rounded;
                            statusColor = const Color(0xFF16A34A);
                          } else if (isSelected) {
                            borderColor = const Color(0xFFDC2626);
                            bgColor = const Color(0xFFFEF2F2);
                            badgeBg = const Color(0xFFDC2626);
                            badgeText = Colors.white;
                            statusIcon = Icons.cancel_rounded;
                            statusColor = const Color(0xFFDC2626);
                          }
                        } else if (isSelected) {
                          borderColor = primaryPurple;
                          bgColor = const Color(0xFFEEF2FF);
                          badgeBg = primaryPurple;
                          badgeText = Colors.white;
                        }

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            onTap: _isRevealing ? null : () => _handleAnswer(i),
                            borderRadius: BorderRadius.circular(16),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 15,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: bgColor,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: primaryPurple.withValues(
                                      alpha: 0.03,
                                    ),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: badgeBg,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Text(
                                      label,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                        color: badgeText,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      answer.noiDung,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w600,
                                        color: darkText,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                  if (pollPct != null) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEEF2FF),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '$pollPct%',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: primaryPurple,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (statusIcon != null) ...[
                                    const SizedBox(width: 8),
                                    Icon(
                                      statusIcon,
                                      color: statusColor,
                                      size: 22,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      }),

                      // Hiển thị giải thích chi tiết trong chế độ Luyện Tập
                      if (_isRevealing &&
                          _engine.config.type == GameModeType.luyenTap &&
                          question.giaiThich != null &&
                          question.giaiThich!.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F9FF),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFBAE6FD)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.lightbulb_rounded,
                                color: Color(0xFF0284C7),
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Giải thích đáp án',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF0369A1),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      question.giaiThich!,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: darkText,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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
}
