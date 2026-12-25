import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

enum NavTab { home, monitoring, history, settings }

class FloatingBottomNav extends StatelessWidget {
  const FloatingBottomNav({
    super.key,
    required this.activeTab,
    required this.onTabSelected,
  });

  final NavTab activeTab;
  final ValueChanged<NavTab> onTabSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutterMd,
        AppSpacing.gutterXs,
        AppSpacing.gutterMd,
        AppSpacing.gutterSm,
      ),
      child: SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.gutterSm,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFF101922).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: _NavItem(
                  label: 'Beranda',
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  selected: activeTab == NavTab.home,
                  onTap: () => onTabSelected(NavTab.home),
                ),
              ),
              Expanded(
                child: _NavItem(
                  label: 'Pantau',
                  icon: Icons.videocam_outlined,
                  activeIcon: Icons.videocam_rounded,
                  selected: activeTab == NavTab.monitoring,
                  onTap: () => onTabSelected(NavTab.monitoring),
                ),
              ),
              Expanded(
                child: _NavItem(
                  label: 'Riwayat',
                  icon: Icons.access_time_rounded,
                  activeIcon: Icons.access_time_filled_rounded,
                  selected: activeTab == NavTab.history,
                  onTap: () => onTabSelected(NavTab.history),
                ),
              ),
              Expanded(
                child: _NavItem(
                  label: 'Pengaturan',
                  icon: Icons.settings_outlined,
                  activeIcon: Icons.settings_rounded,
                  selected: activeTab == NavTab.settings,
                  onTap: () => onTabSelected(NavTab.settings),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.primary : AppColors.onSurfaceVariant;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.gutterXs,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          gradient: selected
              ? RadialGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.16),
                    Colors.transparent,
                  ],
                  radius: 0.9,
                )
              : null,
          borderRadius: BorderRadius.circular(AppRadius.full),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? activeIcon : icon, size: 22, color: fg),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: AppTypography.labelMd(color: fg).copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: selected ? 20 : 0,
              height: 2.5,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(AppRadius.full),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
