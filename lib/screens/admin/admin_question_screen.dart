import 'package:material_ui/material_ui.dart';

import '../../models/question_model.dart';
import '../../models/subject_model.dart';
import '../../services/admin_service.dart';
import '../../theme/app_theme.dart';
import 'admin_question_form_screen.dart';
import 'admin_question_import_screen.dart';

class AdminQuestionScreen extends StatefulWidget {
  final bool showBackButton;

  const AdminQuestionScreen({super.key, this.showBackButton = true});

  @override
  State<AdminQuestionScreen> createState() => _AdminQuestionScreenState();
}

class _AdminQuestionScreenState extends State<AdminQuestionScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color bgLight = Color(0xFFF4F6FC);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  final TextEditingController _searchController = TextEditingController();

  late Future<List<SubjectModel>> _subjectsFuture;
  late Future<List<QuestionModel>> _questionsFuture;

  String? _selectedSubjectId;
  String? _selectedDifficulty;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _subjectsFuture = AdminService.getAllSubjectsAdmin();
    _loadQuestions();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Chỉ tải lại từ server khi đổi môn học, thêm mới hoặc bấm Refresh
  void _loadQuestions() {
    _questionsFuture = AdminService.getQuestionBank(
      subjectId: _selectedSubjectId,
    );
  }

  void _reloadFromServer() {
    setState(_loadQuestions);
  }

  void _resetFilters() {
    final needReloadSubject = _selectedSubjectId != null;
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedDifficulty = null;
      if (needReloadSubject) {
        _selectedSubjectId = null;
        _loadQuestions();
      }
    });
  }

  bool get _hasActiveFilters =>
      _selectedSubjectId != null ||
      _selectedDifficulty != null ||
      _searchQuery.trim().isNotEmpty;

  Future<void> _openAddQuestion() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => const AdminQuestionFormScreen(),
      ),
    );

    if (result == true && mounted) {
      _reloadFromServer();
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _subjectsFuture = AdminService.getAllSubjectsAdmin();
      _loadQuestions();
    });

    await Future.wait([_subjectsFuture, _questionsFuture]);
  }

  String _normalizeDifficulty(String raw) {
    final val = raw.trim().toLowerCase();
    if (val == 'de' || val == 'dễ' || val == 'easy') {
      return 'de';
    }
    if (val == 'kho' || val == 'khó' || val == 'hard') {
      return 'kho';
    }
    return 'trung_binh';
  }

  String _difficultyLabel(String value) {
    switch (_normalizeDifficulty(value)) {
      case 'de':
        return 'Dễ';
      case 'kho':
        return 'Khó';
      default:
        return 'Trung bình';
    }
  }

  Color _difficultyColor(String value) {
    switch (_normalizeDifficulty(value)) {
      case 'de':
        return const Color(0xFF16A34A);
      case 'kho':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFFD97706);
    }
  }

  IconData _difficultyIcon(String value) {
    switch (_normalizeDifficulty(value)) {
      case 'de':
        return Icons.sentiment_satisfied_alt_rounded;
      case 'kho':
        return Icons.local_fire_department_rounded;
      default:
        return Icons.speed_rounded;
    }
  }

  // Lọc tức thì trên danh sách đã tải về theo cả độ khó và từ khóa
  List<QuestionModel> _filterQuestions(List<QuestionModel> questions) {
    final keyword = _searchQuery.trim().toLowerCase();

    return questions.where((q) {
      if (_selectedDifficulty != null &&
          _normalizeDifficulty(q.mucDo) != _selectedDifficulty) {
        return false;
      }

      if (keyword.isNotEmpty) {
        final contentMatch = q.noiDung.toLowerCase().contains(keyword);
        final answerMatch = q.danhSachDapAn.any(
          (a) => a.noiDung.toLowerCase().contains(keyword),
        );
        if (!contentMatch && !answerMatch) return false;
      }

      return true;
    }).toList();
  }

  Widget _buildHeader(double topPadding) {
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
                  if (widget.showBackButton && Navigator.canPop(context))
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
                    )
                  else
                    const SizedBox(width: 40),
                  const Expanded(
                    child: Column(
                      children: [
                        Text(
                          'Kho câu hỏi',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Quản lý ngân hàng câu hỏi và đáp án theo môn',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFFDCE0FF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () async {
                      final imported = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AdminQuestionImportScreen(),
                        ),
                      );
                      if (imported == true && mounted) {
                        _reloadFromServer();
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
                      child: const Tooltip(
                        message: 'Import câu hỏi JSON',
                        child: Icon(
                          Icons.upload_file_rounded,
                          color: Colors.white,
                          size: 21,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: _refresh,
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
              TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val),
                style: const TextStyle(fontSize: 14, color: darkText),
                decoration: InputDecoration(
                  hintText: 'Tìm nhanh nội dung câu hỏi hoặc đáp án...',
                  hintStyle: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 13.5,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: primaryPurple,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: mutedText,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDifficultyChips() {
    const options = [
      {'label': 'Tất cả mức độ', 'value': null},
      {'label': 'Dễ', 'value': 'de'},
      {'label': 'Trung bình', 'value': 'trung_binh'},
      {'label': 'Khó', 'value': 'kho'},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options.map((item) {
          final String? value = item['value'];
          final bool isSelected = _selectedDifficulty == value;
          final Color activeColor =
              value == null ? primaryPurple : _difficultyColor(value);

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () {
                // Chỉ cập nhật UI cục bộ, không gọi lại API gây xoay màn hình
                setState(() => _selectedDifficulty = value);
              },
              borderRadius: BorderRadius.circular(10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? activeColor
                      : const Color(0xFFF5F7FD),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? activeColor
                        : const Color(0xFFE1E5F5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (value != null) ...[
                      Icon(
                        _difficultyIcon(value),
                        size: 14,
                        color: isSelected ? Colors.white : activeColor,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      item['label']!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? Colors.white : darkText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildFilterPanel(int filteredCount, int totalCount) {
    return Container(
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FutureBuilder<List<SubjectModel>>(
            future: _subjectsFuture,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(
                  'Không tải được danh sách môn học: ${snapshot.error}',
                  style: const TextStyle(color: AppTheme.error, fontSize: 13),
                );
              }

              final uniqueSubjects = <String, SubjectModel>{};
              for (final subject in (snapshot.data ?? <SubjectModel>[])) {
                uniqueSubjects[subject.id] = subject;
              }
              final subjects = uniqueSubjects.values.toList();

              final safeSelectedSubjectId =
                  subjects.any((s) => s.id == _selectedSubjectId)
                      ? _selectedSubjectId
                      : null;

              return DropdownButtonFormField<String?>(
                key: ValueKey(
                  'subject_filter_${subjects.length}_$safeSelectedSubjectId',
                ),
                initialValue: safeSelectedSubjectId,
                isExpanded: true,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: darkText,
                ),
                decoration: InputDecoration(
                  labelText: 'Môn học',
                  labelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: mutedText,
                  ),
                  prefixIcon: const Icon(
                    Icons.menu_book_rounded,
                    color: primaryPurple,
                    size: 20,
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF7F8FD),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E6F6)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E6F6)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: primaryPurple,
                      width: 1.4,
                    ),
                  ),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Tất cả môn học'),
                  ),
                  ...subjects.map(
                    (subject) => DropdownMenuItem<String?>(
                      value: subject.id,
                      child: Text(subject.tenMon),
                    ),
                  ),
                ],
                onChanged: (value) {
                  _selectedSubjectId = value;
                  _reloadFromServer();
                },
              );
            },
          ),
          const SizedBox(height: 12),
          _buildDifficultyChips(),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: Color(0xFFECEFF9)),
          ),
          Row(
            children: [
              Icon(
                Icons.filter_list_rounded,
                size: 15,
                color: _hasActiveFilters ? primaryPurple : mutedText,
              ),
              const SizedBox(width: 6),
              Text(
                'Hiển thị $filteredCount / $totalCount câu hỏi',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: mutedText,
                ),
              ),
              const Spacer(),
              if (_hasActiveFilters)
                InkWell(
                  onTap: _resetFilters,
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.refresh_rounded,
                          size: 14,
                          color: Color(0xFFDC2626),
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Đặt lại bộ lọc',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuestionCard(QuestionModel question, int index) {
    final answerCount = question.danhSachDapAn.length;
    final diffColor = _difficultyColor(question.mucDo);
    const optionLabels = ['A', 'B', 'C', 'D', 'E', 'F'];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE4E7F5), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: primaryPurple.withValues(alpha: 0.045),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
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
                    'Câu #${index + 1}',
                    style: const TextStyle(
                      color: primaryPurple,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    question.loaiCauHoi?.tenLoai ?? 'Trắc nghiệm',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: mutedText,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: diffColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _difficultyIcon(question.mucDo),
                        size: 13,
                        color: diffColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _difficultyLabel(question.mucDo),
                        style: TextStyle(
                          color: diffColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 11),
            Text(
              question.noiDung,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: darkText,
                height: 1.45,
              ),
            ),
            if (question.hinhAnhUrl != null &&
                question.hinhAnhUrl!.isNotEmpty) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  color: bgLight,
                  child: Image.network(
                    question.hinhAnhUrl!,
                    height: 160,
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
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _infoChip(
                  Icons.star_rounded,
                  '${question.diem} điểm',
                  iconColor: const Color(0xFFD97706),
                  bgColor: const Color(0xFFFEF3C7),
                ),
                _infoChip(
                  Icons.format_list_bulleted_rounded,
                  '$answerCount đáp án',
                  iconColor: primaryPurple,
                  bgColor: const Color(0xFFEEF2FF),
                ),
                if (question.thoiGianGiay != null)
                  _infoChip(
                    Icons.timer_outlined,
                    '${question.thoiGianGiay} giây',
                    iconColor: const Color(0xFF0891B2),
                    bgColor: const Color(0xFFECFEFF),
                  ),
                if (question.amThanhUrl != null &&
                    question.amThanhUrl!.isNotEmpty)
                  _infoChip(
                    Icons.volume_up_rounded,
                    'Có âm thanh',
                    iconColor: const Color(0xFF16A34A),
                    bgColor: const Color(0xFFECFDF5),
                  ),
              ],
            ),
            if (question.danhSachDapAn.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Divider(height: 1, color: Color(0xFFECEFF9)),
              Material(
                type: MaterialType.transparency,
                child: Theme(
                  data: Theme.of(context).copyWith(
                    dividerColor: Colors.transparent,
                  ),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 4),
                    iconColor: primaryPurple,
                    collapsedIconColor: primaryPurple,
                    title: const Text(
                      'Xem chi tiết các đáp án',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: primaryPurple,
                      ),
                    ),
                    children: List.generate(question.danhSachDapAn.length, (i) {
                      final answer = question.danhSachDapAn[i];
                      final label = i < optionLabels.length
                          ? optionLabels[i]
                          : '${i + 1}';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: answer.laDung
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFF8F9FD),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: answer.laDung
                                ? const Color(0xFF6EE7B7)
                                : const Color(0xFFE4E7F5),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: answer.laDung
                                    ? const Color(0xFF16A34A)
                                    : Colors.white,
                                border: answer.laDung
                                    ? null
                                    : Border.all(
                                        color: const Color(0xFFD8DDF0),
                                      ),
                              ),
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color:
                                      answer.laDung ? Colors.white : mutedText,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                answer.noiDung,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: answer.laDung
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: darkText,
                                ),
                              ),
                            ),
                            if (answer.laDung)
                              const Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFF16A34A),
                                size: 20,
                              ),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoChip(
    IconData icon,
    String label, {
    required Color iconColor,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: iconColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: iconColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: bgLight,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'admin_question_add_fab',
        onPressed: _openAddQuestion,
        backgroundColor: primaryPurple,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Thêm câu hỏi',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          _buildHeader(topPadding),
          Expanded(
            child: FutureBuilder<List<QuestionModel>>(
              future: _questionsFuture,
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
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 480),
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE4E7F5)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: Color(0xFFDC2626),
                              size: 46,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Không thể tải kho câu hỏi:\n${snapshot.error}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: mutedText),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _reloadFromServer,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryPurple,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                final allQuestions = snapshot.data ?? [];
                final questions = _filterQuestions(allQuestions);

                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: primaryPurple,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildFilterPanel(
                              questions.length,
                              allQuestions.length,
                            ),
                            const SizedBox(height: 14),
                            if (questions.isEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 42,
                                  horizontal: 20,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: const Color(0xFFE4E7F5),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    const Icon(
                                      Icons.quiz_outlined,
                                      size: 46,
                                      color: Color(0xFFA5B4FC),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _hasActiveFilters
                                          ? 'Không tìm thấy câu hỏi phù hợp'
                                          : 'Chưa có câu hỏi nào trong kho',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: darkText,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _hasActiveFilters
                                          ? 'Thử thay đổi từ khóa hoặc xóa bộ lọc hiện tại.'
                                          : 'Nhấn nút "Thêm câu hỏi" bên dưới để tạo câu hỏi mới.',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: mutedText,
                                      ),
                                    ),
                                    if (_hasActiveFilters) ...[
                                      const SizedBox(height: 14),
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: primaryPurple,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                        ),
                                        onPressed: _resetFilters,
                                        icon: const Icon(
                                          Icons.refresh_rounded,
                                          size: 18,
                                        ),
                                        label: const Text('Xóa bộ lọc'),
                                      ),
                                    ],
                                  ],
                                ),
                              )
                            else
                              ...questions.asMap().entries.map(
                                    (entry) => _buildQuestionCard(
                                      entry.value,
                                      entry.key,
                                    ),
                                  ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}