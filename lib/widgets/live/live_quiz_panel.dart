import 'package:material_ui/material_ui.dart';

import '../../models/exam_model.dart';
import '../../models/game_mode_model.dart';
import '../../models/question_model.dart';
import '../../services/exam_service.dart';
import '../chat/voice_message_bubble.dart';

/// Kết quả chọn bộ đề + chế độ chơi từ chủ phòng Live.
class LiveQuizSelection {
  final ExamModel exam;
  final GameModeConfig mode;

  const LiveQuizSelection({
    required this.exam,
    required this.mode,
  });
}

/// Dữ liệu điểm và tiến độ chơi Quiz của một thành viên trong phòng Live.
class LiveQuizScoreEntry {
  final String peerId;
  final String name;
  final int score;
  final int correct;
  final int answered;
  final int total;
  final int lives;
  final bool eliminated;
  final bool finished;

  const LiveQuizScoreEntry({
    required this.peerId,
    required this.name,
    this.score = 0,
    required this.correct,
    required this.answered,
    required this.total,
    this.lives = 3,
    this.eliminated = false,
    this.finished = false,
  });
}

/// Danh sách các chế độ chơi hỗ trợ trực tiếp trong phòng Live.
const List<GameModeType> kLiveSupportedModes = [
  GameModeType.luyenTap,
  GameModeType.chopNhoang,
  GameModeType.sinhTon,
  GameModeType.dauTruong1vs1,
  GameModeType.thiThu,
];

/// Bottom sheet để chủ phòng Live chọn **Chế độ chơi** và **Bộ đề**.
class LiveQuizPickerSheet extends StatefulWidget {
  final GameModeType initialMode;
  final void Function(LiveQuizSelection selection) onSelect;

  const LiveQuizPickerSheet({
    super.key,
    this.initialMode = GameModeType.chopNhoang,
    required this.onSelect,
  });

  static Future<LiveQuizSelection?> show(
    BuildContext context, {
    GameModeType initialMode = GameModeType.chopNhoang,
  }) {
    return showModalBottomSheet<LiveQuizSelection>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1B1F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => LiveQuizPickerSheet(
        initialMode: initialMode,
        onSelect: (selection) => Navigator.pop(ctx, selection),
      ),
    );
  }

  @override
  State<LiveQuizPickerSheet> createState() => _LiveQuizPickerSheetState();
}

class _LiveQuizPickerSheetState extends State<LiveQuizPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  late GameModeType _selectedModeType;
  List<ExamModel> _exams = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedModeType = kLiveSupportedModes.contains(widget.initialMode)
        ? widget.initialMode
        : GameModeType.chopNhoang;
    _loadExams();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadExams() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ExamService.getPublishedExams(limit: 40);
      if (!mounted) return;
      setState(() {
        _exams = list.where((e) => (e.soLuongCauHoi ?? 0) > 0).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  List<ExamModel> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _exams;
    return _exams.where((e) {
      final title = e.tieuDe.toLowerCase();
      final subj = (e.tenMonHoc ?? '').toLowerCase();
      return title.contains(q) || subj.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    final selectedMode = GameModeConfig.fromType(_selectedModeType);

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.5,
        maxChildSize: 0.94,
        builder: (_, scrollCtrl) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF565CEB).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.sports_esports_rounded,
                        color: Color(0xFF818CF8),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Chơi Quiz cùng phòng Live',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '1. Chọn chế độ chơi  •  2. Chọn bộ đề để bắt đầu',
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ),

              // Bộ chọn chế độ chơi cho chủ phòng
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 2, 16, 8),
                child: Text(
                  'Chế độ chơi',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox(
                height: 76,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: kLiveSupportedModes.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final mode = GameModeConfig.fromType(kLiveSupportedModes[idx]);
                    final isSelected = mode.type == _selectedModeType;
                    final timeText = mode.hasTimeLimit &&
                            mode.defaultSecondsPerQuestion > 0
                        ? '${mode.defaultSecondsPerQuestion}s/câu'
                        : 'Tự do';

                    return InkWell(
                      onTap: () =>
                          setState(() => _selectedModeType = mode.type),
                      borderRadius: BorderRadius.circular(14),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 128,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? mode.color.withValues(alpha: 0.22)
                              : const Color(0xFF24262D),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected
                                ? mode.color
                                : Colors.white.withValues(alpha: 0.08),
                            width: isSelected ? 1.6 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  mode.icon,
                                  color: isSelected
                                      ? mode.color
                                      : Colors.white70,
                                  size: 18,
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    timeText,
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.white60,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            Text(
                              mode.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.white70,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: selectedMode.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selectedMode.color.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selectedMode.icon,
                        color: selectedMode.color,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          selectedMode.subtitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Tìm bộ đề hoặc môn học...',
                    hintStyle: const TextStyle(color: Colors.white38),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: Colors.white54,
                      size: 20,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF262830),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),

              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF818CF8),
                        ),
                      )
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _error!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.redAccent,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  ElevatedButton(
                                    onPressed: _loadExams,
                                    child: const Text('Thử lại'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : items.isEmpty
                            ? const Center(
                                child: Text(
                                  'Chưa có bộ đề nào phù hợp.',
                                  style: TextStyle(color: Colors.white54),
                                ),
                              )
                            : ListView.separated(
                                controller: scrollCtrl,
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  20,
                                ),
                                itemCount: items.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (_, idx) {
                                  final exam = items[idx];
                                  return InkWell(
                                    onTap: () => widget.onSelect(
                                      LiveQuizSelection(
                                        exam: exam,
                                        mode: selectedMode,
                                      ),
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    child: Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF24262D),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.08),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color: selectedMode.color
                                                  .withValues(alpha: 0.18),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Icon(
                                              selectedMode.icon,
                                              color: selectedMode.color,
                                              size: 22,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  exam.tieuDe,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 14.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  '${exam.tenMonHoc ?? 'Chung'} • ${exam.soLuongCauHoi ?? 0} câu • ${exam.mucDoDisplay}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Colors.white60,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 11,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              color: selectedMode.color,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: const Text(
                                              'Bắt đầu',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Khung chơi Quiz đồng bộ ngay bên trong phòng Live Meet.
class LiveQuizPanel extends StatelessWidget {
  final String examTitle;
  final GameModeConfig mode;
  final bool isLoading;
  final List<QuestionModel> questions;
  final int currentIndex;
  final String? selectedAnswerId;
  final int? remainingSeconds;
  final bool isTimedOut;
  final int myScore;
  final int myCorrect;
  final int myAnswered;
  final int myLives;
  final bool isEliminated;
  final bool isFinished;
  final List<LiveQuizScoreEntry> leaderboard;
  final String myPeerId;
  final bool isHost;
  final VoidCallback onPickAnotherExam;
  final VoidCallback onClose;
  final VoidCallback onQuit;
  final void Function(String answerId, bool isCorrect) onSelectAnswer;
  final VoidCallback onNextQuestion;
  final VoidCallback onReplay;

  const LiveQuizPanel({
    super.key,
    required this.examTitle,
    required this.mode,
    required this.isLoading,
    required this.questions,
    required this.currentIndex,
    required this.selectedAnswerId,
    this.remainingSeconds,
    this.isTimedOut = false,
    this.myScore = 0,
    required this.myCorrect,
    required this.myAnswered,
    this.myLives = 3,
    this.isEliminated = false,
    required this.isFinished,
    required this.leaderboard,
    required this.myPeerId,
    this.isHost = false,
    required this.onPickAnotherExam,
    required this.onClose,
    required this.onQuit,
    required this.onSelectAnswer,
    required this.onNextQuestion,
    required this.onReplay,
  });

  List<LiveQuizScoreEntry> get _sortedLeaderboard {
    final sorted = [...leaderboard]
      ..sort((a, b) {
        final scoreCmp = b.score.compareTo(a.score);
        if (scoreCmp != 0) return scoreCmp;
        final correctCmp = b.correct.compareTo(a.correct);
        if (correctCmp != 0) return correctCmp;
        return b.answered.compareTo(a.answered);
      });
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    final showTimer =
        mode.hasTimeLimit && remainingSeconds != null && !isFinished;
    final isUrgent = showTimer && remainingSeconds! <= 4;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1D22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: mode.color.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
            decoration: const BoxDecoration(
              color: Color(0xFF232530),
              borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: mode.color.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(mode.icon, color: mode.color, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        mode.title,
                        style: TextStyle(
                          color: mode.color,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    examTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (showTimer) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isUrgent
                          ? const Color(0xFFDC2626).withValues(alpha: 0.28)
                          : Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.timer_rounded,
                          size: 13,
                          color: isUrgent
                              ? const Color(0xFFFCA5A5)
                              : Colors.white70,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${remainingSeconds}s',
                          style: TextStyle(
                            color: isUrgent
                                ? const Color(0xFFFCA5A5)
                                : Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF22C55E).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$myScoređ',
                    style: const TextStyle(
                      color: Color(0xFF4ADE80),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                IconButton(
                  tooltip: 'Ngừng chơi',
                  onPressed: onQuit,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.logout_rounded,
                    color: Colors.white70,
                    size: 18,
                  ),
                ),
                IconButton(
                  tooltip: 'Ẩn khung Quiz',
                  onPressed: onClose,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.close_fullscreen_rounded,
                    color: Colors.white70,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),

          // Dải điểm trực tiếp của cả phòng khi đang chơi
          if (!isLoading && !isFinished && leaderboard.isNotEmpty)
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.2),
                border: Border(
                  bottom: BorderSide(
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                ),
              ),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _sortedLeaderboard.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final entry = _sortedLeaderboard[idx];
                  final isMe = entry.peerId == myPeerId;
                  return Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isMe
                            ? mode.color.withValues(alpha: 0.24)
                            : Colors.white.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '#${idx + 1} ${isMe ? 'Bạn' : entry.name}: ${entry.score}đ'
                        '${entry.eliminated ? ' (loại)' : ''}',
                        style: TextStyle(
                          color: entry.eliminated
                              ? Colors.redAccent
                              : (isMe ? Colors.white : Colors.white70),
                          fontSize: 11,
                          fontWeight:
                              isMe ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

          // Content
          Expanded(
            child: isLoading
                ? Center(
                    child: CircularProgressIndicator(color: mode.color),
                  )
                : questions.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Bộ đề này chưa có câu hỏi.',
                              style: TextStyle(color: Colors.white70),
                            ),
                            if (isHost) ...[
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: onPickAnotherExam,
                                child: const Text('Chọn đề khác'),
                              ),
                            ],
                          ],
                        ),
                      )
                    : (isFinished ? _buildLeaderboard() : _buildQuestion()),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestion() {
    final question = questions[currentIndex.clamp(0, questions.length - 1)];
    final answers = question.danhSachDapAn;
    final locked = selectedAnswerId != null || isTimedOut;
    final letters = ['A', 'B', 'C', 'D', 'E', 'F'];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Câu ${currentIndex + 1}/${questions.length}',
                style: TextStyle(
                  color: mode.color,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (mode.type == GameModeType.sinhTon) ...[
                const SizedBox(width: 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(
                    3,
                    (i) => Icon(
                      i < myLives
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 16,
                      color: i < myLives
                          ? const Color(0xFFEC4899)
                          : Colors.white30,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (currentIndex + 1) / questions.length,
                    minHeight: 5,
                    backgroundColor: Colors.white12,
                    color: mode.color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (isTimedOut && selectedAnswerId == null)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.6),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.timer_off_rounded,
                    color: Color(0xFFFCA5A5),
                    size: 16,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Hết giờ! Đáp án đúng đã được đánh dấu bên dưới.',
                      style: TextStyle(
                        color: Color(0xFFFECACA),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          Text(
            question.noiDung,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),

          if (question.hinhAnhUrl != null &&
              question.hinhAnhUrl!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                question.hinhAnhUrl!.trim(),
                height: 140,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ],

          if (question.amThanhUrl != null &&
              question.amThanhUrl!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            VoiceMessageBubble(
              url: question.amThanhUrl!.trim(),
              durationSeconds: 0,
              isMe: true,
              primaryColor: mode.color,
              textColor: Colors.white,
              subColor: Colors.white70,
              label: 'Nghe câu hỏi',
              expand: true,
            ),
          ],

          const SizedBox(height: 14),

          ...List.generate(answers.length, (idx) {
            final opt = answers[idx];
            final isSelected = selectedAnswerId == opt.id;
            final letter = idx < letters.length ? letters[idx] : '${idx + 1}';

            Color bg = const Color(0xFF262830);
            Color border = Colors.white.withValues(alpha: 0.1);
            Color badgeBg = const Color(0xFF343744);
            IconData? statusIcon;
            Color statusColor = Colors.white;

            if (locked) {
              if (opt.laDung) {
                bg = const Color(0xFF14532D).withValues(alpha: 0.65);
                border = const Color(0xFF22C55E);
                badgeBg = const Color(0xFF22C55E);
                statusIcon = Icons.check_circle_rounded;
                statusColor = const Color(0xFF4ADE80);
              } else if (isSelected && !opt.laDung) {
                bg = const Color(0xFF7F1D1D).withValues(alpha: 0.65);
                border = const Color(0xFFEF4444);
                badgeBg = const Color(0xFFEF4444);
                statusIcon = Icons.cancel_rounded;
                statusColor = const Color(0xFFF87171);
              }
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: locked
                    ? null
                    : () => onSelectAnswer(opt.id, opt.laDung),
                borderRadius: BorderRadius.circular(12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: border,
                      width: isSelected ? 1.6 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          letter,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          opt.noiDung,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (statusIcon != null)
                        Icon(statusIcon, color: statusColor, size: 19),
                    ],
                  ),
                ),
              ),
            );
          }),

          if (locked) ...[
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: onNextQuestion,
              style: ElevatedButton.styleFrom(
                backgroundColor: mode.color,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: Icon(
                isEliminated || currentIndex + 1 >= questions.length
                    ? Icons.emoji_events_rounded
                    : Icons.arrow_forward_rounded,
                size: 18,
              ),
              label: Text(
                isEliminated
                    ? 'Hết mạng — Xem bảng điểm'
                    : (currentIndex + 1 < questions.length
                        ? 'Câu tiếp theo'
                        : 'Xem bảng điểm phòng Live'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLeaderboard() {
    final sorted = _sortedLeaderboard;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.emoji_events_rounded,
                color: Color(0xFFFBBF24),
                size: 22,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Bảng điểm phòng Live',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: mode.color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  mode.title,
                  style: TextStyle(
                    color: mode.color,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            isEliminated
                ? 'Bạn đã hết mạng • $myScore điểm ($myCorrect/${questions.length} câu đúng)'
                : 'Bạn đạt $myScore điểm • đúng $myCorrect/${questions.length} câu',
            style: const TextStyle(color: Colors.white60, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.separated(
              itemCount: sorted.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, idx) {
                final entry = sorted[idx];
                final isMe = entry.peerId == myPeerId;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isMe
                        ? mode.color.withValues(alpha: 0.22)
                        : const Color(0xFF262830),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isMe
                          ? mode.color
                          : Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '#${idx + 1}',
                          style: TextStyle(
                            color: idx == 0
                                ? const Color(0xFFFBBF24)
                                : Colors.white70,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isMe ? '${entry.name} (Bạn)' : entry.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              entry.eliminated
                                  ? 'Bị loại • ${entry.correct}/${entry.total} đúng'
                                  : (entry.finished
                                      ? 'Hoàn thành • ${entry.correct}/${entry.total} đúng'
                                      : 'Đang chơi (${entry.answered}/${entry.total}) • ${entry.correct} đúng'),
                              style: TextStyle(
                                color: entry.eliminated
                                    ? Colors.redAccent
                                    : Colors.white54,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${entry.score}đ',
                        style: const TextStyle(
                          color: Color(0xFF4ADE80),
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          if (isHost)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onReplay,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Chơi lại cả phòng'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: onPickAnotherExam,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: mode.color,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Đổi đề / chế độ'),
                  ),
                ),
              ],
            )
          else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'Đang chờ chủ phòng chọn bộ đề hoặc chế độ tiếp theo...',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }
}
