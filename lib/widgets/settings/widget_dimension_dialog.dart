import 'package:flutter/material.dart';

Future<int?> editWidgetDimension(
  BuildContext context, {
  required String title,
  required String unit,
  required int current,
  required int suggested,
  required int minimum,
  required int maximum,
  String? automaticLabel = 'Use size preset',
  String Function(int)? format,
  int? divisions,
  ValueChanged<int>? onPreview,
  Widget Function(BuildContext, int)? preview,
  Alignment alignment = Alignment.center,
}) {
  var value = (automaticLabel != null && current == 0 ? suggested : current)
      .clamp(minimum, maximum);
  var adjusted = automaticLabel == null || current != 0;
  return showDialog<int>(
    context: context,
    barrierColor: onPreview != null || preview != null
        ? Colors.transparent
        : null,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) {
        final label = adjusted
            ? format?.call(value) ?? '$value$unit'
            : automaticLabel!;
        final dialog = AlertDialog(
          alignment: alignment,
          title: Text(title),
          content: SizedBox(
            width: 390,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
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
                    divisions: divisions ?? maximum - minimum,
                    value: value.toDouble(),
                    label: label,
                    semanticFormatterCallback: (value) =>
                        format?.call(value.round()) ?? '${value.round()}$unit',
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
            if (automaticLabel != null) TextButton(
              onPressed: () {
                refresh(() {
                  adjusted = false;
                  value = suggested.clamp(minimum, maximum);
                });
                onPreview?.call(0);
              },
              child: Text(automaticLabel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, adjusted ? value : 0),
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
                      child: ExcludeSemantics(
                        child: preview(context, adjusted ? value : 0),
                      ),
                    ),
                  ),
                  dialog,
                ],
              );
      },
    ),
  );
}

Future<T?> editWidgetChoice<T extends Object>(
  BuildContext context, {
  required String title,
  required T current,
  required List<T> choices,
  required String Function(T) label,
  ValueChanged<T>? onPreview,
  Widget Function(BuildContext, T)? preview,
  Alignment alignment = Alignment.center,
}) async {
  final allowed = choices.contains(current) ? choices : [current, ...choices];
  final index = await editWidgetDimension(
    context,
    title: title,
    unit: '',
    current: allowed.indexOf(current),
    suggested: 0,
    minimum: 0,
    maximum: allowed.length - 1,
    automaticLabel: null,
    format: (index) => label(allowed[index]),
    alignment: alignment,
    onPreview: onPreview == null ? null : (index) => onPreview(allowed[index]),
    preview: preview == null ? null : (context, index) => preview(context, allowed[index]),
  );
  return index == null ? null : allowed[index];
}
