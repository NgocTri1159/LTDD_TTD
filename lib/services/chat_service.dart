import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service quản lý chat realtime:
/// 1. Chat 1-1 với bạn bè (`tin_nhan_ban_be`)
/// 2. Chat trong phòng chờ & trong trận (`tin_nhan_phong`)
class ChatService {
  static SupabaseClient get _supabase => Supabase.instance.client;

  static const String friendMessagesTable = 'tin_nhan_ban_be';
  static const String roomMessagesTable = 'tin_nhan_phong';

  // ===========================================================================
  // 1. CHAT BẠN BÈ (1-1)
  // ===========================================================================

  static Future<List<Map<String, dynamic>>> getFriendMessages({
    required String myEmail,
    required String friendEmail,
    int limit = 100,
  }) async {
    final me = myEmail.trim().toLowerCase();
    final friend = friendEmail.trim().toLowerCase();
    if (me.isEmpty || friend.isEmpty) return [];

    // Lọc đúng cặp người chat ngay trên database (email được lưu chữ thường),
    // lấy các tin mới nhất rồi đảo lại theo thứ tự thời gian.
    final res = await _supabase
        .from(friendMessagesTable)
        .select()
        .inFilter('nguoi_gui_email', [me, friend])
        .inFilter('nguoi_nhan_email', [me, friend])
        .order('ngay_tao', ascending: false)
        .limit(limit);

    final all = List<Map<String, dynamic>>.from(res as List);
    final filtered = all.reversed.where((m) {
      final sender = (m['nguoi_gui_email'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      final receiver = (m['nguoi_nhan_email'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      return (sender == me && receiver == friend) ||
          (sender == friend && receiver == me);
    }).toList();

    return filtered;
  }

  static Future<Map<String, dynamic>> sendFriendMessage({
    required String senderEmail,
    required String receiverEmail,
    required String content,
  }) async {
    final text = content.trim();
    if (text.isEmpty) {
      throw Exception('Nội dung tin nhắn không được để trống.');
    }

    final payload = {
      'nguoi_gui_email': senderEmail.trim().toLowerCase(),
      'nguoi_nhan_email': receiverEmail.trim().toLowerCase(),
      'noi_dung': text,
      'da_doc': false,
    };

    final inserted = await _supabase
        .from(friendMessagesTable)
        .insert(payload)
        .select()
        .single();

    return Map<String, dynamic>.from(inserted);
  }

  static Future<void> markFriendMessagesAsRead({
    required String myEmail,
    required String friendEmail,
  }) async {
    try {
      await _supabase
          .from(friendMessagesTable)
          .update({'da_doc': true})
          .ilike('nguoi_gui_email', friendEmail.trim().toLowerCase())
          .ilike('nguoi_nhan_email', myEmail.trim().toLowerCase())
          .eq('da_doc', false);
    } catch (_) {
      // Bỏ qua lỗi phụ khi đánh dấu đã đọc
    }
  }

  /// Lấy số lượng tin nhắn chưa đọc nhóm theo email người gửi
  static Future<Map<String, int>> getUnreadCountsByFriend(
    String myEmail,
  ) async {
    final me = myEmail.trim().toLowerCase();
    if (me.isEmpty) return {};

    try {
      final res = await _supabase
          .from(friendMessagesTable)
          .select('nguoi_gui_email')
          .ilike('nguoi_nhan_email', me)
          .eq('da_doc', false);

      final counts = <String, int>{};
      for (final raw in (res as List)) {
        if (raw is Map) {
          final sender = (raw['nguoi_gui_email'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
          if (sender.isNotEmpty) {
            counts[sender] = (counts[sender] ?? 0) + 1;
          }
        }
      }
      return counts;
    } catch (_) {
      return {};
    }
  }

  /// Lắng nghe mọi thay đổi tin nhắn gửi đến mình để cập nhật badge realtime.
  /// Mỗi màn hình truyền `listenerId` riêng để không bị ghi đè kênh Realtime.
  static RealtimeChannel subscribeInboxMessages({
    required String myEmail,
    required void Function() onChanged,
    String listenerId = 'default',
  }) {
    final me = myEmail.trim().toLowerCase();
    return _supabase
        .channel('chat_inbox_${listenerId}_${me.hashCode}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: friendMessagesTable,
          callback: (payload) {
            final record = payload.newRecord;
            if (record.isEmpty) {
              onChanged();
              return;
            }
            final receiver = (record['nguoi_nhan_email'] ?? '')
                .toString()
                .trim()
                .toLowerCase();
            final sender = (record['nguoi_gui_email'] ?? '')
                .toString()
                .trim()
                .toLowerCase();
            if (receiver.isEmpty && sender.isEmpty) {
              onChanged();
              return;
            }
            if (receiver == me || sender == me) {
              onChanged();
            }
          },
        )
        .subscribe();
  }

  static RealtimeChannel subscribeFriendMessages({
    required String myEmail,
    required String friendEmail,
    required void Function(Map<String, dynamic> message) onNewMessage,
  }) {
    final me = myEmail.trim().toLowerCase();
    final friend = friendEmail.trim().toLowerCase();
    final sortedPair = [me, friend]..sort();
    final channelKey =
        'chat_friend_${sortedPair[0].hashCode}_${sortedPair[1].hashCode}';

    return _supabase
        .channel(channelKey)
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: friendMessagesTable,
          callback: (payload) {
            final record = Map<String, dynamic>.from(payload.newRecord);
            final sender = (record['nguoi_gui_email'] ?? '')
                .toString()
                .trim()
                .toLowerCase();
            final receiver = (record['nguoi_nhan_email'] ?? '')
                .toString()
                .trim()
                .toLowerCase();

            final matchesPair =
                (sender == me && receiver == friend) ||
                (sender == friend && receiver == me);
            if (matchesPair) {
              onNewMessage(record);
            }
          },
        )
        .subscribe();
  }

  // ===========================================================================
  // 2. CHAT PHÒNG THI / TRONG TRẬN
  // ===========================================================================

  static Future<List<Map<String, dynamic>>> getRoomMessages({
    required String roomId,
    int limit = 100,
  }) async {
    final rid = roomId.trim();
    if (rid.isEmpty) return [];

    final res = await _supabase
        .from(roomMessagesTable)
        .select()
        .eq('phong_id', rid)
        .order('ngay_tao', ascending: false)
        .limit(limit);

    return List<Map<String, dynamic>>.from(res as List).reversed.toList();
  }

  static Future<Map<String, dynamic>> sendRoomMessage({
    required String roomId,
    required String content,
    String type = 'text',
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('Bạn chưa đăng nhập.');
    }

    final text = content.trim();
    if (text.isEmpty) {
      throw Exception('Nội dung tin nhắn không được để trống.');
    }

    final fallbackName =
        (user.displayName != null && user.displayName!.trim().isNotEmpty)
        ? user.displayName!.trim()
        : ((user.email ?? 'Player').split('@').first);

    final payload = {
      'phong_id': roomId.trim(),
      'nguoi_gui_id': user.uid,
      'nguoi_gui_ten': fallbackName,
      'nguoi_gui_avatar': (user.photoURL ?? '').trim(),
      'noi_dung': text,
      'loai': type,
    };

    final inserted = await _supabase
        .from(roomMessagesTable)
        .insert(payload)
        .select()
        .single();

    return Map<String, dynamic>.from(inserted);
  }

  static RealtimeChannel subscribeRoomMessages({
    required String roomId,
    required void Function(Map<String, dynamic> message) onNewMessage,
  }) {
    final rid = roomId.trim();
    return _supabase
        .channel('chat_room_$rid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: roomMessagesTable,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'phong_id',
            value: rid,
          ),
          callback: (payload) {
            onNewMessage(Map<String, dynamic>.from(payload.newRecord));
          },
        )
        .subscribe();
  }

  static void unsubscribe(RealtimeChannel? channel) {
    if (channel != null) {
      _supabase.removeChannel(channel);
    }
  }
}
