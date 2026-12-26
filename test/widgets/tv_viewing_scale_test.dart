import 'package:arclauncher/widgets/focus_aware_app_bar.dart';
import 'package:arclauncher/widgets/tv_viewing_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TV controls grow on a large canvas and stay bounded', () {
    expect(tvViewingScale(720), 1);
    expect(tvViewingScale(1080), 1);
    expect(tvViewingScale(1440), closeTo(4 / 3, 0.001));
    expect(tvViewingScale(1858), 1.65);
    expect(tvViewingScale(4320), 1.65);
  });

  test('a larger toolbar reserves its full height', () {
    final bar = FocusAwareAppBar(onRefresh: () {}, scale: 1.4);
    expect(bar.preferredSize.height, closeTo(kToolbarHeight * 1.4, 0.001));
  });
}
