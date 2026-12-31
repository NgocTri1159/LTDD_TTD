import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ReportModel {
  final String id;
  final String nguoiGuiId;
  final String nguoiGuiEmail;
  final String nguoiGuiTen;
  final String loai;
  final String tieuDe;
  final String noiDung;
  final String trangThai;
  final String? phanHoiAdmin;
  final DateTime? ngayTao;
  final DateTime? capNhatLuc;

  const ReportModel({
    required this.id,
    required this.nguoiGuiId,
    required this.nguoiGuiEmail,
    required this.nguoiGuiTen,
    required this.loai,
    required this.tieuDe,
    required this.noiDung,
    required this.trangThai,
    this.phanHoiAdmin,
    this.ngayTao,
    this.capNhatLuc,
  });

  factory ReportModel.fromJson(Map<String, dynamic> json) {
    return ReportModel(
      id: (json['id'] ?? '').toString(),
      nguoiGuiId: (json['nguoi_gui_id'] ?? '').toString(),
      nguoiGuiEmail: (json['nguoi_gui_email'] ?? '').toString(),
      nguoiGuiTen: (json['nguoi_gui_ten'] ?? 'Người dùng').toString(),
      loai: (json['loai'] ?? 'other').toString(),
      tieuDe: (json['tieu_de'] ?? '').toString(),
      noiDung: (json['noi_dung'] ?? '').toString(),
      trangThai: (json['trang_thai'] ?? 'cho_xu_ly').toString(),
      phanHoiAdmin: json['phan_hoi_admin']?.toString(),
      ngayTao: json['ngay_tao'] != null
          ? DateTime.tryParse(json['ngay_tao'].toString())
          : null,
      capNhatLuc: json['cap_nhat_luc'] != null
          ? DateTime.tryParse(json['cap_nhat_luc'].toString())
          : null,
    );
  }

  String get categoryLabel {
    switch (loai) {
      case 'bug':
        return 'Lỗi ứng dụng';
      case 'question':
        return 'Câu hỏi / Bộ đề';
      case 'user':
        return 'Người dùng';
      default:
        return 'Góp ý khác';
    }
  }

  String get statusLabel {
    switch (trangThai) {
      case 'dang_xu_ly':
        return 'Đang xử lý';
      case 'da_xu_ly':
        return 'Đã xử lý';
      case 'tu_choi':
        return 'Từ chối';
      case 'cho_xu_ly':
      default:
        return 'Chờ xử lý';
    }
  }
}

class ReportService {
  static SupabaseClient get _supabase => Supabase.instance.client;

  static Future<void> submitReport({
    required String category,
    required String title,
    required String content,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('Vui lòng đăng nhập để gửi báo cáo.');
    }

    final name =
        (user.displayName != null && user.displayName!.trim().isNotEmpty)
        ? user.displayName!.trim()
        : ((user.email ?? 'Người dùng').split('@').first);

    try {
      await _supabase.from('bao_cao').insert({
        'nguoi_gui_id': user.uid,
        'nguoi_gui_email': user.email ?? '',
        'nguoi_gui_ten': name,
        'loai': category,
        'tieu_de': title.trim(),
        'noi_dung': content.trim(),
        'trang_thai': 'cho_xu_ly',
      });
    } on PostgrestException catch (e) {
      if (e.code == '42P01' || e.message.contains('bao_cao')) {
        throw Exception(
          'Chưa tạo bảng bao_cao trên Supabase. Hãy chạy file backend/migrations/04_reports.sql trong SQL Editor.',
        );
      }
      throw Exception('Không thể gửi báo cáo: ${e.message}');
    }
  }

  static Future<List<ReportModel>> getReports() async {
    try {
      final res = await _supabase
          .from('bao_cao')
          .select()
          .order('ngay_tao', ascending: false);

      return (res as List)
          .map((e) => ReportModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } on PostgrestException catch (e) {
      if (e.code == '42P01' || e.message.contains('bao_cao')) {
        throw Exception(
          'Chưa tạo bảng bao_cao trên Supabase. Hãy chạy file backend/migrations/04_reports.sql trong SQL Editor.',
        );
      }
      throw Exception('Không thể tải danh sách báo cáo: ${e.message}');
    }
  }

  static Future<void> updateReport({
    required String id,
    required String status,
    String? adminReply,
  }) async {
    await _supabase
        .from('bao_cao')
        .update({
          'trang_thai': status,
          'phan_hoi_admin': adminReply?.trim(),
          'cap_nhat_luc': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id);
  }

  static Future<void> deleteReport(String id) async {
    await _supabase.from('bao_cao').delete().eq('id', id);
  }
}
