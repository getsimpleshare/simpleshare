import 'package:flutter/foundation.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

enum TransferDirection { outgoing, incoming }

enum TransferSessionStatus {
  preparing('Preparing'),
  awaitingApproval('Waiting for Approval'),
  transferring('Transferring'),
  paused('Paused'),
  completed('Completed'),
  partiallyCompleted('Partially Completed'),
  declined('Declined'),
  cancelled('Cancelled'),
  failed('Failed');

  const TransferSessionStatus(this.label);
  final String label;

  bool get isTerminal =>
      this == completed ||
      this == partiallyCompleted ||
      this == declined ||
      this == cancelled ||
      this == failed;

  bool get isActive =>
      this == preparing ||
      this == awaitingApproval ||
      this == transferring ||
      this == paused;
}

enum TransferFileStatus {
  pending('Pending'),
  transferring('Transferring'),
  verifying('Verifying SHA-256'),
  completed('Completed'),
  failed('Failed'),
  cancelled('Cancelled'),
  skipped('Skipped');

  const TransferFileStatus(this.label);
  final String label;
}

@immutable
class TransferFileState {
  const TransferFileState({
    required this.fileId,
    required this.name,
    required this.relativePath,
    required this.totalBytes,
    this.bytesTransferred = 0,
    this.status = TransferFileStatus.pending,
    this.sha256,
    this.savedLocation,
    this.errorMessage,
  });

  final String fileId;
  final String name;
  final String relativePath;
  final int totalBytes;
  final int bytesTransferred;
  final TransferFileStatus status;
  final String? sha256;
  final String? savedLocation;
  final String? errorMessage;

  double get progressFraction {
    if (totalBytes <= 0) {
      return status == TransferFileStatus.completed ? 1.0 : 0.0;
    }
    return (bytesTransferred / totalBytes).clamp(0.0, 1.0);
  }

  TransferFileState copyWith({
    int? bytesTransferred,
    TransferFileStatus? status,
    String? sha256,
    String? savedLocation,
    String? Function()? errorMessage,
  }) {
    return TransferFileState(
      fileId: fileId,
      name: name,
      relativePath: relativePath,
      totalBytes: totalBytes,
      bytesTransferred: bytesTransferred ?? this.bytesTransferred,
      status: status ?? this.status,
      sha256: sha256 ?? this.sha256,
      savedLocation: savedLocation ?? this.savedLocation,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

@immutable
class TransferSessionState {
  const TransferSessionState({
    required this.transferId,
    required this.direction,
    required this.peerDeviceId,
    required this.peerDeviceName,
    required this.peerPlatform,
    required this.peerIp,
    required this.peerPort,
    required this.status,
    required this.files,
    required this.directoryCount,
    required this.startedAt,
    this.completedAt,
    this.speedBytesPerSec = 0,
    this.averageSpeedBytesPerSec = 0,
    this.peakSpeedBytesPerSec = 0,
    this.estimatedRemaining,
    this.destinationLabel,
    this.errorMessage,
    this.skippedCount = 0,
  });

  final String transferId;
  final TransferDirection direction;
  final String peerDeviceId;
  final String peerDeviceName;
  final DevicePlatform peerPlatform;
  final String peerIp;
  final int peerPort;
  final TransferSessionStatus status;
  final List<TransferFileState> files;
  final int directoryCount;
  final DateTime startedAt;
  final DateTime? completedAt;
  final double speedBytesPerSec;
  final double averageSpeedBytesPerSec;
  final double peakSpeedBytesPerSec;
  final Duration? estimatedRemaining;
  final String? destinationLabel;
  final String? errorMessage;
  final int skippedCount;

  int get totalFiles => files.length;

  int get completedFiles =>
      files.where((f) => f.status == TransferFileStatus.completed).length;

  int get failedFiles =>
      files.where((f) => f.status == TransferFileStatus.failed).length;

  int get pendingFiles => files
      .where(
        (f) =>
            f.status == TransferFileStatus.pending ||
            f.status == TransferFileStatus.transferring ||
            f.status == TransferFileStatus.verifying,
      )
      .length;

  int get totalBytes => files.fold<int>(0, (sum, f) => sum + f.totalBytes);

  int get bytesTransferred =>
      files.fold<int>(0, (sum, f) => sum + f.bytesTransferred);

  double get progressFraction {
    if (totalBytes <= 0) {
      return status == TransferSessionStatus.completed ? 1.0 : 0.0;
    }
    return (bytesTransferred / totalBytes).clamp(0.0, 1.0);
  }

  int get percentage => (progressFraction * 100).round();

  TransferFileState? get currentFile {
    for (final f in files) {
      if (f.status == TransferFileStatus.transferring ||
          f.status == TransferFileStatus.verifying) {
        return f;
      }
    }
    for (final f in files) {
      if (f.status == TransferFileStatus.pending) return f;
    }
    return null;
  }

  TransferSessionState copyWith({
    TransferSessionStatus? status,
    List<TransferFileState>? files,
    DateTime? Function()? completedAt,
    double? speedBytesPerSec,
    double? averageSpeedBytesPerSec,
    double? peakSpeedBytesPerSec,
    Duration? Function()? estimatedRemaining,
    String? Function()? destinationLabel,
    String? Function()? errorMessage,
  }) {
    return TransferSessionState(
      transferId: transferId,
      direction: direction,
      peerDeviceId: peerDeviceId,
      peerDeviceName: peerDeviceName,
      peerPlatform: peerPlatform,
      peerIp: peerIp,
      peerPort: peerPort,
      status: status ?? this.status,
      files: files ?? this.files,
      directoryCount: directoryCount,
      startedAt: startedAt,
      completedAt: completedAt != null ? completedAt() : this.completedAt,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      averageSpeedBytesPerSec:
          averageSpeedBytesPerSec ?? this.averageSpeedBytesPerSec,
      peakSpeedBytesPerSec: peakSpeedBytesPerSec ?? this.peakSpeedBytesPerSec,
      estimatedRemaining: estimatedRemaining != null
          ? estimatedRemaining()
          : this.estimatedRemaining,
      destinationLabel: destinationLabel != null
          ? destinationLabel()
          : this.destinationLabel,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      skippedCount: skippedCount,
    );
  }
}

/// Incoming transfer offer presented to the receiver for explicit approval.
@immutable
class IncomingTransferOffer {
  const IncomingTransferOffer({
    required this.transferId,
    required this.senderDeviceId,
    required this.senderDeviceName,
    required this.senderPlatform,
    required this.senderIp,
    required this.senderHttpPort,
    required this.files,
    required this.directoryPaths,
    required this.totalBytes,
    required this.destinationLabel,
    required this.hasDestinationPermission,
    required this.conflictingPaths,
    required this.receivedAt,
    required this.expiresAt,
    this.skippedCount = 0,
  });

  final String transferId;
  final String senderDeviceId;
  final String senderDeviceName;
  final DevicePlatform senderPlatform;
  final String senderIp;
  final int senderHttpPort;
  final List<TransferFileState> files;
  final List<String> directoryPaths;
  final int totalBytes;
  final String destinationLabel;
  final bool hasDestinationPermission;
  final List<String> conflictingPaths;
  final DateTime receivedAt;
  final DateTime expiresAt;
  final int skippedCount;

  int get fileCount => files.length;
  bool get hasConflicts => conflictingPaths.isNotEmpty;
}
