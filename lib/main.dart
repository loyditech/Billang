import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'features/auth/onboarding.dart';
import 'features/rooms/room_setup.dart';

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

class MyApp extends StatelessWidget {
  const MyApp({this.client, super.key});
  final SupabaseClient? client;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Billang',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: cream,
      colorScheme: ColorScheme.fromSeed(seedColor: teal),
      textTheme: ThemeData.light().textTheme.apply(
        bodyColor: ink,
        displayColor: ink,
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
          borderSide: const BorderSide(color: teal, width: 2),
        ),
      ),
    ),
    home: client == null
        ? const WelcomeScreen()
        : StreamBuilder<AuthState>(
            stream: client!.auth.onAuthStateChange,
            builder: (_, state) => client!.auth.currentSession == null
                ? WelcomeScreen(client: client)
                : RoomSetup(
                    key: ValueKey(client!.auth.currentUser!.id),
                    client: client!,
                  ),
          ),
  );
}
