import 'package:material_ui/material_ui.dart';

import '../../models/subject_model.dart';
import '../../services/role_service.dart';
import '../../services/subject_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common/app_confirm_dialog.dart';
import '../../widgets/common/error_state_widget.dart';
import '../../widgets/common/loading_widget.dart';
import 'subject_form_screen.dart';

class AdminSubjectScreen extends StatefulWidget {
  final bool showBackButton;

  const AdminSubjectScreen({super.key, this.showBackButton = true});

  @override
  State<AdminSubjectScreen> createState() => _AdminSubjectScreenState();
}

class _AdminSubjectScreenState extends State<AdminSubjectScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color bgLight = Color(0xFFF4F6FC);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  final TextEditingController _searchController = TextEditingController();

  late Future<List<SubjectModel>> _subjectsFuture;
  String _searchQuery = '';
  String _statusFilter = 'all'; // 'all', 'active', 'locked'
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _subjectsFuture = SubjectService.getAllSubjects();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _loadSubjects() {
    if (!mounted) return;
    setState(() {
      _subjectsFuture = SubjectService.getAllSubjects();
    });
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty || _statusFilter != 'all';

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _statusFilter = 'all';
    });
  }

  Color _getSubjectColor(String? colorValue) {
    if (colorValue == null || colorValue.trim().isEmpty) {
      return primaryPurple;
    }
    try {
      String hex = colorValue.trim().replaceAll('#', '');
      if (hex.length == 6) {
        hex = 'FF$hex';
      }
      if (hex.length != 8) {
        return primaryPurple;
      }
      return Color(int.parse(hex, radix: 16));
    } catch (_) {
      return primaryPurple;
    }
  }

  Widget _buildSubjectIcon(SubjectModel subject, Color color) {
    final symbol = subject.bieuTuong?.trim();
    if (symbol != null && symbol.isNotEmpty) {
      if (symbol.characters.length <= 2) {
        return Text(
          symbol,
          style: const TextStyle(fontSize: 25),
          textAlign: TextAlign.center,
        );
      }
    }
    return Icon(
      Icons.menu_book_rounded,
      color: color,
      size: 25,
    );
  }

  List<SubjectModel> _filterSubjects(List<SubjectModel> subjects) {
    return subjects.where((s) {
      if (_statusFilter == 'active' && !s.trangThai) return false;
      if (_statusFilter == 'locked' && s.trangThai) return false;

      if (_searchQuery.trim().isEmpty) return true;
      final query = _searchQuery.trim().toLowerCase();
      final name = s.tenMon.toLowerCase();
      final desc = (s.moTa ?? '').toLowerCase();
      return name.contains(query) || desc.contains(query);
    }).toList();
  }

  Future<void> _openAddSubject() async {
    final role = await RoleService.getCurrentRole();
    if (role != 'admin' && role != 'super_admin') {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bạn không có quyền quản lý môn học.'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    if (!mounted) return;
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const SubjectFormScreen()),
    );

    if (result == true && mounted) {
      _loadSubjects();
    }
  }

  Future<void> _openEditSubject(SubjectModel subject) async {
    final role = await RoleService.getCurrentRole();
    if (role != 'admin' && role != 'super_admin') {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bạn không có quyền quản lý môn học.'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    if (!mounted) return;
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => SubjectFormScreen(subject: subject)),
    );

    if (result == true && mounted) {
      _loadSubjects();
    }
  }

  Future<void> _toggleSubjectStatus(SubjectModel subject) async {
    if (_isProcessing) return;

    final willLock = subject.trangThai;
    final confirmed = await AppConfirmDialog.show(
      context,
      title: willLock ? 'Khóa môn học' : 'Mở khóa môn học',
      message: willLock
          ? 'Bạn có chắc chắn muốn khóa môn học "${subject.tenMon}"? Môn học này sẽ bị ẩn đối với toàn bộ học viên.'
          : 'Bạn có chắc chắn muốn mở khóa môn học "${subject.tenMon}"? Học viên sẽ nhìn thấy và làm bài kiểm tra.',
      confirmText: willLock ? 'Khóa môn học' : 'Mở khóa',
      isDanger: willLock,
      icon: willLock ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isProcessing = true);

    try {
      await SubjectService.updateSubjectStatus(subject.id, !subject.trangThai);
      if (!mounted) return;
      _loadSubjects();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            willLock
                ? 'Đã khóa môn học "${subject.tenMon}".'
                : 'Đã mở khóa môn học "${subject.tenMon}".',
          ),
          backgroundColor: const Color(0xFF16A34A),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi cập nhật: $e'),
          backgroundColor: AppTheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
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
                          'Quản lý môn học',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Danh mục môn học, thứ tự và trạng thái hiển thị',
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
                    onTap: _loadSubjects,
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
                  hintText: 'Tìm kiếm theo tên môn học hoặc mô tả...',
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

  Widget _buildStatCard({
    required String label,
    required int count,
    required IconData icon,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? color : const Color(0xFFE4E7F5),
              width: isSelected ? 1.6 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: isSelected ? 0.14 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: isSelected ? color : darkText,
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
        ),
      ),
    );
  }

  Widget _buildSummaryBar(List<SubjectModel> subjects) {
    final total = subjects.length;
    final activeCount = subjects.where((s) => s.trangThai).length;
    final lockedCount = total - activeCount;

    return Row(
      children: [
        _buildStatCard(
          label: 'Tất cả môn',
          count: total,
          icon: Icons.menu_book_rounded,
          color: primaryPurple,
          isSelected: _statusFilter == 'all',
          onTap: () => setState(() => _statusFilter = 'all'),
        ),
        const SizedBox(width: 10),
        _buildStatCard(
          label: 'Hoạt động',
          count: activeCount,
          icon: Icons.check_circle_rounded,
          color: const Color(0xFF16A34A),
          isSelected: _statusFilter == 'active',
          onTap: () => setState(
            () => _statusFilter =
                _statusFilter == 'active' ? 'all' : 'active',
          ),
        ),
        const SizedBox(width: 10),
        _buildStatCard(
          label: 'Đã khóa',
          count: lockedCount,
          icon: Icons.lock_rounded,
          color: const Color(0xFFDC2626),
          isSelected: _statusFilter == 'locked',
          onTap: () => setState(
            () => _statusFilter =
                _statusFilter == 'locked' ? 'all' : 'locked',
          ),
        ),
      ],
    );
  }

  Widget _buildSubjectCard(SubjectModel subject) {
    final color = _getSubjectColor(subject.mauSac);
    final isLocked = !subject.trangThai;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isLocked ? const Color(0xFFFECACA) : const Color(0xFFE4E7F5),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: primaryPurple.withValues(alpha: 0.045),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: color, width: 5),
            ),
          ),
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: color.withValues(alpha: 0.3)),
                    ),
                    child: _buildSubjectIcon(subject, color),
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
                                subject.tenMon,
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
                                color: subject.trangThai
                                    ? const Color(0xFFECFDF5)
                                    : const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    subject.trangThai
                                        ? Icons.check_circle_rounded
                                        : Icons.lock_rounded,
                                    size: 12,
                                    color: subject.trangThai
                                        ? const Color(0xFF16A34A)
                                        : const Color(0xFFDC2626),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    subject.trangThai ? 'Hoạt động' : 'Đã khóa',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: subject.trangThai
                                          ? const Color(0xFF16A34A)
                                          : const Color(0xFFDC2626),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subject.moTa?.trim().isNotEmpty == true
                              ? subject.moTa!
                              : 'Chưa có mô tả cho môn học này.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: mutedText,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.sort_rounded,
                                size: 12,
                                color: primaryPurple,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Thứ tự hiển thị: ${subject.thuTuHienThi}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: primaryPurple,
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
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0xFFECEFF9)),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: _isProcessing
                        ? null
                        : () => _openEditSubject(subject),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Chỉnh sửa'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryPurple,
                      backgroundColor: const Color(0xFFF5F7FF),
                      side: BorderSide(
                        color: primaryPurple.withValues(alpha: 0.35),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: _isProcessing
                        ? null
                        : () => _toggleSubjectStatus(subject),
                    icon: Icon(
                      subject.trangThai
                          ? Icons.lock_outline_rounded
                          : Icons.lock_open_rounded,
                      size: 16,
                    ),
                    label: Text(subject.trangThai ? 'Khóa môn' : 'Mở khóa'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: subject.trangThai
                          ? const Color(0xFFDC2626)
                          : const Color(0xFF16A34A),
                      backgroundColor: subject.trangThai
                          ? const Color(0xFFFEF2F2)
                          : const Color(0xFFECFDF5),
                      side: BorderSide(
                        color: subject.trangThai
                            ? const Color(0xFFFCA5A5)
                            : const Color(0xFF6EE7B7),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: bgLight,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'admin_subject_add_fab',
        onPressed: _openAddSubject,
        backgroundColor: primaryPurple,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Thêm môn học',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          _buildHeader(topPadding),
          Expanded(
            child: FutureBuilder<List<SubjectModel>>(
              future: _subjectsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingWidget(
                    message: 'Đang tải danh sách môn học...',
                  );
                }

                if (snapshot.hasError) {
                  return RefreshIndicator(
                    onRefresh: () async => _loadSubjects(),
                    color: primaryPurple,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: ErrorStateWidget(
                              errorMessage: snapshot.error.toString(),
                              onRetry: _loadSubjects,
                            ),
                          ),
                        );
                      },
                    ),
                  );
                }

                final subjects = snapshot.data ?? [];
                final filtered = _filterSubjects(subjects);

                return RefreshIndicator(
                  onRefresh: () async => _loadSubjects(),
                  color: primaryPurple,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (subjects.isNotEmpty) ...[
                              _buildSummaryBar(subjects),
                              const SizedBox(height: 14),
                            ],
                            if (filtered.isEmpty)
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
                                      Icons.menu_book_rounded,
                                      size: 46,
                                      color: Color(0xFFA5B4FC),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _hasActiveFilters
                                          ? 'Không tìm thấy môn học phù hợp'
                                          : 'Chưa có môn học nào',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: darkText,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _hasActiveFilters
                                          ? 'Không có môn học nào khớp với điều kiện lọc hiện tại.'
                                          : 'Hãy nhấn "Thêm môn học" để tạo môn học đầu tiên cho hệ thống.',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: mutedText,
                                      ),
                                    ),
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
                                      onPressed: _hasActiveFilters
                                          ? _resetFilters
                                          : _openAddSubject,
                                      icon: Icon(
                                        _hasActiveFilters
                                            ? Icons.refresh_rounded
                                            : Icons.add_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        _hasActiveFilters
                                            ? 'Xóa bộ lọc'
                                            : 'Thêm môn học ngay',
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              ...filtered.map(_buildSubjectCard),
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