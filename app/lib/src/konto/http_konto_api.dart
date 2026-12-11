import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';

// Stummel nach specs/features/konto/design.md (T0e); Umsetzung in T39.

/// [KontoApi] über `dart:io` `HttpClient`; Basis-URL per `DIGIRO_API_URL`.
class HttpKontoApi implements KontoApi {
  /// Erstellt den Client für die Basis-URL [basisUrl].
  new(this.basisUrl);

  /// Basis-URL des Backends.
  final Uri basisUrl;

  @override
  Future<Ergebnis<Rechtstexte>> rechtstexte() => throw UnimplementedError();

  @override
  Future<Ergebnis<String>> registrieren(Registrierungsdaten d) =>
      throw UnimplementedError();

  @override
  Future<Ergebnis<String>> anmelden(String email) => throw UnimplementedError();

  @override
  Future<Ergebnis<void>> neuerCode(String vorgangId, Kanal k) =>
      throw UnimplementedError();

  @override
  Future<Ergebnis<Bestaetigt>> bestaetige(
    String vorgangId,
    Kanal k,
    String code,
  ) => throw UnimplementedError();

  @override
  Future<Ergebnis<Bindung>> abschliessen(
    String vorgangId, {
    Versionen? zugestimmt,
  }) => throw UnimplementedError();

  @override
  Future<Ergebnis<Kontodaten>> konto(String token) =>
      throw UnimplementedError();

  @override
  Future<Ergebnis<void>> abmelden(String token) => throw UnimplementedError();

  @override
  Future<Ergebnis<void>> selbstSperren(String token) =>
      throw UnimplementedError();

  @override
  Future<Ergebnis<void>> sperrLinkAnfordern(String email) =>
      throw UnimplementedError();
}
