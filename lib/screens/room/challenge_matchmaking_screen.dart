import 'dart:async';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../models/exam_model.dart';
import '../../services/exam_service.dart';
import '../../services/rank_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common/app_logo.dart';
import '../quiz/quiz_taking_screen.dart';

enum _MatchState { searching, found, error }

/// Màn hình ghép trận Thách đấu 1vs1 thật (Realtime qua Supabase).
/// - Chỉ ghép khi thực sự có người chơi thứ 2 tham gia phòng.
/// - Nếu chưa có phòng chờ, tự tạo 1 phòng công khai 2 người và lắng nghe Realtime.
/// - Khi bấm "Hủy tìm trận", tự hủy phòng tạm để không để lại phòng rác.
class ChallengeMatchmakingScreen extends StatefulWidget {
  const ChallengeMatchmakingScreen({super.key});

  @override
  State<ChallengeMatchmakingScreen> createState() =>
      _ChallengeMatchmakingScreenState();
}

class _ChallengeMatchmakingScreenState extends State<ChallengeMatchmakingScreen>
    with SingleTickerProviderStateMixin {
  static const Color accentOrange = Color(0xFFF79E1B);

  final SupabaseClient _supabase = Supabase.instance.client;
  final Random _random = Random();

  late final AnimationController _pulseController;
  Timer? _elapsedTimer;
  Timer? _countdownTimer;
  RealtimeChannel? _roomChannel;

  _MatchState _state = _MatchState.searching;
  int _elapsedSeconds = 0;
  int _countdown = 3;
  String _statusText = 'Đang tìm phòng thách đấu...';
  String? _errorMessage;

  // Thông tin người chơi hiện tại
  String _myName = 'Bạn';
  String _myAvatar = '';
  String _myRank = 'ĐỒNG';

  // Thông tin đối thủ thật & phòng ghép được
  String _opponentName = 'Đối thủ';
  String _opponentAvatar = '';
  String _opponentRank = 'ĐỒNG';
  Map<String, dynamic>? _matchedRoom;
  String? _createdRoomId;

  bool _isCancelled = false;
  bool _hasNavigated = false;
  bool _isCleaningUp = false;
  bool _isEnteringMatch = false;

  User? get _currentUser => FirebaseAuth.instance.currentUser;
  String get _myUid => _currentUser?.uid ?? '';

  final List<String> _searchingMessages = const [
    'Đang tìm phòng thách đấu...',
    'Đang chờ đối thủ thật tham gia...',
    'Giữ màn hình mở để ghép trận ngay khi có người...',
  ];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();

    _initMyProfile();
    _startElapsedTimer();
    _startRealMatchmaking();
  }

  @override
  void dispose() {
    _isCancelled = true;
    _pulseController.dispose();
    _elapsedTimer?.cancel();
    _countdownTimer?.cancel();
    if (_roomChannel != null) {
      _supabase.removeChannel(_roomChannel!);
      _roomChannel = null;
    }
    if (!_hasNavigated && _createdRoomId != null) {
      unawaited(_cleanupCreatedRoom());
    }
    super.dispose();
  }

  void _initMyProfile() {
    final user = _currentUser;
    if (user == null) return;
    _myName = (user.displayName != null && user.displayName!.trim().isNotEmpty)
        ? user.displayName!.trim()
        : ((user.email ?? 'Bạn').split('@').first);
    _myAvatar = (user.photoURL ?? '').trim();

    if ((user.email ?? '').isNotEmpty) {
      _supabase
          .from('nguoi_dung')
          .select('ten_hien_thi, anh_dai_dien, hang')
          .ilike('email', user.email!)
          .maybeSingle()
          .then((row) {
        if (row == null || !mounted) return;
        setState(() {
          final dbName = (row['ten_hien_thi'] ?? '').toString().trim();
          final dbAvatar = (row['anh_dai_dien'] ?? '').toString().trim();
          final dbRank = (row['hang'] ?? '').toString().trim();
          if (dbName.isNotEmpty) _myName = dbName;
          if (dbAvatar.isNotEmpty) _myAvatar = dbAvatar;
          if (dbRank.isNotEmpty) _myRank = dbRank.toUpperCase();
        });
      }).catchError((_) {});
    }
  }

  void _startElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _state != _MatchState.searching) {
        timer.cancel();
        return;
      }
      setState(() {
        _elapsedSeconds++;
        _statusText =
            _searchingMessages[_elapsedSeconds % _searchingMessages.length];
      });
    });
  }

  Future<void> _startRealMatchmaking() async {
    if (_myUid.isEmpty) {
      setState(() {
        _state = _MatchState.error;
        _errorMessage = 'Bạn chưa đăng nhập. Vui lòng đăng nhập lại.';
      });
      return;
    }

    try {
      // 1. Tìm phòng công khai 2 người đang chờ do người khác tạo
      final existingRoom = await _findOpenTwoPlayerRoom();
      if (!mounted || _isCancelled) return;

      if (existingRoom != null) {
        await _joinFoundRoom(existingRoom);
        return;
      }

      // 2. Không có phòng chờ -> tạo phòng công khai 2 người mới và chờ đối thủ thật
      await _createWaitingRoomAndListen();
    } catch (e) {
      if (!mounted || _isCancelled) return;
      _elapsedTimer?.cancel();
      setState(() {
        _state = _MatchState.error;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<Map<String, dynamic>?> _findOpenTwoPlayerRoom() async {
    final roomRes = await _supabase
        .from('phong_thi')
        .select(
          '*, chu_phong:chu_phong_id(*), thanh_vien_phong(id, nguoi_dung_id)',
        )
        .eq('trang_thai', 'dang_cho')
        .eq('rieng_tu', false)
        .order('ngay_tao', ascending: true);

    final rooms = List<Map<String, dynamic>>.from(roomRes as List);
    final candidates = rooms.where((room) {
      final pwd = (room['mat_khau'] ?? '').toString().trim();
      if (pwd.isNotEmpty) return false;
      if (room['chu_phong_id']?.toString() == _myUid) return false;

      final maxPlayers = (room['so_nguoi_toi_da'] as num?)?.toInt() ?? 2;
      if (maxPlayers != 2) return false;

      final members = room['thanh_vien_phong'];
      final count = members is List ? members.length : 0;
      return count == 1;
    }).toList();

    if (candidates.isEmpty) return null;
    return candidates.first;
  }

  Future<void> _joinFoundRoom(Map<String, dynamic> room) async {
    final roomId = room['id']?.toString() ?? '';
    if (roomId.isEmpty) return;

    await _supabase.from('thanh_vien_phong').upsert(
      {
        'phong_id': roomId,
        'nguoi_dung_id': _myUid,
        'san_sang': true,
      },
      onConflict: 'phong_id,nguoi_dung_id',
    );

    final host = room['chu_phong'];
    _applyOpponentFromMap(host is Map ? Map<String, dynamic>.from(host) : null);

    if (!mounted || _isCancelled) return;
    _elapsedTimer?.cancel();
    setState(() {
      _matchedRoom = room;
      _state = _MatchState.found;
      _countdown = 3;
    });
    _startCountdown();
  }

  Future<void> _createWaitingRoomAndListen() async {
    // Chọn 1 đề thi công khai có câu hỏi
    final exams = await ExamService.getPublishedExams(limit: 50);
    final validExams = exams.where((e) => (e.soLuongCauHoi ?? 0) > 0).toList();
    final pool = validExams.isNotEmpty ? validExams : exams;

    if (pool.isEmpty) {
      throw Exception('Hiện chưa có đề thi công khai nào để mở phòng thách đấu.');
    }

    final ExamModel chosenExam = pool[_random.nextInt(pool.length)];
    final roomCode = (100000 + _random.nextInt(900000)).toString();

    final roomPayload = <String, dynamic>{
      'ma_phong': roomCode,
      'chu_phong_id': _myUid,
      'de_thi_id': chosenExam.id,
      'so_nguoi_toi_da': 2,
      'rieng_tu': false,
      'trang_thai': 'dang_cho',
    };

    // Chọn chế độ chơi 1vs1 / thách đấu nếu có trong bảng che_do_choi
    try {
      final modes = await _supabase
          .from('che_do_choi')
          .select('id, ten_che_do')
          .eq('trang_thai', true);
      final modeList = List<Map<String, dynamic>>.from(modes as List);
      if (modeList.isNotEmpty) {
        final duelMode = modeList.firstWhere(
          (m) {
            final name = (m['ten_che_do'] ?? '').toString().toLowerCase();
            return name.contains('1vs1') ||
                name.contains('1v1') ||
                name.contains('đối kháng') ||
                name.contains('thách đấu');
          },
          orElse: () => modeList.first,
        );
        roomPayload['che_do_choi_id'] = duelMode['id'];
      }
    } catch (_) {}

    final inserted = await _supabase
        .from('phong_thi')
        .insert(roomPayload)
        .select('*')
        .single();

    final roomMap = Map<String, dynamic>.from(inserted);
    final roomId = roomMap['id'].toString();
    _createdRoomId = roomId;

    await _supabase.from('thanh_vien_phong').upsert(
      {
        'phong_id': roomId,
        'nguoi_dung_id': _myUid,
        'san_sang': true,
      },
      onConflict: 'phong_id,nguoi_dung_id',
    );

    if (!mounted || _isCancelled) {
      await _cleanupCreatedRoom();
      return;
    }

    setState(() {
      _matchedRoom = roomMap;
      _statusText = 'Đang chờ đối thủ thật vào phòng #$roomCode...';
    });

    // Lắng nghe Realtime khi có người chơi thứ 2 tham gia phòng
    _roomChannel = _supabase
        .channel('matchmaking:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'thanh_vien_phong',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'phong_id',
            value: roomId,
          ),
          callback: (payload) async {
            final newMember = payload.newRecord;
            final joinedUid = newMember['nguoi_dung_id']?.toString() ?? '';
            if (joinedUid.isEmpty || joinedUid == _myUid) return;
            if (!mounted || _isCancelled || _state == _MatchState.found) return;

            Map<String, dynamic>? oppProfile;
            try {
              final res = await _supabase
                  .from('nguoi_dung')
                  .select('id, email, ten_hien_thi, ho_ten, anh_dai_dien, hang')
                  .eq('id', joinedUid)
                  .maybeSingle();
              if (res != null) {
                oppProfile = Map<String, dynamic>.from(res);
              }
            } catch (_) {}

            if (!mounted || _isCancelled || _state == _MatchState.found) return;
            _applyOpponentFromMap(oppProfile);
            _elapsedTimer?.cancel();
            setState(() {
              _state = _MatchState.found;
              _countdown = 3;
            });
            _startCountdown();
          },
        )
        .subscribe();
  }

  void _applyOpponentFromMap(Map<String, dynamic>? profile) {
    if (profile == null) {
      _opponentName = 'Đối thủ';
      _opponentAvatar = '';
      _opponentRank = 'ĐỒNG';
      return;
    }

    final rawName =
        (profile['ten_hien_thi'] ?? profile['ho_ten'] ?? '').toString().trim();
    final email = (profile['email'] ?? '').toString().trim();
    _opponentName = rawName.isNotEmpty
        ? rawName
        : (email.contains('@') ? email.split('@').first : 'Đối thủ');
    _opponentAvatar =
        (profile['anh_dai_dien'] ?? profile['anh_dai_dien_url'] ?? '')
            .toString()
            .trim();
    final r = (profile['hang'] ?? '').toString().trim();
    _opponentRank = r.isNotEmpty ? r.toUpperCase() : 'ĐỒNG';
  }

  Future<void> _cleanupCreatedRoom() async {
    final roomId = _createdRoomId;
    if (roomId == null || _isCleaningUp) return;
    _isCleaningUp = true;

    try {
      await _supabase.from('thanh_vien_phong').delete().eq('phong_id', roomId);
      await _supabase
          .from('phong_thi')
          .update({'trang_thai': 'da_huy'}).eq('id', roomId);
    } catch (_) {}
    _createdRoomId = null;
  }

  Future<void> _cancelMatchmaking() async {
    _isCancelled = true;
    _elapsedTimer?.cancel();
    _countdownTimer?.cancel();
    if (_roomChannel != null) {
      _supabase.removeChannel(_roomChannel!);
      _roomChannel = null;
    }
    if (_createdRoomId != null && !_hasNavigated) {
      await _cleanupCreatedRoom();
    }
    if (mounted) Navigator.pop(context);
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _isCancelled) {
        timer.cancel();
        return;
      }
      if (_countdown <= 1) {
        timer.cancel();
        _enterMatchDirectly();
      } else {
        setState(() => _countdown--);
      }
    });
  }

  Future<void> _enterMatchDirectly() async {
    if (_hasNavigated || _isEnteringMatch || !mounted || _matchedRoom == null) {
      return;
    }
    _isEnteringMatch = true;
    _countdownTimer?.cancel();

    final room = Map<String, dynamic>.from(_matchedRoom!);
    final roomId = room['id']?.toString() ?? '';
    final roomCode = room['ma_phong']?.toString() ?? '';
    final modeId = room['che_do_choi_id']?.toString();

    try {
      // Đánh dấu phòng đã bắt đầu thi để người thứ 3 không vào nữa
      if (roomId.isNotEmpty) {
        try {
          await _supabase
              .from('phong_thi')
              .update({'trang_thai': 'dang_thi'}).eq('id', roomId);
        } catch (_) {}
      }

      // Lấy dữ liệu đề thi của phòng
      Map<String, dynamic>? examData;
      if (room['de_thi'] is Map) {
        examData = Map<String, dynamic>.from(room['de_thi'] as Map);
      } else {
        final examId = room['de_thi_id']?.toString() ?? '';
        if (examId.isNotEmpty) {
          final res = await _supabase
              .from('de_thi')
              .select('*, mon_hoc:mon_hoc_id(ten_mon)')
              .eq('id', examId)
              .maybeSingle();
          if (res != null) {
            examData = Map<String, dynamic>.from(res);
          }
        }
      }

      if (examData == null) {
        throw Exception('Không tìm thấy thông tin đề thi của phòng ghép.');
      }

      if (_roomChannel != null) {
        _supabase.removeChannel(_roomChannel!);
        _roomChannel = null;
      }

      _hasNavigated = true;
      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => QuizTakingScreen(
            exam: ExamModel.fromJson(examData!),
            gameModeId: (modeId != null && modeId.isNotEmpty) ? modeId : null,
            roomId: roomId,
            roomTitle: 'Thách đấu #$roomCode',
          ),
        ),
      );
    } catch (e) {
      _isEnteringMatch = false;
      if (!mounted) return;
      setState(() {
        _state = _MatchState.error;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _retry() {
    _isCancelled = false;
    setState(() {
      _state = _MatchState.searching;
      _elapsedSeconds = 0;
      _errorMessage = null;
      _statusText = _searchingMessages.first;
    });
    _startElapsedTimer();
    _startRealMatchmaking();
  }

  String _formatElapsed(int seconds) {
    final mm = (seconds ~/ 60).toString().padLeft(2, '0');
    final ss = (seconds % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  Widget _buildAvatar({
    required String name,
    required String avatarUrl,
    required double size,
    Color borderColor = Colors.white,
  }) {
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'P';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFFFFD54F),
        border: Border.all(color: borderColor, width: 3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipOval(
        child: avatarUrl.isNotEmpty
            ? Image.network(
                avatarUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Center(
                  child: Text(
                    initial,
                    style: TextStyle(
                      fontSize: size * 0.4,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF282B78),
                    ),
                  ),
                ),
              )
            : Center(
                child: Text(
                  initial,
                  style: TextStyle(
                    fontSize: size * 0.4,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF282B78),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildPlayerColumn({
    required String name,
    required String avatarUrl,
    required String rank,
    required Color ringColor,
  }) {
    return Expanded(
      child: Column(
        children: [
          _buildAvatar(
            name: name,
            avatarUrl: avatarUrl,
            size: 86,
            borderColor: ringColor,
          ),
          const SizedBox(height: 12),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: RankService.getRankColor(rank),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              rank,
              style: const TextStyle(
                color: Color(0xFF1E1E2C),
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchingView() {
    final roomCode = _matchedRoom?['ma_phong']?.toString();

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 210,
          height: 210,
          child: AnimatedBuilder(
            animation: _pulseController,
            builder: (_, _) {
              final t = _pulseController.value;
              return Stack(
                alignment: Alignment.center,
                children: [
                  for (final offset in [0.0, 0.35, 0.7])
                    Transform.scale(
                      scale: 0.65 + ((t + offset) % 1.0) * 0.9,
                      child: Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: (1 - ((t + offset) % 1.0)) * 0.55,
                            ),
                            width: 2.5,
                          ),
                        ),
                      ),
                    ),
                  _buildAvatar(
                    name: _myName,
                    avatarUrl: _myAvatar,
                    size: 92,
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'ĐANG GHÉP TRẬN',
          style: TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _statusText,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFFDCE0FF),
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (roomCode != null && roomCode.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Mã phòng chờ: #$roomCode',
              style: const TextStyle(
                color: Color(0xFFFFD54F),
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.timer_outlined,
                color: Color(0xFFFFD54F),
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                _formatElapsed(_elapsedSeconds),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 44),
        OutlinedButton.icon(
          onPressed: _cancelMatchmaking,
          icon: const Icon(Icons.close_rounded, color: Colors.white),
          label: const Text(
            'Hủy tìm trận',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: Colors.white.withValues(alpha: 0.5)),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFoundView() {
    final roomCode = _matchedRoom?['ma_phong']?.toString() ?? '';

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: accentOrange,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Text(
            'ĐÃ TÌM THẤY ĐỐI THỦ!',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 12.5,
              letterSpacing: 0.8,
            ),
          ),
        ),
        const SizedBox(height: 30),
        Row(
          children: [
            _buildPlayerColumn(
              name: _myName,
              avatarUrl: _myAvatar,
              rank: _myRank,
              ringColor: const Color(0xFF4ADE80),
            ),
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 12,
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: const Text(
                'VS',
                style: TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            _buildPlayerColumn(
              name: _opponentName,
              avatarUrl: _opponentAvatar,
              rank: _opponentRank,
              ringColor: const Color(0xFFF87171),
            ),
          ],
        ),
        const SizedBox(height: 30),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Text(
            'Phòng thách đấu #$roomCode',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        ),
        const SizedBox(height: 28),
        Text(
          'Vào trận sau',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.8),
            fontSize: 13.5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$_countdown',
          style: const TextStyle(
            color: Color(0xFFFFD54F),
            fontSize: 52,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: _enterMatchDirectly,
          icon: const Icon(Icons.bolt_rounded),
          label: const Text('Vào trận ngay'),
          style: ElevatedButton.styleFrom(
            backgroundColor: accentOrange,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorView() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(
          Icons.error_outline_rounded,
          color: Color(0xFFFFD54F),
          size: 56,
        ),
        const SizedBox(height: 14),
        const Text(
          'Không thể ghép trận',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _errorMessage ?? 'Đã xảy ra lỗi không xác định.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFFDCE0FF), fontSize: 14),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton(
              onPressed: _cancelMatchmaking,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.white54),
                foregroundColor: Colors.white,
              ),
              child: const Text('Quay lại'),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentOrange,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancelMatchmaking();
      },
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: AppTheme.primaryGradient,
          ),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      const SizedBox(height: 12),
                      const AppBrandMark(logoSize: 30, fontSize: 17),
                      Expanded(
                        child: _state == _MatchState.searching
                            ? _buildSearchingView()
                            : _state == _MatchState.found
                                ? _buildFoundView()
                                : _buildErrorView(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
