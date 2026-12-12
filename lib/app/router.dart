import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/app/theme/app_spacing.dart';
import 'package:simpleshare/features/connections/presentation/incoming_request_presenter.dart';
import 'package:simpleshare/features/devices/presentation/devices_hub_screen.dart';
import 'package:simpleshare/features/history/presentation/transfer_history_screen.dart';
import 'package:simpleshare/features/home/home_screen.dart';
import 'package:simpleshare/features/receiving/receive_screen.dart';
import 'package:simpleshare/features/sending/send_screen.dart';
import 'package:simpleshare/features/settings/settings_screen.dart';
import 'package:simpleshare/features/transfers/presentation/incoming_text_listener.dart';
import 'package:simpleshare/features/transfers/presentation/incoming_transfer_listener.dart';
import 'package:simpleshare/l10n/app_localizations.dart';
import 'package:simpleshare/shared/widgets/brand_logo.dart';

/// Top-level destinations in the SimpleShare application shell.
enum AppDestination {
  home('Home', Icons.home_outlined, Icons.home_rounded),
  send('Send', Icons.arrow_upward_rounded, Icons.arrow_upward_rounded),
  receive(
    'Receive',
    Icons.arrow_downward_rounded,
    Icons.arrow_downward_rounded,
  ),
  devices('Devices', Icons.devices_outlined, Icons.devices_rounded),
  history('History', Icons.history_outlined, Icons.history_rounded);

  const AppDestination(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    AppDestination.home => l10n.navHome,
    AppDestination.send => l10n.navSend,
    AppDestination.receive => l10n.navReceive,
    AppDestination.devices => l10n.navDevices,
    AppDestination.history => l10n.navHistory,
  };
}

/// Adaptive shell switching cleanly between a slim desktop [NavigationRail]
/// and a compact mobile [NavigationBar].
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  AppDestination _current = AppDestination.home;

  void _selectDestination(AppDestination destination) {
    if (_current == destination) return;
    setState(() {
      _current = destination;
    });
  }

  void _openSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: const SettingsScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = AppColors.of(context);
    final pages = <Widget>[
      HomeScreen(onNavigate: _selectDestination),
      const SendScreen(),
      const ReceiveScreen(),
      const DevicesHubScreen(),
      const TransferHistoryScreen(),
    ];

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            _selectDestination(AppDestination.home),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            _selectDestination(AppDestination.send),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
            _selectDestination(AppDestination.receive),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
            _selectDestination(AppDestination.devices),
        const SingleActivator(LogicalKeyboardKey.digit5, control: true): () =>
            _selectDestination(AppDestination.history),
        const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
            _openSettings(context),
        const SingleActivator(LogicalKeyboardKey.f5): () => unawaited(
          ref.read(localSessionProvider.notifier).refreshNetworkAndAnnounce(),
        ),
      },
      child: PopScope(
        canPop: _current == AppDestination.home,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _current != AppDestination.home) {
            _selectDestination(AppDestination.home);
          }
        },
        child: IncomingRequestListener(
          child: IncomingTransferListener(
            child: IncomingTextListener(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final useRail =
                      constraints.maxWidth >= AppSpacing.desktopBreakpoint &&
                      constraints.maxHeight >= 460;
                  final compactBottomBar = constraints.maxHeight < 520;

                  return Scaffold(
                    body: SafeArea(
                      child: Row(
                        children: [
                          if (useRail) ...[
                            LayoutBuilder(
                              builder: (context, railConstraints) =>
                                  SingleChildScrollView(
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight: railConstraints.maxHeight,
                                      ),
                                      child: IntrinsicHeight(
                                        child: NavigationRail(
                                          selectedIndex: _current.index,
                                          onDestinationSelected: (index) =>
                                              _selectDestination(
                                                AppDestination.values[index],
                                              ),
                                          labelType:
                                              NavigationRailLabelType.all,
                                          leading: const Padding(
                                            padding: EdgeInsets.symmetric(
                                              vertical: 12,
                                            ),
                                            child: BrandLogo(
                                              size: 34,
                                              borderRadius: 9,
                                            ),
                                          ),
                                          destinations: [
                                            for (final dest
                                                in AppDestination.values)
                                              NavigationRailDestination(
                                                icon: Icon(dest.icon),
                                                selectedIcon: Icon(
                                                  dest.selectedIcon,
                                                ),
                                                label: Text(
                                                  dest.localizedLabel(l10n),
                                                ),
                                              ),
                                          ],
                                          trailing: Expanded(
                                            child: Align(
                                              alignment: Alignment.bottomCenter,
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 12,
                                                ),
                                                child: IconButton(
                                                  tooltip: 'Settings (Ctrl+,)',
                                                  onPressed: () =>
                                                      _openSettings(context),
                                                  icon: const Icon(
                                                    Icons.settings_outlined,
                                                    size: 21,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                            ),
                            VerticalDivider(width: 1, color: palette.border),
                          ],
                          Expanded(
                            child: IndexedStack(
                              index: _current.index,
                              children: pages,
                            ),
                          ),
                        ],
                      ),
                    ),
                    bottomNavigationBar: useRail
                        ? null
                        : Container(
                            decoration: BoxDecoration(
                              color: palette.surface,
                              border: Border(
                                top: BorderSide(color: palette.border),
                              ),
                            ),
                            child: SafeArea(
                              top: false,
                              child: NavigationBarTheme(
                                data: NavigationBarThemeData(
                                  labelTextStyle: WidgetStatePropertyAll(
                                    TextStyle(
                                      fontSize: constraints.maxWidth < 360
                                          ? 10.5
                                          : 11.5,
                                      fontWeight: FontWeight.w600,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                child: NavigationBar(
                                  height: compactBottomBar ? 56 : 64,
                                  selectedIndex: _current.index,
                                  onDestinationSelected: (index) =>
                                      _selectDestination(
                                        AppDestination.values[index],
                                      ),
                                  destinations: [
                                    for (final dest in AppDestination.values)
                                      NavigationDestination(
                                        icon: Icon(dest.icon),
                                        selectedIcon: Icon(dest.selectedIcon),
                                        label: dest.localizedLabel(l10n),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
