import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationService {
  static final SupabaseClient _supabase = Supabase.instance.client;

  /// Hàm gửi thông báo tổng quát tới một người dùng qua email
  static Future<void> sendNotification({
    required String receiverEmail,
    required String title,
    required String content,
    String type = 'system', // 'rank', 'friend', 'room', 'system'
  }) async {
    final cleanEmail = receiverEmail.trim();
    if (cleanEmail.isEmpty) return;

    try {
      // Tìm nguoi_dung_id tương ứng (nếu có) để lưu đồng bộ
      final userRow = await _supabase
          .from('nguoi_dung')
          .select('id')
          .ilike('email', cleanEmail)
          .maybeSingle();

      await _supabase.from('thong_bao').insert({
        'nguoi_dung_id': userRow?['id'],
        'nguoi_nhan_email': cleanEmail,
        'tieu_de': title,
        'noi_dung': content,
        'loai': type,
        'da_doc': false,
      });
    } on PostgrestException catch (e) {
      debugPrint('SEND NOTIFICATION ERROR (${e.code}): ${e.message}');
      // Nếu cột loai có ràng buộc CHECK không nhận 'message', fallback sang 'friend'
      if (type != 'system' && type != 'friend') {
        try {
          await _supabase.from('thong_bao').insert({
            'nguoi_nhan_email': cleanEmail,
            'tieu_de': title,
            'noi_dung': content,
            'loai': 'friend',
            'da_doc': false,
          });
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('SEND NOTIFICATION ERROR: $e');
    }
  }

  /// Gửi thông báo khi có lời mời kết bạn mới
  static Future<void> sendFriendRequest({
    required String receiverEmail,
    required String senderName,
  }) async {
    await sendNotification(
      receiverEmail: receiverEmail,
      title: 'Lời mời kết bạn mới',
      content: '$senderName muốn kết bạn với bạn trên QuizMaster.',
      type: 'friend',
    );
  }

  /// Gửi thông báo khi đối phương chấp nhận lời mời kết bạn
  static Future<void> sendFriendAccepted({
    required String receiverEmail,
    required String accepterName,
  }) async {
    await sendNotification(
      receiverEmail: receiverEmail,
      title: 'Đã trở thành bạn bè',
      content: '$accepterName đã chấp nhận lời mời kết bạn của bạn.',
      type: 'friend',
    );
  }

  /// Gửi thông báo khi có tin nhắn mới từ bạn bè
  static Future<void> sendNewMessageNotification({
    required String receiverEmail,
    required String senderName,
    required String messagePreview,
  }) async {
    final trimmed = messagePreview.trim();
    final preview = trimmed.length > 80
        ? '${trimmed.substring(0, 80)}...'
        : trimmed;
    await sendNotification(
      receiverEmail: receiverEmail,
      title: 'Tin nhắn mới từ $senderName',
      content: preview,
      type: 'message',
    );
  }

  /// Gửi thông báo cho người dùng khi Admin cập nhật trạng thái báo cáo
  static Future<void> sendReportStatusUpdated({
    required String receiverEmail,
    required String reportTitle,
    required String status,
    String? adminReply,
  }) async {
    String statusText;
    String title;
    switch (status) {
      case 'dang_xu_ly':
        statusText = 'đang được xử lý';
        title = 'Báo cáo đang được xử lý';
        break;
      case 'da_xu_ly':
        statusText = 'đã được xử lý';
        title = 'Báo cáo đã được xử lý';
        break;
      case 'tu_choi':
        statusText = 'đã bị từ chối';
        title = 'Báo cáo đã bị từ chối';
        break;
      case 'cho_xu_ly':
      default:
        statusText = 'đang chờ xử lý';
        title = 'Cập nhật báo cáo';
        break;
    }

    final cleanReply = (adminReply ?? '').trim();
    final content = cleanReply.isNotEmpty
        ? 'Báo cáo "$reportTitle" $statusText. Phản hồi từ Admin: $cleanReply'
        : 'Báo cáo "$reportTitle" của bạn $statusText.';

    await sendNotification(
      receiverEmail: receiverEmail,
      title: title,
      content: content,
      type: 'system',
    );
  }
}
