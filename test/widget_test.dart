import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/app/app.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/core/networking/network_interface_service.dart';
import 'package:simpleshare/core/platform/android_multicast_lock.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
import 'package:simpleshare/features/browser_sharing/domain/browser_session.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';

class _TestSessionNotifier extends LocalSessionNotifier {
  @override
  LocalSessionState build() => const LocalSessionState(
    isStarting: false,
    isHttpRunning: true,
    httpPort: 45821,
    isDiscoveryRunning: true,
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
  Future<void> pumpResponsiveShell(WidgetTester tester, Size size) async {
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
          localSessionProvider.overrideWith(_TestSessionNotifier.new),
          multicastLockManagerProvider.overrideWithValue(_NoopLockManager()),
          networkInterfaceServiceProvider.overrideWithValue(
            NetworkInterfaceService(interfaceLister: () async => const []),
          ),
          connectionStateProvider.overrideWith(
            (ref) => Stream<ConnectionManagerState>.value(
              const ConnectionManagerState(),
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
    expect(find.text('Send'), findsWidgets);
    expect(find.text('Receive'), findsWidgets);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('renders desktop layout with NavigationRail on wide viewport', (
    tester,
  ) async {
    await pumpResponsiveShell(tester, const Size(1280, 800));

    expect(find.text('SimpleShare'), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('renders tablet layout with NavigationRail at 768px width', (
    tester,
  ) async {
    await pumpResponsiveShell(tester, const Size(768, 1024));

    expect(find.text('SimpleShare'), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
