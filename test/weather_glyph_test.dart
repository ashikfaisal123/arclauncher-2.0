import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:arclauncher/widgets/weather_glyph.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> _imageBytes(WidgetTester tester, Key key) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }))!;
}

void main() {
  testWidgets('a wallpaper change repaints a static forecast icon', (tester) async {
    final key = GlobalKey();
    Future<void> show(Color accent, {double blend = .85}) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: WeatherGlyph(
              WeatherSky.rain,
              size: 44,
              animated: false,
              wallpaperAccent: accent,
              wallpaperBlend: blend,
            ),
          ),
        ),
      ),
    );

    await show(const Color(0xFF407050));
    final first = await _imageBytes(tester, key);
    await show(const Color(0xFF9B4378));
    expect(await _imageBytes(tester, key), isNot(equals(first)));
    await show(const Color(0xFF9B4378), blend: 0);
    final original = await _imageBytes(tester, key);
    await show(const Color(0xFF407050), blend: 0);
    expect(await _imageBytes(tester, key), equals(original));
  });

  test('partly cloudy hours distinguish daylight from night', () {
    expect(weatherSky(2, 1), WeatherSky.partly);
    expect(weatherSky(2, 0), WeatherSky.partlyNight);
    expect(weatherSky(95, 0), WeatherSky.storm);
  });

  testWidgets(
    'forecast motion respects the animation setting and reduced motion',
    (tester) async {
      final hourlyKey = GlobalKey();
      final staticKey = GlobalKey();
      Future<void> show({
        required bool enabled,
        bool reduceMotion = false,
      }) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduceMotion),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: WeatherIconMotion(
                enabled: enabled,
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RepaintBoundary(
                        key: hourlyKey,
                        child: const WeatherGlyph(
                          WeatherSky.rain,
                          size: 44,
                          phaseOffset: 0.17,
                        ),
                      ),
                      RepaintBoundary(
                        key: staticKey,
                        child: const WeatherGlyph(
                          WeatherSky.rain,
                          size: 38,
                          animated: false,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }

      await show(enabled: true);
      final initialHourly = await _imageBytes(tester, hourlyKey);
      final initialStatic = await _imageBytes(tester, staticKey);
      await tester.pump(const Duration(milliseconds: 550));
      expect(
        await _imageBytes(tester, hourlyKey),
        isNot(equals(initialHourly)),
      );
      expect(await _imageBytes(tester, staticKey), equals(initialStatic));

      await show(enabled: false);
      final disabled = await _imageBytes(tester, hourlyKey);
      await tester.pump(const Duration(milliseconds: 550));
      expect(await _imageBytes(tester, hourlyKey), equals(disabled));

      await show(enabled: true, reduceMotion: true);
      final reduced = await _imageBytes(tester, hourlyKey);
      await tester.pump(const Duration(milliseconds: 550));
      expect(await _imageBytes(tester, hourlyKey), equals(reduced));
    },
  );
}
