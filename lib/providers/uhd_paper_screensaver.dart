import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import 'settings_service.dart';
import 'uhd_paper_feed.dart';

class UhdPaperScreensaver extends ChangeNotifier {
  UhdPaperScreensaver(this._settings);

  final SettingsService _settings;
  final _feed = UhdPaperFeed();
  late final Future<File> _cache = getApplicationSupportDirectory().then(
      (directory) => File('${directory.path}/arc_saver_uhdpaper'));
  Object? _imageOptions;
  ImageProvider? image;
  bool busy = false;
  bool _disposed = false;

  Future<void> prepare() async {
    if (_disposed || busy) return;
    try {
      final file = await _cache;
      if (_disposed || busy) return;
      if (image == null && await file.exists()) {
        final bytes = await file.readAsBytes();
        if (_disposed || busy) return;
        image = ResizeImage(MemoryImage(bytes), width: 3840, allowUpscaling: false);
        notifyListeners();
      }
      final settings = _settings.uhdPaperOptions(screensaver: true);
      final options = (settings.label, settings.topics, settings.quality, settings.shuffle);
      if (image == null || _imageOptions != options ||
          DateTime.now().difference(await file.lastModified()) >= Duration(minutes: settings.interval)) {
        await next();
      }
    } on FileSystemException {
      if (!_disposed) await next();
    }
  }

  Future<bool> next() async {
    if (_disposed || busy) return false;
    busy = true;
    notifyListeners();
    File? pending;
    try {
      final settings = _settings.uhdPaperOptions(screensaver: true);
      final options = (settings.label, settings.topics, settings.quality, settings.shuffle);
      final result = await _feed.next(
        label: settings.label,
        queries: settings.topics.split(',').map((theme) => theme.trim()).where((theme) => theme.isNotEmpty).toSet().toList(),
        quality: settings.quality,
        shuffle: settings.shuffle,
      );
      if (result == null || _disposed) return false;
      final buffer = await ui.ImmutableBuffer.fromUint8List(result.bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        descriptor.dispose();
      } finally {
        buffer.dispose();
      }
      final file = await _cache;
      final staged = pending = File('${file.path}.pending');
      await staged.writeAsBytes(result.bytes, flush: true);
      final current = _settings.uhdPaperOptions(screensaver: true);
      if (_disposed || options != (current.label, current.topics, current.quality, current.shuffle)) return false;
      staged.renameSync(file.path);
      _feed.markDisplayed(result.post);
      _imageOptions = options;
      final previous = image;
      image = ResizeImage(MemoryImage(result.bytes), width: 3840, allowUpscaling: false);
      if (previous != null) await previous.evict();
      return true;
    } catch (_) {
      // Keep the previous screensaver image if the feed or disk is unavailable.
      return false;
    } finally {
      try {
        if (pending != null && pending.existsSync()) pending.deleteSync();
      } on FileSystemException {
        // A remaining temporary file can be overwritten on the next refresh.
      }
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
