import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/auth_service.dart';
import 'services/reminder_automation_service.dart';
import 'theme/vayu_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // Allow app startup even if .env is absent.
  }
  await AuthService.instance.init();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Colors.transparent),
  );
  runApp(const VayuApp());
}

enum _AppStage { welcome, auth, home }

class VayuApp extends StatefulWidget {
  final bool skipWelcome;

  const VayuApp({super.key, this.skipWelcome = false});

  @override
  State<VayuApp> createState() => _VayuAppState();
}

class _VayuAppState extends State<VayuApp> {
  bool _isDark = false; // Premium Light Mode by default
  late _AppStage _stage;
  StreamSubscription<AuthState>? _authSub;
  late String _reminderOwner;

  @override
  void initState() {
    super.initState();
    final alreadySignedIn =
        widget.skipWelcome || AuthService.instance.isSignedIn;
    _stage = alreadySignedIn ? _AppStage.home : _AppStage.welcome;
    _reminderOwner = AuthService.instance.storageUserKey;

    _authSub = AuthService.instance.onAuthStateChange.listen((data) {
      final currentOwner = AuthService.instance.storageUserKey;
      if (_reminderOwner != currentOwner) {
        unawaited(
          ReminderAutomationService.instance.cancelOwner(_reminderOwner),
        );
        _reminderOwner = currentOwner;
      }
      if (!mounted) return;
      if (data.session != null && _stage != _AppStage.home) {
        setState(() => _stage = _AppStage.home);
      } else if (data.event == AuthChangeEvent.signedOut &&
          _stage == _AppStage.home) {
        setState(() => _stage = _AppStage.welcome);
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  void _toggleTheme() => setState(() => _isDark = !_isDark);

  Future<void> _handleLogout() async {
    unawaited(ReminderAutomationService.instance.cancelOwner(_reminderOwner));
    await AuthService.instance.signOut();
    if (!mounted) return;
    setState(() => _stage = _AppStage.welcome);
  }

  @override
  Widget build(BuildContext context) {
    final Widget screen = switch (_stage) {
      _AppStage.welcome => WelcomeScreen(
        key: const ValueKey('welcome'),
        isDark: _isDark,
        onToggleTheme: _toggleTheme,
        onGetStarted: () => setState(() => _stage = _AppStage.auth),
      ),
      _AppStage.auth => AuthScreen(
        key: const ValueKey('auth'),
        isDark: _isDark,
        onToggleTheme: _toggleTheme,
        onBack: () => setState(() => _stage = _AppStage.welcome),
        onAuthenticated: () => setState(() => _stage = _AppStage.home),
      ),
      _AppStage.home => HomeScreen(
        key: ValueKey('home-${AuthService.instance.storageUserKey}'),
        isDark: _isDark,
        onToggleTheme: _toggleTheme,
        onLogout: _handleLogout,
      ),
    };

    return MaterialApp(
      title: 'V.A.Y.U',
      debugShowCheckedModeBanner: false,
      theme: VayuTheme.light(),
      darkTheme: VayuTheme.dark(),
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 340),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.97, end: 1.0).animate(animation),
              child: child,
            ),
          );
        },
        child: screen,
      ),
    );
  }
}
