import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

class WarningInterfaceScreen extends StatelessWidget {
  const WarningInterfaceScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: AppSpacing.gutterMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Floating Contextual Header
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageMargin,
                AppSpacing.gutterLg,
                AppSpacing.pageMargin,
                AppSpacing.gutterSm,
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: onBack,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.outlineVariant),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        size: 20,
                        color: AppColors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.gutterSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Antarmuka Peringatan',
                          style: AppTypography.headlineMd(
                            color: AppColors.onBackground,
                          ),
                        ),
                        Text(
                          'Tiga status peringatan sistem',
                          style: AppTypography.bodyMd(
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Main Content: Three Distinct Warning States
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.pageMargin,
                vertical: AppSpacing.gutterSm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // State A: Normal
                  _AlertStateSection(
                    stateLabel: 'STATUS A — NORMAL',
                    badgeLabel: 'Normal',
                    badgeBg: AppColors.primaryContainer,
                    badgeFg: AppColors.onPrimaryContainer,
                    bannerBg: AppColors.primaryContainer,
                    bannerBorder: AppColors.primary,
                    iconCircleBg: AppColors.primary,
                    iconColor: AppColors.onPrimary,
                    icon: Icons.check_circle_rounded,
                    title: 'Kondisi Mengemudi Normal',
                    subtitle: 'Kendaraan berada di tengah jalur. Pengemudi waspada.',
                    textColor: AppColors.onPrimaryContainer,
                    subtitleStyle: AppTypography.bodyMd(
                      color: AppColors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.gutterMd),

                  // State B: Lane Departure
                  _AlertStateSection(
                    stateLabel: 'STATUS B — KELUAR JALUR',
                    badgeLabel: 'Kuning',
                    badgeBg: AppColors.warningContainer,
                    badgeFg: AppColors.onWarningContainer,
                    bannerBg: AppColors.warningContainer,
                    bannerBorder: AppColors.warning,
                    iconCircleBg: AppColors.warning,
                    iconColor: AppColors.onWarning,
                    icon: Icons.warning_rounded,
                    title: 'Keluar Jalur Terdeteksi',
                    subtitle: 'Kendaraan bergeser melewati batas marka kanan.',
                    textColor: AppColors.onWarningContainer,
                    subtitleStyle: AppTypography.bodyMd(
                      color: AppColors.onWarningContainer,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.gutterMd),

                  // State C: Driver Fatigue
                  _AlertStateSection(
                    stateLabel: 'STATUS C — KELELAHAN PENGEMUDI',
                    badgeLabel: 'Kritis',
                    badgeBg: AppColors.errorContainer,
                    badgeFg: AppColors.onErrorContainer,
                    bannerBg: AppColors.errorContainer,
                    bannerBorder: AppColors.error,
                    iconCircleBg: AppColors.error,
                    iconColor: AppColors.onError,
                    icon: Icons.error_rounded,
                    title: 'Tanda Kelelahan Pengemudi Terdeteksi',
                    subtitle: 'Pertimbangkan untuk beristirahat sejenak.',
                    textColor: AppColors.onErrorContainer,
                    subtitleStyle: AppTypography.titleMd(
                      color: AppColors.onErrorContainer,
                    ),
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

class _AlertStateSection extends StatelessWidget {
  const _AlertStateSection({
    required this.stateLabel,
    required this.badgeLabel,
    required this.badgeBg,
    required this.badgeFg,
    required this.bannerBg,
    this.bannerBorder,
    required this.iconCircleBg,
    required this.iconColor,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.textColor,
    required this.subtitleStyle,
  });

  final String stateLabel;
  final String badgeLabel;
  final Color badgeBg;
  final Color badgeFg;
  final Color bannerBg;
  final Color? bannerBorder;
  final Color iconCircleBg;
  final Color iconColor;
  final IconData icon;
  final String title;
  final String subtitle;
  final Color textColor;
  final TextStyle subtitleStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                stateLabel,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelMd(
                  color: AppColors.onSurfaceVariant,
                ).copyWith(letterSpacing: 0.8),
              ),
            ),
            const SizedBox(width: AppSpacing.gutterSm),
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
        const SizedBox(height: AppSpacing.gutterXs),
        Container(
          padding: const EdgeInsets.all(AppSpacing.gutterMd),
          decoration: BoxDecoration(
            color: bannerBg,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: bannerBorder != null
                ? Border.all(color: bannerBorder!)
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconCircleBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 24, color: iconColor),
              ),
              const SizedBox(width: AppSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.titleLg(color: textColor)),
                    const SizedBox(height: AppSpacing.gutterXs),
                    Text(subtitle, style: subtitleStyle),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
