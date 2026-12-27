enum AppLocale {
  en('en'),
  zh('zh'),
  zhHant('zh-hant'),
  fr('fr'),
  de('de'),
  ja('ja'),
  tr('tr'),
  ko('ko'),
  pl('pl');

  const AppLocale(this.wireName);

  final String wireName;

  static AppLocale? tryParse(Object? raw) {
    if (raw is! String) return null;
    final normalized = raw.trim().toLowerCase();
    return switch (normalized) {
      'en' => AppLocale.en,
      'zh' || 'cn' || 'zh-cn' => AppLocale.zh,
      'zh-hant' || 'zh_hant' || 'zh-tw' => AppLocale.zhHant,
      'fr' => AppLocale.fr,
      'de' => AppLocale.de,
      'ja' => AppLocale.ja,
      'tr' => AppLocale.tr,
      'ko' => AppLocale.ko,
      'pl' => AppLocale.pl,
      _ => null,
    };
  }
}

AppLocale resolveLocale(String? raw) => AppLocale.tryParse(raw) ?? AppLocale.en;
