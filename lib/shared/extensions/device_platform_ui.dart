import 'package:flutter/material.dart';
import 'package:simpleshare/shared/models/device_platform.dart';
import 'package:simpleshare/shared/models/network_interface_info.dart';

extension DevicePlatformUi on DevicePlatform {
  IconData get icon {
    return switch (this) {
      DevicePlatform.android => Icons.phone_android_rounded,
      DevicePlatform.windows => Icons.desktop_windows_rounded,
      DevicePlatform.web => Icons.language_rounded,
      DevicePlatform.unknown => Icons.devices_other_rounded,
    };
  }
}

extension NetworkConnectionKindUi on NetworkConnectionKind {
  IconData get icon {
    return switch (this) {
      NetworkConnectionKind.wifi => Icons.wifi_rounded,
      NetworkConnectionKind.ethernet => Icons.settings_ethernet_rounded,
      NetworkConnectionKind.hotspotOrUsb => Icons.usb_rounded,
      NetworkConnectionKind.virtualOrVpn => Icons.hub_rounded,
      NetworkConnectionKind.other => Icons.lan_rounded,
    };
  }
}
