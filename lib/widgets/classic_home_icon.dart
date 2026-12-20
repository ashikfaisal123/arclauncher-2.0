import 'package:flutter/material.dart';

import '../models/home_icon_style.dart';

class ClassicHomeIcon extends StatelessWidget {
  const ClassicHomeIcon({
    required this.style,
    required this.tintEnabled,
    required this.child,
    this.wallpaperAccent,
    this.borderColor,
    this.glowColor,
    super.key,
  });

  final HomeIconStyle style;
  final bool tintEnabled;
  final Widget child;
  final Color? wallpaperAccent;
  final Color? borderColor;
  final Color? glowColor;

  @override
  Widget build(BuildContext context) {
    final accent = wallpaperAccent;
    final artwork = tintEnabled && accent != null
        ? ColorFiltered(
            colorFilter: ColorFilter.mode(
              Color.lerp(Colors.black, accent, 0.48)!.withValues(alpha: 0.18),
              BlendMode.srcATop,
            ),
            child: child,
          )
        : child;
    final scale = style.iconSize / 100;
    final border = style.borderThickness;
    final glow = style.glowIntensity / 100;
    if (scale == 1 && border == 0 && glow == 0) return artwork;

    final edgeColor = Color.lerp(
      accent ?? const Color(0xFF8BAFD9),
      Colors.white,
      0.3,
    )!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: CustomPaint(
        foregroundPainter: _ClassicIconOutline(
          borderColor: borderColor ?? edgeColor,
          glowColor: glowColor ?? edgeColor,
          border: border,
          glow: glow,
        ),
        child: ColoredBox(
          color: const Color(0xFF171F29),
          child: Transform.scale(scale: scale, child: artwork),
        ),
      ),
    );
  }
}

/// Tints the light artwork in a Classic banner while retaining its baked label.
class ClassicBannerArtwork extends StatelessWidget {
  const ClassicBannerArtwork({
    required this.image,
    required this.iconColor,
    super.key,
  });

  final ImageProvider image;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final artwork = Image(image: image, fit: BoxFit.cover);
    final color = iconColor;
    if (color == null) return artwork;

    // Arc banners include the app name and bezel. Limit the luminance mask to
    // the artwork above the name so neither receives the icon tint.
    return Stack(
      fit: StackFit.expand,
      children: [
        artwork,
        ClipRect(
          clipper: const _ClassicArtworkRegion(),
          child: ColorFiltered(
            colorFilter: ColorFilter.matrix([
              0,
              0,
              0,
              0,
              color.r * 255,
              0,
              0,
              0,
              0,
              color.g * 255,
              0,
              0,
              0,
              0,
              color.b * 255,
              0.372,
              1.252,
              0.126,
              0,
              -192.5,
            ]),
            child: Image(image: image, fit: BoxFit.cover),
          ),
        ),
      ],
    );
  }
}

class _ClassicArtworkRegion extends CustomClipper<Rect> {
  const _ClassicArtworkRegion();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    size.width * 0.12,
    size.height * 0.08,
    size.width * 0.88,
    size.height * 0.68,
  );

  @override
  bool shouldReclip(_ClassicArtworkRegion oldClipper) => false;
}

class _ClassicIconOutline extends CustomPainter {
  const _ClassicIconOutline({
    required this.borderColor,
    required this.glowColor,
    required this.border,
    required this.glow,
  });

  final Color borderColor;
  final Color glowColor;
  final double border;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(12),
    );
    if (glow > 0) {
      canvas.drawRRect(
        outline.deflate(2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 + 5 * glow
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2 + 5 * glow)
          ..color = glowColor.withValues(alpha: 0.85 * glow),
      );
    }
    if (border > 0) {
      canvas.drawRRect(
        outline.deflate(border / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = border
          ..color = borderColor.withValues(alpha: 0.72),
      );
    }
  }

  @override
  bool shouldRepaint(_ClassicIconOutline oldDelegate) =>
      borderColor != oldDelegate.borderColor ||
      glowColor != oldDelegate.glowColor ||
      border != oldDelegate.border ||
      glow != oldDelegate.glow;
}
