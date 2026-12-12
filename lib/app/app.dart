import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/router.dart';
import 'package:simpleshare/app/theme/app_theme.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/features/sending/presentation/send_selection_provider.dart';
import 'package:simpleshare/l10n/app_localizations.dart';

class SimpleShareApp extends ConsumerStatefulWidget {
  const SimpleShareApp({super.key});

  @override
  ConsumerState<SimpleShareApp> createState() => _SimpleShareAppState();
}

class _SimpleShareAppState extends ConsumerState<SimpleShareApp> {
  late final AppLifecycleListener _lifecycleListener;
  static const MethodChannel _networkChannel = MethodChannel(
    'com.simpleshare/network_platform',
  );

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onStateChange: (lifecycleState) {
        unawaited(
          ref
              .read(localSessionProvider.notifier)
              .handleLifecycleChange(lifecycleState),
        );
      },
      onExitRequested: _handleExitRequested,
    );

    _setupIncomingShareBridge();
  }

  Future<AppExitResponse> _handleExitRequested() async {
    final activeTransferring = ref
        .read(transferManagerProvider)
        .currentState
        .activeSessions
        .any((s) => s.status == TransferSessionStatus.transferring);
    if (!activeTransferring || !mounted) {
      return AppExitResponse.exit;
    }

    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Transfer in Progress'),
        content: const Text(
          'Closing SimpleShare now will interrupt active file transfers. Exit anyway?',
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Transferring'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Exit'),
          ),
        ],
      ),
    );
    return (shouldExit ?? false)
        ? AppExitResponse.exit
        : AppExitResponse.cancel;
  }

  void _setupIncomingShareBridge() {
    if (!ref.read(platformInfoProvider).isAndroid) return;

    _networkChannel.setMethodCallHandler((call) async {
      if (call.method == 'onIncomingShare' && call.arguments is Map) {
        _applyIncomingSharePayload(
          Map<String, dynamic>.from(call.arguments as Map),
        );
      }
    });

    Future<void>.microtask(() async {
      final initial = await ref
          .read(androidShareHelperProvider)
          .getPendingIncomingShare();
      if (initial != null && mounted) {
        _applyIncomingSharePayload(initial);
      }
    });
  }

  void _applyIncomingSharePayload(Map<String, dynamic> payload) {
    final rawFiles = payload['files'] as List<dynamic>?;
    if (rawFiles != null && rawFiles.isNotEmpty) {
      ref.read(sendSelectionProvider.notifier).addAndroidSharedFiles(rawFiles);
    }
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Watch localSessionProvider at the root so the local HTTP server and
    // discovery lifecycle start cleanly on app launch.
    ref.watch(localSessionProvider);
    final localeCode = ref.watch(
      transferSettingsProvider.select((s) => s.localeCode),
    );
    final themeSetting = ref.watch(
      transferSettingsProvider.select((s) => s.themeMode),
    );
    final Locale? resolvedLocale = switch (localeCode) {
      'en' => const Locale('en'),
      'hi' => const Locale('hi'),
      _ => null,
    };
    final ThemeMode resolvedThemeMode = switch (themeSetting) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: resolvedThemeMode,
      locale: resolvedLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final currentScale = mq.textScaler.scale(1.0);
        final clampedScale = currentScale.clamp(0.85, 1.15);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(clampedScale)),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const AppShell(),
    );
  }
}
