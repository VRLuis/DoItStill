import 'package:flutter/material.dart';

import 'main_shell.dart';

class DoRightNowApp extends StatelessWidget {
  const DoRightNowApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seedColor = Color(0xFF536B9A);

    return MaterialApp(
      title: 'DoRightNow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seedColor),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seedColor,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: const MainShell(),
    );
  }
}