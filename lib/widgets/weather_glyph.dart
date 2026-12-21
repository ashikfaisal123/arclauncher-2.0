import 'dart:math' as math;

import 'package:flutter/material.dart';

enum WeatherSky {
  sun,
  moon,
  partly,
  partlyNight,
  cloud,
  fog,
  rain,
  snow,
  storm,
}

WeatherSky weatherSky(Object? code, Object? daylight) => switch (code) {
  0 => daylight == 0 ? WeatherSky.moon : WeatherSky.sun,
  1 || 2 => daylight == 0 ? WeatherSky.partlyNight : WeatherSky.partly,
  45 || 48 => WeatherSky.fog,
  51 ||
  53 ||
  55 ||
  56 ||
  57 ||
  61 ||
  63 ||
  65 ||
  66 ||
  67 ||
  80 ||
  81 ||
  82 => WeatherSky.rain,
  71 || 73 || 75 || 77 || 85 || 86 => WeatherSky.snow,
  95 || 96 || 99 => WeatherSky.storm,
  _ => WeatherSky.cloud,
};

String weatherSkyName(WeatherSky sky) => switch (sky) {
  WeatherSky.sun || WeatherSky.moon => 'Clear',
  WeatherSky.partly || WeatherSky.partlyNight => 'Partly cloudy',
  WeatherSky.cloud => 'Cloudy',
  WeatherSky.fog => 'Fog',
  WeatherSky.rain => 'Rain',
  WeatherSky.snow => 'Snow',
  WeatherSky.storm => 'Thunderstorms',
};

Color weatherSkyTint(WeatherSky sky, [Color? wallpaper, double blend = .85]) {
  final condition = switch (sky) {
    WeatherSky.sun || WeatherSky.partly => const Color(0xFFFFB642),
    WeatherSky.moon || WeatherSky.partlyNight || WeatherSky.storm => const Color(0xFFA8A5FF),
    WeatherSky.snow => const Color(0xFFB6E6FF),
    _ => const Color(0xFF48BAFF),
  };
  if (wallpaper == null) return condition;
  final original = HSLColor.fromColor(condition);
  final background = HSLColor.fromColor(wallpaper);
  return Color.lerp(condition, background.withLightness(original.lightness).toColor(), blend)!;
}

/// A single animation clock for the current conditions and the hourly row.
class WeatherIconMotion extends StatefulWidget {
  const WeatherIconMotion({
    required this.enabled,
    required this.child,
    super.key,
  });

  final bool enabled;
  final Widget child;

  @override
  State<WeatherIconMotion> createState() => _WeatherIconMotionState();
}

class _WeatherIconMotionState extends State<WeatherIconMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(WeatherIconMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final active =
        widget.enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (active && !_clock.isAnimating) _clock.repeat();
    if (!active && _clock.isAnimating) _clock.stop();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _WeatherClock(
    animation: _clock.isAnimating ? _clock : _stillWeather,
    child: widget.child,
  );
}

const _stillWeather = AlwaysStoppedAnimation<double>(0.22);

class _WeatherClock extends InheritedWidget {
  const _WeatherClock({required this.animation, required super.child});

  final Animation<double> animation;

  @override
  bool updateShouldNotify(_WeatherClock oldWidget) =>
      animation != oldWidget.animation;
}

class WeatherGlyph extends StatelessWidget {
  const WeatherGlyph(
    this.sky, {
    required this.size,
    this.animated = true,
    this.phaseOffset = 0,
    this.wallpaperAccent,
    this.wallpaperBlend = .85,
    super.key,
  });

  final WeatherSky sky;
  final double size;
  final bool animated;
  final double phaseOffset;
  final Color? wallpaperAccent;
  final double wallpaperBlend;

  @override
  Widget build(BuildContext context) {
    final animation = animated
        ? context.dependOnInheritedWidgetOfExactType<_WeatherClock>()?.animation
        : null;
    return Semantics(
      label: weatherSkyName(sky),
      child: SizedBox.square(
        dimension: size,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _WeatherPainter(
              sky,
              animation ?? _stillWeather,
              phaseOffset,
              wallpaperAccent,
              wallpaperBlend,
            ),
          ),
        ),
      ),
    );
  }
}

class _WeatherPainter extends CustomPainter {
  _WeatherPainter(this.sky, this.animation, this.phaseOffset, this.wallpaperAccent,
      this.wallpaperBlend)
    : super(repaint: animation);

  final WeatherSky sky;
  final Animation<double> animation;
  final double phaseOffset;
  final Color? wallpaperAccent;
  final double wallpaperBlend;
  late final _palette = wallpaperAccent == null ? null : HSLColor.fromColor(wallpaperAccent!);
  final _shades = <Color, Color>{};

  Color _shade(Color source) {
    final palette = _palette;
    if (palette == null || wallpaperBlend == 0) return source;
    return _shades.putIfAbsent(source, () {
      final original = HSLColor.fromColor(source);
      final toned = palette.withLightness(original.lightness)
          .withSaturation(original.saturation * .25 + palette.saturation * .75)
          .withAlpha(original.alpha).toColor();
      return Color.lerp(source, toned, wallpaperBlend)!;
    });
  }

  List<Color> _tones(List<Color> colors) => colors.map(_shade).toList(growable: false);

  static const _turn = math.pi * 2;
  static const _air = Color(0xFF48BAFF);
  static const _ice = Color(0xFFE2F5FF);
  static const _gold = Color(0xFFFFB642);

  static final _cloud = Path()
    ..moveTo(24, 69)
    ..cubicTo(12, 69, 5, 61, 9, 51)
    ..cubicTo(12, 43, 20, 39, 30, 41)
    ..cubicTo(32, 28, 42, 19, 55, 19)
    ..cubicTo(68, 19, 77, 28, 79, 40)
    ..cubicTo(89, 39, 96, 46, 96, 55)
    ..cubicTo(96, 64, 89, 69, 78, 69)
    ..close();
  static final _crescent = Path.combine(
    PathOperation.difference,
    Path()..addOval(const Rect.fromLTRB(-1, -1, 1, 1)),
    Path()..addOval(const Rect.fromLTRB(-0.23, -1.27, 1.56, 0.55)),
  );
  static final _bolt = Path()
    ..moveTo(56, 57)
    ..lineTo(44, 75)
    ..lineTo(53, 75)
    ..lineTo(48, 92)
    ..lineTo(66, 69)
    ..lineTo(57, 69)
    ..lineTo(64, 57)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / 100;
    final t = (animation.value + phaseOffset) % 1;
    canvas.save();
    canvas.translate(
      (size.width - 100 * scale) / 2,
      (size.height - 100 * scale) / 2,
    );
    canvas.scale(scale);

    if (size.shortestSide >= 48) _atmosphere(canvas, t);

    switch (sky) {
      case WeatherSky.sun:
        _sun(canvas, const Offset(50, 50), 21, t);
      case WeatherSky.moon:
        _moon(canvas, const Offset(49, 52), 27, t);
      case WeatherSky.partly:
      case WeatherSky.partlyNight:
        if (sky == WeatherSky.partly) {
          _sun(canvas, const Offset(71, 34), 16, t);
        } else {
          _moon(canvas, const Offset(70, 34), 19, t);
        }
        _drawCloud(
          canvas,
          Offset(1 + _wave(t) * 2, 15),
          0.86,
          warm: sky == WeatherSky.partly,
        );
      case WeatherSky.cloud:
        _drawCloud(canvas, Offset(24 - _wave(t) * 3, 7), 0.72, bank: true);
        _drawCloud(canvas, Offset(_wave(t) * 2, 10), 0.94);
      case WeatherSky.fog:
        _drawCloud(canvas, Offset(10 + _wave(t) * 3, 1), 0.81, bank: true);
        _fog(canvas, t);
      case WeatherSky.rain:
      case WeatherSky.snow:
      case WeatherSky.storm:
        final storm = sky == WeatherSky.storm;
        _precipitation(canvas, t, snow: sky == WeatherSky.snow, storm: storm);
        if (storm) _drawBolt(canvas, t);
        _drawCloud(canvas, Offset(_wave(t) * 1.8, -5), 0.98, storm: storm);
    }
    canvas.restore();
  }

  static double _wave(double t) => math.sin(t * _turn);

  void _atmosphere(Canvas canvas, double t) {
    final tone = weatherSkyTint(sky, wallpaperAccent, wallpaperBlend);
    const center = Offset(50, 49);
    final bounds = Rect.fromCircle(center: center, radius: 49);
    canvas.drawCircle(
      center, 49,
      Paint()..shader = RadialGradient(
        colors: [tone.withValues(alpha: .22), tone.withValues(alpha: .08), tone.withAlpha(0)],
        stops: const [0, .60, 1],
      ).createShader(bounds),
    );
    final ring = Rect.fromCircle(center: center, radius: 43);
    canvas.drawArc(
      ring, t * _turn - 1.2, 1.55, false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .85
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          transform: GradientRotation(t * _turn - 1.2),
          colors: [tone.withAlpha(0), tone.withValues(alpha: .58), tone.withAlpha(0)],
          stops: const [0, .2, .42],
        ).createShader(ring),
    );
  }

  void _sun(Canvas canvas, Offset center, double radius, double t) {
    final halo = radius * (1.72 + _wave(t) * 0.06);
    canvas.drawCircle(
      center,
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: _tones(const [
            Color(0x8CFF9D31),
            Color(0x42FFAF3F),
            Color(0x00FF9625),
          ]),
          stops: const [0.28, 0.64, 1],
        ).createShader(Rect.fromCircle(center: center, radius: halo)),
    );

    final ray = Paint()
      ..color = _shade(const Color(0xEEFFD986))
      ..strokeWidth = radius * 0.105
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 10; i++) {
      final angle = (i + t) * _turn / 10;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * (radius * 1.24),
        center + direction * (radius * (i.isEven ? 1.61 : 1.45)),
        ray,
      );
    }

    final disc = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: Alignment(-0.45, -0.52),
          radius: 1.26,
          colors: _tones(const [Color(0xFFFFF9D9), Color(0xFFFFD26D), Color(0xFFF89737)]),
          stops: [0, 0.49, 1],
        ).createShader(disc),
    );
    canvas.drawArc(
      disc.deflate(radius * .11), -math.pi * .93, math.pi * .64, false,
      Paint()
        ..color = _shade(const Color(0xBFFFFAEC))
        ..strokeWidth = radius * .08
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
  }

  void _moon(Canvas canvas, Offset center, double radius, double t) {
    final halo = radius * 1.4;
    canvas.drawCircle(
      center,
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: _tones(const [Color(0x594382FF), Color(0x234F8DFF), Color(0x004F8DFF)]),
        ).createShader(Rect.fromCircle(center: center, radius: halo)),
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(radius);
    canvas.drawPath(
      _crescent,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _tones(const [Color(0xFFFAF6FF), Color(0xFFBEDDFF), Color(0xFF6775C7)]),
        ).createShader(const Rect.fromLTWH(-1, -1, 2, 2)),
    );
    const stars = [
      Offset(0.51, -0.78),
      Offset(0.95, -0.34),
      Offset(0.59, 0.02),
    ];
    for (var i = 0; i < stars.length; i++) {
      final brightness = 0.58 + _wave(t + i * 0.24) * 0.24;
      final star = stars[i];
      final length = .06 + brightness * .09;
      final sparkle = Paint()
        ..color = _shade(_ice).withValues(alpha: brightness)
        ..strokeWidth = .03
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(star - Offset(length, 0), star + Offset(length, 0), sparkle);
      canvas.drawLine(star - Offset(0, length), star + Offset(0, length), sparkle);
    }
    canvas.restore();
  }

  void _drawCloud(
    Canvas canvas,
    Offset origin,
    double scale, {
    bool bank = false,
    bool warm = false,
    bool storm = false,
  }) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    const bounds = Rect.fromLTRB(8, 19, 96, 69);

    canvas.drawPath(
      _cloud,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bank ? 3 : 5
        ..color = _shade(_air).withValues(alpha: bank ? 0.12 : 0.23),
    );
    canvas.drawPath(
      _cloud,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _tones([
            bank ? const Color(0xFF5089BB) : const Color(0xFF88BBEB),
            storm ? const Color(0xFF2D367A) : const Color(0xFF284F83),
            const Color(0xFF101E3D),
            const Color(0xFF0C152C),
          ]),
          stops: const [0, 0.33, 0.69, 1],
        ).createShader(bounds),
    );
    if (!bank) {
      canvas.save();
      canvas.clipPath(_cloud);
      const sheen = Rect.fromLTRB(18, 18, 86, 58);
      canvas.drawOval(
        sheen,
        Paint()..shader = RadialGradient(
          center: Alignment(-.30, -.72),
          colors: _tones(const [Color(0x9AEBF8FF), Color(0x307BBAEF), Color(0x007BBAEF)]),
          stops: [0, .49, 1],
        ).createShader(sheen),
      );
      canvas.restore();
    }
    // The broad blue rim and fine highlight sit over the shaded cloud.
    canvas.drawPath(
      _cloud,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bank ? 1 : 1.6
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _tones([
            const Color(0xFFE2F6FF),
            warm ? const Color(0xFFFFD891) : const Color(0xFF53CCFF),
            const Color(0xFF4270AE),
          ]),
          stops: const [0.05, 0.56, 1],
        ).createShader(bounds),
    );
    canvas.restore();
  }

  void _precipitation(
    Canvas canvas,
    double t, {
    required bool snow,
    required bool storm,
  }) {
    final count = snow ? 6 : storm ? 9 : 8;
    for (var i = 0; i < count; i++) {
      final progress = (t * (snow ? 2 : (i.isEven ? 6 : 8)) + i * 0.19) % 1;
      final alpha = math.sin(progress * math.pi) * 0.86 + 0.14;
      final x = 20.0 + i * (62 / (count - 1));
      final y = 64.0 + progress * 24;
      if (snow) {
        final center = Offset(x + _wave(progress + i * 0.1) * 4, y);
        final flake = Paint()
          ..color = _shade(_ice).withValues(alpha: alpha)
          ..strokeWidth = 1.45
          ..strokeCap = StrokeCap.round;
        for (var spoke = 0; spoke < 3; spoke++) {
          final angle = spoke * math.pi / 3 + t * _turn / 3;
          final arm = Offset(math.cos(angle), math.sin(angle)) * 3.3;
          canvas.drawLine(center - arm, center + arm, flake);
        }
      } else {
        final end = Offset(x - 3.3 * progress, y + 5);
        final start = end + Offset(i.isEven ? 4 : 5, i.isEven ? -7 : -10);
        canvas.drawLine(
          start,
          end,
          Paint()
            ..color = _shade(_air).withValues(alpha: alpha * (storm ? 0.33 : 0.48))
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          start,
          end,
          Paint()
            ..color = _shade(const Color(0xFF8BE2FF)).withValues(alpha: alpha)
            ..strokeWidth = 1.65
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  void _fog(Canvas canvas, double t) {
    for (var i = 0; i < 3; i++) {
      final shift = _wave(t + i * 0.19) * 7;
      final y = 64.0 + i * 9;
      final left = Offset(13 + shift + i * 4, y);
      final right = Offset(86 + shift - i * 6, y);
      canvas.drawLine(
        left,
        right,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4 - i * 0.5
          ..shader = LinearGradient(
            colors: _tones(const [Color(0x004FB5EB), Color(0xCCBCE5FF), Color(0x004FB5EB)]),
          ).createShader(Rect.fromPoints(left, right).inflate(1)),
      );
    }
  }

  void _drawBolt(Canvas canvas, double t) {
    final brightness = 0.72 + _wave(t * 2) * 0.22;
    canvas.drawPath(
      _bolt,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = _shade(_gold).withValues(alpha: brightness * 0.36),
    );
    canvas.drawPath(
      _bolt,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _shade(const Color(0xFFFFF5B5)),
            _shade(_gold).withValues(alpha: brightness),
          ],
        ).createShader(const Rect.fromLTRB(44, 57, 66, 92)),
    );
  }

  @override
  bool shouldRepaint(_WeatherPainter oldDelegate) =>
      oldDelegate.sky != sky ||
      oldDelegate.wallpaperAccent != wallpaperAccent ||
      oldDelegate.wallpaperBlend != wallpaperBlend ||
      oldDelegate.phaseOffset != phaseOffset ||
      oldDelegate.animation != animation;
}
