import 'package:flutter/material.dart';

/// Shared formatting helpers for file sizes, transfer speeds, durations,
/// and consistent file-type iconography.
class Formatters {
  const Formatters._();

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    const units = <String>['KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unitIndex = -1;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    final decimals = value >= 100 || unitIndex == 0 ? 1 : 2;
    return '${value.toStringAsFixed(decimals)} ${units[unitIndex]}';
  }

  /// Formats network throughput in decimal SI units (`1000`-based: `KB/s`,
  /// `MB/s`, `GB/s`) per Phase 5 conventions.
  static String formatSpeed(double bytesPerSec) {
    if (bytesPerSec <= 0) return '0 B/s';
    if (bytesPerSec < 1000) return '${bytesPerSec.round()} B/s';
    const units = <String>['KB/s', 'MB/s', 'GB/s', 'TB/s'];
    var value = bytesPerSec;
    var unitIndex = -1;
    while (value >= 1000 && unitIndex < units.length - 1) {
      value /= 1000;
      unitIndex++;
    }
    final decimals = value >= 100 || unitIndex == 0 ? 1 : 2;
    return '${value.toStringAsFixed(decimals)} ${units[unitIndex]}';
  }

  static String formatDuration(Duration? duration) {
    if (duration == null) return 'Calculating...';
    if (duration.inSeconds < 1) return '< 1s';
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) return '${hours}h ${minutes}m';
    if (minutes > 0) return '${minutes}m ${seconds}s';
    return '${seconds}s';
  }

  static String formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year;
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  static IconData iconForFileName(String name) {
    final lower = name.toLowerCase();
    if (_hasAnyExt(lower, const [
      '.jpg',
      '.jpeg',
      '.png',
      '.webp',
      '.gif',
      '.heic',
    ])) {
      return Icons.image_outlined;
    }
    if (_hasAnyExt(lower, const ['.mp4', '.mov', '.mkv', '.avi', '.webm'])) {
      return Icons.videocam_outlined;
    }
    if (_hasAnyExt(lower, const [
      '.mp3',
      '.wav',
      '.aac',
      '.flac',
      '.ogg',
      '.m4a',
    ])) {
      return Icons.audiotrack_outlined;
    }
    if (lower.endsWith('.pdf')) {
      return Icons.picture_as_pdf_outlined;
    }
    if (_hasAnyExt(lower, const [
      '.doc',
      '.docx',
      '.xls',
      '.xlsx',
      '.ppt',
      '.pptx',
      '.txt',
      '.md',
    ])) {
      return Icons.description_outlined;
    }
    if (_hasAnyExt(lower, const ['.zip', '.rar', '.7z', '.tar', '.gz'])) {
      return Icons.folder_zip_outlined;
    }
    if (_hasAnyExt(lower, const [
      '.dart',
      '.kt',
      '.java',
      '.js',
      '.ts',
      '.py',
      '.json',
      '.xml',
      '.html',
      '.css',
    ])) {
      return Icons.code_rounded;
    }
    return Icons.insert_drive_file_outlined;
  }

  static bool _hasAnyExt(String name, List<String> exts) {
    for (final ext in exts) {
      if (name.endsWith(ext)) return true;
    }
    return false;
  }
}
