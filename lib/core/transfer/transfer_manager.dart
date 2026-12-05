import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/files/file_destination.dart';
import 'package:simpleshare/core/files/file_manifest.dart';
import 'package:simpleshare/core/files/file_source.dart';
import 'package:simpleshare/core/files/file_system_adapter.dart';
import 'package:simpleshare/core/platform/android_transfer_service.dart';
import 'package:simpleshare/core/platform/screen_wakelock_manager.dart';
import 'package:simpleshare/core/security/transfer_token_manager.dart';
import 'package:simpleshare/core/security/transfer_validator.dart';
import 'package:simpleshare/core/transfer/speed_tracker.dart';
import 'package:simpleshare/core/transfer/transfer_http_client.dart';
import 'package:simpleshare/core/transfer/transfer_integrity.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/core/transfer/transfer_queue.dart';
import 'package:simpleshare/core/transfer/transfer_settings.dart';
import 'package:simpleshare/core/utils/app_logger.dart';
import 'package:simpleshare/core/utils/uuid_generator.dart';
import 'package:simpleshare/features/history/data/transfer_history_repository.dart';
import 'package:simpleshare/features/history/domain/transfer_history_entry.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

@immutable
class TransferHttpResponse {
  const TransferHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final Map<String, dynamic> body;
}

class _IncomingSessionRuntime {
  _IncomingSessionRuntime({
    required this.offer,
    required this.manifest,
    required this.state,
    this.browserClientId,
  }) : mutableFiles = List<TransferFileState>.from(state.files),
       fileIndexById = <String, int>{
         for (var i = 0; i < state.files.length; i++) state.files[i].fileId: i,
       };

  final IncomingTransferOffer offer;
  final TransferManifest manifest;
  TransferSessionState state;
  final List<TransferFileState> mutableFiles;
  final Map<String, int> fileIndexById;
  final String? browserClientId;

  final Completer<void> statusChanged = Completer<void>();
  Completer<void> approvalSignal = Completer<void>();
  final Map<String, FileDestination> activeDestinations =
      <String, FileDestination>{};
  final Map<String, FileWriteResult> stagedResults =
      <String, FileWriteResult>{};
  String? uploadToken;
  FileConflictPolicy conflictPolicy = FileConflictPolicy.rename;
  bool cancelled = false;
  Timer? approvalTimer;
}

class _OutgoingSessionRuntime {
  _OutgoingSessionRuntime({
    required this.state,
    required this.sourcesById,
    required this.directoryPaths,
    required this.manifest,
    this.browserClientId,
  }) : mutableFiles = List<TransferFileState>.from(state.files),
       fileIndexById = <String, int>{
         for (var i = 0; i < state.files.length; i++) state.files[i].fileId: i,
       };

  TransferSessionState state;
  final List<TransferFileState> mutableFiles;
  final Map<String, int> fileIndexById;
  final Map<String, FileSource> sourcesById;
  final List<String> directoryPaths;
  final TransferManifest manifest;
  final String? browserClientId;

  String? offerSecret;
  String? uploadToken;
  bool cancelled = false;
  bool paused = false;
  final Map<String, int> knownResumeOffsets = <String, int>{};
  final Map<String, String> computedHashes = <String, String>{};
  Timer? approvalTimer;

  void syncFiles(List<TransferFileState> updated) {
    for (var i = 0; i < updated.length; i++) {
      mutableFiles[i] = updated[i];
    }
  }
}

@immutable
class TransferManagerState {
  const TransferManagerState({
    this.sessions = const <TransferSessionState>[],
    this.pendingOffers = const <IncomingTransferOffer>[],
    this.receivingEnabled = true,
  });

  final List<TransferSessionState> sessions;
  final List<IncomingTransferOffer> pendingOffers;
  final bool receivingEnabled;

  TransferSessionState? findSession(String transferId) {
    for (final s in sessions) {
      if (s.transferId == transferId) return s;
    }
    return null;
  }

  List<TransferSessionState> get activeSessions =>
      sessions.where((s) => s.status.isActive).toList(growable: false);
}

/// Core peer-to-peer transfer engine shared by native UI and future browser mode.
class TransferManager {
  TransferManager({
    required FileSystemAdapter fileSystemAdapter,
    required TransferHistoryRepository historyRepository,
    required DeviceIdentity Function() getIdentity,
    required int? Function() getHttpPort,
    TransferTokenManager? tokenManager,
    TransferValidator? validator,
    TransferHttpClient? httpClient,
    AndroidTransferService? foregroundService,
    ScreenWakeLockManager? screenWakeLock,
    UuidGenerator? uuidGenerator,
    DateTime Function()? now,
    Duration approvalTimeout = NetworkConstants.transferApprovalTimeout,
    int maxConcurrency = NetworkConstants.maxConcurrentFilesPerTransfer,
    TransferSettings? initialSettings,
  }) : _fileSystem = fileSystemAdapter,
       _historyRepository = historyRepository,
       _getIdentity = getIdentity,
       _getHttpPort = getHttpPort,
       _tokenManager = tokenManager ?? TransferTokenManager(),
       _validator = validator ?? const TransferValidator(),
       _httpClient = httpClient ?? TransferHttpClient(),
       _foregroundService = foregroundService ?? AndroidTransferService(),
       _screenWakeLock = screenWakeLock ?? PlatformScreenWakeLockManager(),
       _uuidGenerator = uuidGenerator ?? UuidGenerator(),
       _now = now ?? DateTime.now,
       _approvalTimeout = approvalTimeout,
       _settings =
           initialSettings ??
           TransferSettings(maxConcurrentFiles: maxConcurrency),
       _queue = TransferQueue(
         maxConcurrency: initialSettings?.maxConcurrentFiles ?? maxConcurrency,
       ) {
    _foregroundService.setCancelHandler((transferId) {
      if (transferId != null && transferId.isNotEmpty) {
        unawaited(cancelTransfer(transferId));
      }
    });
  }

  final FileSystemAdapter _fileSystem;
  final TransferHistoryRepository _historyRepository;
  final DeviceIdentity Function() _getIdentity;
  final int? Function() _getHttpPort;
  final TransferTokenManager _tokenManager;
  final TransferValidator _validator;
  final TransferHttpClient _httpClient;
  final AndroidTransferService _foregroundService;
  final ScreenWakeLockManager _screenWakeLock;
  final UuidGenerator _uuidGenerator;
  final DateTime Function() _now;
  final Duration _approvalTimeout;
  final TransferQueue _queue;
  final AppLogger _logger = const AppLogger('TransferManager');
  TransferSettings _settings;

  final Map<String, _IncomingSessionRuntime> _incoming =
      <String, _IncomingSessionRuntime>{};
  final Map<String, _OutgoingSessionRuntime> _outgoing =
      <String, _OutgoingSessionRuntime>{};

  final StreamController<TransferManagerState> _stateController =
      StreamController<TransferManagerState>.broadcast();
  final Map<String, StreamController<TransferSessionState>>
  _sessionEventStreams = <String, StreamController<TransferSessionState>>{};

  bool _receivingEnabled = true;

  // Real throughput tracking per transfer ID.
  final Map<String, SpeedTracker> _speedTrackers = <String, SpeedTracker>{};
  final Map<String, int> _lastEmitMs = <String, int>{};
  int _lastNotifMs = 0;
  double _lastObservedAverageSpeed = 0;
  double _peakObservedSpeed = 0;

  double get lastObservedAverageSpeed => _lastObservedAverageSpeed;
  double get peakObservedSpeed => _peakObservedSpeed;
  TransferSettings get settings => _settings;

  void updateSettings(TransferSettings next) {
    _settings = next;
    _queue.updateMaxConcurrency(next.maxConcurrentFiles);
    unawaited(_updateForegroundNotification(force: true));
  }

  void Function(String clientId, Map<String, dynamic> event)? _onBrowserEvent;

  void attachBrowserEventSink(
    void Function(String clientId, Map<String, dynamic> event)? sink,
  ) {
    _onBrowserEvent = sink;
  }

  bool isOwnedByBrowserClient({
    required String transferId,
    required String clientId,
  }) {
    final inOwner = _incoming[transferId]?.browserClientId;
    final outOwner = _outgoing[transferId]?.browserClientId;
    return inOwner == clientId || outOwner == clientId;
  }

  /// Retrieves the temporary upload token for an approved browser-uploaded transfer.
  String? getApprovedUploadTokenForBrowser({
    required String transferId,
    required String clientId,
  }) {
    final runtime = _incoming[transferId];
    if (runtime == null || runtime.browserClientId != clientId) return null;
    if (runtime.state.status != TransferSessionStatus.transferring) return null;
    return runtime.uploadToken;
  }

  Stream<TransferManagerState> get stateStream => _stateController.stream;
  TransferManagerState get currentState => _snapshot();

  bool get receivingEnabled => _receivingEnabled;

  void setReceivingEnabled(bool enabled) {
    _receivingEnabled = enabled;
    _emitState();
  }

  Stream<TransferSessionState> sessionEvents(String transferId) {
    return _sessionEventStreams
        .putIfAbsent(
          transferId,
          () => StreamController<TransferSessionState>.broadcast(),
        )
        .stream;
  }

  // ---------------------------------------------------------------------------
  // OUTGOING SENDER WORKFLOW
  // ---------------------------------------------------------------------------

  Future<String> startOutgoingTransfer({
    required String peerDeviceId,
    required String peerDeviceName,
    required DevicePlatform peerPlatform,
    required String peerIp,
    required int peerPort,
    required List<FileSource> sources,
    List<String> directoryPaths = const <String>[],
    int skippedCount = 0,
  }) async {
    if (sources.isEmpty) {
      throw ArgumentError('At least one file is required to start a transfer.');
    }

    final localPort = _getHttpPort() ?? 0;
    final transferId = _uuidGenerator.generateV4();

    final entries = <TransferManifestEntry>[
      for (final dir in directoryPaths)
        TransferManifestEntry(
          relativePath: dir,
          type: ManifestEntryType.directory,
        ),
      for (final src in sources)
        TransferManifestEntry(
          fileId: src.fileId,
          relativePath: src.relativePath,
          type: ManifestEntryType.file,
          size: src.size,
          mimeType: src.mimeType,
          modifiedAt: src.lastModified,
        ),
    ];

    final manifest = TransferManifest(
      transferId: transferId,
      entries: entries,
      skippedCount: skippedCount,
    );

    final fileStates = sources
        .map(
          (src) => TransferFileState(
            fileId: src.fileId,
            name: src.name,
            relativePath: src.relativePath,
            totalBytes: src.size,
          ),
        )
        .toList(growable: false);

    final initialSession = TransferSessionState(
      transferId: transferId,
      direction: TransferDirection.outgoing,
      peerDeviceId: peerDeviceId,
      peerDeviceName: peerDeviceName,
      peerPlatform: peerPlatform,
      peerIp: peerIp,
      peerPort: peerPort,
      status: TransferSessionStatus.preparing,
      files: fileStates,
      directoryCount: directoryPaths.length,
      startedAt: _now(),
      skippedCount: skippedCount,
    );

    final runtime = _OutgoingSessionRuntime(
      state: initialSession,
      sourcesById: {for (final s in sources) s.fileId: s},
      directoryPaths: directoryPaths,
      manifest: manifest,
    );
    _outgoing[transferId] = runtime;
    _emitState(sessionChanged: initialSession);

    unawaited(_runOutgoingLifecycle(runtime, localPort));
    return transferId;
  }

  Future<void> _runOutgoingLifecycle(
    _OutgoingSessionRuntime runtime,
    int localPort,
  ) async {
    final transferId = runtime.state.transferId;
    try {
      final offerSecret = await _httpClient.sendOffer(
        targetIp: runtime.state.peerIp,
        targetPort: runtime.state.peerPort,
        localIdentity: _getIdentity(),
        localHttpPort: localPort,
        manifest: runtime.manifest,
      );
      runtime.offerSecret = offerSecret;

      if (runtime.cancelled) return;

      _updateOutgoingState(
        runtime,
        runtime.state.copyWith(status: TransferSessionStatus.awaitingApproval),
      );

      final approval = await _httpClient.waitForApproval(
        targetIp: runtime.state.peerIp,
        targetPort: runtime.state.peerPort,
        transferId: transferId,
        offerSecret: offerSecret,
        approvalTimeout: _approvalTimeout,
        isCancelled: () => runtime.cancelled,
      );

      if (runtime.cancelled) return;

      if (!approval.accepted || approval.uploadToken == null) {
        final declined = (approval.reason ?? '').toLowerCase().contains(
          'declin',
        );
        await _finalizeOutgoingTerminal(
          runtime,
          declined
              ? TransferSessionStatus.declined
              : TransferSessionStatus.failed,
          errorMessage: approval.reason ?? 'Transfer not accepted.',
        );
        return;
      }

      runtime.uploadToken = approval.uploadToken;
      _speedTrackers[transferId] = SpeedTracker(
        startedAtMs: _now().millisecondsSinceEpoch,
      );
      _updateOutgoingState(
        runtime,
        runtime.state.copyWith(
          status: TransferSessionStatus.transferring,
          destinationLabel: () => approval.destinationLabel,
        ),
      );

      await _uploadPendingFiles(runtime);
    } on TransferProtocolException catch (error) {
      if (!runtime.cancelled && !runtime.paused) {
        await _finalizeOutgoingTerminal(
          runtime,
          TransferSessionStatus.failed,
          errorMessage: error.message,
        );
      }
    } catch (error) {
      if (!runtime.cancelled && !runtime.paused) {
        await _finalizeOutgoingTerminal(
          runtime,
          TransferSessionStatus.failed,
          errorMessage: 'Transfer failed: $error',
        );
      }
    } finally {
      await _updateForegroundNotification();
    }
  }

  Future<void> _uploadPendingFiles(_OutgoingSessionRuntime runtime) async {
    final transferId = runtime.state.transferId;
    final pendingFiles = runtime.state.files
        .where(
          (f) =>
              f.status == TransferFileStatus.pending ||
              f.status == TransferFileStatus.failed,
        )
        .toList(growable: false);

    if (pendingFiles.isEmpty) {
      await _evaluateOutgoingCompletion(runtime);
      return;
    }

    await _queue.runAll<TransferFileState>(
      items: pendingFiles,
      shouldStop: () => runtime.cancelled || runtime.paused,
      task: (fileState) async {
        if (runtime.cancelled || runtime.paused) return;
        final source = runtime.sourcesById[fileState.fileId];
        if (source == null) return;

        final resumeOffset = runtime.knownResumeOffsets[fileState.fileId] ?? 0;

        _updateOutgoingFile(
          runtime,
          fileState.fileId,
          (f) => f.copyWith(
            status: TransferFileStatus.transferring,
            bytesTransferred: resumeOffset,
            errorMessage: () => null,
          ),
        );

        try {
          await _httpClient.uploadFile(
            targetIp: runtime.state.peerIp,
            targetPort: runtime.state.peerPort,
            transferId: transferId,
            uploadToken: runtime.uploadToken!,
            source: source,
            offset: resumeOffset,
            chunkSize: _settings.chunkSizeBytes,
            smartCompressionEnabled: _settings.smartCompressionEnabled,
            shouldStop: () => runtime.cancelled || runtime.paused,
            onProgress: (sentBytes) {
              _updateOutgoingProgressOnly(runtime, fileState.fileId, sentBytes);
            },
          );

          _queue.resetPressure();
          _updateOutgoingFile(
            runtime,
            fileState.fileId,
            (f) => f.copyWith(
              bytesTransferred: f.totalBytes,
              status: TransferFileStatus.completed,
            ),
            recomputeSpeed: true,
          );
        } catch (error) {
          if (runtime.cancelled || runtime.paused) {
            return;
          }
          _queue.reportResourcePressure();
          _updateOutgoingFile(
            runtime,
            fileState.fileId,
            (f) => f.copyWith(
              status: TransferFileStatus.failed,
              errorMessage: () => error.toString(),
            ),
          );
        }
      },
    );

    if (!runtime.cancelled && !runtime.paused) {
      await _evaluateOutgoingCompletion(runtime);
    }
  }

  Future<void> _evaluateOutgoingCompletion(
    _OutgoingSessionRuntime runtime,
  ) async {
    final completedCount = runtime.state.completedFiles;
    final failedCount = runtime.state.failedFiles;
    if (failedCount == 0 && completedCount == runtime.state.totalFiles) {
      await _finalizeOutgoingTerminal(runtime, TransferSessionStatus.completed);
    } else if (completedCount > 0 && failedCount > 0) {
      await _finalizeOutgoingTerminal(
        runtime,
        TransferSessionStatus.partiallyCompleted,
        errorMessage: '$failedCount file(s) failed to transfer.',
      );
    } else {
      await _finalizeOutgoingTerminal(
        runtime,
        TransferSessionStatus.failed,
        errorMessage: 'Transfer failed.',
      );
    }
  }

  Future<void> pauseTransfer(String transferId) async {
    final runtime = _outgoing[transferId];
    if (runtime == null ||
        runtime.state.status != TransferSessionStatus.transferring) {
      return;
    }

    runtime.paused = true;
    _httpClient.abortAllActiveUploads();

    final updatedFiles = runtime.state.files
        .map((f) {
          if (f.status == TransferFileStatus.transferring ||
              f.status == TransferFileStatus.verifying) {
            return f.copyWith(status: TransferFileStatus.pending);
          }
          return f;
        })
        .toList(growable: false);
    runtime.syncFiles(updatedFiles);

    _updateOutgoingState(
      runtime,
      runtime.state.copyWith(
        status: TransferSessionStatus.paused,
        files: updatedFiles,
        speedBytesPerSec: 0,
        estimatedRemaining: () => null,
      ),
    );
    await _updateForegroundNotification();
  }

  Future<void> resumeTransfer(String transferId) async {
    final runtime = _outgoing[transferId];
    if (runtime == null ||
        (runtime.state.status != TransferSessionStatus.paused &&
            runtime.state.status != TransferSessionStatus.partiallyCompleted &&
            runtime.state.status != TransferSessionStatus.failed)) {
      return;
    }
    if (runtime.uploadToken == null) return;

    runtime.paused = false;
    _speedTrackers[transferId] = SpeedTracker(
      startedAtMs: _now().millisecondsSinceEpoch,
    );

    try {
      final offsets = await _httpClient.queryResumeOffsets(
        targetIp: runtime.state.peerIp,
        targetPort: runtime.state.peerPort,
        transferId: transferId,
        uploadToken: runtime.uploadToken!,
      );
      runtime.knownResumeOffsets
        ..clear()
        ..addAll(offsets);

      final updatedFiles = runtime.state.files
          .map((f) {
            if (f.status == TransferFileStatus.completed) return f;
            final offset = offsets[f.fileId] ?? 0;
            return f.copyWith(
              status: TransferFileStatus.pending,
              bytesTransferred: offset,
              errorMessage: () => null,
            );
          })
          .toList(growable: false);
      runtime.syncFiles(updatedFiles);

      _updateOutgoingState(
        runtime,
        runtime.state.copyWith(
          status: TransferSessionStatus.transferring,
          files: updatedFiles,
          errorMessage: () => null,
        ),
      );

      unawaited(_uploadPendingFiles(runtime));
      await _updateForegroundNotification();
    } catch (error) {
      _updateOutgoingState(
        runtime,
        runtime.state.copyWith(
          status: TransferSessionStatus.failed,
          errorMessage: () => 'Could not resume transfer: $error',
        ),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // INCOMING RECEIVER HTTP HANDLERS
  // ---------------------------------------------------------------------------

  Future<TransferHttpResponse> handleIncomingOffer({
    required Map<String, dynamic> body,
    required InternetAddress remoteAddress,
    String? browserClientId,
  }) async {
    final localIdentity = _getIdentity();
    final validation = _validator.validateOffer(
      body: body,
      localDeviceId: localIdentity.deviceId,
      receivingEnabled: _receivingEnabled,
      hasDuplicateTransferId:
          _incoming.containsKey(body['transferId']) ||
          _outgoing.containsKey(body['transferId']),
      activeIncomingCount: _incoming.values
          .where((r) => r.state.status.isActive)
          .length,
    );

    if (!validation.isValid) {
      return TransferHttpResponse(
        statusCode: validation.statusCode,
        body: <String, dynamic>{
          'errorCode': validation.errorCode,
          'error': validation.errorMessage,
        },
      );
    }

    final offer = validation.offer!;
    final destinationLabel = await _fileSystem.getDestinationDisplayName();
    final hasDest = await _fileSystem.hasValidDestination();

    final conflicts = <String>[];
    if (hasDest) {
      for (final file in offer.manifest.fileEntries) {
        if (await _fileSystem.hasConflict(file.relativePath)) {
          conflicts.add(file.relativePath);
        }
      }
    }

    final fileStates = offer.manifest.fileEntries
        .map(
          (entry) => TransferFileState(
            fileId: entry.fileId!,
            name: entry.name,
            relativePath: entry.relativePath,
            totalBytes: entry.size,
          ),
        )
        .toList(growable: false);

    final dirPaths = offer.manifest.directoryEntries
        .map((d) => d.relativePath)
        .toList(growable: false);

    final nowTime = _now();
    final incomingOffer = IncomingTransferOffer(
      transferId: offer.transferId,
      senderDeviceId: offer.senderDeviceId,
      senderDeviceName: offer.senderDeviceName,
      senderPlatform: offer.senderPlatform,
      senderIp: remoteAddress.address,
      senderHttpPort: offer.senderHttpPort,
      files: fileStates,
      directoryPaths: dirPaths,
      totalBytes: offer.manifest.totalBytes,
      destinationLabel: destinationLabel,
      hasDestinationPermission: hasDest,
      conflictingPaths: List<String>.unmodifiable(conflicts),
      receivedAt: nowTime,
      expiresAt: nowTime.add(_approvalTimeout),
      skippedCount: offer.manifest.skippedCount,
    );

    final sessionState = TransferSessionState(
      transferId: offer.transferId,
      direction: TransferDirection.incoming,
      peerDeviceId: offer.senderDeviceId,
      peerDeviceName: offer.senderDeviceName,
      peerPlatform: offer.senderPlatform,
      peerIp: remoteAddress.address,
      peerPort: offer.senderHttpPort,
      status: TransferSessionStatus.awaitingApproval,
      files: fileStates,
      directoryCount: dirPaths.length,
      startedAt: nowTime,
      destinationLabel: destinationLabel,
      skippedCount: offer.manifest.skippedCount,
    );

    final runtime = _IncomingSessionRuntime(
      offer: incomingOffer,
      manifest: offer.manifest,
      state: sessionState,
      browserClientId: browserClientId,
    );
    runtime.approvalTimer = Timer(_approvalTimeout, () {
      if (runtime.state.status == TransferSessionStatus.awaitingApproval) {
        unawaited(
          _finalizeIncomingTerminal(
            runtime,
            TransferSessionStatus.declined,
            errorMessage: 'Transfer approval request expired.',
          ),
        );
      }
    });

    final offerSecret = _tokenManager.createOfferSecret(
      transferId: offer.transferId,
      senderDeviceId: offer.senderDeviceId,
      ttl: _approvalTimeout,
    );

    _incoming[offer.transferId] = runtime;
    _emitState(sessionChanged: sessionState);

    return TransferHttpResponse(
      statusCode: HttpStatus.accepted,
      body: <String, dynamic>{
        'transferId': offer.transferId,
        'status': 'awaitingApproval',
        'offerSecret': offerSecret,
        'expiresAt': incomingOffer.expiresAt.toUtc().millisecondsSinceEpoch,
      },
    );
  }

  Future<TransferHttpResponse> acceptIncomingTransfer(
    String transferId, {
    FileConflictPolicy conflictPolicy = FileConflictPolicy.rename,
  }) async {
    final runtime = _incoming[transferId];
    if (runtime == null) {
      return _httpError(
        HttpStatus.notFound,
        'TRANSFER_NOT_FOUND',
        'Transfer offer not found.',
      );
    }

    if (runtime.state.status != TransferSessionStatus.awaitingApproval) {
      return _httpError(
        HttpStatus.conflict,
        'INVALID_STATE',
        'Transfer is no longer awaiting approval.',
      );
    }

    if (!await _fileSystem.hasValidDestination()) {
      return _httpError(
        HttpStatus.preconditionFailed,
        'DESTINATION_UNAVAILABLE',
        'Please select a valid save folder before accepting.',
      );
    }

    runtime.approvalTimer?.cancel();
    runtime.approvalTimer = null;

    try {
      for (final dir in runtime.offer.directoryPaths) {
        await _fileSystem.ensureDirectory(dir);
      }
    } catch (error) {
      return _httpError(
        HttpStatus.internalServerError,
        'DESTINATION_WRITE_ERROR',
        'Could not prepare destination folder: $error',
      );
    }

    final uploadToken = _tokenManager.issueUploadToken(
      transferId,
      ttl: NetworkConstants.transferSessionTtl,
    );
    runtime.uploadToken = uploadToken;
    runtime.conflictPolicy = conflictPolicy;
    _speedTrackers[transferId] = SpeedTracker(
      startedAtMs: _now().millisecondsSinceEpoch,
    );

    final destLabel = await _fileSystem.getDestinationDisplayName();
    final updated = runtime.state.copyWith(
      status: TransferSessionStatus.transferring,
      destinationLabel: () => destLabel,
    );
    runtime.state = updated;

    if (!runtime.approvalSignal.isCompleted) {
      runtime.approvalSignal.complete();
    }
    _emitState(sessionChanged: updated);
    await _updateForegroundNotification();

    // Handle 0-file folder-only transfers cleanly.
    if (runtime.state.files.isEmpty) {
      await _finalizeIncomingTerminal(runtime, TransferSessionStatus.completed);
    }

    return TransferHttpResponse(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{
        'transferId': transferId,
        'status': 'accepted',
        'uploadToken': uploadToken,
        'destinationLabel': destLabel,
      },
    );
  }

  Future<TransferHttpResponse> declineIncomingTransfer(
    String transferId, {
    String reason = 'Declined by receiver.',
  }) async {
    final runtime = _incoming[transferId];
    if (runtime == null) {
      return _httpError(
        HttpStatus.notFound,
        'TRANSFER_NOT_FOUND',
        'Transfer offer not found.',
      );
    }

    await _finalizeIncomingTerminal(
      runtime,
      TransferSessionStatus.declined,
      errorMessage: reason,
    );
    return const TransferHttpResponse(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{'status': 'declined'},
    );
  }

  Future<TransferHttpResponse> handleStatusRequest({
    required String transferId,
    required String? offerSecret,
    required String? authHeader,
    int waitMs = 0,
  }) async {
    final runtime = _incoming[transferId];
    if (runtime == null) {
      return _httpError(
        HttpStatus.notFound,
        'TRANSFER_NOT_FOUND',
        'Transfer not found.',
      );
    }

    final secretValid = _tokenManager.validateOfferSecret(
      transferId: transferId,
      offerSecret: offerSecret,
    );
    final bearerValid = _tokenManager.validateBearerToken(
      transferId: transferId,
      authorizationHeader: authHeader,
    );

    if (!secretValid && !bearerValid) {
      return _httpError(
        HttpStatus.unauthorized,
        'UNAUTHORIZED',
        'Invalid transfer authorization.',
      );
    }

    if (waitMs > 0 &&
        runtime.state.status == TransferSessionStatus.awaitingApproval &&
        !runtime.approvalSignal.isCompleted) {
      try {
        await runtime.approvalSignal.future.timeout(
          Duration(milliseconds: waitMs.clamp(100, 20000)),
        );
      } on TimeoutException {
        // Return current awaitingApproval state.
      }
    }

    return TransferHttpResponse(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{
        'transferId': transferId,
        'status': runtime.state.status.name,
        if (runtime.state.status == TransferSessionStatus.transferring &&
            secretValid)
          'uploadToken': runtime.uploadToken,
        if (runtime.state.destinationLabel != null)
          'destinationLabel': runtime.state.destinationLabel,
        if (runtime.state.errorMessage != null)
          'reason': runtime.state.errorMessage,
      },
    );
  }

  Future<TransferHttpResponse> handleIncomingFileUpload({
    required String transferId,
    required String fileId,
    required String? authHeader,
    required int offset,
    required Stream<List<int>> bodyStream,
    String? expectedSha256,
    bool isGzipEncoded = false,
  }) async {
    if (!_tokenManager.validateBearerToken(
      transferId: transferId,
      authorizationHeader: authHeader,
    )) {
      return _httpError(
        HttpStatus.unauthorized,
        'UNAUTHORIZED',
        'Invalid or expired transfer token.',
      );
    }

    final runtime = _incoming[transferId];
    if (runtime == null) {
      return _httpError(
        HttpStatus.notFound,
        'TRANSFER_NOT_FOUND',
        'Transfer session not found.',
      );
    }

    if (runtime.cancelled ||
        runtime.state.status == TransferSessionStatus.cancelled ||
        runtime.state.status == TransferSessionStatus.declined) {
      return _httpError(
        HttpStatus.conflict,
        'TRANSFER_CANCELLED',
        'Transfer has been cancelled.',
      );
    }

    TransferManifestEntry? entry;
    for (final candidate in runtime.manifest.fileEntries) {
      if (candidate.fileId == fileId) {
        entry = candidate;
        break;
      }
    }
    if (entry == null) {
      return _httpError(
        HttpStatus.notFound,
        'FILE_NOT_FOUND',
        'File ID not found in approved manifest.',
      );
    }

    if (offset < 0 || offset > entry.size) {
      return _httpError(
        HttpStatus.badRequest,
        'INVALID_OFFSET',
        'Resume offset is out of range.',
      );
    }

    FileDestination destination;
    try {
      destination = await _fileSystem.createDestination(
        relativePath: entry.relativePath,
        mimeType: entry.mimeType ?? 'application/octet-stream',
      );
    } catch (error) {
      return _httpError(
        HttpStatus.internalServerError,
        'STORAGE_ERROR',
        'Unable to open destination file: $error',
      );
    }

    runtime.activeDestinations[fileId] = destination;
    _updateIncomingFile(
      runtime,
      fileId,
      (f) => f.copyWith(
        status: TransferFileStatus.transferring,
        bytesTransferred: offset,
      ),
    );

    try {
      final result = await destination.writeStream(
        bodyStream,
        offset: offset,
        expectedTotalSize: entry.size,
        bufferSize: _settings.chunkSizeBytes,
        isGzipEncoded: isGzipEncoded,
        isCancelled: () => runtime.cancelled,
        onProgress: (written) {
          _updateIncomingProgressOnly(runtime, fileId, written);
        },
      );

      if (result.totalBytesOnDisk != entry.size) {
        await destination.abort();
        runtime.activeDestinations.remove(fileId);
        _updateIncomingFile(
          runtime,
          fileId,
          (f) => f.copyWith(
            status: TransferFileStatus.failed,
            errorMessage: () =>
                'Received ${result.totalBytesOnDisk} bytes, expected ${entry!.size}.',
          ),
        );
        return _httpError(
          HttpStatus.badRequest,
          'SIZE_MISMATCH',
          'Uploaded byte count does not match manifest size.',
        );
      }

      final normalizedExpectedSha = expectedSha256?.trim().toLowerCase();
      if (normalizedExpectedSha != null && normalizedExpectedSha.isNotEmpty) {
        runtime.activeDestinations.remove(fileId);
        if (result.sha256Hex.toLowerCase() != normalizedExpectedSha) {
          await destination.abort();
          _updateIncomingFile(
            runtime,
            fileId,
            (f) => f.copyWith(
              status: TransferFileStatus.failed,
              errorMessage: () => 'SHA-256 checksum mismatch.',
            ),
          );
          return _httpError(
            HttpStatus.unprocessableEntity,
            'CHECKSUM_MISMATCH',
            'SHA-256 verification failed.',
          );
        }

        final finalLocation = await destination.finalize(
          conflictPolicy: runtime.conflictPolicy,
        );
        _updateIncomingFile(
          runtime,
          fileId,
          (f) => f.copyWith(
            status: TransferFileStatus.completed,
            bytesTransferred: entry!.size,
            sha256: normalizedExpectedSha,
            savedLocation: finalLocation,
          ),
          recomputeSpeed: true,
        );

        if (runtime.state.completedFiles + runtime.state.failedFiles ==
            runtime.state.totalFiles) {
          final finalStatus = runtime.state.failedFiles == 0
              ? TransferSessionStatus.completed
              : TransferSessionStatus.partiallyCompleted;
          await _finalizeIncomingTerminal(runtime, finalStatus);
        }

        return TransferHttpResponse(
          statusCode: HttpStatus.ok,
          body: <String, dynamic>{
            'fileId': fileId,
            'receivedBytes': result.totalBytesOnDisk,
            'verified': true,
            'sha256': normalizedExpectedSha,
            'savedLocation': finalLocation,
          },
        );
      }

      runtime.stagedResults[fileId] = result;
      _updateIncomingFile(
        runtime,
        fileId,
        (f) => f.copyWith(
          status: TransferFileStatus.verifying,
          bytesTransferred: entry!.size,
        ),
      );

      return TransferHttpResponse(
        statusCode: HttpStatus.ok,
        body: <String, dynamic>{
          'fileId': fileId,
          'receivedBytes': result.totalBytesOnDisk,
        },
      );
    } on TransferCancelledException {
      await destination.abort();
      runtime.activeDestinations.remove(fileId);
      return _httpError(
        HttpStatus.conflict,
        'TRANSFER_CANCELLED',
        'Upload was cancelled.',
      );
    } catch (error) {
      _logger.warning('Incoming file stream failed for $fileId', error);
      _updateIncomingFile(
        runtime,
        fileId,
        (f) => f.copyWith(
          status: TransferFileStatus.failed,
          errorMessage: () => error.toString(),
        ),
      );
      return _httpError(
        HttpStatus.internalServerError,
        'STORAGE_WRITE_FAILED',
        'Failed writing file stream: $error',
      );
    }
  }

  Future<TransferHttpResponse> handleVerifyIncomingFile({
    required String transferId,
    required String fileId,
    required String? authHeader,
    required Map<String, dynamic> body,
  }) async {
    if (!_tokenManager.validateBearerToken(
      transferId: transferId,
      authorizationHeader: authHeader,
    )) {
      return _httpError(
        HttpStatus.unauthorized,
        'UNAUTHORIZED',
        'Invalid or expired transfer token.',
      );
    }

    final runtime = _incoming[transferId];
    final expectedSha = (body['sha256'] as String?)?.trim().toLowerCase();
    if (runtime == null || expectedSha == null || expectedSha.isEmpty) {
      return _httpError(
        HttpStatus.badRequest,
        'INVALID_VERIFY_REQUEST',
        'Missing sha256 digest.',
      );
    }

    final staged = runtime.stagedResults.remove(fileId);
    final destination = runtime.activeDestinations.remove(fileId);
    if (staged == null || destination == null) {
      return _httpError(
        HttpStatus.notFound,
        'STAGED_FILE_NOT_FOUND',
        'No staged file found to verify.',
      );
    }

    if (staged.sha256Hex.toLowerCase() != expectedSha) {
      await destination.abort();
      _updateIncomingFile(
        runtime,
        fileId,
        (f) => f.copyWith(
          status: TransferFileStatus.failed,
          errorMessage: () => 'SHA-256 checksum mismatch.',
        ),
      );
      return _httpError(
        HttpStatus.unprocessableEntity,
        'CHECKSUM_MISMATCH',
        'SHA-256 verification failed.',
      );
    }

    final finalLocation = await destination.finalize();
    _updateIncomingFile(
      runtime,
      fileId,
      (f) => f.copyWith(
        status: TransferFileStatus.completed,
        sha256: expectedSha,
        savedLocation: finalLocation,
      ),
      recomputeSpeed: true,
    );

    if (runtime.state.completedFiles + runtime.state.failedFiles ==
        runtime.state.totalFiles) {
      final finalStatus = runtime.state.failedFiles == 0
          ? TransferSessionStatus.completed
          : TransferSessionStatus.partiallyCompleted;
      await _finalizeIncomingTerminal(runtime, finalStatus);
    }

    return TransferHttpResponse(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{
        'verified': true,
        'fileId': fileId,
        'savedLocation': finalLocation,
      },
    );
  }

  Future<TransferHttpResponse> handleResumeOffsetsRequest({
    required String transferId,
    required String? authHeader,
  }) async {
    if (!_tokenManager.validateBearerToken(
      transferId: transferId,
      authorizationHeader: authHeader,
    )) {
      return _httpError(
        HttpStatus.unauthorized,
        'UNAUTHORIZED',
        'Invalid or expired transfer token.',
      );
    }

    final runtime = _incoming[transferId];
    if (runtime == null) {
      return _httpError(
        HttpStatus.notFound,
        'TRANSFER_NOT_FOUND',
        'Transfer session not found.',
      );
    }

    final offsets = <String, int>{};
    for (final entry in runtime.manifest.fileEntries) {
      final fileId = entry.fileId!;
      final fileState = runtime.state.files.firstWhere(
        (f) => f.fileId == fileId,
      );
      if (fileState.status == TransferFileStatus.completed) {
        offsets[fileId] = entry.size;
        continue;
      }
      try {
        final dest = await _fileSystem.createDestination(
          relativePath: entry.relativePath,
          mimeType: entry.mimeType ?? 'application/octet-stream',
        );
        final partial = await dest.getExistingPartialSize();
        offsets[fileId] = partial.clamp(0, entry.size);
      } catch (_) {
        offsets[fileId] = 0;
      }
    }

    return TransferHttpResponse(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{'transferId': transferId, 'offsets': offsets},
    );
  }

  Future<TransferHttpResponse> handleRemoteCancelRequest({
    required String transferId,
    required String? authHeader,
    required String? offerSecret,
  }) async {
    final authorized =
        _tokenManager.validateBearerToken(
          transferId: transferId,
          authorizationHeader: authHeader,
        ) ||
        _tokenManager.validateOfferSecret(
          transferId: transferId,
          offerSecret: offerSecret,
        );

    if (!authorized) {
      return _httpError(
        HttpStatus.unauthorized,
        'UNAUTHORIZED',
        'Invalid cancellation authorization.',
      );
    }

    await cancelTransfer(transferId, notifyPeer: false);
    return const TransferHttpResponse(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{'status': 'cancelled'},
    );
  }

  // ---------------------------------------------------------------------------
  // NATIVE -> BROWSER DOWNLOAD WORKFLOW (SHARED ENGINE)
  // ---------------------------------------------------------------------------

  Future<String> startOutgoingBrowserTransfer({
    required String browserClientId,
    required String browserClientName,
    required List<FileSource> sources,
    List<String> directoryPaths = const <String>[],
    int skippedCount = 0,
  }) async {
    if (sources.isEmpty) {
      throw ArgumentError('At least one file is required to start a transfer.');
    }

    final transferId = _uuidGenerator.generateV4();
    final entries = <TransferManifestEntry>[
      for (final dir in directoryPaths)
        TransferManifestEntry(
          relativePath: dir,
          type: ManifestEntryType.directory,
        ),
      for (final src in sources)
        TransferManifestEntry(
          fileId: src.fileId,
          relativePath: src.relativePath,
          type: ManifestEntryType.file,
          size: src.size,
          mimeType: src.mimeType,
          modifiedAt: src.lastModified,
        ),
    ];

    final manifest = TransferManifest(
      transferId: transferId,
      entries: entries,
      skippedCount: skippedCount,
    );

    final fileStates = sources
        .map(
          (src) => TransferFileState(
            fileId: src.fileId,
            name: src.name,
            relativePath: src.relativePath,
            totalBytes: src.size,
          ),
        )
        .toList(growable: false);

    final initialSession = TransferSessionState(
      transferId: transferId,
      direction: TransferDirection.outgoing,
      peerDeviceId: browserClientId,
      peerDeviceName: browserClientName,
      peerPlatform: DevicePlatform.web,
      peerIp: 'browser',
      peerPort: _getHttpPort() ?? 0,
      status: TransferSessionStatus.awaitingApproval,
      files: fileStates,
      directoryCount: directoryPaths.length,
      startedAt: _now(),
      destinationLabel: 'Browser Download',
      skippedCount: skippedCount,
    );

    final runtime = _OutgoingSessionRuntime(
      state: initialSession,
      sourcesById: {for (final s in sources) s.fileId: s},
      directoryPaths: directoryPaths,
      manifest: manifest,
      browserClientId: browserClientId,
    );

    runtime.approvalTimer = Timer(_approvalTimeout, () {
      if (runtime.state.status == TransferSessionStatus.awaitingApproval) {
        unawaited(
          _finalizeOutgoingTerminal(
            runtime,
            TransferSessionStatus.declined,
            errorMessage: 'Browser approval timed out.',
          ),
        );
      }
    });

    _outgoing[transferId] = runtime;
    _emitState(sessionChanged: initialSession);

    final identity = _getIdentity();
    _onBrowserEvent?.call(browserClientId, <String, dynamic>{
      'type': 'transfer_offer',
      'transfer': <String, dynamic>{
        'transferId': transferId,
        'senderDeviceName': identity.deviceName,
        'senderPlatform': identity.platform.wireValue,
        'totalFiles': initialSession.totalFiles,
        'totalBytes': initialSession.totalBytes,
        'directoryPaths': directoryPaths,
        'files': sources
            .map(
              (s) => <String, dynamic>{
                'fileId': s.fileId,
                'name': s.name,
                'relativePath': s.relativePath,
                'size': s.size,
                'mimeType': s.mimeType,
              },
            )
            .toList(growable: false),
      },
    });

    return transferId;
  }

  Future<TransferHttpResponse> acceptBrowserDownloadTransfer({
    required String transferId,
    required String browserClientId,
  }) async {
    final runtime = _outgoing[transferId];
    if (runtime == null || runtime.browserClientId != browserClientId) {
      return _httpError(
        HttpStatus.notFound,
        'TRANSFER_NOT_FOUND',
        'Transfer offer not found.',
      );
    }
    if (runtime.state.status != TransferSessionStatus.awaitingApproval) {
      return _httpError(
        HttpStatus.conflict,
        'INVALID_STATE',
        'Transfer is no longer awaiting approval.',
      );
    }

    runtime.approvalTimer?.cancel();
    runtime.approvalTimer = null;
    _speedTrackers[transferId] = SpeedTracker(
      startedAtMs: _now().millisecondsSinceEpoch,
    );
    _updateOutgoingState(
      runtime,
      runtime.state.copyWith(status: TransferSessionStatus.transferring),
    );
    await _updateForegroundNotification();

    return TransferHttpResponse(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{
        'transferId': transferId,
        'status': 'transferring',
        'files': runtime.state.files
            .map(
              (f) => <String, dynamic>{
                'fileId': f.fileId,
                'name': f.name,
                'relativePath': f.relativePath,
                'size': f.totalBytes,
              },
            )
            .toList(growable: false),
      },
    );
  }

  Future<TransferHttpResponse> declineBrowserDownloadTransfer({
    required String transferId,
    required String browserClientId,
  }) async {
    final runtime = _outgoing[transferId];
    if (runtime == null || runtime.browserClientId != browserClientId) {
      return _httpError(
        HttpStatus.notFound,
        'TRANSFER_NOT_FOUND',
        'Transfer offer not found.',
      );
    }
    runtime.approvalTimer?.cancel();
    runtime.approvalTimer = null;
    await _finalizeOutgoingTerminal(
      runtime,
      TransferSessionStatus.declined,
      errorMessage: 'Declined in browser.',
    );
    return const TransferHttpResponse(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{'status': 'declined'},
    );
  }

  /// Streams a file directly from [FileSource] to a browser [HttpResponse]
  /// with bounded memory, real-time progress, and streaming SHA-256 tracking.
  Future<void> streamOutgoingFileForBrowser({
    required String transferId,
    required String fileId,
    required String browserClientId,
    required HttpResponse response,
    int offset = 0,
  }) async {
    final runtime = _outgoing[transferId];
    if (runtime == null || runtime.browserClientId != browserClientId) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    if (runtime.state.status != TransferSessionStatus.transferring ||
        runtime.cancelled) {
      response.statusCode = HttpStatus.forbidden;
      await response.close();
      return;
    }

    final source = runtime.sourcesById[fileId];
    if (source == null) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }

    if (offset < 0 || offset >= (source.size == 0 ? 1 : source.size)) {
      if (!(source.size == 0 && offset == 0)) {
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        await response.close();
        return;
      }
    }

    final remaining = source.size - offset;
    response.statusCode = offset > 0
        ? HttpStatus.partialContent
        : HttpStatus.ok;
    response.headers.contentType = ContentType.binary;
    response.headers.set('Accept-Ranges', 'bytes');
    final asciiFallback = source.name
        .replaceAll(RegExp(r'[^\x20-\x7E]'), '_')
        .replaceAll('"', '_')
        .replaceAll('\\', '_');
    response.headers.set(
      'Content-Disposition',
      'attachment; filename="$asciiFallback"; filename*=UTF-8\'\'${Uri.encodeComponent(source.name)}',
    );
    response.contentLength = remaining;
    if (offset > 0 && source.size > 0) {
      response.headers.set(
        'Content-Range',
        'bytes $offset-${source.size - 1}/${source.size}',
      );
    }

    _updateOutgoingFile(
      runtime,
      fileId,
      (f) => f.copyWith(
        status: TransferFileStatus.transferring,
        bytesTransferred: offset,
      ),
    );

    final hasher = offset == 0 ? StreamingSha256Sink() : null;
    var sent = offset;
    try {
      final stream = await source.openRead(
        offset: offset,
        chunkSize: _settings.chunkSizeBytes,
      );
      await response.addStream(
        stream.map((chunk) {
          if (runtime.cancelled) {
            throw const TransferProtocolException(
              'STOPPED',
              'Browser transfer cancelled.',
            );
          }
          if (chunk.isEmpty) return chunk;
          hasher?.add(chunk);
          sent += chunk.length;
          _updateOutgoingProgressOnly(runtime, fileId, sent);
          return chunk;
        }),
      );

      if (runtime.cancelled) {
        hasher?.discard();
        await response.close();
        return;
      }

      final shaHex = hasher != null
          ? hasher.close()
          : await TransferIntegrity.computeSha256(
              await source.openRead(
                offset: 0,
                chunkSize: _settings.chunkSizeBytes,
              ),
            );
      runtime.computedHashes[fileId] = shaHex;

      _updateOutgoingFile(
        runtime,
        fileId,
        (f) => f.copyWith(
          bytesTransferred: source.size,
          status: TransferFileStatus.verifying,
          sha256: shaHex,
        ),
        recomputeSpeed: true,
      );
      await response.close();
    } catch (error) {
      hasher?.discard();
      _logger.warning('Browser download stream error for $fileId', error);
      if (!runtime.cancelled) {
        _updateOutgoingFile(
          runtime,
          fileId,
          (f) => f.copyWith(
            status: TransferFileStatus.failed,
            errorMessage: () => 'Browser download interrupted: $error',
          ),
        );
      }
      try {
        await response.close();
      } catch (_) {}
    }
  }

  /// Marks a browser-downloaded file verified & completed (comparing optional
  /// client-computed SHA-256 against the server-computed digest).
  Future<TransferHttpResponse> acknowledgeBrowserDownload({
    required String transferId,
    required String fileId,
    required String browserClientId,
    String? clientSha256,
  }) async {
    final runtime = _outgoing[transferId];
    if (runtime == null || runtime.browserClientId != browserClientId) {
      return _httpError(
        HttpStatus.notFound,
        'TRANSFER_NOT_FOUND',
        'Transfer not found.',
      );
    }
    final expectedSha = runtime.computedHashes[fileId];
    if (expectedSha == null) {
      return _httpError(
        HttpStatus.conflict,
        'FILE_NOT_STREAMED',
        'File stream has not completed yet.',
      );
    }

    if (clientSha256 != null &&
        clientSha256.trim().isNotEmpty &&
        clientSha256.trim().toLowerCase() != expectedSha.toLowerCase()) {
      _updateOutgoingFile(
        runtime,
        fileId,
        (f) => f.copyWith(
          status: TransferFileStatus.failed,
          errorMessage: () => 'SHA-256 checksum mismatch in browser.',
        ),
      );
      return _httpError(
        HttpStatus.unprocessableEntity,
        'CHECKSUM_MISMATCH',
        'Browser SHA-256 verification failed.',
      );
    }

    _updateOutgoingFile(
      runtime,
      fileId,
      (f) =>
          f.copyWith(status: TransferFileStatus.completed, sha256: expectedSha),
      recomputeSpeed: true,
    );

    if (runtime.state.completedFiles + runtime.state.failedFiles ==
        runtime.state.totalFiles) {
      final finalStatus = runtime.state.failedFiles == 0
          ? TransferSessionStatus.completed
          : TransferSessionStatus.partiallyCompleted;
      await _finalizeOutgoingTerminal(runtime, finalStatus);
    }

    return TransferHttpResponse(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{
        'verified': true,
        'sha256': expectedSha,
        'fileId': fileId,
      },
    );
  }

  Future<void> cancelBrowserClientTransfers(String browserClientId) async {
    final activeIds = <String>[
      for (final e in _incoming.entries)
        if (e.value.browserClientId == browserClientId &&
            !e.value.state.status.isTerminal)
          e.key,
      for (final e in _outgoing.entries)
        if (e.value.browserClientId == browserClientId &&
            !e.value.state.status.isTerminal)
          e.key,
    ];
    for (final id in activeIds) {
      await cancelTransfer(id, notifyPeer: false);
    }
  }

  // ---------------------------------------------------------------------------
  // SHARED CANCEL & COMPLETION HELPERS
  // ---------------------------------------------------------------------------

  Future<void> cancelTransfer(
    String transferId, {
    bool notifyPeer = true,
  }) async {
    final outRuntime = _outgoing[transferId];
    if (outRuntime != null && !outRuntime.state.status.isTerminal) {
      outRuntime.cancelled = true;
      _httpClient.abortAllActiveUploads();
      if (notifyPeer) {
        await _httpClient.notifyCancel(
          targetIp: outRuntime.state.peerIp,
          targetPort: outRuntime.state.peerPort,
          transferId: transferId,
          uploadToken: outRuntime.uploadToken,
          offerSecret: outRuntime.offerSecret,
        );
      }
      await _finalizeOutgoingTerminal(
        outRuntime,
        TransferSessionStatus.cancelled,
        errorMessage: 'Cancelled by user.',
      );
    }

    final inRuntime = _incoming[transferId];
    if (inRuntime != null && !inRuntime.state.status.isTerminal) {
      inRuntime.cancelled = true;
      for (final dest in inRuntime.activeDestinations.values.toList()) {
        await dest.abort();
      }
      inRuntime.activeDestinations.clear();
      inRuntime.stagedResults.clear();

      // Clean up any partial staging files for incomplete entries.
      for (final entry in inRuntime.manifest.fileEntries) {
        final state = inRuntime.state.files.firstWhere(
          (f) => f.fileId == entry.fileId,
        );
        if (state.status != TransferFileStatus.completed) {
          try {
            final dest = await _fileSystem.createDestination(
              relativePath: entry.relativePath,
            );
            await dest.abort();
          } catch (_) {}
        }
      }

      await _finalizeIncomingTerminal(
        inRuntime,
        TransferSessionStatus.cancelled,
        errorMessage: 'Transfer cancelled.',
      );
    }

    await _updateForegroundNotification();
  }

  Future<void> _finalizeOutgoingTerminal(
    _OutgoingSessionRuntime runtime,
    TransferSessionStatus status, {
    String? errorMessage,
  }) async {
    runtime.approvalTimer?.cancel();
    runtime.approvalTimer = null;
    final completedAt = _now();
    final updatedFiles = runtime.state.files
        .map((f) {
          if (status == TransferSessionStatus.cancelled &&
              f.status != TransferFileStatus.completed) {
            return f.copyWith(status: TransferFileStatus.cancelled);
          }
          return f;
        })
        .toList(growable: false);
    runtime.syncFiles(updatedFiles);

    final tracker = _speedTrackers.remove(runtime.state.transferId);
    _lastEmitMs.remove(runtime.state.transferId);
    final totalBytes = runtime.state.totalBytes;
    final transferred = updatedFiles.fold<int>(
      0,
      (sum, f) => sum + f.bytesTransferred,
    );
    final finalMetrics = tracker?.record(
      nowMs: completedAt.millisecondsSinceEpoch,
      bytesTransferred: transferred,
      totalBytes: totalBytes,
    );
    final avgSpeed =
        finalMetrics?.averageBytesPerSec ??
        runtime.state.averageSpeedBytesPerSec;
    final peakSpeed =
        finalMetrics?.peakBytesPerSec ?? runtime.state.peakSpeedBytesPerSec;
    if (avgSpeed > 0) _lastObservedAverageSpeed = avgSpeed;
    if (peakSpeed > _peakObservedSpeed) _peakObservedSpeed = peakSpeed;

    final finalState = runtime.state.copyWith(
      status: status,
      files: List<TransferFileState>.unmodifiable(runtime.mutableFiles),
      completedAt: () => completedAt,
      speedBytesPerSec: 0,
      averageSpeedBytesPerSec: avgSpeed,
      peakSpeedBytesPerSec: peakSpeed,
      estimatedRemaining: () => Duration.zero,
      errorMessage: () => errorMessage,
    );
    _updateOutgoingState(runtime, finalState);

    await _recordHistory(finalState);
    await _updateForegroundNotification(force: true);
  }

  Future<void> _finalizeIncomingTerminal(
    _IncomingSessionRuntime runtime,
    TransferSessionStatus status, {
    String? errorMessage,
  }) async {
    runtime.approvalTimer?.cancel();
    runtime.approvalTimer = null;

    if (!runtime.approvalSignal.isCompleted) {
      runtime.approvalSignal.complete();
    }

    if (status == TransferSessionStatus.completed) {
      _tokenManager.revoke(runtime.state.transferId);
    } else if (status == TransferSessionStatus.declined ||
        status == TransferSessionStatus.cancelled) {
      _tokenManager.revokeUploadToken(runtime.state.transferId);
    }

    final completedAt = _now();
    final updatedFiles = runtime.state.files
        .map((f) {
          if (status == TransferSessionStatus.cancelled &&
              f.status != TransferFileStatus.completed) {
            return f.copyWith(status: TransferFileStatus.cancelled);
          }
          return f;
        })
        .toList(growable: false);
    for (var i = 0; i < updatedFiles.length; i++) {
      runtime.mutableFiles[i] = updatedFiles[i];
    }

    final tracker = _speedTrackers.remove(runtime.state.transferId);
    _lastEmitMs.remove(runtime.state.transferId);
    final totalBytes = runtime.state.totalBytes;
    final transferred = updatedFiles.fold<int>(
      0,
      (sum, f) => sum + f.bytesTransferred,
    );
    final finalMetrics = tracker?.record(
      nowMs: completedAt.millisecondsSinceEpoch,
      bytesTransferred: transferred,
      totalBytes: totalBytes,
    );
    final avgSpeed =
        finalMetrics?.averageBytesPerSec ??
        runtime.state.averageSpeedBytesPerSec;
    final peakSpeed =
        finalMetrics?.peakBytesPerSec ?? runtime.state.peakSpeedBytesPerSec;
    if (avgSpeed > 0) _lastObservedAverageSpeed = avgSpeed;
    if (peakSpeed > _peakObservedSpeed) _peakObservedSpeed = peakSpeed;

    final finalState = runtime.state.copyWith(
      status: status,
      files: List<TransferFileState>.unmodifiable(runtime.mutableFiles),
      completedAt: () => completedAt,
      speedBytesPerSec: 0,
      averageSpeedBytesPerSec: avgSpeed,
      peakSpeedBytesPerSec: peakSpeed,
      estimatedRemaining: () => Duration.zero,
      errorMessage: () => errorMessage,
    );
    runtime.state = finalState;

    _emitState(sessionChanged: finalState);
    await _recordHistory(finalState);
    await _updateForegroundNotification(force: true);
  }

  Future<void> _recordHistory(TransferSessionState state) async {
    try {
      await _historyRepository.addEntry(
        TransferHistoryEntry(
          transferId: state.transferId,
          direction: state.direction,
          peerDeviceId: state.peerDeviceId,
          peerDeviceName: state.peerDeviceName,
          peerPlatform: state.peerPlatform,
          fileNames: state.files
              .map((f) => f.name)
              .take(20)
              .toList(growable: false),
          fileCount: state.totalFiles,
          totalBytes: state.totalBytes,
          completedAt: state.completedAt ?? _now(),
          status: state.status,
          destinationLabel: state.destinationLabel,
          failureReason: state.errorMessage,
        ),
      );
    } catch (error) {
      _logger.warning('Failed to persist transfer history entry', error);
    }
  }

  void _updateOutgoingProgressOnly(
    _OutgoingSessionRuntime runtime,
    String fileId,
    int sentBytes,
  ) {
    final idx = runtime.fileIndexById[fileId];
    if (idx == null) return;
    final current = runtime.mutableFiles[idx];
    runtime.mutableFiles[idx] = current.copyWith(
      bytesTransferred: sentBytes,
      status: sentBytes >= current.totalBytes
          ? TransferFileStatus.verifying
          : TransferFileStatus.transferring,
    );

    final nowMs = _now().millisecondsSinceEpoch;
    final lastEmit = _lastEmitMs[runtime.state.transferId] ?? 0;
    if (nowMs - lastEmit < NetworkConstants.progressUiThrottleMs) {
      return;
    }
    _lastEmitMs[runtime.state.transferId] = nowMs;

    var next = runtime.state.copyWith(
      files: List<TransferFileState>.unmodifiable(runtime.mutableFiles),
    );
    next = _withSpeedMetrics(next);
    _updateOutgoingState(runtime, next);
  }

  void _updateIncomingProgressOnly(
    _IncomingSessionRuntime runtime,
    String fileId,
    int writtenBytes,
  ) {
    final idx = runtime.fileIndexById[fileId];
    if (idx == null) return;
    final current = runtime.mutableFiles[idx];
    runtime.mutableFiles[idx] = current.copyWith(
      bytesTransferred: writtenBytes,
    );

    final nowMs = _now().millisecondsSinceEpoch;
    final lastEmit = _lastEmitMs[runtime.state.transferId] ?? 0;
    if (nowMs - lastEmit < NetworkConstants.progressUiThrottleMs) {
      return;
    }
    _lastEmitMs[runtime.state.transferId] = nowMs;

    var next = runtime.state.copyWith(
      files: List<TransferFileState>.unmodifiable(runtime.mutableFiles),
    );
    next = _withSpeedMetrics(next);
    runtime.state = next;
    _emitState(sessionChanged: next);
    unawaited(_updateForegroundNotification());
  }

  void _updateOutgoingFile(
    _OutgoingSessionRuntime runtime,
    String fileId,
    TransferFileState Function(TransferFileState) transform, {
    bool recomputeSpeed = false,
  }) {
    final idx = runtime.fileIndexById[fileId];
    if (idx != null) {
      runtime.mutableFiles[idx] = transform(runtime.mutableFiles[idx]);
    }
    var next = runtime.state.copyWith(
      files: List<TransferFileState>.unmodifiable(runtime.mutableFiles),
    );
    if (recomputeSpeed) {
      next = _withSpeedMetrics(next);
    }
    _lastEmitMs[runtime.state.transferId] = _now().millisecondsSinceEpoch;
    _updateOutgoingState(runtime, next);
  }

  void _updateIncomingFile(
    _IncomingSessionRuntime runtime,
    String fileId,
    TransferFileState Function(TransferFileState) transform, {
    bool recomputeSpeed = false,
  }) {
    final idx = runtime.fileIndexById[fileId];
    if (idx != null) {
      runtime.mutableFiles[idx] = transform(runtime.mutableFiles[idx]);
    }
    var next = runtime.state.copyWith(
      files: List<TransferFileState>.unmodifiable(runtime.mutableFiles),
    );
    if (recomputeSpeed) {
      next = _withSpeedMetrics(next);
    }
    _lastEmitMs[runtime.state.transferId] = _now().millisecondsSinceEpoch;
    runtime.state = next;
    _emitState(sessionChanged: next);
  }

  TransferSessionState _withSpeedMetrics(TransferSessionState state) {
    final tracker = _speedTrackers[state.transferId];
    if (tracker == null) return state;

    final metrics = tracker.record(
      nowMs: _now().millisecondsSinceEpoch,
      bytesTransferred: state.bytesTransferred,
      totalBytes: state.totalBytes,
    );
    if (metrics.peakBytesPerSec > _peakObservedSpeed) {
      _peakObservedSpeed = metrics.peakBytesPerSec;
    }

    return state.copyWith(
      speedBytesPerSec: metrics.currentBytesPerSec,
      averageSpeedBytesPerSec: metrics.averageBytesPerSec,
      peakSpeedBytesPerSec: metrics.peakBytesPerSec,
      estimatedRemaining: () => metrics.estimatedRemaining,
    );
  }

  void _updateOutgoingState(
    _OutgoingSessionRuntime runtime,
    TransferSessionState next,
  ) {
    runtime.state = next;
    _emitState(sessionChanged: next);
    if (next.status == TransferSessionStatus.transferring) {
      unawaited(_updateForegroundNotification());
    }
  }

  Future<void> _updateForegroundNotification({bool force = false}) async {
    if (!_settings.notificationsEnabled) {
      await _foregroundService.stop();
      return;
    }
    final active = currentState.activeSessions
        .where((s) => s.status == TransferSessionStatus.transferring)
        .toList(growable: false);
    if (active.isEmpty) {
      await _foregroundService.stop();
      return;
    }
    final nowMs = _now().millisecondsSinceEpoch;
    if (!force && nowMs - _lastNotifMs < 400) {
      return;
    }
    _lastNotifMs = nowMs;

    final primary = active.first;
    final verb = primary.direction == TransferDirection.outgoing
        ? 'Sending to'
        : 'Receiving from';
    await _foregroundService.startOrUpdate(
      transferId: primary.transferId,
      title: '$verb ${primary.peerDeviceName}',
      text:
          '${primary.completedFiles}/${primary.totalFiles} files • ${primary.percentage}%',
      progressPercent: primary.percentage,
    );
  }

  TransferManagerState _snapshot() {
    final allSessions = <TransferSessionState>[
      ..._outgoing.values.map((e) => e.state),
      ..._incoming.values.map((e) => e.state),
    ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    final pending =
        _incoming.values
            .where(
              (e) => e.state.status == TransferSessionStatus.awaitingApproval,
            )
            .map((e) => e.offer)
            .toList()
          ..sort((a, b) => a.receivedAt.compareTo(b.receivedAt));

    return TransferManagerState(
      sessions: List<TransferSessionState>.unmodifiable(allSessions),
      pendingOffers: List<IncomingTransferOffer>.unmodifiable(pending),
      receivingEnabled: _receivingEnabled,
    );
  }

  void _syncScreenWakeLock() {
    final anyTransferring =
        _outgoing.values.any(
          (r) => r.state.status == TransferSessionStatus.transferring,
        ) ||
        _incoming.values.any(
          (r) => r.state.status == TransferSessionStatus.transferring,
        );
    if (anyTransferring && !_screenWakeLock.isHeld) {
      unawaited(_screenWakeLock.acquire());
    } else if (!anyTransferring && _screenWakeLock.isHeld) {
      unawaited(_screenWakeLock.release());
    }
  }

  void _emitState({TransferSessionState? sessionChanged}) {
    _syncScreenWakeLock();
    if (!_stateController.isClosed) {
      _stateController.add(_snapshot());
    }
    if (sessionChanged != null) {
      final controller = _sessionEventStreams[sessionChanged.transferId];
      if (controller != null && !controller.isClosed) {
        controller.add(sessionChanged);
      }
      final browserId =
          _incoming[sessionChanged.transferId]?.browserClientId ??
          _outgoing[sessionChanged.transferId]?.browserClientId;
      if (browserId != null) {
        final uploadToken =
            sessionChanged.direction == TransferDirection.incoming &&
                sessionChanged.status == TransferSessionStatus.transferring
            ? _incoming[sessionChanged.transferId]?.uploadToken
            : null;
        _onBrowserEvent?.call(browserId, <String, dynamic>{
          'type': 'transfer_update',
          'transfer': <String, dynamic>{
            'transferId': sessionChanged.transferId,
            'direction': sessionChanged.direction.name,
            'status': sessionChanged.status.name,
            'percentage': sessionChanged.percentage,
            'bytesTransferred': sessionChanged.bytesTransferred,
            'totalBytes': sessionChanged.totalBytes,
            'speedBytesPerSec': sessionChanged.speedBytesPerSec,
            'averageSpeedBytesPerSec': sessionChanged.averageSpeedBytesPerSec,
            'peakSpeedBytesPerSec': sessionChanged.peakSpeedBytesPerSec,
            'completedFiles': sessionChanged.completedFiles,
            'totalFiles': sessionChanged.totalFiles,
            'failedFiles': sessionChanged.failedFiles,
            'currentFileName': sessionChanged.currentFile?.name,
            'errorMessage': ?sessionChanged.errorMessage,
            'uploadToken': ?uploadToken,
            'files': sessionChanged.files
                .map(
                  (f) => <String, dynamic>{
                    'fileId': f.fileId,
                    'name': f.name,
                    'relativePath': f.relativePath,
                    'bytesTransferred': f.bytesTransferred,
                    'totalBytes': f.totalBytes,
                    'status': f.status.name,
                    'errorMessage': ?f.errorMessage,
                  },
                )
                .toList(growable: false),
          },
        });
      }
    }
  }

  TransferHttpResponse _httpError(int code, String errorCode, String message) {
    return TransferHttpResponse(
      statusCode: code,
      body: <String, dynamic>{'errorCode': errorCode, 'error': message},
    );
  }

  Future<void> dispose() async {
    for (final entry in _incoming.values) {
      entry.approvalTimer?.cancel();
      if (!entry.approvalSignal.isCompleted) {
        entry.approvalSignal.complete();
      }
    }
    _incoming.clear();
    _outgoing.clear();
    _speedTrackers.clear();
    _lastEmitMs.clear();
    _httpClient.dispose();
    _tokenManager.clear();
    await _screenWakeLock.release();
    await _foregroundService.stop();
    for (final controller in _sessionEventStreams.values) {
      await controller.close();
    }
    _sessionEventStreams.clear();
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
  }
}
