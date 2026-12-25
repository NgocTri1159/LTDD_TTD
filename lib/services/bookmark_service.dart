import 'package:flutter/foundation.dart';
import '../models/question_model.dart';

/// Service quản lý câu hỏi đã lưu (Bookmark) để ôn tập nhanh.
/// Sử dụng ValueNotifier để mọi màn hình tự động cập nhật ngay khi lưu/bỏ lưu.
class BookmarkService {
  BookmarkService._();

  static final BookmarkService instance = BookmarkService._();

  final ValueNotifier<List<QuestionModel>> bookmarksNotifier =
      ValueNotifier<List<QuestionModel>>([]);

  List<QuestionModel> get items => List.unmodifiable(bookmarksNotifier.value);

  int get count => bookmarksNotifier.value.length;

  bool isBookmarked(String questionId) {
    return bookmarksNotifier.value.any((q) => q.id == questionId);
  }

  void toggle(QuestionModel question) {
    final current = List<QuestionModel>.from(bookmarksNotifier.value);
    final idx = current.indexWhere((q) => q.id == question.id);
    if (idx >= 0) {
      current.removeAt(idx);
    } else {
      current.insert(0, question);
    }
    bookmarksNotifier.value = current;
  }

  void remove(String questionId) {
    final current = List<QuestionModel>.from(bookmarksNotifier.value);
    current.removeWhere((q) => q.id == questionId);
    bookmarksNotifier.value = current;
  }

  void clear() {
    bookmarksNotifier.value = [];
  }
}
