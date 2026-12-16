import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'screens/key_entry_screen.dart';
import 'services/sumi_controller.dart';
import 'theme/sumi_colors.dart';
import 'widgets/snowfall_layer.dart';
import 'widgets/sumi_logo.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SumiApp());
}

class SumiApp extends StatefulWidget {
  const SumiApp({super.key});

  @override
  State<SumiApp> createState() => _SumiAppState();
}

class _SumiAppState extends State<SumiApp> {
  late final SumiController _controller;

  @override
  void initState() {
    super.initState();
    _controller = SumiController();
    unawaited(_controller.initialize());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _buildRoot() {
    if (_controller.initializing) {
      return const WinterScaffold(
        snowEnabled: true,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SumiLogo(),
              SizedBox(height: 28),
              SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  color: SumiColors.primary,
                  strokeWidth: 2.6,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_controller.initializationError != null) {
      return WinterScaffold(
        snowEnabled: true,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SumiLogo(),
                  const SizedBox(height: 24),
                  const Text(
                    'Не удалось запустить Sumi',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: SumiColors.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _controller.initializationError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: SumiColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _controller.initialize,
                    style: FilledButton.styleFrom(
                      backgroundColor: SumiColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Повторить'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (!_controller.hasAccessKey) {
      return KeyEntryScreen(controller: _controller);
    }

    return SumiHomeScreen(controller: _controller);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: SumiColors.primary,
      brightness: Brightness.dark,
      surface: SumiColors.surface,
    );

    return MaterialApp(
      title: 'SumiVPN',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: SumiColors.background,
          systemNavigationBarIconBrightness: Brightness.light,
          systemNavigationBarDividerColor: Colors.transparent,
        ),
        child: child ?? const SizedBox.shrink(),
      ),
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: scheme,
        scaffoldBackgroundColor: SumiColors.background,
        canvasColor: SumiColors.background,
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          },
        ),
        fontFamily: 'Roboto',
        textTheme: const TextTheme(
          titleLarge: TextStyle(
            color: SumiColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
          titleMedium: TextStyle(
            color: SumiColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
          bodyMedium: TextStyle(color: SumiColors.textPrimary),
          bodySmall: TextStyle(color: SumiColors.textSecondary),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: SumiColors.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: SumiColors.divider),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: SumiColors.primary),
          ),
        ),
      ),
      home: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => _buildRoot(),
      ),
    );
  }
}
