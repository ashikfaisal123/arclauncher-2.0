import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ScreensaverSystemMonitor extends StatefulWidget {
  const ScreensaverSystemMonitor({super.key, required this.layout});

  final String layout;

  @override
  State<ScreensaverSystemMonitor> createState() => _ScreensaverSystemMonitorState();
}

class _ScreensaverSystemMonitorState extends State<ScreensaverSystemMonitor> {
  static const _channel = MethodChannel('me.efesser.flauncher/method');
  Map<String, num> _stats = const {};
  late final Timer _timer;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_sample());
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => unawaited(_sample()));
  }

  Future<void> _sample() async {
    if (_loading) return;
    _loading = true;
    try {
      final sample = await _channel.invokeMapMethod<String, num>('arcWidgetStats');
      if (mounted && sample != null) setState(() => _stats = sample);
    } on PlatformException {
      // Keep the previous reading if sampling fails.
    } finally {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final metrics = switch (widget.layout) {
      'Network' => const {'download': 'Download', 'upload': 'Upload'},
      'Memory and storage' => const {'ram': 'Memory', 'disk': 'Storage'},
      _ => const {
        'ram': 'Memory', 'disk': 'Storage', 'download': 'Download', 'upload': 'Upload',
      },
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('System monitor', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final metric in metrics.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              children: [
                Expanded(child: Text(metric.value)),
                Text(_value(metric.key), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
              ],
            ),
          ),
      ],
    );
  }

  String _value(String key) {
    final value = _stats[key];
    if (value == null) return '—';
    return key == 'download' || key == 'upload'
        ? '${(value / 1024).toStringAsFixed(1)} KB/s'
        : '${(value * 100).round()}%';
  }
}
