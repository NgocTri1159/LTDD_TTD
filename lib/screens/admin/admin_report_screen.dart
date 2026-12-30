import 'package:material_ui/material_ui.dart';

import '../../services/notification_service.dart';
import '../../services/report_service.dart';
import '../../theme/app_theme.dart';

class AdminReportScreen extends StatefulWidget {
  final bool showBackButton;

  const AdminReportScreen({super.key, this.showBackButton = true});

  @override
  State<AdminReportScreen> createState() => _AdminReportScreenState();
}

class _AdminReportScreenState extends State<AdminReportScreen> {
  static const Color primaryPurple = Color(0xFF565CEB);

  List<ReportModel> _reports = [];
  bool _isLoading = true;
  String? _error;
  String _statusFilter = 'all';

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final list = await ReportService.getReports();
      if (!mounted) return;
      setState(() {
        _reports = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  List<ReportModel> get _filtered {
    if (_statusFilter == 'all') return _reports;
    return _reports.where((r) => r.trangThai == _statusFilter).toList();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'dang_xu_ly':
        return const Color(0xFFD97706);
      case 'da_xu_ly':
        return const Color(0xFF16A34A);
      case 'tu_choi':
        return const Color(0xFFDC2626);
      case 'cho_xu_ly':
      default:
        return primaryPurple;
    }
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '--/--/----';
    final d = dt.toLocal();
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    final hour = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    return '$day/$month/${d.year} $hour:$min';
  }

  Future<void> _openReportDetail(ReportModel report) async {
    String selectedStatus = report.trangThai;
    final replyCtrl = TextEditingController(text: report.phanHoiAdmin ?? '');
    bool isSaving = false;

    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final bg = isDark ? AppTheme.darkSurface : Colors.white;
        final textPrimary =
            isDark ? AppTheme.darkTextPrimary : const Color(0xFF1E1E2C);
        final textSub =
            isDark ? AppTheme.darkTextSecondary : const Color(0xFF6B708D);
        final fieldBg =
            isDark ? const Color(0xFF1F2230) : const Color(0xFFF6F7FC);

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white24 : Colors.black12,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                report.tieuDe,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: textPrimary,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Xóa báo cáo',
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: Color(0xFFDC2626),
                              ),
                              onPressed: isSaving
                                  ? null
                                  : () async {
                                      setSheetState(() => isSaving = true);
                                      await ReportService.deleteReport(
                                        report.id,
                                      );
                                      if (ctx.mounted) {
                                        Navigator.pop(ctx, true);
                                      }
                                    },
                            ),
                          ],
                        ),
                        Text(
                          '${report.nguoiGuiTen} (${report.nguoiGuiEmail}) • ${_formatDate(report.ngayTao)}',
                          style: TextStyle(fontSize: 12, color: textSub),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: fieldBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            report.noiDung,
                            style: TextStyle(
                              fontSize: 14,
                              color: textPrimary,
                              height: 1.45,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Trạng thái xử lý',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: const [
                            ('cho_xu_ly', 'Chờ xử lý'),
                            ('dang_xu_ly', 'Đang xử lý'),
                            ('da_xu_ly', 'Đã xử lý'),
                            ('tu_choi', 'Từ chối'),
                          ].map((entry) {
                            final selected = selectedStatus == entry.$1;
                            final color = _statusColor(entry.$1);
                            return ChoiceChip(
                              selected: selected,
                              onSelected: (_) => setSheetState(
                                () => selectedStatus = entry.$1,
                              ),
                              label: Text(entry.$2),
                              selectedColor: color,
                              backgroundColor: fieldBg,
                              labelStyle: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: selected ? Colors.white : textPrimary,
                              ),
                              side: BorderSide.none,
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: replyCtrl,
                          maxLines: 3,
                          style: TextStyle(fontSize: 14, color: textPrimary),
                          decoration: InputDecoration(
                            labelText: 'Ghi chú / Phản hồi của Admin',
                            filled: true,
                            fillColor: fieldBg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: isSaving
                                ? null
                                : () async {
                                    setSheetState(() => isSaving = true);
                                    final trimmedReply = replyCtrl.text.trim();
                                    final oldReply =
                                        (report.phanHoiAdmin ?? '').trim();
                                    final hasChanged =
                                        selectedStatus != report.trangThai ||
                                            trimmedReply != oldReply;

                                    await ReportService.updateReport(
                                      id: report.id,
                                      status: selectedStatus,
                                      adminReply: trimmedReply,
                                    );

                                    if (hasChanged &&
                                        report.nguoiGuiEmail
                                            .trim()
                                            .isNotEmpty) {
                                      await NotificationService
                                          .sendReportStatusUpdated(
                                        receiverEmail: report.nguoiGuiEmail,
                                        reportTitle: report.tieuDe,
                                        status: selectedStatus,
                                        adminReply: trimmedReply,
                                      );
                                    }

                                    if (ctx.mounted) {
                                      Navigator.pop(ctx, true);
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryPurple,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              isSaving ? 'Đang lưu...' : 'Lưu cập nhật',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    replyCtrl.dispose();
    if (changed == true) {
      await _loadReports();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã cập nhật báo cáo và gửi thông báo cho người dùng.'),
            backgroundColor: Color(0xFF16A34A),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? AppTheme.darkBackground : const Color(0xFFF6F7FC);
    final cardBg = isDark ? AppTheme.darkSurface : Colors.white;
    final textPrimary = isDark ? AppTheme.darkTextPrimary : const Color(0xFF1E1E2C);
    final textSub = isDark ? AppTheme.darkTextSecondary : const Color(0xFF6B708D);
    final topPadding = MediaQuery.of(context).padding.top;
    final pendingCount =
        _reports.where((r) => r.trangThai == 'cho_xu_ly').length;
    final items = _filtered;

    final filters = [
      ('all', 'Tất cả (${_reports.length})'),
      ('cho_xu_ly', 'Chờ xử lý ($pendingCount)'),
      ('dang_xu_ly', 'Đang xử lý'),
      ('da_xu_ly', 'Đã xử lý'),
      ('tu_choi', 'Từ chối'),
    ];

    return Scaffold(
      backgroundColor: pageBg,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(16, topPadding + 12, 16, 16),
            decoration: const BoxDecoration(
              gradient: AppTheme.primaryGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Row(
              children: [
                if (widget.showBackButton) ...[
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Báo cáo & Góp ý',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Tiếp nhận và xử lý phản hồi từ người dùng',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Làm mới',
                  onPressed: _loadReports,
                  icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                ),
              ],
            ),
          ),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: filters.map((f) {
                final selected = _statusFilter == f.$1;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    selected: selected,
                    onSelected: (_) => setState(() => _statusFilter = f.$1),
                    label: Text(f.$2),
                    selectedColor: primaryPurple,
                    backgroundColor: cardBg,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : textPrimary,
                    ),
                    side: BorderSide(
                      color: selected
                          ? primaryPurple
                          : (isDark
                              ? Colors.white12
                              : const Color(0xFFE4E7F5)),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: primaryPurple),
                  )
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.warning_amber_rounded,
                                size: 42,
                                color: Color(0xFFD97706),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: textPrimary),
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton(
                                onPressed: _loadReports,
                                child: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : items.isEmpty
                        ? Center(
                            child: Text(
                              'Chưa có báo cáo nào trong mục này.',
                              style: TextStyle(color: textSub, fontSize: 14),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadReports,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                8,
                                16,
                                24,
                              ),
                              itemCount: items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final r = items[idx];
                                final statusColor = _statusColor(r.trangThai);
                                return InkWell(
                                  onTap: () => _openReportDetail(r),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: cardBg,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: isDark
                                            ? Colors.white12
                                            : const Color(0xFFE4E7F5),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: statusColor.withValues(
                                                  alpha: 0.14,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                r.statusLabel,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: statusColor,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              r.categoryLabel,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: textSub,
                                              ),
                                            ),
                                            const Spacer(),
                                            Text(
                                              _formatDate(r.ngayTao),
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: textSub,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          r.tieuDe,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          r.noiDung,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: textSub,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Từ: ${r.nguoiGuiTen} (${r.nguoiGuiEmail})',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: primaryPurple.withValues(
                                              alpha: 0.9,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
