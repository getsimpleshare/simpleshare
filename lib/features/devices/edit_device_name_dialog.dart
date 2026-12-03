import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/features/devices/device_identity_provider.dart';
import 'package:simpleshare/features/devices/device_identity_repository.dart';

/// Prompts the user to update the local device's display name.
Future<void> showEditDeviceNameDialog(
  BuildContext context,
  WidgetRef ref,
  String currentName,
) async {
  final controller = TextEditingController(text: currentName);
  String? errorText;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: const Text('Rename Device'),
            content: TextField(
              controller: controller,
              autofocus: true,
              maxLength: DeviceIdentityRepository.maxDeviceNameLength,
              decoration: InputDecoration(
                labelText: 'Device Display Name',
                hintText: 'e.g. Office Windows PC',
                errorText: errorText,
              ),
              onSubmitted: (_) async {
                final candidate = controller.text.trim();
                if (candidate.isEmpty) {
                  setState(() => errorText = 'Please enter a device name.');
                  return;
                }
                await ref
                    .read(deviceIdentityProvider.notifier)
                    .renameDevice(candidate);
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  final candidate = controller.text.trim();
                  if (candidate.isEmpty) {
                    setState(() => errorText = 'Please enter a device name.');
                    return;
                  }
                  await ref
                      .read(deviceIdentityProvider.notifier)
                      .renameDevice(candidate);
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
}
