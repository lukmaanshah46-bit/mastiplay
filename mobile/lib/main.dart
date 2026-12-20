import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..bootstrap(),
      child: const MastiPlayApp(),
    ),
  );
}

class MastiPlayApp extends StatelessWidget {
  const MastiPlayApp({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final active = app.activeTheme;

    return MaterialApp(
      title: app.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: active.isDark ? Brightness.dark : Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: active.primary,
          secondary: active.secondary,
          brightness: active.isDark ? Brightness.dark : Brightness.light,
        ),
        scaffoldBackgroundColor: active.background,
        useMaterial3: true,
      ),
      home: app.user == null ? const AuthScreen() : const HomeShell(),
    );
  }
}
