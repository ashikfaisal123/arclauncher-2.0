import 'dart:ui';

typedef ClassicIconColors = ({Color? icon, Color? border, Color? glow});

enum ClassicIconColorTarget {
  icon('Icon color'),
  border('Border color'),
  glow('Glow color');

  const ClassicIconColorTarget(this.label);
  final String label;
}

typedef HomeIconStyle = ({
  int density,
  int iconSize,
  double borderThickness,
  int glowIntensity,
});

enum HomeIconPack {
  classic('Classic'),
  glassTiles('Prism Glass · Tiles'),
  glassLenses('Prism Glass · Lenses'),
  oled('Midnight OLED'),
  xenon('Xenon Neon'),
  original('Original App Icons');

  const HomeIconPack(this.label);
  final String label;

  bool get isGlass => this == glassTiles || this == glassLenses;
  bool get isStyled => this != classic && this != original;
}

enum HomeIconPalette {
  spectrum('Spectrum'),
  ocean('Ocean'),
  violet('Violet'),
  sunset('Sunset'),
  wallpaper('Wallpaper accent');

  const HomeIconPalette(this.label);
  final String label;
}
