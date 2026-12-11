import 'package:material_ui/material_ui.dart';

/// Wurzel-Widget der App. Features hängen sich später hier ein.
class DigiroApp extends StatelessWidget {
  const new({super.key});

  static const String title = 'Digiro';

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: title,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1E4FD8)),
      home: const Scaffold(body: Center(child: Text(title))),
    );
  }
}
