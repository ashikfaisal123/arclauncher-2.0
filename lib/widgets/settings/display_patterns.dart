import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class DisplayPatterns extends StatefulWidget {
  const DisplayPatterns({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
    rootNavigator: true,
  ).push<void>(MaterialPageRoute(builder: (_) => const DisplayPatterns()));

  @override
  State<DisplayPatterns> createState() => _DisplayPatternsState();
}

class _DisplayPatternsState extends State<DisplayPatterns> {
  static const patterns = <(String, List<Color>)>[
    ('Shadow detail', [
      Color(0xff000000), Color(0xff040404), Color(0xff080808),
      Color(0xff101010), Color(0xff181818), Color(0xff202020),
      Color(0xff303030), Color(0xff404040),
    ]),
    ('Highlight detail', [
      Color(0xffb0b0b0), Color(0xffc0c0c0), Color(0xffd0d0d0),
      Color(0xffe0e0e0), Color(0xffe8e8e8), Color(0xfff0f0f0),
      Color(0xfff8f8f8), Color(0xffffffff),
    ]),
    ('Color bars', [
      Colors.white, Color(0xffffff00), Color(0xff00ffff), Color(0xff00ff00),
      Color(0xffff00ff), Color(0xffff0000), Color(0xff0000ff), Colors.black,
    ]),
    ('Screen fit', []),
  ];
  int _index = 0;

  void _move(int delta) =>
      setState(() => _index = (_index + delta) % patterns.length);

  @override
  Widget build(BuildContext context) {
    final (label, colors) = patterns[_index];
    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) {
        final key = event.logicalKey;
        if (key != LogicalKeyboardKey.arrowLeft &&
            key != LogicalKeyboardKey.arrowRight &&
            key != LogicalKeyboardKey.select &&
            key != LogicalKeyboardKey.enter) return KeyEventResult.ignored;
        if (event is KeyDownEvent) {
          _move(key == LogicalKeyboardKey.arrowLeft ? -1 : 1);
        }
        return KeyEventResult.handled;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _move(1),
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (colors.isEmpty)
                CustomPaint(painter: _FitGrid())
              else
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final color in colors) Expanded(child: ColoredBox(color: color)),
                ]),
              Positioned(
                left: 24,
                bottom: 24,
                child: ColoredBox(
                  color: Colors.black,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      '$label   ${_index + 1}/${patterns.length}   ·   Left/Right or OK to change   ·   Back to exit',
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FitGrid extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke;
    for (final margin in [1.0, size.shortestSide * .025, size.shortestSide * .05]) {
      canvas.drawRect((Offset.zero & size).deflate(margin), stroke);
    }
    final center = size.center(Offset.zero);
    canvas.drawLine(Offset(0, center.dy), Offset(size.width, center.dy), stroke);
    canvas.drawLine(Offset(center.dx, 0), Offset(center.dx, size.height), stroke);
    canvas.drawCircle(center, size.shortestSide / 4, stroke);
  }

  @override
  bool shouldRepaint(_FitGrid oldDelegate) => false;
}
