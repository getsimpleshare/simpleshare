import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';

/// Reactive state for discovered peers, paired devices, active connections,
/// and incoming connection requests.
final connectionStateProvider = StreamProvider<ConnectionManagerState>((
  ref,
) async* {
  final manager = ref.watch(connectionManagerProvider);
  yield manager.currentState;
  yield* manager.stateStream;
});
