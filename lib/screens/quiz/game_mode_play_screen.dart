import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../controllers/game_mode_engine.dart';
import '../../models/game_mode_model.dart';
import '../../models/question_model.dart';
import '../../theme/app_theme.dart';

class GameModePlayScreen extends StatefulWidget {
  final GameModeType modeType;
  final List<QuestionModel> questions;
  final String? opponentName;

  const GameModePlayScreen({
    super.key,
    required this.modeType,
    required this.questions,
    this.opponentName,
  });

  @override
  State<GameModePlayScreen> createState() => _GameModePlayScreenState();
}

class _GameModePlayScreenState extends State<GameModePlayScreen> {
  late final GameModeEngine _engine;
  Timer? _timer;
  double _remainingSeconds = 10;
  int _totalSeconds = 10;

  int? _selectedOptionIndex;
  bool _isRevealing = false;

  @override
  void initState() {
    super.initState();
    _engine = GameModeEngine(
      config: GameModeConfig.fromType(widget.modeType),
      rawQuestions: widget.questions,
      opponentName: widget.opponentName ?? 'Đối thủ #204',
    );
    if (_engine.questions.isNotEmpty) {
      _startQuestionTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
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

    final delayMs =
        _engine.config.type == GameModeType.luyenTap ? 1600 : 1100;
    await Future.delayed(Duration(milliseconds: delayMs));
    if (!mounted) return;

    setState(() {
      _engine.submitAnswer(
        selectedIndex: index,
        remainingSeconds: _remainingSeconds,
        totalSeconds: _totalSeconds,
      );
    });

    if (_engine.isGameOver) {
      _showResultDialog();
    } else {
      _startQuestionTimer();
    }
  }

  void _showResultDialog() {
    final mode = _engine.config;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(mode.icon, color: mode.color, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                mode.type == GameModeType.dauTruong1vs1
                    ? _engine.duelOutcomeTitle
                    : 'Kết quả ${mode.title}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_engine.endReason != null) ...[
              Text(
                _engine.endReason!,
                style: const TextStyle(color: AppTheme.textSecondary),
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
            if (mode.type == GameModeType.dauTruong1vs1)
              _resultStatRow(
                'Điểm ${_engine.opponentName}',
                '${_engine.opponentScore} điểm',
              ),
            if (mode.type == GameModeType.dauDoi) ...[
              const Divider(height: 20),
              const Text(
                'Bảng xếp hạng đội:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              ..._engine.teams.asMap().entries.map((entry) {
                final rank = entry.key + 1;
                final team = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('#$rank ${team.teamName}'),
                      Text(
                        '${team.score} đ',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: mode.color,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            child: const Text('Hoàn tất'),
          ),
        ],
      ),
    );
  }

  Widget _resultStatRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.textSecondary)),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  /// Header riêng biệt cho từng chế độ chơi
  Widget _buildModeStatusBanner() {
    switch (widget.modeType) {
      case GameModeType.chopNhoang:
        final speedBonusPercent = _totalSeconds > 0
            ? ((_remainingSeconds / _totalSeconds) * 100).clamp(0, 100).round()
            : 0;
        return _bannerBox(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: Color(0xFFF59E0B)),
                  const SizedBox(width: 6),
                  Text(
                    'Thưởng tốc độ: +$speedBonusPercent%',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFD97706),
                    ),
                  ),
                ],
              ),
              Text(
                '${_engine.score} điểm',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
        );

      case GameModeType.trieuPhu:
        final targetIdx = _engine.currentIndex
            .clamp(0, GameModeEngine.milestoneLadder.length - 1);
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
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primary,
                    ),
                  ),
                  Text(
                    'Bảo toàn: ${_engine.safeMilestoneScore} đ',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.success,
                      fontSize: 12.5,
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
                              _showResultDialog();
                            } else {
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
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${_engine.score} đ',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.error.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'VS',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: AppTheme.error,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _engine.opponentName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${_engine.opponentScore} đ',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_engine.lastRoundDuelNote != null) ...[
                const SizedBox(height: 6),
                Text(
                  _engine.lastRoundDuelNote!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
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
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(
                      alive
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: alive ? AppTheme.error : AppTheme.textSecondary,
                      size: 24,
                    ),
                  );
                }),
              ),
              Text(
                '${_engine.score} điểm',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppTheme.primary,
                ),
              ),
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
                  padding:
                      const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                  decoration: BoxDecoration(
                    color: isMyTeam
                        ? AppTheme.primary.withValues(alpha: 0.12)
                        : AppTheme.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isMyTeam ? AppTheme.primary : AppTheme.cardBorder,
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
                          fontWeight:
                              isMyTeam ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${team.score} đ',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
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
              Text(
                'Chuỗi đúng: ${_engine.streak} • +${_engine.rankPoints} RP',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF7C3AED),
                ),
              ),
              Text(
                '${_engine.score} điểm',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
        );

      case GameModeType.luyenTap:
        return _bannerBox(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Tự do • Không giới hạn thời gian',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0284C7),
                ),
              ),
              Text(
                'Đúng: ${_engine.correctCount}/${_engine.questions.length}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        );

      case GameModeType.thiThu:
        return _bannerBox(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Thi thử tính giờ chuẩn',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                '${_engine.score} điểm',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _bannerBox({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.cardBorder),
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
    return OutlinedButton.icon(
      onPressed: used || _isRevealing ? null : onTap,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: Icon(icon, size: 16),
      label: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_engine.questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(_engine.config.title)),
        body: const Center(child: Text('Chưa có câu hỏi cho chế độ này.')),
      );
    }

    final question = _engine.currentQuestion;
    final double progress = _totalSeconds > 0
        ? (_remainingSeconds / _totalSeconds).clamp(0.0, 1.0)
        : 1.0;
    const optionLabels = ['A', 'B', 'C', 'D', 'E', 'F'];

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: _engine.config.color,
        foregroundColor: Colors.white,
        title: Text(
          '${_engine.config.title} (${_engine.currentIndex + 1}/${_engine.questions.length})',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildModeStatusBanner(),
                const SizedBox(height: 12),

                // Thanh đếm ngược thời gian (chỉ hiện ở các chế độ có giới hạn giờ)
                if (_engine.config.hasTimeLimit) ...[
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 8,
                            backgroundColor: AppTheme.cardBorder,
                            color: progress > 0.3
                                ? _engine.config.color
                                : AppTheme.error,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${_remainingSeconds.toStringAsFixed(1)}s',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: progress > 0.3
                              ? AppTheme.textPrimary
                              : AppTheme.error,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],

                // Thẻ câu hỏi
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.cardBorder),
                  ),
                  child: Text(
                    question.noiDung,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      height: 1.45,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Danh sách đáp án
                ...List.generate(question.danhSachDapAn.length, (i) {
                  if (_engine.hiddenAnswerIndices.contains(i)) {
                    return const SizedBox.shrink();
                  }

                  final answer = question.danhSachDapAn[i];
                  final label =
                      i < optionLabels.length ? optionLabels[i] : '${i + 1}';
                  final pollPct = _engine.audiencePercentages?[i];

                  Color borderColor = AppTheme.cardBorder;
                  Color bgColor = Colors.white;

                  if (_isRevealing) {
                    if (answer.laDung) {
                      borderColor = AppTheme.success;
                      bgColor = AppTheme.success.withValues(alpha: 0.12);
                    } else if (_selectedOptionIndex == i) {
                      borderColor = AppTheme.error;
                      bgColor = AppTheme.error.withValues(alpha: 0.12);
                    }
                  }

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: _isRevealing ? null : () => _handleAnswer(i),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: borderColor, width: 1.5),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 15,
                              backgroundColor:
                                  _engine.config.color.withValues(alpha: 0.12),
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _engine.config.color,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                answer.noiDung,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (pollPct != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      AppTheme.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '$pollPct%',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primary,
                                  ),
                                ),
                              ),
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
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0EA5E9).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFF0EA5E9).withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.lightbulb_outline_rounded,
                          color: Color(0xFF0284C7),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            question.giaiThich!,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: AppTheme.textPrimary,
                              height: 1.4,
                            ),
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
    );
  }
}