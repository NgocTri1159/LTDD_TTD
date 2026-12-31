import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:supabase_flutter/supabase_flutter.dart';

class RoomGamePlayer {
  final String uid;
  final String name;

  /// Đội 0 hoặc 1, xếp xen kẽ theo thứ tự trong phòng chờ.
  final int team;

  int score = 0;
  int correct = 0;
  int answered = 0;
  bool finished = false;
  bool left = false;
  DateTime? lastSeen;

  RoomGamePlayer({required this.uid, required this.name, required this.team});

  /// Đã rời trận khi chưa làm xong.
  bool get quit => left && !finished;
}

/// Đồng bộ điểm thật giữa những người chơi trong cùng phòng thi.
class RoomGameSync extends ChangeNotifier {
  static const List<String> teamNames = ['Đội Xanh', 'Đội Đỏ'];

  final String roomId;
  final String myUid;
  final Map<String, RoomGamePlayer> _players = {};
  final DateTime _startedAt = DateTime.now();

  RealtimeChannel? _channel;
  Timer? _heartbeat;
  bool _isReady = false;

  RoomGameSync({
    required this.roomId,
    required this.myUid,
    required List<Map<String, String>> players,
  }) {
    for (var i = 0; i < players.length; i++) {
      final uid = players[i]['uid'] ?? '';
      if (uid.isEmpty) continue;
      _players[uid] = RoomGamePlayer(
        uid: uid,
        name: players[i]['name'] ?? 'Người chơi',
        team: i % 2,
      );
    }
    _players.putIfAbsent(
      myUid,
      () => RoomGamePlayer(uid: myUid, name: 'Bạn', team: 0),
    );
  }

  RoomGamePlayer get me => _players[myUid]!;

  List<RoomGamePlayer> get ranking =>
      _players.values.toList()..sort((a, b) => b.score.compareTo(a.score));

  int teamScore(int team) => _players.values
      .where((p) => p.team == team)
      .fold(0, (sum, p) => sum + p.score);

  bool get allDone => _players.values
      .where((p) => p.uid != myUid)
      .every((p) => p.finished || p.left);

  String outcome({required bool teamMode}) {
    if (!allDone) return 'Đang chờ người khác...';

    final int mine;
    final int best;
    if (teamMode) {
      mine = teamScore(me.team);
      best = teamScore(1 - me.team);
    } else {
      mine = me.score;
      best = _players.values
          .where((p) => p.uid != myUid && !p.quit)
          .fold(-1, (max, p) => p.score > max ? p.score : max);
    }
    if (mine > best) return 'CHIẾN THẮNG!';
    if (mine < best) return 'THẤT BẠI!';
    return 'HÒA NHAU!';
  }

  void start() {
    final channel = Supabase.instance.client.channel('room_game:$roomId');
    _channel = channel;
    channel.onBroadcast(event: 'state', callback: _onState).subscribe((
      status,
      _,
    ) {
      _isReady = status == RealtimeSubscribeStatus.subscribed;
      if (_isReady) _send();
    });

    // Gửi lại định kỳ để người vào chậm vẫn nhận được điểm
    _heartbeat = Timer.periodic(const Duration(seconds: 3), (_) {
      _send();
      _checkTimeouts();
    });
  }

  void update({
    required int score,
    required int correct,
    required int answered,
    required bool finished,
  }) {
    me
      ..score = score
      ..correct = correct
      ..answered = answered
      ..finished = finished;
    notifyListeners();
    _send();
  }

  void _onState(Map<String, dynamic> raw) {
    final data = raw['uid'] == null && raw['payload'] is Map
        ? Map<String, dynamic>.from(raw['payload'] as Map)
        : raw;
    final uid = (data['uid'] ?? '').toString();
    final player = _players[uid];
    if (player == null || uid == myUid) return;

    player
      ..score = (data['score'] as num?)?.toInt() ?? 0
      ..correct = (data['correct'] as num?)?.toInt() ?? 0
      ..answered = (data['answered'] as num?)?.toInt() ?? 0
      ..finished = data['finished'] == true
      ..left = data['left'] == true
      ..lastSeen = DateTime.now();
    notifyListeners();
  }

  void _checkTimeouts() {
    final now = DateTime.now();
    var changed = false;
    for (final p in _players.values) {
      if (p.uid == myUid || p.finished || p.left) continue;
      // Chưa từng thấy thì chờ 30 giây, đang chơi mà im lặng thì 12 giây
      final limit = p.lastSeen == null ? 30 : 12;
      if (now.difference(p.lastSeen ?? _startedAt).inSeconds > limit) {
        p.left = true;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  Future<void> _send({bool left = false}) async {
    if (!_isReady) return;
    await _channel?.sendBroadcastMessage(
      event: 'state',
      payload: {
        'uid': myUid,
        'score': me.score,
        'correct': me.correct,
        'answered': me.answered,
        'finished': me.finished,
        'left': left,
      },
    );
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    final channel = _channel;
    if (channel != null) {
      _send(
        left: !me.finished,
      ).whenComplete(() => Supabase.instance.client.removeChannel(channel));
    }
    super.dispose();
  }
}
