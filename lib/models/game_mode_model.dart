import 'package:material_ui/material_ui.dart';

enum GameModeType {
  chopNhoang, // 1. Chớp Nhoáng
  trieuPhu, // 2. Chinh Phục Mốc Điểm (Ai Là Triệu Phú)
  dauTruong1vs1, // 3. Đấu Trường 1vs1
  sinhTon, // 4. Sinh Tồn
  dauDoi, // 5. Đấu Đội
  xepHang, // 6. Xếp Hạng (competitive)
  luyenTap, // 7. Luyện Tập (practice)
  thiThu, // 8. Thi Thử (exam)
}

class GameModeConfig {
  final GameModeType type;
  final String code;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final int defaultSecondsPerQuestion;
  final bool isMultiplayer;
  final bool hasTimeLimit;

  const GameModeConfig({
    required this.type,
    required this.code,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.defaultSecondsPerQuestion,
    this.isMultiplayer = false,
    this.hasTimeLimit = true,
  });

  static const List<GameModeConfig> allModes = [
    GameModeConfig(
      type: GameModeType.chopNhoang,
      code: 'chop_nhoang',
      title: 'Chớp Nhoáng',
      subtitle: '5–10 giây/câu • Trả lời càng nhanh điểm thưởng càng cao',
      icon: Icons.bolt_rounded,
      color: Color(0xFFF59E0B),
      defaultSecondsPerQuestion: 8,
      isMultiplayer: true,
    ),
    GameModeConfig(
      type: GameModeType.trieuPhu,
      code: 'trieu_phu',
      title: 'Chinh Phục Mốc Điểm',
      subtitle: 'Độ khó tăng dần • Mốc bảo toàn & 3 quyền trợ giúp',
      icon: Icons.emoji_events_rounded,
      color: Color(0xFF6257E8),
      defaultSecondsPerQuestion: 25,
    ),
    GameModeConfig(
      type: GameModeType.dauTruong1vs1,
      code: 'dau_truong_1vs1',
      title: 'Đấu Trường 1vs1',
      subtitle: 'Đối đầu trực tiếp • Đúng & nhanh hơn để giành điểm',
      icon: Icons.sports_kabaddi_rounded,
      color: Color(0xFFEF4444),
      defaultSecondsPerQuestion: 12,
      isMultiplayer: true,
    ),
    GameModeConfig(
      type: GameModeType.sinhTon,
      code: 'sinh_ton',
      title: 'Sinh Tồn',
      subtitle: 'Bắt đầu với 3 mạng • Sai mất 1 mạng, hết mạng bị loại',
      icon: Icons.favorite_rounded,
      color: Color(0xFFEC4899),
      defaultSecondsPerQuestion: 15,
    ),
    GameModeConfig(
      type: GameModeType.dauDoi,
      code: 'dau_doi',
      title: 'Đấu Đội',
      subtitle: 'Chia đội thi đấu • Cộng tổng điểm thành viên xếp hạng',
      icon: Icons.groups_rounded,
      color: Color(0xFF10B981),
      defaultSecondsPerQuestion: 15,
      isMultiplayer: true,
    ),
    GameModeConfig(
      type: GameModeType.xepHang,
      code: 'competitive',
      title: 'Xếp Hạng',
      subtitle: 'Thi đấu tích lũy điểm hạng • Chuỗi đúng cộng thêm RP',
      icon: Icons.military_tech_rounded,
      color: Color(0xFF8B5CF6),
      defaultSecondsPerQuestion: 15,
      isMultiplayer: true,
    ),
    GameModeConfig(
      type: GameModeType.luyenTap,
      code: 'practice',
      title: 'Luyện Tập',
      subtitle: 'Không áp lực thời gian • Xem giải thích chi tiết từng câu',
      icon: Icons.menu_book_rounded,
      color: Color(0xFF0EA5E9),
      defaultSecondsPerQuestion: 0,
      hasTimeLimit: false,
    ),
    GameModeConfig(
      type: GameModeType.thiThu,
      code: 'exam',
      title: 'Thi Thử',
      subtitle: 'Làm bài theo thời gian quy định • Chấm điểm chuẩn đề thi',
      icon: Icons.assignment_rounded,
      color: Color(0xFF475569),
      defaultSecondsPerQuestion: 30,
    ),
  ];

  static GameModeConfig fromType(GameModeType type) {
    return allModes.firstWhere((m) => m.type == type);
  }

  static GameModeType parseType(String maCheDo) {
    switch (maCheDo.trim().toLowerCase()) {
      case 'chop_nhoang':
      case 'quick_quiz':
        return GameModeType.chopNhoang;
      case 'trieu_phu':
      case 'millionaire':
      case 'ai_la_trieu_phu':
        return GameModeType.trieuPhu;
      case 'dau_truong_1vs1':
      case 'one_vs_one':
      case '1vs1':
        return GameModeType.dauTruong1vs1;
      case 'sinh_ton':
      case 'survival':
        return GameModeType.sinhTon;
      case 'dau_doi':
      case 'team_battle':
        return GameModeType.dauDoi;
      case 'competitive':
      case 'xep_hang':
        return GameModeType.xepHang;
      case 'practice':
      case 'luyen_tap':
        return GameModeType.luyenTap;
      case 'exam':
      case 'thi_thu':
        return GameModeType.thiThu;
      default:
        return GameModeType.luyenTap;
    }
  }
}

/// Model ánh xạ bảng public.che_do_choi trong Supabase.
class GameModeModel {
  final String id;
  final String maCheDo;
  final String tenCheDo;
  final String? moTa;
  final String? bieuTuong;
  final bool choPhepNhieuNguoi;
  final bool trangThai;
  final DateTime? ngayTao;

  const GameModeModel({
    required this.id,
    required this.maCheDo,
    required this.tenCheDo,
    this.moTa,
    this.bieuTuong,
    this.choPhepNhieuNguoi = false,
    this.trangThai = true,
    this.ngayTao,
  });

  GameModeType get modeType => GameModeConfig.parseType(maCheDo);
  GameModeConfig get config => GameModeConfig.fromType(modeType);

  factory GameModeModel.fromJson(Map<String, dynamic> json) {
    return GameModeModel(
      id: json['id'] as String? ?? '',
      maCheDo: json['ma_che_do'] as String? ?? '',
      tenCheDo: json['ten_che_do'] as String? ?? '',
      moTa: json['mo_ta'] as String?,
      bieuTuong: json['bieu_tuong'] as String?,
      choPhepNhieuNguoi: json['cho_phep_nhieu_nguoi'] as bool? ?? false,
      trangThai: json['trang_thai'] as bool? ?? true,
      ngayTao: json['ngay_tao'] != null
          ? DateTime.tryParse(json['ngay_tao'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id.isNotEmpty) 'id': id,
      'ma_che_do': maCheDo,
      'ten_che_do': tenCheDo,
      'mo_ta': moTa,
      'bieu_tuong': bieuTuong,
      'cho_phep_nhieu_nguoi': choPhepNhieuNguoi,
      'trang_thai': trangThai,
    };
  }
}
