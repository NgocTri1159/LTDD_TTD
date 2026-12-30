import 'package:material_ui/material_ui.dart';

import '../../models/exam_model.dart';
import '../../models/question_model.dart';
import '../../services/exam_service.dart';
import '../chat/voice_message_bubble.dart';

/// Dữ liệu tiến độ chơi Quiz của một thành viên trong phòng Live.
class LiveQuizScoreEntry {
  final String peerId;
  final String name;
  final int correct;
  final int answered;
  final int total;
  final bool finished;

  const LiveQuizScoreEntry({
    required this.peerId,
    required this.name,
    required this.correct,
    required this.answered,
    required this.total,
    this.finished = false,
  });
}

/// Bottom sheet chọn bộ đề để cả phòng Live cùng chơi Quiz.
class LiveQuizPickerSheet extends StatefulWidget {
  final void Function(ExamModel exam) onSelectExam;

  const LiveQuizPickerSheet({
    super.key,
    required this.onSelectExam,
  });

  static Future<ExamModel?> show(BuildContext context) {
    return showModalBottomSheet<ExamModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1B1F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => LiveQuizPickerSheet(
        onSelectExam: (exam) => Navigator.pop(ctx, exam),
      ),
    );
  }

  @override
  State<LiveQuizPickerSheet> createState() => _LiveQuizPickerSheetState();
}

class _LiveQuizPickerSheetState extends State<LiveQuizPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<ExamModel> _exams = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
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

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) {
          return Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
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
                        Icons.quiz_rounded,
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
                            'Chơi Quiz trong phòng Live',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Chọn bộ đề — mọi người trong phòng sẽ chơi cùng lúc',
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
                      icon: const Icon(Icons.close_rounded, color: Colors.white60),
                    ),
                  ],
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
                        child: CircularProgressIndicator(color: Color(0xFF818CF8)),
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
                                    style: const TextStyle(color: Colors.redAccent),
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
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                                itemCount: items.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (_, idx) {
                                  final exam = items[idx];
                                  return InkWell(
                                    onTap: () => widget.onSelectExam(exam),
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
                                              color: const Color(0xFF565CEB)
                                                  .withValues(alpha: 0.18),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: const Icon(
                                              Icons.menu_book_rounded,
                                              color: Color(0xFF818CF8),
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
                                                  overflow: TextOverflow.ellipsis,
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
                                                  overflow: TextOverflow.ellipsis,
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
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF565CEB),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: const Text(
                                              'Chơi',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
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
  final bool isLoading;
  final List<QuestionModel> questions;
  final int currentIndex;
  final String? selectedAnswerId;
  final int myCorrect;
  final int myAnswered;
  final bool isFinished;
  final List<LiveQuizScoreEntry> leaderboard;
  final String myPeerId;
  final bool isHost;
  final VoidCallback onPickAnotherExam;
  final VoidCallback onClose;
  final void Function(String answerId, bool isCorrect) onSelectAnswer;
  final VoidCallback onNextQuestion;
  final VoidCallback onReplay;

  const LiveQuizPanel({
    super.key,
    required this.examTitle,
    required this.isLoading,
    required this.questions,
    required this.currentIndex,
    required this.selectedAnswerId,
    required this.myCorrect,
    required this.myAnswered,
    required this.isFinished,
    required this.leaderboard,
    required this.myPeerId,
    this.isHost = false,
    required this.onPickAnotherExam,
    required this.onClose,
    required this.onSelectAnswer,
    required this.onNextQuestion,
    required this.onReplay,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1D22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF565CEB).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            decoration: const BoxDecoration(
              color: Color(0xFF232530),
              borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.quiz_rounded,
                  color: Color(0xFF818CF8),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    examTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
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
                    '$myCorrect/${questions.isEmpty ? 0 : questions.length}',
                    style: const TextStyle(
                      color: Color(0xFF4ADE80),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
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

          // Content
          Expanded(
            child: isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF818CF8)),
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
    final hasAnswered = selectedAnswerId != null;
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
                style: const TextStyle(
                  color: Color(0xFF818CF8),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (currentIndex + 1) / questions.length,
                    minHeight: 5,
                    backgroundColor: Colors.white12,
                    color: const Color(0xFF565CEB),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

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
              primaryColor: const Color(0xFF565CEB),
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

            if (hasAnswered) {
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
                onTap: hasAnswered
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
                    border: Border.all(color: border, width: isSelected ? 1.6 : 1),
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

          if (hasAnswered) ...[
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: onNextQuestion,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF565CEB),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: Icon(
                currentIndex + 1 < questions.length
                    ? Icons.arrow_forward_rounded
                    : Icons.emoji_events_rounded,
                size: 18,
              ),
              label: Text(
                currentIndex + 1 < questions.length
                    ? 'Câu tiếp theo'
                    : 'Xem bảng điểm phòng Live',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLeaderboard() {
    final sorted = [...leaderboard]
      ..sort((a, b) {
        final cmp = b.correct.compareTo(a.correct);
        if (cmp != 0) return cmp;
        return b.answered.compareTo(a.answered);
      });

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.emoji_events_rounded, color: Color(0xFFFBBF24), size: 22),
              SizedBox(width: 8),
              Text(
                'Bảng điểm phòng Live',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Bạn đúng $myCorrect/${questions.length} câu',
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
                        ? const Color(0xFF565CEB).withValues(alpha: 0.22)
                        : const Color(0xFF262830),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isMe
                          ? const Color(0xFF818CF8)
                          : Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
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
                        child: Text(
                          isMe ? '${entry.name} (Bạn)' : entry.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        entry.finished
                            ? 'Xong • ${entry.correct}/${entry.total}'
                            : '${entry.correct}/${entry.total} (${entry.answered}/${entry.total})',
                        style: const TextStyle(
                          color: Color(0xFF4ADE80),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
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
                    child: const Text('Chơi lại'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: onPickAnotherExam,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF565CEB),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Chọn đề khác'),
                  ),
                ),
              ],
            )
          else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'Đang chờ chủ phòng chọn bộ đề tiếp theo...',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }
}
