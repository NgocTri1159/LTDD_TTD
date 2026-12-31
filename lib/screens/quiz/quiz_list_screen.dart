import 'dart:convert';
import 'package:material_ui/material_ui.dart';

import '../../models/exam_model.dart';
import '../../models/game_mode_model.dart';
import '../../services/backend_service.dart';
import '../../services/exam_service.dart';
import '../../theme/app_theme.dart';
import '../ranking/exam_leaderboard_screen.dart';
import 'flashcard_screen.dart';
import 'game_mode_play_screen.dart';
import 'quiz_review_screen.dart';
import 'quiz_taking_screen.dart';

class QuizListScreen extends StatefulWidget {
  final String? subjectId;
  final String? subjectName;
  final String? initialSearchQuery;

  const QuizListScreen({
    super.key,
    this.subjectId,
    this.subjectName,
    this.initialSearchQuery,
  });

  @override
  State<QuizListScreen> createState() => _QuizListScreenState();
}

class _QuizListScreenState extends State<QuizListScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color accentAmber = Color(0xFFF59E0B);

  late final TextEditingController _searchController;
  String _selectedDifficultyLabel = 'Tất cả';
  bool _isLoadingMode = false;

  final Map<String, String?> _difficultyMap = {
    'Tất cả': null,
    'Dễ': 'de',
    'Trung bình': 'trung_binh',
    'Khó': 'kho',
  };

  late Future<List<ExamModel>> _examsFuture;
  final Map<String, ({double avg, int count})> _reviewSummaries = {};
  final Set<String> _fetchingReviewIds = {};

  void _ensureReviewSummaryLoaded(String examId) {
    if (_reviewSummaries.containsKey(examId) ||
        _fetchingReviewIds.contains(examId)) {
      return;
    }
    _fetchingReviewIds.add(examId);
    BackendService.get('/api/quiz/$examId/reviews')
        .then((res) {
          if (res.statusCode != 200) return;
          final decoded = jsonDecode(res.body);
          if (decoded is Map && decoded['success'] == true && mounted) {
            final avg = (decoded['averageRating'] as num?)?.toDouble() ?? 0.0;
            final count = (decoded['totalReviews'] as num?)?.toInt() ?? 0;
            setState(() {
              _reviewSummaries[examId] = (avg: avg, count: count);
            });
          }
        })
        .catchError((_) {});
  }

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.initialSearchQuery ?? '',
    );
    _fetchExams();
  }

  void _fetchExams() {
    setState(() {
      _examsFuture = ExamService.getPublishedExams(
        subjectId: widget.subjectId,
        difficulty: _difficultyMap[_selectedDifficultyLabel],
        searchQuery: _searchController.text,
      );
    });
  }

  Color _getDifficultyColor(String? code) {
    switch (code) {
      case 'de':
        return const Color(0xFF16A34A);
      case 'kho':
        return const Color(0xFFDC2626);
      case 'trung_binh':
      default:
        return const Color(0xFFD97706);
    }
  }

  void _openExamLeaderboard(ExamModel exam) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExamLeaderboardScreen(
          examId: exam.id,
          examTitle: exam.tieuDe,
          subjectName: exam.tenMonHoc ?? widget.subjectName,
        ),
      ),
    );
  }

  void _openExamReviews(ExamModel exam) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuizReviewScreen(
          quizId: exam.id,
          quizTitle: exam.tieuDe,
          subjectName: exam.tenMonHoc ?? widget.subjectName,
          totalQuestions: exam.soLuongCauHoi ?? 0,
        ),
      ),
    );
  }

  Future<void> _openFlashcardsForExam(ExamModel exam) async {
    if (_isLoadingMode) return;
    setState(() => _isLoadingMode = true);
    try {
      final questions = await ExamService.getExamQuestions(exam.id);
      if (!mounted) return;
      if (questions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đề thi này chưa có câu hỏi nào để tạo Flashcard.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              FlashcardScreen(title: exam.tieuDe, questions: questions),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoadingMode = false);
    }
  }

  Future<void> _openModePickerForExam(ExamModel exam) async {
    final selectedMode = await showModalBottomSheet<GameModeConfig>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final titleColor = isDark
            ? AppTheme.darkTextPrimary
            : const Color(0xFF1E293B);
        final subColor = isDark
            ? AppTheme.darkTextSecondary
            : const Color(0xFF64748B);

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.78,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Chọn chế độ chơi',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    exam.tieuDe,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: subColor),
                  ),
                  const SizedBox(height: 14),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: GameModeConfig.allModes.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final mode = GameModeConfig.allModes[idx];
                        return InkWell(
                          onTap: () => Navigator.pop(ctx, mode),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppTheme.darkBackground
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark
                                    ? AppTheme.darkCardBorder
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: mode.color.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(mode.icon, color: mode.color),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        mode.title,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14.5,
                                          color: titleColor,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        mode.subtitle,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: subColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.play_arrow_rounded,
                                  color: mode.color,
                                ),
                              ],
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
        );
      },
    );

    if (selectedMode == null || !mounted || _isLoadingMode) return;
    setState(() => _isLoadingMode = true);

    try {
      final questions = await ExamService.getExamQuestions(exam.id);
      if (!mounted) return;
      if (questions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đề thi này chưa có câu hỏi nào.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GameModePlayScreen(
            modeType: selectedMode.type,
            questions: questions,
            quizId: exam.id,
            quizTitle: exam.tieuDe,
            subjectName: exam.tenMonHoc ?? widget.subjectName,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoadingMode = false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Widget _buildHeader(double topPadding, String title) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 18),
      decoration: const BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: Column(
            children: [
              Row(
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
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Chọn bộ đề phù hợp để bắt đầu luyện tập',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFFDCE0FF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: _fetchExams,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.refresh_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _fetchExams(),
                  onChanged: (val) {
                    setState(() {});
                    if (val.isEmpty) _fetchExams();
                  },
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF1E1E2C),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Tìm kiếm tên đề thi...',
                    hintStyle: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 13.5,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: primaryPurple,
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: Colors.grey,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              _fetchExams();
                            },
                          )
                        : IconButton(
                            icon: const Icon(
                              Icons.arrow_forward_rounded,
                              size: 20,
                              color: primaryPurple,
                            ),
                            onPressed: _fetchExams,
                          ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterRow(bool isDark) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: SizedBox(
          height: 54,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            itemCount: _difficultyMap.keys.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final label = _difficultyMap.keys.elementAt(index);
              final isSelected = _selectedDifficultyLabel == label;

              return InkWell(
                onTap: () {
                  _selectedDifficultyLabel = label;
                  _fetchExams();
                },
                borderRadius: BorderRadius.circular(20),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? primaryPurple
                        : (isDark ? AppTheme.darkSurface : Colors.white),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected
                          ? primaryPurple
                          : (isDark
                                ? AppTheme.darkCardBorder
                                : const Color(0xFFE2E6F5)),
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : (isDark
                                ? AppTheme.darkTextPrimary
                                : const Color(0xFF475569)),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMetaChip({
    required IconData icon,
    required String label,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? AppTheme.darkBackground : const Color(0xFFF6F7FC);
    final cardBg = isDark ? AppTheme.darkSurface : Colors.white;
    final cardBorder = isDark
        ? AppTheme.darkCardBorder
        : const Color(0xFFE8EAFA);
    final titleColor = isDark
        ? AppTheme.darkTextPrimary
        : const Color(0xFF1E1E2C);
    final subColor = isDark
        ? AppTheme.darkTextSecondary
        : const Color(0xFF64748B);

    final title = widget.subjectName != null && widget.subjectName!.isNotEmpty
        ? 'Đề thi: ${widget.subjectName}'
        : 'Danh sách bộ đề';

    return Scaffold(
      backgroundColor: pageBg,
      body: Column(
        children: [
          _buildHeader(MediaQuery.of(context).padding.top, title),
          _buildFilterRow(isDark),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: FutureBuilder<List<ExamModel>>(
                  future: _examsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(color: primaryPurple),
                      );
                    }

                    if (snapshot.hasError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 48,
                                color: Color(0xFFDC2626),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '${snapshot.error}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton.icon(
                                onPressed: _fetchExams,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final exams = snapshot.data ?? [];
                    if (exams.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.menu_book_outlined,
                                size: 54,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Chưa có đề thi nào phù hợp.',
                                style: TextStyle(color: subColor, fontSize: 15),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return RefreshIndicator(
                      color: primaryPurple,
                      onRefresh: () async => _fetchExams(),
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount: exams.length,
                        itemBuilder: (context, index) {
                          final exam = exams[index];
                          final badgeColor = _getDifficultyColor(exam.mucDo);
                          _ensureReviewSummaryLoaded(exam.id);
                          final reviewSummary = _reviewSummaries[exam.id];

                          return Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: cardBorder),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryPurple.withValues(alpha: 0.05),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        exam.tieuDe,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: titleColor,
                                          height: 1.3,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: badgeColor.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        exam.mucDoDisplay,
                                        style: TextStyle(
                                          color: badgeColor,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (exam.moTa != null &&
                                    exam.moTa!.trim().isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    exam.moTa!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: subColor,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    _buildMetaChip(
                                      icon: Icons.help_outline_rounded,
                                      label:
                                          '${exam.soLuongCauHoi ?? 0} câu hỏi',
                                      color: primaryPurple,
                                      bgColor: isDark
                                          ? primaryPurple.withValues(
                                              alpha: 0.18,
                                            )
                                          : const Color(0xFFECEEFF),
                                    ),
                                    _buildMetaChip(
                                      icon: Icons.timer_outlined,
                                      label: '${exam.thoiGianPhut} phút',
                                      color: isDark
                                          ? AppTheme.darkTextSecondary
                                          : const Color(0xFF475569),
                                      bgColor: isDark
                                          ? AppTheme.darkBackground
                                          : const Color(0xFFF1F5F9),
                                    ),
                                    if (exam.tenNguoiTao != null &&
                                        exam.tenNguoiTao!.trim().isNotEmpty)
                                      _buildMetaChip(
                                        icon: Icons.person_outline_rounded,
                                        label: exam.tenNguoiTao!,
                                        color: isDark
                                            ? AppTheme.darkTextSecondary
                                            : const Color(0xFF475569),
                                        bgColor: isDark
                                            ? AppTheme.darkBackground
                                            : const Color(0xFFF1F5F9),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: primaryPurple,
                                          side: const BorderSide(
                                            color: primaryPurple,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                        onPressed: _isLoadingMode
                                            ? null
                                            : () =>
                                                  _openModePickerForExam(exam),
                                        icon: const Icon(
                                          Icons.sports_esports_rounded,
                                          size: 18,
                                        ),
                                        label: const Text(
                                          'Chế độ chơi',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: primaryPurple,
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                        onPressed: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  QuizTakingScreen(exam: exam),
                                            ),
                                          );
                                        },
                                        icon: const Icon(
                                          Icons.play_arrow_rounded,
                                          size: 19,
                                        ),
                                        label: const Text(
                                          'Làm ngay',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Divider(height: 1, color: cardBorder),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 10,
                                    bottom: 2,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          onTap: () => _openExamReviews(exam),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.star_rounded,
                                                size: 18,
                                                color: accentAmber,
                                              ),
                                              const SizedBox(width: 5),
                                              Flexible(
                                                child: Text(
                                                  reviewSummary != null &&
                                                          reviewSummary.count >
                                                              0
                                                      ? '${reviewSummary.avg.toStringAsFixed(1)} (${reviewSummary.count})'
                                                      : 'Đánh giá',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    color: isDark
                                                        ? AppTheme
                                                              .darkTextSecondary
                                                        : const Color(
                                                            0xFF475569,
                                                          ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 18,
                                        color: cardBorder,
                                      ),
                                      Expanded(
                                        child: InkWell(
                                          onTap: () =>
                                              _openExamLeaderboard(exam),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child: const Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                Icons.leaderboard_rounded,
                                                size: 17,
                                                color: Color(0xFF0F9D6B),
                                              ),
                                              SizedBox(width: 5),
                                              Text(
                                                'BXH',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: Color(0xFF0F9D6B),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 18,
                                        color: cardBorder,
                                      ),
                                      const SizedBox(width: 12),
                                      InkWell(
                                        onTap: _isLoadingMode
                                            ? null
                                            : () =>
                                                  _openFlashcardsForExam(exam),
                                        borderRadius: BorderRadius.circular(8),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.style_rounded,
                                              size: 17,
                                              color: isDark
                                                  ? AppTheme.primaryLight
                                                  : primaryPurple,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              'Flashcard',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: isDark
                                                    ? AppTheme.primaryLight
                                                    : primaryPurple,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
