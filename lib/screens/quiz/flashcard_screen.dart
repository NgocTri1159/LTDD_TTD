import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../models/question_model.dart';
import '../../services/bookmark_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/chat/voice_message_bubble.dart';

class FlashcardScreen extends StatefulWidget {
  final String title;
  final List<QuestionModel> questions;

  const FlashcardScreen({
    super.key,
    required this.title,
    required this.questions,
  });

  @override
  State<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends State<FlashcardScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color greenColor = Color(0xFF16A34A);
  static const Color orangeColor = Color(0xFFF59E0B);

  late List<QuestionModel> _deck;
  int _currentIndex = 0;
  bool _isFlipped = false;
  bool _isFinished = false;

  final Set<String> _masteredIds = {};
  final Set<String> _reviewIds = {};

  @override
  void initState() {
    super.initState();
    _deck = List<QuestionModel>.from(widget.questions);
  }

  void _shuffleDeck() {
    setState(() {
      _deck.shuffle(Random());
      _currentIndex = 0;
      _isFlipped = false;
      _isFinished = false;
      _masteredIds.clear();
      _reviewIds.clear();
    });
  }

  void _markAndNext({required bool mastered}) {
    if (_deck.isEmpty) return;
    final currentQ = _deck[_currentIndex];

    setState(() {
      if (mastered) {
        _masteredIds.add(currentQ.id);
        _reviewIds.remove(currentQ.id);
      } else {
        _reviewIds.add(currentQ.id);
        _masteredIds.remove(currentQ.id);
      }

      if (_currentIndex < _deck.length - 1) {
        _currentIndex++;
        _isFlipped = false;
      } else {
        _isFinished = true;
      }
    });
  }

  void _retryReviewCards() {
    final reviewDeck = _deck.where((q) => _reviewIds.contains(q.id)).toList();
    if (reviewDeck.isEmpty) return;

    setState(() {
      _deck = reviewDeck;
      _currentIndex = 0;
      _isFlipped = false;
      _isFinished = false;
      _masteredIds.clear();
      _reviewIds.clear();
    });
  }

  void _restartAll() {
    setState(() {
      _deck = List<QuestionModel>.from(widget.questions);
      _currentIndex = 0;
      _isFlipped = false;
      _isFinished = false;
      _masteredIds.clear();
      _reviewIds.clear();
    });
  }

  String _getCorrectAnswerText(QuestionModel q) {
    final correct = q.danhSachDapAn.where((a) => a.laDung).toList();
    if (correct.isEmpty) {
      return 'Chưa đánh dấu đáp án đúng cho câu hỏi này.';
    }
    return correct.map((a) => a.noiDung).join('\n• ');
  }

  Widget _buildHeader(double topPadding) {
    final total = _deck.isNotEmpty ? _deck.length : 1;
    final progress = _isFinished
        ? 1.0
        : ((_currentIndex + 1) / total).clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 18),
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
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Row(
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Flashcard',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFFDCE0FF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: _shuffleDeck,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.shuffle_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFFFFD54F),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _isFinished
                        ? 'Đã hoàn thành ${_deck.length} thẻ'
                        : 'Thẻ ${_currentIndex + 1}/${_deck.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Đã thuộc: ${_masteredIds.length}  •  Cần ôn: ${_reviewIds.length}',
                    style: const TextStyle(
                      color: Color(0xFFDCE0FF),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryView(bool isDark) {
    final surface = isDark ? AppTheme.darkSurface : Colors.white;
    final textColor = isDark
        ? AppTheme.darkTextPrimary
        : const Color(0xFF1E1E2C);
    final subColor = isDark
        ? AppTheme.darkTextSecondary
        : const Color(0xFF64748B);
    final borderColor = isDark
        ? AppTheme.darkCardBorder
        : const Color(0xFFE6E9F5);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.celebration_rounded,
                size: 56,
                color: orangeColor,
              ),
              const SizedBox(height: 12),
              Text(
                'Hoàn thành bộ thẻ!',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Bạn đã thuộc ${_masteredIds.length}/${_deck.length} thẻ ghi nhớ.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: subColor),
              ),
              const SizedBox(height: 20),
              if (_reviewIds.isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _retryReviewCards,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orangeColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.replay_rounded),
                    label: Text('Ôn lại ${_reviewIds.length} thẻ chưa thuộc'),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _restartAll,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Học lại từ đầu'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? AppTheme.darkBackground : const Color(0xFFF6F7FC);
    final surface = isDark ? AppTheme.darkSurface : Colors.white;
    final textColor = isDark
        ? AppTheme.darkTextPrimary
        : const Color(0xFF1E1E2C);
    final subColor = isDark
        ? AppTheme.darkTextSecondary
        : const Color(0xFF64748B);
    final borderColor = isDark
        ? AppTheme.darkCardBorder
        : const Color(0xFFE6E9F5);

    if (_deck.isEmpty) {
      return Scaffold(
        backgroundColor: pageBg,
        appBar: AppBar(title: const Text('Flashcard')),
        body: Center(
          child: Text(
            'Chưa có câu hỏi nào để tạo thẻ ghi nhớ.',
            style: TextStyle(color: subColor),
          ),
        ),
      );
    }

    final currentQuestion = _deck[_currentIndex];

    return Scaffold(
      backgroundColor: pageBg,
      body: Column(
        children: [
          _buildHeader(MediaQuery.of(context).padding.top),
          Expanded(
            child: _isFinished
                ? _buildSummaryView(isDark)
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => _isFlipped = !_isFlipped),
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 280),
                                  transitionBuilder: (child, anim) {
                                    final rotate = Tween(
                                      begin: pi / 2,
                                      end: 0.0,
                                    ).animate(anim);
                                    return AnimatedBuilder(
                                      animation: rotate,
                                      child: child,
                                      builder: (_, child) {
                                        return Transform(
                                          alignment: Alignment.center,
                                          transform: Matrix4.identity()
                                            ..setEntry(3, 2, 0.001)
                                            ..rotateY(rotate.value),
                                          child: child,
                                        );
                                      },
                                    );
                                  },
                                  child: Container(
                                    key: ValueKey(
                                      '${currentQuestion.id}_$_isFlipped',
                                    ),
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(24),
                                    decoration: BoxDecoration(
                                      color: _isFlipped
                                          ? (isDark
                                                ? const Color(0xFF1F2B3F)
                                                : const Color(0xFFEEF2FF))
                                          : surface,
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(
                                        color: _isFlipped
                                            ? primaryPurple
                                            : borderColor,
                                        width: _isFlipped ? 1.8 : 1.2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: primaryPurple.withValues(
                                            alpha: isDark ? 0.12 : 0.08,
                                          ),
                                          blurRadius: 18,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: _isFlipped
                                                    ? greenColor.withValues(
                                                        alpha: 0.15,
                                                      )
                                                    : primaryPurple.withValues(
                                                        alpha: 0.12,
                                                      ),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                _isFlipped
                                                    ? 'ĐÁP ÁN & GIẢI THÍCH'
                                                    : 'CÂU HỎI',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: _isFlipped
                                                      ? greenColor
                                                      : primaryPurple,
                                                ),
                                              ),
                                            ),
                                            const Spacer(),
                                            ValueListenableBuilder<
                                              List<QuestionModel>
                                            >(
                                              valueListenable: BookmarkService
                                                  .instance
                                                  .bookmarksNotifier,
                                              builder: (_, _, _) {
                                                final saved = BookmarkService
                                                    .instance
                                                    .isBookmarked(
                                                      currentQuestion.id,
                                                    );
                                                return IconButton(
                                                  tooltip: saved
                                                      ? 'Bỏ lưu câu hỏi'
                                                      : 'Lưu câu hỏi',
                                                  onPressed: () =>
                                                      BookmarkService.instance
                                                          .toggle(
                                                            currentQuestion,
                                                          ),
                                                  icon: Icon(
                                                    saved
                                                        ? Icons.bookmark_rounded
                                                        : Icons
                                                              .bookmark_border_rounded,
                                                    color: saved
                                                        ? orangeColor
                                                        : subColor,
                                                  ),
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                        const Spacer(),
                                        SingleChildScrollView(
                                          child: Column(
                                            children: [
                                              if (!_isFlipped) ...[
                                                Text(
                                                  currentQuestion.noiDung,
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    fontSize: 20,
                                                    fontWeight: FontWeight.w700,
                                                    color: textColor,
                                                    height: 1.45,
                                                  ),
                                                ),
                                                if (currentQuestion
                                                            .amThanhUrl !=
                                                        null &&
                                                    currentQuestion.amThanhUrl!
                                                        .trim()
                                                        .isNotEmpty) ...[
                                                  const SizedBox(height: 18),
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 12,
                                                          vertical: 10,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: isDark
                                                          ? AppTheme
                                                                .darkBackground
                                                          : const Color(
                                                              0xFFEEF2FF,
                                                            ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            12,
                                                          ),
                                                      border: Border.all(
                                                        color: borderColor,
                                                      ),
                                                    ),
                                                    child: VoiceMessageBubble(
                                                      key: ValueKey(
                                                        'fc_audio_${currentQuestion.id}',
                                                      ),
                                                      url: currentQuestion
                                                          .amThanhUrl!
                                                          .trim(),
                                                      durationSeconds: 30,
                                                      isMe: false,
                                                      primaryColor: isDark
                                                          ? AppTheme
                                                                .primaryLight
                                                          : primaryPurple,
                                                      textColor: textColor,
                                                      subColor: subColor,
                                                      label:
                                                          'Nghe âm thanh câu hỏi',
                                                      expand: true,
                                                    ),
                                                  ),
                                                ],
                                              ] else ...[
                                                Text(
                                                  _getCorrectAnswerText(
                                                    currentQuestion,
                                                  ),
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    fontSize: 20,
                                                    fontWeight: FontWeight.w800,
                                                    color: greenColor,
                                                    height: 1.45,
                                                  ),
                                                ),
                                                if (currentQuestion.giaiThich !=
                                                        null &&
                                                    currentQuestion.giaiThich!
                                                        .trim()
                                                        .isNotEmpty) ...[
                                                  const SizedBox(height: 16),
                                                  Container(
                                                    width: double.infinity,
                                                    padding:
                                                        const EdgeInsets.all(
                                                          14,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: surface,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            14,
                                                          ),
                                                      border: Border.all(
                                                        color: borderColor,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      'Giải thích: ${currentQuestion.giaiThich!}',
                                                      style: TextStyle(
                                                        fontSize: 13.5,
                                                        color: subColor,
                                                        height: 1.45,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ],
                                          ),
                                        ),
                                        const Spacer(),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.touch_app_rounded,
                                              size: 16,
                                              color: subColor,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              _isFlipped
                                                  ? 'Chạm để xem lại câu hỏi'
                                                  : 'Chạm vào thẻ để lật xem đáp án',
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: subColor,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        _markAndNext(mastered: false),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: orangeColor,
                                      side: const BorderSide(
                                        color: orangeColor,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: const Icon(Icons.replay_rounded),
                                    label: const Text(
                                      'Cần ôn lại',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () =>
                                        _markAndNext(mastered: true),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: greenColor,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.check_circle_rounded,
                                    ),
                                    label: const Text(
                                      'Đã thuộc',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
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
}
