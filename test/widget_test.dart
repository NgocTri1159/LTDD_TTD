import 'package:flutter_test/flutter_test.dart';
import 'package:quizz_master/services/report_service.dart';

// Kiểm thử đơn vị, không cần khởi tạo Firebase hay Supabase.
void main() {
  group('ReportModel', () {
    test('đọc đúng dữ liệu từ JSON', () {
      final report = ReportModel.fromJson({
        'id': 7,
        'loai': 'bug',
        'tieu_de': 'Lỗi phòng Live',
        'trang_thai': 'da_xu_ly',
        'ngay_tao': '2026-12-31T08:00:00Z',
      });

      expect(report.id, '7');
      expect(report.tieuDe, 'Lỗi phòng Live');
      expect(report.categoryLabel, 'Lỗi ứng dụng');
      expect(report.statusLabel, 'Đã xử lý');
      expect(report.ngayTao, DateTime.utc(2026, 12, 31, 8));
    });

    test('dùng giá trị mặc định khi thiếu dữ liệu', () {
      final report = ReportModel.fromJson({});

      expect(report.nguoiGuiTen, 'Người dùng');
      expect(report.categoryLabel, 'Góp ý khác');
      expect(report.statusLabel, 'Chờ xử lý');
      expect(report.ngayTao, isNull);
    });
  });
}
