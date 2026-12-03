import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/files/file_manifest.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

@immutable
class ValidatedTransferOffer {
  const ValidatedTransferOffer({
    required this.transferId,
    required this.senderDeviceId,
    required this.senderDeviceName,
    required this.senderPlatform,
    required this.senderHttpPort,
    required this.manifest,
  });

  final String transferId;
  final String senderDeviceId;
  final String senderDeviceName;
  final DevicePlatform senderPlatform;
  final int senderHttpPort;
  final TransferManifest manifest;
}

@immutable
class OfferValidationResult {
  const OfferValidationResult.valid(this.offer)
    : statusCode = HttpStatus.accepted,
      errorCode = null,
      errorMessage = null;

  const OfferValidationResult.invalid({
    required this.statusCode,
    required this.errorCode,
    required this.errorMessage,
  }) : offer = null;

  final ValidatedTransferOffer? offer;
  final int statusCode;
  final String? errorCode;
  final String? errorMessage;

  bool get isValid => offer != null;
}

/// Validates incoming `POST /api/v1/transfers/offer` requests strictly.
class TransferValidator {
  const TransferValidator();

  OfferValidationResult validateOffer({
    required Map<String, dynamic> body,
    required String localDeviceId,
    required bool receivingEnabled,
    required bool hasDuplicateTransferId,
    required int activeIncomingCount,
  }) {
    if (!receivingEnabled) {
      return const OfferValidationResult.invalid(
        statusCode: HttpStatus.serviceUnavailable,
        errorCode: 'RECEIVING_DISABLED',
        errorMessage: 'Receiver is currently not accepting incoming transfers.',
      );
    }

    if (activeIncomingCount >=
        NetworkConstants.maxConcurrentIncomingTransfers) {
      return const OfferValidationResult.invalid(
        statusCode: HttpStatus.tooManyRequests,
        errorCode: 'TOO_MANY_TRANSFERS',
        errorMessage: 'Too many simultaneous incoming transfers in progress.',
      );
    }

    final protocolVersion = body['protocolVersion'];
    if (protocolVersion is! int ||
        protocolVersion != AppConstants.protocolVersion) {
      return const OfferValidationResult.invalid(
        statusCode: HttpStatus.badRequest,
        errorCode: 'UNSUPPORTED_PROTOCOL',
        errorMessage: 'Unsupported transfer protocol version.',
      );
    }

    final transferId = body['transferId'];
    final senderId = body['senderDeviceId'];
    final senderName = body['senderDeviceName'];
    final senderPlatformRaw = body['senderPlatform'];
    final senderHttpPort = body['senderHttpPort'];
    final rawManifest = body['manifest'];

    if (transferId is! String ||
        transferId.trim().isEmpty ||
        senderId is! String ||
        senderId.trim().isEmpty ||
        senderName is! String ||
        senderName.trim().isEmpty ||
        senderPlatformRaw is! String ||
        senderHttpPort is! int ||
        senderHttpPort < 1 ||
        senderHttpPort > 65535 ||
        rawManifest is! Map<String, dynamic>) {
      return const OfferValidationResult.invalid(
        statusCode: HttpStatus.badRequest,
        errorCode: 'INVALID_TRANSFER_OFFER',
        errorMessage: 'Missing or invalid transfer offer metadata.',
      );
    }

    final trimmedTransferId = transferId.trim();
    if (senderId.trim() == localDeviceId) {
      return const OfferValidationResult.invalid(
        statusCode: HttpStatus.badRequest,
        errorCode: 'SELF_TRANSFER_NOT_ALLOWED',
        errorMessage: 'Cannot initiate a transfer to the same device.',
      );
    }

    if (hasDuplicateTransferId) {
      return const OfferValidationResult.invalid(
        statusCode: HttpStatus.conflict,
        errorCode: 'TRANSFER_ALREADY_EXISTS',
        errorMessage: 'A transfer with this ID already exists.',
      );
    }

    final manifest = TransferManifest.tryParse(rawManifest);
    if (manifest == null || manifest.transferId != trimmedTransferId) {
      return const OfferValidationResult.invalid(
        statusCode: HttpStatus.badRequest,
        errorCode: 'INVALID_MANIFEST',
        errorMessage:
            'Transfer manifest is malformed or contains unsafe file paths.',
      );
    }

    return OfferValidationResult.valid(
      ValidatedTransferOffer(
        transferId: trimmedTransferId,
        senderDeviceId: senderId.trim(),
        senderDeviceName: senderName.trim(),
        senderPlatform: DevicePlatform.fromWireValue(senderPlatformRaw),
        senderHttpPort: senderHttpPort,
        manifest: manifest,
      ),
    );
  }
}
