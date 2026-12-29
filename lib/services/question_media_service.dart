import 'dart:core';
import 'dart:core' as core;
import 'package:file_picker/file_picker.dart';

import 'backend_service.dart';

class QuestionMediaService {
  static const core.int maxFileSize = 20 * 1024 * 1024;

  static const core.Map<core.String, core.String> _imageMimeTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
  };

  static const core.Map<core.String, core.String> _audioMimeTypes = {
    'mp3': 'audio/mpeg',
    'wav': 'audio/wav',
    'ogg': 'audio/ogg',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'webm': 'audio/webm',
  };

  static core.Future<core.Map<core.String, dynamic>?>
  pickAndUploadImage() async {
    return _pickAndUpload(
      allowedExtensions: _imageMimeTypes.keys.toList(),
      mimeTypes: _imageMimeTypes,
      fileDescription: 'ảnh',
    );
  }

  static core.Future<core.Map<core.String, dynamic>?>
  pickAndUploadAudio() async {
    return _pickAndUpload(
      allowedExtensions: _audioMimeTypes.keys.toList(),
      mimeTypes: _audioMimeTypes,
      fileDescription: 'âm thanh',
    );
  }

  static core.Future<core.Map<core.String, dynamic>?> _pickAndUpload({
    required core.List<core.String> allowedExtensions,
    required core.Map<core.String, core.String> mimeTypes,
    required core.String fileDescription,
  }) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );

    if (files.isEmpty) {
      return null;
    }

    final file = files.first;
    final rawExt = file.extension?.trim();
    final extension = (rawExt != null && rawExt.isNotEmpty)
        ? rawExt.toLowerCase()
        : (file.name.contains('.')
              ? file.name.split('.').last.toLowerCase()
              : null);

    if (extension == null || !mimeTypes.containsKey(extension)) {
      throw core.Exception('Định dạng $fileDescription không được hỗ trợ');
    }

    final core.int? fileSize = await file.length();

    if (fileSize == null) {
      throw core.Exception('Không thể xác định dung lượng file');
    }

    if (fileSize <= 0) {
      throw core.Exception('File $fileDescription đang trống');
    }

    if (fileSize > maxFileSize) {
      throw core.Exception(
        'File $fileDescription vượt quá dung lượng tối đa 20 MB',
      );
    }

    final bytes = await file.readAsBytes();

    if (bytes.isEmpty) {
      throw core.Exception('Không thể đọc dữ liệu file đã chọn');
    }

    return BackendService.uploadFile(
      bytes: bytes,
      filename: file.name,
      mimeType: mimeTypes[extension]!,
    );
  }
}
