import 'package:flutter/foundation.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

/// Persisted local record of a completed, partially failed, declined,
/// cancelled, or failed transfer. Never stores file contents.
@immutable
class TransferHistoryEntry {
  const TransferHistoryEntry({
    required this.transferId,
    required this.direction,
    required this.peerDeviceId,
    required this.peerDeviceName,
    required this.peerPlatform,
    required this.fileNames,
    required this.fileCount,
    required this.totalBytes,
    required this.completedAt,
    required this.status,
    this.destinationLabel,
    this.failureReason,
  });

  final String transferId;
  final TransferDirection direction;
  final String peerDeviceId;
  final String peerDeviceName;
  final DevicePlatform peerPlatform;
  final List<String> fileNames;
  final int fileCount;
  final int totalBytes;
  final DateTime completedAt;
  final TransferSessionStatus status;
  final String? destinationLabel;
  final String? failureReason;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'transferId': transferId,
      'direction': direction.name,
      'peerDeviceId': peerDeviceId,
      'peerDeviceName': peerDeviceName,
      'peerPlatform': peerPlatform.wireValue,
      'fileNames': fileNames,
      'fileCount': fileCount,
      'totalBytes': totalBytes,
      'completedAt': completedAt.toUtc().toIso8601String(),
      'status': status.name,
      'destinationLabel': ?destinationLabel,
      'failureReason': ?failureReason,
    };
  }

  static TransferHistoryEntry? fromJson(Map<String, dynamic> json) {
    final transferId = json['transferId'];
    final directionRaw = json['direction'];
    final peerDeviceId = json['peerDeviceId'];
    final peerDeviceName = json['peerDeviceName'];
    final platformRaw = json['peerPlatform'];
    final fileNamesRaw = json['fileNames'];
    final fileCount = json['fileCount'];
    final totalBytes = json['totalBytes'];
    final completedRaw = json['completedAt'];
    final statusRaw = json['status'];

    if (transferId is! String ||
        directionRaw is! String ||
        peerDeviceId is! String ||
        peerDeviceName is! String ||
        platformRaw is! String ||
        fileNamesRaw is! List ||
        fileCount is! int ||
        totalBytes is! int ||
        completedRaw is! String ||
        statusRaw is! String) {
      return null;
    }

    final completedAt = DateTime.tryParse(completedRaw)?.toUtc();
    if (completedAt == null) return null;

    final direction = TransferDirection.values.firstWhere(
      (d) => d.name == directionRaw,
      orElse: () => TransferDirection.outgoing,
    );
    final status = TransferSessionStatus.values.firstWhere(
      (s) => s.name == statusRaw,
      orElse: () => TransferSessionStatus.failed,
    );

    return TransferHistoryEntry(
      transferId: transferId,
      direction: direction,
      peerDeviceId: peerDeviceId,
      peerDeviceName: peerDeviceName,
      peerPlatform: DevicePlatform.fromWireValue(platformRaw),
      fileNames: List<String>.unmodifiable(fileNamesRaw.whereType<String>()),
      fileCount: fileCount,
      totalBytes: totalBytes,
      completedAt: completedAt,
      status: status,
      destinationLabel: json['destinationLabel'] as String?,
      failureReason: json['failureReason'] as String?,
    );
  }
}
