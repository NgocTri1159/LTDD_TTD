import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import '../../services/achievement_service.dart';
import '../../services/rank_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color secondaryPurple = Color(0xFF474DD6);
  static const Color cardLavender = Color(0xFFECEEFF);
  static const Color accentOrange = Color(0xFFF79E1B);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6E7191);
  static const Color pageBg = Color(0xFFF9FAFF);

  final SupabaseClient _supabase = Supabase.instance.client;
  final ImagePicker _picker = ImagePicker();

  bool _isLoading = true;
  bool _isSaving = false;

  String _displayName = '';
  String _email = '';
  String _avatarUrl = '';
  String _bio = 'Đây là những dòng mô tả về mình.';
  int _level = 1;
  int _currentExp = 0;
  double _levelProgress = 0.05;
  String _rankTitle = 'ĐỒNG';
  int _rankPoints = 0;
  List<AchievementItem> _achievements = [];

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  User? get _firebaseUser => FirebaseAuth.instance.currentUser;

  Future<void> _loadProfileData() async {
    final user = _firebaseUser;
    if (user == null) {
      setState(() => _isLoading = false);
      return;
    }

    final fallbackName =
        (user.displayName != null && user.displayName!.trim().isNotEmpty)
        ? user.displayName!.trim()
        : (user.email?.split('@').first ?? 'Player');

    setState(() {
      _displayName = fallbackName;
      _email = user.email ?? '';
      _avatarUrl = user.photoURL ?? '';
    });

    try {
      Map<String, dynamic>? row;

      // 1. Tìm theo email
      if (user.email != null && user.email!.isNotEmpty) {
        row = await _supabase
            .from('nguoi_dung')
            .select()
            .ilike('email', user.email!)
            .maybeSingle();
      }

      // 2. Fallback tìm theo cột id nếu chưa thấy
      if (row == null) {
        try {
          row = await _supabase
              .from('nguoi_dung')
              .select()
              .eq('id', user.uid)
              .maybeSingle();
        } catch (_) {}
      }

      if (row != null && mounted) {
        final dbName = (row['ten_hien_thi'] ?? row['ho_ten'] ?? '').toString();
        final dbAvatar = (row['anh_dai_dien'] ?? row['avatar_url'] ?? '')
            .toString();
        final dbBio = (row['mo_ta'] ?? '').toString();
        final dbLevel = int.tryParse((row['cap_do'] ?? '1').toString()) ?? 1;
        final dbExp =
            int.tryParse((row['diem_kinh_nghiem'] ?? '0').toString()) ?? 0;
        final dbRankPoints =
            int.tryParse((row['diem_rank'] ?? '0').toString()) ?? 0;
        final dbRank = (row['hang'] ?? '').toString();

        setState(() {
          if (dbName.trim().isNotEmpty) _displayName = dbName.trim();
          if (dbAvatar.trim().isNotEmpty) _avatarUrl = dbAvatar.trim();
          if (dbBio.trim().isNotEmpty) _bio = dbBio.trim();
          _level = dbLevel;
          _currentExp = dbExp % 100;
          _levelProgress = ((dbExp % 100) / 100).clamp(0.05, 1.0);
          _rankPoints = dbRankPoints;
          _rankTitle = dbRank.trim().isNotEmpty
              ? dbRank.trim().toUpperCase()
              : RankService.getRankFromPoints(dbRankPoints);
        });
      }

      final badges = await AchievementService.getUserAchievements(
        rankPoints: _rankPoints,
      );
      if (mounted) setState(() => _achievements = badges);
    } catch (e) {
      debugPrint('LOAD PROFILE ERROR: $e');
      _showSnack(_formatErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: isError
            ? const Color(0xFFD32F2F)
            : const Color(0xFF2E7D32),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        duration: Duration(seconds: isError ? 4 : 2),
        action: isError
            ? SnackBarAction(
                label: 'Đóng',
                textColor: Colors.white,
                onPressed: () => messenger.hideCurrentSnackBar(),
              )
            : null,
      ),
    );
  }

  String _formatErrorMessage(Object error) {
    final raw = error.toString().toLowerCase();
    if (raw.contains('42501') || raw.contains('permission denied')) {
      return 'Không có quyền cập nhật dữ liệu. Vui lòng kiểm tra quyền bảng trên Supabase.';
    }
    if (raw.contains('bucket') || raw.contains('storage')) {
      return 'Lỗi tải ảnh lên máy chủ. Vui lòng thử lại sau.';
    }
    if (raw.contains('network') ||
        raw.contains('socket') ||
        raw.contains('failed host lookup')) {
      return 'Mất kết nối mạng. Vui lòng kiểm tra Internet và thử lại.';
    }
    return 'Đã xảy ra lỗi khi cập nhật hồ sơ. Vui lòng thử lại.';
  }

  Future<void> _saveProfileToSupabase({
    String? newName,
    String? newAvatarUrl,
    String? newBio,
  }) async {
    final user = _firebaseUser;
    if (user == null) {
      _showSnack('Bạn chưa đăng nhập. Vui lòng đăng nhập lại.', isError: true);
      return;
    }

    final updatedName = (newName ?? _displayName).trim();
    final updatedAvatar = (newAvatarUrl ?? _avatarUrl).trim();
    final updatedBio = (newBio ?? _bio).trim();

    if (updatedName.isEmpty) {
      _showSnack('Tên hiển thị không được để trống.', isError: true);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final payload = <String, dynamic>{
        'ten_hien_thi': updatedName,
        'anh_dai_dien': updatedAvatar,
        'mo_ta': updatedBio,
      };

      var updatedRows = [];

      // 1. Cập nhật theo email
      if (user.email != null && user.email!.isNotEmpty) {
        updatedRows = await _supabase
            .from('nguoi_dung')
            .update(payload)
            .ilike('email', user.email!)
            .select();
      }

      // 2. Fallback cập nhật theo cột id nếu chưa khớp
      if (updatedRows.isEmpty) {
        try {
          updatedRows = await _supabase
              .from('nguoi_dung')
              .update(payload)
              .eq('id', user.uid)
              .select();
        } catch (_) {}
      }

      if (updatedRows.isEmpty) {
        _showSnack(
          'Không tìm thấy hồ sơ người dùng trên hệ thống để cập nhật.',
          isError: true,
        );
        return;
      }

      await user.updateDisplayName(updatedName);
      if (updatedAvatar.isNotEmpty) {
        await user.updatePhotoURL(updatedAvatar);
      }
      await user.reload();

      if (!mounted) return;
      setState(() {
        _displayName = updatedName;
        _avatarUrl = updatedAvatar;
        _bio = updatedBio;
      });

      if (newAvatarUrl != null) {
        _showSnack('Cập nhật ảnh đại diện thành công!');
      } else if (newName != null) {
        _showSnack('Đổi tên hiển thị thành công!');
      } else if (newBio != null) {
        _showSnack('Đã lưu phần mô tả cá nhân!');
      } else {
        _showSnack('Cập nhật thông tin cá nhân thành công!');
      }
    } catch (e) {
      debugPrint('UPDATE PROFILE ERROR: $e');
      _showSnack(_formatErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final user = _firebaseUser;
    if (user == null || _isSaving) return;

    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 82,
      );
      if (pickedFile == null) return;

      setState(() => _isSaving = true);

      final Uint8List bytes = await pickedFile.readAsBytes();
      final ext = pickedFile.name.split('.').last.toLowerCase();
      final safeExt = ['jpg', 'jpeg', 'png', 'webp'].contains(ext)
          ? ext
          : 'png';
      final filePath =
          'avatars/${user.uid}_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

      await _supabase.storage
          .from('avatars')
          .uploadBinary(
            filePath,
            bytes,
            fileOptions: FileOptions(
              contentType: 'image/$safeExt',
              upsert: true,
            ),
          );

      final publicUrl = _supabase.storage
          .from('avatars')
          .getPublicUrl(filePath);

      await _saveProfileToSupabase(newAvatarUrl: publicUrl);
    } catch (e) {
      debugPrint('UPLOAD AVATAR ERROR: $e');
      if (mounted) {
        setState(() => _isSaving = false);
        _showSnack(_formatErrorMessage(e), isError: true);
      }
    }
  }

  Future<void> _showEditNameDialog() async {
    final controller = TextEditingController(text: _displayName);

    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Đổi tên hiển thị',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: darkText,
          ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 30,
          decoration: InputDecoration(
            hintText: 'Nhập tên hiển thị mới',
            filled: true,
            fillColor: pageBg,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFE3E6FA)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFE3E6FA)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: primaryPurple, width: 1.6),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Hủy',
              style: TextStyle(color: mutedText, fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryPurple,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Lưu thay đổi',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty && result != _displayName) {
      await _saveProfileToSupabase(newName: result);
    }
  }

  Future<void> _showEditBioDialog() async {
    final controller = TextEditingController(text: _bio);

    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Chỉnh sửa giới thiệu',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: darkText,
          ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          maxLength: 160,
          decoration: InputDecoration(
            hintText: 'Viết vài dòng giới thiệu về bạn...',
            filled: true,
            fillColor: pageBg,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFE3E6FA)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFE3E6FA)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: primaryPurple, width: 1.6),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Hủy',
              style: TextStyle(color: mutedText, fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryPurple,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Lưu mô tả',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (result != null && result != _bio) {
      await _saveProfileToSupabase(newBio: result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: pageBg,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryPurple))
          : Stack(
              children: [
                SingleChildScrollView(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        children: [
                          _buildHeaderAndAvatar(),
                          const SizedBox(height: 14),
                          _buildIdentitySection(),
                          const SizedBox(height: 22),
                          _buildLevelAndRankCard(),
                          const SizedBox(height: 16),
                          _buildBioCard(),
                          const SizedBox(height: 16),
                          _buildAchievementsCard(),
                          const SizedBox(height: 36),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_isSaving)
                  Container(
                    color: Colors.black.withValues(alpha: 0.22),
                    child: const Center(
                      child: CircularProgressIndicator(color: primaryPurple),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildHeaderAndAvatar() {
    final topPadding = MediaQuery.of(context).padding.top;

    return SizedBox(
      height: topPadding + 190,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Container(
            height: topPadding + 136,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [primaryPurple, secondaryPurple],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(32),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -30,
                    top: -20,
                    child: Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  Positioned(
                    left: -20,
                    bottom: -40,
                    child: Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(12, topPadding + 6, 16, 0),
                    child: Row(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: IconButton(
                            onPressed: () => Navigator.pop(context, true),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                            tooltip: 'Quay lại',
                          ),
                        ),
                        const Expanded(
                          child: Text(
                            'Hồ Sơ Cá Nhân',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            child: GestureDetector(
              onTap: _pickAndUploadAvatar,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 108,
                    height: 108,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: primaryPurple.withValues(alpha: 0.22),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: _avatarUrl.isNotEmpty
                          ? Image.network(
                              _avatarUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => _buildDefaultAvatar(),
                            )
                          : _buildDefaultAvatar(),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 2,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: accentOrange,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.16),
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
          ),
        ],
      ),
    );
  }

  Widget _buildDefaultAvatar() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [cardLavender, Color(0xFFD8DCFF)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        _displayName.isNotEmpty ? _displayName[0].toUpperCase() : 'P',
        style: const TextStyle(
          fontSize: 40,
          fontWeight: FontWeight.w900,
          color: primaryPurple,
        ),
      ),
    );
  }

  Widget _buildIdentitySection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: darkText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: _showEditNameDialog,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: cardLavender,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.edit_rounded,
                    size: 16,
                    color: primaryPurple,
                  ),
                ),
              ),
            ],
          ),
          if (_email.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: cardLavender.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _email,
                style: const TextStyle(
                  fontSize: 13,
                  color: mutedText,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLevelAndRankCard() {
    final rankColor = RankService.getRankColor(_rankTitle);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFECEEFF)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF282B78).withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: rankColor.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.workspace_premium_rounded,
                      color: darkText,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Hạng hiện tại',
                        style: TextStyle(
                          fontSize: 12,
                          color: mutedText,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        _rankTitle,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: darkText,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: rankColor,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: rankColor.withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Text(
                  '$_rankPoints RP',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: darkText,
                  ),
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFF0F2FA)),
          ),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accentOrange.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'LV',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: accentOrange,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      '$_level',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: darkText,
                        height: 1.1,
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
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Cấp độ $_level',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: darkText,
                          ),
                        ),
                        Text(
                          '$_currentExp / 100 EXP',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: primaryPurple,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: _levelProgress,
                        minHeight: 9,
                        backgroundColor: cardLavender,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          primaryPurple,
                        ),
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

  Widget _buildBioCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFECEEFF)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF282B78).withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.person_pin_outlined,
                    size: 19,
                    color: primaryPurple,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Giới thiệu bản thân',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: darkText,
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: _showEditBioDialog,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: cardLavender,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.edit_rounded, size: 14, color: primaryPurple),
                      SizedBox(width: 4),
                      Text(
                        'Sửa',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: primaryPurple,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: pageBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _bio.isNotEmpty ? _bio : 'Đây là những dòng mô tả về mình.',
              style: const TextStyle(
                fontSize: 14,
                color: darkText,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAchievementsCard() {
    if (_achievements.isEmpty) return const SizedBox.shrink();
    final unlockedCount = _achievements.where((a) => a.unlocked).length;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8EAFA)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF282B78).withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.emoji_events_rounded,
                    size: 19,
                    color: accentOrange,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Thành tựu & Huy hiệu',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: darkText,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: cardLavender,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$unlockedCount/${_achievements.length} đã mở',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: primaryPurple,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _achievements.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 2.35,
            ),
            itemBuilder: (_, idx) {
              final item = _achievements[idx];
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: item.unlocked
                      ? item.color.withValues(alpha: 0.1)
                      : const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: item.unlocked
                        ? item.color.withValues(alpha: 0.4)
                        : const Color(0xFFE5E7EB),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: item.unlocked
                            ? item.color
                            : Colors.grey.shade400,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        item.unlocked ? item.icon : Icons.lock_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: item.unlocked
                                  ? darkText
                                  : Colors.grey.shade600,
                            ),
                          ),
                          Text(
                            item.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              color: item.unlocked
                                  ? mutedText
                                  : Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
