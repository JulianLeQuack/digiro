import 'package:material_ui/material_ui.dart';

/// Hinweisstreifen des Demo-Modus über allen Seiten und Dialogen
/// (REQ-020 K6 bis K8).
class DemoHinweis extends StatelessWidget {
  /// Erstellt den Hinweis.
  const new({super.key});

  /// Text des Hinweises.
  static const String text =
      'Demo: Es wird nichts gesendet. Bestätigungscode 123456';

  @override
  Widget build(BuildContext context) {
    // Bernstein mit schwarzem Text: Kontrast über 4,5:1 (WCAG 2.1 AA). Ohne
    // maxLines, damit der Text bei großer Schrift umbricht statt
    // abgeschnitten zu werden.
    return Semantics(
      container: true,
      child: Material(
        color: Colors.amber,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: Colors.black),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
