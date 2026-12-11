// Prüfregeln nach specs/features/konto/design.md, "Eingaberegeln". Rückgabe
// null = angenommen, sonst der Grund (`leer`, `ungueltig`,
// `nicht_unterstuetzt`, `zu_lang`). Beim PIN ist der Rückgabewert die
// Meldung, die die verletzte Regel nennt.

/// Prüfregeln der Eingaben, gleich wie im Backend (das Backend entscheidet).
abstract final class Eingaben {
  static const int _maxName = 100;
  static const int _maxEmail = 254;

  static final RegExp _nameZeichen = RegExp(
    r"^[\p{L}\p{M}\-'’ ]+$",
    unicode: true,
  );
  static final RegExp _mobilFormat = RegExp(r'^\+[1-9][0-9]{7,14}$');

  // Deutsche Mobilfunknummern (0)15, (0)16, (0)17 (Bundesnetzagentur).
  static final RegExp _deutscheMobil = RegExp(r'^\+491[5-7][0-9]{8,9}$');
  static final RegExp _pinFormat = RegExp(r'^[0-9]{6}$');
  static final RegExp _steuerzeichen = RegExp(r'[\s\x00-\x1f\x7f-\x9f]');

  static const Set<String> _folgen = {
    '012345',
    '123456',
    '234567',
    '345678',
    '456789',
    '987654',
    '876543',
    '765432',
    '654321',
    '543210',
  };

  /// Meldung: PIN hat nicht genau sechs Ziffern (REQ-001 K19).
  static const String pinLaenge = 'Die PIN muss aus genau 6 Ziffern bestehen.';

  /// Meldung: sechs gleiche Ziffern (REQ-001 K20).
  static const String pinGleich =
      'Die PIN darf nicht aus sechs gleichen Ziffern bestehen.';

  /// Meldung: lückenlose Folge (REQ-001 K21).
  static const String pinFolge =
      'Die PIN darf keine lückenlose Zahlenfolge sein '
      '(zum Beispiel 123456 oder 654321).';

  /// Vor- oder Nachname (REQ-001 K3, K10, K28); Länge in `runes`.
  static String? pruefeName(String name) {
    final getrimmt = name.trim();
    if (getrimmt.isEmpty) return 'leer';
    if (getrimmt.runes.length > _maxName) return 'zu_lang';
    return _nameZeichen.hasMatch(getrimmt) ? null : 'ungueltig';
  }

  /// E-Mail-Adresse.
  static String? pruefeEmail(String email) {
    final e = email.trim().toLowerCase();
    final teile = e.split('@');
    final ok =
        e.length <= _maxEmail &&
        teile.length == 2 &&
        teile[0].isNotEmpty &&
        teile[1].contains('.') &&
        !teile[1].startsWith('.') &&
        !teile[1].endsWith('.') &&
        !_steuerzeichen.hasMatch(e);
    return ok ? null : 'ungueltig';
  }

  /// Mobilnummer in E.164, nur deutsche Mobilfunknummern (REQ-001 K8, K9).
  static String? pruefeMobilnummer(String nummer) {
    if (!_mobilFormat.hasMatch(nummer)) return 'ungueltig';
    if (!_deutscheMobil.hasMatch(nummer)) return 'nicht_unterstuetzt';
    return null;
  }

  /// App-PIN: 6 Ziffern, nicht sechs gleiche, keine Folge (REQ-001 K19-21).
  static String? pruefePin(String pin) {
    if (!_pinFormat.hasMatch(pin)) return pinLaenge;
    if (pin.split('').toSet().length == 1) return pinGleich;
    if (_folgen.contains(pin)) return pinFolge;
    return null;
  }
}
