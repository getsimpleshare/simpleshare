import 'dart:io';

/// Manages optional per-user Windows login startup via HKCU Run registry key
/// for unpackaged Win32 runs cleanly without requiring admin privileges.
///
/// Packaged MSIX distributions use `<uap:StartupTask>` declared in the MSIX
/// manifest and controlled from Windows Settings > Apps > Startup.
class WindowsStartupHelper {
  const WindowsStartupHelper._();

  static const String _runKeyPath =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const String _valueName = 'SimpleShare';

  static Future<bool> setEnabled(bool enabled) async {
    if (!Platform.isWindows) return false;
    try {
      if (enabled) {
        final exePath = Platform.resolvedExecutable;
        final res = await Process.run('reg', <String>[
          'add',
          _runKeyPath,
          '/v',
          _valueName,
          '/t',
          'REG_SZ',
          '/d',
          '"$exePath"',
          '/f',
        ]);
        return res.exitCode == 0;
      } else {
        final res = await Process.run('reg', <String>[
          'delete',
          _runKeyPath,
          '/v',
          _valueName,
          '/f',
        ]);
        // Exit code 1 can mean key/value did not exist; treat as clean disabled state.
        return res.exitCode == 0 || res.exitCode == 1;
      }
    } catch (_) {
      return false;
    }
  }
}
