import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseService {
  static const String supabaseUrl =
      'https://hjtqxdnrnpudvjqaqiru.supabase.co';

  static const String supabasePublishableKey =
      'sb_publishable_adxCVKISmOYbN1aLR21gcg_AA8HAgi4';

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabasePublishableKey,
      // Lấy Firebase ID Token của người dùng hiện tại
      accessToken: () async {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null) {
          return null;
        }
        return await user.getIdToken();
      },
    );
  }

  /// Đồng bộ hồ sơ người dùng từ Firebase sang bảng nguoi_dung.
  /// Tự động tạo mới nếu chưa có, không báo lỗi trùng lặp nếu đã tồn tại.
  static Future<void> syncUserProfile({
    String? hoTen,
  }) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('Người dùng chưa đăng nhập Firebase');
    }

    final email = user.email?.trim() ?? '';
    if (email.isEmpty) {
      throw Exception('Tài khoản không có email');
    }

    final resolvedName = (hoTen != null && hoTen.trim().isNotEmpty)
        ? hoTen.trim()
        : (user.displayName != null && user.displayName!.trim().isNotEmpty)
            ? user.displayName!.trim()
            : email.split('@').first;

    // 1. Kiểm tra hồ sơ đã tồn tại theo id chưa
    final existingById = await client
        .from('nguoi_dung')
        .select('id, anh_dai_dien')
        .eq('id', user.uid)
        .maybeSingle();

    if (existingById != null) {
      // Cập nhật ảnh đại diện nếu tài khoản chưa có ảnh và Google có trả về ảnh
      if ((existingById['anh_dai_dien'] == null ||
              existingById['anh_dai_dien'].toString().isEmpty) &&
          user.photoURL != null &&
          user.photoURL!.isNotEmpty) {
        await client.from('nguoi_dung').update({
          'anh_dai_dien': user.photoURL,
        }).eq('id', user.uid);
      }
      return;
    }

    // 2. Tạo hồ sơ mới với đầy đủ giá trị mặc định an toàn
    await client.from('nguoi_dung').insert({
      'id': user.uid,
      'email': email,
      'ho_ten': resolvedName,
      if (user.photoURL != null && user.photoURL!.isNotEmpty)
        'anh_dai_dien': user.photoURL,
      'vai_tro': 'user',
      'trang_thai': 'active',
      'bi_khoa': false,
    });
  }

  static Future<void> syncCurrentUserProfile() async {
    await syncUserProfile();
  }

  static SupabaseClient get client => Supabase.instance.client;
}