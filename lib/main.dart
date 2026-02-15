import 'package:flutter/material.dart';

import 'screens/login_screen.dart';
import 'screens/onboarding/country_select_screen.dart';
import 'services/app_state_service.dart';
import 'services/notification_service.dart';
import 'services/debug_logger.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize debug logger
  await DebugLogger.instance.initialize();
  await DebugLogger.instance.log('APP_START', 'Application started', data: {
    'timestamp': DateTime.now().toIso8601String(),
  });
  
  runApp(const FinPulseApp());
}

class FinPulseApp extends StatelessWidget {
  const FinPulseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FinPulse',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const _AppStart(),
    );
  }
}

/// Shows Welcome (onboarding) or Login based on Gemini key verified state.
class _AppStart extends StatefulWidget {
  const _AppStart();

  @override
  State<_AppStart> createState() => _AppStartState();
}

class _AppStartState extends State<_AppStart> {
  final AppStateService _appState = AppStateService();
  final NotificationService _notificationService = NotificationService();
  bool _loading = true;
  bool _showOnboarding = true;

  @override
  void initState() {
    super.initState();
    _checkState();
  }

  Future<void> _checkState() async {
    await DebugLogger.instance.logOnboarding('Checking app state');
    await _notificationService.initialize();
    final show = await _appState.shouldShowOnboarding();
    await DebugLogger.instance.logOnboarding('App state check complete', data: {
      'show_onboarding': show,
    });
    if (mounted) {
      setState(() {
        _showOnboarding = show;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
      );
    }
    return _showOnboarding ? const CountrySelectScreen() : const LoginScreen();
  }
}
