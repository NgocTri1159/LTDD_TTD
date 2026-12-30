import 'dart:convert';
import 'dart:core';
import 'dart:core' as core;
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import '../../main.dart';
import '../../services/auth_service.dart';
import '../../services/backend_service.dart';
import '../../services/bookmark_service.dart';
import '../../services/chat_service.dart';
import '../../services/exam_service.dart';
import '../../services/quiz_service.dart';
import '../../services/role_service.dart';
import '../../services/session_guard_service.dart';
import '../../screens/subject/subject_detail_screen.dart';
import '../../screens/subject/subject_list_screen.dart';
import '../../screens/setting/change_password_screen.dart';
import '../../screens/profile/profile_screen.dart';
import '../../screens/quiz/create_quiz_screen.dart';
import '../../screens/room/challenge_matchmaking_screen.dart';
import '../../screens/room/create_room_screen.dart';
import '../../screens/room/room_list_screen.dart';
import '../../screens/room/room_lobby_screen.dart';
import '../../screens/ranking/leaderboard_screen.dart';
import '../../screens/statistics/statistics_screen.dart';
import '../../screens/history/quiz_history_screen.dart';
import '../../models/game_mode_model.dart';
import '../../models/subject_model.dart';
import '../../services/subject_service.dart';
import '../../screens/friends/friends_tab.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common/app_logo.dart';
import '../../widgets/common/report_sheet.dart';
import '../admin/admin_screen.dart';
import '../live/live_meet_hub_screen.dart';
import '../quiz/bookmarked_questions_screen.dart';
import '../quiz/create_bank_screen.dart';
import '../quiz/game_mode_play_screen.dart';
import '../quiz/quiz_list_screen.dart';

class HomeScreen extends StatefulWidget {
  final bool fromAdmin;

  const HomeScreen({super.key, this.fromAdmin = false});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color cardLavender = Color(0xFFECEEFF);
  static const Color accentOrange = Color(0xFFF79E1B);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color backgroundColor = Color(0xFFF9FAFF);

  final SupabaseClient _supabase = Supabase.instance.client;
  final Random _random = Random();
  RealtimeChannel? _notificationChannel;
  RealtimeChannel? _chatInboxChannel;

  int _selectedIndex = 0;
  bool _isAdminUser = false;
  bool _isQuickMatching = false;
  int _unreadChatCount = 0;

  core.List<core.Map<String, dynamic>> _notifications = [];
  int get _unreadCount =>
      _notifications.where((n) => n['da_doc'] != true).length;

  int _streakDays = 0;
  int _todayCompleted = 0;
  static const int _dailyGoal = 3;
  String? _weakSubjectName;
  double? _weakSubjectAccuracy;

  late Future<core.List<SubjectModel>> _subjectsFuture;

  final _quickActions = [
    {
      'label': 'Chơi ngay',
      'icon': Icons.play_arrow_rounded,
      'action': 'play_now',
    },
    {
      'label': 'Thách đấu',
      'icon': Icons.emoji_events_rounded,
      'action': 'challenge',
    },
    {
      'label': 'Xếp hạng',
      'icon': Icons.military_tech_rounded,
      'action': 'ranking',
    },
    {
      'label': 'Thống kê',
      'icon': Icons.bar_chart_rounded,
      'action': 'statistics',
    },
  ];

  final core.List<core.Map<String, dynamic>> _mainFeatures = [
    {
      'label': 'Tạo bộ đề',
      'icon': Icons.post_add_rounded,
      'action': 'create_quiz',
      'bgColor': const Color(0xFFFFF3E0),
      'iconColor': const Color(0xFFF79E1B), // Cam nổi bật
    },
    {
      'label': 'Tạo phòng',
      'icon': Icons.add_circle_outline_rounded,
      'action': 'create_room',
      'bgColor': const Color(0xFFE8F5E9),
      'iconColor': const Color(0xFF2E7D32), // Xanh lá
    },
    {
      'label': 'DS phòng',
      'icon': Icons.meeting_room_outlined,
      'action': 'room_list',
      'bgColor': const Color(0xFFE1F5FE),
      'iconColor': const Color(0xFF0288D1), // Xanh dương
    },
    {
      'label': 'Khác',
      'icon': Icons.apps_rounded,
      'action': 'more',
      'bgColor': const Color(0xFFF3E5F5),
      'iconColor': const Color(0xFF7B1FA2), // Tím violet
    },
  ];

  String _profileName = '';
  String _profileAvatarUrl = '';

  @override
  void initState() {
    super.initState();
    _isAdminUser = widget.fromAdmin;
    _subjectsFuture = SubjectService.getAllSubjects();
    _checkAdminRole();
    _loadUserProfile();
    _loadNotifications();
    _loadStreakStats();
    _loadUnreadChatCount();
    _subscribeRealtimeNotifications();
    _subscribeChatInboxBadge();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        try {
          await BackendService.checkCurrentUser();
        } catch (e) {
          debugPrint('CHECK CURRENT USER ERROR: $e');
        }
        if (mounted) {
          await SessionGuardService.instance.startSession(context);
        }
      }
    });
  }

  @override
  void dispose() {
    if (_notificationChannel != null) {
      _supabase.removeChannel(_notificationChannel!);
    }
    ChatService.unsubscribe(_chatInboxChannel);
    super.dispose();
  }

  Future<void> _loadUnreadChatCount() async {
    final email = currentUser?.email?.trim() ?? '';
    if (email.isEmpty) return;
    final counts = await ChatService.getUnreadCountsByFriend(email);
    final total = counts.values.fold(0, (sum, c) => sum + c);
    if (!mounted) return;
    setState(() => _unreadChatCount = total);
  }

  void _subscribeChatInboxBadge() {
    final email = currentUser?.email?.trim() ?? '';
    if (email.isEmpty) return;
    _chatInboxChannel = ChatService.subscribeInboxMessages(
      myEmail: email,
      listenerId: 'home_nav',
      onChanged: () {
        if (mounted) _loadUnreadChatCount();
      },
    );
  }

  // =========================
  // 4 CHỨC NĂNG NHANH TRÊN HEADER
  // =========================

  /// 1. Chơi ngay: Vào ngẫu nhiên 1 phòng công khai đang chờ
  Future<void> _handlePlayNowRandomRoom() async {
    if (_isQuickMatching) return;
    setState(() => _isQuickMatching = true);

    try {
      final res = await _supabase
          .from('phong_thi')
          .select('*, thanh_vien_phong(id, nguoi_dung_id)')
          .eq('trang_thai', 'dang_cho')
          .eq('rieng_tu', false);

      final allWaiting =
          core.List<core.Map<String, dynamic>>.from(res as core.List);

      // Lọc các phòng công khai (không mật khẩu), có ít nhất 1 người và chưa đầy
      final availableRooms = allWaiting.where((room) {
        final pwd = (room['mat_khau'] ?? '').toString().trim();
        if (pwd.isNotEmpty) return false;

        final members = room['thanh_vien_phong'];
        final currentCount = members is core.List ? members.length : 0;
        final maxPlayers = (room['so_nguoi_toi_da'] as num?)?.toInt() ?? 2;

        return currentCount > 0 && currentCount < maxPlayers;
      }).toList();

      if (!mounted) return;

      if (availableRooms.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Hiện chưa có phòng công khai nào đang chờ. Bạn có thể tạo phòng mới!',
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            action: SnackBarAction(
              label: 'Tạo phòng',
              textColor: const Color(0xFFFFD54F),
              onPressed: _openCreateRoomScreen,
            ),
          ),
        );
        return;
      }

      final chosenRoom = availableRooms[_random.nextInt(availableRooms.length)];

      // Lấy dữ liệu mới nhất của phòng trước khi vào sảnh
      final freshRoom = await _supabase
          .from('phong_thi')
          .select('*')
          .eq('id', chosenRoom['id'])
          .maybeSingle();

      if (!mounted) return;

      if (freshRoom == null || freshRoom['trang_thai'] != 'dang_cho') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Phòng vừa bắt đầu, vui lòng bấm Chơi ngay lại.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RoomLobbyScreen(
            roomData: core.Map<String, dynamic>.from(freshRoom),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể tìm phòng ngẫu nhiên: $e'),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isQuickMatching = false);
    }
  }

  /// 2. Thách đấu: Mở màn hình ghép trận 1vs1 có hiệu ứng tìm đối thủ & VS card
  Future<void> _handleRandomChallengeExam() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ChallengeMatchmakingScreen(),
      ),
    );
  }

  /// 3. Xếp hạng: Top Rank & Top Cấp độ
  void _openLeaderboardScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const LeaderboardScreen(),
      ),
    );
  }

  /// 4. Thống kê: Xếp hạng, số câu hỏi đã trả lời, tổng thời gian chơi, tỷ lệ đúng
  void _openStatisticsScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const StatisticsScreen(),
      ),
    );
  }

  // =========================
  // HỆ THỐNG THÔNG BÁO
  // =========================

  Future<void> _loadStreakStats() async {
    try {
      final attempts = await QuizService.getUserAttempts(limit: 50);
      final daySet = <DateTime>{};
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      int todayCount = 0;

      for (final a in attempts) {
        final dt = (a.ketThucLuc ?? a.batDauLuc)?.toLocal();
        if (dt == null) continue;
        final d = DateTime(dt.year, dt.month, dt.day);
        daySet.add(d);
        if (d == today) todayCount++;
      }

      int streak = 0;
      DateTime cursor = daySet.contains(today)
          ? today
          : today.subtract(const Duration(days: 1));
      while (daySet.contains(cursor)) {
        streak++;
        cursor = cursor.subtract(const Duration(days: 1));
      }

      // Phân tích môn học có tỷ lệ đúng thấp nhất để gợi ý ôn tập
      final subjectStats = <String, ({int correct, int total})>{};
      for (final a in attempts) {
        final subj = (a.tenMonHoc ?? '').trim();
        if (subj.isEmpty || a.tongSoCau <= 0) continue;
        final prev = subjectStats[subj] ?? (correct: 0, total: 0);
        subjectStats[subj] = (
          correct: prev.correct + a.soCauDung,
          total: prev.total + a.tongSoCau,
        );
      }

      String? weakestName;
      double? weakestAcc;
      subjectStats.forEach((name, stat) {
        if (stat.total <= 0) return;
        final acc = (stat.correct / stat.total) * 100.0;
        if (acc < 85 && (weakestAcc == null || acc < weakestAcc!)) {
          weakestName = name;
          weakestAcc = acc;
        }
      });

      if (!mounted) return;
      setState(() {
        _streakDays = streak;
        _todayCompleted = todayCount;
        _weakSubjectName = weakestName;
        _weakSubjectAccuracy = weakestAcc;
      });
    } catch (_) {
      // Giữ giá trị hiện tại nếu chưa tải được lịch sử
    }
  }

  Widget _buildStreakCard(bool isDark) {
    final progress = (_todayCompleted / _dailyGoal).clamp(0.0, 1.0);
    final goalReached = _todayCompleted >= _dailyGoal;
    final cardBg = isDark ? AppTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? AppTheme.darkCardBorder : const Color(0xFFE6E9F5);
    final titleColor = isDark ? AppTheme.darkTextPrimary : darkText;
    final subColor =
        isDark ? AppTheme.darkTextSecondary : const Color(0xFF5D617A);

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: primaryPurple.withValues(alpha: isDark ? 0.08 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF9800), Color(0xFFFF5722)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.local_fire_department_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _streakDays > 0
                          ? 'Chuỗi học $_streakDays ngày!'
                          : 'Bắt đầu chuỗi học hôm nay',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: titleColor,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: goalReached
                            ? const Color(0xFF16A34A).withValues(alpha: 0.14)
                            : primaryPurple.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        goalReached
                            ? 'Đạt mục tiêu ✓'
                            : '$_todayCompleted/$_dailyGoal bài',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: goalReached
                              ? const Color(0xFF16A34A)
                              : primaryPurple,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    backgroundColor: isDark
                        ? AppTheme.darkCardBorder
                        : const Color(0xFFECEEFF),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      goalReached ? const Color(0xFF16A34A) : primaryPurple,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  goalReached
                      ? 'Tuyệt vời! Bạn đã hoàn thành mục tiêu hôm nay.'
                      : 'Hoàn thành thêm ${_dailyGoal - _todayCompleted} bài nữa để đạt mục tiêu ngày.',
                  style: TextStyle(fontSize: 11.5, color: subColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadNotifications() async {
    final email = currentUser?.email?.trim();
    if (email == null || email.isEmpty) return;

    try {
      final data = await _supabase
          .from('thong_bao')
          .select()
          .ilike('nguoi_nhan_email', email)
          .order('ngay_tao', ascending: false)
          .limit(30);

      if (!mounted) return;
      setState(() {
        _notifications = core.List<core.Map<String, dynamic>>.from(data);
      });
    } catch (e) {
      debugPrint('LOAD NOTIFICATIONS ERROR: $e');
    }
  }

  void _subscribeRealtimeNotifications() {
    final email = currentUser?.email?.trim().toLowerCase();
    if (email == null || email.isEmpty) return;

    _notificationChannel = _supabase
        .channel('public:thong_bao:$email')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'thong_bao',
          callback: (payload) {
            final newRecord = payload.newRecord;
            final targetEmail = (newRecord['nguoi_nhan_email'] ?? '')
                .toString()
                .trim()
                .toLowerCase();

            if (targetEmail == email && mounted) {
              setState(() {
                _notifications.insert(0, newRecord);
              });
              _showIncomingNotificationBanner(newRecord);
            }
          },
        )
        .subscribe();
  }

  void _showIncomingNotificationBanner(core.Map<String, dynamic> item) {
    if (!mounted) return;
    final title = (item['tieu_de'] ?? 'Thông báo mới').toString();
    final body = (item['noi_dung'] ?? '').toString();

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.notifications_active_rounded,
              color: Color(0xFFFFD54F),
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: Colors.white,
                    ),
                  ),
                  if (body.isNotEmpty)
                    Text(
                      body,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.white70,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: darkText,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Xem',
          textColor: const Color(0xFFFFD54F),
          onPressed: _openNotificationsSheet,
        ),
      ),
    );
  }

  Future<void> _markNotificationAsRead(dynamic id, int index) async {
    if (_notifications[index]['da_doc'] == true) return;

    setState(() {
      _notifications[index]['da_doc'] = true;
    });

    try {
      await _supabase
          .from('thong_bao')
          .update({'da_doc': true}).eq('id', id);
    } catch (e) {
      debugPrint('MARK READ ERROR: $e');
    }
  }

  Future<void> _markAllNotificationsAsRead() async {
    final email = currentUser?.email?.trim();
    if (email == null || email.isEmpty || _unreadCount == 0) return;

    setState(() {
      for (final item in _notifications) {
        item['da_doc'] = true;
      }
    });

    try {
      await _supabase
          .from('thong_bao')
          .update({'da_doc': true})
          .ilike('nguoi_nhan_email', email)
          .eq('da_doc', false);
    } catch (e) {
      debugPrint('MARK ALL READ ERROR: $e');
    }
  }

  IconData _getNotificationIcon(String? type) {
    switch (type) {
      case 'rank':
        return Icons.military_tech_rounded;
      case 'friend':
        return Icons.person_add_alt_1_rounded;
      case 'room':
        return Icons.sports_esports_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  String _formatTimeAgo(String? isoString) {
    if (isoString == null || isoString.isEmpty) return 'Vừa xong';
    final dt = DateTime.tryParse(isoString)?.toLocal();
    if (dt == null) return 'Vừa xong';

    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24) return '${diff.inHours} giờ trước';
    return '${diff.inDays} ngày trước';
  }

  Future<void> _openNotificationsSheet() async {
    await _loadNotifications();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.65,
              minChildSize: 0.4,
              maxChildSize: 0.9,
              builder: (_, scrollController) {
                return Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'Thông báo',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: darkText,
                                ),
                              ),
                              if (_unreadCount > 0) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE53935),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '$_unreadCount mới',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (_unreadCount > 0)
                            TextButton(
                              onPressed: () async {
                                await _markAllNotificationsAsRead();
                                setModalState(() {});
                              },
                              child: const Text(
                                'Đọc tất cả',
                                style: TextStyle(
                                  color: primaryPurple,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: _notifications.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.notifications_off_outlined,
                                    size: 52,
                                    color: Colors.grey.shade400,
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Bạn chưa có thông báo nào',
                                    style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              controller: scrollController,
                              padding: const EdgeInsets.all(16),
                              itemCount: _notifications.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final item = _notifications[index];
                                final isUnread = item['da_doc'] != true;
                                final title =
                                    (item['tieu_de'] ?? 'Thông báo').toString();
                                final content =
                                    (item['noi_dung'] ?? '').toString();
                                final type = item['loai']?.toString();
                                final timeText = _formatTimeAgo(
                                  item['ngay_tao']?.toString(),
                                );

                                return InkWell(
                                  onTap: () async {
                                    await _markNotificationAsRead(
                                      item['id'],
                                      index,
                                    );
                                    setModalState(() {});
                                  },
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: isUnread
                                          ? cardLavender
                                          : const Color(0xFFF7F8FC),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isUnread
                                            ? primaryPurple.withValues(
                                                alpha: 0.35,
                                              )
                                            : const Color(0xFFE8EAFA),
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color: isUnread
                                                ? primaryPurple
                                                : Colors.white,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            _getNotificationIcon(type),
                                            color: isUnread
                                                ? Colors.white
                                                : primaryPurple,
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      title,
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        fontWeight: isUnread
                                                            ? FontWeight.bold
                                                            : FontWeight.w600,
                                                        color: darkText,
                                                      ),
                                                    ),
                                                  ),
                                                  if (isUnread)
                                                    Container(
                                                      width: 8,
                                                      height: 8,
                                                      decoration:
                                                          const BoxDecoration(
                                                        color:
                                                            Color(0xFFE53935),
                                                        shape: BoxShape.circle,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                content,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  color: Color(0xFF4F536B),
                                                  height: 1.4,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                timeText,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color: Colors.grey,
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
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  // =========================
  // CÁC HÀM CƠ BẢN CỦA HOME
  // =========================

  Future<void> _checkAdminRole() async {
    try {
      final role = (await RoleService.getCurrentRole()).trim().toLowerCase();
      debugPrint('HOME_SCREEN ROLE: $role');
      if (!mounted) return;
      if (role == 'admin' || role == 'super_admin') {
        setState(() => _isAdminUser = true);
      }
    } catch (e) {
      debugPrint('HOME_SCREEN ROLE ERROR: $e');
    }
  }

  void _backToAdminDashboard() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const AdminScreen()),
      (route) => false,
    );
  }

  void _loadSubjects() {
    if (!mounted) return;
    setState(() {
      _subjectsFuture = SubjectService.getAllSubjects();
    });
  }

  User? get currentUser => FirebaseAuth.instance.currentUser;

  Future<void> _loadUserProfile() async {
    final user = currentUser;
    if (user == null) return;
    try {
      Map<String, dynamic>? row;

      // 1. Ưu tiên tìm theo email (giống ProfileScreen)
      if (user.email != null && user.email!.trim().isNotEmpty) {
        row = await Supabase.instance.client
            .from('nguoi_dung')
            .select()
            .ilike('email', user.email!.trim())
            .maybeSingle();
      }

      // 2. Fallback tìm theo id
      row ??= await Supabase.instance.client
          .from('nguoi_dung')
          .select()
          .eq('id', user.uid)
          .maybeSingle();

      if (row != null && mounted) {
        final dbName =
            (row['ten_hien_thi'] ?? row['ho_ten'] ?? '').toString().trim();
        final dbAvatar =
            (row['anh_dai_dien'] ?? row['avatar_url'] ?? '').toString().trim();
        setState(() {
          _profileName = dbName;
          _profileAvatarUrl = dbAvatar;
        });
      }
    } catch (e) {
      debugPrint('LOAD HOME PROFILE ERROR: $e');
    }
  }

  String get userName {
    if (_profileName.isNotEmpty) return _profileName;
    final name = currentUser?.displayName;
    if (name != null && name.trim().isNotEmpty) {
      return name.trim();
    }
    final email = currentUser?.email ?? 'Player';
    return email.split('@').first;
  }

  String get userPhotoUrl {
    if (_profileAvatarUrl.isNotEmpty) return _profileAvatarUrl;
    return (currentUser?.photoURL ?? '').trim();
  }

  Future<void> _openProfileScreen() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const ProfileScreen(),
      ),
    );
    if (mounted) {
      await _loadUserProfile();
    }
  }

  Future<void> _openCreateQuizScreen() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const CreateQuizScreen(),
      ),
    );
    if (created == true && mounted) {
      _loadSubjects();
    }
  }

  Future<void> _openCreateRoomScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CreateRoomScreen(),
      ),
    );
  }

  Future<void> _openRoomListScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const RoomListScreen(),
      ),
    );
  }

  Widget _buildWeakSubjectSuggestionCard(bool isDark) {
    final name = _weakSubjectName;
    final acc = _weakSubjectAccuracy;
    if (name == null || acc == null) return const SizedBox.shrink();

    final cardBg = isDark ? AppTheme.darkSurface : const Color(0xFFFFFBEB);
    final borderColor =
        isDark ? AppTheme.darkCardBorder : const Color(0xFFFDE68A);
    final titleColor = isDark ? AppTheme.darkTextPrimary : darkText;
    final subColor =
        isDark ? AppTheme.darkTextSecondary : const Color(0xFF92400E);

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.lightbulb_rounded,
              color: Color(0xFFF59E0B),
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Gợi ý ôn tập: $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tỷ lệ đúng hiện tại ${acc.toStringAsFixed(0)}% • Luyện thêm để cải thiện!',
                  style: TextStyle(fontSize: 12, color: subColor),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => QuizListScreen(
                    subjectName: name,
                    initialSearchQuery: name,
                  ),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF59E0B),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Ôn ngay',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  void _openMoreFeaturesSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetText = isDark ? AppTheme.darkTextPrimary : darkText;
    final subColor = isDark ? AppTheme.darkTextSecondary : const Color(0xFF5D617A);

    final savedCount = BookmarkService.instance.count;
    final items = <core.Map<String, dynamic>>[
      {
        'title': 'Phòng Live (Meet)',
        'subtitle': 'Gọi video nhóm, bật mic & chia sẻ màn hình',
        'icon': Icons.video_call_rounded,
        'color': const Color(0xFFDC2626),
        'bg': const Color(0xFFFEE2E2),
        'onTap': () {
          Navigator.pop(context);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const LiveMeetHubScreen(),
            ),
          );
        },
      },
      {
        'title': savedCount > 0
            ? 'Câu hỏi đã lưu ($savedCount)'
            : 'Câu hỏi đã lưu',
        'subtitle': 'Ôn lại câu khó bằng Flashcard & Luyện tập',
        'icon': Icons.bookmark_rounded,
        'color': const Color(0xFFF59E0B),
        'bg': const Color(0xFFFFF3E0),
        'onTap': () {
          Navigator.pop(context);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const BookmarkedQuestionsScreen(),
            ),
          );
        },
      },
      {
        'title': 'Ngân hàng câu hỏi',
        'subtitle': 'Tra cứu câu hỏi và đáp án theo môn học',
        'icon': Icons.library_books_rounded,
        'color': const Color(0xFF565CEB),
        'bg': const Color(0xFFECEEFF),
        'onTap': () {
          Navigator.pop(context);
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const QuestionBankScreen()),
          );
        },
      },
      {
        'title': 'Chế độ chơi đặc biệt',
        'subtitle': 'Chớp Nhoáng, Sinh Tồn, Triệu Phú, 1vs1...',
        'icon': Icons.sports_esports_rounded,
        'color': const Color(0xFFF59E0B),
        'bg': const Color(0xFFFFF3E0),
        'onTap': () {
          Navigator.pop(context);
          _openGameModePickerSheet();
        },
      },
      {
        'title': 'Tất cả môn học',
        'subtitle': 'Khám phá toàn bộ môn học và bộ đề',
        'icon': Icons.grid_view_rounded,
        'color': const Color(0xFF0288D1),
        'bg': const Color(0xFFE1F5FE),
        'onTap': () {
          Navigator.pop(context);
          _openAllSubjects();
        },
      },
      {
        'title': 'Lịch sử làm bài',
        'subtitle': 'Xem lại kết quả và chi tiết các lần thi',
        'icon': Icons.history_rounded,
        'color': const Color(0xFF2E7D32),
        'bg': const Color(0xFFE8F5E9),
        'onTap': () {
          Navigator.pop(context);
          setState(() => _selectedIndex = 1);
        },
      },
      {
        'title': 'Bảng xếp hạng',
        'subtitle': 'Top người chơi theo điểm Rank và Cấp độ',
        'icon': Icons.military_tech_rounded,
        'color': const Color(0xFF8B5CF6),
        'bg': const Color(0xFFF3E5F5),
        'onTap': () {
          Navigator.pop(context);
          _openLeaderboardScreen();
        },
      },
      {
        'title': 'Thống kê cá nhân',
        'subtitle': 'Theo dõi tỷ lệ đúng và thời gian luyện tập',
        'icon': Icons.bar_chart_rounded,
        'color': const Color(0xFFEC4899),
        'bg': const Color(0xFFFCE4EC),
        'onTap': () {
          Navigator.pop(context);
          _openStatisticsScreen();
        },
      },
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Tiện ích & Chế độ chơi',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: sheetText,
                ),
              ),
              const SizedBox(height: 14),
              ...items.map((item) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    onTap: item['onTap'] as VoidCallback,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppTheme.darkBackground
                            : const Color(0xFFF8F9FF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? AppTheme.darkCardBorder
                              : const Color(0xFFE8EAFA),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: item['bg'] as Color,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              item['icon'] as IconData,
                              color: item['color'] as Color,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item['title'] as String,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                    color: sheetText,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item['subtitle'] as String,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: subColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: subColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openGameModePickerSheet() async {
    final selectedMode = await showModalBottomSheet<GameModeConfig>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final textColor = isDark ? AppTheme.darkTextPrimary : darkText;
        final subColor =
            isDark ? AppTheme.darkTextSecondary : const Color(0xFF5D617A);

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.78,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Chọn chế độ chơi',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Hệ thống sẽ chọn ngẫu nhiên 1 bộ đề công khai để bắt đầu ngay',
                    style: TextStyle(fontSize: 12.5, color: subColor),
                  ),
                  const SizedBox(height: 14),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: GameModeConfig.allModes.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final mode = GameModeConfig.allModes[idx];
                        return InkWell(
                          onTap: () => Navigator.pop(ctx, mode),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppTheme.darkBackground
                                  : const Color(0xFFF8F9FF),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark
                                    ? AppTheme.darkCardBorder
                                    : const Color(0xFFE8EAFA),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: mode.color.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(mode.icon, color: mode.color),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        mode.title,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14.5,
                                          color: textColor,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        mode.subtitle,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: subColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.play_arrow_rounded,
                                  color: mode.color,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (selectedMode == null || !mounted) return;
    setState(() => _isQuickMatching = true);

    try {
      final exams = await ExamService.getPublishedExams(limit: 50);
      final validExams =
          exams.where((e) => (e.soLuongCauHoi ?? 0) > 0).toList();
      final pool = validExams.isNotEmpty ? validExams : exams;

      if (pool.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Hiện chưa có đề thi công khai nào trên hệ thống.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      final chosenExam = pool[_random.nextInt(pool.length)];
      final questions = await ExamService.getExamQuestions(chosenExam.id);

      if (!mounted) return;
      if (questions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đề thi được chọn hiện chưa có câu hỏi.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GameModePlayScreen(
            modeType: selectedMode.type,
            questions: questions,
            quizId: chosenExam.id,
            quizTitle: chosenExam.tieuDe,
            subjectName: chosenExam.tenMonHoc,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isQuickMatching = false);
    }
  }

  void _openThemeSelectorSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final textColor = isDark ? AppTheme.darkTextPrimary : darkText;
        final options = [
          {
            'mode': ThemeMode.light,
            'title': 'Giao diện Sáng',
            'subtitle': 'Nền sáng dịu mắt, phù hợp ban ngày',
            'icon': Icons.light_mode_rounded,
          },
          {
            'mode': ThemeMode.dark,
            'title': 'Giao diện Tối',
            'subtitle': 'Giảm chói mắt khi học tập ban đêm',
            'icon': Icons.dark_mode_rounded,
          },
          {
            'mode': ThemeMode.system,
            'title': 'Theo hệ thống',
            'subtitle': 'Tự động đồng bộ theo thiết bị',
            'icon': Icons.brightness_auto_rounded,
          },
        ];

        return ValueListenableBuilder<ThemeMode>(
          valueListenable: AppTheme.themeModeNotifier,
          builder: (_, currentMode, _) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade400,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Chọn giao diện',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ...options.map((opt) {
                      final mode = opt['mode'] as ThemeMode;
                      final selected = currentMode == mode;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          onTap: () {
                            AppTheme.themeModeNotifier.value = mode;
                            Navigator.pop(ctx);
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: selected
                                  ? primaryPurple.withValues(alpha: 0.12)
                                  : (isDark
                                      ? AppTheme.darkBackground
                                      : const Color(0xFFF8F9FF)),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? primaryPurple
                                    : (isDark
                                        ? AppTheme.darkCardBorder
                                        : const Color(0xFFE8EAFA)),
                                width: selected ? 1.6 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  opt['icon'] as IconData,
                                  color: selected ? primaryPurple : Colors.grey,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        opt['title'] as String,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: textColor,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        opt['subtitle'] as String,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: isDark
                                              ? AppTheme.darkTextSecondary
                                              : Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: primaryPurple,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openSupportSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final textColor = isDark ? AppTheme.darkTextPrimary : darkText;
        final subColor =
            isDark ? AppTheme.darkTextSecondary : const Color(0xFF5D617A);

        final faqs = [
          {
            'q': 'Làm sao để thi đấu cùng bạn bè?',
            'a':
                'Chọn "Tạo phòng" trên Trang chủ để nhận mã phòng 6 số, hoặc vào "DS phòng" để tham gia phòng đang chờ.',
          },
          {
            'q': 'Cách tính điểm Rank (RP) & Cấp độ?',
            'a':
                'Hoàn thành bài thi và đạt kết quả cao sẽ tích lũy XP tăng cấp và điểm RP để thăng hạng từ Đồng đến Cao Thủ.',
          },
          {
            'q': 'Tôi có thể tự tạo bộ đề riêng không?',
            'a':
                'Có! Chọn "Tạo bộ đề" trên Trang chủ, chọn câu hỏi từ ngân hàng hoặc tự thêm câu hỏi mới.',
          },
          {
            'q': 'Cần hỗ trợ thêm?',
            'a': 'Liên hệ đội ngũ QuizMaster qua email: support@quizmaster.vn',
          },
        ];

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade400,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: primaryPurple.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.support_agent_rounded,
                        color: primaryPurple,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Trung tâm Hỗ trợ',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                            ),
                          ),
                          Text(
                            'Hướng dẫn nhanh & Câu hỏi thường gặp',
                            style: TextStyle(fontSize: 12.5, color: subColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ...faqs.map((item) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppTheme.darkBackground
                          : const Color(0xFFF8F9FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? AppTheme.darkCardBorder
                            : const Color(0xFFE8EAFA),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['q']!,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item['a']!,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: subColor,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openAllSubjects() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SubjectListScreen(),
      ),
    );
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất'),
        content: const Text(
          'Bạn có chắc chắn muốn đăng xuất khỏi QuizMaster?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryPurple,
              foregroundColor: Colors.white,
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await SessionGuardService.instance.stopSession();
      await AuthService().logout();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const AuthGate()),
        (route) => false,
      );
    }
  }

  Widget _buildUserAvatar({
    required double size,
    required double fontSize,
    bool hasWhiteBorder = false,
  }) {
    final initial = userName.isNotEmpty ? userName[0].toUpperCase() : 'P';

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFFFD54F),
        shape: BoxShape.circle,
        border: hasWhiteBorder
            ? Border.all(color: Colors.white, width: 2)
            : null,
      ),
      child: ClipOval(
        child: _buildAvatarImage(initial, fontSize),
      ),
    );
  }

  Widget _buildAvatarImage(String initial, double fontSize) {
    final fallback = Center(
      child: Text(
        initial,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          color: const Color(0xFF282B78),
        ),
      ),
    );

    final url = userPhotoUrl.trim();
    if (url.isEmpty) return fallback;

    if (url.startsWith('data:image')) {
      try {
        final commaIdx = url.indexOf(',');
        if (commaIdx != -1) {
          final bytes = base64Decode(url.substring(commaIdx + 1));
          return Image.memory(
            bytes,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          );
        }
      } catch (_) {
        return fallback;
      }
    }

    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppTheme.darkBackground : backgroundColor,
      body: Stack(
        children: [
          IndexedStack(
            index: _selectedIndex,
            children: [
              _buildHomePage(),
              _buildHistoryPage(),
              _buildFriendsPage(),
              _buildSettingsPage(),
            ],
          ),
          if (_isQuickMatching)
            Container(
              color: Colors.black26,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 18,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: primaryPurple,
                        ),
                      ),
                      SizedBox(width: 14),
                      Text(
                        'Đang ghép trận...',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: darkText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _buildBottomNavigation(),
    );
  }

  // =========================
  // 1. TRANG CHỦ
  // =========================

  Widget _buildHomePage() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headingColor = isDark ? AppTheme.darkTextPrimary : darkText;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 700;

        return RefreshIndicator(
          color: primaryPurple,
          onRefresh: () async {
            _loadSubjects();
            await core.Future.wait([
              _loadNotifications(),
              _loadStreakStats(),
            ]);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTopPurpleHeader(isWide),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        isWide ? 28 : 20,
                        22,
                        isWide ? 28 : 20,
                        28,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_isAdminUser) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 18),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: cardLavender,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: primaryPurple.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.admin_panel_settings_rounded,
                                    color: primaryPurple,
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                    child: Text(
                                      'Bạn đang xem dưới chế độ Người dùng',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13.5,
                                        color: darkText,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton(
                                    onPressed: _backToAdminDashboard,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: primaryPurple,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: const Text(
                                      'Về Quản trị',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          _buildStreakCard(isDark),
                          _buildWeakSubjectSuggestionCard(isDark),
                          Text(
                            'Chức năng chính',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: headingColor,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _buildMainFeaturesGrid(isWide),
                          const SizedBox(height: 26),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Môn học',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: headingColor,
                                ),
                              ),
                              InkWell(
                                onTap: _openAllSubjects,
                                borderRadius: BorderRadius.circular(8),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    'Xem tất cả →',
                                    style: TextStyle(
                                      color: primaryPurple,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _buildSubjectGrid(isWide),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopPurpleHeader(bool isWide) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        isWide ? 28 : 20,
        topPadding + 14,
        isWide ? 28 : 20,
        22,
      ),
      decoration: const BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(28),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const AppBrandMark(
                logoSize: 28,
                fontSize: 16.5,
                textColor: Colors.white,
              ),
              const Spacer(),
              if (_isAdminUser) ...[
                _buildCircleHeaderButton(
                  icon: Icons.admin_panel_settings_rounded,
                  tooltip: 'Quay lại trang Quản trị',
                  onTap: _backToAdminDashboard,
                ),
                const SizedBox(width: 8),
              ],
              _buildCircleHeaderButton(
                icon: Icons.search_rounded,
                tooltip: 'Tìm kiếm bộ đề',
                onTap: _openAllSubjects,
              ),
              const SizedBox(width: 8),
              _buildNotificationBellButton(),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              GestureDetector(
                onTap: _openProfileScreen,
                child: _buildUserAvatar(
                  size: 48,
                  fontSize: 21,
                  hasWhiteBorder: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: _openProfileScreen,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Xin chào,',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white70,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: _quickActions.map((item) {
                return Expanded(
                  child: InkWell(
                    onTap: () {
                      switch (item['action']) {
                        case 'play_now':
                          _handlePlayNowRandomRoom();
                          break;
                        case 'challenge':
                          _handleRandomChallengeExam();
                          break;
                        case 'ranking':
                          _openLeaderboardScreen();
                          break;
                        case 'statistics':
                          _openStatisticsScreen();
                          break;
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        children: [
                          Icon(
                            item['icon'] as IconData,
                            color: Colors.white,
                            size: 23,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item['label'] as String,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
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
        ],
      ),
    );
  }

  Widget _buildNotificationBellButton() {
    return Tooltip(
      message: 'Thông báo',
      child: InkWell(
        onTap: _openNotificationsSheet,
        customBorder: const CircleBorder(),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _unreadCount > 0
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            if (_unreadCount > 0)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE53935),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Text(
                    _unreadCount > 9 ? '9+' : '$_unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCircleHeaderButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            color: Colors.white,
            size: 20,
          ),
        ),
      ),
    );
  }

  Widget _buildMainFeaturesGrid(bool isWide) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _mainFeatures.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: isWide ? 6 : 4,
        crossAxisSpacing: 12,
        mainAxisSpacing: 14,
        childAspectRatio: 0.9,
      ),
      itemBuilder: (context, index) {
        final feature = _mainFeatures[index];
        final bgColor = (feature['bgColor'] as Color?) ?? cardLavender;
        final iconColor = (feature['iconColor'] as Color?) ?? darkText;

        return InkWell(
          onTap: () {
            if (feature['action'] == 'create_quiz') {
              _openCreateQuizScreen();
            } else if (feature['action'] == 'create_room') {
              _openCreateRoomScreen();
            } else if (feature['action'] == 'room_list') {
              _openRoomListScreen();
            } else {
              _openMoreFeaturesSheet();
            }
          },
          borderRadius: BorderRadius.circular(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  feature['icon'] as IconData,
                  color: iconColor,
                  size: 26,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                feature['label'] as String,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppTheme.darkTextPrimary
                      : darkText,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // =========================
  // LƯỚI MÔN HỌC (API THẬT)
  // =========================

  ({IconData icon, Color color}) _resolveSubjectVisual(SubjectModel subject) {
    final rawName = subject.tenMon.trim().toLowerCase();
    final rawIcon = (subject.bieuTuong ?? '').trim().toLowerCase();
    final key = '$rawName $rawIcon';

    if (key.contains('toán') || key.contains('math') || key.contains('calc')) {
      return (icon: Icons.calculate_rounded, color: const Color(0xFF2563EB));
    }
    if (key.contains('vật lý') || key.contains('lý') || key.contains('phys')) {
      return (icon: Icons.bolt_rounded, color: const Color(0xFFD97706));
    }
    if (key.contains('hóa') || key.contains('chem') || key.contains('scien')) {
      return (icon: Icons.science_rounded, color: const Color(0xFF059669));
    }
    if (key.contains('sinh') || key.contains('bio')) {
      return (icon: Icons.biotech_rounded, color: const Color(0xFF16A34A));
    }
    if (key.contains('lập trình') ||
        key.contains('tin học') ||
        key.contains('cntt') ||
        key.contains('code') ||
        key.contains('it')) {
      return (icon: Icons.code_rounded, color: const Color(0xFF4F46E5));
    }
    if (key.contains('tiếng anh') ||
        key.contains('ngoại ngữ') ||
        key.contains('english') ||
        key.contains('lang')) {
      return (icon: Icons.translate_rounded, color: const Color(0xFF0284C7));
    }
    if (key.contains('ngữ văn') ||
        key.contains('văn') ||
        key.contains('liter')) {
      return (icon: Icons.auto_stories_rounded, color: const Color(0xFFE11D48));
    }
    if (key.contains('lịch sử') ||
        key.contains('sử') ||
        key.contains('hist')) {
      return (
        icon: Icons.account_balance_rounded,
        color: const Color(0xFFB45309),
      );
    }
    if (key.contains('địa') || key.contains('geo')) {
      return (icon: Icons.public_rounded, color: const Color(0xFF0D9488));
    }
    if (key.contains('âm nhạc') ||
        key.contains('nhạc') ||
        key.contains('music')) {
      return (icon: Icons.music_note_rounded, color: const Color(0xFFDB2777));
    }
    if (key.contains('mỹ thuật') ||
        key.contains('hội họa') ||
        key.contains('art')) {
      return (icon: Icons.palette_rounded, color: const Color(0xFF9333EA));
    }
    if (key.contains('thể dục') || key.contains('sport')) {
      return (
        icon: Icons.sports_soccer_rounded,
        color: const Color(0xFFEA580C),
      );
    }
    if (key.contains('gdcd') ||
        key.contains('công dân') ||
        key.contains('pháp luật')) {
      return (icon: Icons.balance_rounded, color: const Color(0xFF475569));
    }
    if (key.contains('khác') || key.contains('other')) {
      return (icon: Icons.category_rounded, color: const Color(0xFF64748B));
    }

    const fallbackList = [
      (icon: Icons.lightbulb_rounded, color: Color(0xFF565CEB)),
      (icon: Icons.extension_rounded, color: Color(0xFF0891B2)),
      (icon: Icons.school_rounded, color: Color(0xFF7C3AED)),
      (icon: Icons.psychology_rounded, color: Color(0xFFEA580C)),
    ];
    return fallbackList[rawName.hashCode.abs() % fallbackList.length];
  }

  Widget _buildSubjectIcon(SubjectModel subject, IconData fallbackIcon, Color color) {
    final symbol = subject.bieuTuong?.trim();
    if (symbol != null &&
        symbol.isNotEmpty &&
        symbol.characters.length <= 2 &&
        RegExp(r'[^\x00-\x7F]').hasMatch(symbol)) {
      return Text(
        symbol,
        style: const TextStyle(fontSize: 25),
        textAlign: TextAlign.center,
      );
    }
    return Icon(
      fallbackIcon,
      color: color,
      size: 27,
    );
  }

  Widget _buildSubjectGrid(bool isWide) {
    return FutureBuilder<core.List<SubjectModel>>(
      future: _subjectsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 120,
            child: Center(
              child: CircularProgressIndicator(color: primaryPurple),
            ),
          );
        }

        if (snapshot.hasError) {
          final errorDetail = snapshot.error
              .toString()
              .replaceFirst('Exception: ', '');

          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE3E6FA)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Không thể tải danh sách môn học',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFFE53935),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        errorDetail,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF5D617A),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: _loadSubjects,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Thử lại'),
                ),
              ],
            ),
          );
        }

        final subjects = snapshot.data ?? [];
        if (subjects.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                'Chưa có môn học nào',
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
            ),
          );
        }

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: subjects.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: isWide ? 6 : 4,
            crossAxisSpacing: 12,
            mainAxisSpacing: 14,
            childAspectRatio: 0.88,
          ),
          itemBuilder: (context, index) {
            final subject = subjects[index];
            final visual = _resolveSubjectVisual(subject);
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final iconColor = isDark ? const Color(0xFF9EA4FF) : primaryPurple;
            final tileBg = isDark
                ? primaryPurple.withValues(alpha: 0.18)
                : cardLavender;

            return InkWell(
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SubjectDetailScreen(subjectId: subject.id),
                  ),
                );
                if (mounted) {
                  _loadSubjects();
                }
              },
              borderRadius: BorderRadius.circular(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: tileBg,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: _buildSubjectIcon(subject, visual.icon, iconColor),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    subject.tenMon,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppTheme.darkTextPrimary
                          : darkText,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // =========================
  // 2. TRANG LỊCH SỬ
  // =========================

  Widget _buildHistoryPage() {
    return const QuizHistoryScreen();
  }

  // =========================
  // 3. TRANG BẠN BÈ
  // =========================

  Widget _buildFriendsPage() {
    return const FriendsTab();
  }

  // =========================
  // 4. TRANG CÀI ĐẶT
  // =========================

  Widget _buildSettingsPage() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? AppTheme.darkTextPrimary : darkText;
    final cardBg = isDark ? AppTheme.darkSurface : cardLavender;
    final subColor =
        isDark ? AppTheme.darkTextSecondary : const Color(0xFF5D617A);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                const SizedBox(height: 8),
                Text(
                  'Cài đặt',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 20),

                InkWell(
                  onTap: _openProfileScreen,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: isDark
                          ? Border.all(color: AppTheme.darkCardBorder)
                          : null,
                    ),
                    child: Row(
                      children: [
                        _buildUserAvatar(
                          size: 56,
                          fontSize: 24,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                userName,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: titleColor,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                currentUser?.email ?? '',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: subColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: primaryPurple,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                if (_isAdminUser)
                  _buildSettingTile(
                    icon: Icons.admin_panel_settings_rounded,
                    title: 'Quay lại trang Quản trị',
                    trailingText: 'Admin',
                    onTap: _backToAdminDashboard,
                  ),

                if (!_isAdminUser)
                  _buildSettingTile(
                    icon: Icons.lock_reset_rounded,
                    title: 'Đổi mật khẩu',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ChangePasswordScreen(),
                        ),
                      );
                    },
                  ),

                ValueListenableBuilder<ThemeMode>(
                  valueListenable: AppTheme.themeModeNotifier,
                  builder: (_, _, _) => _buildSettingTile(
                    icon: Icons.contrast_rounded,
                    title: 'Giao diện',
                    trailingText: AppTheme.themeModeLabel,
                    onTap: _openThemeSelectorSheet,
                  ),
                ),
                _buildSettingTile(
                  icon: Icons.notifications_none_rounded,
                  title: 'Thông báo',
                  trailingText: _unreadCount > 0 ? '$_unreadCount mới' : null,
                  onTap: _openNotificationsSheet,
                ),
                _buildSettingTile(
                  icon: Icons.headset_mic_outlined,
                  title: 'Hỗ trợ',
                  onTap: _openSupportSheet,
                ),
                _buildSettingTile(
                  icon: Icons.flag_outlined,
                  title: 'Báo cáo / Góp ý',
                  onTap: () => ReportSheet.show(context),
                ),
                _buildSettingTile(
                  icon: Icons.logout_rounded,
                  title: 'Đăng xuất',
                  isDanger: true,
                  onTap: _logout,
                ),
                _buildSettingTile(
                  icon: Icons.info_outline_rounded,
                  title: 'Phiên bản ứng dụng',
                  trailingText: 'v1.0.0',
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSettingTile({
    required IconData icon,
    required String title,
    String? trailingText,
    bool isDanger = false,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color itemColor = isDanger
        ? const Color(0xFFE53935)
        : (isDark ? AppTheme.darkTextPrimary : darkText);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isDark ? AppTheme.darkCardBorder : const Color(0xFFE8EAFA),
          ),
        ),
        child: ListTile(
          leading: Icon(
            icon,
            color: isDanger ? const Color(0xFFE53935) : primaryPurple,
          ),
          title: Text(
            title,
            style: TextStyle(
              color: itemColor,
              fontWeight: FontWeight.w600,
              fontSize: 14.5,
            ),
          ),
          trailing: trailingText != null
              ? Text(
                  trailingText,
                  style: TextStyle(
                    color: isDark ? AppTheme.darkTextSecondary : Colors.grey,
                    fontSize: 13,
                  ),
                )
              : Icon(
                  Icons.chevron_right_rounded,
                  color: isDanger ? const Color(0xFFE53935) : Colors.grey,
                ),
          onTap: onTap,
        ),
      ),
    );
  }

  // =========================
  // THANH ĐIỀU HƯỚNG DƯỚI CÙNG
  // =========================

  Widget _buildBottomNavigation() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = [
      {'icon': Icons.home_rounded, 'label': 'Trang chủ'},
      {'icon': Icons.history_rounded, 'label': 'Lịch sử'},
      {'icon': Icons.people_outline_rounded, 'label': 'Bạn bè'},
      {'icon': Icons.settings_outlined, 'label': 'Cài đặt'},
    ];

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? AppTheme.darkCardBorder : const Color(0xFFE8EAFA),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: core.List.generate(items.length, (index) {
              final isSelected = _selectedIndex == index;
              final Color color = isSelected
                  ? accentOrange
                  : (isDark ? AppTheme.darkTextSecondary : darkText);

              return Expanded(
                child: InkWell(
                  onTap: () {
                    setState(() {
                      _selectedIndex = index;
                    });
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            items[index]['icon'] as IconData,
                            color: color,
                            size: 24,
                          ),
                          if (index == 2 && _unreadChatCount > 0)
                            Positioned(
                              right: -7,
                              top: -4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4.5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE53935),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  _unreadChatCount > 9
                                      ? '9+'
                                      : '$_unreadChatCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        items[index]['label'] as String,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w500,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}