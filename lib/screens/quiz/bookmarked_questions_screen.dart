import 'package:material_ui/material_ui.dart';

import '../../models/game_mode_model.dart';
import '../../models/question_model.dart';
import '../../services/bookmark_service.dart';
import '../../theme/app_theme.dart';
import 'flashcard_screen.dart';
import 'game_mode_play_screen.dart';

class BookmarkedQuestionsScreen extends StatelessWidget {
  const BookmarkedQuestionsScreen({super.key});

  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color orangeColor = Color(0xFFF59E0B);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? AppTheme.darkBackground : const Color(0xFFF6F7FC);
    final surface = isDark ? AppTheme.darkSurface : Colors.white;
    final borderColor = isDark
        ? AppTheme.darkCardBorder
        : const Color(0xFFE6E9F5);
    final textColor = isDark
        ? AppTheme.darkTextPrimary
        : const Color(0xFF1E1E2C);
    final subColor = isDark
        ? AppTheme.darkTextSecondary
        : const Color(0xFF64748B);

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
              18,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [primaryPurple, darkPurple],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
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
                            'Câu hỏi đã lưu',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Ôn lại các câu khó bằng Flashcard hoặc Luyện tập',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFFDCE0FF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ValueListenableBuilder<List<QuestionModel>>(
              valueListenable: BookmarkService.instance.bookmarksNotifier,
              builder: (context, items, _) {
                if (items.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.bookmark_border_rounded,
                            size: 62,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Chưa có câu hỏi nào được lưu',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Bấm biểu tượng dấu trang khi làm bài hoặc học Flashcard để lưu lại câu hỏi khó.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13.5, color: subColor),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => FlashcardScreen(
                                          title: 'Câu hỏi đã lưu',
                                          questions: items,
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.style_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Học Flashcard'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => GameModePlayScreen(
                                          modeType: GameModeType.luyenTap,
                                          questions: items,
                                          quizTitle: 'Luyện câu hỏi đã lưu',
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 20,
                                  ),
                                  label: const Text('Luyện tập ngay'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, idx) {
                              final q = items[idx];
                              final correct = q.danhSachDapAn
                                  .where((a) => a.laDung)
                                  .map((a) => a.noiDung)
                                  .join(', ');
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            q.noiDung,
                                            style: TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: textColor,
                                            ),
                                          ),
                                          if (correct.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Text(
                                              'Đáp án đúng: $correct',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF16A34A),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Bỏ lưu',
                                      onPressed: () =>
                                          BookmarkService.instance.remove(q.id),
                                      icon: const Icon(
                                        Icons.bookmark_remove_rounded,
                                        color: orangeColor,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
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
      ),
    );
  }
}
