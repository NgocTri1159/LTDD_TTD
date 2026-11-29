import 'dart:core';
import 'dart:core' as core;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class QuizHistoryScreen extends StatefulWidget {
  final bool showBackButton;

  const QuizHistoryScreen({
    super.key,
    this.showBackButton = false,
  });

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

  final SupabaseClient _supabase = Supabase.instance.client;
  final TextEditingController _searchController = TextEditingController();

  core.List<core.Map<core.String, dynamic>> _historyList = [];
  bool _isLoading = true;
  bool _showSearchBar = false;
  bool _missingTable = false;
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
      _missingTable = false;
    });

    try {
      final firebaseUser = FirebaseAuth.instance.currentUser;
      final email = firebaseUser?.email?.trim() ?? '';
      final uid = firebaseUser?.uid ?? '';

      if (email.isEmpty && uid.isEmpty) {
        setState(() {
          _historyList = [];
          _isLoading = false;
        });
        return;
      }

      // 1. Lấy userId từ bảng nguoi_dung
      core.String? userId;
      if (email.isNotEmpty) {
        final userRow = await _supabase
            .from('nguoi_dung')
            .select('id')
            .ilike('email', email)
            .maybeSingle();
        userId = userRow?['id']?.toString();
      }
      if ((userId == null || userId.isEmpty) && uid.isNotEmpty) {
        final userRow = await _supabase
            .from('nguoi_dung')
            .select('id')
            .eq('firebase_uid', uid)
            .maybeSingle();
        userId = userRow?['id']?.toString();
      }

      // 2. Tự động dò tên bảng lưu lịch sử làm bài trong Supabase
      const candidateTables = [
        'lich_su_lam_bai',
        'ket_qua_lam_bai',
        'lich_su_thi',
        'bai_lam',
        'ket_qua_thi',
        'lich_su_choi',
      ];

      core.List<core.Map<core.String, dynamic>>? fetchedRows;
      bool foundAnyTable = false;

      for (final tableName in candidateTables) {
        try {
          // Kiểm tra bảng có tồn tại không và lấy dữ liệu
          final raw = await _supabase.from(tableName).select('*').limit(100);
          foundAnyTable = true;

          final allRows = (raw as core.List)
              .map((e) => core.Map<core.String, dynamic>.from(e as core.Map))
              .toList();

          // Lọc theo user hiện tại (hỗ trợ nhiều kiểu đặt tên cột user)
          fetchedRows = allRows.where((row) {
            final rowUserId = (row['nguoi_dung_id'] ??
                    row['user_id'] ??
                    row['id_nguoi_dung'] ??
                    '')
                .toString();
            final rowEmail = (row['email'] ?? row['nguoi_dung_email'] ?? '')
                .toString()
                .toLowerCase();
            final rowUid = (row['firebase_uid'] ?? '').toString();

            if (userId != null && userId.isNotEmpty && rowUserId == userId) {
              return true;
            }
            if (email.isNotEmpty && rowEmail == email.toLowerCase()) {
              return true;
            }
            if (uid.isNotEmpty && rowUid == uid) {
              return true;
            }
            return false;
          }).toList();

          // Sắp xếp mới nhất lên đầu
          fetchedRows.sort((a, b) {
            final da = core.DateTime.tryParse(
                  (a['ngay_lam'] ?? a['ngay_tao'] ?? a['created_at'] ?? '')
                      .toString(),
                ) ??
                core.DateTime.fromMillisecondsSinceEpoch(0);
            final db = core.DateTime.tryParse(
                  (b['ngay_lam'] ?? b['ngay_tao'] ?? b['created_at'] ?? '')
                      .toString(),
                ) ??
                core.DateTime.fromMillisecondsSinceEpoch(0);
            return db.compareTo(da);
          });

          break;
        } on PostgrestException catch (pe) {
          // PGRST205 = không tìm thấy bảng -> thử tên bảng tiếp theo
          if (pe.code == 'PGRST205') continue;
          rethrow;
        }
      }

      if (!mounted) return;

      if (!foundAnyTable) {
        setState(() {
          _historyList = [];
          _missingTable = true;
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _historyList = fetchedRows ?? [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Không thể tải dữ liệu lịch sử. Vui lòng thử lại.';
        _isLoading = false;
      });
    }
  }

  core.String _getQuizTitle(core.Map<core.String, dynamic> item) {
    final nested = item['bo_cau_hoi'] ?? item['de_thi'];
    if (nested is core.Map && nested['tieu_de'] != null) {
      return nested['tieu_de'].toString();
    }
    return (item['tieu_de'] ??
            item['ten_bo_de'] ??
            item['ten_de'] ??
            'Bài kiểm tra trắc nghiệm')
        .toString();
  }

  core.String _getTopic(core.Map<core.String, dynamic> item) {
    final nested = item['bo_cau_hoi'] ?? item['de_thi'];
    if (nested is core.Map && nested['chu_de'] != null) {
      return nested['chu_de'].toString();
    }
    return (item['chu_de'] ?? item['mon_hoc'] ?? item['che_do'] ?? 'Luyện tập')
        .toString();
  }

  core.int _getCorrectCount(core.Map<core.String, dynamic> item) {
    return core.int.tryParse(
          (item['so_cau_dung'] ?? item['cau_dung'] ?? item['correct'] ?? 0)
              .toString(),
        ) ??
        0;
  }

  core.int _getTotalCount(core.Map<core.String, dynamic> item) {
    final total = core.int.tryParse(
          (item['tong_so_cau'] ?? item['tong_cau'] ?? item['total'] ?? 0)
              .toString(),
        ) ??
        0;
    return total > 0 ? total : 1;
  }

  core.double _getScore(core.Map<core.String, dynamic> item) {
    final rawScore = item['diem_so'] ?? item['diem'] ?? item['score'];
    if (rawScore != null) {
      final parsed = core.double.tryParse(rawScore.toString());
      if (parsed != null) return parsed;
    }
    final correct = _getCorrectCount(item);
    final total = _getTotalCount(item);
    return (correct / total) * 10;
  }

  core.String _formatDuration(dynamic rawSeconds) {
    final sec = core.int.tryParse((rawSeconds ?? 0).toString()) ?? 0;
    if (sec <= 0) return '--:--';
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  core.String _formatDateTime(dynamic rawDate) {
    if (rawDate == null) return 'Vừa xong';
    final dt = core.DateTime.tryParse(rawDate.toString())?.toLocal();
    if (dt == null) return rawDate.toString();
    final d = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$d/$mo/${dt.year} • $h:$mi';
  }

  core.List<core.Map<core.String, dynamic>> get _filteredHistory {
    return _historyList.where((item) {
      final score = _getScore(item);
      if (_selectedFilter == 'passed' && score < 5.0) return false;
      if (_selectedFilter == 'failed' && score >= 5.0) return false;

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
      sum += _getScore(item);
    }
    return sum / _historyList.length;
  }

  core.int get _passedCount {
    return _historyList.where((item) => _getScore(item) >= 5.0).length;
  }

  void _showDetailBottomSheet(core.Map<core.String, dynamic> item) {
    final title = _getQuizTitle(item);
    final topic = _getTopic(item);
    final score = _getScore(item);
    final correct = _getCorrectCount(item);
    final total = _getTotalCount(item);
    final wrong = (total - correct).clamp(0, total);
    final duration = _formatDuration(
      item['thoi_gian_lam'] ?? item['thoi_gian'] ?? item['duration'],
    );
    final dateText = _formatDateTime(
      item['ngay_lam'] ?? item['ngay_tao'] ?? item['created_at'],
    );
    final isPassed = score >= 5.0;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD6DAEE),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: cardLavender,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    topic,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: primaryPurple,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isPassed
                        ? const Color(0xFFDCFCE7)
                        : const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isPassed ? 'Đạt yêu cầu' : 'Cần cố gắng',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: isPassed
                          ? const Color(0xFF16A34A)
                          : const Color(0xFFDC2626),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: darkText,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Hoàn thành lúc: $dateText',
              style: const TextStyle(fontSize: 12.5, color: mutedText),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: bgLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE4E7F7)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildDetailMetric(
                    'Điểm số',
                    '${score.toStringAsFixed(1)}/10',
                    primaryPurple,
                  ),
                  _buildDetailMetric(
                    'Câu đúng',
                    '$correct/$total',
                    const Color(0xFF16A34A),
                  ),
                  _buildDetailMetric(
                    'Câu sai',
                    '$wrong',
                    const Color(0xFFDC2626),
                  ),
                  _buildDetailMetric(
                    'Thời gian',
                    duration,
                    const Color(0xFFD97706),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryPurple,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'Đóng',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailMetric(core.String label, core.String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: mutedText,
          ),
        ),
      ],
    );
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

  Widget _buildHistoryCard(core.Map<core.String, dynamic> item) {
    final title = _getQuizTitle(item);
    final topic = _getTopic(item);
    final score = _getScore(item);
    final correct = _getCorrectCount(item);
    final total = _getTotalCount(item);
    final duration = _formatDuration(
      item['thoi_gian_lam'] ?? item['thoi_gian'] ?? item['duration'],
    );
    final dateText = _formatDateTime(
      item['ngay_lam'] ?? item['ngay_tao'] ?? item['created_at'],
    );
    final isPassed = score >= 5.0;
    final scoreColor =
        isPassed ? const Color(0xFF16A34A) : const Color(0xFFDC2626);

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
          onTap: () => _showDetailBottomSheet(item),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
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
                      Text(
                        score.toStringAsFixed(1),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: scoreColor,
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
                  _missingTable
                      ? 'Hệ thống chưa ghi nhận dữ liệu lịch sử làm bài. Hãy thử hoàn thành một bài kiểm tra ở Trang chủ nhé!'
                      : (_historyList.isEmpty
                          ? 'Hoàn thành các bộ đề ở Trang chủ để lưu điểm số và theo dõi tiến độ học tập tại đây.'
                          : 'Thử đổi từ khóa tìm kiếm hoặc chọn bộ lọc "Tất cả".'),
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
          // 1. Header tím gọn gàng (không nút quay lại thừa khi nằm trong tab)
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

          // 2. Thẻ thống kê tổng quan dạng card trắng thanh thoát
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
                        value: _averageScore.toStringAsFixed(1),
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
                        label: 'Đạt (>=5đ)',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 3. Thanh bộ lọc gọn gàng
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Row(
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        {'key': 'all', 'label': 'Tất cả'},
                        {'key': 'passed', 'label': 'Đạt (>= 5đ)'},
                        {'key': 'failed', 'label': 'Chưa đạt'},
                      ].map((item) {
                        final key = item['key']!;
                        final selected = _selectedFilter == key;
                        return InkWell(
                          onTap: () => setState(() => _selectedFilter = key),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: selected ? primaryPurple : Colors.white,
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

          // 4. Danh sách bài làm hoặc trạng thái trống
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