import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/features/history/data/transfer_history_repository.dart';
import 'package:simpleshare/features/history/domain/transfer_history_entry.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

void main() {
  group('TransferHistoryRepository', () {
    test(
      'persists, sorts newest-first, and clears local history entries',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repo = TransferHistoryRepository(preferences: prefs);

        await repo.addEntry(
          TransferHistoryEntry(
            transferId: 'tx-1',
            direction: TransferDirection.outgoing,
            peerDeviceId: 'peer-1',
            peerDeviceName: 'Pixel 9',
            peerPlatform: DevicePlatform.android,
            fileNames: const ['photo.jpg'],
            fileCount: 1,
            totalBytes: 2048,
            completedAt: DateTime.utc(2026, 12, 3, 1, 0),
            status: TransferSessionStatus.completed,
          ),
        );

        await repo.addEntry(
          TransferHistoryEntry(
            transferId: 'tx-2',
            direction: TransferDirection.incoming,
            peerDeviceId: 'peer-2',
            peerDeviceName: 'Office PC',
            peerPlatform: DevicePlatform.windows,
            fileNames: const ['report.pdf'],
            fileCount: 1,
            totalBytes: 4096,
            completedAt: DateTime.utc(2026, 12, 3, 2, 0),
            status: TransferSessionStatus.cancelled,
            failureReason: 'Cancelled by user.',
          ),
        );

        final loaded = repo.loadAll();
        expect(loaded, hasLength(2));
        expect(loaded.first.transferId, equals('tx-2'));
        expect(loaded.last.transferId, equals('tx-1'));

        final cleared = await repo.clearAll();
        expect(cleared, isEmpty);
        expect(repo.loadAll(), isEmpty);
      },
    );
  });
}
