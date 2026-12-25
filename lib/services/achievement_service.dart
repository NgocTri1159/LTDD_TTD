import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'quiz_service.dart';

class AchievementItem {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final bool unlocked;

  const AchievementItem({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.unlocked,
  });
}

/// Service tính toán danh sách Huy hiệu / Thành tựu từ dữ liệu thật của người chơi.
class AchievementService {
  static SupabaseClient get _supabase => Supabase.instance.client;

  static Future<List<AchievementItem>> getUserAchievements({
    required int rankPoints,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    final email = (user?.email ?? '').trim().toLowerCase();

    int totalAttempts = 0;
    bool hasPerfectScore = false;
    bool hasSpeedWin = false;
    int friendsCount = 0;

    try {
      final attempts = await QuizService.getUserAttempts(limit: 50);
      totalAttempts = attempts.length;
      for (final a in attempts) {
        if (a.tongSoCau > 0 && a.soCauDung >= a.tongSoCau) {
          hasPerfectScore = true;
        }
        if (a.tongSoCau > 0 &&
            a.tyLeChinhXac >= 80 &&
            a.thoiGianLamBaiGiay > 0 &&
            a.thoiGianLamBaiGiay <= 60) {
          hasSpeedWin = true;
        }
      }
    } catch (_) {}

    if (email.isNotEmpty) {
      try {
        final rows = await _supabase
            .from('ket_ban')
            .select('id')
            .eq('trang_thai', 'accepted')
            .or('nguoi_gui_email.ilike.$email,nguoi_nhan_email.ilike.$email');
        friendsCount = (rows as List).length;
      } catch (_) {}
    }

    return [
      AchievementItem(
        id: 'first_quiz',
        title: 'Bước đầu tiên',
        description: 'Hoàn thành 1 bài thi',
        icon: Icons.flag_rounded,
        color: const Color(0xFF3B82F6),
        unlocked: totalAttempts >= 1,
      ),
      AchievementItem(
        id: 'hard_worker',
        title: 'Chăm chỉ',
        description: 'Hoàn thành từ 5 bài thi',
        icon: Icons.local_fire_department_rounded,
        color: const Color(0xFFF97316),
        unlocked: totalAttempts >= 5,
      ),
      AchievementItem(
        id: 'perfect',
        title: 'Điểm tuyệt đối',
        description: 'Trả lời đúng 100% một bài thi',
        icon: Icons.workspace_premium_rounded,
        color: const Color(0xFFEAB308),
        unlocked: hasPerfectScore,
      ),
      AchievementItem(
        id: 'speedster',
        title: 'Tốc độ ánh sáng',
        description: 'Đúng ≥ 80% trong ≤ 60 giây',
        icon: Icons.bolt_rounded,
        color: const Color(0xFF8B5CF6),
        unlocked: hasSpeedWin,
      ),
      AchievementItem(
        id: 'ranked_up',
        title: 'Leo hạng',
        description: 'Đạt 100 RP (Hạng BẠC trở lên)',
        icon: Icons.military_tech_rounded,
        color: const Color(0xFF06B6D4),
        unlocked: rankPoints >= 100,
      ),
      AchievementItem(
        id: 'social',
        title: 'Kết nối bạn bè',
        description: 'Kết bạn với ít nhất 1 người chơi',
        icon: Icons.people_rounded,
        color: const Color(0xFF10B981),
        unlocked: friendsCount >= 1,
      ),
    ];
  }
}
