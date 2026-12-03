import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/shared/models/device_identity.dart';

/// Manages the local device's persistent [DeviceIdentity].
class DeviceIdentityNotifier extends AsyncNotifier<DeviceIdentity> {
  @override
  Future<DeviceIdentity> build() {
    final repository = ref.read(deviceIdentityRepositoryProvider);
    return repository.loadIdentity();
  }

  Future<void> renameDevice(String newName) async {
    final current = state.asData?.value;
    if (current == null) return;

    final repository = ref.read(deviceIdentityRepositoryProvider);
    final updated = await repository.updateDeviceName(current, newName);
    state = AsyncData(updated);

    // Notify peers immediately when the display name changes.
    await ref.read(discoveryServiceProvider).sendAnnouncementNow();
  }
}

final deviceIdentityProvider =
    AsyncNotifierProvider<DeviceIdentityNotifier, DeviceIdentity>(
      DeviceIdentityNotifier.new,
    );
