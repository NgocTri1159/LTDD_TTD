import 'dart:core';
import 'dart:core' as core;

import 'package:material_ui/material_ui.dart';

import '../../models/quiz_attempt_model.dart';
import '../../services/quiz_service.dart';
import 'quiz_attempt_detail_screen.dart';

class QuizHistoryScreen extends StatefulWidget {
  final bool showBackButton;

  const QuizHistoryScreen({super.key, this.showBackButton = false});

  @override
  State<QuizHistoryScreen> createState() => _QuizHistoryScreenState();
}

class _QuizHistoryScreenState extends State<QuizHistoryScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color cardLavender = Color(0xFFECEEFF);
  static const Color bgLight = Color(0xFFF6F7FC);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  final TextEditingController _searchController = TextEditingController();

  core.List<QuizAttemptModel> _historyList = [];
  bool _isLoading = true;
  bool _showSearchBar = false;
  core.String? _errorMessage;
  core.String _searchQuery = '';
  core.String _selectedFilter = 'all'; // all | passed | failed

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final attempts = await QuizService.getUserAttempts(limit: 100);
      if (!mounted) return;

      setState(() {
        _historyList = attempts;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  core.String _getQuizTitle(QuizAttemptModel item) {
    final title = item.tenDeThi?.trim() ?? '';
    return title.isNotEmpty ? title : 'Bài kiểm tra trắc nghiệm';
  }

  core.String _getTopic(QuizAttemptModel item) {
    final subject = item.tenMonHoc?.trim() ?? '';
    if (subject.isNotEmpty) return subject;
    final mode = item.tenCheDoChoi?.trim() ?? '';
    if (mode.isNotEmpty) return mode;
    return 'Luyện tập';
  }

  bool _isPassed(QuizAttemptModel item) {
    if (item.tongSoCau > 0) {
      return item.tyLeChinhXac >= 50.0;
    }
    return item.tongDiem >= 5.0;
  }

  core.String _formatScore(core.double score) {
    if (score == score.roundToDouble()) {
      return score.toInt().toString();
    }
    return score.toStringAsFixed(1);
  }

  core.String _formatDateTime(DateTime? rawDate) {
    if (rawDate == null) return 'Vừa xong';
    final dt = rawDate.toLocal();
    final d = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$d/$mo/${dt.year} • $h:$mi';
  }

  core.List<QuizAttemptModel> get _filteredHistory {
    return _historyList.where((item) {
      final passed = _isPassed(item);
      if (_selectedFilter == 'passed' && !passed) return false;
      if (_selectedFilter == 'failed' && passed) return false;

      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        final title = _getQuizTitle(item).toLowerCase();
        final topic = _getTopic(item).toLowerCase();
        return title.contains(q) || topic.contains(q);
      }
      return true;
    }).toList();
  }

  core.double get _averageScore {
    if (_historyList.isEmpty) return 0;
    core.double sum = 0;
    for (final item in _historyList) {
      sum += item.tongDiem;
    }
    return sum / _historyList.length;
  }

  core.int get _passedCount {
    return _historyList.where(_isPassed).length;
  }

  Widget _buildSummaryItem({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required core.String value,
    required core.String label,
  }) {
    return Expanded(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: darkText,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: mutedText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard(QuizAttemptModel item) {
    final title = _getQuizTitle(item);
    final topic = _getTopic(item);
    final correct = item.soCauDung;
    final total = item.tongSoCau;
    final duration = item.thoiGianLamBaiGiay > 0
        ? item.formattedTimeSpent
        : '--:--';
    final dateText = _formatDateTime(item.ketThucLuc ?? item.batDauLuc);
    final isPassed = _isPassed(item);
    final scoreColor = isPassed
        ? const Color(0xFF16A34A)
        : const Color(0xFFDC2626);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE6E8F8)),
        boxShadow: [
          BoxShadow(
            color: primaryPurple.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => QuizAttemptDetailScreen(attempt: item),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 54,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: isPassed
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: isPassed
                          ? const Color(0xFFA7F3D0)
                          : const Color(0xFFFECACA),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _formatScore(item.tongDiem),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: scoreColor,
                          ),
                        ),
                      ),
                      Text(
                        'điểm',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: scoreColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: cardLavender,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              topic,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: primaryPurple,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            dateText,
                            style: const TextStyle(
                              fontSize: 11,
                              color: mutedText,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: darkText,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 14,
                            color: Color(0xFF16A34A),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Đúng $correct/$total câu',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: darkText,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Icon(
                            Icons.timer_outlined,
                            size: 14,
                            color: mutedText,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            duration,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: mutedText,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF8C92B2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyOrInfoState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE6E8F8)),
              boxShadow: [
                BoxShadow(
                  color: primaryPurple.withValues(alpha: 0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: cardLavender,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: const Icon(
                    Icons.history_edu_rounded,
                    size: 38,
                    color: primaryPurple,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _historyList.isEmpty
                      ? 'Bạn chưa làm bài kiểm tra nào'
                      : 'Không tìm thấy kết quả phù hợp',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: darkText,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _historyList.isEmpty
                      ? 'Hoàn thành các bộ đề ở Trang chủ để lưu điểm số và theo dõi tiến độ học tập tại đây.'
                      : 'Thử đổi từ khóa tìm kiếm hoặc chọn bộ lọc "Tất cả".',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: mutedText,
                    height: 1.45,
                  ),
                ),
                if (_searchQuery.isNotEmpty || _selectedFilter != 'all') ...[
                  const SizedBox(height: 16),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryPurple,
                      side: const BorderSide(color: primaryPurple),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                        _selectedFilter = 'all';
                      });
                    },
                    child: const Text(
                      'Xóa bộ lọc',
                      style: TextStyle(fontWeight: FontWeight.w700),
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

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final filtered = _filteredHistory;

    return Scaffold(
      backgroundColor: bgLight,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(16, topPadding + 12, 16, 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [primaryPurple, darkPurple],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Column(
                  children: [
                    Row(
                      children: [
                        if (widget.showBackButton)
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
                                'Lịch sử làm bài',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Theo dõi điểm số & tiến độ luyện tập',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            setState(() {
                              _showSearchBar = !_showSearchBar;
                              if (!_showSearchBar) {
                                _searchController.clear();
                                _searchQuery = '';
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              _showSearchBar
                                  ? Icons.close_rounded
                                  : Icons.search_rounded,
                              color: Colors.white,
                              size: 21,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_showSearchBar) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _searchController,
                        autofocus: true,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        style: const TextStyle(fontSize: 14, color: darkText),
                        decoration: InputDecoration(
                          hintText: 'Tìm theo tên bài kiểm tra hoặc môn học...',
                          hintStyle: const TextStyle(
                            color: mutedText,
                            fontSize: 13.5,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: primaryPurple,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE6E8F8)),
                    boxShadow: [
                      BoxShadow(
                        color: primaryPurple.withValues(alpha: 0.04),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      _buildSummaryItem(
                        icon: Icons.assignment_turned_in_rounded,
                        iconBg: cardLavender,
                        iconColor: primaryPurple,
                        value: '${_historyList.length} bài',
                        label: 'Đã làm',
                      ),
                      Container(
                        width: 1,
                        height: 30,
                        color: const Color(0xFFE6E8F8),
                      ),
                      _buildSummaryItem(
                        icon: Icons.star_rounded,
                        iconBg: const Color(0xFFFFF8E1),
                        iconColor: const Color(0xFFF59E0B),
                        value: _formatScore(_averageScore),
                        label: 'Điểm TB',
                      ),
                      Container(
                        width: 1,
                        height: 30,
                        color: const Color(0xFFE6E8F8),
                      ),
                      _buildSummaryItem(
                        icon: Icons.emoji_events_rounded,
                        iconBg: const Color(0xFFDCFCE7),
                        iconColor: const Color(0xFF16A34A),
                        value: '$_passedCount bài',
                        label: 'Số bài đạt',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Row(
                  children: [
                    Wrap(
                      spacing: 8,
                      children:
                          [
                            {'key': 'all', 'label': 'Tất cả'},
                            {'key': 'passed', 'label': 'Đạt (>= 50%)'},
                            {'key': 'failed', 'label': 'Chưa đạt'},
                          ].map((item) {
                            final key = item['key']!;
                            final selected = _selectedFilter == key;
                            return InkWell(
                              onTap: () =>
                                  setState(() => _selectedFilter = key),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? primaryPurple
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: selected
                                        ? primaryPurple
                                        : const Color(0xFFDCDFF2),
                                  ),
                                ),
                                child: Text(
                                  item['label']!,
                                  style: TextStyle(
                                    color: selected ? Colors.white : darkText,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                    ),
                    const Spacer(),
                    Text(
                      '${filtered.length} kết quả',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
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
                            Icons.cloud_off_rounded,
                            color: mutedText,
                            size: 46,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: darkText),
                          ),
                          const SizedBox(height: 14),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryPurple,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: _loadHistory,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  )
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: filtered.isEmpty
                          ? _buildEmptyOrInfoState()
                          : RefreshIndicator(
                              onRefresh: _loadHistory,
                              color: primaryPurple,
                              child: ListView.builder(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  6,
                                  16,
                                  24,
                                ),
                                itemCount: filtered.length,
                                itemBuilder: (_, idx) =>
                                    _buildHistoryCard(filtered[idx]),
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
