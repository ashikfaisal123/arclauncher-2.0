/// Keeps living-room controls readable when a display has a large logical canvas.
double tvViewingScale(double logicalHeight) =>
    (logicalHeight / 1080).clamp(1.0, 1.65);
