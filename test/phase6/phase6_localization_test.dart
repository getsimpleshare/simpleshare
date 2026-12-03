import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/l10n/app_localizations.dart';

void main() {
  testWidgets('Hindi localization renders localized labels cleanly', (
    tester,
  ) async {
    final en = AppLocalizations(const Locale('en'));
    final hi = AppLocalizations(const Locale('hi'));

    expect(en.navSend, 'Send');
    expect(hi.navSend, 'भेजें');
    expect(hi.navReceive, 'प्राप्त करें');

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('hi'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Text(AppLocalizations.of(ctx).troubleshootingTitle),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('डिवाइस खोज समस्या निवारण'), findsOneWidget);
  });
}
