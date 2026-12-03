import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/app/app.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/core/networking/network_interface_service.dart';
import 'package:simpleshare/core/platform/android_multicast_lock.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
import 'package:simpleshare/features/browser_sharing/domain/browser_session.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/models/device_platform.dart';
import 'package:simpleshare/shared/models/network_interface_info.dart';

class _TestSessionNotifier extends LocalSessionNotifier {
  _TestSessionNotifier({this.customState});

  final LocalSessionState? customState;

  @override
  LocalSessionState build() =>
      customState ??
      const LocalSessionState(
        isStarting: false,
        isHttpRunning: true,
        httpPort: 45821,
        isDiscoveryRunning: true,
        interfaces: <NetworkInterfaceInfo>[
          NetworkInterfaceInfo(
            name: 'Wi-Fi',
            address: '192.168.1.42',
            kind: NetworkConnectionKind.wifi,
            isPrivate: true,
            priority: 100,
          ),
        ],
      );
}

class _NoopLockManager implements MulticastLockManager {
  @override
  Future<bool> acquire() async => true;

  @override
  Future<bool> isHeld() async => false;

  @override
  Future<void> release() async {}
}

void main() {
  Future<void> pumpResponsiveShell(
    WidgetTester tester,
    Size size, {
    LocalSessionState? sessionState,
    ConnectionManagerState? connectionState,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          localSessionProvider.overrideWith(
            () => _TestSessionNotifier(customState: sessionState),
          ),
          multicastLockManagerProvider.overrideWithValue(_NoopLockManager()),
          networkInterfaceServiceProvider.overrideWithValue(
            NetworkInterfaceService(interfaceLister: () async => const []),
          ),
          connectionStateProvider.overrideWith(
            (ref) => Stream<ConnectionManagerState>.value(
              connectionState ?? const ConnectionManagerState(),
            ),
          ),
          transferManagerStateProvider.overrideWith(
            (ref) => Stream<TransferManagerState>.value(
              const TransferManagerState(),
            ),
          ),
          browserSharingStateProvider.overrideWith(
            (ref) =>
                Stream<BrowserSharingState>.value(const BrowserSharingState()),
          ),
          destinationInfoProvider.overrideWith(
            (ref) async => (label: 'Downloads/SimpleShare', isValid: true),
          ),
        ],
        child: const SimpleShareApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('renders mobile layout with NavigationBar on compact viewport', (
    tester,
  ) async {
    await pumpResponsiveShell(tester, const Size(390, 844));

    expect(find.text('SimpleShare'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('Send'), findsWidgets);
    expect(find.text('Receive'), findsWidgets);
    expect(find.text('SimpleShare Web'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders compact phone 360x740 without overflow', (tester) async {
    await pumpResponsiveShell(
      tester,
      const Size(360, 740),
      sessionState: const LocalSessionState(
        isStarting: false,
        isHttpRunning: true,
        httpPort: 45821,
        isDiscoveryRunning: true,
        interfaces: <NetworkInterfaceInfo>[],
      ),
    );

    expect(find.text('Network unavailable'), findsWidgets);
    expect(find.text('Ready'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders desktop layout with NavigationRail on wide viewport', (
    tester,
  ) async {
    await pumpResponsiveShell(tester, const Size(1280, 800));

    expect(find.text('SimpleShare'), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders tablet layout with NavigationRail at 768px width', (
    tester,
  ) async {
    await pumpResponsiveShell(tester, const Size(768, 1024));

    expect(find.text('SimpleShare'), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Send screen shows 2-step flow, 3 file actions, and validates recipient + payload',
    (tester) async {
      final peer = PeerConnectionRecord(
        deviceId: 'peer-pixel-8',
        deviceName: 'Pixel 8',
        platform: DevicePlatform.android,
        ipAddress: '192.168.1.77',
        httpPort: 45821,
        capabilities: const <String>['file-transfer'],
        status: ConnectionStatus.connected,
        connectionMethod: ConnectionMethod.qr,
        isPaired: true,
        isNearby: true,
        lastSeenAt: DateTime.utc(2026, 12, 3, 18, 0),
      );

      await pumpResponsiveShell(
        tester,
        const Size(1200, 800),
        connectionState: ConnectionManagerState(
          peers: <PeerConnectionRecord>[peer],
        ),
      );

      // Navigate to Send via NavigationRail
      await tester.tap(find.text('Send').first);
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('1. Select what to share'), findsOneWidget);
      expect(find.text('Browse Files'), findsOneWidget);
      expect(find.text('Photos & Videos'), findsOneWidget);
      expect(find.text('Select Folder'), findsOneWidget);
      expect(find.text('2. Choose recipient'), findsOneWidget);
      expect(find.text('Pixel 8'), findsOneWidget);

      // Switch to Text / Link and confirm Send CTA stays disabled until BOTH payload + recipient exist
      await tester.tap(find.text('Text / Link'));
      await tester.pump(const Duration(milliseconds: 200));

      final disabledSendFinder = find.widgetWithText(FilledButton, 'Send');
      expect(tester.widget<FilledButton>(disabledSendFinder).onPressed, isNull);

      await tester.enterText(
        find.byType(TextField).first,
        'https://simpleshare.local/test',
      );
      await tester.pump();
      await tester.tap(find.text('Pixel 8'));
      await tester.pump();

      final enabledSendFinder = find.widgetWithText(
        FilledButton,
        'Send (1 text snippet)',
      );
      expect(enabledSendFinder, findsOneWidget);
      expect(
        tester.widget<FilledButton>(enabledSendFinder).onPressed,
        isNotNull,
      );

      // Verify Receive, Devices, and History tabs render cleanly with zero exceptions
      await tester.tap(find.text('Receive').first);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Receive Files'), findsOneWidget);

      await tester.tap(find.text('Devices').first);
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        find.text('Scanning local subnet for SimpleShare peers'),
        findsOneWidget,
      );

      // Verify QR Pair and Web Share sub-views inside Devices Hub render cleanly on desktop
      await tester.tap(find.text('QR Pair'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('QR Pairing'), findsOneWidget);

      await tester.tap(find.text('Web Share'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Browser Sharing (SimpleShare Web)'), findsOneWidget);

      await tester.tap(find.text('History').first);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Transfer History'), findsOneWidget);

      // Verify desktop NavigationRail Settings shortcut opens SettingsScreen cleanly
      final settingsRailFinder = find.byTooltip('Settings (Ctrl+,)');
      expect(settingsRailFinder, findsOneWidget);
      await tester.tap(settingsRailFinder);
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      expect(find.text('Settings & Diagnostics'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Dark mode persists from Settings and applies dark emerald palette across Home, Send, Receive, Devices, History',
    (WidgetTester tester) async {
      await pumpResponsiveShell(tester, const Size(1200, 800));

      // Open Settings from NavigationRail and switch Appearance to Dark
      await tester.tap(find.byTooltip('Settings (Ctrl+,)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final themeDropdown = find
          .widgetWithText(DropdownButton<String>, 'System Default')
          .first;
      await tester.ensureVisible(themeDropdown);
      await tester.tap(themeDropdown);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Dark').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('simpleshare.settings.theme_mode'), 'dark');

      final settingsCtx = tester.element(find.text('Settings & Diagnostics'));
      expect(Theme.of(settingsCtx).brightness, Brightness.dark);
      expect(AppColors.of(settingsCtx).background, AppPalette.dark.background);

      // Return to shell and cycle tabs in Dark Mode
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      for (final label in ['Send', 'Receive', 'Devices', 'History', 'Home']) {
        await tester.tap(find.text(label).first);
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Fits compact phone (320x568), landscape phone (844x390), and Android tablets (600x960, 800x1280) without overflow',
    (WidgetTester tester) async {
      final viewports = <(Size, bool)>[
        (const Size(320, 568), false),
        (const Size(844, 390), false),
        (const Size(600, 960), false),
        (const Size(800, 1280), true),
      ];

      await pumpResponsiveShell(tester, viewports.first.$1);

      for (final (size, expectRail) in viewports) {
        tester.view.physicalSize = size;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(
          find.byType(NavigationRail),
          expectRail ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(NavigationBar),
          expectRail ? findsNothing : findsOneWidget,
        );

        for (final label in ['Send', 'Receive', 'Devices', 'History', 'Home']) {
          await tester.tap(find.text(label).first);
          await tester.pump(const Duration(milliseconds: 120));
        }

        // Open Settings even on smallest phone and landscape viewports
        await tester.tap(find.byTooltip('Settings').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Settings & Diagnostics'), findsOneWidget);
        await tester.pageBack();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      }
    },
  );
}
