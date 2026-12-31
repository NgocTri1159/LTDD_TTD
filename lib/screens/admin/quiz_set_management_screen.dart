import 'dart:convert';
import 'dart:core';
import 'dart:core' as core;
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/quiz_service.dart';

Widget buildSmartQuizImage(
  core.String source, {
  BoxFit fit = BoxFit.cover,
  required Widget fallback,
}) {
  final trimmed = source.trim();
  if (trimmed.isEmpty) return fallback;

  if (trimmed.startsWith('data:image')) {
    try {
      final commaIndex = trimmed.indexOf(',');
      if (commaIndex != -1) {
        final bytes = base64Decode(trimmed.substring(commaIndex + 1));
        return Image.memory(
          bytes,
          fit: fit,
          errorBuilder: (_, _, _) => fallback,
        );
      }
    } catch (_) {
      return fallback;
    }
  }

  return Image.network(trimmed, fit: fit, errorBuilder: (_, _, _) => fallback);
}

Future<core.String?> pickAndUploadQuizImage(
  BuildContext context, {
  required core.String folder,
}) async {
  final picker = ImagePicker();
  final XFile? picked = await picker.pickImage(
    source: ImageSource.gallery,
    maxWidth: 1024,
    maxHeight: 1024,
    imageQuality: 80,
  );

  if (picked == null) return null;

  final Uint8List bytes = await picked.readAsBytes();
  final ext = picked.name.contains('.')
      ? picked.name.split('.').last.toLowerCase()
      : 'jpg';
  final mimeExt = ext == 'jpg' ? 'jpeg' : ext;
  final fileName = '$folder/${core.DateTime.now().millisecondsSinceEpoch}.$ext';

  try {
    final supabase = Supabase.instance.client;
    await supabase.storage
        .from('quiz_images')
        .uploadBinary(
          fileName,
          bytes,
          fileOptions: FileOptions(contentType: 'image/$mimeExt', upsert: true),
        );
    return supabase.storage.from('quiz_images').getPublicUrl(fileName);
  } catch (_) {
    final base64Str = base64Encode(bytes);
    return 'data:image/$mimeExt;base64,$base64Str';
  }
}

core.String normalizeExamVisibility(core.Map<core.String, dynamic> item) {
  if (item.containsKey('cong_khai') && item['cong_khai'] != null) {
    return item['cong_khai'] == true ? 'public' : 'private';
  }
  final val = (item['trang_thai'] ?? 'public').toString().trim().toLowerCase();
  if (val == 'private' || val == 'rieng_tu' || val == 'draft') {
    return 'private';
  }
  return 'public';
}

// ============================================================================
// MÀN HÌNH 1: QUẢN LÝ BỘ ĐỀ
// ============================================================================

class QuizSetManagementScreen extends StatefulWidget {
  final bool showBackButton;

  const QuizSetManagementScreen({super.key, this.showBackButton = true});

  @override
  State<QuizSetManagementScreen> createState() =>
      _QuizSetManagementScreenState();
}

class _QuizSetManagementScreenState extends State<QuizSetManagementScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color cardLavender = Color(0xFFEEF2FF);
  static const Color bgLight = Color(0xFFF4F6FC);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  final SupabaseClient _supabase = Supabase.instance.client;
  final TextEditingController _searchController = TextEditingController();

  core.List<core.Map<core.String, dynamic>> _quizSets = [];
  core.List<core.Map<core.String, dynamic>> _subjects = [];
  core.Map<core.String, core.String> _creatorNames = {};

  bool _isLoading = true;
  core.String? _errorMessage;
  core.String _searchQuery = '';
  core.String _selectedSubjectFilter = 'all';
  core.String _selectedVisibilityFilter = 'all';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _selectedSubjectFilter != 'all' ||
      _selectedVisibilityFilter != 'all';

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedSubjectFilter = 'all';
      _selectedVisibilityFilter = 'all';
    });
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      core.List<core.Map<core.String, dynamic>> loadedSubjects = [];
      try {
        loadedSubjects = await QuizService.getSubjects();
      } catch (_) {
        try {
          final res = await _supabase.from('mon_hoc').select();
          loadedSubjects = (res as core.List)
              .map((e) => core.Map<core.String, dynamic>.from(e as core.Map))
              .toList();
        } catch (_) {}
      }

      final core.Map<core.String, core.String> userMap = {};
      try {
        final usersRes = await _supabase
            .from('nguoi_dung')
            .select('id, ho_ten, email');
        for (final row in (usersRes as core.List)) {
          if (row is core.Map) {
            final id = row['id']?.toString() ?? '';
            final name = (row['ho_ten'] ?? '').toString().trim();
            final email = (row['email'] ?? '').toString().trim();
            if (id.isNotEmpty) {
              userMap[id] = name.isNotEmpty
                  ? name
                  : (email.contains('@') ? email.split('@').first : 'Player');
            }
          }
        }
      } catch (_) {}

      // Đọc danh sách từ bảng de_thi
      final setsRes = await _supabase
          .from('de_thi')
          .select()
          .order('ngay_tao', ascending: false);

      final loadedSets = (setsRes as core.List)
          .map((e) => core.Map<core.String, dynamic>.from(e as core.Map))
          .toList();

      // Đếm số câu hỏi của từng đề theo cột de_thi_id
      try {
        final qRes = await _supabase.from('cau_hoi').select('id, de_thi_id');
        final core.Map<core.String, int> countMap = {};
        for (final q in (qRes as core.List)) {
          if (q is core.Map) {
            final setId = q['de_thi_id']?.toString() ?? '';
            if (setId.isNotEmpty) {
              countMap[setId] = (countMap[setId] ?? 0) + 1;
            }
          }
        }
        for (final s in loadedSets) {
          final id = s['id']?.toString() ?? '';
          s['_computed_question_count'] = countMap[id] ?? 0;
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _subjects = loadedSubjects;
        _creatorNames = userMap;
        _quizSets = loadedSets;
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

  core.String _getSubjectName(core.Map<core.String, dynamic> quizSet) {
    final directName =
        (quizSet['ten_mon'] ??
                quizSet['ten_mon_hoc'] ??
                quizSet['ten_chu_de'] ??
                quizSet['chu_de'] ??
                '')
            .toString()
            .trim();
    if (directName.isNotEmpty) return directName;

    final subjectId = (quizSet['mon_hoc_id'] ?? quizSet['chu_de_id'] ?? '')
        .toString();
    if (subjectId.isNotEmpty) {
      for (final s in _subjects) {
        if (s['id']?.toString() == subjectId) {
          return (s['ten_mon'] ??
                  s['ten_mon_hoc'] ??
                  s['ten_chu_de'] ??
                  s['ten'] ??
                  'Chung')
              .toString();
        }
      }
    }
    return 'Chung';
  }

  core.String _getCreatorName(core.Map<core.String, dynamic> quizSet) {
    final direct = (quizSet['ten_nguoi_tao'] ?? '').toString().trim();
    if (direct.isNotEmpty) return direct;

    final creatorId = (quizSet['nguoi_tao_id'] ?? quizSet['user_id'] ?? '')
        .toString();
    if (creatorId.isNotEmpty && _creatorNames.containsKey(creatorId)) {
      return _creatorNames[creatorId]!;
    }
    return 'Admin';
  }

  int _getQuestionCount(core.Map<core.String, dynamic> quizSet) {
    if (quizSet['_computed_question_count'] != null) {
      return quizSet['_computed_question_count'] as int;
    }
    final raw = quizSet['so_cau_hoi'] ?? quizSet['question_count'] ?? 0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  core.String _formatDuration(dynamic rawSecondsOrText) {
    if (rawSecondsOrText == null) return '20:00';
    final str = rawSecondsOrText.toString().trim();
    if (str.contains(':')) return str;
    final totalSeconds = int.tryParse(str) ?? 1200;
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  core.List<core.Map<core.String, dynamic>> get _filteredQuizSets {
    return _quizSets.where((item) {
      final title = (item['tieu_de'] ?? item['ten_bo_de'] ?? '')
          .toString()
          .toLowerCase();
      final subject = _getSubjectName(item);
      final creator = _getCreatorName(item).toLowerCase();
      final visibility = normalizeExamVisibility(item);

      if (_selectedSubjectFilter != 'all' &&
          subject != _selectedSubjectFilter) {
        return false;
      }

      if (_selectedVisibilityFilter != 'all' &&
          visibility != _selectedVisibilityFilter) {
        return false;
      }

      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        return title.contains(q) ||
            subject.toLowerCase().contains(q) ||
            creator.contains(q);
      }
      return true;
    }).toList();
  }

  Future<void> _deleteQuizSet(core.Map<core.String, dynamic> quizSet) async {
    final id = quizSet['id']?.toString() ?? '';
    final title = (quizSet['tieu_de'] ?? quizSet['ten_bo_de'] ?? 'bộ đề này')
        .toString();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFDC2626),
              size: 24,
            ),
            SizedBox(width: 8),
            Text(
              'Xóa bộ đề',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: darkText,
              ),
            ),
          ],
        ),
        content: Text(
          'Bạn có chắc chắn muốn xóa bộ đề "$title"? Toàn bộ câu hỏi bên trong cũng sẽ bị xóa.',
          style: const TextStyle(fontSize: 14, color: mutedText, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Hủy',
              style: TextStyle(fontWeight: FontWeight.w700, color: mutedText),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Xóa bộ đề',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || id.isEmpty) return;

    try {
      // Xóa đáp án -> câu hỏi -> đề thi
      final qList = await _supabase
          .from('cau_hoi')
          .select('id')
          .eq('de_thi_id', id);
      final qIds = (qList as core.List)
          .map((e) => (e as core.Map)['id']?.toString() ?? '')
          .where((qid) => qid.isNotEmpty)
          .toList();

      if (qIds.isNotEmpty) {
        try {
          await _supabase.from('dap_an').delete().inFilter('cau_hoi_id', qIds);
        } catch (_) {}
      }

      try {
        await _supabase.from('cau_hoi').delete().eq('de_thi_id', id);
      } catch (_) {}

      await _supabase.from('de_thi').delete().eq('id', id);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã xóa bộ đề thành công.'),
          backgroundColor: Color(0xFF16A34A),
        ),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi khi xóa: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _openQuizSetDetail({
    core.Map<core.String, dynamic>? quizSet,
  }) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => QuizSetDetailScreen(
          quizSet: quizSet,
          subjects: _subjects,
          creatorName: quizSet != null ? _getCreatorName(quizSet) : 'Admin',
        ),
      ),
    );

    if (changed == true && mounted) {
      await _loadData();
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
                          'Quản lý bộ đề',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Danh sách bộ đề, chủ đề và trạng thái hiển thị',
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
                    onTap: _loadData,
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
                  hintText: 'Tìm tên bộ đề, chủ đề, người tạo...',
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
    required core.String label,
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

  Widget _buildSummaryBar() {
    final total = _quizSets.length;
    final publicCount = _quizSets
        .where((s) => normalizeExamVisibility(s) == 'public')
        .length;
    final privateCount = total - publicCount;

    return Row(
      children: [
        _buildStatCard(
          label: 'Tất cả bộ đề',
          count: total,
          icon: Icons.folder_copy_rounded,
          color: primaryPurple,
          isSelected: _selectedVisibilityFilter == 'all',
          onTap: () => setState(() => _selectedVisibilityFilter = 'all'),
        ),
        const SizedBox(width: 10),
        _buildStatCard(
          label: 'Công khai',
          count: publicCount,
          icon: Icons.public_rounded,
          color: const Color(0xFF16A34A),
          isSelected: _selectedVisibilityFilter == 'public',
          onTap: () => setState(
            () => _selectedVisibilityFilter =
                _selectedVisibilityFilter == 'public' ? 'all' : 'public',
          ),
        ),
        const SizedBox(width: 10),
        _buildStatCard(
          label: 'Riêng tư',
          count: privateCount,
          icon: Icons.lock_rounded,
          color: const Color(0xFFD97706),
          isSelected: _selectedVisibilityFilter == 'private',
          onTap: () => setState(
            () => _selectedVisibilityFilter =
                _selectedVisibilityFilter == 'private' ? 'all' : 'private',
          ),
        ),
      ],
    );
  }

  Widget _buildSubjectFilterPanel(int filteredCount) {
    final subjectNames = <core.String>{
      'all',
      ..._quizSets.map(_getSubjectName),
    }.toList();

    if (!_selectedSubjectFilter.contains('all') &&
        !subjectNames.contains(_selectedSubjectFilter)) {
      _selectedSubjectFilter = 'all';
    }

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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: subjectNames.map((sub) {
                final isSelected = _selectedSubjectFilter == sub;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () => setState(() => _selectedSubjectFilter = sub),
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? primaryPurple
                            : const Color(0xFFF5F7FD),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? primaryPurple
                              : const Color(0xFFE1E5F5),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (sub != 'all') ...[
                            Icon(
                              Icons.menu_book_rounded,
                              size: 13.5,
                              color: isSelected ? Colors.white : primaryPurple,
                            ),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            sub == 'all' ? 'Tất cả môn học' : sub,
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
          ),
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
                'Hiển thị $filteredCount / ${_quizSets.length} bộ đề',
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

  Widget _buildVisibilityBadge(bool isPublic) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isPublic ? const Color(0xFFECFDF5) : const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPublic ? Icons.public_rounded : Icons.lock_rounded,
            size: 12,
            color: isPublic ? const Color(0xFF16A34A) : const Color(0xFFD97706),
          ),
          const SizedBox(width: 4),
          Text(
            isPublic ? 'Công khai' : 'Riêng tư',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isPublic
                  ? const Color(0xFF16A34A)
                  : const Color(0xFFD97706),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip(
    IconData icon,
    core.String label, {
    required Color iconColor,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: iconColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: iconColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuizSetCard(core.Map<core.String, dynamic> quizSet) {
    final title =
        (quizSet['tieu_de'] ?? quizSet['ten_bo_de'] ?? 'Bộ đề chưa đặt tên')
            .toString();
    final subject = _getSubjectName(quizSet);
    final questionCount = _getQuestionCount(quizSet);
    final creator = _getCreatorName(quizSet);
    final duration = _formatDuration(
      quizSet['thoi_gian_lam_bai'] ?? quizSet['thoi_gian'],
    );
    final imageUrl = (quizSet['anh_bia_url'] ?? quizSet['hinh_anh'] ?? '')
        .toString()
        .trim();
    final isPublic = normalizeExamVisibility(quizSet) == 'public';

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
      child: InkWell(
        onTap: () => _openQuizSetDetail(quizSet: quizSet),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                      color: cardLavender,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: primaryPurple.withValues(alpha: 0.22),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(13),
                      child: buildSmartQuizImage(
                        imageUrl,
                        fallback: const Icon(
                          Icons.quiz_rounded,
                          color: primaryPurple,
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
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
                            _buildVisibilityBadge(isPublic),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            const Icon(
                              Icons.person_outline_rounded,
                              size: 14,
                              color: mutedText,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Người tạo: $creator',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: mutedText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _infoChip(
                              Icons.menu_book_rounded,
                              subject,
                              iconColor: primaryPurple,
                              bgColor: const Color(0xFFEEF2FF),
                            ),
                            _infoChip(
                              Icons.format_list_numbered_rounded,
                              '$questionCount câu',
                              iconColor: const Color(0xFF0891B2),
                              bgColor: const Color(0xFFECFEFF),
                            ),
                            _infoChip(
                              Icons.timer_outlined,
                              duration,
                              iconColor: const Color(0xFFD97706),
                              bgColor: const Color(0xFFFEF3C7),
                            ),
                          ],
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
                    onPressed: () => _openQuizSetDetail(quizSet: quizSet),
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
                    onPressed: () => _deleteQuizSet(quizSet),
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: const Text('Xóa'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                      backgroundColor: const Color(0xFFFEF2F2),
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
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
    final filtered = _filteredQuizSets;
    final topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: bgLight,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'admin_quiz_set_add_fab',
        onPressed: () => _openQuizSetDetail(),
        backgroundColor: primaryPurple,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Thêm bộ đề',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          _buildHeader(topPadding),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: primaryPurple),
                  )
                : _errorMessage != null
                ? Center(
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
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: mutedText),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _loadData,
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
                  )
                : RefreshIndicator(
                    onRefresh: _loadData,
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
                              if (_quizSets.isNotEmpty) ...[
                                _buildSummaryBar(),
                                const SizedBox(height: 12),
                                _buildSubjectFilterPanel(filtered.length),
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
                                        Icons.folder_off_outlined,
                                        size: 46,
                                        color: Color(0xFFA5B4FC),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        _hasActiveFilters
                                            ? 'Không tìm thấy bộ đề phù hợp'
                                            : 'Chưa có bộ đề nào',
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
                                            : 'Nhấn nút "Thêm bộ đề" bên dưới để tạo bộ đề mới.',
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
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                        onPressed: _hasActiveFilters
                                            ? _resetFilters
                                            : () => _openQuizSetDetail(),
                                        icon: Icon(
                                          _hasActiveFilters
                                              ? Icons.refresh_rounded
                                              : Icons.add_rounded,
                                          size: 18,
                                        ),
                                        label: Text(
                                          _hasActiveFilters
                                              ? 'Xóa bộ lọc'
                                              : 'Tạo bộ đề ngay',
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                ...filtered.map(_buildQuizSetCard),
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
// MÀN HÌNH 2: CHI TIẾT BỘ ĐỀ & QUẢN LÍ DANH SÁCH CÂU HỎI
// ============================================================================

class QuizSetDetailScreen extends StatefulWidget {
  final core.Map<core.String, dynamic>? quizSet;
  final core.List<core.Map<core.String, dynamic>> subjects;
  final core.String creatorName;

  const QuizSetDetailScreen({
    super.key,
    this.quizSet,
    required this.subjects,
    required this.creatorName,
  });

  @override
  State<QuizSetDetailScreen> createState() => _QuizSetDetailScreenState();
}

class _QuizSetDetailScreenState extends State<QuizSetDetailScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color cardLavender = Color(0xFFEEF2FF);
  static const Color bgPage = Color(0xFFF3F5FC);
  static const Color fieldFill = Color(0xFFF7F8FD);
  static const Color fieldBorder = Color(0xFFE2E6F6);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  final SupabaseClient _supabase = Supabase.instance.client;
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descController = TextEditingController();

  core.String _coverImageSource = '';
  bool _isUploadingCover = false;
  bool _isLoadingBank = false;

  core.List<core.Map<core.String, dynamic>> _questions = [];
  core.String _selectedSubject = 'Lập trình';
  core.String _selectedDuration = '40:00';
  core.String _selectedVisibility = 'public'; // 'public' | 'private'

  bool _isLoadingQuestions = false;
  bool _isSaving = false;
  bool _hasChanges = false;

  static const core.List<core.String> _defaultSubjects = [
    'Lập trình',
    'Toán',
    'Địa lý',
    'Ngoại ngữ',
    'Ngữ văn',
    'Tin học',
  ];

  static const core.List<core.String> _durationOptions = [
    '10:00',
    '15:00',
    '20:00',
    '30:00',
    '40:00',
    '45:00',
    '50:00',
    '60:00',
  ];

  bool get _isEditing => widget.quizSet != null;
  core.String get _quizSetId => widget.quizSet?['id']?.toString() ?? '';

  core.List<core.String> get _subjectItems {
    final set = <core.String>{..._defaultSubjects};
    for (final s in widget.subjects) {
      final name =
          (s['ten_mon'] ??
                  s['ten_mon_hoc'] ??
                  s['ten_chu_de'] ??
                  s['ten'] ??
                  '')
              .toString()
              .trim();
      if (name.isNotEmpty) set.add(name);
    }
    if (_selectedSubject.isNotEmpty) set.add(_selectedSubject);
    return set.toList();
  }

  core.String? _getSelectedSubjectId() {
    for (final s in widget.subjects) {
      final name =
          (s['ten_mon'] ??
                  s['ten_mon_hoc'] ??
                  s['ten_chu_de'] ??
                  s['ten'] ??
                  '')
              .toString()
              .trim();
      if (name == _selectedSubject) {
        return s['id']?.toString();
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    if (widget.quizSet != null) {
      final qs = widget.quizSet!;
      _titleController.text = (qs['tieu_de'] ?? qs['ten_bo_de'] ?? '')
          .toString();
      _descController.text = (qs['mo_ta'] ?? '').toString();
      _coverImageSource = (qs['anh_bia_url'] ?? qs['hinh_anh'] ?? '')
          .toString()
          .trim();

      final rawSub =
          (qs['ten_mon'] ??
                  qs['ten_mon_hoc'] ??
                  qs['ten_chu_de'] ??
                  qs['chu_de'] ??
                  '')
              .toString()
              .trim();
      if (rawSub.isNotEmpty) {
        _selectedSubject = rawSub;
      } else {
        final subId = (qs['mon_hoc_id'] ?? '').toString();
        for (final s in widget.subjects) {
          if (s['id']?.toString() == subId) {
            _selectedSubject = (s['ten_mon'] ?? s['ten'] ?? _selectedSubject)
                .toString();
            break;
          }
        }
      }

      final rawTime = (qs['thoi_gian_lam_bai'] ?? qs['thoi_gian'] ?? '40:00')
          .toString();
      if (rawTime.contains(':')) {
        _selectedDuration = rawTime;
      } else {
        final sec = int.tryParse(rawTime) ?? 2400;
        final formatted =
            '${(sec ~/ 60).toString().padLeft(2, '0')}:${(sec % 60).toString().padLeft(2, '0')}';
        _selectedDuration = _durationOptions.contains(formatted)
            ? formatted
            : '40:00';
      }

      _selectedVisibility = normalizeExamVisibility(qs);
      _loadQuestions();
    } else {
      _titleController.text = 'Bộ đề mới';
      if (_subjectItems.isNotEmpty) {
        _selectedSubject = _subjectItems.first;
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  core.Map<core.String, dynamic> _mapDbQuestionToUi(
    core.Map<core.String, dynamic> q,
  ) {
    final rawAnswers = (q['dap_an'] as core.List?) ?? [];
    core.String correctText = (q['dap_an_dung'] ?? '').toString();
    final wrongList = <core.String>[];

    if (rawAnswers.isNotEmpty) {
      correctText = '';
      for (final ans in rawAnswers) {
        if (ans is core.Map) {
          final text = ans['noi_dung']?.toString() ?? '';
          final isRight =
              ans['la_dung'] == true ||
              ans['la_dap_an_dung'] == true ||
              ans['is_correct'] == true;
          if (isRight && correctText.isEmpty) {
            correctText = text;
          } else {
            wrongList.add(text);
          }
        }
      }
      if (correctText.isEmpty && wrongList.isNotEmpty) {
        correctText = wrongList.removeAt(0);
      }
    } else {
      if ((q['dap_an_sai_1'] ?? '').toString().isNotEmpty) {
        wrongList.add(q['dap_an_sai_1'].toString());
      }
      if ((q['dap_an_sai_2'] ?? '').toString().isNotEmpty) {
        wrongList.add(q['dap_an_sai_2'].toString());
      }
      if ((q['dap_an_sai_3'] ?? '').toString().isNotEmpty) {
        wrongList.add(q['dap_an_sai_3'].toString());
      }
    }

    while (wrongList.length < 3) {
      wrongList.add('');
    }

    return {
      if (q['id'] != null) 'id': q['id'],
      'noi_dung': (q['noi_dung'] ?? q['cau_hoi'] ?? '').toString(),
      'dap_an_dung': correctText,
      'dap_an_sai_1': wrongList[0],
      'dap_an_sai_2': wrongList[1],
      'dap_an_sai_3': wrongList[2],
      'hinh_anh_url': (q['hinh_anh_url'] ?? q['hinh_anh'] ?? '').toString(),
    };
  }

  Future<void> _loadQuestions() async {
    if (_quizSetId.isEmpty) return;
    setState(() => _isLoadingQuestions = true);
    try {
      final res = await _supabase
          .from('cau_hoi')
          .select('*, dap_an(*)')
          .eq('de_thi_id', _quizSetId)
          .order('thu_tu', ascending: true);
      if (!mounted) return;
      setState(() {
        _questions = (res as core.List)
            .map(
              (e) => _mapDbQuestionToUi(
                core.Map<core.String, dynamic>.from(e as core.Map),
              ),
            )
            .toList();
        _isLoadingQuestions = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingQuestions = false);
    }
  }

  Future<void> _insertQuestionWithAnswersToDb({
    required core.String deThiId,
    required core.String monHocId,
    required core.String? loaiCauHoiId,
    required core.Map<core.String, dynamic> uiQuestion,
    required int thuTu,
  }) async {
    final questionPayload = <core.String, dynamic>{
      'de_thi_id': deThiId,
      'mon_hoc_id': monHocId,
      'loai_cau_hoi_id': ?loaiCauHoiId,
      'noi_dung': uiQuestion['noi_dung'],
      if (uiQuestion['hinh_anh_url'] != null &&
          uiQuestion['hinh_anh_url'].toString().trim().isNotEmpty)
        'hinh_anh_url': uiQuestion['hinh_anh_url'].toString().trim(),
      'thu_tu': thuTu,
    };

    final insertedQ = await _supabase
        .from('cau_hoi')
        .insert(questionPayload)
        .select('id')
        .single();
    final cauHoiId = insertedQ['id'].toString();

    final rawOptions = <core.Map<core.String, dynamic>>[
      {
        'noi_dung': (uiQuestion['dap_an_dung'] ?? '').toString().trim(),
        'la_dung': true,
      },
      for (final key in ['dap_an_sai_1', 'dap_an_sai_2', 'dap_an_sai_3'])
        if ((uiQuestion[key] ?? '').toString().trim().isNotEmpty)
          {'noi_dung': uiQuestion[key].toString().trim(), 'la_dung': false},
    ];

    final answersPayload = core.List.generate(rawOptions.length, (idx) {
      return {
        'cau_hoi_id': cauHoiId,
        'noi_dung': rawOptions[idx]['noi_dung'],
        'la_dung': rawOptions[idx]['la_dung'],
        'thu_tu': idx + 1,
      };
    });

    if (answersPayload.isNotEmpty) {
      await _supabase.from('dap_an').insert(answersPayload);
    }
  }

  Future<void> _pickCoverFromDevice() async {
    if (_isUploadingCover) return;
    setState(() => _isUploadingCover = true);
    try {
      final uploaded = await pickAndUploadQuizImage(context, folder: 'covers');
      if (uploaded != null && mounted) {
        setState(() => _coverImageSource = uploaded);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể chọn ảnh: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isUploadingCover = false);
    }
  }

  Future<void> _openQuestionBankPicker() async {
    final subjectId = _getSelectedSubjectId();
    if (subjectId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Môn học này chưa có dữ liệu trong kho câu hỏi.'),
          backgroundColor: Color(0xFFD97706),
        ),
      );
      return;
    }

    setState(() => _isLoadingBank = true);
    core.List<core.Map<core.String, dynamic>> bankQuestions = [];

    try {
      bankQuestions = await QuizService.getQuestionsBySubject(subjectId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Lỗi tải kho câu hỏi: $e')));
        setState(() => _isLoadingBank = false);
      }
      return;
    }

    if (!mounted) return;
    setState(() => _isLoadingBank = false);

    if (bankQuestions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Môn học này chưa có câu hỏi nào trong kho!'),
          backgroundColor: Color(0xFFD97706),
        ),
      );
      return;
    }

    final selectedIds = <core.String>{};

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.78,
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Kho câu hỏi (${bankQuestions.length} câu)',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: darkText,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              setSheetState(() {
                                if (selectedIds.length ==
                                    bankQuestions.length) {
                                  selectedIds.clear();
                                } else {
                                  selectedIds.addAll(
                                    bankQuestions.map(
                                      (e) => e['id'].toString(),
                                    ),
                                  );
                                }
                              });
                            },
                            child: Text(
                              selectedIds.length == bankQuestions.length
                                  ? 'Bỏ chọn tất cả'
                                  : 'Chọn tất cả',
                              style: const TextStyle(
                                color: primaryPurple,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFECEFF9)),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: bankQuestions.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final q = bankQuestions[idx];
                          final id = q['id'].toString();
                          final isChecked = selectedIds.contains(id);
                          final answers = (q['dap_an'] as core.List?) ?? [];

                          return InkWell(
                            onTap: () {
                              setSheetState(() {
                                if (selectedIds.contains(id)) {
                                  selectedIds.remove(id);
                                } else {
                                  selectedIds.add(id);
                                }
                              });
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isChecked ? cardLavender : fieldFill,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isChecked
                                      ? primaryPurple
                                      : fieldBorder,
                                  width: isChecked ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Checkbox(
                                    value: isChecked,
                                    activeColor: primaryPurple,
                                    onChanged: (val) {
                                      setSheetState(() {
                                        if (val == true) {
                                          selectedIds.add(id);
                                        } else {
                                          selectedIds.remove(id);
                                        }
                                      });
                                    },
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Câu #${idx + 1}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                            color: primaryPurple,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          q['noi_dung']?.toString() ?? '',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                            color: darkText,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${answers.length} đáp án',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: mutedText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: selectedIds.isEmpty
                              ? null
                              : () async {
                                  final chosen = bankQuestions
                                      .where(
                                        (q) => selectedIds.contains(
                                          q['id'].toString(),
                                        ),
                                      )
                                      .toList();
                                  Navigator.pop(ctx);
                                  await _importFromBank(chosen);
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryPurple,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            selectedIds.isEmpty
                                ? 'Chọn câu hỏi để thêm'
                                : 'Thêm ${selectedIds.length} câu hỏi vào bộ đề',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _importFromBank(
    core.List<core.Map<core.String, dynamic>> chosen,
  ) async {
    final subjectId =
        _getSelectedSubjectId() ??
        (widget.quizSet?['mon_hoc_id']?.toString() ?? '');
    final qType = await _supabase
        .from('loai_cau_hoi')
        .select('id')
        .limit(1)
        .maybeSingle();
    final loaiCauHoiId = qType?['id']?.toString();

    for (final q in chosen) {
      final mapped = _mapDbQuestionToUi(q)..remove('id');

      if (_isEditing && _quizSetId.isNotEmpty) {
        try {
          await _insertQuestionWithAnswersToDb(
            deThiId: _quizSetId,
            monHocId: subjectId,
            loaiCauHoiId: loaiCauHoiId,
            uiQuestion: mapped,
            thuTu: _questions.length + 1,
          );
          _hasChanges = true;
        } catch (_) {}
      } else {
        setState(() => _questions.add(mapped));
      }
    }

    if (_isEditing && _quizSetId.isNotEmpty) {
      await _loadQuestions();
    }
  }

  int _durationToSeconds(core.String mmss) {
    final parts = mmss.split(':');
    if (parts.length != 2) return 2400;
    final m = int.tryParse(parts[0]) ?? 40;
    final s = int.tryParse(parts[1]) ?? 0;
    return m * 60 + s;
  }

  Future<void> _saveQuizSet() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập tên bộ đề.'),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final currentUid = FirebaseAuth.instance.currentUser?.uid;
      final seconds = _durationToSeconds(_selectedDuration);
      String? subjectId = _getSelectedSubjectId();

      if (subjectId == null || subjectId == 'khac') {
        final existingOther = await _supabase
            .from('mon_hoc')
            .select('id')
            .ilike('ten_mon', _selectedSubject)
            .limit(1)
            .maybeSingle();
        if (existingOther != null && existingOther['id'] != null) {
          subjectId = existingOther['id'].toString();
        } else {
          final insertedSub = await _supabase
              .from('mon_hoc')
              .insert({'ten_mon': _selectedSubject})
              .select('id')
              .single();
          subjectId = insertedSub['id'].toString();
        }
      }

      final payload = <core.String, dynamic>{
        'tieu_de': title,
        'mo_ta': _descController.text.trim(),
        'mon_hoc_id': subjectId,
        'cong_khai': _selectedVisibility == 'public',
        'trang_thai': 'da_xuat_ban',
        'anh_bia_url': _coverImageSource.isNotEmpty ? _coverImageSource : null,
      };

      core.String targetDeThiId = _quizSetId;

      if (_isEditing && _quizSetId.isNotEmpty) {
        await _supabase.from('de_thi').update(payload).eq('id', _quizSetId);
      } else {
        if (currentUid != null) {
          payload['nguoi_tao_id'] = currentUid;
        }
        final inserted = await _supabase
            .from('de_thi')
            .insert(payload)
            .select()
            .single();
        targetDeThiId = inserted['id']?.toString() ?? '';

        final qType = await _supabase
            .from('loai_cau_hoi')
            .select('id')
            .limit(1)
            .maybeSingle();
        final loaiCauHoiId = qType?['id']?.toString();

        for (int i = 0; i < _questions.length; i++) {
          await _insertQuestionWithAnswersToDb(
            deThiId: targetDeThiId,
            monHocId: subjectId,
            loaiCauHoiId: loaiCauHoiId,
            uiQuestion: _questions[i],
            thuTu: i + 1,
          );
        }
      }

      if (targetDeThiId.isNotEmpty) {
        try {
          await _supabase
              .from('de_thi')
              .update({'thoi_gian_lam_bai': seconds})
              .eq('id', targetDeThiId);
        } catch (_) {
          try {
            await _supabase
                .from('de_thi')
                .update({'thoi_gian': seconds})
                .eq('id', targetDeThiId);
          } catch (_) {}
        }
      }

      _hasChanges = true;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã lưu bộ đề thành công!'),
          backgroundColor: Color(0xFF16A34A),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi lưu bộ đề: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _openQuestionEditor({
    core.Map<core.String, dynamic>? question,
    int? index,
  }) async {
    final result = await Navigator.push<core.Map<core.String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => QuestionEditorScreen(
          quizTitle: _titleController.text.trim().isEmpty
              ? 'Bộ đề'
              : _titleController.text.trim(),
          creatorName: widget.creatorName,
          question: question,
        ),
      ),
    );

    if (result == null || !mounted) return;

    if (_isEditing && _quizSetId.isNotEmpty) {
      try {
        final qId = question?['id']?.toString() ?? '';
        final subjectId =
            _getSelectedSubjectId() ??
            (widget.quizSet?['mon_hoc_id']?.toString() ?? '');
        final qType = await _supabase
            .from('loai_cau_hoi')
            .select('id')
            .limit(1)
            .maybeSingle();
        final loaiCauHoiId = qType?['id']?.toString();

        if (qId.isNotEmpty) {
          await _supabase
              .from('cau_hoi')
              .update({
                'noi_dung': result['noi_dung'],
                'hinh_anh_url': result['hinh_anh_url'],
              })
              .eq('id', qId);

          await _supabase.from('dap_an').delete().eq('cau_hoi_id', qId);

          final rawOptions = <core.Map<core.String, dynamic>>[
            {
              'noi_dung': (result['dap_an_dung'] ?? '').toString().trim(),
              'la_dung': true,
            },
            for (final key in ['dap_an_sai_1', 'dap_an_sai_2', 'dap_an_sai_3'])
              if ((result[key] ?? '').toString().trim().isNotEmpty)
                {'noi_dung': result[key].toString().trim(), 'la_dung': false},
          ];

          final answersPayload = core.List.generate(rawOptions.length, (idx) {
            return {
              'cau_hoi_id': qId,
              'noi_dung': rawOptions[idx]['noi_dung'],
              'la_dung': rawOptions[idx]['la_dung'],
              'thu_tu': idx + 1,
            };
          });

          if (answersPayload.isNotEmpty) {
            await _supabase.from('dap_an').insert(answersPayload);
          }
        } else {
          await _insertQuestionWithAnswersToDb(
            deThiId: _quizSetId,
            monHocId: subjectId,
            loaiCauHoiId: loaiCauHoiId,
            uiQuestion: result,
            thuTu: _questions.length + 1,
          );
        }
        _hasChanges = true;
        await _loadQuestions();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Lỗi lưu câu hỏi: $e')));
      }
    } else {
      setState(() {
        if (index != null) {
          _questions[index] = result;
        } else {
          _questions.add(result);
        }
      });
    }
  }

  Future<void> _deleteQuestion(int index) async {
    final q = _questions[index];
    final qId = q['id']?.toString() ?? '';

    if (_isEditing && qId.isNotEmpty) {
      try {
        try {
          await _supabase.from('dap_an').delete().eq('cau_hoi_id', qId);
        } catch (_) {}
        await _supabase.from('cau_hoi').delete().eq('id', qId);
        _hasChanges = true;
      } catch (_) {}
    }

    setState(() {
      _questions.removeAt(index);
    });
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
          constraints: const BoxConstraints(maxWidth: 720),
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
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _titleController.text.trim().isEmpty
                          ? (_isEditing ? 'Chỉnh sửa bộ đề' : 'Tạo bộ đề mới')
                          : _titleController.text.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Người tạo: ${widget.creatorName}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFDCE0FF),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              InkWell(
                onTap: _isSaving ? null : _saveQuizSet,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _isSaving
                      ? const Padding(
                          padding: EdgeInsets.all(10),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.save_outlined,
                          color: Colors.white,
                          size: 22,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    IconData icon,
    core.String title, {
    Widget? trailing,
  }) {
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
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: darkText,
            ),
          ),
        ),
        ?trailing,
      ],
    );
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

  InputDecoration _inputBoxDecoration({
    core.String? hintText,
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
    );
  }

  Widget _buildVisibilitySelector() {
    final isPublic = _selectedVisibility == 'public';

    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => setState(() => _selectedVisibility = 'public'),
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: isPublic ? const Color(0xFFECFDF5) : fieldFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isPublic ? const Color(0xFF16A34A) : fieldBorder,
                  width: isPublic ? 1.6 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.public_rounded,
                    size: 20,
                    color: isPublic ? const Color(0xFF16A34A) : mutedText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Công khai',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: isPublic
                                ? const Color(0xFF16A34A)
                                : darkText,
                          ),
                        ),
                        const Text(
                          'Hiển thị cho mọi người',
                          style: TextStyle(fontSize: 11, color: mutedText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: InkWell(
            onTap: () => setState(() => _selectedVisibility = 'private'),
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: !isPublic ? const Color(0xFFFFFBEB) : fieldFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: !isPublic ? const Color(0xFFD97706) : fieldBorder,
                  width: !isPublic ? 1.6 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 20,
                    color: !isPublic ? const Color(0xFFD97706) : mutedText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Riêng tư',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: !isPublic
                                ? const Color(0xFFD97706)
                                : darkText,
                          ),
                        ),
                        const Text(
                          'Chỉ mình bạn quản lý',
                          style: TextStyle(fontSize: 11, color: mutedText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _hasChanges);
      },
      child: Scaffold(
        backgroundColor: bgPage,
        body: Column(
          children: [
            _buildHeader(topPadding),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Card 1: Thông tin bộ đề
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
                                'Thông tin bộ đề',
                              ),
                              const SizedBox(height: 16),
                              Center(
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    InkWell(
                                      onTap: _pickCoverFromDevice,
                                      borderRadius: BorderRadius.circular(18),
                                      child: Container(
                                        width: 116,
                                        height: 116,
                                        decoration: BoxDecoration(
                                          color: cardLavender,
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                          border: Border.all(
                                            color: primaryPurple.withValues(
                                              alpha: 0.3,
                                            ),
                                            width: 1.5,
                                          ),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          child: _isUploadingCover
                                              ? const Center(
                                                  child:
                                                      CircularProgressIndicator(
                                                        color: primaryPurple,
                                                        strokeWidth: 2.5,
                                                      ),
                                                )
                                              : buildSmartQuizImage(
                                                  _coverImageSource,
                                                  fallback: const Column(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .add_photo_alternate_outlined,
                                                        size: 34,
                                                        color: primaryPurple,
                                                      ),
                                                      SizedBox(height: 5),
                                                      Text(
                                                        'Chọn ảnh bìa',
                                                        style: TextStyle(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: darkText,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ),
                                    if (_coverImageSource.isNotEmpty)
                                      Positioned(
                                        right: -6,
                                        top: -6,
                                        child: InkWell(
                                          onTap: () => setState(
                                            () => _coverImageSource = '',
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFDC2626),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.close_rounded,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              _buildFieldLabel(
                                'Tên bộ đề *',
                                Icons.title_rounded,
                              ),
                              TextField(
                                controller: _titleController,
                                onChanged: (_) => setState(() {}),
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: darkText,
                                ),
                                decoration: _inputBoxDecoration(
                                  hintText: 'Nhập tên bộ đề...',
                                ),
                              ),
                              const SizedBox(height: 14),
                              _buildFieldLabel(
                                'Mô tả ngắn',
                                Icons.notes_rounded,
                              ),
                              TextField(
                                controller: _descController,
                                maxLines: 2,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: darkText,
                                ),
                                decoration: _inputBoxDecoration(
                                  hintText:
                                      'Nhập mô tả cho bộ đề (không bắt buộc)...',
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
                                          'Môn học',
                                          Icons.menu_book_rounded,
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: fieldFill,
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            border: Border.all(
                                              color: fieldBorder,
                                            ),
                                          ),
                                          child: DropdownButtonHideUnderline(
                                            child: DropdownButton<core.String>(
                                              value: _selectedSubject,
                                              isExpanded: true,
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: darkText,
                                              ),
                                              items: _subjectItems
                                                  .map(
                                                    (s) => DropdownMenuItem(
                                                      value: s,
                                                      child: Text(s),
                                                    ),
                                                  )
                                                  .toList(),
                                              onChanged: (val) {
                                                if (val != null) {
                                                  setState(
                                                    () =>
                                                        _selectedSubject = val,
                                                  );
                                                }
                                              },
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
                                          'Thời gian',
                                          Icons.timer_outlined,
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: fieldFill,
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            border: Border.all(
                                              color: fieldBorder,
                                            ),
                                          ),
                                          child: DropdownButtonHideUnderline(
                                            child: DropdownButton<core.String>(
                                              value: _selectedDuration,
                                              isExpanded: true,
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: darkText,
                                              ),
                                              items: _durationOptions
                                                  .map(
                                                    (d) => DropdownMenuItem(
                                                      value: d,
                                                      child: Text(d),
                                                    ),
                                                  )
                                                  .toList(),
                                              onChanged: (val) {
                                                if (val != null) {
                                                  setState(
                                                    () =>
                                                        _selectedDuration = val,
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
                              _buildFieldLabel(
                                'Chế độ hiển thị',
                                Icons.visibility_outlined,
                              ),
                              _buildVisibilitySelector(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Card 2: Danh sách câu hỏi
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
                                Icons.quiz_outlined,
                                'Danh sách câu hỏi (${_questions.length})',
                              ),
                              const SizedBox(height: 14),
                              if (_isLoadingQuestions)
                                const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(24),
                                    child: CircularProgressIndicator(
                                      color: primaryPurple,
                                    ),
                                  ),
                                )
                              else if (_questions.isEmpty)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 28,
                                    horizontal: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: fieldFill,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: fieldBorder),
                                  ),
                                  child: const Column(
                                    children: [
                                      Icon(
                                        Icons.playlist_add_rounded,
                                        size: 38,
                                        color: Color(0xFFA5B4FC),
                                      ),
                                      SizedBox(height: 8),
                                      Text(
                                        'Chưa có câu hỏi nào trong bộ đề',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: darkText,
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'Bấm "Chọn từ kho" hoặc "Thêm câu mới" bên dưới để bổ sung.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                ListView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: _questions.length,
                                  itemBuilder: (_, idx) {
                                    final q = _questions[idx];
                                    final content =
                                        (q['noi_dung'] ??
                                                q['cau_hoi'] ??
                                                'Câu hỏi ${idx + 1}')
                                            .toString();
                                    final correctAns =
                                        (q['dap_an_dung'] ??
                                                q['correct_answer'] ??
                                                '')
                                            .toString();
                                    final qImg =
                                        (q['hinh_anh_url'] ??
                                                q['hinh_anh'] ??
                                                '')
                                            .toString()
                                            .trim();

                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 10),
                                      decoration: BoxDecoration(
                                        color: fieldFill,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: fieldBorder),
                                      ),
                                      child: InkWell(
                                        onTap: () => _openQuestionEditor(
                                          question: q,
                                          index: idx,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                        child: Padding(
                                          padding: const EdgeInsets.all(10),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 48,
                                                height: 48,
                                                decoration: BoxDecoration(
                                                  color: cardLavender,
                                                  borderRadius:
                                                      BorderRadius.circular(11),
                                                ),
                                                child: ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(11),
                                                  child: buildSmartQuizImage(
                                                    qImg,
                                                    fallback: Center(
                                                      child: Text(
                                                        '#${idx + 1}',
                                                        style: const TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          color: primaryPurple,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 11),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      content,
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 13.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: darkText,
                                                      ),
                                                    ),
                                                    if (correctAns
                                                        .isNotEmpty) ...[
                                                      const SizedBox(height: 4),
                                                      Row(
                                                        children: [
                                                          const Icon(
                                                            Icons
                                                                .check_circle_rounded,
                                                            size: 13,
                                                            color: Color(
                                                              0xFF16A34A,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            width: 4,
                                                          ),
                                                          Expanded(
                                                            child: Text(
                                                              correctAns,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: const TextStyle(
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: Color(
                                                                  0xFF16A34A,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                              IconButton(
                                                icon: const Icon(
                                                  Icons.delete_outline_rounded,
                                                  color: Color(0xFFDC2626),
                                                  size: 20,
                                                ),
                                                onPressed: () =>
                                                    _deleteQuestion(idx),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: _isLoadingBank
                                          ? null
                                          : _openQuestionBankPicker,
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 13,
                                        ),
                                        backgroundColor: cardLavender,
                                        side: BorderSide(
                                          color: primaryPurple.withValues(
                                            alpha: 0.4,
                                          ),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      icon: _isLoadingBank
                                          ? const SizedBox(
                                              width: 17,
                                              height: 17,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: primaryPurple,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.library_add_check_outlined,
                                              color: primaryPurple,
                                              size: 19,
                                            ),
                                      label: const Text(
                                        'Chọn từ kho',
                                        style: TextStyle(
                                          color: primaryPurple,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _openQuestionEditor(),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 13,
                                        ),
                                        backgroundColor: Colors.white,
                                        side: BorderSide(
                                          color: primaryPurple.withValues(
                                            alpha: 0.4,
                                          ),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.add_circle_outline_rounded,
                                        color: primaryPurple,
                                        size: 19,
                                      ),
                                      label: const Text(
                                        'Thêm câu mới',
                                        style: TextStyle(
                                          color: primaryPurple,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Thanh nút hành động dưới cùng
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
                                  onPressed: _isSaving
                                      ? null
                                      : () =>
                                            Navigator.pop(context, _hasChanges),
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
                                  onPressed: _isSaving ? null : _saveQuizSet,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryPurple,
                                    foregroundColor: Colors.white,
                                    elevation: 2,
                                    shadowColor: primaryPurple.withValues(
                                      alpha: 0.35,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon: _isSaving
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
                                              : Icons
                                                    .add_circle_outline_rounded,
                                          size: 20,
                                        ),
                                  label: Text(
                                    _isEditing ? 'Lưu thay đổi' : 'Lưu bộ đề',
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
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// MÀN HÌNH 3: QUẢN LÍ CÂU HỎI (THÊM / SỬA CHI TIẾT CÂU HỎI)
// ============================================================================

class QuestionEditorScreen extends StatefulWidget {
  final core.String quizTitle;
  final core.String creatorName;
  final core.Map<core.String, dynamic>? question;

  const QuestionEditorScreen({
    super.key,
    required this.quizTitle,
    required this.creatorName,
    this.question,
  });

  @override
  State<QuestionEditorScreen> createState() => _QuestionEditorScreenState();
}

class _QuestionEditorScreenState extends State<QuestionEditorScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color cardLavender = Color(0xFFEEF2FF);
  static const Color bgPage = Color(0xFFF3F5FC);
  static const Color fieldFill = Color(0xFFF7F8FD);
  static const Color fieldBorder = Color(0xFFE2E6F6);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  final TextEditingController _questionController = TextEditingController();
  final TextEditingController _correctAnswerController =
      TextEditingController();
  final TextEditingController _wrong1Controller = TextEditingController();
  final TextEditingController _wrong2Controller = TextEditingController();
  final TextEditingController _wrong3Controller = TextEditingController();

  core.String _questionImageSource = '';
  bool _isUploadingQuestionImg = false;

  bool get _isEditing => widget.question != null;

  @override
  void initState() {
    super.initState();
    final q = widget.question;
    if (q != null) {
      _questionController.text = (q['noi_dung'] ?? q['cau_hoi'] ?? '')
          .toString();
      _questionImageSource = (q['hinh_anh_url'] ?? q['hinh_anh'] ?? '')
          .toString()
          .trim();
      _correctAnswerController.text =
          (q['dap_an_dung'] ?? q['correct_answer'] ?? '').toString();
      _wrong1Controller.text = (q['dap_an_sai_1'] ?? '').toString();
      _wrong2Controller.text = (q['dap_an_sai_2'] ?? '').toString();
      _wrong3Controller.text = (q['dap_an_sai_3'] ?? '').toString();
    }
  }

  @override
  void dispose() {
    _questionController.dispose();
    _correctAnswerController.dispose();
    _wrong1Controller.dispose();
    _wrong2Controller.dispose();
    _wrong3Controller.dispose();
    super.dispose();
  }

  Future<void> _pickQuestionImageFromDevice() async {
    if (_isUploadingQuestionImg) return;
    setState(() => _isUploadingQuestionImg = true);
    try {
      final uploaded = await pickAndUploadQuizImage(
        context,
        folder: 'questions',
      );
      if (uploaded != null && mounted) {
        setState(() => _questionImageSource = uploaded);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể chọn ảnh: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isUploadingQuestionImg = false);
    }
  }

  void _saveQuestion() {
    final content = _questionController.text.trim();
    final correct = _correctAnswerController.text.trim();
    final w1 = _wrong1Controller.text.trim();
    final w2 = _wrong2Controller.text.trim();
    final w3 = _wrong3Controller.text.trim();

    if (content.isEmpty || correct.isEmpty || w1.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Vui lòng nhập nội dung câu hỏi, đáp án đúng và ít nhất 1 đáp án sai.',
          ),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }

    final result = <core.String, dynamic>{
      'id': ?widget.question?['id'],
      'noi_dung': content,
      'dap_an_dung': correct,
      'dap_an_sai_1': w1,
      'dap_an_sai_2': w2,
      'dap_an_sai_3': w3,
      'hinh_anh_url': _questionImageSource.isNotEmpty
          ? _questionImageSource
          : null,
    };

    Navigator.pop(context, result);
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
          constraints: const BoxConstraints(maxWidth: 720),
          child: Row(
            children: [
              InkWell(
                onTap: () => Navigator.pop(context),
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
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _isEditing ? 'Chỉnh sửa câu hỏi' : 'Thêm câu hỏi mới',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.quizTitle} • ${widget.creatorName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFDCE0FF),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              InkWell(
                onTap: _saveQuestion,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.save_outlined,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(IconData icon, core.String title) {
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

  InputDecoration _fieldDecoration({
    required core.String hint,
    Color borderColor = fieldBorder,
    Color fillColor = fieldFill,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF9AA0BC), fontSize: 13.5),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: fillColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor, width: 1.3),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor, width: 1.3),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: borderColor == fieldBorder ? primaryPurple : borderColor,
          width: 1.7,
        ),
      ),
    );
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
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Card 1: Nội dung & hình ảnh câu hỏi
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
                              Icons.help_outline_rounded,
                              'Nội dung câu hỏi',
                            ),
                            const SizedBox(height: 16),
                            Center(
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  InkWell(
                                    onTap: _pickQuestionImageFromDevice,
                                    borderRadius: BorderRadius.circular(18),
                                    child: Container(
                                      width: 116,
                                      height: 116,
                                      decoration: BoxDecoration(
                                        color: cardLavender,
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: primaryPurple.withValues(
                                            alpha: 0.3,
                                          ),
                                          width: 1.5,
                                        ),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(16),
                                        child: _isUploadingQuestionImg
                                            ? const Center(
                                                child:
                                                    CircularProgressIndicator(
                                                      color: primaryPurple,
                                                      strokeWidth: 2.5,
                                                    ),
                                              )
                                            : buildSmartQuizImage(
                                                _questionImageSource,
                                                fallback: const Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .add_photo_alternate_outlined,
                                                      size: 34,
                                                      color: primaryPurple,
                                                    ),
                                                    SizedBox(height: 5),
                                                    Text(
                                                      'Ảnh minh họa',
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: darkText,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                  if (_questionImageSource.isNotEmpty)
                                    Positioned(
                                      right: -6,
                                      top: -6,
                                      child: InkWell(
                                        onTap: () => setState(
                                          () => _questionImageSource = '',
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: const BoxDecoration(
                                            color: Color(0xFFDC2626),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.close_rounded,
                                            size: 14,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Row(
                              children: [
                                Icon(
                                  Icons.edit_note_rounded,
                                  size: 16,
                                  color: primaryPurple,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Đề bài / Câu hỏi *',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: darkText,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _questionController,
                              maxLines: 3,
                              onChanged: (_) => setState(() {}),
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.4,
                                color: darkText,
                              ),
                              decoration: _fieldDecoration(
                                hint: 'Nhập nội dung câu hỏi...',
                                suffixIcon: _questionController.text.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                          color: mutedText,
                                        ),
                                        onPressed: () {
                                          _questionController.clear();
                                          setState(() {});
                                        },
                                      )
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Card 2: Các đáp án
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
                              Icons.fact_check_outlined,
                              'Các phương án trả lời',
                            ),
                            const SizedBox(height: 16),
                            const Row(
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 16,
                                  color: Color(0xFF16A34A),
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Đáp án đúng *',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF16A34A),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _correctAnswerController,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: darkText,
                              ),
                              decoration: _fieldDecoration(
                                hint: 'Nhập đáp án đúng...',
                                borderColor: const Color(0xFF6EE7B7),
                                fillColor: const Color(0xFFECFDF5),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Row(
                              children: [
                                Icon(
                                  Icons.cancel_outlined,
                                  size: 16,
                                  color: Color(0xFFDC2626),
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Các đáp án sai *',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFDC2626),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _wrong1Controller,
                              style: const TextStyle(
                                fontSize: 14,
                                color: darkText,
                              ),
                              decoration: _fieldDecoration(
                                hint: 'Đáp án sai 1 (bắt buộc)...',
                                borderColor: const Color(0xFFFCA5A5),
                                fillColor: const Color(0xFFFEF2F2),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _wrong2Controller,
                              style: const TextStyle(
                                fontSize: 14,
                                color: darkText,
                              ),
                              decoration: _fieldDecoration(
                                hint: 'Đáp án sai 2...',
                                borderColor: const Color(0xFFFCA5A5),
                                fillColor: const Color(0xFFFEF2F2),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _wrong3Controller,
                              style: const TextStyle(
                                fontSize: 14,
                                color: darkText,
                              ),
                              decoration: _fieldDecoration(
                                hint: 'Đáp án sai 3...',
                                borderColor: const Color(0xFFFCA5A5),
                                fillColor: const Color(0xFFFEF2F2),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Thanh nút hành động dưới cùng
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
                                onPressed: () => Navigator.pop(context),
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
                                onPressed: _saveQuestion,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryPurple,
                                  foregroundColor: Colors.white,
                                  elevation: 2,
                                  shadowColor: primaryPurple.withValues(
                                    alpha: 0.35,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(Icons.save_rounded, size: 20),
                                label: Text(
                                  _isEditing ? 'Lưu thay đổi' : 'Lưu câu hỏi',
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
        ],
      ),
    );
  }
}
