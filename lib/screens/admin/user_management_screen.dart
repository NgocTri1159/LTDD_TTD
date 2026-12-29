import 'dart:convert';
import 'dart:core';
import 'dart:core' as core;

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/backend_service.dart';
import '../../services/role_service.dart';

core.String normalizeRankDisplay(dynamic rawRank) {
  final upper = (rawRank ?? '').toString().trim().toUpperCase();
  switch (upper) {
    case 'CAO THỦ':
      return 'Cao Thủ';
    case 'KIM CƯƠNG':
      return 'Kim Cương';
    case 'BẠCH KIM':
      return 'Bạch Kim';
    case 'VÀNG':
      return 'Vàng';
    case 'BẠC':
      return 'Bạc';
    case 'ĐỒNG':
    default:
      return 'Đồng';
  }
}

core.int getSyncedRankPoints(core.String rankDisplay, core.int currentRp) {
  switch (rankDisplay) {
    case 'Cao Thủ':
      return currentRp >= 1000 ? currentRp : 1000;
    case 'Kim Cương':
      return (currentRp >= 700 && currentRp < 1000) ? currentRp : 700;
    case 'Bạch Kim':
      return (currentRp >= 450 && currentRp < 700) ? currentRp : 450;
    case 'Vàng':
      return (currentRp >= 250 && currentRp < 450) ? currentRp : 250;
    case 'Bạc':
      return (currentRp >= 100 && currentRp < 250) ? currentRp : 100;
    case 'Đồng':
    default:
      return (currentRp >= 0 && currentRp < 100) ? currentRp : 0;
  }
}

class UserManagementScreen extends StatefulWidget {
  final bool showBackButton;

  const UserManagementScreen({super.key, this.showBackButton = true});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color bgLight = Color(0xFFF4F6FC);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  static const core.List<core.String> _rankFilterOptions = [
    'all',
    'Đồng',
    'Bạc',
    'Vàng',
    'Bạch Kim',
    'Kim Cương',
    'Cao Thủ',
  ];

  final SupabaseClient _supabase = Supabase.instance.client;
  final TextEditingController _searchController = TextEditingController();

  core.List<core.Map<core.String, dynamic>> _users = [];
  bool _isLoading = true;
  bool _isSuperAdmin = false;
  core.String? _errorMessage;

  // Bộ lọc & Sắp xếp (dùng nullable để an toàn tuyệt đối khi Hot Reload)
  core.String? _searchQuery = '';
  core.String? _roleFilter = 'all'; // all, user, admin, super_admin
  core.String? _statusFilter = 'all'; // all, active, locked
  core.String? _rankFilter = 'all'; // all, Đồng, Bạc, ...
  core.String? _sortBy = 'newest'; // newest, oldest, level_desc, name_asc

  core.String get _safeSearchQuery => _searchQuery ?? '';
  core.String get _safeRoleFilter => _roleFilter ?? 'all';
  core.String get _safeStatusFilter => _statusFilter ?? 'all';
  core.String get _safeRankFilter =>
      _rankFilterOptions.contains(_rankFilter) ? _rankFilter! : 'all';
  core.String get _safeSortBy => _sortBy ?? 'newest';

  @override
  void initState() {
    super.initState();
    _initAndLoad();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initAndLoad() async {
    try {
      final currentRole = await RoleService.getCurrentRole();
      if (mounted) {
        setState(() => _isSuperAdmin = currentRole == 'super_admin');
      }
    } catch (_) {}
    await _loadUsers();
  }

  Future<void> _loadUsers() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _supabase
          .from('nguoi_dung')
          .select()
          .order('ngay_tao', ascending: false);

      if (!mounted) return;
      setState(() {
        _users = (res as core.List)
            .map((e) => core.Map<core.String, dynamic>.from(e as core.Map))
            .toList();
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

  core.String _getDisplayName(core.Map<core.String, dynamic> user) {
    final name = (user['ho_ten'] ?? user['ten_hien_thi'] ?? '').toString().trim();
    if (name.isNotEmpty) return name;
    final email = (user['email'] ?? '').toString().trim();
    if (email.contains('@')) return email.split('@').first;
    return 'Người dùng';
  }

  core.String _getRole(core.Map<core.String, dynamic> user) {
    return (user['vai_tro'] ?? user['role'] ?? 'user').toString().toLowerCase();
  }

  core.String _getRank(core.Map<core.String, dynamic> user) {
    final raw = user['hang'] ?? user['xep_hang'] ?? user['rank'] ?? 'Đồng';
    return normalizeRankDisplay(raw);
  }

  core.int _getLevel(core.Map<core.String, dynamic> user) {
    final raw = user['cap_do'] ?? user['level'] ?? 1;
    if (raw is core.int) return raw;
    return core.int.tryParse(raw.toString()) ?? 1;
  }

  bool _isLocked(core.Map<core.String, dynamic> user) {
    final status = (user['trang_thai'] ?? 'active').toString().toLowerCase();
    final biKhoa = user['bi_khoa'];
    return status == 'locked' || status == 'blocked' || biKhoa == true;
  }

  core.String _formatShortDate(dynamic rawDate) {
    if (rawDate == null) return '--/--/----';
    final parsed = core.DateTime.tryParse(rawDate.toString());
    if (parsed == null) return '--/--/----';
    final d = parsed.toLocal();
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    return '$day/$month/${d.year}';
  }

  bool get _hasActiveFilters {
    return _safeSearchQuery.trim().isNotEmpty ||
        _safeRoleFilter != 'all' ||
        _safeStatusFilter != 'all' ||
        _safeRankFilter != 'all' ||
        _safeSortBy != 'newest';
  }

  void _resetFilters() {
    setState(() {
      _searchController.clear();
      _searchQuery = '';
      _roleFilter = 'all';
      _statusFilter = 'all';
      _rankFilter = 'all';
      _sortBy = 'newest';
    });
  }

  core.List<core.Map<core.String, dynamic>> get _filteredUsers {
    final roleFilter = _safeRoleFilter;
    final statusFilter = _safeStatusFilter;
    final rankFilter = _safeRankFilter;
    final searchQuery = _safeSearchQuery;
    final sortBy = _safeSortBy;

    final list = _users.where((u) {
      final role = _getRole(u);
      if (roleFilter != 'all' && role != roleFilter) return false;

      final locked = _isLocked(u);
      if (statusFilter == 'active' && locked) return false;
      if (statusFilter == 'locked' && !locked) return false;

      if (rankFilter != 'all' && _getRank(u) != rankFilter) return false;

      if (searchQuery.trim().isNotEmpty) {
        final q = searchQuery.trim().toLowerCase();
        final name = _getDisplayName(u).toLowerCase();
        final email = (u['email'] ?? '').toString().toLowerCase();
        final rank = _getRank(u).toLowerCase();
        return name.contains(q) || email.contains(q) || rank.contains(q);
      }

      return true;
    }).toList();

    list.sort((a, b) {
      switch (sortBy) {
        case 'oldest':
          final da = core.DateTime.tryParse((a['ngay_tao'] ?? '').toString()) ??
              core.DateTime(2000);
          final db = core.DateTime.tryParse((b['ngay_tao'] ?? '').toString()) ??
              core.DateTime(2000);
          return da.compareTo(db);
        case 'level_desc':
          return _getLevel(b).compareTo(_getLevel(a));
        case 'name_asc':
          return _getDisplayName(a)
              .toLowerCase()
              .compareTo(_getDisplayName(b).toLowerCase());
        case 'newest':
        default:
          final da = core.DateTime.tryParse((a['ngay_tao'] ?? '').toString()) ??
              core.DateTime(2000);
          final db = core.DateTime.tryParse((b['ngay_tao'] ?? '').toString()) ??
              core.DateTime(2000);
          return db.compareTo(da);
      }
    });

    return list;
  }

  Future<void> _openUserDetail(core.Map<core.String, dynamic> user) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => UserDetailEditScreen(
          user: user,
          isSuperAdmin: _isSuperAdmin,
        ),
      ),
    );

    if (changed == true) {
      await _loadUsers();
    }
  }

  Color _getRankColor(core.String rank) {
    switch (rank) {
      case 'Đồng':
        return const Color(0xFFB87333);
      case 'Bạc':
        return const Color(0xFF64748B);
      case 'Vàng':
        return const Color(0xFFD97706);
      case 'Bạch Kim':
        return const Color(0xFF0891B2);
      case 'Kim Cương':
        return const Color(0xFF4F46E5);
      case 'Cao Thủ':
        return const Color(0xFFDC2626);
      default:
        return primaryPurple;
    }
  }

  Widget _buildRoleBadge(core.String role) {
    Color bg;
    Color fg;
    core.String label;

    switch (role) {
      case 'super_admin':
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFFB45309);
        label = 'SUPER ADMIN';
        break;
      case 'admin':
        bg = const Color(0xFFE0E7FF);
        fg = primaryPurple;
        label = 'ADMIN';
        break;
      default:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF475569);
        label = 'USER';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required core.String label,
    required core.int count,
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

  Widget _buildFilterPanel(core.int filteredCount) {
    final roleFilter = _safeRoleFilter;
    final statusFilter = _safeStatusFilter;
    final rankFilter = _safeRankFilter;
    final sortBy = _safeSortBy;

    final userCount = _users.where((u) => _getRole(u) == 'user').length;
    final adminCount = _users.where((u) => _getRole(u) == 'admin').length;
    final superAdminCount =
        _users.where((u) => _getRole(u) == 'super_admin').length;

    final roleItems = [
      {'key': 'all', 'label': 'Tất cả (${_users.length})'},
      {'key': 'user', 'label': 'User ($userCount)'},
      {'key': 'admin', 'label': 'Admin ($adminCount)'},
      {'key': 'super_admin', 'label': 'Super Admin ($superAdminCount)'},
    ];

    final statusItems = [
      {
        'key': 'all',
        'label': 'Mọi trạng thái',
        'icon': Icons.all_inclusive_rounded,
      },
      {
        'key': 'active',
        'label': 'Hoạt động',
        'icon': Icons.check_circle_outline_rounded,
      },
      {
        'key': 'locked',
        'label': 'Bị khóa',
        'icon': Icons.lock_outline_rounded,
      },
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE4E7F5)),
        boxShadow: [
          BoxShadow(
            color: primaryPurple.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Hàng 1: Chip lọc Vai trò
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: roleItems.map((item) {
                final key = item['key']!;
                final selected = roleFilter == key;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () => setState(() => _roleFilter = key),
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? primaryPurple
                            : const Color(0xFFF5F7FD),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? primaryPurple
                              : const Color(0xFFE1E5F5),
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
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),

          // Hàng 2: Chip trạng thái + Dropdown Xếp hạng + Dropdown Sắp xếp
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...statusItems.map((item) {
                final key = item['key'] as core.String;
                final label = item['label'] as core.String;
                final icon = item['icon'] as IconData;
                final selected = statusFilter == key;

                Color activeColor = primaryPurple;
                if (key == 'active') activeColor = const Color(0xFF16A34A);
                if (key == 'locked') activeColor = const Color(0xFFDC2626);

                return InkWell(
                  onTap: () => setState(() => _statusFilter = key),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? activeColor.withValues(alpha: 0.12)
                          : const Color(0xFFF8F9FD),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? activeColor
                            : const Color(0xFFE2E6F5),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icon,
                          size: 14,
                          color: selected ? activeColor : mutedText,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected ? activeColor : mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),

              // Dropdown lọc Xếp hạng
              Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: rankFilter != 'all'
                      ? _getRankColor(rankFilter).withValues(alpha: 0.1)
                      : const Color(0xFFF8F9FD),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: rankFilter != 'all'
                        ? _getRankColor(rankFilter)
                        : const Color(0xFFE2E6F5),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<core.String>(
                    value: rankFilter,
                    isDense: true,
                    icon: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: rankFilter != 'all'
                          ? _getRankColor(rankFilter)
                          : mutedText,
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: darkText,
                    ),
                    items: _rankFilterOptions.map((r) {
                      return DropdownMenuItem(
                        value: r,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.emoji_events_rounded,
                              size: 14,
                              color: r == 'all'
                                  ? mutedText
                                  : _getRankColor(r),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              r == 'all' ? 'Tất cả hạng' : 'Hạng $r',
                              style: TextStyle(
                                color: r == 'all'
                                    ? darkText
                                    : _getRankColor(r),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _rankFilter = val);
                    },
                  ),
                ),
              ),

              // Dropdown Sắp xếp
              Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F9FD),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E6F5)),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<core.String>(
                    value: sortBy,
                    isDense: true,
                    icon: const Icon(
                      Icons.sort_rounded,
                      size: 17,
                      color: primaryPurple,
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: darkText,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'newest',
                        child: Text('Mới nhất'),
                      ),
                      DropdownMenuItem(
                        value: 'oldest',
                        child: Text('Cũ nhất'),
                      ),
                      DropdownMenuItem(
                        value: 'level_desc',
                        child: Text('Cấp độ cao nhất'),
                      ),
                      DropdownMenuItem(
                        value: 'name_asc',
                        child: Text('Tên A → Z'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _sortBy = val);
                    },
                  ),
                ),
              ),
            ],
          ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: Color(0xFFECEFF9)),
          ),

          // Dòng tổng kết kết quả + Nút xóa bộ lọc
          Row(
            children: [
              Icon(
                Icons.filter_list_rounded,
                size: 15,
                color: _hasActiveFilters ? primaryPurple : mutedText,
              ),
              const SizedBox(width: 6),
              Text(
                'Hiển thị $filteredCount / ${_users.length} tài khoản',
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

  Widget _buildUserCard(core.Map<core.String, dynamic> user) {
    final name = _getDisplayName(user);
    final email = (user['email'] ?? 'Chưa có email').toString();
    final role = _getRole(user);
    final rank = _getRank(user);
    final level = _getLevel(user);
    final locked = _isLocked(user);
    final joinedDate = _formatShortDate(user['ngay_tao']);
    final rankColor = _getRankColor(rank);
    final avatarUrl = (user['anh_dai_dien'] ?? user['avatar_url'] ?? '')
        .toString()
        .trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: locked ? const Color(0xFFFECACA) : const Color(0xFFE4E7F5),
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
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openUserDetail(user),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Stack(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: locked
                              ? const Color(0xFFEF4444)
                              : primaryPurple.withValues(alpha: 0.35),
                          width: 2,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 25,
                        backgroundColor: const Color(0xFFECEEFF),
                        child: avatarUrl.isNotEmpty
                            ? ClipOval(
                                child: Image.network(
                                  avatarUrl,
                                  width: 50,
                                  height: 50,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Text(
                                    name.isNotEmpty
                                        ? name[0].toUpperCase()
                                        : 'U',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                      color: primaryPurple,
                                    ),
                                  ),
                                ),
                              )
                            : Text(
                                name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                  color: primaryPurple,
                                ),
                              ),
                      ),
                    ),
                    Positioned(
                      right: 1,
                      bottom: 1,
                      child: Container(
                        width: 13,
                        height: 13,
                        decoration: BoxDecoration(
                          color: locked
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF22C55E),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: darkText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildRoleBadge(role),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: mutedText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: locked
                                  ? const Color(0xFFFEF2F2)
                                  : const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  locked
                                      ? Icons.lock_rounded
                                      : Icons.check_circle_rounded,
                                  size: 12,
                                  color: locked
                                      ? const Color(0xFFDC2626)
                                      : const Color(0xFF16A34A),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  locked ? 'Bị khóa' : 'Hoạt động',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: locked
                                        ? const Color(0xFFDC2626)
                                        : const Color(0xFF16A34A),
                                  ),
                                ),
                              ],
                            ),
                          ),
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
                                  Icons.bolt_rounded,
                                  size: 12,
                                  color: primaryPurple,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  'Lv.$level',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: primaryPurple,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: rankColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.emoji_events_rounded,
                                  size: 12,
                                  color: rankColor,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  rank,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: rankColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 11,
                                color: Color(0xFF94A3B8),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                joinedDate,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F6FC),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    color: primaryPurple,
                    size: 20,
                  ),
                ),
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
    final filtered = _filteredUsers;
    final roleFilter = _safeRoleFilter;
    final statusFilter = _safeStatusFilter;
    final searchQuery = _safeSearchQuery;

    final totalCount = _users.length;
    final activeCount = _users.where((u) => !_isLocked(u)).length;
    final lockedCount = _users.where((u) => _isLocked(u)).length;
    final adminTotalCount = _users.where((u) {
      final r = _getRole(u);
      return r == 'admin' || r == 'super_admin';
    }).length;

    return Scaffold(
      backgroundColor: bgLight,
      body: Column(
        children: [
          Container(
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
                                'Quản lí người dùng',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Phân quyền, trạng thái và hồ sơ thành viên',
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
                          onTap: _loadUsers,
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
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: const TextStyle(fontSize: 14, color: darkText),
                      decoration: InputDecoration(
                        hintText: 'Tìm kiếm theo tên, email hoặc hạng...',
                        hintStyle: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 13.5,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: primaryPurple,
                        ),
                        suffixIcon: searchQuery.isNotEmpty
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
                                Icons.error_outline_rounded,
                                color: Colors.red,
                                size: 48,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton(
                                onPressed: _loadUsers,
                                child: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadUsers,
                        color: primaryPurple,
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 820),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final isNarrow =
                                          constraints.maxWidth < 560;
                                      if (isNarrow) {
                                        return Column(
                                          children: [
                                            Row(
                                              children: [
                                                _buildStatCard(
                                                  label: 'Tổng tài khoản',
                                                  count: totalCount,
                                                  icon: Icons.groups_rounded,
                                                  color: primaryPurple,
                                                  isSelected:
                                                      roleFilter == 'all' &&
                                                          statusFilter == 'all',
                                                  onTap: _resetFilters,
                                                ),
                                                const SizedBox(width: 10),
                                                _buildStatCard(
                                                  label: 'Hoạt động',
                                                  count: activeCount,
                                                  icon: Icons
                                                      .verified_user_rounded,
                                                  color:
                                                      const Color(0xFF16A34A),
                                                  isSelected:
                                                      statusFilter == 'active',
                                                  onTap: () => setState(
                                                    () => _statusFilter =
                                                        statusFilter == 'active'
                                                            ? 'all'
                                                            : 'active',
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 10),
                                            Row(
                                              children: [
                                                _buildStatCard(
                                                  label: 'Bị khóa',
                                                  count: lockedCount,
                                                  icon: Icons.lock_rounded,
                                                  color:
                                                      const Color(0xFFDC2626),
                                                  isSelected:
                                                      statusFilter == 'locked',
                                                  onTap: () => setState(
                                                    () => _statusFilter =
                                                        statusFilter == 'locked'
                                                            ? 'all'
                                                            : 'locked',
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                _buildStatCard(
                                                  label: 'Quản trị viên',
                                                  count: adminTotalCount,
                                                  icon: Icons
                                                      .admin_panel_settings_rounded,
                                                  color:
                                                      const Color(0xFFD97706),
                                                  isSelected:
                                                      roleFilter == 'admin',
                                                  onTap: () => setState(
                                                    () => _roleFilter =
                                                        roleFilter == 'admin'
                                                            ? 'all'
                                                            : 'admin',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        );
                                      }

                                      return Row(
                                        children: [
                                          _buildStatCard(
                                            label: 'Tổng tài khoản',
                                            count: totalCount,
                                            icon: Icons.groups_rounded,
                                            color: primaryPurple,
                                            isSelected: roleFilter == 'all' &&
                                                statusFilter == 'all',
                                            onTap: _resetFilters,
                                          ),
                                          const SizedBox(width: 10),
                                          _buildStatCard(
                                            label: 'Hoạt động',
                                            count: activeCount,
                                            icon: Icons.verified_user_rounded,
                                            color: const Color(0xFF16A34A),
                                            isSelected:
                                                statusFilter == 'active',
                                            onTap: () => setState(
                                              () => _statusFilter =
                                                  statusFilter == 'active'
                                                      ? 'all'
                                                      : 'active',
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          _buildStatCard(
                                            label: 'Bị khóa',
                                            count: lockedCount,
                                            icon: Icons.lock_rounded,
                                            color: const Color(0xFFDC2626),
                                            isSelected:
                                                statusFilter == 'locked',
                                            onTap: () => setState(
                                              () => _statusFilter =
                                                  statusFilter == 'locked'
                                                      ? 'all'
                                                      : 'locked',
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          _buildStatCard(
                                            label: 'Quản trị viên',
                                            count: adminTotalCount,
                                            icon: Icons
                                                .admin_panel_settings_rounded,
                                            color: const Color(0xFFD97706),
                                            isSelected: roleFilter == 'admin',
                                            onTap: () => setState(
                                              () => _roleFilter =
                                                  roleFilter == 'admin'
                                                      ? 'all'
                                                      : 'admin',
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 12),
                                  _buildFilterPanel(filtered.length),
                                  const SizedBox(height: 14),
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
                                            Icons.person_search_rounded,
                                            size: 46,
                                            color: Color(0xFFA5B4FC),
                                          ),
                                          const SizedBox(height: 10),
                                          const Text(
                                            'Không tìm thấy tài khoản phù hợp',
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              color: darkText,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          const Text(
                                            'Thử thay đổi từ khóa hoặc xóa bộ lọc hiện tại.',
                                            style: TextStyle(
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
                                    ...filtered.map(_buildUserCard),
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

// ============================================================================
// MÀN HÌNH CHI TIẾT & CHỈNH SỬA TÀI KHOẢN
// ============================================================================
class UserDetailEditScreen extends StatefulWidget {
  final core.Map<core.String, dynamic> user;
  final bool isSuperAdmin;

  const UserDetailEditScreen({
    super.key,
    required this.user,
    required this.isSuperAdmin,
  });

  @override
  State<UserDetailEditScreen> createState() => _UserDetailEditScreenState();
}

class _UserDetailEditScreenState extends State<UserDetailEditScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color bgPage = Color(0xFFF3F5FC);
  static const Color fieldFill = Color(0xFFF7F8FD);
  static const Color fieldBorder = Color(0xFFE2E6F6);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  static const core.List<core.String> _rankOptions = [
    'Đồng',
    'Bạc',
    'Vàng',
    'Bạch Kim',
    'Kim Cương',
    'Cao Thủ',
  ];

  final SupabaseClient _supabase = Supabase.instance.client;
  final ImagePicker _imagePicker = ImagePicker();

  late final TextEditingController _nameController;
  late final TextEditingController _levelController;
  late final TextEditingController _bioController;

  late core.String _avatarUrl;
  late core.String _selectedRole;
  late core.String _selectedRank;
  late bool _isLocked;
  bool _hasChanges = false;
  bool _isSaving = false;
  bool _isUploadingAvatar = false;
  bool _isTogglingLock = false;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    final u = widget.user;

    _avatarUrl = (u['anh_dai_dien'] ?? u['avatar_url'] ?? '')
        .toString()
        .trim();

    final rawName = (u['ho_ten'] ?? u['ten_hien_thi'] ?? '').toString().trim();
    _nameController = TextEditingController(
      text: rawName.isNotEmpty
          ? rawName
          : (u['email'] ?? '').toString().split('@').first,
    );

    final rawLevel = (u['cap_do'] ?? u['level'] ?? 1).toString();
    _levelController = TextEditingController(text: rawLevel);

    final rawBio = (u['mo_ta'] ?? u['tieu_su'] ?? u['bio'] ?? '').toString();
    _bioController = TextEditingController(text: rawBio);

    final role = (u['vai_tro'] ?? u['role'] ?? 'user').toString().toLowerCase();
    _selectedRole =
        (role == 'admin' || role == 'super_admin' || role == 'user')
            ? role
            : 'user';

    final rawRank = u['hang'] ?? u['xep_hang'] ?? u['rank'] ?? 'Đồng';
    _selectedRank = normalizeRankDisplay(rawRank);

    final status = (u['trang_thai'] ?? 'active').toString().toLowerCase();
    _isLocked = status == 'locked' || status == 'blocked' || u['bi_khoa'] == true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _levelController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  core.String _formatCreatedDate(dynamic rawDate) {
    if (rawDate == null) return '--/--/----';
    final parsed = core.DateTime.tryParse(rawDate.toString());
    if (parsed == null) return rawDate.toString();
    final d = parsed.toLocal();
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    return '$day/$month/${d.year}';
  }

  Color _getRankColor(core.String rank) {
    switch (rank) {
      case 'Đồng':
        return const Color(0xFFB87333);
      case 'Bạc':
        return const Color(0xFF7A869A);
      case 'Vàng':
        return const Color(0xFFD99B00);
      case 'Bạch Kim':
        return const Color(0xFF0096A6);
      case 'Kim Cương':
        return const Color(0xFF4F6EF7);
      case 'Cao Thủ':
        return const Color(0xFFE03E52);
      default:
        return primaryPurple;
    }
  }

  core.String _detectMimeType(core.String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  /// Tự động lọc bỏ cột nếu DB báo lỗi thiếu cột (PGRST204 / 42703)
  Future<core.List<dynamic>> _safeUpdateUser(
    core.String id,
    core.Map<core.String, dynamic> rawUpdates,
  ) async {
    final updates = core.Map<core.String, dynamic>.from(rawUpdates);

    while (updates.isNotEmpty) {
      try {
        final res = await _supabase
            .from('nguoi_dung')
            .update(updates)
            .eq('id', id)
            .select();
        return res as core.List<dynamic>;
      } on PostgrestException catch (e) {
        final msg = e.message;
        final match = core.RegExp(
          r"""['"]([^'"]+)['"]\s+column|column\s+['"]?([a-zA-Z0-9_]+)['"]?\s+does not exist""",
          caseSensitive: false,
        ).firstMatch(msg);
        final missingCol = match?.group(1) ?? match?.group(2);

        if ((e.code == 'PGRST204' || e.code == '42703') &&
            missingCol != null &&
            updates.containsKey(missingCol)) {
          updates.remove(missingCol);
          continue;
        }
        rethrow;
      }
    }

    throw core.Exception('Không có cột dữ liệu hợp lệ để cập nhật trên bảng nguoi_dung.');
  }

  Future<void> _pickAndUploadAvatar() async {
    if (_isUploadingAvatar) return;

    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (picked == null) return;

      setState(() => _isUploadingAvatar = true);

      final bytes = await picked.readAsBytes();
      final filename = picked.name.isNotEmpty
          ? picked.name
          : 'avatar_${core.DateTime.now().millisecondsSinceEpoch}.jpg';
      final mimeType = picked.mimeType ?? _detectMimeType(filename);

      final uploaded = await BackendService.uploadFile(
        bytes: bytes,
        filename: filename,
        mimeType: mimeType,
      );

      final newUrl = (uploaded['url'] ??
              uploaded['publicUrl'] ??
              uploaded['path'] ??
              '')
          .toString()
          .trim();

      if (newUrl.isEmpty) {
        throw core.Exception('Không nhận được đường dẫn ảnh sau khi tải lên.');
      }

      if (!mounted) return;
      setState(() {
        _avatarUrl = newUrl;
        _isUploadingAvatar = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã tải ảnh đại diện lên. Bấm "Lưu thay đổi" để áp dụng.'),
          backgroundColor: primaryPurple,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingAvatar = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Lỗi tải ảnh: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _openChangeAvatarOptions() async {
    if (_isUploadingAvatar) return;

    final urlController = TextEditingController(text: _avatarUrl);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.account_circle_rounded, color: primaryPurple),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Thay đổi ảnh đại diện',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: darkText,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryPurple,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _pickAndUploadAvatar();
              },
              icon: const Icon(Icons.photo_library_outlined, size: 20),
              label: const Text(
                'Chọn ảnh từ thiết bị',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Hoặc dán đường dẫn ảnh (URL):',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: mutedText,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: urlController,
              style: const TextStyle(fontSize: 13.5, color: darkText),
              decoration: InputDecoration(
                hintText: 'https://...',
                filled: true,
                fillColor: fieldFill,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: fieldBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: fieldBorder),
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (_avatarUrl.isNotEmpty)
            TextButton(
              onPressed: () {
                setState(() => _avatarUrl = '');
                Navigator.pop(ctx);
              },
              child: const Text(
                'Xóa ảnh',
                style: TextStyle(color: Colors.red),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF16A34A),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              setState(() => _avatarUrl = urlController.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('Áp dụng URL'),
          ),
        ],
      ),
    );

    urlController.dispose();
  }

  Future<void> _toggleLockAccount() async {
    final id = widget.user['id']?.toString() ?? '';
    if (id.isEmpty || _isTogglingLock) return;

    final nextLocked = !_isLocked;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(
              nextLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
              color:
                  nextLocked ? const Color(0xFFD97706) : const Color(0xFF2E9E5B),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                nextLocked ? 'Khóa tài khoản' : 'Mở khóa tài khoản',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Text(
          nextLocked
              ? 'Tài khoản "${_nameController.text.trim()}" sẽ bị tạm khóa và không thể đăng nhập. Tiếp tục?'
              : 'Mở khóa để tài khoản "${_nameController.text.trim()}" hoạt động trở lại?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  nextLocked ? const Color(0xFFD97706) : const Color(0xFF2E9E5B),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(nextLocked ? 'Khóa ngay' : 'Mở khóa'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isTogglingLock = true);
    try {
      final u = widget.user;
      final updates = <core.String, dynamic>{};

      if (u.containsKey('trang_thai') || !u.containsKey('bi_khoa')) {
        updates['trang_thai'] = nextLocked ? 'locked' : 'active';
      }
      if (u.containsKey('bi_khoa')) {
        updates['bi_khoa'] = nextLocked;
      }

      final res = await _safeUpdateUser(id, updates);

      if (res.isEmpty) {
        throw core.Exception(
          'Supabase từ chối cập nhật (hãy tắt RLS hoặc mở quyền UPDATE trên bảng nguoi_dung).',
        );
      }

      if (!mounted) return;
      setState(() {
        _isLocked = nextLocked;
        _hasChanges = true;
        _isTogglingLock = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextLocked
                ? 'Đã khóa tài khoản thành công.'
                : 'Đã mở khóa tài khoản thành công.',
          ),
          backgroundColor:
              nextLocked ? const Color(0xFFD97706) : const Color(0xFF2E9E5B),
        ),
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _isTogglingLock = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi Supabase (${e.code ?? ''}): ${e.message}'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isTogglingLock = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _saveUser() async {
    final id = widget.user['id']?.toString() ?? '';
    if (id.isEmpty || _isSaving) return;

    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập tên tài khoản.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final u = widget.user;
      final updates = <core.String, dynamic>{};

      if (u.containsKey('ten_hien_thi') && !u.containsKey('ho_ten')) {
        updates['ten_hien_thi'] = name;
      } else {
        updates['ho_ten'] = name;
      }

      if (u.containsKey('avatar_url') && !u.containsKey('anh_dai_dien')) {
        updates['avatar_url'] = _avatarUrl;
      } else {
        updates['anh_dai_dien'] = _avatarUrl;
      }

      // Chỉ Super Admin mới được phép thay đổi vai trò (và không đổi Super Admin khác)
      final originalRole =
          (u['vai_tro'] ?? u['role'] ?? 'user').toString().toLowerCase();
      if (widget.isSuperAdmin &&
          originalRole != 'super_admin' &&
          _selectedRole != originalRole) {
        if (_selectedRole != 'admin' && _selectedRole != 'user') {
          throw core.Exception('Vai trò không hợp lệ.');
        }
        if (u.containsKey('role') && !u.containsKey('vai_tro')) {
          updates['role'] = _selectedRole;
        } else {
          updates['vai_tro'] = _selectedRole;
        }
      }

      final parsedLevel = core.int.tryParse(_levelController.text.trim());
      if (parsedLevel != null) {
        if (u.containsKey('level') && !u.containsKey('cap_do')) {
          updates['level'] = parsedLevel;
        } else {
          updates['cap_do'] = parsedLevel;
        }
      }

      // Đồng bộ cả cột hạng (hang + xep_hang) và điểm RP (diem_rank) cho Bảng xếp hạng
      final currentRp = (u['diem_rank'] as num?)?.toInt() ?? 0;
      final syncedRp = getSyncedRankPoints(_selectedRank, currentRp);
      updates['hang'] = _selectedRank.toUpperCase();
      updates['xep_hang'] = _selectedRank;
      updates['diem_rank'] = syncedRp;

      final bioText = _bioController.text.trim();
      if (u.containsKey('tieu_su') && !u.containsKey('mo_ta')) {
        updates['tieu_su'] = bioText;
      } else if (u.containsKey('bio') && !u.containsKey('mo_ta')) {
        updates['bio'] = bioText;
      } else {
        updates['mo_ta'] = bioText;
      }

      final res = await _safeUpdateUser(id, updates);

      if (res.isEmpty) {
        throw core.Exception(
          'Supabase từ chối lưu (hãy tắt RLS hoặc mở quyền UPDATE trên bảng nguoi_dung).',
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã lưu thông tin tài khoản ($_selectedRank • $syncedRp RP).',
          ),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi Supabase (${e.code ?? ''}): ${e.message}'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _confirmAndDeleteUser() async {
    final id = widget.user['id']?.toString() ?? '';
    if (id.isEmpty || _isDeleting) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Xác nhận xóa tài khoản',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Bạn có chắc muốn xóa tài khoản "${_nameController.text.trim()}" không? Tài khoản sẽ bị xóa khỏi cả Supabase và Firebase Auth. Hành động này không thể hoàn tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa tài khoản'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isDeleting = true);
    try {
      final response = await BackendService.delete(
        '/api/admin/users/${core.Uri.encodeComponent(id)}',
      );

      core.Map<core.String, dynamic> data = {};
      try {
        data = jsonDecode(response.body) as core.Map<core.String, dynamic>;
      } catch (_) {}

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          data['success'] != true) {
        throw core.Exception(
          data['message']?.toString() ??
              'Không thể xóa tài khoản (HTTP ${response.statusCode}).',
        );
      }

      final firebaseDeleted = data['firebaseDeleted'] != false;
      final message = data['message']?.toString() ??
          'Đã xóa tài khoản khỏi Supabase và Firebase Auth.';

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: firebaseDeleted ? Colors.green : Colors.orange,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDeleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildFieldLabel(core.String text, IconData icon) {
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

  InputDecoration _inputBoxDecoration({core.String? hintText}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: Color(0xFF9AA0BC), fontSize: 13.5),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final email = (widget.user['email'] ?? 'Chưa có email').toString();
    final createdAtText = _formatCreatedDate(widget.user['ngay_tao']);
    final isTargetSuperAdmin = _selectedRole == 'super_admin';
    final rankColor = _getRankColor(_selectedRank);

    return Scaffold(
      backgroundColor: bgPage,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 22),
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
                constraints: const BoxConstraints(maxWidth: 640),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => Navigator.pop(context, _hasChanges),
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
                    const Expanded(
                      child: Text(
                        'Quản lí tài khoản',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 40),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: _isLocked
                                ? Colors.red.shade200
                                : const Color(0xFFE6E8F8),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: primaryPurple.withValues(alpha: 0.06),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            GestureDetector(
                              onTap: _isUploadingAvatar
                                  ? null
                                  : _openChangeAvatarOptions,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    width: 100,
                                    height: 100,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFFE8EAFF),
                                          Color(0xFFD5DAFF),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(
                                        color:
                                            primaryPurple.withValues(alpha: 0.3),
                                        width: 2,
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(22),
                                      child: _isUploadingAvatar
                                          ? const Center(
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.5,
                                                color: primaryPurple,
                                              ),
                                            )
                                          : (_avatarUrl.isNotEmpty
                                              ? Image.network(
                                                  _avatarUrl,
                                                  width: 96,
                                                  height: 96,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, _, _) =>
                                                      const Icon(
                                                    Icons.person_rounded,
                                                    size: 46,
                                                    color: primaryPurple,
                                                  ),
                                                )
                                              : const Icon(
                                                  Icons.person_rounded,
                                                  size: 46,
                                                  color: primaryPurple,
                                                )),
                                    ),
                                  ),
                                  Positioned(
                                    right: -6,
                                    bottom: -6,
                                    child: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: primaryPurple,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2.5,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: primaryPurple.withValues(
                                              alpha: 0.35,
                                            ),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.camera_alt_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: primaryPurple,
                                backgroundColor: const Color(0xFFF2F4FF),
                                side: BorderSide(
                                  color: primaryPurple.withValues(alpha: 0.35),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              onPressed: _isUploadingAvatar
                                  ? null
                                  : _openChangeAvatarOptions,
                              icon: const Icon(
                                Icons.camera_alt_outlined,
                                size: 16,
                              ),
                              label: Text(
                                _isUploadingAvatar
                                    ? 'Đang tải ảnh lên...'
                                    : 'Thay đổi avatar',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              email,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: mutedText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: _isLocked
                                    ? const Color(0xFFFEE2E2)
                                    : const Color(0xFFDCFCE7),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _isLocked
                                        ? Icons.lock_rounded
                                        : Icons.verified_user_rounded,
                                    size: 14,
                                    color: _isLocked
                                        ? const Color(0xFFDC2626)
                                        : const Color(0xFF16A34A),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _isLocked
                                        ? 'Tài khoản đang bị khóa'
                                        : 'Đang hoạt động',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: _isLocked
                                          ? const Color(0xFFDC2626)
                                          : const Color(0xFF16A34A),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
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
                            _buildFieldLabel(
                              'Tên tài khoản',
                              Icons.badge_outlined,
                            ),
                            TextField(
                              controller: _nameController,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: darkText,
                              ),
                              decoration: _inputBoxDecoration(
                                hintText: 'Nhập tên tài khoản...',
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _buildFieldLabel(
                                        'Ngày tạo',
                                        Icons.calendar_today_rounded,
                                      ),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 14,
                                        ),
                                        decoration: BoxDecoration(
                                          color: fieldFill,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border:
                                              Border.all(color: fieldBorder),
                                        ),
                                        child: Text(
                                          createdAtText,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: mutedText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _buildFieldLabel(
                                        'Loại tài khoản',
                                        Icons.admin_panel_settings_outlined,
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: fieldFill,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border:
                                              Border.all(color: fieldBorder),
                                        ),
                                        child: DropdownButtonHideUnderline(
                                          child: DropdownButton<core.String>(
                                            value: _selectedRole,
                                            isExpanded: true,
                                            icon: Icon(
                                              widget.isSuperAdmin &&
                                                      !isTargetSuperAdmin
                                                  ? Icons
                                                      .keyboard_arrow_down_rounded
                                                  : Icons.lock_outline_rounded,
                                              size: widget.isSuperAdmin &&
                                                      !isTargetSuperAdmin
                                                  ? 22
                                                  : 17,
                                              color: widget.isSuperAdmin &&
                                                      !isTargetSuperAdmin
                                                  ? primaryPurple
                                                  : mutedText,
                                            ),
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: darkText,
                                            ),
                                            items: [
                                              const DropdownMenuItem(
                                                value: 'user',
                                                child: Text('User'),
                                              ),
                                              const DropdownMenuItem(
                                                value: 'admin',
                                                child: Text('Admin'),
                                              ),
                                              if (isTargetSuperAdmin)
                                                const DropdownMenuItem(
                                                  value: 'super_admin',
                                                  child: Text('Super Admin'),
                                                ),
                                            ],
                                            onChanged: (!widget.isSuperAdmin ||
                                                    isTargetSuperAdmin)
                                                ? null
                                                : (val) {
                                                    if (val != null) {
                                                      setState(
                                                        () =>
                                                            _selectedRole = val,
                                                      );
                                                    }
                                                  },
                                          ),
                                        ),
                                      ),
                                      if (!widget.isSuperAdmin &&
                                          !isTargetSuperAdmin)
                                        const Padding(
                                          padding: EdgeInsets.only(top: 5),
                                          child: Text(
                                            'Chỉ Super Admin mới có quyền nâng lên Admin',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: mutedText,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _buildFieldLabel(
                                        'Cấp độ',
                                        Icons.bolt_rounded,
                                      ),
                                      TextField(
                                        controller: _levelController,
                                        keyboardType: TextInputType.number,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: darkText,
                                        ),
                                        decoration: _inputBoxDecoration(
                                          hintText: '1',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _buildFieldLabel(
                                        'Xếp hạng',
                                        Icons.emoji_events_outlined,
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: fieldFill,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border:
                                              Border.all(color: fieldBorder),
                                        ),
                                        child: DropdownButtonHideUnderline(
                                          child: DropdownButton<core.String>(
                                            value: _selectedRank,
                                            isExpanded: true,
                                            icon: Icon(
                                              Icons.keyboard_arrow_down_rounded,
                                              color: rankColor,
                                            ),
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                              color: rankColor,
                                            ),
                                            items: _rankOptions
                                                .map(
                                                  (r) => DropdownMenuItem(
                                                    value: r,
                                                    child: Text(
                                                      r,
                                                      style: TextStyle(
                                                        color: _getRankColor(r),
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                )
                                                .toList(),
                                            onChanged: (val) {
                                              if (val != null) {
                                                setState(
                                                  () => _selectedRank = val,
                                                );
                                              }
                                            },
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            _buildFieldLabel('Mô tả', Icons.notes_rounded),
                            TextField(
                              controller: _bioController,
                              minLines: 3,
                              maxLines: 5,
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.4,
                                color: darkText,
                              ),
                              decoration: _inputBoxDecoration(
                                hintText: 'Nhập mô tả tài khoản...',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (!isTargetSuperAdmin) ...[
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: _isLocked
                                  ? const Color(0xFFECFDF5)
                                  : const Color(0xFFFFFBEB),
                              foregroundColor: _isLocked
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFD97706),
                              side: BorderSide(
                                color: _isLocked
                                    ? const Color(0xFF6EE7B7)
                                    : const Color(0xFFFCD34D),
                                width: 1.3,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed:
                                _isTogglingLock ? null : _toggleLockAccount,
                            icon: _isTogglingLock
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _isLocked
                                          ? const Color(0xFF059669)
                                          : const Color(0xFFD97706),
                                    ),
                                  )
                                : Icon(
                                    _isLocked
                                        ? Icons.lock_open_rounded
                                        : Icons.lock_outline_rounded,
                                    size: 20,
                                  ),
                            label: Text(
                              _isLocked
                                  ? 'Mở khóa tài khoản'
                                  : 'Khóa tài khoản',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: [
                          if (!isTargetSuperAdmin) ...[
                            Expanded(
                              child: SizedBox(
                                height: 50,
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: const Color(0xFFFEF2F2),
                                    foregroundColor: const Color(0xFFDC2626),
                                    side: const BorderSide(
                                      color: Color(0xFFFCA5A5),
                                      width: 1.3,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: _isDeleting
                                      ? null
                                      : _confirmAndDeleteUser,
                                  icon: _isDeleting
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Color(0xFFDC2626),
                                          ),
                                        )
                                      : const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 20,
                                        ),
                                  label: const Text(
                                    'Xóa tài khoản',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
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
                                onPressed: _isSaving ? null : _saveUser,
                                icon: _isSaving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.save_rounded,
                                        size: 20,
                                      ),
                                label: const Text(
                                  'Lưu thay đổi',
                                  style: TextStyle(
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
        ],
      ),
    );
  }
}