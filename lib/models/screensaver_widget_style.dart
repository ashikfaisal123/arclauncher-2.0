import 'package:flutter/material.dart';

enum SaverWidgetPosition {
  topLeft('Top left', Alignment.topLeft),
  topCenter('Top center', Alignment.topCenter),
  topRight('Top right', Alignment.topRight),
  centerLeft('Center left', Alignment.centerLeft),
  center('Center', Alignment.center),
  centerRight('Center right', Alignment.centerRight),
  bottomLeft('Bottom left', Alignment.bottomLeft),
  bottomCenter('Bottom center', Alignment.bottomCenter),
  bottomRight('Bottom right', Alignment.bottomRight);

  const SaverWidgetPosition(this.label, this.alignment);
  final String label;
  final Alignment alignment;
}

enum SaverWidgetColor {
  charcoal('Charcoal', Color(0xFF090B10)),
  midnight('Midnight blue', Color(0xFF101C39)),
  plum('Plum', Color(0xFF30203D)),
  forest('Forest', Color(0xFF102D27)),
  wallpaper('Match wallpaper', null);

  const SaverWidgetColor(this.label, this.color);
  final String label;
  final Color? color;
}

enum SaverWidgetKind {
  weather('Weather', SaverWidgetPosition.bottomRight, 35),
  clock('Clock', SaverWidgetPosition.center, 0),
  date('Date', SaverWidgetPosition.bottomCenter, 0),
  photos('Photo slideshow', SaverWidgetPosition.topLeft, 0),
  system('System monitor', SaverWidgetPosition.bottomLeft, 45);

  const SaverWidgetKind(this.label, this.position, this.opacity);
  final String label;
  final SaverWidgetPosition position;
  final int opacity;
}

enum SaverDateMode {
  linked('Follow clock'),
  independent('Separate widget'),
  hidden('Hidden');

  const SaverDateMode(this.label);
  final String label;
}

enum SaverWidgetShape {
  rounded('Rounded'),
  square('Square corners'),
  pill('Pill');

  const SaverWidgetShape(this.label);
  final String label;

  BorderRadius get radius => switch (this) {
    rounded => BorderRadius.circular(16),
    square => BorderRadius.zero,
    pill => BorderRadius.circular(999),
  };
}

enum SaverWidgetField {
  enabled, dateMode, layout, size, width, height, position, shape, color,
  backgroundOpacity, contentOpacity, wallpaperBlend, border, animation,
  clockStyle, photoInterval,
}

typedef SaverWidgetPreview = ({
  SaverWidgetKind kind,
  SaverWidgetField field,
  Object value,
});
