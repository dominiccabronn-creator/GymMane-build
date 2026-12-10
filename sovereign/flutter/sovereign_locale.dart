/// Lightweight bilingual (RO / EN) locale controller for Sovereign modules.
/// Kept dependency-free so pure-Dart services and unit tests run without
/// modifying upstream ARB catalogs or breaking `test/i18n_test.dart`.
class SovereignLocale {
  static String _mode = 'auto';
  static int _revision = 0;
  static String Function()? deviceLanguageReader;
  static final List<void Function()> _listeners = <void Function()>[];

  /// Current explicit preference: `'auto'`, `'ro'`, or `'en'`.
  static String get mode => _mode;
  static int get revision => _revision;

  static String normalizeMode(Object? raw) => switch (raw) {
        'ro' => 'ro',
        'en' => 'en',
        _ => 'auto',
      };

  static void setMode(Object? next) {
    final clean = normalizeMode(next);
    if (_mode == clean) return;
    _mode = clean;
    _revision++;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  /// Cycles `'auto'`/`'en'` <-> `'ro'` on 1-tap toggle from the UI.
  static String toggleExplicit() {
    final next = isRo ? 'en' : 'ro';
    setMode(next);
    return next;
  }

  static bool get isRo {
    if (_mode == 'ro') return true;
    if (_mode == 'en') return false;
    final code = deviceLanguageReader?.call().toLowerCase() ?? 'en';
    return code == 'ro' || code.startsWith('ro-') || code.startsWith('ro_');
  }

  static String pick(String ro, String en) => isRo ? ro : en;

  static void addListener(void Function() listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  static void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}
