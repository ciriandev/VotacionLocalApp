import 'package:flutter/material.dart';

import 'screens/master_screen.dart';
import 'screens/role_selection_screen.dart';
import 'screens/voter_screen.dart';

void main() {
  runApp(const VotacionApp());
}

class VotacionApp extends StatelessWidget {
  const VotacionApp({super.key});

  static ThemeData _tema(Brightness brillo) {
    final esquema = ColorScheme.fromSeed(
      seedColor: Colors.indigo,
      brightness: brillo,
    );
    return ThemeData(
      colorScheme: esquema,
      useMaterial3: true,
      appBarTheme: const AppBarTheme(centerTitle: true),
      cardTheme: CardThemeData(
        elevation: 0,
        color: esquema.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Votación Local',
      debugShowCheckedModeBanner: false,
      theme: _tema(Brightness.light),
      darkTheme: _tema(Brightness.dark),
      initialRoute: '/',
      routes: {
        '/': (context) => const RoleSelectionScreen(),
        '/master': (context) => const MasterScreen(),
        '/voter': (context) => const VoterScreen(),
      },
    );
  }
}
