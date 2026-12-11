import 'package:digiro/src/konto/ergebnis.dart';

// Stummel nach specs/features/konto/design.md (T0e); Umsetzung in T39.

/// Kanal eines Codes.
enum Kanal {
  /// E-Mail.
  email,

  /// SMS.
  sms,
}

/// Version und URL einer Fassung eines Rechtstextes.
class Rechtstext {
  /// Erstellt die Angabe.
  const new({required this.version, required this.url});

  /// Version der Fassung.
  final String version;

  /// Adresse des Textes.
  final String url;
}

/// Aktuelle Fassungen der Rechtstexte.
class Rechtstexte {
  /// Erstellt die Angabe.
  const new({required this.nutzungsbedingungen, required this.datenschutz});

  /// Nutzungsbedingungen.
  final Rechtstext nutzungsbedingungen;

  /// Datenschutzhinweis.
  final Rechtstext datenschutz;
}

/// Zugestimmte Versionen der Rechtstexte.
class Versionen {
  /// Erstellt die Angabe.
  const new({required this.nutzungsbedingungen, required this.datenschutz});

  /// Version der Nutzungsbedingungen.
  final String nutzungsbedingungen;

  /// Version des Datenschutzhinweises.
  final String datenschutz;
}

/// Angaben der Registrierung.
class Registrierungsdaten {
  /// Erstellt die Angaben.
  const new({
    required this.vorname,
    required this.nachname,
    required this.email,
    required this.mobilnummer,
    required this.volljaehrig,
    required this.zustimmungNutzungsbedingungen,
    required this.zustimmungDatenschutz,
    required this.zugestimmt,
  });

  /// Vorname.
  final String vorname;

  /// Nachname.
  final String nachname;

  /// E-Mail-Adresse.
  final String email;

  /// Mobilnummer in E.164.
  final String mobilnummer;

  /// Volljährigkeit bestätigt.
  final bool volljaehrig;

  /// Nutzungsbedingungen akzeptiert.
  final bool zustimmungNutzungsbedingungen;

  /// Datenschutzhinweis zur Kenntnis genommen.
  final bool zustimmungDatenschutz;

  /// Zugestimmte Fassungen.
  final Versionen zugestimmt;
}

/// Kontodaten (`konto` der API).
class Kontodaten {
  /// Erstellt die Kontodaten.
  const new({
    required this.vorname,
    required this.nachname,
    required this.email,
    required this.mobilnummer,
  });

  /// Vorname.
  final String vorname;

  /// Nachname.
  final String nachname;

  /// E-Mail-Adresse.
  final String email;

  /// Mobilnummer in E.164.
  final String mobilnummer;
}

/// Antwort auf eine Code-Bestätigung.
class Bestaetigt {
  /// Erstellt die Antwort.
  const new({required this.emailBestaetigt, required this.smsBestaetigt});

  /// E-Mail-Code bestätigt.
  final bool emailBestaetigt;

  /// SMS-Code bestätigt.
  final bool smsBestaetigt;
}

/// Geräte-Token und Kontodaten nach dem Abschluss.
class Bindung {
  /// Erstellt die Bindung.
  const new({required this.geraeteToken, required this.konto});

  /// Geräte-Token.
  final String geraeteToken;

  /// Kontodaten.
  final Kontodaten konto;
}

/// Schnittstelle der App zum Backend (ADR 0006).
abstract class KontoApi {
  /// Aktuelle Fassungen der Rechtstexte.
  Future<Ergebnis<Rechtstexte>> rechtstexte();

  /// Startet die Registrierung; Ergebnis ist die vorgangId.
  Future<Ergebnis<String>> registrieren(Registrierungsdaten d);

  /// Startet die Anmeldung; Ergebnis ist die vorgangId.
  Future<Ergebnis<String>> anmelden(String email);

  /// Fordert einen neuen Code für den Kanal an.
  Future<Ergebnis<void>> neuerCode(String vorgangId, Kanal k);

  /// Bestätigt einen Code.
  Future<Ergebnis<Bestaetigt>> bestaetige(
    String vorgangId,
    Kanal k,
    String code,
  );

  /// Schließt Registrierung oder Anmeldung ab.
  Future<Ergebnis<Bindung>> abschliessen(
    String vorgangId, {
    Versionen? zugestimmt,
  });

  /// Lädt die Kontodaten.
  Future<Ergebnis<Kontodaten>> konto(String token);

  /// Meldet das Gerät ab.
  Future<Ergebnis<void>> abmelden(String token);

  /// Sperrt das Gerät nach fünf falschen PINs.
  Future<Ergebnis<void>> selbstSperren(String token);

  /// Fordert einen Sperr-Link an.
  Future<Ergebnis<void>> sperrLinkAnfordern(String email);
}
