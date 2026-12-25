import 'package:material_ui/material_ui.dart';
import '../services/session_manager.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_components.dart';
import '../widgets/lane_guard_logo.dart';

class HomeDashboardScreen extends StatelessWidget {
  const HomeDashboardScreen({
    super.key,
    required this.sessionManager,
    required this.onStartMonitoring,
    required this.onViewSummary,
  });

  final SessionManager sessionManager;
  final VoidCallback onStartMonitoring;
  final VoidCallback onViewSummary;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: AppSpacing.gutterMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Seamless Hero Header + "Semua Sistem Siap" Card over Highway Backdrop
            Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/hero_highway.jpg',
                    fit: BoxFit.cover,
                    alignment: Alignment.centerRight,
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFF0B1218).withValues(alpha: 0.55),
                          Colors.transparent,
                          const Color(0xFF0E171F).withValues(alpha: 0.96),
                        ],
                        stops: const [0.0, 0.55, 1.0],
                      ),
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.pageMargin,
                        AppSpacing.gutterMd,
                        AppSpacing.pageMargin,
                        AppSpacing.gutterMd,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const LaneGuardLogo(size: 46),
                                const SizedBox(width: AppSpacing.gutterSm + 4),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'LaneGuard',
                                        style: AppTypography.headlineLg(
                                          color: AppColors.onBackground,
                                        ),
                                      ),
                                      Text(
                                        'Sistem Keamanan Pengemudi',
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.bodyMd(
                                          color: const Color(0xFFB6C3CE),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.gutterSm),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFB5CFC1,
                              ).withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(
                                AppRadius.full,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.25,
                                  ),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF47A718),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  'Aktif',
                                  style: AppTypography.labelMd(
                                    color: const Color(0xFF0D1E13),
                                  ).copyWith(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Hero "Semua Sistem Siap" Translucent Glass Card
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.pageMargin,
                        0,
                        AppSpacing.pageMargin,
                        AppSpacing.gutterMd,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              const Color(0xFF0B151B).withValues(alpha: 0.65),
                              const Color(0xFF0B151B).withValues(alpha: 0.20),
                              Colors.transparent,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(
                              0xFF8CF7A1,
                            ).withValues(alpha: 0.55),
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    AppColors.primary.withValues(alpha: 0.35),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.verified_user_outlined,
                                size: 42,
                                color: Color(0xFF9DF8A8),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Semua Sistem Siap',
                              style: AppTypography.headlineMd(
                                color: AppColors.onBackground,
                              ),
                            ),
                            const SizedBox(height: 8),
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    width: 2.5,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF8CF7A1),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Selamat pagi. Pasang ponsel dengan pandangan jelas ke kaca depan dan kabin sebelum mulai.',
                                      style: AppTypography.bodyMd(
                                        color: const Color(0xFFE2E8F0),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // Lower Sections
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.pageMargin,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [

                  // Active Subsystems Section
                  SectionTitleBar(
                    title: 'Subsistem Aktif',
                    trailing: GestureDetector(
                      onTap: onStartMonitoring,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(AppRadius.full),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Detail',
                              style: AppTypography.labelMd(
                                color: AppColors.onBackground,
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: AppColors.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  GestureDetector(
                    onTap: onStartMonitoring,
                    child: const _SubsystemCard(
                      useLaneLogo: true,
                      icon: Icons.add_road_rounded,
                      title: 'Pemantauan Jalur',
                      subtitle: 'Kamera belakang • Marka jalan',
                      statusLabel: 'Siaga',
                    ),
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: onStartMonitoring,
                    child: const _SubsystemCard(
                      useLaneLogo: false,
                      icon: Icons.visibility_outlined,
                      title: 'Pemantauan Pengemudi',
                      subtitle: 'Kamera depan • Mata & kantuk',
                      statusLabel: 'Siaga',
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Last Session Section
                  SectionTitleBar(
                    title: 'Sesi Terakhir',
                    trailing: GestureDetector(
                      onTap: onViewSummary,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Lihat Ringkasan',
                            style: AppTypography.labelMd(
                              color: AppColors.onBackground,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 15,
                            color: AppColors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  GestureDetector(
                    onTap: onViewSummary,
                    child: GlassCard(
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.primary.withValues(alpha: 0.12),
                              border: Border.all(
                                color: AppColors.primary.withValues(alpha: 0.65),
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.schedule_rounded,
                              size: 22,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: ListenableBuilder(
                              listenable: sessionManager,
                              builder: (context, _) => Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    sessionManager.shortSummaryTitle,
                                    style: AppTypography.titleMd(
                                      color: AppColors.onSurface,
                                      tabularNums: true,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.directions_car_rounded,
                                        size: 14,
                                        color: AppColors.error,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          sessionManager.shortSummarySubtitle,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.bodyMd(
                                            color: AppColors.onSurfaceVariant,
                                            tabularNums: true,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Container(
                            height: 32,
                            width: 1,
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                          const _SignalBarsIcon(),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Glowing Mint Primary CTA
                  GlowingMintButton(
                    label: 'Mulai Pemantauan',
                    icon: Icons.play_arrow_rounded,
                    onPressed: onStartMonitoring,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubsystemCard extends StatelessWidget {
  const _SubsystemCard({
    required this.useLaneLogo,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.statusLabel,
  });

  final bool useLaneLogo;
  final IconData icon;
  final String title;
  final String subtitle;
  final String statusLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF22303E).withValues(alpha: 0.90),
            const Color(0xFF121B23).withValues(alpha: 0.95),
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 1,
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _CardRoadLinesPainter()),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (useLaneLogo)
                      const LaneGuardLogo(size: 52)
                    else
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF23303E), Color(0xFF151E27)],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(icon, size: 26, color: AppColors.primary),
                      ),
                    Positioned(
                      right: -3,
                      bottom: -3,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF131C24),
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 11,
                          color: AppColors.onPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTypography.titleMd(color: AppColors.onSurface),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyMd(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        statusLabel,
                        style: AppTypography.labelMd(
                          color: AppColors.onBackground,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SignalBarsIcon extends StatelessWidget {
  const _SignalBarsIcon();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _bar(9),
        const SizedBox(width: 3),
        _bar(15),
        const SizedBox(width: 3),
        _bar(21),
      ],
    );
  }

  Widget _bar(double h) {
    return Container(
      width: 5,
      height: h,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(2.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.4),
            blurRadius: 6,
          ),
        ],
      ),
    );
  }
}

class _CardRoadLinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.62, size.height)
        ..quadraticBezierTo(
          size.width * 0.78,
          size.height * 0.65,
          size.width,
          size.height * 0.52,
        ),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.74, size.height)
        ..quadraticBezierTo(
          size.width * 0.86,
          size.height * 0.76,
          size.width,
          size.height * 0.68,
        ),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
