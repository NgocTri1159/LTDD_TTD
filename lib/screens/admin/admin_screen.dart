import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../main.dart';
import '../../services/auth_service.dart';
import '../../services/role_service.dart';
import '../../services/session_guard_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common/app_logo.dart';
import '../home/home_screen.dart';
import 'admin_question_import_screen.dart';
import 'admin_question_screen.dart';
import 'admin_report_screen.dart';
import 'admin_subject_screen.dart';
import 'quiz_set_management_screen.dart';
import 'user_management_screen.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminTab {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const _AdminTab({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

class _AdminScreenState extends State<AdminScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color accentOrange = Color(0xFFF79E1B);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color bgLight = Color(0xFFF6F7FC);

  static const List<_AdminTab> _tabs = [
    _AdminTab(
      label: 'Tổng quan',
      icon: Icons.dashboard_outlined,
      activeIcon: Icons.dashboard_rounded,
    ),
    _AdminTab(
      label: 'Bộ đề',
      icon: Icons.library_books_outlined,
      activeIcon: Icons.library_books_rounded,
    ),
    _AdminTab(
      label: 'Môn học',
      icon: Icons.menu_book_outlined,
      activeIcon: Icons.menu_book_rounded,
    ),
    _AdminTab(
      label: 'Câu hỏi',
      icon: Icons.quiz_outlined,
      activeIcon: Icons.quiz_rounded,
    ),
    _AdminTab(
      label: 'Người dùng',
      icon: Icons.people_outline_rounded,
      activeIcon: Icons.people_rounded,
    ),
    _AdminTab(
      label: 'Báo cáo',
      icon: Icons.flag_outlined,
      activeIcon: Icons.flag_rounded,
    ),
  ];

  int _selectedIndex = 0;
  late Future<String> _roleFuture;
  late Future<Map<String, dynamic>> _statsFuture;

  @override
  void initState() {
    super.initState();
    _roleFuture = RoleService.getCurrentRole();
    _statsFuture = _fetchStats();
  }

  Future<void> _refreshStats() async {
    final next = _fetchStats();
    setState(() {
      _statsFuture = next;
    });
    await next;
  }

  void _selectTab(int index) {
    if (_selectedIndex == index) return;
    setState(() => _selectedIndex = index);
    if (index == 0) _refreshStats();
  }

  Future<Map<String, dynamic>> _fetchStats() async {
    final supabase = Supabase.instance.client;
    final results = await Future.wait([
      supabase.from('nguoi_dung').select('id'),
      supabase.from('mon_hoc').select('id'),
      supabase.from('de_thi').select('id'),
      supabase.from('cau_hoi').select('id'),
      supabase
          .from('lan_lam_bai')
          .select('so_cau_dung, tong_so_cau')
          .limit(200),
    ]);

    final attempts = List<Map<String, dynamic>>.from(results[4] as List);
    int totalCorrect = 0;
    int totalQuestions = 0;
    for (final a in attempts) {
      totalCorrect += (a['so_cau_dung'] as num?)?.toInt() ?? 0;
      totalQuestions += (a['tong_so_cau'] as num?)?.toInt() ?? 0;
    }
    final avgAcc = totalQuestions > 0
        ? (totalCorrect / totalQuestions) * 100
        : 0.0;

    return {
      'users': (results[0] as List).length,
      'subjects': (results[1] as List).length,
      'exams': (results[2] as List).length,
      'questions': (results[3] as List).length,
      'attempts': attempts.length,
      'accuracy': avgAcc,
    };
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Đăng xuất?'),
        content: const Text(
          'Bạn có chắc muốn đăng xuất khỏi tài khoản quản trị?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await SessionGuardService.instance.stopSession();
      await AuthService().logout();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const AuthGate()),
        (route) => false,
      );
    }
  }

  void _openUserMode() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => const HomeScreen(fromAdmin: true),
      ),
      (route) => false,
    );
  }

  Future<void> _openImportJson() async {
    final imported = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AdminQuestionImportScreen()),
    );
    if (imported == true && mounted) {
      _refreshStats();
    }
  }

  // ===========================================================================
  // TAB 0: TỔNG QUAN (Header tím đồng bộ với HomeScreen & 4 màn hình quản lý)
  // ===========================================================================

  Widget _buildOverviewTab(bool isSuperAdmin, bool isDark) {
    final surface = isDark ? AppTheme.darkSurface : Colors.white;
    final border = isDark ? AppTheme.darkCardBorder : const Color(0xFFE6E8F8);
    final textPrimary = isDark ? AppTheme.darkTextPrimary : darkText;
    final textSub = isDark
        ? AppTheme.darkTextSecondary
        : const Color(0xFF6B708D);

    return RefreshIndicator(
      color: primaryPurple,
      onRefresh: _refreshStats,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          children: [
            _buildOverviewHeader(isSuperAdmin),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 26),
                  child: FutureBuilder<Map<String, dynamic>>(
                    future: _statsFuture,
                    builder: (context, snapshot) {
                      final stats = snapshot.data;
                      final isLoading =
                          snapshot.connectionState == ConnectionState.waiting;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Tổng quan hệ thống',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: textPrimary,
                                ),
                              ),
                              const Spacer(),
                              if (isLoading)
                                const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: primaryPurple,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          GridView.count(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount:
                                MediaQuery.of(context).size.width >= 680
                                ? 3
                                : 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 2.35,
                            children: [
                              _buildStatTile(
                                label: 'Người dùng',
                                value: stats != null
                                    ? '${stats['users']}'
                                    : '—',
                                icon: Icons.people_alt_rounded,
                                color: const Color(0xFF7B1FA2),
                                surface: surface,
                                border: border,
                                textPrimary: textPrimary,
                                textSub: textSub,
                              ),
                              _buildStatTile(
                                label: 'Môn học',
                                value: stats != null
                                    ? '${stats['subjects']}'
                                    : '—',
                                icon: Icons.menu_book_rounded,
                                color: const Color(0xFF0288D1),
                                surface: surface,
                                border: border,
                                textPrimary: textPrimary,
                                textSub: textSub,
                              ),
                              _buildStatTile(
                                label: 'Bộ đề thi',
                                value: stats != null
                                    ? '${stats['exams']}'
                                    : '—',
                                icon: Icons.library_books_rounded,
                                color: primaryPurple,
                                surface: surface,
                                border: border,
                                textPrimary: textPrimary,
                                textSub: textSub,
                              ),
                              _buildStatTile(
                                label: 'Câu hỏi',
                                value: stats != null
                                    ? '${stats['questions']}'
                                    : '—',
                                icon: Icons.quiz_rounded,
                                color: const Color(0xFFF57C00),
                                surface: surface,
                                border: border,
                                textPrimary: textPrimary,
                                textSub: textSub,
                              ),
                              _buildStatTile(
                                label: 'Lượt làm bài',
                                value: stats != null
                                    ? '${stats['attempts']}'
                                    : '—',
                                icon: Icons.assignment_turned_in_rounded,
                                color: const Color(0xFF00A86B),
                                surface: surface,
                                border: border,
                                textPrimary: textPrimary,
                                textSub: textSub,
                              ),
                              _buildStatTile(
                                label: 'Tỷ lệ đúng TB',
                                value: stats != null
                                    ? '${(stats['accuracy'] as double).toStringAsFixed(0)}%'
                                    : '—',
                                icon: Icons.insights_rounded,
                                color: const Color(0xFFEC4899),
                                surface: surface,
                                border: border,
                                textPrimary: textPrimary,
                                textSub: textSub,
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          Text(
                            'Chức năng nhanh',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                _buildShortcutRow(
                                  icon: Icons.library_books_rounded,
                                  color: primaryPurple,
                                  title: 'Quản lí bộ đề',
                                  subtitle: 'Chuyển sang danh sách bộ đề thi',
                                  badge: stats != null
                                      ? '${stats['exams']}'
                                      : null,
                                  textPrimary: textPrimary,
                                  textSub: textSub,
                                  onTap: () => _selectTab(1),
                                ),
                                Divider(height: 1, indent: 64, color: border),
                                _buildShortcutRow(
                                  icon: Icons.menu_book_rounded,
                                  color: const Color(0xFF0288D1),
                                  title: 'Quản lí môn học',
                                  subtitle: 'Thêm, sửa, khóa/mở môn học',
                                  badge: stats != null
                                      ? '${stats['subjects']}'
                                      : null,
                                  textPrimary: textPrimary,
                                  textSub: textSub,
                                  onTap: () => _selectTab(2),
                                ),
                                Divider(height: 1, indent: 64, color: border),
                                _buildShortcutRow(
                                  icon: Icons.quiz_rounded,
                                  color: const Color(0xFFF57C00),
                                  title: 'Kho câu hỏi',
                                  subtitle: 'Lọc theo môn học và độ khó',
                                  badge: stats != null
                                      ? '${stats['questions']}'
                                      : null,
                                  textPrimary: textPrimary,
                                  textSub: textSub,
                                  onTap: () => _selectTab(3),
                                ),
                                Divider(height: 1, indent: 64, color: border),
                                _buildShortcutRow(
                                  icon: Icons.upload_file_rounded,
                                  color: const Color(0xFFEC4899),
                                  title: 'Import câu hỏi JSON',
                                  subtitle: 'Thêm nhanh hàng loạt câu hỏi',
                                  textPrimary: textPrimary,
                                  textSub: textSub,
                                  onTap: _openImportJson,
                                ),
                                Divider(height: 1, indent: 64, color: border),
                                _buildShortcutRow(
                                  icon: Icons.people_alt_rounded,
                                  color: const Color(0xFF7B1FA2),
                                  title: isSuperAdmin
                                      ? 'Quản lí người dùng & Admin'
                                      : 'Quản lí người dùng',
                                  subtitle: isSuperAdmin
                                      ? 'Hồ sơ, khóa/mở & nâng quyền Admin'
                                      : 'Xem hồ sơ và khóa/mở tài khoản',
                                  badge: stats != null
                                      ? '${stats['users']}'
                                      : null,
                                  textPrimary: textPrimary,
                                  textSub: textSub,
                                  onTap: () => _selectTab(4),
                                ),
                                Divider(height: 1, indent: 64, color: border),
                                _buildShortcutRow(
                                  icon: Icons.flag_rounded,
                                  color: const Color(0xFFDC2626),
                                  title: 'Báo cáo & Góp ý',
                                  subtitle:
                                      'Xem và xử lý phản hồi từ người dùng',
                                  textPrimary: textPrimary,
                                  textSub: textSub,
                                  onTap: () => _selectTab(5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewHeader(bool isSuperAdmin) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(18, topPadding + 14, 18, 22),
      decoration: const BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: [
              Row(
                children: [
                  const AppBrandMark(logoSize: 30, fontSize: 17),
                  const Spacer(),
                  InkWell(
                    onTap: _openUserMode,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.sports_esports_rounded,
                            color: Color(0xFFFFD54F),
                            size: 17,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Vào chơi',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: _logout,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.logout_rounded,
                        color: Colors.white,
                        size: 19,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      isSuperAdmin
                          ? Icons.workspace_premium_rounded
                          : Icons.admin_panel_settings_rounded,
                      color: primaryPurple,
                      size: 27,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isSuperAdmin
                                ? const Color(0xFFFFB300)
                                : Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            isSuperAdmin ? 'SUPER ADMIN' : 'ADMIN',
                            style: TextStyle(
                              color: isSuperAdmin ? darkText : Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Bảng điều khiển quản trị',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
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

  Widget _buildStatTile({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textSub,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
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
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: textSub),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShortcutRow({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    String? badge,
    required Color textPrimary,
    required Color textSub,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: textSub),
                  ),
                ],
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: textSub, size: 20),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // THANH ĐIỀU HƯỚNG DƯỚI (Đồng bộ 100% với HomeScreen)
  // ===========================================================================

  Widget _buildBottomNavigation(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? AppTheme.darkCardBorder : const Color(0xFFE8EAFA),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(_tabs.length, (index) {
              final tab = _tabs[index];
              final isSelected = _selectedIndex == index;
              final Color color = isSelected
                  ? accentOrange
                  : (isDark ? AppTheme.darkTextSecondary : darkText);

              return Expanded(
                child: InkWell(
                  onTap: () => _selectTab(index),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isSelected ? tab.activeIcon : tab.icon,
                        color: color,
                        size: 23,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tab.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? AppTheme.darkBackground : bgLight;

    return FutureBuilder<String>(
      future: _roleFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            backgroundColor: pageBg,
            body: const Center(
              child: CircularProgressIndicator(color: primaryPurple),
            ),
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: pageBg,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Không thể xác định quyền tài khoản:\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        final role = snapshot.data;
        if (role != 'admin' && role != 'super_admin') {
          return Scaffold(
            backgroundColor: pageBg,
            body: const Center(
              child: Text('Bạn không có quyền truy cập trang quản trị.'),
            ),
          );
        }

        final isSuperAdmin = role == 'super_admin';

        return Scaffold(
          backgroundColor: pageBg,
          body: IndexedStack(
            index: _selectedIndex,
            children: [
              _buildOverviewTab(isSuperAdmin, isDark),
              const QuizSetManagementScreen(showBackButton: false),
              const AdminSubjectScreen(showBackButton: false),
              const AdminQuestionScreen(showBackButton: false),
              const UserManagementScreen(showBackButton: false),
              const AdminReportScreen(showBackButton: false),
            ],
          ),
          bottomNavigationBar: _buildBottomNavigation(isDark),
        );
      },
    );
  }
}
