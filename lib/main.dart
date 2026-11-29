import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/home_shell.dart';
import 'services/app_controller.dart';
import 'services/storage_service.dart';
import 'services/supabase_config.dart';
import 'services/supabase_repository.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final preferences = await SharedPreferences.getInstance();
  SupabaseRepository? remoteRepository;
  String? startupCloudError;

  if (SupabaseConfig.isConfigured) {
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.publishableKey,
      );
      remoteRepository = SupabaseRepository(Supabase.instance.client);
    } catch (error) {
      startupCloudError = 'Supabase başlatılamadı: $error';
    }
  } else {
    startupCloudError = SupabaseConfig.configurationError;
  }

  final controller = AppController(
    StorageService(preferences),
    remoteRepository: remoteRepository,
  );
  // Paint immediately from the last local cache. Cloud data is refreshed in
  // the background so Supabase/network latency never blocks the first frame.
  controller.loadCachedState();
  if (startupCloudError != null) controller.syncError = startupCloudError;

  runApp(KadroKurucuApp(controller: controller));

  if (remoteRepository != null) {
    unawaited(controller.syncInitialRemote());
  }
}

class KadroKurucuApp extends StatefulWidget {
  final AppController controller;

  const KadroKurucuApp({super.key, required this.controller});

  @override
  State<KadroKurucuApp> createState() => _KadroKurucuAppState();
}

class _KadroKurucuAppState extends State<KadroKurucuApp> {
  late bool _darkMode;

  @override
  void initState() {
    super.initState();
    _darkMode = widget.controller.darkMode;
    widget.controller.addListener(_handleControllerChange);
  }

  @override
  void didUpdateWidget(covariant KadroKurucuApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChange);
      _darkMode = widget.controller.darkMode;
      widget.controller.addListener(_handleControllerChange);
    }
  }

  void _handleControllerChange() {
    // Do not rebuild MaterialApp for player/match/Supabase changes while a
    // dialog is open. Recreating the app-level inherited widgets during an
    // active Overlay route can trigger Flutter's `_dependents.isEmpty`
    // assertion. MaterialApp only needs rebuilding when the theme changes.
    if (_darkMode == widget.controller.darkMode || !mounted) return;
    setState(() => _darkMode = widget.controller.darkMode);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KadroKurucu',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _darkMode ? ThemeMode.dark : ThemeMode.light,
      // Keep Navigator/Overlay/InheritedWidgets stable. Controller changes
      // rebuild only the application's home content.
      home: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) => HomeShell(controller: widget.controller),
      ),
    );
  }
}
