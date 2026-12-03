import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';

/// Live stream of active nearby devices discovered on the local network.
final discoveredDevicesProvider = StreamProvider<List<DiscoveredDevice>>((
  ref,
) async* {
  final service = ref.watch(discoveryServiceProvider);
  yield service.currentDevices;
  yield* service.devicesStream;
});
