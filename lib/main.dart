import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'screens/driver_monitoring_screen.dart';
import 'screens/home_dashboard_screen.dart';
import 'screens/live_monitoring_screen.dart';
import 'screens/monitoring_summary_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/warning_interface_screen.dart';
import 'services/app_settings.dart';
import 'services/session_manager.dart';
import 'theme/app_theme.dart';
import 'widgets/floating_bottom_nav.dart';
import 'widgets/glass_components.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const MargaRaksaApp());
}

enum MonitoringSubView { live, driver, warnings }

class MargaRaksaApp extends StatelessWidget {
  const MargaRaksaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LaneGuard — MargaRaksa',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const LaneGuardShell(),
    );
  }
}

class LaneGuardShell extends StatefulWidget {
  const LaneGuardShell({super.key});

  @override
  State<LaneGuardShell> createState() => _LaneGuardShellState();
}

class _LaneGuardShellState extends State<LaneGuardShell> {
  final SessionManager _sessionManager = SessionManager();
  final AppSettings _appSettings = AppSettings();
  NavTab _activeTab = NavTab.home;
  MonitoringSubView _monitoringSubView = MonitoringSubView.live;
  MonitoringSubView _previousMonitoringSubView = MonitoringSubView.live;

  @override
  void initState() {
    super.initState();
    _appSettings.load();
    _sessionManager.loadHistory();
  }

  @override
  void dispose() {
    _sessionManager.dispose();
    _appSettings.dispose();
    super.dispose();
  }

  void _selectTab(NavTab tab) {
    setState(() {
      _activeTab = tab;
      if (tab == NavTab.monitoring) {
        if (!_sessionManager.isRunning) {
          _sessionManager.startSession();
        }
        if (_monitoringSubView == MonitoringSubView.warnings) {
          _monitoringSubView = MonitoringSubView.live;
        }
      }
    });
  }

  void _openWarnings(MonitoringSubView fromView) {
    setState(() {
      _previousMonitoringSubView = fromView;
      _activeTab = NavTab.monitoring;
      _monitoringSubView = MonitoringSubView.warnings;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: GlassScaffoldBackground(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isLandscape ? double.infinity : 430,
            ),
            child: Column(
              children: [
                Expanded(child: _buildBody()),
                FloatingBottomNav(
                  activeTab: _activeTab,
                  onTabSelected: _selectTab,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_activeTab) {
      case NavTab.home:
        return HomeDashboardScreen(
          sessionManager: _sessionManager,
          onStartMonitoring: () {
            _sessionManager.startSession();
            setState(() {
              _activeTab = NavTab.monitoring;
              _monitoringSubView = MonitoringSubView.live;
            });
          },
          onViewSummary: () => _selectTab(NavTab.history),
        );
      case NavTab.monitoring:
        switch (_monitoringSubView) {
          case MonitoringSubView.live:
            return LiveMonitoringScreen(
              sessionManager: _sessionManager,
              appSettings: _appSettings,
              onSwitchToDriver: () => setState(
                () => _monitoringSubView = MonitoringSubView.driver,
              ),
              onStop: () {
                _sessionManager.stopSession();
                _selectTab(NavTab.history);
              },
              onPreviewWarnings: () => _openWarnings(MonitoringSubView.live),
            );
          case MonitoringSubView.driver:
            return DriverMonitoringScreen(
              sessionManager: _sessionManager,
              appSettings: _appSettings,
              onSwitchToRoad: () => setState(
                () => _monitoringSubView = MonitoringSubView.live,
              ),
              onViewAlertStates: () =>
                  _openWarnings(MonitoringSubView.driver),
            );
          case MonitoringSubView.warnings:
            return WarningInterfaceScreen(
              onBack: () => setState(
                () => _monitoringSubView = _previousMonitoringSubView,
              ),
            );
        }
      case NavTab.history:
        return MonitoringSummaryScreen(
          sessionManager: _sessionManager,
          onReturnToDashboard: () => _selectTab(NavTab.home),
        );
      case NavTab.settings:
        return SettingsScreen(appSettings: _appSettings);
    }
  }
}
