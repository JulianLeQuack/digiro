/// Art des Starts.
sealed class Startart {
  const new();
}

/// Demo ohne Backend.
final class DemoStart extends Startart {
  const new();
}

/// Mit Backend.
final class BackendStart extends Startart {
  const new(this.url);
  final Uri url;
}

Startart startartBestimmen({required String demo, required String apiUrl}) =>
    throw UnimplementedError();
