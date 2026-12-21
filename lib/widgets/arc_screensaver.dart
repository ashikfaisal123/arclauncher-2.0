import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../flauncher_channel.dart';
import '../models/screensaver_widget_style.dart';
import '../providers/settings_service.dart';
import '../providers/uhd_paper_screensaver.dart';
import '../providers/video_folder_rotation.dart';
import '../providers/wallpaper_service.dart';
import 'home_widgets.dart';
import 'launcher_alternative_view.dart';
import 'screensaver_system_monitor.dart';
import 'tv_media_picker.dart';
import 'wallpaper_video_background.dart';

class ArcScreensaver extends StatefulWidget {
  const ArcScreensaver({
    super.key,
    this.widgetPreview,
    this.previewBackground,
    this.onBack,
  });

  final SaverWidgetPreview? widgetPreview;
  final String? previewBackground;
  final VoidCallback? onBack;
  static bool _showing = false;

  static Future<void> show(BuildContext context) {
    if (_showing) return Future.value();
    final settings = context.read<SettingsService>();
    final wallpaper = context.read<WallpaperService>();
    final uhdPaper = context.read<UhdPaperScreensaver>();
    _showing = true;
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: wallpaper),
            ChangeNotifierProvider.value(value: uhdPaper),
          ],
          child: const _ArcScreensaverSession(),
        ),
      ),
    ).whenComplete(() => _showing = false);
  }

  static Future<File> _mediaFile(bool video) async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/arc_saver_${video ? "video" : "image"}');
  }

  static Future<void> selectMedia(
    BuildContext context, {
    required bool video,
  }) async {
    final settings = context.read<SettingsService>();
    final media = await TvMediaPicker.show(
      context,
      mode: video ? TvMediaPickerMode.video : TvMediaPickerMode.image,
    );
    if (media == null) return;
    final file = await _mediaFile(video);
    final pending = File('${file.path}.pending');
    try {
      if (media.path case final path? when await File(path).exists()) {
        await File(path).copy(pending.path);
      } else if (!video) {
        final bytes = await FLauncherChannel().loadContentUriImage(media.uri);
        if (bytes.isEmpty) throw const FileSystemException('Empty image');
        await pending.writeAsBytes(bytes, flush: true);
      } else {
        throw const FileSystemException('Cannot read video');
      }
      await pending.rename(file.path);
      await settings.setArcSaverBackground(video ? 'Video' : 'Photo or GIF');
    } on FileSystemException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not read the screensaver file.')),
        );
      }
    } finally {
      if (await pending.exists()) await pending.delete();
    }
  }

  @override
  State<ArcScreensaver> createState() => _ArcScreensaverState();
}

class _ArcScreensaverState extends State<ArcScreensaver> {
  late final _photoFile = ArcScreensaver._mediaFile(false);
  late final _videoFile = ArcScreensaver._mediaFile(true);
  String? _backgroundMode;
  ImageProvider? _sampledImage;
  Color? _wallpaperAccent;
  int _paletteRequest = 0;

  T _value<T extends Object>(SaverWidgetKind kind, SaverWidgetField field, T saved) {
    final preview = widget.widgetPreview;
    return preview != null && preview.kind == kind && preview.field == field
        ? preview.value as T : saved;
  }

  SaverDateMode _dateMode(SettingsService settings) =>
      _value(SaverWidgetKind.date, SaverWidgetField.dateMode, settings.saverDateMode);

  bool _visible(SettingsService settings, SaverWidgetKind kind) {
    final preview = widget.widgetPreview;
    if (kind == SaverWidgetKind.date && preview?.field == SaverWidgetField.dateMode) {
      return _dateMode(settings) == SaverDateMode.independent;
    }
    if (preview?.kind == kind && preview?.field != SaverWidgetField.enabled) return true;
    return _value(kind, SaverWidgetField.enabled, settings.saverWidgetEnabled(kind));
  }

  void _sampleWallpaper(ImageProvider? image) {
    if (image == _sampledImage) return;
    _sampledImage = image;
    final request = ++_paletteRequest;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || request != _paletteRequest) return;
      final accent = image == null
          ? null
          : await WallpaperService.stillWallpaperAccent(image);
      if (mounted && request == _paletteRequest && accent != _wallpaperAccent) {
        setState(() => _wallpaperAccent = accent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final preview = widget.widgetPreview;
    final onBack = widget.onBack;
    final mode = widget.previewBackground ?? settings.arcSaverBackground;
    if (_backgroundMode != mode) {
      _backgroundMode = mode;
      _sampledImage = null;
      _wallpaperAccent = null;
      _paletteRequest++;
    }
    final samplePalette = SaverWidgetKind.values.any((kind) =>
        _visible(settings, kind) &&
        _value(kind, SaverWidgetField.wallpaperBlend, settings.saverWidgetWallpaperBlend(kind)) > 0);
    if (samplePalette && mode == SettingsService.uhdPaperSaverBackground) {
      _sampleWallpaper(context.select<UhdPaperScreensaver, ImageProvider?>(
        (source) => source.image,
      ));
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: preview == null,
        onKeyEvent: (_, event) {
          if (preview != null) return KeyEventResult.ignored;
          // Ignore the release of the key used to start the preview.
          if (event is KeyDownEvent) {
            final key = event.logicalKey;
            if (onBack != null && (key == LogicalKeyboardKey.escape ||
                key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.gameButtonB)) {
              onBack();
            } else {
              Navigator.of(context).pop();
            }
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: preview == null ? () => Navigator.of(context).pop() : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _background(context, mode, samplePalette),
              ColoredBox(
                color: Colors.black.withValues(
                  alpha: settings.arcSaverDim / 100,
                ),
              ),
              for (final kind in SaverWidgetKind.values)
                if (_visible(settings, kind))
                  _widget(context, settings, kind),
            ],
          ),
        ),
      ),
    );
  }

  Widget _widget(BuildContext context, SettingsService settings, SaverWidgetKind kind) {
    final preview = widget.widgetPreview;
    T value<T extends Object>(SaverWidgetField field, T saved) => _value(kind, field, saved);
    final layout = value(SaverWidgetField.layout, settings.saverWidgetLayout(kind));
    final width = switch (kind) {
      SaverWidgetKind.weather => layout == 'Current conditions' ? 345.0 : 460.0,
      SaverWidgetKind.clock => 550.0,
      SaverWidgetKind.date => 420.0,
      SaverWidgetKind.photos => 300.0,
      SaverWidgetKind.system => 320.0,
    };
    final explicitWidth = value(SaverWidgetField.width, settings.saverWidgetWidth(kind));
    final explicitHeight = value(SaverWidgetField.height, settings.saverWidgetHeight(kind));
    final homeAccent = context.select<WallpaperService, Color?>((service) => service.widgetAccent);
    final saverAccent = _backgroundMode == 'Black'
        ? const Color(0xFF909090)
        : _wallpaperAccent;
    final wallpaperAccent = saverAccent ?? homeAccent;
    final blend = value(SaverWidgetField.wallpaperBlend, settings.saverWidgetWallpaperBlend(kind)) / 100;
    final baseColor = value(SaverWidgetField.color, settings.saverWidgetColor(kind)).color ??
        HSLColor.fromColor(homeAccent ?? const Color(0xFF354060)).withLightness(.18).toColor();
    final color = kind == SaverWidgetKind.weather || wallpaperAccent == null ? baseColor
        : Color.lerp(baseColor,
            HSLColor.fromColor(wallpaperAccent).withLightness(.18).toColor(), blend)!;
    final theme = Theme.of(context);
    final textTint = wallpaperAccent == null ? null : Color.lerp(
      theme.colorScheme.onSurface,
      HSLColor.fromColor(wallpaperAccent).withLightness(.82).toColor(),
      blend,
    );
    final decoration = BoxDecoration(
      color: color.withValues(alpha: value(SaverWidgetField.backgroundOpacity, settings.saverWidgetOpacity(kind)) / 100),
      borderRadius: value(SaverWidgetField.shape, settings.saverWidgetShape(kind)).radius,
      border: kind != SaverWidgetKind.weather && value(SaverWidgetField.border, settings.saverWidgetBorder(kind))
          ? Border.all(color: Colors.white38) : null,
    );
    final contentOpacity = value(SaverWidgetField.contentOpacity, settings.saverWidgetTextOpacity(kind)).clamp(0, 100) / 100;
    final photoSeconds = value(SaverWidgetField.photoInterval, settings.saverPhotoWidgetSeconds);
    final Widget content = switch (kind) {
      SaverWidgetKind.weather => ScreensaverWeather(
        layout: layout,
        animate: value(SaverWidgetField.animation, settings.arcSaverWeatherAnimation),
        contentOpacity: contentOpacity,
        wallpaperBlend: blend,
        wallpaperAccent: saverAccent,
        decoration: explicitHeight == 0 ? decoration : const BoxDecoration(),
      ),
      SaverWidgetKind.clock => AlternativeLauncherView(
          compact: true,
          clockStyle: value(SaverWidgetField.clockStyle, settings.screensaverClockStyle),
          showDate: _dateMode(settings) == SaverDateMode.linked &&
              (preview?.kind != SaverWidgetKind.date || preview?.field == SaverWidgetField.dateMode),
      ),
      SaverWidgetKind.date => Center(
          child: ScreensaverDateText(
            format: switch (layout) {
              'Full date' => 'EEEE, MMMM d',
              'Short date' => 'EEE, MMM d',
              'Weekday' => 'EEEE',
              'ISO date' => 'yyyy-MM-dd',
              _ => settings.dateFormat,
            },
            fontSize: 40,
          ),
      ),
      SaverWidgetKind.photos => SizedBox(
        height: width * 9 / 16,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: _SaverSlideshow(
            key: ValueKey(photoSeconds),
            seconds: photoSeconds,
            fit: layout == 'Fit entire photo' ? BoxFit.contain : BoxFit.cover,
            tint: wallpaperAccent?.withValues(alpha: blend * .22),
          ),
        ),
      ),
      SaverWidgetKind.system => ScreensaverSystemMonitor(layout: layout),
    };
    final Widget contents = kind == SaverWidgetKind.weather ? content : Opacity(
      opacity: contentOpacity,
      child: textTint == null || blend == 0 ? content : Theme(
        data: theme.copyWith(textTheme: theme.textTheme.apply(
          bodyColor: textTint, displayColor: textTint,
        )),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: textTint),
          child: content,
        ),
      ),
    );
    final card = kind == SaverWidgetKind.weather || explicitHeight > 0 ? contents : DecoratedBox(
      decoration: decoration,
      child: Padding(padding: const EdgeInsets.all(12), child: contents),
    );
    return Align(
      key: ValueKey(kind),
      alignment: value(SaverWidgetField.position, settings.saverWidgetPosition(kind)).alignment,
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: DecoratedBox(
          decoration: explicitHeight > 0 ? decoration : const BoxDecoration(),
          child: SizedBox(
            width: explicitWidth > 0 ? explicitWidth.toDouble() : width * value(SaverWidgetField.size, settings.saverWidgetSize(kind)) / 100,
            height: explicitHeight > 0 ? explicitHeight.toDouble() : null,
            child: Padding(
              padding: EdgeInsets.all(explicitHeight > 0 && kind != SaverWidgetKind.weather ? 12 : 0),
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(width: width, child: card),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _background(BuildContext context, String mode, bool samplePalette) {
    if (mode == 'Black') return const SizedBox.expand();
    if (mode == SettingsService.videoFolderSaverBackground) {
      final options = context.select<SettingsService, VideoFolderOptions>(
        (settings) => settings.videoFolderOptions(true),
      );
      return _VideoFolderBackground(options: options);
    }
    if (mode == SettingsService.uhdPaperSaverBackground) {
      final interval = context.select<SettingsService, int>(
        (settings) => settings.uhdPaperOptions(screensaver: true).interval,
      );
      return _UhdPaperBackground(key: ValueKey(interval), minutes: interval);
    }
    if (mode == 'Slideshow') {
      final seconds = context.watch<SettingsService>().arcSaverSlideSeconds;
      return _SaverSlideshow(
        key: ValueKey(seconds),
        seconds: seconds,
        onPhoto: samplePalette ? _sampleWallpaper : null,
      );
    }
    if (mode == 'Wallpaper') {
      final wallpaper = context.watch<WallpaperService>();
      final uri = wallpaper.videoBackgroundUri;
      final video = wallpaper.wallpaperVideoFile;
      final image = wallpaper.wallpaper;
      if (uri != null)
        return WallpaperVideoBackground(key: ValueKey(uri), uri: uri);
      if (video != null)
        return WallpaperVideoBackground(
          key: ValueKey(wallpaper.wallpaperRevision),
          file: video,
        );
      if (image != null) return Image(image: image, fit: BoxFit.cover);
      return DecoratedBox(
        decoration: BoxDecoration(gradient: wallpaper.gradient.gradient),
      );
    }
    final video = mode == 'Video';
    return FutureBuilder<File>(
      future: video ? _videoFile : _photoFile,
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null || !file.existsSync()) return const SizedBox.expand();
        if (!video && samplePalette && mode == _backgroundMode) {
          _sampleWallpaper(FileImage(file));
        }
        return video
            ? WallpaperVideoBackground(file: file)
            : Image.file(
                file,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.expand(),
              );
      },
    );
  }
}

class _ArcScreensaverSession extends StatefulWidget {
  const _ArcScreensaverSession();

  @override
  State<_ArcScreensaverSession> createState() => _ArcScreensaverSessionState();
}

class _ArcScreensaverSessionState extends State<_ArcScreensaverSession> {
  static const _doubleBackInterval = Duration(milliseconds: 360);
  Timer? _exit;
  String? _previewBackground;
  bool _cycling = false;

  void _onBack() {
    if (_exit?.isActive == true) {
      _exit!.cancel();
      _exit = null;
      if (!_cycling) unawaited(_nextBackground());
      return;
    }
    _exit = Timer(_doubleBackInterval, () {
      if (mounted && ModalRoute.isCurrentOf(context) == true) Navigator.of(context).pop();
    });
  }

  Future<void> _nextBackground() async {
    _cycling = true;
    final settings = context.read<SettingsService>();
    final choices = SettingsService.saverBackgrounds;
    final index = choices.indexOf(_previewBackground ?? settings.arcSaverBackground);
    try {
      for (var step = 1; step < choices.length; step++) {
        final mode = choices[(index + step) % choices.length];
        if (await _available(settings, mode)) {
          if (mounted && ModalRoute.isCurrentOf(context) == true) {
            setState(() => _previewBackground = mode);
          }
          return;
        }
      }
    } finally {
      _cycling = false;
    }
  }

  Future<bool> _available(SettingsService settings, String mode) async {
    try {
      switch (mode) {
        case 'Photo or GIF':
        case 'Video':
          return (await ArcScreensaver._mediaFile(mode == 'Video')).exists();
        case 'Slideshow':
          for (final path in await screensaverPhotoPaths()) {
            if (await File(path).exists()) return true;
          }
          return false;
        case SettingsService.videoFolderSaverBackground:
          final options = settings.videoFolderOptions(true);
          if (options.folder.isEmpty) return false;
          final videos = await FLauncherChannel().listFolderVideos(options.folder);
          return videos.any((video) => options.category.isEmpty || video['category'] == options.category);
        default:
          return true;
      }
    } on PlatformException {
      return false;
    } on FileSystemException {
      return false;
    }
  }

  @override
  void dispose() {
    _exit?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _onBack();
    },
    child: ArcScreensaver(previewBackground: _previewBackground, onBack: _onBack),
  );
}

class _VideoFolderBackground extends StatefulWidget {
  const _VideoFolderBackground({required this.options});

  final VideoFolderOptions options;

  @override
  State<_VideoFolderBackground> createState() => _VideoFolderBackgroundState();
}

class _VideoFolderBackgroundState extends State<_VideoFolderBackground> {
  final _rotation = VideoFolderRotation();

  @override
  void initState() {
    super.initState();
    _rotation.configure(widget.options);
  }

  @override
  void didUpdateWidget(_VideoFolderBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _rotation.configure(widget.options);
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _rotation,
    builder: (context, child) {
      final uri = _rotation.current;
      return uri == null
          ? const SizedBox.expand()
          : WallpaperVideoBackground(key: ValueKey(uri), uri: uri);
    },
  );
}

class _UhdPaperBackground extends StatefulWidget {
  const _UhdPaperBackground({super.key, required this.minutes});
  final int minutes;

  @override
  State<_UhdPaperBackground> createState() => _UhdPaperBackgroundState();
}

class _UhdPaperBackgroundState extends State<_UhdPaperBackground> {
  late final Timer _rotation;

  @override
  void initState() {
    super.initState();
    final source = context.read<UhdPaperScreensaver>();
    // Start after the route has built, since prepare can notify other listeners.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(source.prepare());
    });
    _rotation = Timer.periodic(Duration(minutes: widget.minutes.clamp(1, 1440)),
        (_) => unawaited(source.next()));
  }

  @override
  void dispose() {
    _rotation.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = context.select<UhdPaperScreensaver, ImageProvider?>((source) => source.image);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [...previous, if (current != null) current],
      ),
      child: image == null
          ? const SizedBox.expand()
          : Image(
              key: ObjectKey(image),
              image: image,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.expand(),
            ),
    );
  }
}

class _SaverSlideshow extends StatefulWidget {
  const _SaverSlideshow({
    super.key,
    required this.seconds,
    this.fit = BoxFit.cover,
    this.onPhoto,
    this.tint,
  });

  final int seconds;
  final BoxFit fit;
  final ValueChanged<ImageProvider>? onPhoto;
  final Color? tint;

  @override
  State<_SaverSlideshow> createState() => _SaverSlideshowState();
}

class _SaverSlideshowState extends State<_SaverSlideshow> {
  late final Future<List<String>> _photos = screensaverPhotoPaths();
  Timer? _timer;
  int _frame = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(Duration(seconds: widget.seconds), (_) {
      setState(() => _frame++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<String>>(
    future: _photos,
    builder: (context, snapshot) {
      final files = snapshot.data;
      if (files == null || files.isEmpty) return const SizedBox.expand();
      final path = files[_frame % files.length];
      final image = FileImage(File(path));
      widget.onPhoto?.call(image);
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 600),
        child: SizedBox.expand(
          key: ValueKey(path),
          child: Image(
            image: image,
            fit: widget.fit,
            color: widget.tint,
            colorBlendMode: BlendMode.srcATop,
            errorBuilder: (_, _, _) => const SizedBox.expand(),
          ),
        ),
      );
    },
  );
}
