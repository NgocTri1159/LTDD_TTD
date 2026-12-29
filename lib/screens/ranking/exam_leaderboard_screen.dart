import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/rank_service.dart';
import '../../theme/app_theme.dart';

class _ExamRankEntry {
  final String userId;
  final String name;
  final String avatarUrl;
  final String rankTier;
  final double score;
  final int correctCount;
  final int totalQuestions;
  final int timeSpentSeconds;

  const _ExamRankEntry({
    required this.userId,
    required this.name,
    required this.avatarUrl,
    required this.rankTier,
    required this.score,
    required this.correctCount,
    required this.totalQuestions,
    required this.timeSpentSeconds,
  });
}

class ExamLeaderboardScreen extends StatefulWidget {
  final String examId;
  final String examTitle;
  final String? subjectName;

  const ExamLeaderboardScreen({
    super.key,
    required this.examId,
    required this.examTitle,
    this.subjectName,
  });

  @override
  State<ExamLeaderboardScreen> createState() => _ExamLeaderboardScreenState();
}

class _ExamLeaderboardScreenState extends State<ExamLeaderboardScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);
  static const Color accentOrange = Color(0xFFF79E1B);

  final SupabaseClient _supabase = Supabase.instance.client;

  bool _isLoading = true;
  String? _errorMessage;
  List<_ExamRankEntry> _entries = [];

  String get _currentUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _loadLeaderboard();
  }

  Future<void> _loadLeaderboard() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _supabase
          .from('lan_lam_bai')
          .select(
            'nguoi_dung_id, tong_diem, so_cau_dung, tong_so_cau, '
            'thoi_gian_lam_bai_giay, trang_thai, '
            'nguoi_dung:nguoi_dung_id(*)',
          )
          .eq('de_thi_id', widget.examId)
          .inFilter('trang_thai', ['hoan_thanh', 'qua_gio'])
          .limit(300);

      final rows = List<Map<String, dynamic>>.from(res as List);

      // Giữ lại thành tích tốt nhất của mỗi người chơi trên bộ đề này
      final Map<String, _ExamRankEntry> bestByUser = {};
      for (final row in rows) {
        final uid = (row['nguoi_dung_id'] ?? '').toString().trim();
        if (uid.isEmpty) continue;

        final profile = row['nguoi_dung'] is Map
            ? Map<String, dynamic>.from(row['nguoi_dung'] as Map)
            : <String, dynamic>{};

        final displayName = (profile['ten_hien_thi'] ?? '').toString().trim();
        final fullName = (profile['ho_ten'] ?? '').toString().trim();
        final email = (profile['email'] ?? '').toString().trim();
        final resolvedName = displayName.isNotEmpty
            ? displayName
            : (fullName.isNotEmpty
                ? fullName
                : (email.contains('@') ? email.split('@').first : 'Người chơi'));

        final avatarUrl = (profile['anh_dai_dien_url'] ??
                profile['anh_dai_dien'] ??
                '')
            .toString()
            .trim();
        final tier = (profile['hang'] ?? 'ĐỒNG').toString().trim().toUpperCase();

        final entry = _ExamRankEntry(
          userId: uid,
          name: resolvedName,
          avatarUrl: avatarUrl,
          rankTier: tier.isNotEmpty ? tier : 'ĐỒNG',
          score: (row['tong_diem'] as num?)?.toDouble() ?? 0.0,
          correctCount: (row['so_cau_dung'] as num?)?.toInt() ?? 0,
          totalQuestions: (row['tong_so_cau'] as num?)?.toInt() ?? 0,
          timeSpentSeconds:
              (row['thoi_gian_lam_bai_giay'] as num?)?.toInt() ?? 0,
        );

        final prev = bestByUser[uid];
        if (prev == null || _compareEntries(entry, prev) < 0) {
          bestByUser[uid] = entry;
        }
      }

      final sorted = bestByUser.values.toList()..sort(_compareEntries);

      if (!mounted) return;
      setState(() {
        _entries = sorted;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Không thể tải bảng xếp hạng: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  /// So sánh thành tích: ưu tiên số câu đúng > điểm số > thời gian nhanh hơn.
  int _compareEntries(_ExamRankEntry a, _ExamRankEntry b) {
    if (a.correctCount != b.correctCount) {
      return b.correctCount.compareTo(a.correctCount);
    }
    if (a.score != b.score) {
      return b.score.compareTo(a.score);
    }
    return a.timeSpentSeconds.compareTo(b.timeSpentSeconds);
  }

  String _formatDuration(int totalSeconds) {
    final mm = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  String _formatScore(double score) {
    return score == score.roundToDouble()
        ? score.toInt().toString()
        : score.toStringAsFixed(1);
  }

  Widget _buildAvatar(_ExamRankEntry entry, double size, Color borderColor) {
    final initial =
        entry.name.isNotEmpty ? entry.name[0].toUpperCase() : 'P';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFFFFD54F),
        border: Border.all(color: borderColor, width: 2.5),
      ),
      child: ClipOval(
        child: entry.avatarUrl.isNotEmpty
            ? Image.network(
                entry.avatarUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Center(
                  child: Text(
                    initial,
                    style: TextStyle(
                      fontSize: size * 0.4,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF282B78),
                    ),
                  ),
                ),
              )
            : Center(
                child: Text(
                  initial,
                  style: TextStyle(
                    fontSize: size * 0.4,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF282B78),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildHeader(double topPadding) {
    final subtitleParts = <String>[
      if (widget.subjectName != null && widget.subjectName!.trim().isNotEmpty)
        widget.subjectName!.trim(),
      if (!_isLoading && _entries.isNotEmpty) '${_entries.length} người chơi',
    ];

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 20),
      decoration: const BoxDecoration(
        gradient: AppTheme.primaryGradient,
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
                      'Bảng xếp hạng bộ đề',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.examTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFFFD54F),
                      ),
                    ),
                    if (subtitleParts.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        subtitleParts.join(' • '),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFFDCE0FF),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              InkWell(
                onTap: _loadLeaderboard,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.refresh_rounded,
                    color: Colors.white,
                    size: 21,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPodiumColumn({
    required _ExamRankEntry entry,
    required int place,
    required Color medalColor,
    required double avatarSize,
    required double pedestalHeight,
    required bool isDark,
  }) {
    final textPrimary =
        isDark ? AppTheme.darkTextPrimary : const Color(0xFF1E1E2C);
    final isMe = entry.userId == _currentUid;

    return Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              _buildAvatar(entry, avatarSize, medalColor),
              if (place == 1)
                const Positioned(
                  top: -16,
                  child: Icon(
                    Icons.emoji_events_rounded,
                    color: Color(0xFFFFC107),
                    size: 24,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isMe ? 'Bạn' : entry.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: textPrimary,
            ),
          ),
          Text(
            '${entry.correctCount}/${entry.totalQuestions} câu',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: medalColor,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            height: pedestalHeight,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: medalColor.withValues(alpha: isDark ? 0.25 : 0.16),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(14)),
              border: Border.all(
                color: medalColor.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '#$place',
                  style: TextStyle(
                    fontSize: place == 1 ? 22 : 18,
                    fontWeight: FontWeight.w900,
                    color: medalColor,
                  ),
                ),
                Text(
                  _formatDuration(entry.timeSpentSeconds),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppTheme.darkTextSecondary
                        : const Color(0xFF475569),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyRankBanner(bool isDark) {
    final myIndex = _entries.indexWhere((e) => e.userId == _currentUid);
    if (myIndex < 0) return const SizedBox.shrink();

    final mine = _entries[myIndex];
    final position = myIndex + 1;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? primaryPurple.withValues(alpha: 0.22)
            : const Color(0xFFECEEFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: primaryPurple.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: primaryPurple,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Hạng #$position',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Thành tích tốt nhất của bạn',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: isDark
                    ? AppTheme.darkTextPrimary
                    : const Color(0xFF1E1E2C),
              ),
            ),
          ),
          Text(
            '${mine.correctCount}/${mine.totalQuestions} • ${_formatDuration(mine.timeSpentSeconds)}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 12.5,
              color: isDark ? AppTheme.primaryLight : primaryPurple,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRankRow(_ExamRankEntry entry, int rank, bool isDark) {
    final isMe = entry.userId == _currentUid;
    final surface = isDark ? AppTheme.darkSurface : Colors.white;
    final border = isDark ? AppTheme.darkCardBorder : const Color(0xFFE6E9F5);
    final textPrimary =
        isDark ? AppTheme.darkTextPrimary : const Color(0xFF1E1E2C);
    final textSub =
        isDark ? AppTheme.darkTextSecondary : const Color(0xFF64748B);

    final Color rankColor = rank == 1
        ? const Color(0xFFF59E0B)
        : rank == 2
            ? const Color(0xFF64748B)
            : rank == 3
                ? const Color(0xFFB45309)
                : (isMe ? primaryPurple : textSub);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isMe
            ? (isDark
                ? primaryPurple.withValues(alpha: 0.16)
                : const Color(0xFFF2F3FF))
            : surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isMe ? primaryPurple.withValues(alpha: 0.5) : border,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '#$rank',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 13.5,
                color: rankColor,
              ),
            ),
          ),
          _buildAvatar(entry, 40, rank <= 3 ? rankColor : border),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isMe ? '${entry.name} (Bạn)' : entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: RankService.getRankColor(entry.rankTier),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        entry.rankTier,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1E1E2C),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.timer_outlined, size: 13, color: textSub),
                    const SizedBox(width: 3),
                    Text(
                      _formatDuration(entry.timeSpentSeconds),
                      style: TextStyle(fontSize: 11.5, color: textSub),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${_formatScore(entry.score)} đ',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                  color: isDark ? AppTheme.primaryLight : primaryPurple,
                ),
              ),
              Text(
                '${entry.correctCount}/${entry.totalQuestions} câu',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: textSub,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? AppTheme.darkBackground : const Color(0xFFF6F7FC);
    final subColor =
        isDark ? AppTheme.darkTextSecondary : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: pageBg,
      body: Column(
        children: [
          _buildHeader(MediaQuery.of(context).padding.top),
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
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 48,
                                color: Color(0xFFDC2626),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                                style:
                                    const TextStyle(color: Color(0xFFDC2626)),
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton.icon(
                                onPressed: _loadLeaderboard,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _entries.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.leaderboard_outlined,
                                    size: 58,
                                    color: Colors.grey.shade400,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Chưa có ai hoàn thành bộ đề này',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? AppTheme.darkTextPrimary
                                          : const Color(0xFF1E1E2C),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Hãy là người đầu tiên chinh phục và ghi tên lên bảng xếp hạng!',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: subColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            color: primaryPurple,
                            onRefresh: _loadLeaderboard,
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 780),
                                child: ListView(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 20, 16, 24),
                                  children: [
                                    if (_entries.length >= 3) ...[
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 18),
                                        child: SizedBox(
                                          height: 196,
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              _buildPodiumColumn(
                                                entry: _entries[1],
                                                place: 2,
                                                medalColor:
                                                    const Color(0xFF64748B),
                                                avatarSize: 54,
                                                pedestalHeight: 68,
                                                isDark: isDark,
                                              ),
                                              _buildPodiumColumn(
                                                entry: _entries[0],
                                                place: 1,
                                                medalColor: accentOrange,
                                                avatarSize: 66,
                                                pedestalHeight: 92,
                                                isDark: isDark,
                                              ),
                                              _buildPodiumColumn(
                                                entry: _entries[2],
                                                place: 3,
                                                medalColor:
                                                    const Color(0xFFB45309),
                                                avatarSize: 50,
                                                pedestalHeight: 56,
                                                isDark: isDark,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                    _buildMyRankBanner(isDark),
                                    ...List.generate(
                                      _entries.length,
                                      (idx) => _buildRankRow(
                                        _entries[idx],
                                        idx + 1,
                                        isDark,
                                      ),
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
