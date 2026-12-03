import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Application localization strings supporting English (`en`) and Hindi (`hi`).
///
/// Technical identifiers, protocol names, and filenames remain untranslated.
class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('en'));
  }

  bool get isHindi => locale.languageCode == 'hi';

  String _pick(String en, String hi) => isHindi ? hi : en;

  String get navHome => _pick('Home', 'होम');
  String get navSend => _pick('Send', 'भेजें');
  String get navReceive => _pick('Receive', 'प्राप्त करें');
  String get navDevices => _pick('Devices', 'डिवाइस');
  String get navHistory => _pick('History', 'इतिहास');

  String get sendFilesTitle => _pick('Send', 'भेजें');
  String get sendFilesAction => _pick('Send Files', 'फ़ाइलें भेजें');
  String get sendTextAction =>
      _pick('Send Text / Link', 'टेक्स्ट / लिंक भेजें');
  String get receiveFilesTitle =>
      _pick('Receive Files', 'फ़ाइलें प्राप्त करें');
  String get readyToReceive =>
      _pick('Ready to Receive', 'प्राप्त करने के लिए तैयार');
  String get receivingPaused =>
      _pick('Receiving Paused', 'प्राप्ति रुकी हुई है');
  String get pasteFromClipboard =>
      _pick('Paste from Clipboard', 'क्लिपबोर्ड से पेस्ट करें');

  String get statusPreparing => _pick('Preparing', 'तैयार किया जा रहा है');
  String get statusAwaitingApproval =>
      _pick('Waiting for Approval', 'स्वीकृति की प्रतीक्षा');
  String get statusTransferring => _pick('Transferring', 'स्थानांतरण जारी');
  String get statusPaused => _pick('Paused', 'रुका हुआ');
  String get statusCompleted => _pick('Completed', 'पूर्ण');
  String get statusFailed => _pick('Failed', 'विफल');
  String get statusCancelled => _pick('Cancelled', 'रद्द');
  String get statusDeclined => _pick('Declined', 'अस्वीकृत');

  String get troubleshootingTitle =>
      _pick('Device Discovery Troubleshooting', 'डिवाइस खोज समस्या निवारण');
  String get permissionMissingDestination => _pick(
    'Choose a save folder before accepting incoming transfers.',
    'आने वाली फ़ाइलें स्वीकार करने से पहले एक सेव फ़ोल्डर चुनें।',
  );
  String get settingsTitle =>
      _pick('Settings & Diagnostics', 'सेटिंग्स और डायग्नोस्टिक्स');
  String get languageSetting => _pick('Language', 'भाषा');
  String get languageSystem => _pick('System Default', 'सिस्टम डिफ़ॉल्ट');
  String get languageEnglish => _pick('English', 'English (अंग्रेज़ी)');
  String get languageHindi => _pick('हिन्दी', 'हिन्दी (Hindi)');
  String get themeSetting => _pick('Appearance', 'थीम');
  String get themeSystem => _pick('System Default', 'सिस्टम डिफ़ॉल्ट');
  String get themeLight => _pick('Light', 'लाइट');
  String get themeDark => _pick('Dark', 'डार्क');

  String get notificationIncomingTransfer =>
      _pick('Incoming transfer request', 'आने वाले स्थानांतरण का अनुरोध');
  String get notificationTransferComplete =>
      _pick('Transfer completed', 'स्थानांतरण पूर्ण हुआ');
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'en' || locale.languageCode == 'hi';

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(AppLocalizations(locale));
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
