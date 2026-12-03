import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

enum PairingErrorKind {
  networkUnreachable,
  timedOut,
  declined,
  invalidToken,
  expiredToken,
  alreadyUsed,
  conflict,
  protocolMismatch,
  invalidResponse,
  cancelled,
}

class PairingException implements Exception {
  const PairingException(this.kind, this.message);

  final PairingErrorKind kind;
  final String message;

  @override
  String toString() => message;
}

class PairedPeerDetails {
  const PairedPeerDetails({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.ipAddress,
    required this.httpPort,
    required this.capabilities,
  });

  final String deviceId;
  final String deviceName;
  final DevicePlatform platform;
  final String ipAddress;
  final int httpPort;
  final List<String> capabilities;
}

/// Outbound HTTP client executing the 3-step SimpleShare pairing handshake.
class PairingHttpClient {
  PairingHttpClient({
    Duration requestTimeout = NetworkConstants.httpRequestTimeout,
    Duration approvalWaitLimit = NetworkConstants.pairingApprovalTimeout,
  }) : _requestTimeout = requestTimeout,
       _approvalWaitLimit = approvalWaitLimit;

  final Duration _requestTimeout;
  final Duration _approvalWaitLimit;

  /// Executes `POST /api/v1/pair` -> `POST /api/v1/pair/confirm` ->
  /// `POST /api/v1/pair/complete` against a remote SimpleShare HTTP server.
  Future<PairedPeerDetails> pairWithPeer({
    required String targetIp,
    required int targetPort,
    required DeviceIdentity localIdentity,
    required int localHttpPort,
    required ConnectionMethod method,
    String? pairingSessionId,
    String? pairingToken,
    void Function(ConnectionStatus status)? onStageChanged,
    bool Function()? isCancelled,
  }) async {
    final client = HttpClient()..connectionTimeout = _requestTimeout;
    try {
      onStageChanged?.call(ConnectionStatus.connecting);

      final initResp = await _postJson(
        client: client,
        ip: targetIp,
        port: targetPort,
        path: NetworkConstants.pairEndpoint,
        timeout: _requestTimeout,
        payload: <String, dynamic>{
          'protocolVersion': localIdentity.protocolVersion,
          'deviceId': localIdentity.deviceId,
          'deviceName': localIdentity.deviceName,
          'platform': localIdentity.platform.wireValue,
          'httpPort': localHttpPort,
          'connectionMethod': method.wireValue,
          'pairingSessionId': ?pairingSessionId,
          'pairingToken': ?pairingToken,
          'capabilities': localIdentity.capabilities,
        },
      );

      final handshakeId = initResp['handshakeId'] as String?;
      if (handshakeId == null || handshakeId.isEmpty) {
        throw const PairingException(
          PairingErrorKind.invalidResponse,
          'Peer returned an invalid handshake response.',
        );
      }

      onStageChanged?.call(ConnectionStatus.awaitingApproval);

      final deadline = DateTime.now().add(_approvalWaitLimit);
      Map<String, dynamic>? approvedPayload;

      while (DateTime.now().isBefore(deadline)) {
        if (isCancelled?.call() ?? false) {
          throw const PairingException(
            PairingErrorKind.cancelled,
            'Connection attempt was cancelled.',
          );
        }

        final remaining = deadline.difference(DateTime.now());
        final pollTimeout = remaining < const Duration(seconds: 30)
            ? remaining + const Duration(seconds: 2)
            : const Duration(seconds: 30);

        final confirmResp = await _postJson(
          client: client,
          ip: targetIp,
          port: targetPort,
          path: NetworkConstants.pairConfirmEndpoint,
          timeout: pollTimeout,
          payload: <String, dynamic>{
            'handshakeId': handshakeId,
            'deviceId': localIdentity.deviceId,
          },
        );

        final status = confirmResp['status'] as String?;
        if (status == 'approved') {
          approvedPayload = confirmResp;
          break;
        }
        if (status != 'awaitingApproval') {
          throw const PairingException(
            PairingErrorKind.invalidResponse,
            'Unexpected confirmation state from peer.',
          );
        }
      }

      if (approvedPayload == null) {
        throw const PairingException(
          PairingErrorKind.timedOut,
          'Timed out waiting for the other device to accept.',
        );
      }

      final approvalToken = approvedPayload['approvalToken'] as String?;
      final remoteId = approvedPayload['deviceId'] as String?;
      final remoteName = approvedPayload['deviceName'] as String?;
      final remotePlatformRaw = approvedPayload['platform'] as String?;
      final remotePort = approvedPayload['httpPort'] as int?;
      if (approvalToken == null ||
          approvalToken.isEmpty ||
          remoteId == null ||
          remoteId.isEmpty ||
          remoteName == null ||
          remoteName.isEmpty ||
          remotePort == null) {
        throw const PairingException(
          PairingErrorKind.invalidResponse,
          'Peer approval response was incomplete.',
        );
      }

      await _postJson(
        client: client,
        ip: targetIp,
        port: targetPort,
        path: NetworkConstants.pairCompleteEndpoint,
        timeout: _requestTimeout,
        payload: <String, dynamic>{
          'handshakeId': handshakeId,
          'deviceId': localIdentity.deviceId,
          'approvalToken': approvalToken,
        },
      );

      final rawCaps = approvedPayload['capabilities'];
      final capabilities = rawCaps is List
          ? rawCaps.whereType<String>().toList(growable: false)
          : const <String>[];

      return PairedPeerDetails(
        deviceId: remoteId,
        deviceName: remoteName,
        platform: DevicePlatform.fromWireValue(remotePlatformRaw),
        ipAddress: targetIp,
        httpPort: remotePort,
        capabilities: capabilities,
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Best-effort notification to a peer when disconnecting locally.
  Future<void> notifyDisconnect({
    required String targetIp,
    required int targetPort,
    required String localDeviceId,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      await _postJson(
        client: client,
        ip: targetIp,
        port: targetPort,
        path: NetworkConstants.pairDisconnectEndpoint,
        timeout: const Duration(seconds: 2),
        payload: <String, dynamic>{'deviceId': localDeviceId},
      );
    } catch (_) {
      // Peer may already be offline; local disconnect still succeeds.
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _postJson({
    required HttpClient client,
    required String ip,
    required int port,
    required String path,
    required Duration timeout,
    required Map<String, dynamic> payload,
  }) async {
    try {
      final uri = Uri(scheme: 'http', host: ip, port: port, path: path);
      final request = await client.postUrl(uri).timeout(timeout);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(payload));
      final response = await request.close().timeout(timeout);
      final rawBody = await utf8.decodeStream(response).timeout(timeout);

      final decoded = rawBody.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(rawBody);
      if (decoded is! Map<String, dynamic>) {
        throw const PairingException(
          PairingErrorKind.invalidResponse,
          'Invalid JSON response from peer.',
        );
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }

      throw _mapError(response.statusCode, decoded);
    } on PairingException {
      rethrow;
    } on TimeoutException {
      throw const PairingException(
        PairingErrorKind.timedOut,
        'Connection timed out. Ensure both devices are on the same local network.',
      );
    } on SocketException catch (error) {
      throw PairingException(
        PairingErrorKind.networkUnreachable,
        'Could not reach device ($ip:$port): ${error.message}',
      );
    } on FormatException {
      throw const PairingException(
        PairingErrorKind.invalidResponse,
        'Received malformed response from peer.',
      );
    }
  }

  PairingException _mapError(int statusCode, Map<String, dynamic> body) {
    final errorCode = body['errorCode'] as String? ?? '';
    final message = body['error'] as String? ?? 'Pairing failed ($statusCode).';

    return switch (errorCode) {
      'PAIRING_DECLINED' => PairingException(
        PairingErrorKind.declined,
        message,
      ),
      'PAIRING_EXPIRED' => PairingException(PairingErrorKind.timedOut, message),
      'PAIRING_TOKEN_EXPIRED' => PairingException(
        PairingErrorKind.expiredToken,
        message,
      ),
      'PAIRING_TOKEN_USED' ||
      'APPROVAL_TOKEN_REPLAYED' ||
      'PAIRING_ALREADY_COMPLETED' => PairingException(
        PairingErrorKind.alreadyUsed,
        message,
      ),
      'INVALID_PAIRING_SESSION' ||
      'INVALID_PAIRING_TOKEN' ||
      'MISSING_PAIRING_TOKEN' ||
      'INVALID_APPROVAL_TOKEN' => PairingException(
        PairingErrorKind.invalidToken,
        message,
      ),
      'PAIRING_ALREADY_IN_PROGRESS' => PairingException(
        PairingErrorKind.conflict,
        message,
      ),
      'UNSUPPORTED_PROTOCOL' => PairingException(
        PairingErrorKind.protocolMismatch,
        message,
      ),
      _ => PairingException(
        statusCode == HttpStatus.forbidden
            ? PairingErrorKind.declined
            : PairingErrorKind.invalidResponse,
        message,
      ),
    };
  }
}
