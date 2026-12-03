import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

/// Isolated proof-of-concept implementation of documented LocalSend Protocol v2
/// wire formats (`https://github.com/localsend/protocol`).
///
/// Kept completely separate from SimpleShare's production transfer engine and
/// HTTP router until TLS fingerprint pinning and UX migration are finalized.
class LocalSendProtocolConstants {
  const LocalSendProtocolConstants._();

  static const String multicastGroup = '224.0.0.167';
  static const int defaultPort = 53317;
  static const String protocolVersion = '2.0';
  static const String registerPath = '/api/localsend/v2/register';
  static const String prepareUploadPath = '/api/localsend/v2/prepare-upload';
  static const String uploadPath = '/api/localsend/v2/upload';
  static const String cancelPath = '/api/localsend/v2/cancel';
}

@immutable
class LocalSendDeviceDto {
  const LocalSendDeviceDto({
    required this.alias,
    required this.version,
    required this.deviceModel,
    required this.deviceType,
    required this.fingerprint,
    required this.port,
    required this.protocol,
    this.download = false,
  });

  final String alias;
  final String version;
  final String? deviceModel;
  final String deviceType; // mobile | desktop | web | server | headless
  final String fingerprint;
  final int port;
  final String protocol; // http | https
  final bool download;

  factory LocalSendDeviceDto.fromSimpleShareIdentity({
    required DeviceIdentity identity,
    required int port,
    required String fingerprint,
  }) {
    final deviceType = switch (identity.platform) {
      DevicePlatform.android => 'mobile',
      DevicePlatform.windows => 'desktop',
      DevicePlatform.web => 'web',
      _ => 'desktop',
    };
    return LocalSendDeviceDto(
      alias: identity.deviceName,
      version: LocalSendProtocolConstants.protocolVersion,
      deviceModel: identity.platform.wireValue,
      deviceType: deviceType,
      fingerprint: fingerprint,
      port: port,
      protocol: 'http',
    );
  }

  Map<String, dynamic> toJson({bool includeAnnounce = false}) {
    return <String, dynamic>{
      'alias': alias,
      'version': version,
      if (deviceModel != null) 'deviceModel': deviceModel,
      'deviceType': deviceType,
      'fingerprint': fingerprint,
      'port': port,
      'protocol': protocol,
      'download': download,
      if (includeAnnounce) 'announce': true,
    };
  }

  Uint8List toMulticastBytes() => Uint8List.fromList(
    utf8.encode(jsonEncode(toJson(includeAnnounce: true))),
  );

  static LocalSendDeviceDto? tryParse(Map<String, dynamic> json) {
    final alias = json['alias'];
    final fingerprint = json['fingerprint'];
    if (alias is! String ||
        alias.trim().isEmpty ||
        fingerprint is! String ||
        fingerprint.trim().isEmpty) {
      return null;
    }
    final port =
        (json['port'] as num?)?.toInt() ??
        LocalSendProtocolConstants.defaultPort;
    if (port < 1 || port > 65535) return null;

    return LocalSendDeviceDto(
      alias: alias.trim(),
      version: (json['version'] as String?)?.trim() ?? '2.0',
      deviceModel: (json['deviceModel'] as String?)?.trim(),
      deviceType: (json['deviceType'] as String?)?.trim() ?? 'desktop',
      fingerprint: fingerprint.trim(),
      port: port,
      protocol: (json['protocol'] as String?)?.trim() ?? 'https',
      download: json['download'] == true,
    );
  }
}

@immutable
class LocalSendFileMetadataDto {
  const LocalSendFileMetadataDto({
    required this.id,
    required this.fileName,
    required this.size,
    required this.fileType,
    this.sha256,
  });

  final String id;
  final String fileName;
  final int size;
  final String fileType;
  final String? sha256;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'fileName': fileName,
      'size': size,
      'fileType': fileType,
      'sha256': ?sha256,
    };
  }

  static LocalSendFileMetadataDto? tryParse(Map<String, dynamic> json) {
    final id = json['id'];
    final fileName = json['fileName'];
    final size = json['size'];
    if (id is! String ||
        id.isEmpty ||
        fileName is! String ||
        fileName.isEmpty ||
        size is! int ||
        size < 0) {
      return null;
    }
    return LocalSendFileMetadataDto(
      id: id,
      fileName: fileName,
      size: size,
      fileType: (json['fileType'] as String?) ?? 'application/octet-stream',
      sha256: json['sha256'] as String?,
    );
  }
}

@immutable
class LocalSendPrepareUploadRequest {
  const LocalSendPrepareUploadRequest({
    required this.info,
    required this.files,
  });

  final LocalSendDeviceDto info;
  final Map<String, LocalSendFileMetadataDto> files;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'info': info.toJson(),
      'files': <String, dynamic>{
        for (final entry in files.entries) entry.key: entry.value.toJson(),
      },
    };
  }

  static LocalSendPrepareUploadRequest? tryParse(Map<String, dynamic> json) {
    final rawInfo = json['info'];
    final rawFiles = json['files'];
    if (rawInfo is! Map<String, dynamic> || rawFiles is! Map<String, dynamic>) {
      return null;
    }
    final info = LocalSendDeviceDto.tryParse(rawInfo);
    if (info == null) return null;

    final parsedFiles = <String, LocalSendFileMetadataDto>{};
    for (final entry in rawFiles.entries) {
      if (entry.value is! Map<String, dynamic>) return null;
      final dto = LocalSendFileMetadataDto.tryParse(
        entry.value as Map<String, dynamic>,
      );
      if (dto == null) return null;
      parsedFiles[entry.key] = dto;
    }
    if (parsedFiles.isEmpty) return null;

    return LocalSendPrepareUploadRequest(info: info, files: parsedFiles);
  }
}
