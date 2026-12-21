import 'package:flutter/material.dart';

Future<int?> editWidgetDimension(
  BuildContext context, {
  required String title,
  required String unit,
  required int current,
  required int suggested,
  required int minimum,
  required int maximum,
  String automaticLabel = 'Use size preset',
  ValueChanged<int>? onPreview,
  Widget Function(BuildContext, int)? preview,
  Alignment alignment = Alignment.center,
}) {
  var value = (current == 0 ? suggested : current).clamp(minimum, maximum);
  var adjusted = current != 0;
  return showDialog<int>(
    context: context,
    barrierColor: onPreview != null || preview != null
        ? Colors.transparent
        : null,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) {
        final dialog = AlertDialog(
          alignment: alignment,
          title: Text(title),
          content: SizedBox(
            width: 390,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$value$unit',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTickMarkColor: Colors.transparent,
                    inactiveTickMarkColor: Colors.transparent,
                  ),
                  child: Slider(
                    autofocus: true,
                    min: minimum.toDouble(),
                    max: maximum.toDouble(),
                    divisions: maximum - minimum,
                    value: value.toDouble(),
                    label: '$value$unit',
                    onChanged: (next) {
                      refresh(() {
                        adjusted = true;
                        value = next.round();
                      });
                      onPreview?.call(value);
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 0),
              child: Text(automaticLabel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, adjusted ? value : current),
              child: const Text('Apply'),
            ),
          ],
        );
        return preview == null
            ? dialog
            : Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    child: ExcludeFocus(
                      child: preview(context, adjusted ? value : current),
                    ),
                  ),
                  dialog,
                ],
              );
      },
    ),
  );
}
