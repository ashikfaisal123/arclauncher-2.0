import 'package:flutter/material.dart';

import '../models/home_icon_style.dart';

/// Styled icon artwork shared by the Home cards and their settings preview.
class HomeStyledIcon extends StatelessWidget {
  const HomeStyledIcon({
    super.key,
    required this.pack,
    required this.palette,
    required this.style,
    required this.colorSeed,
    required this.symbol,
    this.wallpaperAccent,
    this.label,
  });

  final HomeIconPack pack;
  final HomeIconPalette palette;
  final HomeIconStyle style;
  final String colorSeed;
  final Widget symbol;
  final Color? wallpaperAccent;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final (tint, light) = _colors();
    final opacity = style.density / 100;
    final iconScale = style.iconSize / 100;
    final glow = style.glowIntensity / 50;
    final lens = pack == HomeIconPack.glassLenses;
    final oled = pack == HomeIconPack.oled;
    final xenon = pack == HomeIconPack.xenon;
    final name = label;
    final caption = name == null
        ? null
        : Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: const Color(0xFFF1F3FA),
              shadows: const [Shadow(color: Colors.black, blurRadius: 7)],
            ),
          );

    final centeredSymbol = Center(
      child: FractionallySizedBox(
        widthFactor: (lens ? 0.64 : 0.76) * iconScale,
        heightFactor: (lens ? 0.64 : 0.72) * iconScale,
        child: xenon
            ? ColorFiltered(
                colorFilter: ColorFilter.mode(light, BlendMode.srcIn),
                child: symbol,
              )
            : oled
            ? ColorFiltered(
                colorFilter: ColorFilter.mode(
                  light.withValues(alpha: 0.20),
                  BlendMode.srcATop,
                ),
                child: symbol,
              )
            : symbol,
      ),
    );
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(lens ? 999 : (xenon ? 5 : 12)),
        color: oled ? Colors.black : null,
        gradient: oled
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: xenon ? [
                  const Color(0xFF071321),
                  Color.lerp(const Color(0xFF0A1929), tint, 0.35)!,
                  const Color(0xFF030810),
                ] : [
                  Color.lerp(
                    light,
                    Colors.white,
                    0.26,
                  )!.withValues(alpha: opacity * 0.53),
                  tint.withValues(alpha: opacity * 0.64),
                  const Color(0xFF101522).withValues(alpha: opacity * 0.76),
                ],
                stops: const [0, 0.52, 1],
              ),
        border: style.borderThickness == 0
            ? null
            : Border.all(
                width: style.borderThickness,
                color: xenon ? light.withValues(alpha: 0.75) : oled
                    ? light.withValues(alpha: 0.84)
                    : Color.lerp(
                        light,
                        Colors.white,
                        0.65,
                      )!.withValues(alpha: 0.26 + opacity * 0.30),
              ),
        boxShadow: glow > 0
            ? [
                BoxShadow(
                  color: light.withValues(
                    alpha: (oled || xenon ? 0.31 : 0.08 + opacity * 0.25) * glow,
                  ),
                  blurRadius: (lens ? 13 : 9) * (0.7 + 0.3 * glow),
                ),
              ]
            : null,
      ),
      child: lens || caption == null
          ? centeredSymbol
          : Padding(
              padding: const EdgeInsets.fromLTRB(7, 4, 7, 8),
              child: Column(
                children: [
                  Expanded(child: centeredSymbol),
                  caption,
                ],
              ),
            ),
    );

    if (lens) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: AspectRatio(aspectRatio: 1, child: surface)),
            if (caption != null) ...[const SizedBox(height: 4), caption],
          ],
        ),
      );
    }
    return Padding(padding: const EdgeInsets.all(4), child: surface);
  }

  (Color, Color) _colors() {
    final colors = pack == HomeIconPack.xenon && palette == HomeIconPalette.spectrum
        ? const [
            (Color(0xFF124A73), Color(0xFF67E8F9)),
            (Color(0xFF233E83), Color(0xFF90B7FF)),
            (Color(0xFF4E3082), Color(0xFFC7A2FF)),
          ]
        : switch (palette) {
      HomeIconPalette.spectrum => const [
        (Color(0xFF3958C8), Color(0xFF7DB4FF)),
        (Color(0xFF7B42A6), Color(0xFFDDB0FF)),
        (Color(0xFFAB543A), Color(0xFFFFC47A)),
        (Color(0xFF236D89), Color(0xFF76E8E5)),
        (Color(0xFFA13C73), Color(0xFFFF9AC9)),
      ],
      HomeIconPalette.ocean => const [
        (Color(0xFF254CA6), Color(0xFF80B9FF)),
        (Color(0xFF186D83), Color(0xFF81EDF0)),
      ],
      HomeIconPalette.violet => const [
        (Color(0xFF603CA3), Color(0xFFB9A3FF)),
        (Color(0xFF813F8A), Color(0xFFFFACE9)),
      ],
      HomeIconPalette.sunset => const [
        (Color(0xFFA84F45), Color(0xFFFFCB8E)),
        (Color(0xFF95386C), Color(0xFFFFA6C4)),
      ],
      HomeIconPalette.wallpaper => [
        (
          wallpaperAccent ?? const Color(0xFF4754A5),
          Color.lerp(
            wallpaperAccent ?? const Color(0xFF4754A5),
            Colors.white,
            0.5,
          )!,
        ),
      ],
    };
    final index = colorSeed.codeUnits.fold(
      0,
      (value, codeUnit) => (value * 31 + codeUnit) % colors.length,
    );
    return colors[index];
  }
}
