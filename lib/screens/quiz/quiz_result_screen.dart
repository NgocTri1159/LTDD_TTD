import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/attempt_detail_model.dart';
import '../../models/exam_model.dart';
import '../../models/game_mode_model.dart';
import '../../models/question_model.dart';
import '../../models/quiz_submission_result_model.dart';
import '../../services/exam_service.dart';
import '../../services/quiz_service.dart';
import '../../services/rank_service.dart';
import '../ranking/exam_leaderboard_screen.dart';
import '../room/challenge_matchmaking_screen.dart';
import 'game_mode_play_screen.dart';
import 'quiz_review_screen.dart';
import 'quiz_taking_screen.dart';

class QuizResultScreen extends StatefulWidget {
  final String? examId;
  final ExamModel? exam;
  final String? gameModeId;
  final String examTitle;
  final String? subjectName;
  final String? roomId;
  final String? roomTitle;
  final QuizSubmissionResultModel result;
  final List<QuestionModel> fallbackQuestions;
  final Map<String, Set<String>> fallbackSelectedAnswers;
  final VoidCallback? onRetry;

  const QuizResultScreen({
    super.key,
    this.examId,
    this.exam,
    this.gameModeId,
    required this.examTitle,
    this.subjectName,
    this.roomId,
    this.roomTitle,
    required this.result,
    this.fallbackQuestions = const [],
    this.fallbackSelectedAnswers = const {},
    this.onRetry,
  });

  @override
  State<QuizResultScreen> createState() => _QuizResultScreenState();
}

class _QuizResultScreenState extends State<QuizResultScreen> {
  bool _isRetrying = false;
  bool _isLoadingWrongReview = false;

  int get _wrongOrSkippedCount =>
      (widget.result.totalQuestions - widget.result.correctCount)
          .clamp(0, widget.result.totalQuestions);

  Future<void> _retryWrongQuestions() async {
    if (_isLoadingWrongReview) return;
    setState(() => _isLoadingWrongReview = true);

    try {
      final wrongQuestions = <QuestionModel>[];
      try {
        final details =
            await QuizService.getAttemptReview(widget.result.attemptId);
        for (final d in details) {
          if (d.laDung != true && d.cauHoi != null) {
            wrongQuestions.add(d.cauHoi!);
          }
        }
      } catch (_) {}

      if (wrongQuestions.isEmpty && widget.fallbackQuestions.isNotEmpty) {
        for (final q in widget.fallbackQuestions) {
          final chosen = widget.fallbackSelectedAnswers[q.id] ?? {};
          final correctIds = q.danhSachDapAn
              .where((a) => a.laDung)
              .map((a) => a.id)
              .toSet();
          final isRight = correctIds.isNotEmpty &&
              chosen.length == correctIds.length &&
              correctIds.containsAll(chosen);
          if (!isRight) wrongQuestions.add(q);
        }
      }

      if (!mounted) return;
      if (wrongQuestions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không tìm thấy câu hỏi làm sai để ôn lại.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GameModePlayScreen(
            modeType: GameModeType.luyenTap,
            questions: wrongQuestions,
            quizId: widget.examId ?? widget.exam?.id,
            quizTitle: 'Ôn câu sai: ${widget.examTitle}',
            subjectName: widget.subjectName,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoadingWrongReview = false);
    }
  }

  // Dữ liệu so sánh kết quả đối đầu trong phòng
  final SupabaseClient _supabase = Supabase.instance.client;
  RealtimeChannel? _matchResultChannel;
  Timer? _pollTimer;
  List<Map<String, dynamic>> _roomStandings = [];
  bool _isLoadingMatchResult = false;
  String? _matchResultError;
  bool _rankUpdatedForMatch = false;
  RankUpdateResult? _rankUpdate;

  String get _currentUid => FirebaseAuth.instance.currentUser?.uid ?? '';
  bool get _hasRoom => (widget.roomId ?? '').trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_hasRoom) {
      _loadRoomMatchStandings();
      _subscribeRoomMatchStandings();
      _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
        final hasOpponent = _roomStandings.any((p) => p['isMe'] != true);
        final allFinished = hasOpponent &&
            _roomStandings.every((p) => p['finished'] == true);
        if (allFinished) {
          _pollTimer?.cancel();
          return;
        }
        if (mounted) _loadRoomMatchStandings(silent: true);
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    if (_matchResultChannel != null) {
      _supabase.removeChannel(_matchResultChannel!);
      _matchResultChannel = null;
    }
    super.dispose();
  }

  void _subscribeRoomMatchStandings() {
    final targetExamId = (widget.examId ?? widget.exam?.id ?? '').trim();
    if (!_hasRoom || targetExamId.isEmpty) return;

    _matchResultChannel = _supabase
        .channel('match_result:${widget.roomId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'lan_lam_bai',
          callback: (_) {
            if (mounted) _loadRoomMatchStandings();
          },
        )
        .subscribe();
  }

  Future<void> _loadRoomMatchStandings({bool silent = false}) async {
    final roomId = (widget.roomId ?? '').trim();
    final targetExamId = (widget.examId ?? widget.exam?.id ?? '').trim();
    if (roomId.isEmpty || targetExamId.isEmpty) return;

    if (mounted && !silent) {
      setState(() {
        _isLoadingMatchResult = true;
        _matchResultError = null;
      });
    }

    try {
      DateTime? roomCreatedAt;
      try {
        final roomRow = await _supabase
            .from('phong_thi')
            .select('ngay_tao')
            .eq('id', roomId)
            .maybeSingle();
        if (roomRow?['ngay_tao'] != null) {
          roomCreatedAt = DateTime.tryParse(roomRow!['ngay_tao'].toString());
        }
      } catch (_) {}

      final membersRes = await _supabase
          .from('thanh_vien_phong')
          .select('nguoi_dung_id, nguoi_dung:nguoi_dung_id(*)')
          .eq('phong_id', roomId);

      final members = List<Map<String, dynamic>>.from(membersRes as List);
      final standings = <Map<String, dynamic>>[];

      for (final m in members) {
        final uid = (m['nguoi_dung_id'] ?? '').toString();
        final profile = m['nguoi_dung'] is Map
            ? Map<String, dynamic>.from(m['nguoi_dung'] as Map)
            : <String, dynamic>{};
        final rawName =
            (profile['ten_hien_thi'] ?? profile['ho_ten'] ?? '')
                .toString()
                .trim();
        final email = (profile['email'] ?? '').toString().trim();
        final name = uid == _currentUid
            ? 'Bạn'
            : (rawName.isNotEmpty
                ? rawName
                : (email.contains('@') ? email.split('@').first : 'Đối thủ'));

        int? correctCount;
        int? totalQuestions;
        int? timeSpent;
        bool finished = false;

        if (uid == _currentUid) {
          correctCount = widget.result.correctCount;
          totalQuestions = widget.result.totalQuestions;
          timeSpent = widget.result.timeSpentSeconds;
          finished = true;
        } else {
          final attemptRows = await _supabase
              .from('lan_lam_bai')
              .select(
                'so_cau_dung, tong_so_cau, thoi_gian_lam_bai_giay, trang_thai, bat_dau_luc, ket_thuc_luc',
              )
              .eq('nguoi_dung_id', uid)
              .eq('de_thi_id', targetExamId)
              .order('bat_dau_luc', ascending: false)
              .limit(5);

          for (final raw in (attemptRows as List)) {
            final row = Map<String, dynamic>.from(raw as Map);
            final status = (row['trang_thai'] ?? '').toString();
            final startedAt = row['bat_dau_luc'] != null
                ? DateTime.tryParse(row['bat_dau_luc'].toString())
                : null;
            final isAfterRoom = roomCreatedAt == null ||
                startedAt == null ||
                !startedAt.isBefore(
                  roomCreatedAt.subtract(const Duration(minutes: 5)),
                );
            if ((status == 'hoan_thanh' || status == 'qua_gio') &&
                isAfterRoom) {
              correctCount = (row['so_cau_dung'] as num?)?.toInt() ?? 0;
              totalQuestions = (row['tong_so_cau'] as num?)?.toInt() ??
                  widget.result.totalQuestions;
              timeSpent = (row['thoi_gian_lam_bai_giay'] as num?)?.toInt() ?? 0;
              finished = true;
              break;
            }
          }
        }

        standings.add({
          'uid': uid,
          'name': name,
          'isMe': uid == _currentUid,
          'finished': finished,
          'correctCount': correctCount,
          'totalQuestions': totalQuestions ?? widget.result.totalQuestions,
          'timeSpent': timeSpent,
        });
      }

      standings.sort((a, b) {
        final af = a['finished'] == true;
        final bf = b['finished'] == true;
        if (af && !bf) return -1;
        if (!af && bf) return 1;
        final ac = (a['correctCount'] as int?) ?? -1;
        final bc = (b['correctCount'] as int?) ?? -1;
        if (ac != bc) return bc.compareTo(ac);
        final at = (a['timeSpent'] as int?) ?? 999999;
        final bt = (b['timeSpent'] as int?) ?? 999999;
        return at.compareTo(bt);
      });

      if (!mounted) return;
      setState(() {
        _roomStandings = standings;
        _isLoadingMatchResult = false;
        _matchResultError = null;
      });

      final hasOpponent = standings.any((p) => p['isMe'] != true);
      final allFinished =
          hasOpponent && standings.every((p) => p['finished'] == true);
      if (allFinished && standings.length >= 2 && !_rankUpdatedForMatch) {
        _rankUpdatedForMatch = true;
        final first = standings[0];
        final second = standings[1];
        final c1 = (first['correctCount'] as int?) ?? 0;
        final c2 = (second['correctCount'] as int?) ?? 0;
        final t1 = (first['timeSpent'] as int?) ?? 0;
        final t2 = (second['timeSpent'] as int?) ?? 0;
        final isDraw = c1 == c2 && t1 == t2;
        final isWin = !isDraw && first['isMe'] == true;

        try {
          final rankRes = await RankService.updateMatchResult(
            isWin: isWin,
            isDraw: isDraw,
            winPoints: 25,
            drawPoints: 5,
            losePoints: 10,
          );
          if (mounted && rankRes != null) {
            setState(() => _rankUpdate = rankRes);
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('LOAD MATCH STANDINGS ERROR: $e');
      if (mounted) {
        setState(() {
          _isLoadingMatchResult = false;
          _matchResultError = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Widget _buildMatchResultCard() {
    if (!_hasRoom) return const SizedBox.shrink();

    final finishedPlayers =
        _roomStandings.where((p) => p['finished'] == true).toList();
    final hasOpponent = _roomStandings.any((p) => p['isMe'] != true);
    final allFinished =
        hasOpponent && finishedPlayers.length == _roomStandings.length;

    String bannerText = 'Đang chờ đối thủ hoàn thành...';
    Color bannerColor = const Color(0xFFFFB72B);
    if (_matchResultError != null && _roomStandings.isEmpty) {
      bannerText = 'Không thể tải kết quả đối đầu';
      bannerColor = const Color(0xFFEF4444);
    } else if (_isLoadingMatchResult && _roomStandings.isEmpty) {
      bannerText = 'Đang cập nhật kết quả trận đấu...';
    } else if (allFinished && _roomStandings.length >= 2) {
      final first = _roomStandings[0];
      final second = _roomStandings[1];
      final c1 = (first['correctCount'] as int?) ?? 0;
      final c2 = (second['correctCount'] as int?) ?? 0;
      final t1 = (first['timeSpent'] as int?) ?? 0;
      final t2 = (second['timeSpent'] as int?) ?? 0;
      if (c1 == c2) {
        if (t1 == t2) {
          bannerText = 'HÒA NHAU! ($c1 câu đúng)';
          bannerColor = const Color(0xFF38BDF8);
        } else if (first['isMe'] == true) {
          bannerText = 'CHIẾN THẮNG! Bằng câu, nhanh hơn ${t2 - t1}s';
          bannerColor = const Color(0xFF22C55E);
        } else {
          bannerText = '${first['name']} THẮNG (nhanh hơn ${t2 - t1}s)';
          bannerColor = const Color(0xFFEF4444);
        }
      } else if (first['isMe'] == true) {
        bannerText = 'CHIẾN THẮNG! Bạn thắng ${c1 - c2} câu';
        bannerColor = const Color(0xFF22C55E);
      } else {
        bannerText = '${first['name']} THẮNG (${c1 - c2} câu)';
        bannerColor = const Color(0xFFEF4444);
      }
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: bannerColor,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              bannerText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (_matchResultError != null && _roomStandings.isEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _matchResultError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 10),
          ..._roomStandings.asMap().entries.map((entry) {
            final idx = entry.key;
            final p = entry.value;
            final finished = p['finished'] == true;
            final isMe = p['isMe'] == true;
            final t = (p['timeSpent'] as int?) ?? 0;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Text(
                    finished ? '#${idx + 1}' : '…',
                    style: const TextStyle(
                      color: Color(0xFFFFD54F),
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      p['name'].toString(),
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: isMe ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  Text(
                    finished
                        ? '${p['correctCount']}/${p['totalQuestions']} câu • ${_formatDuration(t)}'
                        : 'Đang làm bài...',
                    style: TextStyle(
                      color: finished ? const Color(0xFFDCE0FF) : Colors.white70,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            );
          }),
          if (_rankUpdate != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: (_rankUpdate!.delta >= 0
                        ? const Color(0xFF22C55E)
                        : const Color(0xFFEF4444))
                    .withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _rankUpdate!.delta >= 0
                      ? const Color(0xFF4ADE80)
                      : const Color(0xFFF87171),
                ),
              ),
              child: Text(
                '${_rankUpdate!.delta >= 0 ? '+${_rankUpdate!.delta}' : _rankUpdate!.delta} RP'
                '  •  Hạng: ${_rankUpdate!.newRank} (${_rankUpdate!.newPoints} RP)'
                '${_rankUpdate!.isPromoted ? ' 🎉 Thăng hạng!' : ''}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
          if (allFinished) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ChallengeMatchmakingScreen(),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF5552E8),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.sports_kabaddi_rounded, size: 18),
                label: const Text(
                  'Tái đấu / Tìm trận mới',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatDuration(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String _formatScore() {
    final s = widget.result.totalScore;
    return s % 1 == 0 ? s.toInt().toString() : s.toStringAsFixed(1);
  }

  Future<void> _handleRetry() async {
    if (_isRetrying) return;

    if (widget.onRetry != null) {
      widget.onRetry!();
      return;
    }

    if (widget.exam != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => QuizTakingScreen(
            exam: widget.exam!,
            gameModeId: widget.gameModeId,
          ),
        ),
      );
      return;
    }

    final targetExamId = (widget.examId ?? '').trim();
    if (targetExamId.isNotEmpty) {
      setState(() => _isRetrying = true);
      try {
        final fetchedExam = await ExamService.getExamDetail(targetExamId);
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => QuizTakingScreen(
              exam: fetchedExam,
              gameModeId: widget.gameModeId,
            ),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        setState(() => _isRetrying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.toString().replaceFirst('Exception: ', ''),
            ),
            backgroundColor: const Color(0xFFE53935),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Không tìm thấy thông tin đề thi để làm lại.'),
        backgroundColor: const Color(0xFFE53935),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  void _openQuizReview() {
    final targetQuizId = (widget.exam?.id ?? widget.examId ?? '').trim();
    if (targetQuizId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Không tìm thấy mã bộ đề để gửi đánh giá.'),
          backgroundColor: const Color(0xFFE53935),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuizReviewScreen(
          quizId: targetQuizId,
          quizTitle: widget.examTitle,
          subjectName: widget.subjectName,
          totalQuestions: widget.result.totalQuestions,
        ),
      ),
    );
  }

  void _showReviewModal() {
    const labels = ['A', 'B', 'C', 'D', 'E', 'F'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF8FAFC),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Chi tiết đáp án',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<AttemptDetailModel>>(
                future: QuizService.getAttemptReview(widget.result.attemptId),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final details = snapshot.data ?? [];
                  if (details.isEmpty && widget.fallbackQuestions.isEmpty) {
                    return const Center(
                      child: Text('Không có dữ liệu chi tiết bài làm.'),
                    );
                  }

                  final itemCount = details.isNotEmpty
                      ? details.length
                      : widget.fallbackQuestions.length;

                  return ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: itemCount,
                    itemBuilder: (context, index) {
                      final QuestionModel question;
                      final Set<String> chosenIds;
                      final bool isRight;

                      if (details.isNotEmpty && details[index].cauHoi != null) {
                        final detail = details[index];
                        question = detail.cauHoi!;
                        chosenIds = detail.danhSachDapAnDaChon
                            .map((e) => e.dapAnId)
                            .whereType<String>()
                            .toSet();
                        isRight = detail.laDung ?? false;
                      } else {
                        question = widget.fallbackQuestions[index];
                        chosenIds =
                            widget.fallbackSelectedAnswers[question.id] ?? {};
                        final correctIds = question.danhSachDapAn
                            .where((a) => a.laDung)
                            .map((a) => a.id)
                            .toSet();
                        isRight = correctIds.isNotEmpty &&
                            chosenIds.length == correctIds.length &&
                            correctIds.containsAll(chosenIds);
                      }

                      final answers = question.danhSachDapAn;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isRight
                                ? const Color(0xFF10B981).withValues(alpha: 0.4)
                                : const Color(0xFFEF4444)
                                    .withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  isRight ? Icons.check_circle : Icons.cancel,
                                  color: isRight
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFEF4444),
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Câu ${index + 1}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              question.noiDung,
                              style: const TextStyle(
                                fontSize: 15,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            const SizedBox(height: 12),
                            ...List.generate(answers.length, (optIdx) {
                              final ans = answers[optIdx];
                              final isCorrectOpt = ans.laDung;
                              final isUserOpt = chosenIds.contains(ans.id);
                              final label = optIdx < labels.length
                                  ? labels[optIdx]
                                  : '${optIdx + 1}';

                              Color bgColor = const Color(0xFFF8FAFC);
                              Color borderColor = const Color(0xFFE2E8F0);
                              if (isCorrectOpt) {
                                bgColor = const Color(0xFFECFDF5);
                                borderColor = const Color(0xFF10B981);
                              } else if (isUserOpt) {
                                bgColor = const Color(0xFFFEF2F2);
                                borderColor = const Color(0xFFEF4444);
                              }

                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: bgColor,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      '$label. ',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Expanded(child: Text(ans.noiDung)),
                                    if (isCorrectOpt)
                                      const Icon(
                                        Icons.check,
                                        color: Color(0xFF10B981),
                                        size: 18,
                                      ),
                                    if (isUserOpt && !isCorrectOpt)
                                      const Icon(
                                        Icons.close,
                                        color: Color(0xFFEF4444),
                                        size: 18,
                                      ),
                                  ],
                                ),
                              );
                            }),
                            if (question.giaiThich != null &&
                                question.giaiThich!.trim().isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEEF2FF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Giải thích: ${question.giaiThich!}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF3730A3),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF5552E8),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(flex: 2),
              Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.12),
                ),
                child: const Icon(
                  Icons.emoji_events_rounded,
                  size: 96,
                  color: Color(0xFFFFC107),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                widget.result.isOverdue
                    ? 'Đã hết giờ làm bài!'
                    : 'Bạn đã hoàn thành!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFFFB72B),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.examTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: 18),
              _buildMatchResultCard(),
              Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _StatColumn(
                          icon: Icons.star_rounded,
                          iconColor: const Color(0xFFFBBF24),
                          label: 'Điểm số',
                          value: _formatScore(),
                        ),
                      ),
                      VerticalDivider(
                        color: Colors.grey.shade200,
                        thickness: 1,
                        width: 1,
                      ),
                      Expanded(
                        child: _StatColumn(
                          icon: Icons.check_box_rounded,
                          iconColor: const Color(0xFF10B981),
                          label: 'Số câu đúng',
                          value:
                              '${widget.result.correctCount}/${widget.result.totalQuestions}',
                        ),
                      ),
                      VerticalDivider(
                        color: Colors.grey.shade200,
                        thickness: 1,
                        width: 1,
                      ),
                      Expanded(
                        child: _StatColumn(
                          icon: Icons.access_time_filled_rounded,
                          iconColor: const Color(0xFF3B82F6),
                          label: 'Thời gian hoàn thành',
                          value:
                              _formatDuration(widget.result.timeSpentSeconds),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                  onPressed: _showReviewModal,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Xem đáp án',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(width: 6),
                      Icon(Icons.arrow_forward_rounded, size: 20),
                    ],
                  ),
                ),
              ),
              if (_wrongOrSkippedCount > 0) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF4444),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    onPressed:
                        _isLoadingWrongReview ? null : _retryWrongQuestions,
                    icon: _isLoadingWrongReview
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.replay_rounded, size: 20),
                    label: Text(
                      'Ôn lại $_wrongOrSkippedCount câu làm sai',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if ((widget.examId ?? widget.exam?.id ?? '').trim().isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.14),
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.65),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ExamLeaderboardScreen(
                            examId: (widget.examId ?? widget.exam!.id).trim(),
                            examTitle: widget.examTitle,
                            subjectName:
                                widget.subjectName ?? widget.exam?.tenMonHoc,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(
                      Icons.leaderboard_rounded,
                      color: Color(0xFFFFD54F),
                      size: 20,
                    ),
                    label: const Text(
                      'Bảng xếp hạng bộ đề',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.14),
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.65),
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                  onPressed: _openQuizReview,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.star_rate_rounded,
                        color: Color(0xFFFFC107),
                        size: 22,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Đánh giá bộ đề',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFEEF2FF),
                          foregroundColor: const Color(0xFF5552E8),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(25),
                          ),
                        ),
                        onPressed: _isRetrying ? null : _handleRetry,
                        icon: _isRetrying
                            ? const SizedBox(
                                width: 17,
                                height: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF5552E8),
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 19),
                        label: const Text(
                          'Làm lại',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1E293B),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(25),
                          ),
                        ),
                        onPressed: () {
                          Navigator.of(context)
                              .popUntil((route) => route.isFirst);
                        },
                        icon: const Icon(Icons.home_rounded, size: 19),
                        label: const Text(
                          'Trang chủ',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(flex: 3),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _StatColumn({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: iconColor, size: 26),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(
              fontSize: 11.5,
              color: Color(0xFF64748B),
              height: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }
}