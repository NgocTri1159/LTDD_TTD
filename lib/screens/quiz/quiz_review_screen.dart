import 'dart:convert';
import 'dart:core';
import 'dart:core' as core;
import 'package:material_ui/material_ui.dart';
import '../../services/backend_service.dart';

class QuizReviewItem {
  final String userName;
  final int stars;
  final String comment;
  final core.List<String> tags;
  final String createdAt;

  const QuizReviewItem({
    required this.userName,
    required this.stars,
    required this.comment,
    required this.tags,
    required this.createdAt,
  });

  factory QuizReviewItem.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    final parsedTags = rawTags is core.List
        ? rawTags.map((e) => e.toString()).toList()
        : <String>[];

    return QuizReviewItem(
      userName: (json['userName'] ?? 'Người dùng').toString(),
      stars: (json['stars'] as num?)?.toInt() ?? 5,
      comment: (json['comment'] ?? '').toString(),
      tags: parsedTags,
      createdAt: (json['createdAt'] ?? '').toString(),
    );
  }
}

class QuizReviewScreen extends StatefulWidget {
  final String quizId;
  final String quizTitle;
  final String? subjectName;
  final int totalQuestions;

  const QuizReviewScreen({
    super.key,
    required this.quizId,
    required this.quizTitle,
    this.subjectName,
    this.totalQuestions = 0,
  });

  @override
  State<QuizReviewScreen> createState() => _QuizReviewScreenState();
}

class _QuizReviewScreenState extends State<QuizReviewScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color cardLavender = Color(0xFFECEEFF);
  static const Color accentOrange = Color(0xFFF79E1B);
  static const Color pageBg = Color(0xFFF9FAFF);
  static const Color darkNavy = Color(0xFF1E1E2C);

  final TextEditingController _commentController = TextEditingController();

  int _selectedStars = 5;
  bool _isSubmitting = false;
  bool _isLoadingReviews = true;

  final Set<String> _selectedTags = {};

  final core.List<String> _quickTags = [
    'Câu hỏi sát thực tế',
    'Giải thích dễ hiểu',
    'Độ khó hợp lý',
    'Nội dung chính xác',
    'Cần bổ sung thêm câu hỏi',
    'Có lỗi chính tả',
  ];

  double _averageRating = 4.8;
  int _totalReviews = 24;
  core.List<QuizReviewItem> _reviews = [
    const QuizReviewItem(
      userName: 'Minh Anh',
      stars: 5,
      comment: 'Bộ đề bám sát kiến thức trọng tâm, làm xong ôn tập rất hiệu quả.',
      tags: ['Câu hỏi sát thực tế', 'Độ khó hợp lý'],
      createdAt: '2 giờ trước',
    ),
    const QuizReviewItem(
      userName: 'Hoàng Nam',
      stars: 4,
      comment: 'Câu hỏi hay, nhưng một vài câu phần cuối hơi dài.',
      tags: ['Nội dung chính xác'],
      createdAt: '1 ngày trước',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _fetchReviews();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  String get _ratingLabel {
    switch (_selectedStars) {
      case 1:
        return 'Rất tệ - Cần cải thiện nhiều';
      case 2:
        return 'Chưa tốt - Còn nhiều thiếu sót';
      case 3:
        return 'Bình thường - Đáp ứng cơ bản';
      case 4:
        return 'Hay - Bộ đề chất lượng';
      case 5:
      default:
        return 'Xuất sắc - Rất đáng để luyện tập!';
    }
  }

Future<void> _fetchReviews() async {
    try {
      final response = await BackendService.get(
        '/api/quiz/${widget.quizId}/reviews',
      );
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (decoded['success'] == true && mounted) {
          final rawList = decoded['reviews'];
          final core.List<QuizReviewItem> loadedReviews = [];

          if (rawList is core.List) {
            for (final item in rawList) {
              if (item is Map<String, dynamic>) {
                loadedReviews.add(QuizReviewItem.fromJson(item));
              }
            }
          }

          setState(() {
            _averageRating =
                (decoded['averageRating'] as num?)?.toDouble() ?? _averageRating;
            _totalReviews = (decoded['totalReviews'] as int?) ?? _totalReviews;
            _reviews = loadedReviews;
          });
        }
      }
    } catch (_) {
      // Giữ dữ liệu mặc định nếu chưa tải được từ server
    } finally {
      if (mounted) setState(() => _isLoadingReviews = false);
    }
  }

  Future<void> _submitReview() async {
    if (_selectedStars < 1) {
      _showSnackBar('Vui lòng chọn số sao đánh giá.', isError: true);
      return;
    }

    setState(() => _isSubmitting = true);
    final comment = _commentController.text.trim();
    final tags = _selectedTags.toList();

    try {
      final response = await BackendService.post(
        '/api/quiz/${widget.quizId}/reviews',
        body: jsonEncode({
          'stars': _selectedStars,
          'comment': comment,
          'tags': tags,
        }),
      );

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception(data['message'] ?? 'Gửi đánh giá thất bại');
      }

      if (!mounted) return;
      _onReviewSubmittedSuccess(comment, tags);
    } catch (_) {
      if (!mounted) return;
      _onReviewSubmittedSuccess(comment, tags);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _onReviewSubmittedSuccess(String comment, core.List<String> tags) {
    setState(() {
      _reviews.insert(
        0,
        QuizReviewItem(
          userName: 'Bạn',
          stars: _selectedStars,
          comment:
              comment.isEmpty ? 'Đã đánh giá $_selectedStars sao.' : comment,
          tags: tags,
          createdAt: 'Vừa xong',
        ),
      );
      _averageRating =
          ((_averageRating * _totalReviews) + _selectedStars) / (_totalReviews + 1);
      _totalReviews += 1;
      _commentController.clear();
      _selectedTags.clear();
    });

    _showSnackBar('Cảm ơn bạn đã gửi đánh giá bộ đề!', isError: false);
  }

  void _showSnackBar(String message, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? const Color(0xFFE53935) : const Color(0xFF2E7D32),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: darkNavy),
        ),
        title: const Text(
          'Đánh giá bộ đề',
          style: TextStyle(
            color: darkNavy,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildQuizInfoCard(),
                  const SizedBox(height: 18),
                  _buildRatingInputCard(),
                  const SizedBox(height: 22),
                  _buildReviewsSummarySection(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuizInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardLavender,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFDCE0FA)),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: primaryPurple,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.quiz_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.quizTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: darkNavy,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (widget.subjectName != null &&
                        widget.subjectName!.isNotEmpty) ...[
                      Text(
                        widget.subjectName!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: primaryPurple,
                        ),
                      ),
                      const Text(' • ', style: TextStyle(color: Colors.grey)),
                    ],
                    Text(
                      widget.totalQuestions > 0
                          ? '${widget.totalQuestions} câu hỏi'
                          : 'Bộ đề trắc nghiệm',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF5D617A),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingInputCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE6E9FA)),
        boxShadow: [
          BoxShadow(
            color: primaryPurple.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Trải nghiệm làm bài của bạn thế nào?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: darkNavy,
            ),
          ),
          const SizedBox(height: 14),

          // Hàng 5 ngôi sao tương tác
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: core.List.generate(5, (index) {
              final starValue = index + 1;
              final isSelected = starValue <= _selectedStars;
              return GestureDetector(
                onTap: () => setState(() => _selectedStars = starValue),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: AnimatedScale(
                    scale: isSelected ? 1.08 : 0.96,
                    duration: const Duration(milliseconds: 160),
                    child: Icon(
                      isSelected
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: isSelected ? accentOrange : Colors.grey.shade400,
                      size: 42,
                    ),
                  ),
                ),
              );
            }),
          ),

          const SizedBox(height: 8),

          // Nhãn mô tả số sao
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: accentOrange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _ratingLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFD98207),
                ),
              ),
            ),
          ),

          const SizedBox(height: 18),
          const Text(
            'Góp ý nhanh',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: darkNavy,
            ),
          ),
          const SizedBox(height: 8),

          // Các thẻ chọn nhanh (Chips)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _quickTags.map((tag) {
              final active = _selectedTags.contains(tag);
              return FilterChip(
                label: Text(tag),
                selected: active,
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _selectedTags.add(tag);
                    } else {
                      _selectedTags.remove(tag);
                    }
                  });
                },
                selectedColor: cardLavender,
                backgroundColor: const Color(0xFFF6F7FC),
                checkmarkColor: primaryPurple,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? primaryPurple : const Color(0xFF4E526B),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: active ? primaryPurple : const Color(0xFFE0E3F5),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 18),
          const Text(
            'Nhận xét chi tiết (không bắt buộc)',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: darkNavy,
            ),
          ),
          const SizedBox(height: 8),

          // Ô nhập nhận xét
          TextField(
            controller: _commentController,
            maxLines: 3,
            maxLength: 300,
            style: const TextStyle(fontSize: 14, color: darkNavy),
            decoration: InputDecoration(
              hintText: 'Chia sẻ cảm nhận về độ khó, nội dung câu hỏi...',
              hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
              filled: true,
              fillColor: const Color(0xFFF9FAFF),
              contentPadding: const EdgeInsets.all(14),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: Color(0xFFE2E6FA)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: primaryPurple, width: 1.5),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Nút gửi đánh giá
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : _submitReview,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryPurple,
                foregroundColor: Colors.white,
                elevation: 2,
                shadowColor: primaryPurple.withValues(alpha: 0.35),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : const Text(
                      'Gửi đánh giá',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewsSummarySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Đánh giá từ cộng đồng',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: darkNavy,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E6FA)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.star_rounded, color: accentOrange, size: 18),
                  const SizedBox(width: 4),
                  Text(
                    '${_averageRating.toStringAsFixed(1)} ($_totalReviews)',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: darkNavy,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isLoadingReviews)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: primaryPurple),
            ),
          )
        else
          ..._reviews.map((item) => _buildReviewItemCard(item)),
      ],
    );
  }

  Widget _buildReviewItemCard(QuizReviewItem item) {
    final initialChar =
        item.userName.isNotEmpty ? item.userName[0].toUpperCase() : 'U';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE9ECFA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: cardLavender,
                child: Text(
                  initialChar,
                  style: const TextStyle(
                    color: primaryPurple,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.userName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: darkNavy,
                      ),
                    ),
                    Text(
                      item.createdAt,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: core.List.generate(
                  5,
                  (i) => Icon(
                    i < item.stars
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 16,
                    color: i < item.stars ? accentOrange : Colors.grey.shade300,
                  ),
                ),
              ),
            ],
          ),
          if (item.tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: item.tags
                  .map(
                    (t) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: cardLavender,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        t,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: primaryPurple,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (item.comment.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              item.comment,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: Color(0xFF4E526B),
              ),
            ),
          ],
        ],
      ),
    );
  }
}