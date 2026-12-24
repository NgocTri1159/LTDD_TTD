import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/subject_model.dart';
import 'backend_service.dart';

class SubjectService {
  static const String _endpoint = '/api/subjects';
  static final SupabaseClient _supabase = Supabase.instance.client;

  /// Kiểm tra phản hồi từ Backend.
  static Map<String, dynamic> _parseResponse(dynamic response) {
    final Map<String, dynamic> result =
        jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        result['success'] != true) {
      throw Exception(
        result['message'] ?? 'Có lỗi xảy ra khi xử lý môn học.',
      );
    }

    return result;
  }

  /// Lấy danh sách môn học trực tiếp từ Supabase (chỉ lấy môn đang hoạt động).
  static Future<List<SubjectModel>> getAllSubjects({
    bool includeInactive = false,
  }) async {
    var query = _supabase.from('mon_hoc').select(
      'id, ten_mon, mo_ta, bieu_tuong, mau_sac, thu_tu_hien_thi, trang_thai, nguoi_tao_id, ngay_tao',
    );

    if (!includeInactive) {
      query = query.eq('trang_thai', true);
    }

    final response = await query.order('thu_tu_hien_thi', ascending: true);

    return (response as List<dynamic>)
        .map(
          (item) => SubjectModel.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }

  /// Lấy chi tiết môn học theo ID trực tiếp từ Supabase.
  static Future<SubjectModel> getSubjectById(String id) async {
    final response = await _supabase
        .from('mon_hoc')
        .select(
          'id, ten_mon, mo_ta, bieu_tuong, mau_sac, thu_tu_hien_thi, trang_thai, nguoi_tao_id, ngay_tao',
        )
        .eq('id', id)
        .single();

    return SubjectModel.fromJson(
      Map<String, dynamic>.from(response),
    );
  }

  /// Tạo môn học mới (Admin).
  static Future<SubjectModel> createSubject({
    required String tenMon,
    String? moTa,
    String? bieuTuong,
    String? mauSac,
    int thuTuHienThi = 0,
    bool trangThai = true,
  }) async {
    final payload = {
      'ten_mon': tenMon.trim(),
      'mo_ta': moTa,
      'bieu_tuong': bieuTuong,
      'mau_sac': mauSac,
      'thu_tu_hien_thi': thuTuHienThi,
      'trang_thai': trangThai,
    };

    final response = await BackendService.post(
      _endpoint,
      body: jsonEncode(payload),
    );

    final result = _parseResponse(response);

    return SubjectModel.fromJson(
      result['data'] as Map<String, dynamic>,
    );
  }

  /// Cập nhật môn học (Admin).
  static Future<SubjectModel> updateSubject(
    String id, {
    required String tenMon,
    String? moTa,
    String? bieuTuong,
    String? mauSac,
    required int thuTuHienThi,
    required bool trangThai,
  }) async {
    final payload = {
      'ten_mon': tenMon.trim(),
      'mo_ta': moTa,
      'bieu_tuong': bieuTuong,
      'mau_sac': mauSac,
      'thu_tu_hien_thi': thuTuHienThi,
      'trang_thai': trangThai,
    };

    final  response = await BackendService.put(
      '$_endpoint/$id',
      body: jsonEncode(payload),
    );

    final result = _parseResponse(response);

    return SubjectModel.fromJson(
      result['data'] as Map<String, dynamic>,
    );
  }

  /// Khóa hoặc mở môn học (Admin).
  static Future<SubjectModel> updateSubjectStatus(
    String id,
    bool trangThai,
  ) async {
    final payload = {
      'trang_thai': trangThai,
    };

    final response = await BackendService.patch(
      '$_endpoint/$id/status',
      body: jsonEncode(payload),
    );

    final result = _parseResponse(response);

    return SubjectModel.fromJson(
      result['data'] as Map<String, dynamic>,
    );
  }
}