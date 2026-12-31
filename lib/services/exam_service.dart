import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/exam_model.dart';
import '../models/question_model.dart';
import '../models/subject_model.dart';
import 'supabase_service.dart';

/// Service quản lý truy vấn Môn học, Đề thi và Câu hỏi.
class ExamService {
  static SupabaseClient get _supabase => SupabaseService.client;

  /// Lấy danh sách môn học đang hoạt động
  static Future<List<SubjectModel>> getActiveSubjects() async {
    try {
      final response = await _supabase
          .from('mon_hoc')
          .select()
          .eq('trang_thai', true)
          .order('thu_tu_hien_thi', ascending: true);

      return (response as List)
          .map(
            (item) =>
                SubjectModel.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    } on PostgrestException catch (e) {
      throw Exception('Lỗi tải danh sách môn học: ${e.message}');
    } catch (e) {
      throw Exception('Không thể tải môn học: $e');
    }
  }

  /// Lấy danh sách đề thi đã xuất bản và công khai (hỗ trợ tìm kiếm & lọc)
  static Future<List<ExamModel>> getPublishedExams({
    String? subjectId,
    String? difficulty,
    String? searchQuery,
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      var query = _supabase
          .from('de_thi')
          .select('*, mon_hoc:mon_hoc_id(ten_mon), cau_hoi:cau_hoi(id)')
          .eq('trang_thai', 'da_xuat_ban')
          .eq('cong_khai', true);

      if (subjectId != null && subjectId.isNotEmpty) {
        query = query.eq('mon_hoc_id', subjectId);
      }

      if (difficulty != null && difficulty.isNotEmpty) {
        query = query.eq('muc_do', difficulty);
      }

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        query = query.ilike('tieu_de', '%${searchQuery.trim()}%');
      }

      final response = await query
          .order('ngay_tao', ascending: false)
          .range(offset, offset + limit - 1);

      final rows = (response as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      // Lấy tên người tạo theo danh sách nguoi_tao_id (an toàn kể cả khi chưa có FK join)
      final creatorIds = rows
          .map((r) => (r['nguoi_tao_id'] ?? '').toString().trim())
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      final creatorNames = <String, String>{};
      if (creatorIds.isNotEmpty) {
        try {
          final usersRes = await _supabase
              .from('nguoi_dung')
              .select('id, ho_ten, email')
              .inFilter('id', creatorIds);

          for (final u in (usersRes as List)) {
            final map = Map<String, dynamic>.from(u as Map);
            final id = (map['id'] ?? '').toString().trim();
            final hoTen = (map['ho_ten'] ?? '').toString().trim();
            final email = (map['email'] ?? '').toString().trim();
            final display = hoTen.isNotEmpty
                ? hoTen
                : (email.contains('@') ? email.split('@').first : '');
            if (id.isNotEmpty && display.isNotEmpty) {
              creatorNames[id] = display;
            }
          }
        } catch (_) {}
      }

      return rows.map((row) {
        final cid = (row['nguoi_tao_id'] ?? '').toString().trim();
        if (cid.isNotEmpty && creatorNames.containsKey(cid)) {
          row['ten_nguoi_tao'] = creatorNames[cid];
        }
        return ExamModel.fromJson(row);
      }).toList();
    } on PostgrestException catch (e) {
      throw Exception('Lỗi tải danh sách đề thi: ${e.message}');
    } catch (e) {
      throw Exception('Không thể tải đề thi: $e');
    }
  }

  /// Lấy danh sách đề thi nổi bật cho Trang chủ
  static Future<List<ExamModel>> getFeaturedExams({int limit = 5}) async {
    return getPublishedExams(limit: limit);
  }

  /// Lấy chi tiết một đề thi theo ID
  static Future<ExamModel> getExamDetail(String examId) async {
    try {
      final response = await _supabase
          .from('de_thi')
          .select('*, mon_hoc:mon_hoc_id(ten_mon), cau_hoi:cau_hoi(id)')
          .eq('id', examId)
          .single();

      final row = Map<String, dynamic>.from(response);
      final cid = (row['nguoi_tao_id'] ?? '').toString().trim();
      if (cid.isNotEmpty) {
        try {
          final u = await _supabase
              .from('nguoi_dung')
              .select('ho_ten, email')
              .eq('id', cid)
              .maybeSingle();
          if (u != null) {
            final hoTen = (u['ho_ten'] ?? '').toString().trim();
            final email = (u['email'] ?? '').toString().trim();
            final display = hoTen.isNotEmpty
                ? hoTen
                : (email.contains('@') ? email.split('@').first : '');
            if (display.isNotEmpty) {
              row['ten_nguoi_tao'] = display;
            }
          }
        } catch (_) {}
      }
      return ExamModel.fromJson(row);
    } on PostgrestException catch (e) {
      throw Exception('Lỗi tải chi tiết đề thi: ${e.message}');
    } catch (e) {
      throw Exception('Không tìm thấy đề thi: $e');
    }
  }

  /// Lấy danh sách câu hỏi và các đáp án của đề thi phục vụ làm bài
  /// (mặc định đảo ngẫu nhiên thứ tự đáp án để tránh đáp án đúng luôn ở vị trí A)
  static Future<List<QuestionModel>> getExamQuestions(
    String examId, {
    bool shuffleAnswers = true,
  }) async {
    try {
      final response = await _supabase
          .from('cau_hoi')
          .select('*, loai_cau_hoi:loai_cau_hoi_id(*), dap_an:dap_an(*)')
          .eq('de_thi_id', examId)
          .order('thu_tu', ascending: true);

      final random = Random();
      return (response as List).map((item) {
        final q = QuestionModel.fromJson(
          Map<String, dynamic>.from(item as Map),
        );
        if (!shuffleAnswers || q.danhSachDapAn.length <= 2) {
          return q;
        }
        final shuffled = List.of(q.danhSachDapAn)..shuffle(random);
        return QuestionModel(
          id: q.id,
          deThiId: q.deThiId,
          monHocId: q.monHocId,
          loaiCauHoiId: q.loaiCauHoiId,
          noiDung: q.noiDung,
          giaiThich: q.giaiThich,
          hinhAnhUrl: q.hinhAnhUrl,
          amThanhUrl: q.amThanhUrl,
          diem: q.diem,
          thoiGianGiay: q.thoiGianGiay,
          thuTu: q.thuTu,
          mucDo: q.mucDo,
          daLuuTru: q.daLuuTru,
          duLieuBoSung: q.duLieuBoSung,
          ngayTao: q.ngayTao,
          danhSachDapAn: shuffled,
          loaiCauHoi: q.loaiCauHoi,
        );
      }).toList();
    } on PostgrestException catch (e) {
      throw Exception('Lỗi tải câu hỏi bài thi: ${e.message}');
    } catch (e) {
      throw Exception('Không thể tải câu hỏi: $e');
    }
  }
}
