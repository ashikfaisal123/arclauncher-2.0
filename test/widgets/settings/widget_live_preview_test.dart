import 'package:arclauncher/widgets/settings/widget_dimension_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('remote adjusts the preview, Cancel discards, and Apply saves zero',
      (tester) async {
    var saved = 50;
    var previewed = 50;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            final value = await editWidgetDimension(
              context, title: 'Widget opacity', unit: '%', current: saved,
              suggested: 50, minimum: 0, maximum: 100, divisions: 20,
              automaticLabel: null, onPreview: (value) => previewed = value,
            );
            if (value != null) saved = value;
          },
          child: const Text('Edit'),
        ),
      )),
    ));

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(previewed, 55);
    expect(saved, 50);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(saved, 50);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 10; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
    }
    expect(previewed, 0);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(saved, 0);
  });
}
