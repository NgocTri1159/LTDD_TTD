import 'package:material_ui/material_ui.dart';

import '../../models/subject_model.dart';
import '../../services/role_service.dart';
import '../../services/subject_service.dart';
import '../../theme/app_theme.dart';

class SubjectFormScreen extends StatefulWidget {
  final SubjectModel? subject;

  const SubjectFormScreen({super.key, this.subject});

  @override
  State<SubjectFormScreen> createState() => _SubjectFormScreenState();
}

class _SubjectFormScreenState extends State<SubjectFormScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color bgPage = Color(0xFFF3F5FC);
  static const Color fieldFill = Color(0xFFF7F8FD);
  static const Color fieldBorder = Color(0xFFE2E6F6);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _iconController;
  late final TextEditingController _colorController;
  late final TextEditingController _orderController;

  late bool _status;
  bool _isLoading = false;

  bool get _isEditing => widget.subject != null;

  static const List<String> _emojiSuggestions = [
    '📐',
    '💻',
    '🔬',
    '📚',
    '🌐',
    '🧪',
    '🎨',
    '🎵',
    '⚡',
    '🏆',
    '📖',
    '🧠',
  ];

  static const List<Color> _colorPresets = [
    Color(0xFF565CEB),
    Color(0xFF29B6F6),
    Color(0xFF16A34A),
    Color(0xFFD97706),
    Color(0xFFDC2626),
    Color(0xFF9333EA),
    Color(0xFF0891B2),
    Color(0xFF3F51B5),
  ];

  @override
  void initState() {
    super.initState();

    final subject = widget.subject;

    _nameController = TextEditingController(text: subject?.tenMon ?? '');
    _descController = TextEditingController(text: subject?.moTa ?? '');
    _iconController = TextEditingController(text: subject?.bieuTuong ?? '');
    _colorController = TextEditingController(text: subject?.mauSac ?? '');
    _orderController = TextEditingController(
      text: (subject?.thuTuHienThi ?? 0).toString(),
    );

    _status = subject?.trangThai ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _iconController.dispose();
    _colorController.dispose();
    _orderController.dispose();
    super.dispose();
  }

  Color _previewColor() {
    final hex = _colorController.text.trim().replaceAll('#', '');

    if (hex.length == 6 || hex.length == 8) {
      try {
        final value = hex.length == 6 ? 'FF$hex' : hex;
        return Color(int.parse(value, radix: 16));
      } catch (_) {}
    }

    return primaryPurple;
  }

  Widget _buildHeader(double topPadding) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 20),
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
          constraints: const BoxConstraints(maxWidth: 680),
          child: Row(
            children: [
              InkWell(
                onTap: _isLoading ? null : () => Navigator.pop(context, false),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _isEditing ? 'Chỉnh sửa môn học' : 'Thêm môn học mới',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isEditing
                          ? 'Cập nhật thông tin và giao diện hiển thị'
                          : 'Thiết lập danh mục môn học mới cho hệ thống',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFDCE0FF),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String text, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 15, color: primaryPurple),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: darkText,
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputBoxDecoration({
    String? hintText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: Color(0xFF9AA0BC), fontSize: 13.5),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: fieldBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: fieldBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: primaryPurple, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.5),
      ),
    );
  }

  Widget _buildSectionHeader(IconData icon, String title) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: primaryPurple.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: primaryPurple),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: darkText,
          ),
        ),
      ],
    );
  }

  Widget _buildLivePreviewCard() {
    final previewColor = _previewColor();
    final name = _nameController.text.trim().isEmpty
        ? 'Tên môn học'
        : _nameController.text.trim();
    final desc = _descController.text.trim().isEmpty
        ? 'Mô tả ngắn gọn về nội dung môn học sẽ hiển thị tại đây.'
        : _descController.text.trim();
    final symbol = _iconController.text.trim();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: previewColor.withValues(alpha: 0.35),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: previewColor.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.visibility_outlined,
                size: 15,
                color: previewColor,
              ),
              const SizedBox(width: 6),
              Text(
                'Xem trước hiển thị',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: previewColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: previewColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: previewColor.withValues(alpha: 0.3),
                  ),
                ),
                child: symbol.isNotEmpty && symbol.characters.length <= 2
                    ? Text(
                        symbol,
                        style: const TextStyle(fontSize: 27),
                      )
                    : Icon(
                        Icons.menu_book_rounded,
                        color: previewColor,
                        size: 28,
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: darkText,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _status
                                ? const Color(0xFFECFDF5)
                                : const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _status ? 'Hoạt động' : 'Đã khóa',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _status
                                  ? const Color(0xFF16A34A)
                                  : const Color(0xFFDC2626),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      desc,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: mutedText,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

    final role = await RoleService.getCurrentRole();

    if (!mounted) return;

    if (role != 'admin' && role != 'super_admin') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bạn không có quyền thực hiện thao tác này.'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final name = _nameController.text.trim();

      final desc = _descController.text.trim().isEmpty
          ? null
          : _descController.text.trim();

      final icon = _iconController.text.trim().isEmpty
          ? null
          : _iconController.text.trim();

      String? color = _colorController.text.trim().isEmpty
          ? null
          : _colorController.text.trim();

      if (color != null && !color.startsWith('#')) {
        color = '#$color';
      }

      final order = int.parse(_orderController.text.trim());

      if (_isEditing) {
        await SubjectService.updateSubject(
          widget.subject!.id,
          tenMon: name,
          moTa: desc,
          bieuTuong: icon,
          mauSac: color,
          thuTuHienThi: order,
          trangThai: _status,
        );
      } else {
        await SubjectService.createSubject(
          tenMon: name,
          moTa: desc,
          bieuTuong: icon,
          mauSac: color,
          thuTuHienThi: order,
          trangThai: _status,
        );
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? 'Cập nhật môn học thành công!'
                : 'Thêm môn học thành công!',
          ),
          backgroundColor: const Color(0xFF16A34A),
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi: $e'), backgroundColor: AppTheme.error),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: bgPage,
      body: Column(
        children: [
          _buildHeader(topPadding),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildLivePreviewCard(),
                        const SizedBox(height: 14),

                        // Card 1: Thông tin cơ bản
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: const Color(0xFFE6E8F8)),
                            boxShadow: [
                              BoxShadow(
                                color: primaryPurple.withValues(alpha: 0.05),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionHeader(
                                Icons.info_outline_rounded,
                                'Thông tin cơ bản',
                              ),
                              const SizedBox(height: 16),
                              _buildFieldLabel(
                                'Tên môn học *',
                                Icons.menu_book_rounded,
                              ),
                              TextFormField(
                                controller: _nameController,
                                enabled: !_isLoading,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: darkText,
                                ),
                                onChanged: (_) => setState(() {}),
                                decoration: _inputBoxDecoration(
                                  hintText:
                                      'Nhập tên môn học (ví dụ: Toán học, Lịch sử...)',
                                ),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return 'Tên môn học không được để trống';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              _buildFieldLabel(
                                'Mô tả môn học',
                                Icons.notes_rounded,
                              ),
                              TextFormField(
                                controller: _descController,
                                enabled: !_isLoading,
                                minLines: 3,
                                maxLines: 5,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.4,
                                  color: darkText,
                                ),
                                onChanged: (_) => setState(() {}),
                                decoration: _inputBoxDecoration(
                                  hintText:
                                      'Mô tả ngắn gọn về kiến thức của môn học...',
                                ),
                              ),
                              const SizedBox(height: 14),
                              _buildFieldLabel(
                                'Thứ tự hiển thị *',
                                Icons.sort_rounded,
                              ),
                              TextFormField(
                                controller: _orderController,
                                enabled: !_isLoading,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: darkText,
                                ),
                                decoration: _inputBoxDecoration(
                                  hintText: '0, 1, 2, 3...',
                                ),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return 'Vui lòng nhập thứ tự hiển thị';
                                  }
                                  final number = int.tryParse(value.trim());
                                  if (number == null || number < 0) {
                                    return 'Thứ tự hiển thị phải là số nguyên không âm';
                                  }
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Card 2: Giao diện & Biểu tượng
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: const Color(0xFFE6E8F8)),
                            boxShadow: [
                              BoxShadow(
                                color: primaryPurple.withValues(alpha: 0.05),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionHeader(
                                Icons.palette_outlined,
                                'Giao diện & Biểu tượng',
                              ),
                              const SizedBox(height: 16),
                              _buildFieldLabel(
                                'Biểu tượng (Ký tự / Emoji)',
                                Icons.emoji_emotions_outlined,
                              ),
                              TextFormField(
                                controller: _iconController,
                                enabled: !_isLoading,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: darkText,
                                ),
                                onChanged: (_) => setState(() {}),
                                decoration: _inputBoxDecoration(
                                  hintText: 'Ví dụ: 📐, 💻, 🔬...',
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: _emojiSuggestions.map((emoji) {
                                  final isSelected =
                                      _iconController.text == emoji;
                                  return InkWell(
                                    onTap: _isLoading
                                        ? null
                                        : () => setState(
                                              () =>
                                                  _iconController.text = emoji,
                                            ),
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      width: 42,
                                      height: 40,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? primaryPurple.withValues(
                                                alpha: 0.12,
                                              )
                                            : fieldFill,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isSelected
                                              ? primaryPurple
                                              : fieldBorder,
                                          width: isSelected ? 1.8 : 1,
                                        ),
                                      ),
                                      child: Text(
                                        emoji,
                                        style: const TextStyle(fontSize: 19),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 18),
                              _buildFieldLabel(
                                'Màu sắc môn học (Mã HEX)',
                                Icons.color_lens_outlined,
                              ),
                              TextFormField(
                                controller: _colorController,
                                enabled: !_isLoading,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: darkText,
                                ),
                                onChanged: (_) => setState(() {}),
                                decoration: _inputBoxDecoration(
                                  hintText: 'Ví dụ: #565CEB',
                                  suffixIcon: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        color: _previewColor(),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.black12,
                                          width: 1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                validator: (value) {
                                  if (value != null &&
                                      value.trim().isNotEmpty) {
                                    final clean =
                                        value.trim().replaceAll('#', '');
                                    if ((clean.length != 6 &&
                                            clean.length != 8) ||
                                        int.tryParse(clean, radix: 16) ==
                                            null) {
                                      return 'Mã màu HEX không hợp lệ (ví dụ: #565CEB)';
                                    }
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 12,
                                runSpacing: 10,
                                children: _colorPresets.map((colorValue) {
                                  final hexStr =
                                      '#${colorValue.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

                                  final isSelected =
                                      _colorController.text.toUpperCase() ==
                                          hexStr;

                                  return InkWell(
                                    onTap: _isLoading
                                        ? null
                                        : () => setState(
                                              () => _colorController.text =
                                                  hexStr,
                                            ),
                                    borderRadius: BorderRadius.circular(18),
                                    child: Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: colorValue,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: isSelected
                                              ? Colors.white
                                              : Colors.transparent,
                                          width: 2.5,
                                        ),
                                        boxShadow: [
                                          if (isSelected)
                                            BoxShadow(
                                              color: colorValue.withValues(
                                                alpha: 0.45,
                                              ),
                                              blurRadius: 8,
                                              spreadRadius: 2,
                                            ),
                                        ],
                                      ),
                                      child: isSelected
                                          ? const Icon(
                                              Icons.check,
                                              color: Colors.white,
                                              size: 18,
                                            )
                                          : null,
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Card 3: Trạng thái hoạt động
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: _status
                                  ? const Color(0xFFE6E8F8)
                                  : const Color(0xFFFECACA),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: primaryPurple.withValues(alpha: 0.05),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Trạng thái hoạt động',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: darkText,
                                ),
                              ),
                              subtitle: Text(
                                _status
                                    ? 'Đang hoạt động (Học viên có thể nhìn thấy và làm bài)'
                                    : 'Đã khóa (Chỉ Admin nhìn thấy, học viên bị ẩn)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _status
                                      ? const Color(0xFF16A34A)
                                      : const Color(0xFFDC2626),
                                ),
                              ),
                            value: _status,
                            activeTrackColor:
                                primaryPurple.withValues(alpha: 0.35),
                            activeThumbColor: primaryPurple,
                            onChanged: _isLoading
                                ? null
                                : (value) => setState(() => _status = value),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Nút hành động dưới cùng
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 50,
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: darkText,
                                    side: const BorderSide(
                                      color: fieldBorder,
                                      width: 1.3,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: _isLoading
                                      ? null
                                      : () => Navigator.pop(context, false),
                                  child: const Text(
                                    'Hủy',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: SizedBox(
                                height: 50,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryPurple,
                                    foregroundColor: Colors.white,
                                    elevation: 2,
                                    shadowColor:
                                        primaryPurple.withValues(alpha: 0.35),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: _isLoading ? null : _submit,
                                  icon: _isLoading
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Icon(
                                          _isEditing
                                              ? Icons.save_rounded
                                              : Icons.add_circle_outline_rounded,
                                          size: 20,
                                        ),
                                  label: Text(
                                    _isEditing
                                        ? 'Lưu thay đổi'
                                        : 'Tạo môn học',
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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
