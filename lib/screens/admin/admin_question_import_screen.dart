import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/subject_model.dart';
import '../../services/admin_service.dart';

class AdminQuestionImportScreen extends StatefulWidget {
  const AdminQuestionImportScreen({super.key});

  @override
  State<AdminQuestionImportScreen> createState() =>
      _AdminQuestionImportScreenState();
}

class _AdminQuestionImportScreenState extends State<AdminQuestionImportScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color darkPurple = Color(0xFF3E44C6);
  static const Color bgLight = Color(0xFFF4F6FC);
  static const Color darkText = Color(0xFF1E1E2C);

  static const String _sampleJson = '''[
  {
    "noi_dung": "Flutter sử dụng ngôn ngữ lập trình nào?",
    "muc_do": "de",
    "giai_thich": "Flutter sử dụng ngôn ngữ Dart do Google phát triển.",
    "dap_an": [
      { "noi_dung": "Dart", "la_dung": true },
      { "noi_dung": "Java", "la_dung": false },
      { "noi_dung": "Swift", "la_dung": false },
      { "noi_dung": "Python", "la_dung": false }
    ]
  },
  {
    "noi_dung": "Widget nào dùng để tạo bố cục theo chiều dọc?",
    "muc_do": "trung_binh",
    "giai_thich": "Column sắp xếp các widget con theo trục dọc.",
    "dap_an": [
      { "noi_dung": "Row", "la_dung": false },
      { "noi_dung": "Column", "la_dung": true },
      { "noi_dung": "Stack", "la_dung": false },
      { "noi_dung": "Wrap", "la_dung": false }
    ]
  }
]''';

  final SupabaseClient _supabase = Supabase.instance.client;
  final TextEditingController _jsonController = TextEditingController();

  List<SubjectModel> _subjects = [];
  String? _selectedSubjectId;
  bool _isLoadingSubjects = true;
  bool _isImporting = false;

  List<Map<String, dynamic>> _parsedQuestions = [];
  String? _parseError;

  @override
  void initState() {
    super.initState();
    _loadSubjects();
  }

  @override
  void dispose() {
    _jsonController.dispose();
    super.dispose();
  }

  Future<void> _loadSubjects() async {
    try {
      final list = await AdminService.getAllSubjectsAdmin();
      if (!mounted) return;
      setState(() {
        _subjects = list;
        if (list.isNotEmpty) {
          _selectedSubjectId = list.first.id;
        }
        _isLoadingSubjects = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingSubjects = false);
      _showSnack('Không thể tải danh sách môn học: $e', isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError
            ? const Color(0xFFDC2626)
            : const Color(0xFF16A34A),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _loadSampleJson() {
    _jsonController.text = _sampleJson;
    _parseJson();
  }

  void _parseJson() {
    final raw = _jsonController.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _parsedQuestions = [];
        _parseError = 'Vui lòng dán nội dung JSON vào ô bên trên.';
      });
      return;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        setState(() {
          _parsedQuestions = [];
          _parseError = 'Dữ liệu JSON phải là một mảng ([ ... ]) các câu hỏi.';
        });
        return;
      }

      final valid = <Map<String, dynamic>>[];
      for (int i = 0; i < decoded.length; i++) {
        final item = decoded[i];
        if (item is! Map) {
          throw FormatException('Phần tử #${i + 1} không phải là Object JSON.');
        }
        final map = Map<String, dynamic>.from(item);
        final content = (map['noi_dung'] ?? '').toString().trim();
        if (content.isEmpty) {
          throw FormatException('Câu #${i + 1} bị thiếu trường "noi_dung".');
        }
        final answers = map['dap_an'];
        if (answers is! List || answers.length < 2) {
          throw FormatException(
            'Câu #${i + 1} cần có ít nhất 2 đáp án trong trường "dap_an".',
          );
        }
        valid.add(map);
      }

      setState(() {
        _parsedQuestions = valid;
        _parseError = null;
      });
    } catch (e) {
      setState(() {
        _parsedQuestions = [];
        _parseError = 'Lỗi định dạng JSON: ${e.toString()}';
      });
    }
  }

  Future<void> _importQuestions() async {
    if (_selectedSubjectId == null || _selectedSubjectId!.isEmpty) {
      _showSnack('Vui lòng chọn môn học trước khi import.', isError: true);
      return;
    }

    _parseJson();
    if (_parseError != null || _parsedQuestions.isEmpty) return;

    setState(() => _isImporting = true);
    int successCount = 0;
    int failCount = 0;

    try {
      // Lấy loai_cau_hoi_id mặc định (trắc nghiệm 1 đáp án)
      String? defaultTypeId;
      try {
        final types = await _supabase
            .from('loai_cau_hoi')
            .select('id, ma_loai')
            .limit(10);
        final list = List<Map<String, dynamic>>.from(types as List);
        if (list.isNotEmpty) {
          final single = list.firstWhere(
            (t) =>
                (t['ma_loai'] ?? '').toString().contains('single') ||
                (t['ma_loai'] ?? '').toString().contains('mot_dap_an'),
            orElse: () => list.first,
          );
          defaultTypeId = single['id']?.toString();
        }
      } catch (_) {}

      for (final q in _parsedQuestions) {
        try {
          final difficulty = (q['muc_do'] ?? 'trung_binh')
              .toString()
              .trim()
              .toLowerCase();
          final payload = <String, dynamic>{
            'mon_hoc_id': _selectedSubjectId,
            'noi_dung': q['noi_dung'].toString().trim(),
            'muc_do': ['de', 'trung_binh', 'kho'].contains(difficulty)
                ? difficulty
                : 'trung_binh',
            'giai_thich': q['giai_thich']?.toString().trim(),
            'diem': (q['diem'] as num?)?.toDouble() ?? 1.0,
            'loai_cau_hoi_id': ?defaultTypeId,
          };

          final insertedQ = await _supabase
              .from('cau_hoi')
              .insert(payload)
              .select('id')
              .single();
          final questionId = insertedQ['id'].toString();

          final rawAnswers = q['dap_an'] as List;
          final answerRows = <Map<String, dynamic>>[];
          for (int i = 0; i < rawAnswers.length; i++) {
            final ans = Map<String, dynamic>.from(rawAnswers[i] as Map);
            answerRows.add({
              'cau_hoi_id': questionId,
              'noi_dung': (ans['noi_dung'] ?? '').toString().trim(),
              'la_dung': ans['la_dung'] == true,
              'thu_tu': i + 1,
            });
          }

          await _supabase.from('dap_an').insert(answerRows);
          successCount++;
        } catch (e) {
          debugPrint('IMPORT QUESTION FAILED: $e');
          failCount++;
        }
      }

      if (!mounted) return;
      _showSnack(
        'Import hoàn tất: $successCount thành công${failCount > 0 ? ', $failCount thất bại' : ''}.',
        isError: successCount == 0,
      );
      if (successCount > 0) {
        Navigator.pop(context, true);
      }
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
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
                constraints: const BoxConstraints(maxWidth: 780),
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
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Import câu hỏi hàng loạt',
                            style: TextStyle(
                              fontSize: 18.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Dán dữ liệu JSON để thêm nhanh nhiều câu hỏi & đáp án',
                            style: TextStyle(
                              fontSize: 12,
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 780),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE4E7F5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '1. Chọn môn học đích',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                                color: darkText,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _isLoadingSubjects
                                ? const LinearProgressIndicator(
                                    color: primaryPurple,
                                  )
                                : DropdownButtonFormField<String>(
                                    initialValue: _selectedSubjectId,
                                    decoration: InputDecoration(
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 12,
                                          ),
                                    ),
                                    items: _subjects
                                        .map(
                                          (s) => DropdownMenuItem(
                                            value: s.id,
                                            child: Text(s.tenMon),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (v) =>
                                        setState(() => _selectedSubjectId = v),
                                  ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  '2. Dán dữ liệu JSON',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14.5,
                                    color: darkText,
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: _loadSampleJson,
                                  icon: const Icon(
                                    Icons.code_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Chèn mẫu JSON'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _jsonController,
                              maxLines: 10,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontFamily: 'monospace',
                              ),
                              decoration: InputDecoration(
                                hintText:
                                    '[ { "noi_dung": "...", "muc_do": "de", "dap_an": [...] } ]',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _parseJson,
                                    icon: const Icon(
                                      Icons.fact_check_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Kiểm tra JSON'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _isImporting
                                        ? null
                                        : _importQuestions,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: primaryPurple,
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: _isImporting
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.upload_rounded,
                                            size: 18,
                                          ),
                                    label: Text(
                                      _isImporting
                                          ? 'Đang import...'
                                          : 'Import ngay',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (_parseError != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _parseError!,
                            style: const TextStyle(
                              color: Color(0xFFDC2626),
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                      if (_parsedQuestions.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          'Xem trước: ${_parsedQuestions.length} câu hỏi hợp lệ',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF16A34A),
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ..._parsedQuestions.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final q = entry.value;
                          final answers = q['dap_an'] as List;
                          return Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFE4E7F5),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Câu ${idx + 1}: ${q['noi_dung']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: darkText,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${answers.length} đáp án • Độ khó: ${q['muc_do'] ?? 'trung_binh'}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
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
