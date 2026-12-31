import 'package:material_ui/material_ui.dart';

import '../../services/report_service.dart';
import '../../theme/app_theme.dart';

class ReportSheet extends StatefulWidget {
  final String initialCategory;
  final String initialTitle;

  const ReportSheet({
    super.key,
    this.initialCategory = 'bug',
    this.initialTitle = '',
  });

  static Future<void> show(
    BuildContext context, {
    String initialCategory = 'bug',
    String initialTitle = '',
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ReportSheet(
        initialCategory: initialCategory,
        initialTitle: initialTitle,
      ),
    );
  }

  @override
  State<ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<ReportSheet> {
  static const Color primaryPurple = Color(0xFF565CEB);

  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  late String _category;
  bool _isSubmitting = false;

  static const _categories = [
    {
      'key': 'bug',
      'label': 'Lỗi ứng dụng',
      'icon': Icons.bug_report_rounded,
      'color': Color(0xFFEF4444),
    },
    {
      'key': 'question',
      'label': 'Câu hỏi / Bộ đề',
      'icon': Icons.quiz_rounded,
      'color': Color(0xFF565CEB),
    },
    {
      'key': 'user',
      'label': 'Người dùng',
      'icon': Icons.person_off_rounded,
      'color': Color(0xFFF59E0B),
    },
    {
      'key': 'other',
      'label': 'Góp ý khác',
      'icon': Icons.lightbulb_rounded,
      'color': Color(0xFF10B981),
    },
  ];

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    _titleController.text = widget.initialTitle;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    if (title.isEmpty) {
      _showSnack('Vui lòng nhập tiêu đề báo cáo.', isError: true);
      return;
    }
    if (content.isEmpty) {
      _showSnack('Vui lòng mô tả chi tiết nội dung báo cáo.', isError: true);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ReportService.submitReport(
        category: _category,
        title: title,
        content: content,
      );
      if (!mounted) return;
      Navigator.pop(context);
      _showSnack('Đã gửi báo cáo tới Quản trị viên. Cảm ơn bạn!');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError
            ? const Color(0xFFD32F2F)
            : const Color(0xFF2E7D32),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required Color fillColor,
    required Color borderColor,
    required Color hintColor,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(fontSize: 13.5, color: hintColor),
      filled: true,
      fillColor: fillColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: primaryPurple, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.darkSurface : Colors.white;
    final fieldBg = isDark ? const Color(0xFF1F2230) : const Color(0xFFF7F8FC);
    final borderColor = isDark ? Colors.white12 : const Color(0xFFE4E7F5);
    final textPrimary = isDark
        ? AppTheme.darkTextPrimary
        : const Color(0xFF1E1E2C);
    final textSub = isDark
        ? AppTheme.darkTextSecondary
        : const Color(0xFF6B708D);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Handle bar
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : const Color(0xFFDADDE8),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Header
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.flag_rounded,
                        color: Color(0xFFEF4444),
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Báo cáo & Góp ý',
                            style: TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w800,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Gửi phản hồi trực tiếp tới Quản trị viên',
                            style: TextStyle(fontSize: 12.5, color: textSub),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.pop(context),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: fieldBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          color: textSub,
                          size: 19,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: borderColor),
                const SizedBox(height: 16),

                // 2x2 category grid
                Text(
                  'Chọn loại báo cáo',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.9,
                  children: _categories.map((cat) {
                    final key = cat['key'] as String;
                    final label = cat['label'] as String;
                    final icon = cat['icon'] as IconData;
                    final accent = cat['color'] as Color;
                    final selected = _category == key;

                    return InkWell(
                      onTap: () => setState(() => _category = key),
                      borderRadius: BorderRadius.circular(13),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? accent.withValues(alpha: isDark ? 0.22 : 0.1)
                              : fieldBg,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: selected ? accent : borderColor,
                            width: selected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: selected
                                    ? accent
                                    : accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Icon(
                                icon,
                                size: 16,
                                color: selected ? Colors.white : accent,
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: selected ? accent : textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // Title
                Text(
                  'Tiêu đề',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 7),
                TextField(
                  controller: _titleController,
                  textInputAction: TextInputAction.next,
                  style: TextStyle(fontSize: 14, color: textPrimary),
                  decoration: _inputDecoration(
                    hint: 'VD: Câu 5 đề Tiếng Anh sai đáp án',
                    fillColor: fieldBg,
                    borderColor: borderColor,
                    hintColor: textSub.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 14),

                // Content
                Text(
                  'Nội dung chi tiết',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 7),
                TextField(
                  controller: _contentController,
                  maxLines: 4,
                  style: TextStyle(
                    fontSize: 14,
                    color: textPrimary,
                    height: 1.4,
                  ),
                  decoration: _inputDecoration(
                    hint: 'Mô tả rõ vấn đề để Admin kiểm tra và xử lý nhanh...',
                    fillColor: fieldBg,
                    borderColor: borderColor,
                    hintColor: textSub.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 20),

                // Submit button
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryPurple,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(
                      _isSubmitting ? 'Đang gửi...' : 'Gửi báo cáo',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
