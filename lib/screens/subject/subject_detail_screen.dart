// lib/screens/subject/subject_detail_screen.dart
import 'package:material_ui/material_ui.dart';

import '../../models/subject_model.dart';
import '../../services/exam_service.dart';
import '../../services/role_service.dart';
import '../../services/subject_service.dart';
import '../../theme/app_theme.dart';
import '../quiz/quiz_list_screen.dart';

/// Màn hình chi tiết môn học.
/// - User: xem thông tin và nhấn chọn đề làm bài.
/// - Admin / Super Admin: có thể khóa hoặc mở môn học.
class SubjectDetailScreen extends StatefulWidget {
  final String subjectId;

  const SubjectDetailScreen({super.key, required this.subjectId});

  @override
  State<SubjectDetailScreen> createState() => _SubjectDetailScreenState();
}

class _SubjectDetailScreenState extends State<SubjectDetailScreen> {
  late Future<SubjectModel> _subjectFuture;
  late Future<String> _roleFuture;
  late Future<int> _examCountFuture;
  bool _isUpdatingStatus = false;

  @override
  void initState() {
    super.initState();
    _subjectFuture = SubjectService.getSubjectById(widget.subjectId);
    _roleFuture = RoleService.getCurrentRole();
    _examCountFuture = _fetchExamCount();
  }

  Future<int> _fetchExamCount() async {
    try {
      final exams = await ExamService.getPublishedExams(
        subjectId: widget.subjectId,
        limit: 100,
      );
      return exams.length;
    } catch (_) {
      return 0;
    }
  }

  void _reload() {
    setState(() {
      _subjectFuture = SubjectService.getSubjectById(widget.subjectId);
      _examCountFuture = _fetchExamCount();
    });
  }

  Future<void> _toggleStatus(SubjectModel subject) async {
    if (_isUpdatingStatus) return;
    setState(() => _isUpdatingStatus = true);
    final newStatus = !subject.trangThai;
    try {
      await SubjectService.updateSubjectStatus(subject.id, newStatus);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus ? 'Môn học đã được mở.' : 'Môn học đã bị khóa.',
          ),
          backgroundColor: newStatus
              ? const Color(0xFF16A34A)
              : const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi cập nhật trạng thái: $e'),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUpdatingStatus = false);
    }
  }

  ({IconData icon, Color color}) _resolveSubjectVisual(SubjectModel subject) {
    final rawName = subject.tenMon.trim().toLowerCase();
    final rawIcon = (subject.bieuTuong ?? '').trim().toLowerCase();
    final key = '$rawName $rawIcon';

    if (key.contains('toán') || key.contains('math') || key.contains('calc')) {
      return (icon: Icons.calculate_rounded, color: const Color(0xFF2563EB));
    }
    if (key.contains('vật lý') || key.contains('lý') || key.contains('phys')) {
      return (icon: Icons.bolt_rounded, color: const Color(0xFFD97706));
    }
    if (key.contains('hóa') || key.contains('chem') || key.contains('scien')) {
      return (icon: Icons.science_rounded, color: const Color(0xFF059669));
    }
    if (key.contains('sinh') || key.contains('bio')) {
      return (icon: Icons.biotech_rounded, color: const Color(0xFF16A34A));
    }
    if (key.contains('lập trình') ||
        key.contains('tin học') ||
        key.contains('cntt') ||
        key.contains('code') ||
        key.contains('it')) {
      return (icon: Icons.code_rounded, color: const Color(0xFF4F46E5));
    }
    if (key.contains('tiếng anh') ||
        key.contains('ngoại ngữ') ||
        key.contains('english') ||
        key.contains('lang')) {
      return (icon: Icons.translate_rounded, color: const Color(0xFF0284C7));
    }
    if (key.contains('ngữ văn') ||
        key.contains('văn') ||
        key.contains('liter')) {
      return (icon: Icons.auto_stories_rounded, color: const Color(0xFFE11D48));
    }
    if (key.contains('lịch sử') || key.contains('sử') || key.contains('hist')) {
      return (
        icon: Icons.account_balance_rounded,
        color: const Color(0xFFB45309),
      );
    }
    if (key.contains('địa') || key.contains('geo')) {
      return (icon: Icons.public_rounded, color: const Color(0xFF0D9488));
    }
    if (key.contains('âm nhạc') ||
        key.contains('nhạc') ||
        key.contains('music')) {
      return (icon: Icons.music_note_rounded, color: const Color(0xFFDB2777));
    }
    if (key.contains('mỹ thuật') ||
        key.contains('hội họa') ||
        key.contains('art')) {
      return (icon: Icons.palette_rounded, color: const Color(0xFF9333EA));
    }
    if (key.contains('thể dục') || key.contains('sport')) {
      return (
        icon: Icons.sports_soccer_rounded,
        color: const Color(0xFFEA580C),
      );
    }
    if (key.contains('gdcd') ||
        key.contains('công dân') ||
        key.contains('pháp luật')) {
      return (icon: Icons.balance_rounded, color: const Color(0xFF475569));
    }
    if (key.contains('khác') || key.contains('other')) {
      return (icon: Icons.category_rounded, color: const Color(0xFF64748B));
    }

    return (icon: Icons.school_rounded, color: AppTheme.primary);
  }

  Widget _buildSubjectHeaderIcon(
    SubjectModel subject,
    IconData fallbackIcon,
    Color color,
  ) {
    final symbol = subject.bieuTuong?.trim();
    if (symbol != null &&
        symbol.isNotEmpty &&
        symbol.characters.length <= 2 &&
        RegExp(r'[^\x00-\x7F]').hasMatch(symbol)) {
      return Text(
        symbol,
        style: const TextStyle(fontSize: 40),
        textAlign: TextAlign.center,
      );
    }
    return Icon(fallbackIcon, color: color, size: 42);
  }

  Widget _buildInfoChip({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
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
    final borderColor = isDark ? Colors.white12 : const Color(0xFFE4E7F5);
    final textPrimary = isDark
        ? AppTheme.darkTextPrimary
        : const Color(0xFF1E1E2C);
    final textSub = isDark
        ? AppTheme.darkTextSecondary
        : const Color(0xFF6B708D);
    final topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: pageBg,
      body: FutureBuilder<SubjectModel>(
        future: _subjectFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            );
          }

          if (snapshot.hasError) {
            return SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 46,
                        color: AppTheme.error,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Lỗi tải dữ liệu: ${snapshot.error}',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: textPrimary),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton(
                        onPressed: _reload,
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          final subject = snapshot.data!;
          final visual = _resolveSubjectVisual(subject);
          final accentColor = AppTheme.primary;
          final softTint = isDark
              ? AppTheme.primary.withValues(alpha: 0.18)
              : const Color(0xFFECEEFF);

          return FutureBuilder<String>(
            future: _roleFuture,
            builder: (context, roleSnap) {
              final role = roleSnap.data;
              final isAdmin = role == 'admin' || role == 'super_admin';

              return Column(
                children: [
                  // Header bar màu theo môn học, chữ & icon trắng rõ nét
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(14, topPadding + 10, 14, 18),
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(26),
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
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                              size: 21,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Chi tiết môn học',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 540),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Card thông tin chính
                              Container(
                                padding: const EdgeInsets.all(22),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(color: borderColor),
                                  boxShadow: [
                                    BoxShadow(
                                      color: accentColor.withValues(
                                        alpha: isDark ? 0.08 : 0.08,
                                      ),
                                      blurRadius: 18,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 84,
                                      height: 84,
                                      decoration: BoxDecoration(
                                        color: softTint,
                                        borderRadius: BorderRadius.circular(22),
                                      ),
                                      alignment: Alignment.center,
                                      child: _buildSubjectHeaderIcon(
                                        subject,
                                        visual.icon,
                                        accentColor,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      subject.tenMon,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 23,
                                        fontWeight: FontWeight.w800,
                                        color: textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      subject.moTa?.trim().isNotEmpty == true
                                          ? subject.moTa!.trim()
                                          : 'Chưa có mô tả cho môn học này.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: textSub,
                                        height: 1.45,
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      alignment: WrapAlignment.center,
                                      children: [
                                        _buildInfoChip(
                                          icon: subject.trangThai
                                              ? Icons.check_circle_rounded
                                              : Icons.lock_rounded,
                                          label: subject.trangThai
                                              ? 'Đang hoạt động'
                                              : 'Đã khóa',
                                          color: subject.trangThai
                                              ? const Color(0xFF16A34A)
                                              : const Color(0xFFDC2626),
                                          isDark: isDark,
                                        ),
                                        FutureBuilder<int>(
                                          future: _examCountFuture,
                                          builder: (_, countSnap) {
                                            final count = countSnap.data;
                                            return _buildInfoChip(
                                              icon: Icons.library_books_rounded,
                                              label: count != null
                                                  ? '$count bộ đề'
                                                  : '... bộ đề',
                                              color: textSub,
                                              isDark: isDark,
                                            );
                                          },
                                        ),
                                        _buildInfoChip(
                                          icon: Icons.sort_rounded,
                                          label:
                                              'Thứ tự: ${subject.thuTuHienThi}',
                                          color: textSub,
                                          isDark: isDark,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 18),

                              // Nút chọn đề làm bài
                              SizedBox(
                                height: 52,
                                child: ElevatedButton.icon(
                                  onPressed: subject.trangThai
                                      ? () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => QuizListScreen(
                                                subjectId: subject.id,
                                                subjectName: subject.tenMon,
                                              ),
                                            ),
                                          );
                                        }
                                      : null,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: accentColor,
                                    foregroundColor: Colors.white,
                                    disabledBackgroundColor: isDark
                                        ? Colors.white12
                                        : Colors.grey.shade300,
                                    disabledForegroundColor: isDark
                                        ? Colors.white38
                                        : Colors.grey.shade600,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                  ),
                                  icon: Icon(
                                    subject.trangThai
                                        ? Icons.play_arrow_rounded
                                        : Icons.lock_outline_rounded,
                                    size: 22,
                                  ),
                                  label: Text(
                                    subject.trangThai
                                        ? 'Chọn đề làm bài'
                                        : 'Môn học đang tạm khóa',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),

                              // Khu vực quản trị dành riêng cho Admin
                              if (isAdmin) ...[
                                const SizedBox(height: 18),
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.admin_panel_settings_rounded,
                                            size: 18,
                                            color: textSub,
                                          ),
                                          const SizedBox(width: 7),
                                          Text(
                                            'Quản trị môn học',
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: textPrimary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      SizedBox(
                                        height: 46,
                                        child: OutlinedButton.icon(
                                          onPressed: _isUpdatingStatus
                                              ? null
                                              : () => _toggleStatus(subject),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: subject.trangThai
                                                ? const Color(0xFFDC2626)
                                                : const Color(0xFF16A34A),
                                            side: BorderSide(
                                              color: subject.trangThai
                                                  ? const Color(
                                                      0xFFDC2626,
                                                    ).withValues(alpha: 0.6)
                                                  : const Color(
                                                      0xFF16A34A,
                                                    ).withValues(alpha: 0.6),
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(13),
                                            ),
                                          ),
                                          icon: _isUpdatingStatus
                                              ? const SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                              : Icon(
                                                  subject.trangThai
                                                      ? Icons
                                                            .lock_outline_rounded
                                                      : Icons.lock_open_rounded,
                                                  size: 19,
                                                ),
                                          label: Text(
                                            subject.trangThai
                                                ? 'Khóa môn học'
                                                : 'Mở lại môn học',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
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
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
