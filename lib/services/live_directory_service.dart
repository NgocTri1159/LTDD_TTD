import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Kênh danh bạ phòng Live, dùng chung cho màn hình danh sách và màn hình phòng.
/// Chỉ tạo một RealtimeChannel duy nhất trong suốt vòng đời ứng dụng.
class LiveDirectoryService {
  LiveDirectoryService._();
  static final LiveDirectoryService instance = LiveDirectoryService._();

  static const String _channelName = 'live_rooms_directory';

  RealtimeChannel? _channel;
  bool _isReady = false;

  final _pings = StreamController<Map<String, dynamic>>.broadcast();
  final _leaves = StreamController<Map<String, dynamic>>.broadcast();
  final _discovers = StreamController<void>.broadcast();
  final _ready = StreamController<void>.broadcast();

  Stream<Map<String, dynamic>> get pings => _pings.stream;
  Stream<Map<String, dynamic>> get leaves => _leaves.stream;
  Stream<void> get discovers => _discovers.stream;
  Stream<void> get ready => _ready.stream;
  bool get isReady => _isReady;

  void connect() {
    if (_channel != null) return;

    final channel = Supabase.instance.client.channel(
      _channelName,
      opts: const RealtimeChannelConfig(self: true),
    );
    _channel = channel;

    channel
        .onBroadcast(
          event: 'room_ping',
          callback: (raw) => _pings.add(_unwrap(raw)),
        )
        .onBroadcast(
          event: 'room_leave',
          callback: (raw) => _leaves.add(_unwrap(raw)),
        )
        .onBroadcast(
          event: 'room_discover',
          callback: (_) => _discovers.add(null),
        )
        .subscribe((status, _) {
      _isReady = status == RealtimeSubscribeStatus.subscribed;
      if (_isReady) _ready.add(null);
    });
  }

  void sendPing(Map<String, dynamic> data) => _send('room_ping', data);

  void sendLeave(String peerId) => _send('room_leave', {'peerId': peerId});

  void discover() => _send(
        'room_discover',
        {'ts': DateTime.now().millisecondsSinceEpoch},
      );

  void _send(String event, Map<String, dynamic> data) {
    if (!_isReady) return;
    _channel?.sendBroadcastMessage(event: event, payload: data);
  }

  Map<String, dynamic> _unwrap(Map<String, dynamic> raw) {
    final inner = raw['payload'];
    return inner is Map ? Map<String, dynamic>.from(inner) : raw;
  }
}
