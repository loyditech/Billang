import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'features/auth/onboarding.dart';
import 'features/auth/update_password_screen.dart';
import 'features/reminders/reminder_notifications.dart';
import 'features/rooms/room_setup.dart';
import './core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (url.isNotEmpty && key.isNotEmpty) {
    await Supabase.initialize(url: url, publishableKey: key);
  }
  runApp(
    MyApp(
      client: url.isNotEmpty && key.isNotEmpty
          ? Supabase.instance.client
          : null,
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({this.client, super.key});

  final SupabaseClient? client;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  StreamSubscription<AuthState>? _authSubscription;

  bool _recoveringPassword = false;

  SupabaseClient? get client => widget.client;

  @override
  void initState() {
    super.initState();

    _authSubscription = client?.auth.onAuthStateChange.listen(
      _handleAuthState,
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Authentication stream error.');
      },
    );
  }

  void _handleAuthState(AuthState state) {
    if (!mounted) return;

    if (state.event == AuthChangeEvent.passwordRecovery) {
      setState(() {
        _recoveringPassword = true;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_recoveringPassword) return;

        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      });

      return;
    }

    if (state.event == AuthChangeEvent.signedOut) {
      if (supportsPhoneReminders) {
        unawaited(
          reminderChannel.invokeMethod<void>('clear').catchError((
            Object error,
          ) {
            debugPrint('Could not clear scheduled Billie reminders.');
          }),
        );
      }
      setState(() {
        _recoveringPassword = false;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      });

      return;
    }

    if (state.event == AuthChangeEvent.signedIn &&
        state.session != null &&
        !_recoveringPassword) {
      setState(() {});

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _recoveringPassword) return;

        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      });

      return;
    }

    setState(() {});
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Widget _buildHome() {
    final backend = client;

    if (backend == null) {
      return const WelcomeScreen();
    }

    if (_recoveringPassword && backend.auth.currentSession != null) {
      return UpdatePasswordScreen(client: backend);
    }

    final user = backend.auth.currentUser;

    if (backend.auth.currentSession == null || user == null) {
      return WelcomeScreen(client: backend);
    }

    return RoomSetup(key: ValueKey(user.id), client: backend);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Billang',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: BillangColors.cream,
        colorScheme: ColorScheme.fromSeed(seedColor: BillangColors.teal),
        textTheme: ThemeData.light().textTheme.apply(
          bodyColor: BillangColors.ink,
          displayColor: BillangColors.ink,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFFFFDFA),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Color(0xFFB7A99F)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: BillangColors.teal, width: 2),
          ),
        ),
      ),
      home: _buildHome(),
    );
  }
}