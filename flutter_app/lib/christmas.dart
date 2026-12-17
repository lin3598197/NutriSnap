import 'package:material_ui/material_ui.dart';

/// The Christmas theme is on by default during December, until the user chooses in Settings.
bool isChristmasSeason(DateTime date) => date.month == DateTime.december;

const christmasRed = Color(0xFFB3202C);

ThemeData buildChristmasTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: christmasRed,
      brightness: brightness,
      primary: dark ? null : christmasRed,
    ),
    useMaterial3: true,
    scaffoldBackgroundColor: dark ? null : const Color(0xFFFBF5EC),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF7A1620) : christmasRed,
      foregroundColor: Colors.white,
    ),
  );
}

/// Snow and a string of lights drawn behind the app bar's title and buttons.
class ChristmasLights extends StatelessWidget {
  const ChristmasLights({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
        child: CustomPaint(painter: _ChristmasPainter(), size: Size.infinite),
      );
}

class _ChristmasPainter extends CustomPainter {
  const _ChristmasPainter();

  static const _bulbs = [Color(0xFFFFD166), Color(0xFF7FE0A8), Colors.white, Color(0xFF8ECBFF)];

  // Position inside a 120 px wide tile, as (x, fraction of the height, radius).
  static const _flakes = [(14.0, 0.25, 2.0), (46.0, 0.65, 1.5), (78.0, 0.4, 2.5), (106.0, 0.12, 1.2)];

  @override
  void paint(Canvas canvas, Size size) {
    final snow = Paint()..color = const Color(0x8CFFFFFF);
    for (var left = 0.0; left < size.width; left += 120) {
      for (final (x, y, radius) in _flakes) {
        canvas.drawCircle(Offset(left + x, size.height * y), radius, snow);
      }
    }
    final wireY = size.height - 6;
    canvas.drawLine(
      Offset(0, wireY), Offset(size.width, wireY),
      Paint()..color = const Color(0xFF0D3B26)..strokeWidth = 1.5,
    );
    var i = 0;
    for (var x = 12.0; x < size.width; x += 24) {
      canvas.drawCircle(Offset(x, wireY + 1), 3, Paint()..color = _bulbs[i++ % _bulbs.length]);
    }
  }

  @override
  bool shouldRepaint(_ChristmasPainter oldDelegate) => false;
}
