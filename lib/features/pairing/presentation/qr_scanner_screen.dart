import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/features/connections/presentation/manual_connection_screen.dart';
import 'package:simpleshare/features/devices/device_identity_provider.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';

/// Camera-based QR scanner for Android with safe Windows desktop fallback.
class QrScannerScreen extends ConsumerStatefulWidget {
  const QrScannerScreen({super.key});

  @override
  ConsumerState<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends ConsumerState<QrScannerScreen> {
  MobileScannerController? _controller;
  bool _isProcessing = false;
  String? _lastHandledRaw;
  String? _feedbackMessage;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    final isAndroid = ref.read(platformInfoProvider).isAndroid;
    if (isAndroid) {
      _controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const [BarcodeFormat.qrCode],
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessing) return;

    final rawValue = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>()
        .firstWhere((value) => value.trim().isNotEmpty, orElse: () => '');

    if (rawValue.isEmpty || rawValue == _lastHandledRaw) {
      return;
    }

    _isProcessing = true;
    _lastHandledRaw = rawValue;

    final selfId = ref.read(deviceIdentityProvider).asData?.value.deviceId;
    final parsed = PairingQrPayload.parse(
      rawValue,
      now: DateTime.now(),
      selfDeviceId: selfId,
    );

    if (!parsed.isValid) {
      final errorText = switch (parsed.error!) {
        QrValidationError.malformed =>
          'This QR code is not a valid SimpleShare pairing code.',
        QrValidationError.unsupportedVersion =>
          'This QR code uses an unsupported SimpleShare protocol version.',
        QrValidationError.invalidAddress =>
          'The QR code does not contain a valid local network address.',
        QrValidationError.expired =>
          'This QR code has expired. Generate a fresh QR code on the other device.',
        QrValidationError.selfDevice =>
          'You scanned this device’s own QR code.',
      };

      if (mounted) {
        setState(() {
          _feedbackMessage = errorText;
          _feedbackIsError = true;
          _isProcessing = false;
        });
      }
      return;
    }

    final payload = parsed.payload!;
    if (mounted) {
      setState(() {
        _feedbackMessage = 'Connecting to ${payload.deviceName}...';
        _feedbackIsError = false;
      });
    }

    final connected = await ref
        .read(connectionManagerProvider)
        .connectViaQr(payload);

    if (!mounted) return;
    if (connected != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Connected to ${connected.deviceName}')),
      );
      Navigator.of(context).pop(true);
      return;
    }

    final attemptError = ref
        .read(connectionManagerProvider)
        .currentState
        .activeAttempt
        ?.errorMessage;
    setState(() {
      _feedbackMessage = attemptError ?? 'Could not complete QR pairing.';
      _feedbackIsError = true;
      _isProcessing = false;
    });
  }

  void _resetScanLock() {
    setState(() {
      _lastHandledRaw = null;
      _feedbackMessage = null;
      _feedbackIsError = false;
      _isProcessing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final platformInfo = ref.watch(platformInfoProvider);
    final textTheme = Theme.of(context).textTheme;

    if (!platformInfo.isAndroid || _controller == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Scan QR Code')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: AppColors.of(context).softMint,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.qr_code_scanner_rounded,
                          color: AppColors.of(context).primary,
                          size: 28,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Camera QR scanning is designed for Android',
                        style: textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'On Windows, display this device’s QR code for an Android device to scan, or connect manually using an IP address and port.',
                        style: textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute<void>(
                              builder: (_) => const ManualConnectionScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.dialpad_rounded, size: 18),
                        label: const Text('Connect Manually by IP'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan SimpleShare QR'),
        actions: [
          if (_lastHandledRaw != null)
            TextButton(
              onPressed: _resetScanLock,
              child: const Text('Scan Again'),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      controller: _controller,
                      onDetect: _onDetect,
                      errorBuilder: (context, error) {
                        final denied =
                            error.errorCode ==
                            MobileScannerErrorCode.permissionDenied;
                        return Container(
                          color: AppColors.of(context).surfaceSubtle,
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.no_photography_outlined,
                                size: 42,
                                color: AppColors.of(context).error,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                denied
                                    ? 'Camera permission is required to scan QR codes'
                                    : 'Camera unavailable',
                                style: textTheme.titleMedium,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                denied
                                    ? 'Allow camera access in Android settings or connect manually using an IP address.'
                                    : error.errorDetails?.message ??
                                          'Unable to start camera preview.',
                                style: textTheme.bodyMedium,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 18),
                              Wrap(
                                spacing: 10,
                                children: [
                                  FilledButton(
                                    onPressed: () => _controller?.start(),
                                    child: const Text('Retry'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () {
                                      Navigator.of(context).pushReplacement(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const ManualConnectionScreen(),
                                        ),
                                      );
                                    },
                                    child: const Text('Manual IP'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    IgnorePointer(
                      child: Center(
                        child: Container(
                          width: 230,
                          height: 230,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.of(context).emerald,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Card(
              color: _feedbackIsError
                  ? AppColors.of(context).errorSoft
                  : AppColors.of(context).softMint,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      _feedbackIsError
                          ? Icons.error_outline_rounded
                          : Icons.qr_code_rounded,
                      color: _feedbackIsError
                          ? AppColors.of(context).error
                          : AppColors.of(context).primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _feedbackMessage ??
                            'Point your camera at a SimpleShare QR code on another Android or Windows device.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: _feedbackIsError
                              ? AppColors.of(context).error
                              : AppColors.of(context).deepForest,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
