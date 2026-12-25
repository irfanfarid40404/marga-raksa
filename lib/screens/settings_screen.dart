import 'package:material_ui/material_ui.dart';
import '../services/alert_feedback_service.dart';
import '../services/app_settings.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_components.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.appSettings});

  final AppSettings appSettings;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _cameraGranted = true;

  @override
  void initState() {
    super.initState();
    _refreshCameraPermission();
  }

  Future<void> _refreshCameraPermission() async {
    final granted = await widget.appSettings.checkCameraPermission();
    if (mounted) setState(() => _cameraGranted = granted);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appSettings,
      builder: (context, _) {
        final settings = widget.appSettings;
        return SafeArea(
          bottom: false,
          child: SingleChildScrollView(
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
                    'Pengaturan',
                    style: AppTypography.headlineMd(
                      color: AppColors.onBackground,
                    ),
                  ),
                  Text(
                    'Peringatan, umpan balik, dan izin kamera',
                    style: AppTypography.bodyMd(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),

            // Main Settings Content
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.pageMargin,
                vertical: AppSpacing.gutterSm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Detection Alerts
                  const SectionTitleBar(title: 'Peringatan Deteksi'),
                  const SizedBox(height: AppSpacing.gutterSm),
                  GlassCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _ToggleRow(
                          title: 'Peringatan Keluar Jalur',
                          subtitle: 'Beri peringatan saat melewati garis marka',
                          value: settings.laneDepartureAlert,
                          onChanged: settings.setLaneDepartureAlert,
                        ),
                        Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                        _ToggleRow(
                          title: 'Peringatan Kelelahan',
                          subtitle: 'Deteksi mata tertutup lama dan menguap',
                          value: settings.fatigueAlert,
                          onChanged: settings.setFatigueAlert,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.gutterMd),

                  // Alert Output & Sensitivity
                  const SectionTitleBar(title: 'Output & Sensitivitas'),
                  const SizedBox(height: AppSpacing.gutterSm),
                  GlassCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _ToggleRow(
                          title: 'Peringatan Suara',
                          subtitle: 'Bunyi alarm saat bahaya terdeteksi',
                          value: settings.audioWarning,
                          onChanged: settings.setAudioWarning,
                        ),
                        Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                        _ToggleRow(
                          title: 'Peringatan Getar',
                          subtitle: 'Getar perangkat saat peringatan aktif',
                          value: settings.vibrationAlerts,
                          onChanged: settings.setVibrationAlerts,
                        ),
                        Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.gutterMd),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Sensitivitas Peringatan',
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.titleMd(
                                        color: AppColors.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.gutterSm),
                                  Text(
                                    settings.sensitivity,
                                    style: AppTypography.labelMd(
                                      color: AppColors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.gutterSm),
                              Row(
                                children: [
                                  for (final level in [
                                    'Rendah',
                                    'Standar',
                                    'Tinggi',
                                  ]) ...[
                                    if (level != 'Rendah')
                                      const SizedBox(
                                        width: AppSpacing.gutterXs,
                                      ),
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: () =>
                                            settings.setSensitivity(level),
                                        child: Container(
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color:
                                                settings.sensitivity == level
                                                ? AppColors.inverseSurface
                                                : AppColors.surface,
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.full,
                                            ),
                                            border:
                                                settings.sensitivity == level
                                                ? null
                                                : Border.all(
                                                    color: AppColors
                                                        .outlineVariant,
                                                  ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            level,
                                            style: AppTypography.labelMd(
                                              color:
                                                  settings.sensitivity == level
                                                  ? AppColors.inverseOnSurface
                                                  : AppColors.onSurface,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: AppSpacing.gutterSm),
                              SizedBox(
                                width: double.infinity,
                                height: 38,
                                child: OutlinedButton.icon(
                                  onPressed: () =>
                                      AlertFeedbackService.triggerLaneAlert(
                                        settings,
                                      ),
                                  icon: const Icon(
                                    Icons.volume_up_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    'Tes Suara & Getar Peringatan',
                                    style: AppTypography.labelMd(
                                      color: AppColors.onSurface,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(
                                      color: AppColors.outlineVariant,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.gutterMd),

                  // System
                  const SectionTitleBar(title: 'Sistem'),
                  const SizedBox(height: AppSpacing.gutterSm),
                  GlassCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.gutterMd),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Izin Kamera',
                                      style: AppTypography.titleMd(
                                        color: AppColors.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.gutterXs),
                                    Text(
                                      'Kamera Belakang & Depan',
                                      style: AppTypography.bodyMd(
                                        color: AppColors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpacing.gutterSm),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.gutterMd,
                                  vertical: AppSpacing.gutterXs,
                                ),
                                decoration: BoxDecoration(
                                  color: _cameraGranted
                                      ? AppColors.primaryContainer
                                      : AppColors.errorContainer,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.full,
                                  ),
                                ),
                                child: Text(
                                  _cameraGranted ? 'Diizinkan' : 'Belum Izin',
                                  style: AppTypography.labelMd(
                                    color: _cameraGranted
                                        ? AppColors.onPrimaryContainer
                                        : AppColors.onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(
                          height: 1,
                          color: AppColors.outlineVariant,
                        ),
                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.gutterMd),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Tentang LaneGuard',
                                    style: AppTypography.titleMd(
                                      color: AppColors.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.gutterXs),
                                  Text(
                                    'Versi Android v2.4.1',
                                    style: AppTypography.bodyMd(
                                      color: AppColors.onSurfaceVariant,
                                      tabularNums: true,
                                    ),
                                  ),
                                ],
                              ),
                              const Icon(
                                Icons.info_outline_rounded,
                                size: 20,
                                color: AppColors.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
      },
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.gutterMd),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: subtitle != null ? 48 : 44),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: AppTypography.titleMd(color: AppColors.onSurface),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: AppSpacing.gutterXs),
                      Text(
                        subtitle!,
                        style: AppTypography.bodyMd(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.gutterMd),
              _PillSwitch(value: value),
            ],
          ),
        ),
      ),
    );
  }
}

class _PillSwitch extends StatelessWidget {
  const _PillSwitch({required this.value});
  final bool value;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      width: 48,
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: value
            ? AppColors.primary.withValues(alpha: 0.25)
            : AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppRadius.full),
        border: Border.all(
          color: value ? AppColors.primary : AppColors.outline,
        ),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: value ? AppColors.primary : AppColors.onSurfaceVariant,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
