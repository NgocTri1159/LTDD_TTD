import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/quiz_attempt_model.dart';

class QuizAttemptDetailScreen extends StatefulWidget {
  final QuizAttemptModel attempt;

  const QuizAttemptDetailScreen({super.key, required this.attempt});

  @override
  State<QuizAttemptDetailScreen> createState() =>
      _QuizAttemptDetailScreenState();
}

class _QuizAttemptDetailScreenState extends State<QuizAttemptDetailScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color cardLavender = Color(0xFFECEEFF);
  static const Color bgLight = Color(0xFFF6F7FC);
  static const Color darkText = Color(0xFF1E1E2C);
  static const Color mutedText = Color(0xFF6B708D);

  final SupabaseClient _supabase = Supabase.instance.client;

  bool _isLoading = true;
  String? _errorMessage;
  String _filter = 'all'; // all | correct | wrong
  List<_QuestionReviewItem> _items = [];

  @override
  void initState() {
    super.initState();
    _loadAttemptDetails();
  }

  Future<void> _loadAttemptDetails() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final rawDetails = await _supabase
          .from('chi_tiet_lam_bai')
          .select('''
            *,
            cau_hoi:cau_hoi_id (
              *,
              dap_an (*)
            ),
            dap_an_da_chon (*)
          ''')
          .eq('lan_lam_bai_id', widget.attempt.id);

      final rows = (rawDetails as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      rows.sort((a, b) {
        final oa = (a['thu_tu'] as num?)?.toInt() ?? 0;
        final ob = (b['thu_tu'] as num?)?.toInt() ?? 0;
        return oa.compareTo(ob);
      });

      final parsed = <_QuestionReviewItem>[];
      for (int i = 0; i < rows.length; i++) {
        final row = rows[i];
        final questionMap = row['cau_hoi'] is Map
            ? Map<String, dynamic>.from(row['cau_hoi'] as Map)
            : <String, dynamic>{};

        final questionText =
            (questionMap['noi_dung'] ??
                    questionMap['content'] ??
                    row['noi_dung_cau_hoi'] ??
                    'Câu hỏi số ${i + 1}')
                .toString();

        final explanation =
            (questionMap['giai_thich'] ??
                    questionMap['explanation'] ??
                    row['giai_thich'])
                ?.toString();

        final selectedIds = <String>{};
        if (row['dap_an_id'] != null) {
          selectedIds.add(row['dap_an_id'].toString());
        }
        if (row['dap_an_da_chon'] is List) {
          for (final item in (row['dap_an_da_chon'] as List)) {
            if (item is Map && item['dap_an_id'] != null) {
              selectedIds.add(item['dap_an_id'].toString());
            }
          }
        }

        final List rawOptions = [];
        if (questionMap['dap_an'] is List) {
          for (final e in (questionMap['dap_an'] as List)) {
            if (e is Map) {
              rawOptions.add(Map<String, dynamic>.from(e));
            }
          }
        }

        rawOptions.sort((a, b) {
          final oa = (a['thu_tu'] as num?)?.toInt() ?? 0;
          final ob = (b['thu_tu'] as num?)?.toInt() ?? 0;
          return oa.compareTo(ob);
        });

        final options = rawOptions.map((opt) {
          final id = (opt['id'] ?? '').toString();
          return _OptionReviewItem(
            id: id,
            content: (opt['noi_dung'] ?? opt['content'] ?? '').toString(),
            isCorrect:
                opt['la_dung'] == true ||
                opt['la_dap_an_dung'] == true ||
                opt['dung'] == true ||
                opt['is_correct'] == true,
            isSelected: selectedIds.contains(id),
          );
        }).toList();

        final dynamic rawRowCorrect =
            row['la_dung'] ?? row['la_cau_dung'] ?? row['dung'];
        bool isCorrect = rawRowCorrect == true;
        if (rawRowCorrect == null && options.isNotEmpty) {
          final correctIds = options
              .where((o) => o.isCorrect)
              .map((o) => o.id)
              .toSet();
          isCorrect =
              selectedIds.isNotEmpty &&
              selectedIds.length == correctIds.length &&
              selectedIds.containsAll(correctIds);
        }

        parsed.add(
          _QuestionReviewItem(
            index: i + 1,
            questionText: questionText,
            explanation: explanation,
            isCorrect: isCorrect,
            isSkipped: selectedIds.isEmpty,
            options: options,
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        _items = parsed;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Không thể tải chi tiết từng câu hỏi: ${e.toString().replaceFirst('Exception: ', '')}';
        _isLoading = false;
      });
    }
  }

  List<_QuestionReviewItem> get _filteredItems {
    if (_filter == 'correct') {
      return _items.where((e) => e.isCorrect).toList();
    }
    if (_filter == 'wrong') {
      return _items.where((e) => !e.isCorrect).toList();
    }
    return _items;
  }

  String _formatScore(double score) {
    return score == score.roundToDouble()
        ? score.toInt().toString()
        : score.toStringAsFixed(1);
  }

  Widget _buildMetric(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: mutedText,
          ),
        ),
      ],
    );
  }

  Widget _buildQuestionCard(_QuestionReviewItem item) {
    final statusColor = item.isCorrect
        ? const Color(0xFF16A34A)
        : const Color(0xFFDC2626);
    final statusBg = item.isCorrect
        ? const Color(0xFFDCFCE7)
        : const Color(0xFFFEE2E2);
    final statusLabel = item.isCorrect
        ? 'Đúng'
        : (item.isSkipped ? 'Bỏ qua' : 'Sai');

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: item.isCorrect
              ? const Color(0xFFBBF7D0)
              : const Color(0xFFFECACA),
        ),
        boxShadow: [
          BoxShadow(
            color: primaryPurple.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: cardLavender,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Câu ${item.index}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: primaryPurple,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.isCorrect
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      size: 14,
                      color: statusColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            item.questionText,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: darkText,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          ...List.generate(item.options.length, (idx) {
            final opt = item.options[idx];
            final letter = String.fromCharCode(65 + idx);

            Color borderColor = const Color(0xFFE6E8F8);
            Color bgColor = bgLight;
            Color badgeColor = const Color(0xFFDCDFF2);
            Color badgeTextColor = darkText;
            IconData? trailingIcon;
            Color? trailingColor;

            if (opt.isCorrect) {
              borderColor = const Color(0xFF22C55E);
              bgColor = const Color(0xFFECFDF5);
              badgeColor = const Color(0xFF16A34A);
              badgeTextColor = Colors.white;
              trailingIcon = Icons.check_circle_rounded;
              trailingColor = const Color(0xFF16A34A);
            } else if (opt.isSelected && !opt.isCorrect) {
              borderColor = const Color(0xFFEF4444);
              bgColor = const Color(0xFFFEF2F2);
              badgeColor = const Color(0xFFDC2626);
              badgeTextColor = Colors.white;
              trailingIcon = Icons.cancel_rounded;
              trailingColor = const Color(0xFFDC2626);
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor, width: 1.2),
              ),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: badgeColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      letter,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: badgeTextColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      opt.content,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: darkText,
                      ),
                    ),
                  ),
                  if (opt.isSelected) ...[
                    const SizedBox(width: 6),
                    Text(
                      'Bạn chọn',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: trailingColor ?? primaryPurple,
                      ),
                    ),
                  ],
                  if (trailingIcon != null) ...[
                    const SizedBox(width: 6),
                    Icon(trailingIcon, size: 18, color: trailingColor),
                  ],
                ],
              ),
            );
          }),
          if (item.explanation != null &&
              item.explanation!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 18,
                    color: Color(0xFFD97706),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Giải thích: ${item.explanation!.trim()}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF92400E),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final attempt = widget.attempt;
    final wrongCount = attempt.soCauSai > 0
        ? attempt.soCauSai
        : (attempt.tongSoCau - attempt.soCauDung).clamp(0, attempt.tongSoCau);
    final filtered = _filteredItems;

    return Scaffold(
      backgroundColor: bgLight,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(16, topPadding + 12, 16, 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [primaryPurple, darkPurple],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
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
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Chi tiết kết quả bài làm',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            attempt.tenDeThi ?? 'Bài kiểm tra trắc nghiệm',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Colors.white70,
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
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE6E8F8)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildMetric(
                        'Tổng điểm',
                        '${_formatScore(attempt.tongDiem)} đ',
                        primaryPurple,
                      ),
                      _buildMetric(
                        'Câu đúng',
                        '${attempt.soCauDung}/${attempt.tongSoCau}',
                        const Color(0xFF16A34A),
                      ),
                      _buildMetric(
                        'Câu sai',
                        '$wrongCount',
                        const Color(0xFFDC2626),
                      ),
                      _buildMetric(
                        'Thời gian',
                        attempt.thoiGianLamBaiGiay > 0
                            ? attempt.formattedTimeSpent
                            : '--:--',
                        const Color(0xFFD97706),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_items.isNotEmpty)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Row(
                    children: [
                      Wrap(
                        spacing: 8,
                        children:
                            [
                              {
                                'key': 'all',
                                'label': 'Tất cả (${_items.length})',
                              },
                              {
                                'key': 'correct',
                                'label':
                                    'Đúng (${_items.where((e) => e.isCorrect).length})',
                              },
                              {
                                'key': 'wrong',
                                'label':
                                    'Sai (${_items.where((e) => !e.isCorrect).length})',
                              },
                            ].map((tab) {
                              final key = tab['key']!;
                              final selected = _filter == key;
                              return InkWell(
                                onTap: () => setState(() => _filter = key),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? primaryPurple
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: selected
                                          ? primaryPurple
                                          : const Color(0xFFDCDFF2),
                                    ),
                                  ),
                                  child: Text(
                                    tab['label']!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: selected ? Colors.white : darkText,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: primaryPurple),
                  )
                : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: darkText),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryPurple,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: _loadAttemptDetails,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  )
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: filtered.isEmpty
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                  'Chưa có dữ liệu chi tiết từng câu hỏi cho lượt làm bài này.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: mutedText,
                                  ),
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                              itemCount: filtered.length,
                              itemBuilder: (_, idx) =>
                                  _buildQuestionCard(filtered[idx]),
                            ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _QuestionReviewItem {
  final int index;
  final String questionText;
  final String? explanation;
  final bool isCorrect;
  final bool isSkipped;
  final List<_OptionReviewItem> options;

  const _QuestionReviewItem({
    required this.index,
    required this.questionText,
    this.explanation,
    required this.isCorrect,
    required this.isSkipped,
    required this.options,
  });
}

class _OptionReviewItem {
  final String id;
  final String content;
  final bool isCorrect;
  final bool isSelected;

  const _OptionReviewItem({
    required this.id,
    required this.content,
    required this.isCorrect,
    required this.isSelected,
  });
}
