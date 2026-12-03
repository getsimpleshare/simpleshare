import 'dart:async';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/files/android_saf_file_system_adapter.dart';
import 'package:simpleshare/core/files/file_system_adapter.dart';
import 'package:simpleshare/core/files/windows_file_system_adapter.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/networking/local_http_server.dart';
import 'package:simpleshare/core/networking/network_interface_service.dart';
import 'package:simpleshare/core/networking/udp_broadcast_transport.dart';
import 'package:simpleshare/core/networking/udp_multicast_transport.dart';
import 'package:simpleshare/core/platform/android_multicast_lock.dart';
import 'package:simpleshare/core/platform/android_share_helper.dart';
import 'package:simpleshare/core/platform/android_transfer_service.dart';
import 'package:simpleshare/core/platform/platform_info.dart';
import 'package:simpleshare/core/platform/screen_wakelock_manager.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
import 'package:simpleshare/core/transfer/transfer_settings.dart';
import 'package:simpleshare/core/utils/app_logger.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_session_manager.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_web_router.dart';
import 'package:simpleshare/features/browser_sharing/domain/browser_session.dart';
import 'package:simpleshare/features/connections/data/connection_manager.dart';
import 'package:simpleshare/features/devices/data/paired_devices_repository.dart';
import 'package:simpleshare/features/devices/device_identity_provider.dart';
import 'package:simpleshare/features/devices/device_identity_repository.dart';
import 'package:simpleshare/features/discovery/discovery_service.dart';
import 'package:simpleshare/features/history/data/transfer_history_repository.dart';
import 'package:simpleshare/features/pairing/data/pairing_http_client.dart';
import 'package:simpleshare/features/pairing/data/pairing_session_manager.dart';
import 'package:simpleshare/features/text_sharing/data/text_share_manager.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/network_interface_info.dart';

/// Must be overridden at app startup with an initialized [SharedPreferences].
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider must be overridden in ProviderScope.',
  );
});

final platformInfoProvider = Provider<PlatformInfo>((ref) {
  return const DartPlatformInfo();
});

final multicastLockManagerProvider = Provider<MulticastLockManager>((ref) {
  return AndroidMethodChannelMulticastLock(
    platformInfo: ref.watch(platformInfoProvider),
  );
});

final androidTransferServiceProvider = Provider<AndroidTransferService>((ref) {
  return AndroidTransferService(platformInfo: ref.watch(platformInfoProvider));
});

final screenWakeLockManagerProvider = Provider<ScreenWakeLockManager>((ref) {
  final wakeLock = PlatformScreenWakeLockManager(
    platformInfo: ref.watch(platformInfoProvider),
  );
  ref.onDispose(() {
    unawaited(wakeLock.release());
  });
  return wakeLock;
});

final androidShareHelperProvider = Provider<AndroidShareHelper>((ref) {
  return AndroidShareHelper(platformInfo: ref.watch(platformInfoProvider));
});

final networkInterfaceServiceProvider = Provider<NetworkInterfaceService>((
  ref,
) {
  return NetworkInterfaceService();
});

final deviceIdentityRepositoryProvider = Provider<DeviceIdentityRepository>((
  ref,
) {
  return DeviceIdentityRepository(
    preferences: ref.watch(sharedPreferencesProvider),
    platformInfo: ref.watch(platformInfoProvider),
  );
});

final pairedDevicesRepositoryProvider = Provider<PairedDevicesRepository>((
  ref,
) {
  return PairedDevicesRepository(
    preferences: ref.watch(sharedPreferencesProvider),
  );
});

final transferHistoryRepositoryProvider = Provider<TransferHistoryRepository>((
  ref,
) {
  return TransferHistoryRepository(
    preferences: ref.watch(sharedPreferencesProvider),
  );
});

final transferSettingsRepositoryProvider = Provider<TransferSettingsRepository>(
  (ref) {
    return TransferSettingsRepository(
      preferences: ref.watch(sharedPreferencesProvider),
    );
  },
);

class TransferSettingsNotifier extends Notifier<TransferSettings> {
  @override
  TransferSettings build() {
    return ref.read(transferSettingsRepositoryProvider).load();
  }

  Future<void> updateSettings(TransferSettings next) async {
    state = next;
    await ref.read(transferSettingsRepositoryProvider).save(next);
  }
}

final transferSettingsProvider =
    NotifierProvider<TransferSettingsNotifier, TransferSettings>(
      TransferSettingsNotifier.new,
    );

final fileSystemAdapterProvider = Provider<FileSystemAdapter>((ref) {
  final platformInfo = ref.watch(platformInfoProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  if (platformInfo.isAndroid) {
    return AndroidSafFileSystemAdapter(preferences: prefs);
  }
  return WindowsFileSystemAdapter(preferences: prefs);
});

/// Lightweight port accessor shared across HTTP router, discovery, pairing, and transfers.
class _PortHolder {
  int? port;
}

final localHttpServerPortHolderProvider = Provider<_PortHolder>((ref) {
  return _PortHolder();
});

DeviceIdentity _fallbackIdentity(PlatformInfo platformInfo) {
  return DeviceIdentity(
    deviceId: 'initializing',
    deviceName: AppConstants.appName,
    platform: platformInfo.currentPlatform,
    protocolVersion: AppConstants.protocolVersion,
    capabilities: AppConstants.defaultCapabilities,
  );
}

final pairingSessionManagerProvider = Provider<PairingSessionManager>((ref) {
  final platformInfo = ref.watch(platformInfoProvider);
  final manager = PairingSessionManager(
    getIdentity: () =>
        ref.read(deviceIdentityProvider).asData?.value ??
        _fallbackIdentity(platformInfo),
    getHttpPort: () => ref.read(localHttpServerPortHolderProvider).port ?? 0,
  );
  ref.onDispose(() {
    unawaited(manager.dispose());
  });
  return manager;
});

final pairingHttpClientProvider = Provider<PairingHttpClient>((ref) {
  return PairingHttpClient();
});

final browserSessionManagerProvider = Provider<BrowserSessionManager>((ref) {
  final platformInfo = ref.watch(platformInfoProvider);
  final initialSettings = ref.read(transferSettingsProvider);
  final manager = BrowserSessionManager(
    getIdentity: () =>
        ref.read(deviceIdentityProvider).asData?.value ??
        _fallbackIdentity(platformInfo),
    sessionTtl: initialSettings.browserSessionTtl,
  );
  ref.listen<TransferSettings>(transferSettingsProvider, (_, next) {
    manager.updateSessionTtl(next.browserSessionTtl);
  });
  ref.onDispose(() {
    unawaited(manager.dispose());
  });
  return manager;
});

final browserSharingStateProvider = StreamProvider<BrowserSharingState>((
  ref,
) async* {
  final manager = ref.watch(browserSessionManagerProvider);
  yield manager.currentState;
  yield* manager.stateStream;
});

final transferManagerProvider = Provider<TransferManager>((ref) {
  final platformInfo = ref.watch(platformInfoProvider);
  final browserSessionManager = ref.watch(browserSessionManagerProvider);
  final initialSettings = ref.read(transferSettingsProvider);
  final manager = TransferManager(
    fileSystemAdapter: ref.watch(fileSystemAdapterProvider),
    historyRepository: ref.watch(transferHistoryRepositoryProvider),
    getIdentity: () =>
        ref.read(deviceIdentityProvider).asData?.value ??
        _fallbackIdentity(platformInfo),
    getHttpPort: () => ref.read(localHttpServerPortHolderProvider).port,
    foregroundService: ref.watch(androidTransferServiceProvider),
    screenWakeLock: ref.watch(screenWakeLockManagerProvider),
    initialSettings: initialSettings,
  );
  ref.listen<TransferSettings>(transferSettingsProvider, (_, next) {
    manager.updateSettings(next);
  });
  manager.attachBrowserEventSink(browserSessionManager.sendEventToClient);
  ref.onDispose(() {
    manager.attachBrowserEventSink(null);
    unawaited(manager.dispose());
  });
  return manager;
});

final browserWebRouterProvider = Provider<BrowserWebRouter>((ref) {
  final platformInfo = ref.watch(platformInfoProvider);
  final interfaceService = ref.watch(networkInterfaceServiceProvider);
  return BrowserWebRouter(
    sessionManager: ref.watch(browserSessionManagerProvider),
    transferManager: ref.watch(transferManagerProvider),
    getIdentity: () =>
        ref.read(deviceIdentityProvider).asData?.value ??
        _fallbackIdentity(platformInfo),
    getPort: () => ref.read(localHttpServerPortHolderProvider).port ?? 0,
    getAllowedHosts: () async {
      final ifaces = await interfaceService.getUsableInterfaces();
      return ifaces.map((i) => i.address.toLowerCase()).toSet();
    },
  );
});

final transferManagerStateProvider = StreamProvider<TransferManagerState>((
  ref,
) async* {
  final manager = ref.watch(transferManagerProvider);
  yield manager.currentState;
  yield* manager.stateStream;
});

final textShareManagerProvider = Provider<TextShareManager>((ref) {
  final platformInfo = ref.watch(platformInfoProvider);
  final manager = TextShareManager(
    getIdentity: () =>
        ref.read(deviceIdentityProvider).asData?.value ??
        _fallbackIdentity(platformInfo),
    isReceivingEnabled: () =>
        ref.read(transferManagerProvider).receivingEnabled,
  );
  ref.onDispose(() {
    unawaited(manager.dispose());
  });
  return manager;
});

final textShareStateProvider = StreamProvider<TextShareState>((ref) async* {
  final manager = ref.watch(textShareManagerProvider);
  yield manager.currentState;
  yield* manager.stateStream;
});

final destinationInfoProvider = FutureProvider<({String label, bool isValid})>((
  ref,
) async {
  final adapter = ref.watch(fileSystemAdapterProvider);
  final label = await adapter.getDestinationDisplayName();
  final isValid = await adapter.hasValidDestination();
  return (label: label, isValid: isValid);
});

final localHttpServerProvider = Provider<LocalHttpServer>((ref) {
  final platformInfo = ref.watch(platformInfoProvider);
  final pairingSessionManager = ref.watch(pairingSessionManagerProvider);
  final transferManager = ref.watch(transferManagerProvider);
  final browserWebRouter = ref.watch(browserWebRouterProvider);
  final discoveryService = ref.watch(discoveryServiceProvider);
  final textShareManager = ref.watch(textShareManagerProvider);

  final router = LocalHttpRouter(
    getIdentity: () =>
        ref.read(deviceIdentityProvider).asData?.value ??
        _fallbackIdentity(platformInfo),
    getPort: () => ref.read(localHttpServerPortHolderProvider).port ?? 0,
    pairingSessionManager: pairingSessionManager,
    transferManager: transferManager,
    browserWebRouter: browserWebRouter,
    discoveryService: discoveryService,
    textShareManager: textShareManager,
  );
  final server = LocalHttpServer(router: router);
  ref.onDispose(() {
    unawaited(server.stop());
  });
  return server;
});

final discoveryServiceProvider = Provider<DiscoveryService>((ref) {
  final interfaceService = ref.watch(networkInterfaceServiceProvider);
  final platformInfo = ref.watch(platformInfoProvider);
  final lockManager = ref.watch(multicastLockManagerProvider);

  final multicastTransport = UdpMulticastTransport(
    interfaceService: interfaceService,
    platformInfo: platformInfo,
  );
  final broadcastTransport = UdpBroadcastTransport();

  final service = DiscoveryService(
    transports: [multicastTransport, broadcastTransport],
    multicastLockManager: lockManager,
    getIdentity: () =>
        ref.read(deviceIdentityProvider).asData?.value ??
        _fallbackIdentity(platformInfo),
    getHttpPort: () => ref.read(localHttpServerPortHolderProvider).port,
  );

  ref.onDispose(() {
    unawaited(service.dispose());
    unawaited(multicastTransport.dispose());
    unawaited(broadcastTransport.dispose());
  });
  return service;
});

final connectionManagerProvider = Provider<ConnectionManager>((ref) {
  final platformInfo = ref.watch(platformInfoProvider);
  final manager = ConnectionManager(
    discoveryService: ref.watch(discoveryServiceProvider),
    pairingSessionManager: ref.watch(pairingSessionManagerProvider),
    pairingClient: ref.watch(pairingHttpClientProvider),
    pairedDevicesRepository: ref.watch(pairedDevicesRepositoryProvider),
    getIdentity: () =>
        ref.read(deviceIdentityProvider).asData?.value ??
        _fallbackIdentity(platformInfo),
    getHttpPort: () => ref.read(localHttpServerPortHolderProvider).port,
  );
  ref.onDispose(() {
    unawaited(manager.dispose());
  });
  return manager;
});

/// Snapshot of the local HTTP server, UDP discovery, and active interfaces.
class LocalSessionState {
  const LocalSessionState({
    this.isStarting = false,
    this.isHttpRunning = false,
    this.httpPort,
    this.isDiscoveryRunning = false,
    this.isMulticastLockHeld = false,
    this.interfaces = const <NetworkInterfaceInfo>[],
    this.errorMessage,
  });

  final bool isStarting;
  final bool isHttpRunning;
  final int? httpPort;
  final bool isDiscoveryRunning;
  final bool isMulticastLockHeld;
  final List<NetworkInterfaceInfo> interfaces;
  final String? errorMessage;

  NetworkInterfaceInfo? get primaryInterface =>
      interfaces.isEmpty ? null : interfaces.first;

  LocalSessionState copyWith({
    bool? isStarting,
    bool? isHttpRunning,
    int? Function()? httpPort,
    bool? isDiscoveryRunning,
    bool? isMulticastLockHeld,
    List<NetworkInterfaceInfo>? interfaces,
    String? Function()? errorMessage,
  }) {
    return LocalSessionState(
      isStarting: isStarting ?? this.isStarting,
      isHttpRunning: isHttpRunning ?? this.isHttpRunning,
      httpPort: httpPort != null ? httpPort() : this.httpPort,
      isDiscoveryRunning: isDiscoveryRunning ?? this.isDiscoveryRunning,
      isMulticastLockHeld: isMulticastLockHeld ?? this.isMulticastLockHeld,
      interfaces: interfaces ?? this.interfaces,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

class LocalSessionNotifier extends Notifier<LocalSessionState> {
  final AppLogger _logger = const AppLogger('LocalSession');
  bool _pausedByLifecycle = false;
  bool _initialized = false;
  Timer? _networkWatchTimer;

  @override
  LocalSessionState build() {
    if (!_initialized) {
      _initialized = true;
      Future<void>.microtask(startAll);
      ref.onDispose(() {
        _networkWatchTimer?.cancel();
        _networkWatchTimer = null;
      });
    }
    return const LocalSessionState(isStarting: true);
  }

  String _interfaceSignature(List<NetworkInterfaceInfo> list) {
    return list.map((e) => '${e.address}:${e.kind.name}').join(',');
  }

  void _startNetworkWatcher() {
    _networkWatchTimer?.cancel();
    _networkWatchTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      unawaited(_checkInterfaceChanges());
    });
  }

  Future<void> _checkInterfaceChanges() async {
    if (!state.isHttpRunning) return;
    final next = await ref
        .read(networkInterfaceServiceProvider)
        .getUsableInterfaces();
    if (_interfaceSignature(next) == _interfaceSignature(state.interfaces)) {
      return;
    }
    state = state.copyWith(interfaces: next);
    if (next.isNotEmpty) {
      ref
          .read(browserSessionManagerProvider)
          .updateSessionIp(next.first.address);
    }
    final discovery = ref.read(discoveryServiceProvider);
    if (discovery.isRunning) {
      await discovery.sendAnnouncementNow();
    }
  }

  Future<void> startAll() async {
    state = state.copyWith(isStarting: true, errorMessage: () => null);

    await ref.read(deviceIdentityProvider.future);
    ref.read(connectionManagerProvider);
    ref.read(transferManagerProvider);

    final adapter = ref.read(fileSystemAdapterProvider);
    if (adapter is WindowsFileSystemAdapter) {
      unawaited(adapter.cleanupStaleStagingFiles());
    }

    final interfaceService = ref.read(networkInterfaceServiceProvider);
    final httpServer = ref.read(localHttpServerProvider);
    final portHolder = ref.read(localHttpServerPortHolderProvider);
    final discovery = ref.read(discoveryServiceProvider);
    final lockManager = ref.read(multicastLockManagerProvider);

    String? errorMessage;
    final interfaces = await interfaceService.getUsableInterfaces();

    try {
      final port = await httpServer.start();
      portHolder.port = port;
    } catch (error) {
      _logger.error('Unable to start local HTTP server', error);
      errorMessage = 'HTTP server failed to start: $error';
    }

    try {
      await discovery.start();
    } catch (error) {
      _logger.warning('Unable to start UDP discovery', error);
      errorMessage ??= 'Discovery unavailable: $error';
    }

    final lockHeld = await lockManager.isHeld();

    state = LocalSessionState(
      isStarting: false,
      isHttpRunning: httpServer.isRunning,
      httpPort: httpServer.port,
      isDiscoveryRunning: discovery.isRunning,
      isMulticastLockHeld: lockHeld,
      interfaces: interfaces,
      errorMessage: errorMessage,
    );
    _startNetworkWatcher();
  }

  Future<void> stopAll() async {
    _networkWatchTimer?.cancel();
    _networkWatchTimer = null;
    final httpServer = ref.read(localHttpServerProvider);
    final discovery = ref.read(discoveryServiceProvider);
    final portHolder = ref.read(localHttpServerPortHolderProvider);

    await discovery.stop();
    await httpServer.stop();
    portHolder.port = null;

    state = state.copyWith(
      isStarting: false,
      isHttpRunning: false,
      httpPort: () => null,
      isDiscoveryRunning: false,
      isMulticastLockHeld: false,
    );
  }

  Future<void> refreshNetworkAndAnnounce() async {
    final interfaces = await ref
        .read(networkInterfaceServiceProvider)
        .getUsableInterfaces();
    final discovery = ref.read(discoveryServiceProvider);
    if (discovery.isRunning) {
      await discovery.sendAnnouncementNow();
    }

    // Targeted HTTP /register fallback when UDP discovery hasn't seen peers:
    // checks previously paired peer IPs and local interface `.1` hotspot/tether gateways.
    if (discovery.currentDevices.isEmpty) {
      final targets = <({String ip, int port})>{};
      final paired = ref.read(pairedDevicesRepositoryProvider).loadAll();
      for (final p in paired) {
        targets.add((ip: p.lastIpAddress, port: p.lastHttpPort));
      }
      for (final iface in interfaces) {
        final parts = iface.address.split('.');
        if (parts.length == 4 &&
            iface.address != '${parts[0]}.${parts[1]}.${parts[2]}.1') {
          targets.add((
            ip: '${parts[0]}.${parts[1]}.${parts[2]}.1',
            port: NetworkConstants.preferredHttpPort,
          ));
        }
      }
      if (targets.isNotEmpty) {
        unawaited(discovery.probeKnownEndpoints(targets));
      }
    }

    final lockHeld = await ref.read(multicastLockManagerProvider).isHeld();
    state = state.copyWith(
      interfaces: interfaces,
      isDiscoveryRunning: discovery.isRunning,
      isMulticastLockHeld: lockHeld,
    );
  }

  /// Releases Android MulticastLock when backgrounded unless an active
  /// transfer foreground service is running, and refreshes on resume.
  Future<void> handleLifecycleChange(AppLifecycleState lifecycleState) async {
    final discovery = ref.read(discoveryServiceProvider);
    final lockManager = ref.read(multicastLockManagerProvider);
    final hasActiveTransfer = ref
        .read(transferManagerProvider)
        .currentState
        .activeSessions
        .isNotEmpty;

    if (lifecycleState == AppLifecycleState.paused ||
        lifecycleState == AppLifecycleState.detached) {
      if (discovery.isRunning && !hasActiveTransfer) {
        _pausedByLifecycle = true;
        await discovery.stop();
        final lockHeld = await lockManager.isHeld();
        state = state.copyWith(
          isDiscoveryRunning: false,
          isMulticastLockHeld: lockHeld,
        );
      }
    } else if (lifecycleState == AppLifecycleState.resumed) {
      if (_pausedByLifecycle) {
        _pausedByLifecycle = false;
        await startAll();
      } else {
        await refreshNetworkAndAnnounce();
      }
    }
  }
}

final localSessionProvider =
    NotifierProvider<LocalSessionNotifier, LocalSessionState>(
      LocalSessionNotifier.new,
    );
