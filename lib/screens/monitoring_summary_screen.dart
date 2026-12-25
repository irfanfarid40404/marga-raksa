import 'package:material_ui/material_ui.dart';
import '../services/session_manager.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_components.dart';

class MonitoringSummaryScreen extends StatelessWidget {
  const MonitoringSummaryScreen({
    super.key,
    required this.sessionManager,
    required this.onReturnToDashboard,
  });

  final SessionManager sessionManager;
  final VoidCallback onReturnToDashboard;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: sessionManager,
        builder: (context, _) {
          final events = sessionManager.events;
          return SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: AppSpacing.gutterMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageMargin,
                    AppSpacing.gutterLg,
                    AppSpacing.pageMargin,
                    AppSpacing.gutterSm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ringkasan Sesi',
                        style: AppTypography.headlineMd(
                          color: AppColors.onBackground,
                        ),
                      ),
                      Text(
                        sessionManager.formattedTimeRange,
                        style: AppTypography.bodyMd(
                          color: AppColors.onSurfaceVariant,
                          tabularNums: true,
                        ),
                      ),
                    ],
                  ),
                ),

                // Main Content
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.pageMargin,
                    vertical: AppSpacing.gutterSm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Total Monitoring Duration
                      GlassCard(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Total Durasi Pemantauan',
                                  style: AppTypography.labelMd(
                                    color: AppColors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.gutterXs),
                                Text(
                                  sessionManager.formattedElapsed,
                                  style: AppTypography.displayLg(
                                    color: AppColors.onSurface,
                                    tabularNums: true,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.timer_outlined,
                                size: 24,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.gutterMd),

                      // Warning Counts Grid
                      Row(
                        children: [
                          Expanded(
                            child: _WarningCountCard(
                              label: 'Peringatan Jalur',
                              count: '${sessionManager.laneWarnings}',
                              badgeLabel: 'Kuning',
                              badgeBg: AppColors.warningContainer,
                              badgeFg: AppColors.onWarningContainer,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.gutterSm),
                          Expanded(
                            child: _WarningCountCard(
                              label: 'Peringatan Lelah',
                              count: '${sessionManager.fatigueWarnings}',
                              badgeLabel: 'Kritis',
                              badgeBg: AppColors.errorContainer,
                              badgeFg: AppColors.onErrorContainer,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.gutterMd),

                      // Event Timeline
                      const SectionTitleBar(title: 'Lini Masa Kejadian'),
                      const SizedBox(height: AppSpacing.gutterSm),
                      GlassCard(
                        padding: EdgeInsets.zero,
                        child: events.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(
                                  AppSpacing.gutterMd,
                                ),
                                child: Text(
                                  'Belum ada kejadian tercatat. Mulai pemantauan untuk merekam sesi.',
                                  style: AppTypography.bodyMd(
                                    color: AppColors.onSurfaceVariant,
                                  ),
                                ),
                              )
                            : Column(
                                children: [
                                  for (int i = 0; i < events.length; i++) ...[
                                    if (i > 0)
                                      Divider(
                                        height: 1,
                                        color: Colors.white.withValues(
                                          alpha: 0.08,
                                        ),
                                      ),
                                    _TimelineRow(
                                      dotColor: _dotColorFor(events[i].type),
                                      label: events[i].label,
                                      time: events[i].formattedTime,
                                    ),
                                  ],
                                ],
                              ),
                      ),
                      const SizedBox(height: AppSpacing.gutterMd),

                      // Saved Local Session History
                      SectionTitleBar(
                        title:
                            'Riwayat Tersimpan (${sessionManager.history.length})',
                        trailing: sessionManager.history.isNotEmpty
                            ? GestureDetector(
                                onTap: sessionManager.clearHistory,
                                child: Text(
                                  'Hapus',
                                  style: AppTypography.labelMd(
                                    color: AppColors.error,
                                  ),
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(height: AppSpacing.gutterSm),
                      GlassCard(
                        padding: EdgeInsets.zero,
                        child: sessionManager.history.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(
                                  AppSpacing.gutterMd,
                                ),
                                child: Text(
                                  'Belum ada riwayat tersimpan di perangkat.',
                                  style: AppTypography.bodyMd(
                                    color: AppColors.onSurfaceVariant,
                                  ),
                                ),
                              )
                            : Column(
                                children: [
                                  for (var i = 0; i < sessionManager.history.length; i++) ...[
                                    if (i > 0)
                                      Divider(
                                        height: 1,
                                        color: Colors.white.withValues(
                                          alpha: 0.08,
                                        ),
                                      ),
                                    InkWell(
                                      onTap: () =>
                                          sessionManager.selectHistoryRecord(
                                            sessionManager.history[i],
                                          ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(
                                          AppSpacing.gutterMd,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    sessionManager
                                                        .history[i]
                                                        .formattedDate,
                                                    style: AppTypography.titleMd(
                                                      color: AppColors.onSurface,
                                                      tabularNums: true,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${sessionManager.history[i].laneWarnings} jalur • ${sessionManager.history[i].fatigueWarnings} lelah',
                                                    style: AppTypography.bodyMd(
                                                      color: AppColors
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Text(
                                              SessionManager.formatDuration(
                                                sessionManager
                                                    .history[i]
                                                    .elapsed,
                                              ),
                                              style: AppTypography.labelMd(
                                                color: AppColors.primary,
                                                tabularNums: true,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                      ),
                      const SizedBox(height: AppSpacing.gutterLg),

                      // Return to Dashboard Pill CTA
                      GlowingMintButton(
                        label: 'Kembali ke Beranda',
                        icon: Icons.home_rounded,
                        height: 50,
                        onPressed: onReturnToDashboard,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static Color _dotColorFor(SessionEventType type) {
    switch (type) {
      case SessionEventType.started:
        return AppColors.primary;
      case SessionEventType.laneWarning:
        return AppColors.warning;
      case SessionEventType.fatigueWarning:
        return AppColors.error;
      case SessionEventType.stopped:
        return AppColors.onSurfaceVariant;
    }
  }
}

class _WarningCountCard extends StatelessWidget {
  const _WarningCountCard({
    required this.label,
    required this.count,
    required this.badgeLabel,
    required this.badgeBg,
    required this.badgeFg,
  });

  final String label;
  final String count;
  final String badgeLabel;
  final Color badgeBg;
  final Color badgeFg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.gutterMd),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.labelMd(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.gutterXs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                count,
                style: AppTypography.displayLg(
                  color: AppColors.onSurface,
                  tabularNums: true,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.gutterSm,
                  vertical: AppSpacing.gutterXs,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Text(
                  badgeLabel,
                  style: AppTypography.labelMd(color: badgeFg),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.dotColor,
    required this.label,
    required this.time,
  });

  final Color dotColor;
  final String label;
  final String time;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.gutterMd),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.gutterSm),
                Expanded(
                  child: Text(
                    label,
                    style: AppTypography.bodyMd(color: AppColors.onSurface),
                  ),
                ),
              ],
            ),
          ),
          Text(
            time,
            style: AppTypography.labelMd(
              color: AppColors.onSurfaceVariant,
              tabularNums: true,
            ),
          ),
        ],
      ),
    );
  }
}
