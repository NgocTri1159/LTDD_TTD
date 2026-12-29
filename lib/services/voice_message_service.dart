import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class ParsedVoiceMessage {
  final int durationSeconds;
  final String url;

  const ParsedVoiceMessage({
    required this.durationSeconds,
    required this.url,
  });
}

/// Service xử lý upload & định dạng tin nhắn thoại (Voice Message).
/// Lưu trực tiếp trên bucket Supabase Storage `chat-voice`
/// và mã hóa vào cột `noi_dung` theo định dạng `__voice__:<giây>|<url>`
/// để tương thích ngay với bảng `tin_nhan_ban_be` hiện có.
class VoiceMessageService {
  static const String bucketName = 'chat-voice';
  static const String prefix = '__voice__:';
  static final Random _random = Random();

  static SupabaseClient get _supabase => Supabase.instance.client;

  static String encode({
    required String url,
    required int durationSeconds,
  }) {
    final safeDuration = durationSeconds < 1 ? 1 : durationSeconds;
    return '$prefix$safeDuration|$url';
  }

  static ParsedVoiceMessage? parse(dynamic rawContent) {
    if (rawContent == null) return null;
    final text = rawContent.toString().trim();
    if (!text.startsWith(prefix)) return null;

    final body = text.substring(prefix.length);
    final sepIndex = body.indexOf('|');
    if (sepIndex <= 0 || sepIndex >= body.length - 1) return null;

    final duration = int.tryParse(body.substring(0, sepIndex)) ?? 1;
    final url = body.substring(sepIndex + 1).trim();
    if (url.isEmpty) return null;

    return ParsedVoiceMessage(durationSeconds: duration, url: url);
  }

  static String formatDuration(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final mm = safe ~/ 60;
    final ss = (safe % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  static Future<String> uploadVoiceBytes({
    required Uint8List bytes,
    required String extension,
    required String mimeType,
  }) async {
    if (bytes.isEmpty) {
      throw Exception('Dữ liệu ghi âm bị trống.');
    }

    final unique =
        '${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(999999)}';
    final filePath = 'voices/$unique.$extension';

    await _supabase.storage.from(bucketName).uploadBinary(
          filePath,
          bytes,
          fileOptions: FileOptions(
            contentType: mimeType,
            cacheControl: '3600',
            upsert: false,
          ),
        );

    return _supabase.storage.from(bucketName).getPublicUrl(filePath);
  }
}
