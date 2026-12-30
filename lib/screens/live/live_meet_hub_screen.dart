import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../theme/app_theme.dart';
import 'live_meet_room_screen.dart';

class _LiveMemberPing {
  final String peerId;
  final String roomCode;
  final String roomTitle;
  final bool isPrivate;
  final String password;
  final String name;
  final DateTime lastSeen;

  const _LiveMemberPing({
    required this.peerId,
    required this.roomCode,
    required this.roomTitle,
    required this.isPrivate,
    required this.password,
    required this.name,
    required this.lastSeen,
  });
}

class _ActiveLiveRoom {
  final String roomCode;
  final String roomTitle;
  final bool isPrivate;
  final String password;
  final List<String> memberNames;

  const _ActiveLiveRoom({
    required this.roomCode,
    required this.roomTitle,
    required this.isPrivate,
    required this.password,
    required this.memberNames,
  });
}

class LiveMeetHubScreen extends StatefulWidget {
  const LiveMeetHubScreen({super.key});

  @override
  State<LiveMeetHubScreen> createState() => _LiveMeetHubScreenState();
}

class _LiveMeetHubScreenState extends State<LiveMeetHubScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const String directoryChannelName = 'live_rooms_directory';

  final SupabaseClient _supabase = Supabase.instance.client;
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  RealtimeChannel? _directoryChannel;
  final Map<String, _LiveMemberPing> _memberPings = {};
  Timer? _pruneTimer;
  List<_ActiveLiveRoom> _activeRooms = [];

  bool _initialMicOn = true;
  bool _initialCamOn = true;
  bool _createPrivate = false;

  @override
  void initState() {
    super.initState();
    _subscribeDirectory();
    _pruneTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _rebuildActiveRooms(),
    );
  }

  @override
  void dispose() {
    _pruneTimer?.cancel();
    if (_directoryChannel != null) {
      _supabase.removeChannel(_directoryChannel!);
    }
    _codeController.dispose();
    _titleController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _subscribeDirectory() {
    final channel = _supabase.channel(
      directoryChannelName,
      opts: const RealtimeChannelConfig(self: true),
    );
    _directoryChannel = channel;

    channel
        .onBroadcast(
          event: 'room_ping',
          callback: (raw) {
            final map = Map<String, dynamic>.from(raw);
            final data = (map['roomCode'] == null && map['payload'] is Map)
                ? Map<String, dynamic>.from(map['payload'] as Map)
                : map;
            final peerId = (data['peerId'] ?? '').toString().trim();
            final code = (data['roomCode'] ?? '').toString().trim();
            if (peerId.isEmpty || code.isEmpty) return;

            _memberPings[peerId] = _LiveMemberPing(
              peerId: peerId,
              roomCode: code,
              roomTitle: (data['roomTitle'] ?? 'Phòng #$code').toString().trim(),
              isPrivate: data['isPrivate'] == true,
              password: (data['password'] ?? '').toString(),
              name: (data['name'] ?? 'Người dùng').toString().trim(),
              lastSeen: DateTime.now(),
            );
            _rebuildActiveRooms();
          },
        )
        .onBroadcast(
          event: 'room_leave',
          callback: (raw) {
            final map = Map<String, dynamic>.from(raw);
            final data = (map['peerId'] == null && map['payload'] is Map)
                ? Map<String, dynamic>.from(map['payload'] as Map)
                : map;
            final peerId = (data['peerId'] ?? '').toString().trim();
            if (peerId.isEmpty) return;
            if (_memberPings.remove(peerId) != null) {
              _rebuildActiveRooms();
            }
          },
        )
        .onPresenceSync((_) => _rebuildActiveRooms())
        .subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        _rebuildActiveRooms();
      }
    });
  }

  void _rebuildActiveRooms() {
    if (!mounted) return;
    final now = DateTime.now();

    // Xóa thành viên không gửi heartbeat quá 8 giây (đã thoát hoặc đóng tab)
    _memberPings.removeWhere(
      (_, ping) => now.difference(ping.lastSeen).inSeconds > 8,
    );

    final Map<String, _ActiveLiveRoom> grouped = {};
    for (final ping in _memberPings.values) {
      final existing = grouped[ping.roomCode];
      if (existing == null) {
        grouped[ping.roomCode] = _ActiveLiveRoom(
          roomCode: ping.roomCode,
          roomTitle: ping.roomTitle.isNotEmpty
              ? ping.roomTitle
              : 'Phòng #${ping.roomCode}',
          isPrivate: ping.isPrivate,
          password: ping.password,
          memberNames: [ping.name],
        );
      } else {
        final updatedNames = List<String>.from(existing.memberNames);
        if (!updatedNames.contains(ping.name)) {
          updatedNames.add(ping.name);
        }
        grouped[ping.roomCode] = _ActiveLiveRoom(
          roomCode: ping.roomCode,
          roomTitle: existing.roomTitle,
          isPrivate: existing.isPrivate || ping.isPrivate,
          password: existing.password.isNotEmpty
              ? existing.password
              : ping.password,
          memberNames: updatedNames,
        );
      }
    }

    final list = grouped.values.toList()
      ..sort((a, b) => b.memberNames.length.compareTo(a.memberNames.length));

    setState(() => _activeRooms = list);
  }

  void _refreshRoomsFromPresence() {
    _rebuildActiveRooms();
    // Gửi yêu cầu để các phòng đang hoạt động phản hồi lại ngay lập tức
    _directoryChannel?.sendBroadcastMessage(
      event: 'room_discover',
      payload: {'ts': DateTime.now().millisecondsSinceEpoch},
    );
  }

  void _createNewLiveRoom() {
    if (_createPrivate && _passwordController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập mật khẩu cho phòng Live riêng tư.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final code = (100000 + Random().nextInt(900000)).toString();
    final customTitle = _titleController.text.trim();
    _enterRoom(
      roomCode: code,
      roomTitle: customTitle.isNotEmpty ? customTitle : 'Phòng #$code',
      isPrivate: _createPrivate,
      password: _createPrivate ? _passwordController.text.trim() : '',
      isHost: true,
    );
  }

  Future<void> _joinActiveRoom(_ActiveLiveRoom room) async {
    if (room.isPrivate && room.password.isNotEmpty) {
      final ok = await _promptPassword(room.roomTitle, room.password);
      if (!ok || !mounted) return;
    }
    _enterRoom(
      roomCode: room.roomCode,
      roomTitle: room.roomTitle,
      isPrivate: room.isPrivate,
      password: room.password,
      isHost: false,
    );
  }

  Future<void> _joinByCode() async {
    final code = _codeController.text.trim().replaceAll('#', '');
    if (code.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập mã phòng Live hợp lệ (ít nhất 4 ký tự).'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final match = _activeRooms.where((r) => r.roomCode == code).toList();
    if (match.isNotEmpty) {
      await _joinActiveRoom(match.first);
      return;
    }

    _enterRoom(
      roomCode: code,
      roomTitle: 'Phòng #$code',
      isPrivate: false,
      password: '',
      isHost: false,
    );
  }

  Future<bool> _promptPassword(String roomTitle, String expected) async {
    final ctrl = TextEditingController();
    String? error;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.lock_rounded, color: primaryPurple, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Phòng riêng tư',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Nhập mật khẩu để vào "$roomTitle":',
                style: const TextStyle(fontSize: 13.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                obscureText: true,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Mật khẩu phòng',
                  errorText: error,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onSubmitted: (_) {
                  if (ctrl.text.trim() == expected) {
                    Navigator.pop(ctx, true);
                  } else {
                    setDialogState(() => error = 'Mật khẩu không chính xác.');
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () {
                if (ctrl.text.trim() == expected) {
                  Navigator.pop(ctx, true);
                } else {
                  setDialogState(() => error = 'Mật khẩu không chính xác.');
                }
              },
              child: const Text('Vào phòng'),
            ),
          ],
        ),
      ),
    );

    ctrl.dispose();
    return result == true;
  }

  Future<void> _enterRoom({
    required String roomCode,
    required String roomTitle,
    required bool isPrivate,
    required String password,
    required bool isHost,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LiveMeetRoomScreen(
          roomCode: roomCode,
          roomTitle: roomTitle,
          isPrivate: isPrivate,
          roomPassword: password,
          initialMicOn: _initialMicOn,
          initialCamOn: _initialCamOn,
          isHost: isHost,
        ),
      ),
    );
    if (mounted) {
      _refreshRoomsFromPresence();
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) _refreshRoomsFromPresence();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? AppTheme.darkBackground : const Color(0xFFF6F7FC);
    final surface = isDark ? AppTheme.darkSurface : Colors.white;
    final border = isDark ? AppTheme.darkCardBorder : const Color(0xFFE6E9F5);
    final textPrimary =
        isDark ? AppTheme.darkTextPrimary : const Color(0xFF1E1E2C);
    final textSub =
        isDark ? AppTheme.darkTextSecondary : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: pageBg,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.of(context).padding.top + 10,
              16,
              20,
            ),
            decoration: const BoxDecoration(
              gradient: AppTheme.primaryGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Row(
                  children: [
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
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Phòng Live Học Tập',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Tạo phòng công khai / riêng tư & xem ai đang online',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFFDCE0FF),
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: _refreshRoomsFromPresence,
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
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. TẠO PHÒNG LIVE MỚI (CÓ TÙY CHỌN RIÊNG TƯ)
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tạo phòng Live mới',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _titleController,
                              decoration: InputDecoration(
                                hintText: 'Tên phòng (VD: Ôn thi Lập trình)',
                                prefixIcon: const Icon(
                                  Icons.title_rounded,
                                  color: primaryPurple,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildToggleTile(
                                    icon: _initialMicOn
                                        ? Icons.mic_rounded
                                        : Icons.mic_off_rounded,
                                    label: _initialMicOn
                                        ? 'Micro: Bật'
                                        : 'Micro: Tắt',
                                    active: _initialMicOn,
                                    onTap: () => setState(
                                      () => _initialMicOn = !_initialMicOn,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _buildToggleTile(
                                    icon: _initialCamOn
                                        ? Icons.videocam_rounded
                                        : Icons.videocam_off_rounded,
                                    label: _initialCamOn
                                        ? 'Camera: Bật'
                                        : 'Camera: Tắt',
                                    active: _initialCamOn,
                                    onTap: () => setState(
                                      () => _initialCamOn = !_initialCamOn,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Material(
                              type: MaterialType.transparency,
                              child: SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  'Phòng riêng tư (có mật khẩu)',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  _createPrivate
                                      ? 'Chỉ người có mật khẩu mới vào được phòng'
                                      : 'Mọi người đều có thể nhìn thấy & tham gia ngay',
                                  style: TextStyle(fontSize: 12, color: textSub),
                                ),
                                secondary: Icon(
                                  _createPrivate
                                      ? Icons.lock_rounded
                                      : Icons.public_rounded,
                                  color: _createPrivate
                                      ? const Color(0xFFD97706)
                                      : const Color(0xFF0F9D6B),
                                ),
                                value: _createPrivate,
                                onChanged: (v) =>
                                    setState(() => _createPrivate = v),
                              ),
                            ),
                            if (_createPrivate) ...[
                              const SizedBox(height: 6),
                              TextField(
                                controller: _passwordController,
                                obscureText: true,
                                decoration: InputDecoration(
                                  hintText: 'Nhập mật khẩu phòng riêng tư',
                                  prefixIcon: const Icon(
                                    Icons.key_rounded,
                                    color: Color(0xFFD97706),
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: ElevatedButton.icon(
                                onPressed: _createNewLiveRoom,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryPurple,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.video_call_rounded,
                                  size: 23,
                                ),
                                label: const Text(
                                  'Tạo & Bắt đầu Live',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 2. THAM GIA BẰNG MÃ PHÒNG
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _codeController,
                                textInputAction: TextInputAction.go,
                                onSubmitted: (_) => _joinByCode(),
                                decoration: InputDecoration(
                                  hintText: 'Nhập mã phòng Live (VD: 123456)',
                                  prefixIcon: const Icon(
                                    Icons.tag_rounded,
                                    color: primaryPurple,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              height: 48,
                              child: ElevatedButton(
                                onPressed: _joinByCode,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0F9D6B),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text(
                                  'Vào ngay',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // 3. DANH SÁCH PHÒNG LIVE ĐANG DIỄN RA
                      Row(
                        children: [
                          Text(
                            'Phòng Live đang diễn ra (${_activeRooms.length})',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: textPrimary,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDC2626)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.fiber_manual_record,
                                  color: Color(0xFFDC2626),
                                  size: 9,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Realtime',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFDC2626),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (_activeRooms.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: border),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.videocam_outlined,
                                size: 44,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Chưa có phòng Live nào đang mở',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Hãy tạo phòng mới phía trên để bắt đầu học nhóm!',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12.5, color: textSub),
                              ),
                            ],
                          ),
                        )
                      else
                        ..._activeRooms.map(
                          (room) => Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: border),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: room.isPrivate
                                        ? const Color(0xFFFEF3C7)
                                        : const Color(0xFFDCFCE7),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    room.isPrivate
                                        ? Icons.lock_rounded
                                        : Icons.videocam_rounded,
                                    color: room.isPrivate
                                        ? const Color(0xFFD97706)
                                        : const Color(0xFF16A34A),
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
                                          Flexible(
                                            child: Text(
                                              room.roomTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w800,
                                                color: textPrimary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: room.isPrivate
                                                  ? const Color(0xFFD97706)
                                                      .withValues(alpha: 0.14)
                                                  : const Color(0xFF16A34A)
                                                      .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              room.isPrivate
                                                  ? 'Riêng tư'
                                                  : 'Công khai',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: room.isPrivate
                                                    ? const Color(0xFFD97706)
                                                    : const Color(0xFF16A34A),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '#${room.roomCode} • ${room.memberNames.length} người: ${room.memberNames.join(', ')}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: textSub,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  onPressed: () => _joinActiveRoom(room),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryPurple,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  child: Text(
                                    room.isPrivate ? 'Mở khóa' : 'Tham gia',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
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

  Widget _buildToggleTile({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final color = active ? primaryPurple : const Color(0xFFDC2626);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 19),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
