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
}) {
  var value = (current == 0 ? suggested : current).clamp(minimum, maximum);
  return showDialog<int>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 390,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$value$unit', style: Theme.of(context).textTheme.headlineSmall),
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
                  onChanged: (next) => refresh(() => value = next.round()),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 0), child: Text(automaticLabel)),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, value), child: const Text('Apply')),
        ],
      ),
    ),
  );
}
