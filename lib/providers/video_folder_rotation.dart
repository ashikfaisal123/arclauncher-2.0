import 'dart:async';

import 'package:flutter/foundation.dart';

import '../flauncher_channel.dart';

typedef VideoFolderOptions = ({String folder, String category, int seconds, bool shuffle});

class VideoFolderRotation extends ChangeNotifier {
  VideoFolderOptions? _options;
  Timer? _timer;
  String? _current;
  bool _busy = false;
  final Set<String> _played = {};

  String? get current => _current;

  void configure(VideoFolderOptions? options) {
    if (_options == options) return;
    final previous = _options;
    _options = options;
    _timer?.cancel();
    if (options == null || options.folder.isEmpty ||
        previous?.folder != options.folder || previous?.category != options.category) {
      _played.clear();
      _current = null;
      notifyListeners();
    }
    if (options == null || options.folder.isEmpty) return;
    if (options.seconds > 0) {
      _timer = Timer.periodic(Duration(seconds: options.seconds), (_) => unawaited(next()));
    }
    if (_current == null) unawaited(next());
  }

  Future<void> next() async {
    final options = _options;
    if (options == null || options.folder.isEmpty || _busy) return;
    _busy = true;
    try {
      final entries = await FLauncherChannel().listFolderVideos(options.folder);
      if (_options != options) return;
      final available = <String>[
        for (final entry in entries)
          if (options.category.isEmpty || entry['category'] == options.category)
            entry['uri']!,
      ]..sort();
      if (available.isEmpty) return;
      if (options.shuffle && available.every(_played.contains)) _played.clear();
      if (options.shuffle) {
        available.removeWhere(_played.contains);
        available.shuffle();
        if (available.length > 1 && available.first == _current) {
          available.add(available.removeAt(0));
        }
      }
      final index = options.shuffle ? 0 : (available.indexOf(_current ?? '') + 1) % available.length;
      final next = available[index];
      _played.add(next);
      if (next != _current) {
        _current = next;
        notifyListeners();
      }
    } catch (error) {
      debugPrint('Video folder unavailable: $error');
    } finally {
      _busy = false;
      if (_options != options && _options != null && _current == null) unawaited(next());
    }
  }

  @override
  void dispose() {
    _options = null;
    _timer?.cancel();
    super.dispose();
  }
}
