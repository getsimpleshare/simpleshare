import 'package:flutter/material.dart';
import 'package:simpleshare/core/constants/app_constants.dart';

/// Displays the SimpleShare squircle logo asset cleanly without corner clipping.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 44, this.borderRadius = 12});

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      AppConstants.logoAssetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      isAntiAlias: true,
      filterQuality: FilterQuality.high,
    );
  }
}
