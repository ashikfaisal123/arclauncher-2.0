/*
 * FLauncher
 * Copyright (C) 2021  Étienne Fesser
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:io';
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:arclauncher/flauncher_channel.dart';
import 'package:arclauncher/gradients.dart';
import 'package:arclauncher/providers/reddit_slideshow.dart';
import 'package:arclauncher/providers/settings_service.dart';
import 'package:arclauncher/providers/unsplash_slideshow.dart';
import 'package:arclauncher/providers/openverse_slideshow.dart';
import 'package:arclauncher/providers/uhd_paper_feed.dart';
import 'package:arclauncher/providers/video_folder_rotation.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show HSLColor;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';

class _RevisionFileImage extends FileImage {
  const _RevisionFileImage(super.file, this.revision);

  final int revision;

  @override
  bool operator ==(Object other) =>
      other is _RevisionFileImage &&
      other.file.path == file.path &&
      other.revision == revision;

  @override
  int get hashCode => Object.hash(file.path, revision);
}

class WallpaperService extends ChangeNotifier {
  final SettingsService _settingsService;
  final FLauncherChannel _channel = FLauncherChannel();

  late File _wallpaperFile;
  late File _wallpaperDayFile;
  late File _wallpaperNightFile;
  late File _wallpaperVideoFile;
  late File _wallpaperDayVideoFile;
  late File _wallpaperNightVideoFile;
  bool _initialized = false;
  Timer? _timer;
  StreamSubscription<FileSystemEvent>? _localWallpaperChanges;
  int _wallpaperRevision = 0;
  int _widgetPaletteRequest = 0;
  Color? _widgetAccent;
  Color? get widgetAccent => _widgetAccent;
  double _widgetBackdropLuminance = 0;
  double get widgetBackdropLuminance => _widgetBackdropLuminance;

  final _rotationChannel = const MethodChannel('me.efesser.flauncher/method');
  Timer? _localRotationTimer;
  late File _rotationImage;
  late SharedPreferences _rotationPreferences;
  bool _rotationReady = false, _rotating = false;
  String _rotationMode = 'shuffle';
  int _rotationSeconds = 3600;
  String? _rotationUri;
  final _shuffleQueue = <String>[];
  List<String> _shuffleLibrary = [];
  int _rotationGeneration = 0;
  String get localRotationMode => _rotationMode;
  int get localRotationSeconds => _rotationSeconds;
  bool get localRotationReady => _rotationReady;
  bool get _canShowRotation =>
      _rotationReady &&
      _rotationMode != 'off' &&
      !_settingsService.timeBasedWallpaperEnabled &&
      !_settingsService.redditWallpaperEnabled &&
      !_settingsService.unsplashSlideshowEnabled &&
      !_settingsService.openverseSlideshowEnabled &&
      !_settingsService.uhdPaperEnabled &&
      _settingsService.wallpaperProviderUuid == null;

  Future<void> _initLocalRotation(Directory directory) async {
    _rotationImage = File('${directory.path}/wallpaper_rotation');
    _rotationPreferences = await SharedPreferences.getInstance();
    final legacy = File('${directory.path}/rotation.conf');
    var previous = <String>[];
    try {
      if (await legacy.exists())
        previous = (await legacy.readAsString()).trim().split(RegExp(r'\s+'));
    } on FileSystemException {
      // Existing settings remain readable from SharedPreferences.
    }
    final legacyMode = previous.isEmpty ? null : previous.first;
    final legacySeconds = previous.length > 1
        ? (int.tryParse(previous[1]) ?? 60) * 60
        : 3600;
    _rotationMode =
        _rotationPreferences.getString('arc_local_rotation_mode') ??
        (const ['off', 'ordered', 'shuffle'].contains(legacyMode)
            ? legacyMode!
            : (await _wallpaperFile.exists() ? 'off' : 'shuffle'));
    _rotationSeconds =
        _rotationPreferences.getInt('arc_local_rotation_seconds') ??
        legacySeconds;
    _rotationUri = _rotationPreferences.getString('arc_local_rotation_uri');
    _rotationReady = true;
    _configureLocalTimer();
  }

  void _configureLocalTimer() {
    _localRotationTimer?.cancel();
    if (!_rotationReady || _rotationMode == 'off') return;
    _localRotationTimer = Timer.periodic(
      Duration(seconds: _rotationSeconds.clamp(10, 86400)),
      (_) => unawaited(_advanceLocalRotation()),
    );
  }

  Future<void> setLocalRotation({
    required String mode,
    required int seconds,
  }) async {
    if (!_rotationReady) return;
    ++_rotationGeneration;
    final changed = _rotationMode != mode;
    _rotationMode = mode;
    _rotationSeconds = seconds;
    if (changed) _shuffleQueue.clear();
    await _rotationPreferences.setString('arc_local_rotation_mode', mode);
    await _rotationPreferences.setInt('arc_local_rotation_seconds', seconds);
    if (!_initialized) return;
    if (changed && mode != 'off' && _settingsService.homeVideoFolderEnabled) {
      await _settingsService.setHomeVideoFolderEnabled(false);
    }
    _configureLocalTimer();
    _updateWallpaper(force: true);
    if (mode != 'off' && !_rotationImage.existsSync())
      await _advanceLocalRotation();
  }

  Future<bool> nextLocalWallpaper() => _advanceLocalRotation(manual: true);

  bool _advancingFromHome = false;

  Future<void> advanceHomeWallpaper() async {
    if (!_initialized || _advancingFromHome) return;
    if (_settingsService.homeVideoFolderEnabled) {
      await _videoFolder.next();
      return;
    }
    if (hasVideoBackground) return;
    _advancingFromHome = true;
    try {
      if (_settingsService.wallpaperProviderUuid != null) {
        await _advancePluginWallpaper();
      } else if (_settingsService.redditWallpaperEnabled) {
        await advanceRedditWallpaper();
      } else if (_settingsService.unsplashSlideshowEnabled) {
        await _advanceSlideshow();
      } else if (_settingsService.openverseSlideshowEnabled) {
        await _advanceOpenverse();
      } else if (_settingsService.uhdPaperEnabled) {
        await advanceUhdPaper();
      } else if (!_settingsService.timeBasedWallpaperEnabled) {
        await nextLocalWallpaper();
      }
    } finally {
      _advancingFromHome = false;
    }
  }

  Future<bool> _advanceLocalRotation({bool manual = false}) async {
    if (!_initialized ||
        !_rotationReady ||
        _rotating ||
        (!manual && !_canShowRotation))
      return false;
    _rotating = true;
    final generation = _rotationGeneration;
    File? pending;
    try {
      final files =
          await _rotationChannel.invokeListMethod<String>(
            'arcRotationImages',
          ) ??
          [];
      if (files.isEmpty || !_initialized || generation != _rotationGeneration)
        return false;
      if (files.length == 1 && files.first == _rotationUri) return false;
      final String chosen;
      if (_rotationMode == 'ordered') {
        chosen = files[(files.indexOf(_rotationUri ?? '') + 1) % files.length];
      } else {
        if (!listEquals(files, _shuffleLibrary) || _shuffleQueue.isEmpty) {
          _shuffleLibrary = List.of(files);
          _shuffleQueue
            ..clear()
            ..addAll(files)
            ..shuffle(_random);
          if (_shuffleQueue.length > 1 && _shuffleQueue.last == _rotationUri) {
            _shuffleQueue.insert(0, _shuffleQueue.removeLast());
          }
        }
        chosen = _shuffleQueue.removeLast();
      }
      final bytes = await _rotationChannel.invokeMethod<Uint8List>(
        'arcReadRotationImage',
        chosen,
      );
      if (bytes == null ||
          bytes.isEmpty ||
          !_initialized ||
          generation != _rotationGeneration)
        return false;
      final target = manual && _rotationMode == 'off'
          ? _wallpaperFile
          : _rotationImage;
      pending = File('${target.path}.pending');
      await pending.writeAsBytes(bytes, flush: true);
      if (!_initialized || generation != _rotationGeneration) return false;
      await pending.rename(target.path);
      pending = null;
      _rotationUri = chosen;
      await _rotationPreferences.setString('arc_local_rotation_uri', chosen);
      if (_initialized) await _refreshImageWallpaper(target);
      return true;
    } on PlatformException catch (error) {
      debugPrint('Arc wallpaper rotation: ${error.code}');
      return false;
    } on FileSystemException catch (error) {
      debugPrint('Arc wallpaper rotation: ${error.message}');
      return false;
    } finally {
      if (pending != null && await pending.exists()) await pending.delete();
      _rotating = false;
    }
  }

  late UnsplashSlideshow _slideshow;
  Timer? _slideshowTimer;
  final Random _random = Random();
  File? _slideshowFile;

  late OpenverseSlideshow _openverseSlideshow;
  Timer? _openverseTimer;
  File? _openverseFile;
  (bool, int, String) _lastOpenverseConfig = (false, 0, '');
  (bool, int, String) get _openverseConfig => (
    _settingsService.openverseSlideshowEnabled,
    _settingsService.openverseIntervalMinutes,
    _settingsService.openverseQuery,
  );

  late RedditSlideshow _redditSlideshow;
  Timer? _redditTimer;
  Timer? _redditDebounce;
  File? _redditFile;

  // Projectivy wallpaper provider plugin (see #67): one fetch every 30
  // minutes, zero work while no provider is selected.
  static const Duration pluginWallpaperRefresh = Duration(minutes: 30);
  File? _pluginWallpaperFile;
  Timer? _pluginTimer;
  String? _lastPluginUuid;
  String? _pluginWallpaperVideoUri;
  final _videoFolder = VideoFolderRotation();

  String? get videoBackgroundUri => _videoFolder.current ?? pluginWallpaperVideoUri;

  void _configureVideoFolder() => _videoFolder.configure(
    _settingsService.homeVideoFolderEnabled ? _settingsService.videoFolderOptions(false) : null,
  );

  void _onVideoFolderChanged() => _updateWallpaper(force: true);

  /// Current plugin video wallpaper, streamed from the provider; only exposed
  /// while a provider is selected.
  String? get pluginWallpaperVideoUri =>
      _settingsService.wallpaperProviderUuid != null
      ? _pluginWallpaperVideoUri
      : null;

  /// Whether any video wallpaper (local or plugin) covers the screen.
  bool get hasVideoBackground =>
      wallpaperVideoFile != null || videoBackgroundUri != null;

  static const Duration redditConfigDebounce = Duration(seconds: 3);

  /// Credit to display while the Reddit wallpaper is on screen.
  String? get redditWallpaperCredit {
    if (!_settingsService.redditWallpaperEnabled || _redditFile == null)
      return null;
    final sub = _settingsService.redditCurrentSubreddit;
    final author = _settingsService.redditCurrentAuthor;
    if (sub != null && sub.isNotEmpty) {
      if (author != null && author.isNotEmpty) {
        return "r/$sub • u/$author";
      }
      return "r/$sub";
    }
    return _settingsService.redditCurrentTitle;
  }

  String? get redditWallpaperTitle =>
      _settingsService.redditWallpaperEnabled && _redditFile != null
      ? _settingsService.redditCurrentTitle
      : null;

  /// Photographer credit to display while the Unsplash slideshow is on screen.
  String? get slideshowAuthor =>
      _settingsService.unsplashSlideshowEnabled && _slideshowFile != null
      ? _settingsService.unsplashAuthor
      : null;

  ImageProvider? _wallpaper;
  ImageProvider? _wallpaperSource;
  String? _lastGradientUuid;
  int get wallpaperRevision => _wallpaperRevision;

  ImageProvider? get wallpaper => _wallpaper;

  File? get wallpaperVideoFile {
    final f = _resolveActiveVideoFile();
    return f != null && f.existsSync() ? f : null;
  }

  FLauncherGradient get gradient => FLauncherGradients.all.firstWhere(
    (gradient) => gradient.uuid == _settingsService.gradientUuid,
    // Default backdrop: dark slate, so white text and the glass dock read
    // well out of the box on TV panels.
    orElse: () => FLauncherGradients.viciousStance,
  );

  WallpaperService(this._settingsService) : _wallpaper = null {
    _settingsService.addListener(_onSettingsChanged);
    _init();
  }

  (bool, int, int) _lastTimeBasedConfig = (false, 6, 18);
  (bool, int, int) get _timeBasedConfig => (
    _settingsService.timeBasedWallpaperEnabled,
    _settingsService.timeBasedDayStartHour,
    _settingsService.timeBasedNightStartHour,
  );
  // Slideshow settings that require restarting its timer when they change.
  (bool, int) _lastSlideshowConfig = (false, 0);
  (bool, int) get _slideshowConfig => (
    _settingsService.unsplashSlideshowEnabled,
    _settingsService.unsplashIntervalMinutes,
  );

  (bool, int, List<String>, String) _lastRedditConfig = (false, 0, [], '');
  final _uhdPaper = UhdPaperFeed();
  late File _uhdPaperFile;
  Timer? _uhdPaperTimer;
  bool _uhdPaperBusy = false;
  int _uhdPaperGeneration = 0;
  int _uhdPaperRevision = 0;
  bool get uhdPaperBusy => _uhdPaperBusy;
  (bool, int, String, String, String, bool)? _lastUhdPaperConfig;
  (bool, int, String, String, String, bool) get _uhdPaperConfig => (
    _settingsService.uhdPaperEnabled, _settingsService.uhdPaperInterval,
    _settingsService.uhdPaperLabel, _settingsService.uhdPaperTopics,
    _settingsService.uhdPaperQuality, _settingsService.uhdPaperShuffle,
  );
  (bool, int, List<String>, String) get _redditConfig => (
    _settingsService.redditWallpaperEnabled,
    _settingsService.redditIntervalMinutes,
    _settingsService.redditSubreddits,
    _settingsService.redditSort,
  );

  void _onSettingsChanged() {
    if (_initialized) _configureVideoFolder();
    if (_initialized && _uhdPaperConfig != _lastUhdPaperConfig) {
      _updateUhdPaperState();
      _updateWallpaper(force: true);
    }
    if (_lastGradientUuid != _settingsService.gradientUuid) {
      _lastGradientUuid = _settingsService.gradientUuid;
      if (_initialized && _wallpaper == null) _updateWallpaper(force: true);
    }
    if (_timeBasedConfig != _lastTimeBasedConfig) {
      _lastTimeBasedConfig = _timeBasedConfig;
      _updateTimerState();
      _updateWallpaper();
    }
    final pluginUuid = _settingsService.wallpaperProviderUuid;
    if (_initialized && pluginUuid != _lastPluginUuid) {
      _lastPluginUuid = pluginUuid;
      _updatePluginState();
      _updateWallpaper(force: true);
    }
    if (_initialized && _slideshowConfig != _lastSlideshowConfig) {
      _lastSlideshowConfig = _slideshowConfig;
      _lastOpenverseConfig = _openverseConfig;
      _updateSlideshowState();
      _updateWallpaper(force: true);
    }
    if (_initialized && _openverseConfig != _lastOpenverseConfig) {
      _lastOpenverseConfig = _openverseConfig;
      _updateOpenverseState();
      _updateWallpaper(force: true);
    }
    if (_initialized && _redditConfig != _lastRedditConfig) {
      _lastRedditConfig = _redditConfig;
      // Debounce while enabled so toggling several subreddits in a row triggers
      // a single fetch instead of one per change.
      _redditDebounce?.cancel();
      if (_settingsService.redditWallpaperEnabled) {
        _redditDebounce = Timer(redditConfigDebounce, _updateRedditState);
      } else {
        _updateRedditState();
      }
      _updateWallpaper(force: true);
    }
  }

  @override
  void dispose() {
    _videoFolder.dispose();
    _widgetPaletteRequest++;
    _initialized = false;
    _localWallpaperChanges?.cancel();
    _localRotationTimer?.cancel();
    _settingsService.removeListener(_onSettingsChanged);
    _timer?.cancel();
    _slideshowTimer?.cancel();
    _openverseTimer?.cancel();
    _openverseTimer?.cancel();
    _redditTimer?.cancel();
    _uhdPaperTimer?.cancel();
    _redditDebounce?.cancel();
    _pluginTimer?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    final directory = await getApplicationDocumentsDirectory();
    _wallpaperFile = File("${directory.path}/wallpaper");
    if (FileSystemEntity.isWatchSupported) {
      _localWallpaperChanges = directory.watch().listen(
        (event) async {
          if (event.path != _wallpaperFile.path &&
              !(event is FileSystemMoveEvent &&
                  event.destination == _wallpaperFile.path))
            return;
          await FileImage(_wallpaperFile).evict();
          if (_initialized) _updateWallpaper(force: true);
        },
        onError: (Object error) => debugPrint('Wallpaper watch failed: $error'),
      );
    }
    _wallpaperDayFile = File("${directory.path}/wallpaper_day");
    _wallpaperNightFile = File("${directory.path}/wallpaper_night");
    _wallpaperVideoFile = File("${directory.path}/wallpaper_video");
    _wallpaperDayVideoFile = File("${directory.path}/wallpaper_day_video");
    _wallpaperNightVideoFile = File("${directory.path}/wallpaper_night_video");
    _slideshow = UnsplashSlideshow(Directory("${directory.path}/slideshow"));
    _slideshowFile = newestCachedImage(_slideshow.cacheDir);
    _openverseSlideshow = OpenverseSlideshow(
      Directory("${directory.path}/openverse_slideshow"),
    );
    _openverseFile = newestCachedImage(_openverseSlideshow.cacheDir);
    _redditSlideshow = RedditSlideshow(
      Directory("${directory.path}/reddit_slideshow"),
    );
    _redditFile = newestCachedImage(_redditSlideshow.cacheDir);
    _pluginWallpaperFile = File("${directory.path}/wallpaper_plugin");
    _uhdPaperFile = File("${directory.path}/wallpaper_uhdpaper");
    _initialized = true;
    await _initLocalRotation(directory);
    if (_canShowRotation &&
        (!_rotationImage.existsSync() ||
            DateTime.now()
                    .difference(_rotationImage.lastModifiedSync())
                    .inSeconds >=
                _rotationSeconds)) {
      unawaited(_advanceLocalRotation());
    }

    _lastTimeBasedConfig = _timeBasedConfig;
    _lastSlideshowConfig = _slideshowConfig;
    _lastOpenverseConfig = _openverseConfig;
    _lastRedditConfig = _redditConfig;
    _lastPluginUuid = _settingsService.wallpaperProviderUuid;
    _updateWallpaper();
    _updateTimerState();
    _updateSlideshowState();
    _updateOpenverseState();
    _updateRedditState();
    _updatePluginState();
    _updateUhdPaperState();
    _videoFolder.addListener(_onVideoFolderChanged);
    _configureVideoFolder();
  }

  void _updateUhdPaperState() {
    final previous = _lastUhdPaperConfig;
    final config = _uhdPaperConfig;
    _lastUhdPaperConfig = config;
    _uhdPaperGeneration++;
    _uhdPaperTimer?.cancel();
    final (enabled, minutes, _, _, _, _) = config;
    if (!enabled) return;
    final interval = Duration(minutes: minutes.clamp(5, 1440));
    _uhdPaperTimer = Timer.periodic(interval, (_) => unawaited(advanceUhdPaper()));
    if (previous != null || !_uhdPaperFile.existsSync() ||
        DateTime.now().difference(_uhdPaperFile.lastModifiedSync()) >= interval) {
      unawaited(advanceUhdPaper());
    }
  }

  Future<bool> advanceUhdPaper() async {
    if (!_initialized || _uhdPaperBusy || !_settingsService.uhdPaperEnabled) return false;
    _uhdPaperBusy = true;
    final generation = _uhdPaperGeneration;
    final (_, _, label, topics, quality, shuffle) = _uhdPaperConfig;
    final pending = File('${_uhdPaperFile.path}.pending');
    notifyListeners();
    try {
      final queries = topics.split(',').map((item) => item.trim())
          .where((item) => item.isNotEmpty).toSet().toList();
      final result = await _uhdPaper.next(label: label, queries: queries, quality: quality, shuffle: shuffle);
      if (result == null || !_initialized || generation != _uhdPaperGeneration) return false;
      final buffer = await ui.ImmutableBuffer.fromUint8List(result.bytes);
      try {
        final image = await ui.ImageDescriptor.encoded(buffer);
        image.dispose();
      } finally {
        buffer.dispose();
      }
      await pending.writeAsBytes(result.bytes, flush: true);
      if (!_initialized || generation != _uhdPaperGeneration) return false;
      pending.renameSync(_uhdPaperFile.path);
      _uhdPaperRevision++;
      _uhdPaper.markDisplayed(result.post);
      await _settingsService.setUhdPaperTitle(result.post.title);
      if (_initialized) _updateWallpaper(force: true);
      return true;
    } catch (error) {
      debugPrint('UHD Paper wallpaper unavailable: $error');
      return false;
    } finally {
      try {
        if (pending.existsSync()) pending.deleteSync();
      } on FileSystemException {
        // The original wallpaper remains usable.
      }
      _uhdPaperBusy = false;
      if (_initialized) {
        notifyListeners();
        if (generation != _uhdPaperGeneration) unawaited(advanceUhdPaper());
      }
    }
  }

  void _updateSlideshowState() {
    _slideshowTimer?.cancel();
    _slideshowTimer = null;
    if (!_settingsService.unsplashSlideshowEnabled) return;
    final interval = Duration(
      minutes: _settingsService.unsplashIntervalMinutes,
    );
    _slideshowTimer = Timer.periodic(interval, (_) => _advanceSlideshow());
    final file = _slideshowFile;
    // Reuse the cached image after a reboot unless it is already due for a change.
    if (file == null ||
        DateTime.now().difference(file.lastModifiedSync()) >= interval) {
      _advanceSlideshow();
    }
  }

  Future<void> _advanceSlideshow() async {
    final isDay = isDayTime(DateTime.now());
    final result = await _slideshow.next(
      isDay
          ? pickSlideshowFilter(
              _settingsService.unsplashDaySources,
              defaultDaySlideshowSources,
              _random,
            )
          : pickSlideshowFilter(
              _settingsService.unsplashNightSources,
              defaultNightSlideshowSources,
              _random,
            ),
      _settingsService.unsplashAccessKey,
    );
    if (result == null || !_settingsService.unsplashSlideshowEnabled) return;
    final (file, author) = result;
    _slideshowFile = file;
    await _settingsService.setUnsplashAuthor(author);
    _updateWallpaper(force: true);
  }

  void _updateOpenverseState() {
    _openverseTimer?.cancel();
    _openverseTimer = null;
    if (!_settingsService.openverseSlideshowEnabled) return;
    final interval = Duration(
      minutes: _settingsService.openverseIntervalMinutes,
    );
    _openverseTimer = Timer.periodic(interval, (_) => _advanceOpenverse());
    final file = _openverseFile;
    // Reuse the cached image after a reboot unless it is already due for a change.
    if (file == null ||
        !file.existsSync() ||
        DateTime.now().difference(file.lastModifiedSync()) >= interval) {
      _advanceOpenverse();
    }
  }

  Future<void> _advanceOpenverse() async {
    final result = await _openverseSlideshow.next(
      _settingsService.openverseQuery,
    );
    if (result == null || !_settingsService.openverseSlideshowEnabled) return;
    final (file, author) = result;
    _openverseFile = file;
    await _settingsService.setUnsplashAuthor(author);
    _updateWallpaper(force: true);
  }

  void _updateRedditState() {
    _redditTimer?.cancel();
    _redditTimer = null;
    if (!_settingsService.redditWallpaperEnabled) return;
    final interval = Duration(minutes: _settingsService.redditIntervalMinutes);
    _redditTimer = Timer.periodic(interval, (_) => advanceRedditWallpaper());
    final file = _redditFile;
    if (file == null ||
        DateTime.now().difference(file.lastModifiedSync()) >= interval) {
      advanceRedditWallpaper();
    }
  }

  Future<void> advanceRedditWallpaper() async {
    final result = await _redditSlideshow.next(
      subreddits: _settingsService.redditSubreddits,
      sort: RedditSort.fromKey(_settingsService.redditSort),
      clientId: _settingsService.redditClientId.isNotEmpty
          ? _settingsService.redditClientId
          : null,
      clientSecret: _settingsService.redditClientSecret.isNotEmpty
          ? _settingsService.redditClientSecret
          : null,
      random: _random,
    );
    if (result == null || !_settingsService.redditWallpaperEnabled) return;
    final (file, post) = result;
    _redditFile = file;
    await _settingsService.setRedditWallpaperInfo(
      title: post.title,
      author: post.author,
      subreddit: post.subreddit,
    );
    _updateWallpaper(force: true);
  }

  void _updatePluginState() {
    _pluginTimer?.cancel();
    _pluginTimer = null;
    final uuid = _settingsService.wallpaperProviderUuid;
    if (uuid == null || !_initialized) {
      _pluginWallpaperVideoUri = null;
      return;
    }
    _pluginTimer = Timer.periodic(
      pluginWallpaperRefresh,
      (_) => _advancePluginWallpaper(),
    );
    final file = _pluginWallpaperFile;
    // Reuse the cached wallpaper after a reboot unless it is missing or already due for a change.
    if (file == null ||
        !file.existsSync() ||
        DateTime.now().difference(file.lastModifiedSync()) >=
            pluginWallpaperRefresh) {
      _advancePluginWallpaper();
    }
  }

  Future<void> _advancePluginWallpaper() async {
    final uuid = _settingsService.wallpaperProviderUuid;
    if (uuid == null || !_initialized) return;
    final wallpaper = await _channel.getPluginWallpaper(uuid);
    // The selection may have changed while the fetch was in flight.
    if (_settingsService.wallpaperProviderUuid != uuid) return;

    if (wallpaper.type == "video" && (wallpaper.uri?.isNotEmpty ?? false)) {
      _pluginWallpaperVideoUri = wallpaper.uri;
      _updateWallpaper(force: true);
      return;
    }
    if (wallpaper.type != "image" || (wallpaper.bytes?.isEmpty ?? true)) return;

    _pluginWallpaperVideoUri = null;
    final file = _pluginWallpaperFile;
    if (file == null) return;
    await file.writeAsBytes(wallpaper.bytes!, flush: true);
    _updateWallpaper(force: true);
  }

  void _updateTimerState() {
    final enabled = _settingsService.timeBasedWallpaperEnabled;
    if (enabled && (_timer == null || !_timer!.isActive)) {
      _timer = Timer.periodic(
        const Duration(minutes: 1),
        (_) => _updateWallpaper(),
      );
    } else if (!enabled && _timer != null) {
      _timer?.cancel();
      _timer = null;
    }
  }

  File? _resolveActiveVideoFile() {
    if (!isInitialized) return null;
    if (_canShowRotation && _rotationImage.existsSync()) return null;
    if (_settingsService.redditWallpaperEnabled) return null;
    if (_settingsService.unsplashSlideshowEnabled) return null;
    if (_settingsService.wallpaperProviderUuid != null) return null;
    if (_settingsService.openverseSlideshowEnabled) return null;
    if (_settingsService.uhdPaperEnabled) return null;

    final isDay = isDayTime(DateTime.now());
    final enabled = _settingsService.timeBasedWallpaperEnabled;

    if (enabled) {
      if (isDay && _wallpaperDayVideoFile.existsSync()) {
        return _wallpaperDayVideoFile;
      }
      if (!isDay && _wallpaperNightVideoFile.existsSync()) {
        return _wallpaperNightVideoFile;
      }
      if (_wallpaperVideoFile.existsSync()) {
        return _wallpaperVideoFile;
      }
    } else if (_wallpaperVideoFile.existsSync()) {
      return _wallpaperVideoFile;
    }
    return null;
  }

  bool get isInitialized => _initialized;

  /// Whether [now] falls in the day half of the time-based wallpaper split,
  /// driven by the user-configured start hours. Supports inverted ranges
  /// (day start after night start) by wrapping around midnight.
  bool isDayTime(DateTime now) {
    final hour = now.hour;
    final dayStart = _settingsService.timeBasedDayStartHour;
    final nightStart = _settingsService.timeBasedNightStartHour;
    if (dayStart == nightStart) {
      // Degenerate range: keep the literal "day starts at" semantics.
      return hour >= dayStart;
    }
    if (dayStart < nightStart) {
      return hour >= dayStart && hour < nightStart;
    }
    return hour >= dayStart || hour < nightStart;
  }

  void _updateWallpaper({bool force = false}) {
    final isDay = isDayTime(DateTime.now());
    final enabled = _settingsService.timeBasedWallpaperEnabled;

    final videoFile = _resolveActiveVideoFile();

    ImageProvider? newWallpaper;

    final slideshowFile = _slideshowFile;
    final redditFile = _redditFile;
    final pluginFile = _pluginWallpaperFile;
    final pluginVideoUri = videoBackgroundUri;
    final openverseFile = _openverseFile;
    if (pluginVideoUri != null) {
      // The plugin video background covers the screen instead of an image.
      newWallpaper = null;
    } else if (_settingsService.wallpaperProviderUuid != null &&
        pluginFile != null &&
        pluginFile.existsSync()) {
      newWallpaper = FileImage(pluginFile);
    } else if (_settingsService.redditWallpaperEnabled &&
        redditFile != null &&
        redditFile.existsSync()) {
      newWallpaper = FileImage(redditFile);
    } else if (_settingsService.unsplashSlideshowEnabled &&
        slideshowFile != null &&
        slideshowFile.existsSync()) {
      newWallpaper = FileImage(slideshowFile);
    } else if (_settingsService.openverseSlideshowEnabled &&
        openverseFile != null &&
        openverseFile.existsSync()) {
      newWallpaper = FileImage(openverseFile);
    } else if (_settingsService.uhdPaperEnabled && _uhdPaperFile.existsSync()) {
      newWallpaper = ResizeImage(
        _RevisionFileImage(_uhdPaperFile, _uhdPaperRevision),
        width: 3840,
        allowUpscaling: false,
      );
    } else if (videoFile != null) {
      newWallpaper = null;
    } else if (enabled) {
      if (isDay && _wallpaperDayFile.existsSync()) {
        newWallpaper = FileImage(_wallpaperDayFile);
      } else if (!isDay && _wallpaperNightFile.existsSync()) {
        newWallpaper = FileImage(_wallpaperNightFile);
      } else if (_wallpaperFile.existsSync()) {
        newWallpaper = FileImage(_wallpaperFile); // Fallback
      }
    } else if (_canShowRotation && _rotationImage.existsSync()) {
      newWallpaper = FileImage(_rotationImage);
    } else if (_wallpaperFile.existsSync()) {
      newWallpaper = FileImage(_wallpaperFile);
    }

    if (_wallpaperSource != newWallpaper || videoFile != null || force) {
      _wallpaperSource = newWallpaper;
      _wallpaperRevision++;
      _wallpaper = switch (newWallpaper) {
        FileImage(:final file) => _RevisionFileImage(file, _wallpaperRevision),
        _ => newWallpaper,
      };
      unawaited(_updateWidgetPalette(newWallpaper, videoFile: videoFile));
      notifyListeners();
    }
  }

  Future<void> _updateWidgetPalette(ImageProvider? wallpaper, {File? videoFile}) async {
    final request = ++_widgetPaletteRequest;
    var colors = gradient.gradient.colors;
    var backdrop = colors.first.computeLuminance();
    try {
      final bytes = switch (wallpaper) {
        FileImage(:final file) => await file.readAsBytes(),
        _ when videoFile != null =>
          await _channel.getMediaStoreVideoThumbnail(-1, path: videoFile.path),
        _ => null,
      };
      if (await _sampleWallpaper(bytes) case final sample?) {
        colors = sample.colors;
        backdrop = sample.backdrop;
      }
    } catch (_) {
      // Keep the gradient palette when the source cannot be sampled.
    }
    if (request != _widgetPaletteRequest) return;
    final accent = _dominantWallpaperTint(colors);
    if (accent == _widgetAccent && backdrop == _widgetBackdropLuminance) return;
    _widgetAccent = accent;
    _widgetBackdropLuminance = backdrop;
    notifyListeners();
  }

  static Future<Color?> stillWallpaperAccent(ImageProvider image) async {
    try {
      final source = image is ResizeImage ? image.imageProvider : image;
      final bytes = switch (source) {
        FileImage(:final file) => await file.readAsBytes(),
        MemoryImage(:final bytes) => bytes,
        _ => null,
      };
      final sample = await _sampleWallpaper(bytes);
      return sample == null ? null : _dominantWallpaperTint(sample.colors);
    } catch (_) {
      return null;
    }
  }

  static Future<({List<Color> colors, double backdrop})?> _sampleWallpaper(Uint8List? bytes) async {
    if (bytes == null || bytes.isEmpty) return null;
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 64, targetHeight: 40);
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final pixels = await image.toByteData();
        if (pixels == null) return null;
        final colors = <Color>[];
        var upperLuminance = 0.0;
        final upperPixels = image.width * max(1, image.height ~/ 3);
        for (var i = 0; i < image.width * image.height; i++) {
          final offset = i * 4;
          final color = Color.fromARGB(255, pixels.getUint8(offset),
              pixels.getUint8(offset + 1), pixels.getUint8(offset + 2));
          colors.add(color);
          if (i < upperPixels) upperLuminance += color.computeLuminance();
        }
        return (colors: colors, backdrop: upperLuminance / upperPixels);
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  static Color _dominantWallpaperTint(List<Color> colors) {
    const bins = 24;
    final weights = List<double>.filled(bins, 0);
    final saturation = List<double>.filled(bins, 0);
    final hueX = List<double>.filled(bins, 0);
    final hueY = List<double>.filled(bins, 0);
    for (final color in colors) {
      final hsl = HSLColor.fromColor(color);
      final light = hsl.lightness;
      if (light < .08 || light > .93 || hsl.saturation < .08) continue;
      final index = (hsl.hue / 360 * bins).floor() % bins;
      final weight = hsl.saturation * (1 - (light * 2 - 1).abs());
      final angle = hsl.hue * pi / 180;
      weights[index] += weight;
      saturation[index] += hsl.saturation * weight;
      hueX[index] += cos(angle) * weight;
      hueY[index] += sin(angle) * weight;
    }
    var best = 0;
    var bestWeight = 0.0;
    for (var i = 0; i < bins; i++) {
      final score = weights[(i + bins - 1) % bins] + weights[i] + weights[(i + 1) % bins];
      if (score > bestWeight) {
        best = i;
        bestWeight = score;
      }
    }
    if (bestWeight < colors.length * .025) return const Color(0xFF909090);
    final neighbors = [(best + bins - 1) % bins, best, (best + 1) % bins];
    final x = neighbors.fold(0.0, (sum, i) => sum + hueX[i]);
    final y = neighbors.fold(0.0, (sum, i) => sum + hueY[i]);
    final chroma = neighbors.fold(0.0, (sum, i) => sum + saturation[i]) / bestWeight;
    final hue = (atan2(y, x) * 180 / pi + 360) % 360;
    return HSLColor.fromAHSL(1, hue, chroma.clamp(0.0, .74), .57).toColor();
  }

  Future<void> pickWallpaper(File sourceFile) async {
    if (_rotationReady && _rotationMode != 'off')
      await setLocalRotation(mode: 'off', seconds: _rotationSeconds);
    await _saveImage(sourceFile, _wallpaperFile);
  }

  Future<void> pickWallpaperFromUri(String sourceUri) async {
    if (sourceUri.startsWith('file://')) {
      final file = File(Uri.parse(sourceUri).toFilePath());
      if (await file.exists()) {
        await pickWallpaper(file);
        return;
      }
    }
    final bytes = await _channel.loadContentUriImage(sourceUri);
    if (bytes.isNotEmpty && _rotationReady && _rotationMode != 'off')
      await setLocalRotation(mode: 'off', seconds: _rotationSeconds);
    await _saveImageBytes(bytes, _wallpaperFile);
  }

  Future<void> pickWallpaperDay(File sourceFile) async {
    await _saveImage(sourceFile, _wallpaperDayFile);
  }

  Future<void> pickWallpaperDayFromUri(String sourceUri) async {
    if (sourceUri.startsWith('file://')) {
      final file = File(Uri.parse(sourceUri).toFilePath());
      if (await file.exists()) {
        await pickWallpaperDay(file);
        return;
      }
    }
    await _saveImageBytes(
      await _channel.loadContentUriImage(sourceUri),
      _wallpaperDayFile,
    );
  }

  Future<void> pickWallpaperNight(File sourceFile) async {
    await _saveImage(sourceFile, _wallpaperNightFile);
  }

  Future<void> pickWallpaperNightFromUri(String sourceUri) async {
    if (sourceUri.startsWith('file://')) {
      final file = File(Uri.parse(sourceUri).toFilePath());
      if (await file.exists()) {
        await pickWallpaperNight(file);
        return;
      }
    }
    await _saveImageBytes(
      await _channel.loadContentUriImage(sourceUri),
      _wallpaperNightFile,
    );
  }

  Future<void> pickVideoWallpaper(File sourceFile) async {
    await _saveVideo(sourceFile, _wallpaperVideoFile);
    await _activateImportedWallpaper();
  }

  Future<void> importLiveWallpaper(String uri, {required bool video}) async {
    if (video) {
      final staged = File(await _channel.stageWallpaperVideo(uri));
      try {
        await _saveVideo(staged, _wallpaperVideoFile);
      } finally {
        if (await staged.exists()) await staged.delete();
      }
    } else {
      final bytes = await _channel.loadContentUriImage(uri);
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
      await _saveImageBytes(bytes, _wallpaperFile);
    }

    await _activateImportedWallpaper();
  }

  Future<void> _activateImportedWallpaper() async {
    if (_rotationReady && _rotationMode != 'off') {
      await setLocalRotation(mode: 'off', seconds: _rotationSeconds);
    }
    if (_settingsService.timeBasedWallpaperEnabled) {
      await _settingsService.setTimeBasedWallpaperEnabled(false);
    }
    if (_settingsService.wallpaperProviderUuid != null) {
      await _settingsService.setWallpaperProviderUuid(null);
    }
    if (_settingsService.openverseSlideshowEnabled) {
      await _settingsService.setOpenverseSlideshowEnabled(false);
    }
    if (_settingsService.homeVideoFolderEnabled) {
      await _settingsService.setHomeVideoFolderEnabled(false);
    }
    _updateWallpaper(force: true);
  }

  Future<void> pickVideoWallpaperDay(File sourceFile) async {
    await _saveVideo(sourceFile, _wallpaperDayVideoFile);
  }

  Future<void> pickVideoWallpaperNight(File sourceFile) async {
    await _saveVideo(sourceFile, _wallpaperNightVideoFile);
  }

  Future<void> _saveImage(File sourceFile, File targetFile) async {
    if (_settingsService.uhdPaperEnabled) {
      await _settingsService.setUhdPaperEnabled(false);
    }
    if (_settingsService.redditWallpaperEnabled) {
      await _settingsService.setRedditWallpaperEnabled(false);
    }
    if (_settingsService.unsplashSlideshowEnabled) {
      await _settingsService.setUnsplashSlideshowEnabled(false);
    }
    await _replacePairedVideo(targetFile);

    final readStream = sourceFile.openRead();
    final writeStream = targetFile.openWrite();
    await readStream.cast<List<int>>().pipe(writeStream);

    await _refreshImageWallpaper(targetFile);
  }

  Future<void> _saveImageBytes(Uint8List imageBytes, File targetFile) async {
    if (imageBytes.isEmpty) {
      throw StateError('Unable to read the selected image');
    }
    if (_settingsService.uhdPaperEnabled) {
      await _settingsService.setUhdPaperEnabled(false);
    }

    if (_settingsService.redditWallpaperEnabled) {
      await _settingsService.setRedditWallpaperEnabled(false);
    }
    if (_settingsService.unsplashSlideshowEnabled) {
      await _settingsService.setUnsplashSlideshowEnabled(false);
    }

    await _replacePairedVideo(targetFile);
    await targetFile.writeAsBytes(imageBytes, flush: true);

    await _refreshImageWallpaper(targetFile);
  }

  Future<void> _replacePairedVideo(File targetFile) async {
    // Setting an image means the user no longer wants a video wallpaper, so
    // remove all video wallpaper files (including unrelated ones like the
    // general wallpaper_video when setting wallpaper_day) to prevent stale
    // video playback after switching.
    await cleanVideoWallpaperFiles();
  }

  Future<void> _refreshImageWallpaper(File targetFile) async {
    if (_settingsService.homeVideoFolderEnabled) {
      await _settingsService.setHomeVideoFolderEnabled(false);
    }
    if (targetFile.path == _wallpaperFile.path) {
      if (_settingsService.wallpaperProviderUuid != null) {
        await _settingsService.setWallpaperProviderUuid(null);
      }
      if (_settingsService.openverseSlideshowEnabled) {
        await _settingsService.setOpenverseSlideshowEnabled(false);
      }
      if (_settingsService.timeBasedWallpaperEnabled) {
        await _settingsService.setTimeBasedWallpaperEnabled(false);
      }
    }
    await FileImage(targetFile).evict();
    _updateWallpaper(force: true);
  }

  Future<void> _saveVideo(File sourceFile, File targetVideoFile) async {
    final pending = File('${targetVideoFile.path}.pending');
    try {
      await sourceFile.openRead().pipe(pending.openWrite());
      await pending.rename(targetVideoFile.path);
    } finally {
      if (await pending.exists()) await pending.delete();
    }
    final pairedImage = _pairedImageForVideo(targetVideoFile);
    if (pairedImage != null && pairedImage.path != _wallpaperFile.path && await pairedImage.exists()) {
      await pairedImage.delete();
    }
    if (_settingsService.uhdPaperEnabled) {
      await _settingsService.setUhdPaperEnabled(false);
    }

    if (_settingsService.redditWallpaperEnabled) {
      await _settingsService.setRedditWallpaperEnabled(false);
    }
    if (_settingsService.unsplashSlideshowEnabled) {
      await _settingsService.setUnsplashSlideshowEnabled(false);
    }

    _updateWallpaper(force: true);
  }

  File? _pairedImageForVideo(File videoFile) {
    if (videoFile.path == _wallpaperVideoFile.path) return _wallpaperFile;
    if (videoFile.path == _wallpaperDayVideoFile.path) return _wallpaperDayFile;
    if (videoFile.path == _wallpaperNightVideoFile.path)
      return _wallpaperNightFile;
    return null;
  }

  Future<void> setGradient(FLauncherGradient fLauncherGradient) async {
    if (_settingsService.homeVideoFolderEnabled) {
      await _settingsService.setHomeVideoFolderEnabled(false);
    }
    if (_settingsService.uhdPaperEnabled) {
      await _settingsService.setUhdPaperEnabled(false);
    }
    await cleanImageWallpaperFiles();
    await cleanVideoWallpaperFiles();

    if (_settingsService.redditWallpaperEnabled) {
      await _settingsService.setRedditWallpaperEnabled(false);
    }
    if (_settingsService.unsplashSlideshowEnabled) {
      await _settingsService.setUnsplashSlideshowEnabled(false);
    }

    await _settingsService.setGradientUuid(fLauncherGradient.uuid);
    // Drop the in-memory wallpaper provider so the gradient is shown instead of
    // the (now deleted) image/video file. _updateWallpaper notifies listeners.
    _updateWallpaper(force: true);
  }

  // Cleaning methods

  Future<void> stopHomeLiveWallpaper() async {
    final folderWasEnabled = _settingsService.homeVideoFolderEnabled;
    if (folderWasEnabled) await _settingsService.setHomeVideoFolderEnabled(false);
    if (_settingsService.wallpaperProviderUuid != null && pluginWallpaperVideoUri != null) {
      await _settingsService.setWallpaperProviderUuid(null);
    }
    if (!folderWasEnabled || wallpaperVideoFile != null) await cleanVideoWallpaperFiles();
    _updateWallpaper(force: true);
  }

  Future<void> cleanVideoWallpaperFiles() async {
    if (await _wallpaperVideoFile.exists()) {
      await _wallpaperVideoFile.delete();
    }

    if (await _wallpaperDayVideoFile.exists()) {
      await _wallpaperDayVideoFile.delete();
    }

    if (await _wallpaperNightVideoFile.exists()) {
      await _wallpaperNightVideoFile.delete();
    }
  }

  Future<void> cleanImageWallpaperFiles() async {
    if (await _wallpaperFile.exists()) {
      await _wallpaperFile.delete();
    }

    if (await _wallpaperDayFile.exists()) {
      await _wallpaperDayFile.delete();
    }

    if (await _wallpaperNightFile.exists()) {
      await _wallpaperNightFile.delete();
    }
  }
}
