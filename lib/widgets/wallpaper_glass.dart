import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/wallpaper_service.dart';

class WallpaperGlass extends StatelessWidget {
  const WallpaperGlass({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final (wallpaperAccent, backdrop) =
        context.select<WallpaperService?, (Color?, double)>(
          (wallpaper) => (wallpaper?.widgetAccent, wallpaper?.widgetBackdropLuminance ?? 0),
        );
    final accent = wallpaperAccent ?? const Color(0xFF909090);
    final sampled = HSLColor.fromColor(accent);
    final tint = sampled.withSaturation(
      sampled.saturation.clamp(0.0, 0.74),
    );
    final deep = tint.withLightness(.24).toColor().computeLuminance();
    final light = tint.withLightness(.64).toColor().computeLuminance();
    double contrast(double foreground) =>
        foreground > backdrop
        ? (foreground + .05) / (backdrop + .05)
        : (backdrop + .05) / (foreground + .05);
    final base = contrast(deep) >= contrast(light) ? .24 : .64;
    Color tone(double lightness) =>
        tint.withLightness(lightness).withAlpha(1).toColor();

    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0, .18, .30, .49, .54, 1],
        colors: [
          tone(base + .07),
          tone(base + .18),
          tone(base + .10),
          tone(base),
          tone(base - .07),
          tone(base + .04),
        ],
      ).createShader(bounds),
      child: DefaultTextStyle.merge(
        style: const TextStyle(shadows: []),
        child: child,
      ),
    );
  }
}
