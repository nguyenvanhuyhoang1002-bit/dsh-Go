import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import 'notify_state.dart';

/// 设置 → 语言.
enum AppLanguage {
  system,
  zh,
  en,
  ja,
  ru,
  es,
  ko,
  vi;

  /// The fixed locale, or null to follow the system languages.
  Locale? get locale => switch (this) {
    AppLanguage.system => null,
    AppLanguage.zh => AppLocale.zhCN,
    AppLanguage.en => AppLocale.en,
    AppLanguage.ja => AppLocale.ja,
    AppLanguage.ru => AppLocale.ru,
    AppLanguage.es => AppLocale.es,
    AppLanguage.ko => AppLocale.ko,
    AppLanguage.vi => AppLocale.vi,
  };

  static AppLanguage parse(String? v) =>
      AppLanguage.values.firstWhere((l) => l.name == v, orElse: () => AppLanguage.system);
}

class AppLanguageController extends Notifier<AppLanguage> {
  /// SharedPreferences key. The Android side reads it too (`flutter.app_language`,
  /// AppStrings.kt), so notifications follow the app, not the system.
  static const prefsKey = 'app_language';

  /// What the app starts with: [load] fills it in before runApp so the first
  /// frame is already in the chosen language. Tests pin zh
  /// (test/flutter_test_config.dart).
  static AppLanguage initial = AppLanguage.vi;

  /// Reads the stored choice into [initial].
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey(prefsKey)) {
        initial = AppLanguage.parse(prefs.getString(prefsKey));
      } else {
        // NOVA starts in Vietnamese on fresh installs; persist it so native
        // Android notifications and the Flutter UI use the same locale.
        initial = AppLanguage.vi;
        await prefs.setString(prefsKey, AppLanguage.vi.name);
      }
    } catch (_) {
      // Unreadable prefs: follow the system.
    }
  }

  @override
  AppLanguage build() => initial;

  Future<void> set(AppLanguage language) async {
    if (language == state) return;
    state = language;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, language.name);
    // Android re-registers the notification channels (including `dsh-live`) under the new language.
    final channel = ref.read(notifyChannelProvider);
    unawaited(channel.status());
    unawaited(channel.refreshChannels(locale: language.locale?.languageCode));
  }
}

final appLanguageProvider = NotifierProvider<AppLanguageController, AppLanguage>(AppLanguageController.new);
