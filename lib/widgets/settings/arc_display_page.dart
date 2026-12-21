import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../flauncher_channel.dart';
import '../../models/home_icon_style.dart';
import '../../models/screensaver_widget_style.dart';
import '../../providers/settings_service.dart';
import '../../providers/wallpaper_service.dart';
import '../arc_screensaver.dart';
import '../classic_home_icon.dart';
import '../home_styled_icon.dart';
import '../home_widgets.dart';

import 'accent_color_page.dart';
import 'focusable_settings_tile.dart';
import 'uhd_paper_panel_page.dart';
import 'settings_theme.dart';
import 'widget_dimension_dialog.dart';

class ArcDisplayPage extends StatelessWidget {
  static const iconsRoute = 'arc_home_icons';
  static const wallpaperRoute = 'arc_live_wallpaper';
  static const saverRoute = 'arc_screensaver';
  static const saverWidgetsRoute = 'arc_screensaver_widgets';
  final String section;

  const ArcDisplayPage(this.section, {super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final kind = SaverWidgetKind.values.where((kind) => _widgetRoute(kind) == section).firstOrNull;
    final (title, tiles) = switch (section) {
      iconsRoute => (
        'Home icons',
        <Widget>[
          _choice(
            'Icon pack',
            settings.homeIconPack,
            HomeIconPack.values,
            settings.setHomeIconPack,
            label: (value) => value.label,
            autofocus: true,
          ),
          _choice(
            'Launcher theme',
            settings.useXenonTheme,
            [false, true],
            settings.setUseXenonTheme,
            label: (value) => value ? 'Xenon Neon' : 'Arc',
          ),
          _choice(
            'Icon size',
            settings.homeIconStyle.iconSize,
            [70, 80, 90, 100, 110, 120, 130],
            settings.setHomeIconSize,
            label: (value) => '$value%',
            adjustable: true,
          ),
          if (settings.homeIconPack != HomeIconPack.original) _choice(
            'Border thickness',
            settings.homeIconStyle.borderThickness,
            [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0],
            settings.setHomeIconBorderThickness,
            label: (value) => value == 0 ? 'Off' : '$value dp',
            adjustable: true,
          ),
          if (settings.homeIconPack != HomeIconPack.original) _choice(
            'Glow intensity',
            settings.homeIconStyle.glowIntensity,
            [0, 25, 50, 75, 100],
            settings.setHomeIconGlowIntensity,
            label: (value) => value == 0 ? 'Off' : '$value%',
            adjustable: true,
          ),
          if (settings.homeIconPack == HomeIconPack.classic)
            for (final target in ClassicIconColorTarget.values)
              _classicColorTile(context, settings, target),
          if (settings.homeIconPack.isStyled) ...[
            _choice(
              'Color palette',
              settings.homeIconPalette,
              HomeIconPalette.values,
              settings.setHomeIconPalette,
              label: (value) => value.label,
            ),
            if (settings.homeIconPack.isGlass)
              _choice(
                'Glass opacity',
                settings.homeGlassDensity,
                [15, 30, 45, 60, 75],
                settings.setHomeGlassDensity,
                label: (value) => '$value%',
              ),
          ],
          _choice(
            'Icon opacity',
            settings.homeIconOpacity,
            [100, 90, 80, 70, 60, 50, 40, 30, 20, 10, 0],
            settings.setHomeIconOpacity,
            label: (value) => '$value%',
          ),
          if (settings.homeIconPack == HomeIconPack.classic)
            _toggle(
              'Dark wallpaper tint',
              settings.homeIconTint,
              settings.setHomeIconTint,
            ),
        ],
      ),
      wallpaperRoute => (
        'Live wallpaper',
        <Widget>[
          FocusableSettingsTile(
            autofocus: true,
            title: const Text('Choose GIF or animated WebP'),
            onPressed: () => _chooseWallpaper(context, video: false),
          ),
          FocusableSettingsTile(
            title: const Text('Choose looping video'),
            subtitle: const Text('Plays muted'),
            onPressed: () => _chooseWallpaper(context, video: true),
          ),
          if (context.watch<WallpaperService>().hasVideoBackground || settings.homeVideoFolderEnabled)
            FocusableSettingsTile(
              title: const Text('Return to regular wallpaper'),
              onPressed: () => context.read<WallpaperService>().stopHomeLiveWallpaper(),
            ),
          ..._videoFolderTiles(context, settings, saver: false),
        ],
      ),
      saverWidgetsRoute => (
        'Screensaver widgets',
        <Widget>[
          for (final kind in SaverWidgetKind.values)
            FocusableSettingsTile(
              title: Text(kind.label),
              subtitle: Text(kind == SaverWidgetKind.date
                  ? settings.saverDateMode.label : settings.saverWidgetEnabled(kind) ? 'On' : 'Off'),
              showChevron: true,
              onPressed: () => Navigator.of(context).pushNamed(_widgetRoute(kind)),
            ),
        ],
      ),
      _ when kind != null => (kind.label, _saverWidgetTiles(context, settings, kind)),
      _ => (
        'Screensaver',
        <Widget>[
          FocusableSettingsTile(
            autofocus: true,
            title: const Text('Preview screensaver'),
            onPressed: () => ArcScreensaver.show(context),
          ),
          _choice(
            'Start after inactivity',
            settings.arcSaverDelay,
            [0, 1, 3, 5, 10, 15, 30, 60],
            settings.setArcSaverDelay,
            label: (value) => value == 0 ? 'Off' : '$value min on Arc Home',
          ),
          _choice(
            'Background',
            settings.arcSaverBackground,
            SettingsService.saverBackgrounds,
            settings.setArcSaverBackground,
          ),
          if (settings.arcSaverBackground == SettingsService.videoFolderSaverBackground)
            ..._videoFolderTiles(context, settings, saver: true),
          if (settings.arcSaverBackground == SettingsService.uhdPaperSaverBackground)
            FocusableSettingsTile(
              title: const Text('UHD Paper settings'),
              showChevron: true,
              onPressed: () => Navigator.of(context).pushNamed(UhdPaperPanelPage.saverRouteName),
            ),
          FocusableSettingsTile(
            title: const Text('Choose photo or animation'),
            onPressed: () => ArcScreensaver.selectMedia(context, video: false),
          ),
          FocusableSettingsTile(
            title: const Text('Choose looping video'),
            onPressed: () => ArcScreensaver.selectMedia(context, video: true),
          ),
          FocusableSettingsTile(
            title: const Text('Manage slideshow photos'),
            onPressed: () => manageScreensaverPhotos(context),
          ),
          _choice(
            'Slideshow interval',
            settings.arcSaverSlideSeconds,
            [5, 10, 15, 30, 60],
            settings.setArcSaverSlideSeconds,
            label: (value) => '$value seconds',
          ),
          _choice(
            'Background dimming',
            settings.arcSaverDim,
            [0, 25, 45, 65, 85],
            settings.setArcSaverDim,
            label: (value) => '$value%',
          ),
          FocusableSettingsTile(
            title: const Text('Widgets'),
            showChevron: true,
            onPressed: () => Navigator.of(context).pushNamed(saverWidgetsRoute),
          ),
          FocusableSettingsTile(
            title: const Text('Android screensaver settings'),
            showChevron: true,
            onPressed: () => const MethodChannel('me.efesser.flauncher/method')
                .invokeMethod<bool>('openScreensaverSettings'),
          ),
        ],
      ),
    };
    return Column(
      children: [
        SettingsPageHeader(title: title),
        if (section == iconsRoute) _iconPreview(context, settings),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: tiles,
          ),
        ),
      ],
    );
  }

  static String _widgetRoute(SaverWidgetKind kind) => '${saverWidgetsRoute}_${kind.name}';

  static bool isSaverWidgetRoute(String? route) =>
      SaverWidgetKind.values.any((kind) => _widgetRoute(kind) == route);

  List<Widget> _saverWidgetTiles(
    BuildContext context, SettingsService settings, SaverWidgetKind kind
  ) {
    final layouts = switch (kind) {
      SaverWidgetKind.weather => ['Current conditions', 'Hourly forecast', 'Five-day forecast'],
      SaverWidgetKind.photos => ['Crop to fill', 'Fit entire photo'],
      SaverWidgetKind.system => ['Overview', 'Memory and storage', 'Network'],
      SaverWidgetKind.clock => const <String>[],
      SaverWidgetKind.date => ['System format', 'Full date', 'Short date', 'Weekday', 'ISO date'],
    };
    final isClockOrDate = kind == SaverWidgetKind.clock || kind == SaverWidgetKind.date;
    final width = settings.saverWidgetWidth(kind);
    final height = settings.saverWidgetHeight(kind);
    final position = settings.saverWidgetPosition(kind).alignment;
    final alignment = position.y < 0 ? Alignment.bottomCenter : Alignment.topCenter;
    Widget preview(SaverWidgetField field, Object value) => ArcScreensaver(
      widgetPreview: (kind: kind, field: field, value: value),
    );

    Widget choice<T extends Object>(
      String title, SaverWidgetField field, T current, List<T> choices,
      Future<void> Function(T) save, String Function(T) label,
    ) => FocusableSettingsTile(
      title: Text(title),
      subtitle: Text(label(current)),
      showChevron: true,
      onPressed: () async {
        final value = await editWidgetChoice(
          context, title: title, current: current, choices: choices, label: label,
          alignment: alignment, preview: (_, value) => preview(field, value),
        );
        if (value != null && value != current && context.mounted) await save(value);
      },
    );

    final percentageSteps = [for (var value = 0; value <= 100; value += 5) value];
    String percent(int value) => '$value%';
    String text(String value) => value;
    String toggle(bool value) => value ? 'On' : 'Off';
    Future<void> setDimension({required bool horizontal}) async {
      final value = await editWidgetDimension(
        context,
        title: horizontal ? 'Width (length)' : 'Height',
        unit: ' dp',
        current: horizontal ? width : height,
        suggested: horizontal ? (kind == SaverWidgetKind.clock ? 550 : 360) : (kind == SaverWidgetKind.date ? 80 : 160),
        minimum: horizontal ? 160 : (kind == SaverWidgetKind.date ? 36 : 72),
        maximum: horizontal ? 1200 : 650,
        automaticLabel: 'Use automatic size',
        alignment: alignment,
        preview: (_, value) => preview(
          horizontal ? SaverWidgetField.width : SaverWidgetField.height, value,
        ),
      );
      if (value == null || !context.mounted) return;
      if (horizontal) {
        await settings.setSaverWidgetWidth(kind, value);
      } else {
        await settings.setSaverWidgetHeight(kind, value);
      }
    }
    return [
      if (kind == SaverWidgetKind.date)
        choice('Date display', SaverWidgetField.dateMode, settings.saverDateMode,
            SaverDateMode.values, settings.setSaverDateMode, (value) => value.label)
      else
        choice('Show ${kind.label.toLowerCase()}', SaverWidgetField.enabled,
            settings.saverWidgetEnabled(kind), [false, true],
            (value) => settings.setSaverWidgetEnabled(kind, value), toggle),
      if (layouts.isNotEmpty)
        choice('Layout', SaverWidgetField.layout, settings.saverWidgetLayout(kind), layouts,
            (value) => settings.setSaverWidgetLayout(kind, value), text),
      choice('Size', SaverWidgetField.size, settings.saverWidgetSize(kind),
          [60, 75, 90, 100, 115, 130, 150, 175],
          (value) => settings.setSaverWidgetSize(kind, value), percent),
      FocusableSettingsTile(
        title: const Text('Width (length)'),
        subtitle: Text(width == 0 ? 'Automatic' : '$width dp'),
        showChevron: true,
        onPressed: () => setDimension(horizontal: true),
      ),
      FocusableSettingsTile(
        title: const Text('Height'),
        subtitle: Text(height == 0 ? 'Automatic' : '$height dp'),
        showChevron: true,
        onPressed: () => setDimension(horizontal: false),
      ),
      choice('Position', SaverWidgetField.position, settings.saverWidgetPosition(kind),
          SaverWidgetPosition.values, (value) => settings.setSaverWidgetPosition(kind, value),
          (value) => value.label),
      if (isClockOrDate)
        choice('Shape', SaverWidgetField.shape, settings.saverWidgetShape(kind),
            SaverWidgetShape.values, (value) => settings.setSaverWidgetShape(kind, value),
            (value) => value.label),
      choice('Background color', SaverWidgetField.color, settings.saverWidgetColor(kind),
          SaverWidgetColor.values, (value) => settings.setSaverWidgetColor(kind, value),
          (value) => value.label),
      choice('Background opacity', SaverWidgetField.backgroundOpacity,
          settings.saverWidgetOpacity(kind), percentageSteps,
          (value) => settings.setSaverWidgetOpacity(kind, value), percent),
      choice(kind == SaverWidgetKind.weather ? 'Text and icon opacity' : 'Content opacity',
          SaverWidgetField.contentOpacity, settings.saverWidgetTextOpacity(kind), percentageSteps,
          (value) => settings.setSaverWidgetTextOpacity(kind, value), percent),
      choice('Wallpaper color blend', SaverWidgetField.wallpaperBlend,
          settings.saverWidgetWallpaperBlend(kind), percentageSteps,
          (value) => settings.setSaverWidgetWallpaperBlend(kind, value), percent),
      if (kind != SaverWidgetKind.weather)
        choice('Show border', SaverWidgetField.border, settings.saverWidgetBorder(kind),
            [false, true], (value) => settings.setSaverWidgetBorder(kind, value), toggle),
      if (kind == SaverWidgetKind.weather) ...[
        choice('Animate weather icons', SaverWidgetField.animation, settings.arcSaverWeatherAnimation,
            [false, true], settings.setArcSaverWeatherAnimation, toggle),
        FocusableSettingsTile(
          title: const Text('Weather location'),
          showChevron: true,
          onPressed: () => chooseScreensaverWeatherLocation(context),
        ),
      ],
      if (kind == SaverWidgetKind.clock)
        choice('Clock style', SaverWidgetField.clockStyle, settings.screensaverClockStyle,
            ['minimal', 'bold', 'retro', 'elegant', 'neon', 'pixel', 'digital'],
            settings.setScreensaverClockStyle,
            (value) => '${value[0].toUpperCase()}${value.substring(1)}'),
      if (kind == SaverWidgetKind.photos) ...[
        FocusableSettingsTile(
          title: const Text('Manage slideshow photos'),
          onPressed: () => manageScreensaverPhotos(context),
        ),
        choice('Photo interval', SaverWidgetField.photoInterval, settings.saverPhotoWidgetSeconds,
            [5, 10, 15, 30, 60, 120], settings.setSaverPhotoWidgetSeconds, (value) => '$value seconds'),
      ],
      FocusableSettingsTile(
        title: const Text('Preview screensaver'),
        onPressed: () => ArcScreensaver.show(context),
      ),
    ];
  }

  Widget _iconPreview(BuildContext context, SettingsService settings) {
    final wallpaper = context.select<WallpaperService, Color?>(
      (service) => service.widgetAccent,
    );
    final classicColors = settings.classicIconColors;
    const samples = [
      ('TV', '4', Icons.live_tv_outlined),
      ('Movies', '1', Icons.play_circle_outline_rounded),
      ('Music', '2', Icons.headphones_outlined),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          gradient: LinearGradient(
            begin: Alignment.bottomLeft,
            end: Alignment.topRight,
            colors: [Color(0xFF39233D), Color(0xFF1C2247), Color(0xFF172947)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Opacity(
            opacity: settings.homeIconOpacity / 100,
            child: Row(
              children: [
                for (final (label, seed, icon) in samples)
                  Expanded(
                    child: SizedBox(
                      height: 78,
                      child: settings.homeIconPack == HomeIconPack.original
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(icon, size: 32, color: const Color(0xFF8ECEFC)),
                                Text(label),
                              ],
                            )
                          : settings.homeIconPack.isStyled
                          ? HomeStyledIcon(
                              pack: settings.homeIconPack,
                              palette: settings.homeIconPalette,
                              style: settings.homeIconStyle,
                              wallpaperAccent: wallpaper,
                              colorSeed: seed,
                              label: label,
                              symbol: FittedBox(
                                fit: BoxFit.contain,
                                child: Icon(icon, color: Colors.white),
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.all(4),
                              child: ClassicHomeIcon(
                                style: settings.homeIconStyle,
                                wallpaperAccent: wallpaper,
                                tintEnabled: settings.homeIconTint,
                                borderColor: classicColors.border,
                                glowColor: classicColors.glow,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: ColoredBox(
                                    color: const Color(0xFF1D2834),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          icon,
                                          color:
                                              classicColors.icon ??
                                              Colors.white,
                                          size: 30,
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          label,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: const Color(0xFFD9DFE6),
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static final _classicColorOptions = <(String, Color?)>[
    ('Default', null),
    for (final (hex, name) in AccentColorPage.colorPresets)
      (name, Color(int.parse('FF$hex', radix: 16))),
  ];

  Widget _classicColorTile(
    BuildContext context,
    SettingsService settings,
    ClassicIconColorTarget target,
  ) {
    final color = settings.classicIconColor(target);
    final name = _classicColorOptions
        .firstWhere(
          (option) => option.$2 == color,
          orElse: () => ('Custom', color),
        )
        .$1;
    return FocusableSettingsTile(
      title: Text(target.label),
      subtitle: Text(name),
      leading: _classicColorSwatch(color),
      showChevron: true,
      onPressed: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) {
            final settings = context.watch<SettingsService>();
            final selected = settings.classicIconColor(target);
            return Column(
              children: [
                SettingsPageHeader(title: target.label),
                _iconPreview(context, settings),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      for (final (name, color) in _classicColorOptions)
                        FocusableSettingsTile(
                          autofocus: color == null,
                          title: Text(name),
                          leading: _classicColorSwatch(color),
                          trailing: color == selected
                              ? const Icon(Icons.check_rounded, size: 19)
                              : null,
                          onPressed: () =>
                              settings.setClassicIconColor(target, color),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _classicColorSwatch(Color? color) => Container(
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white30),
    ),
    child: color == null
        ? const Icon(Icons.auto_awesome, size: 13, color: Colors.white70)
        : null,
  );

  Widget _choice<T>(
    String title,
    T value,
    List<T> choices,
    ValueChanged<T> change, {
    String Function(T)? label,
    bool autofocus = false,
    bool adjustable = false,
  }) {
    final index = choices.indexOf(value);
    final tile = FocusableSettingsTile(
      autofocus: autofocus,
      title: Text(title),
      subtitle: Text(label?.call(value) ?? value.toString()),
      trailing: adjustable
          ? const Icon(Icons.swap_horiz_rounded, size: 18)
          : null,
      onPressed: () => change(choices[(index + 1) % choices.length]),
    );
    if (!adjustable) return tile;

    void adjust(int step) {
      final target = (index + step).clamp(0, choices.length - 1);
      if (target != index) change(choices[target]);
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => adjust(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => adjust(1),
      },
      child: tile,
    );
  }

  FocusableSettingsTile _toggle(
    String title,
    bool value,
    ValueChanged<bool> change,
  ) => FocusableSettingsTile(
    title: Text(title),
    trailing: Icon(value ? Icons.toggle_on : Icons.toggle_off),
    onPressed: () => change(!value),
  );

  Future<void> _chooseWallpaper(
    BuildContext context, {
    required bool video,
  }) async {
    final wallpaper = context.read<WallpaperService>();
    try {
      final uri = await FLauncherChannel().pickWallpaperFile(video ? 'video/*' : 'image/*');
      if (uri == null || !context.mounted) return;
      await wallpaper.importLiveWallpaper(uri, video: video);
    } on PlatformException catch (error) {
      if (context.mounted && error.code != 'picker_busy') {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error.message ?? 'Arc could not open that wallpaper.'),
        ));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Arc could not open that wallpaper.')),
        );
      }
    }
  }

  List<Widget> _videoFolderTiles(
    BuildContext context, SettingsService settings, {required bool saver}
  ) {
    final options = settings.videoFolderOptions(saver);
    return [
      FocusableSettingsTile(
        title: const Text('Choose MotionBGs video folder'),
        subtitle: const Text('Put videos in subfolders to create categories'),
        showChevron: true,
        onPressed: () => _chooseVideoFolder(context, settings, saver),
      ),
      if (options.folder.isNotEmpty) ...[
        if (!saver)
          _toggle('Use MotionBGs folder on Home', settings.homeVideoFolderEnabled,
              settings.setHomeVideoFolderEnabled),
        FocusableSettingsTile(
          title: const Text('Video category'),
          subtitle: Text(options.category.isEmpty ? 'All categories' : options.category),
          showChevron: true,
          onPressed: () => _chooseVideoCategory(context, settings, saver),
        ),
        _toggle('Shuffle videos', options.shuffle,
            (value) => settings.setVideoFolderOptions(saver, shuffle: value)),
        _choice(
          'Video rotation interval',
          options.seconds,
          [0, 10, 30, 60, 300, 900, 1800, 3600, 7200, 21600, 86400],
          (value) => settings.setVideoFolderOptions(saver, seconds: value),
          label: (value) => switch (value) {
            0 => 'Off · loop current video',
            < 60 => '$value seconds',
            < 3600 => '${value ~/ 60} min',
            _ => '${value ~/ 3600} hr',
          },
          adjustable: true,
        ),
        if (!saver && settings.homeVideoFolderEnabled)
          FocusableSettingsTile(
            title: const Text('Next video'),
            onPressed: () => context.read<WallpaperService>().advanceHomeWallpaper(),
          ),
      ],
    ];
  }

  Future<void> _chooseVideoFolder(
    BuildContext context, SettingsService settings, bool saver
  ) async {
    try {
      final channel = FLauncherChannel();
      final folder = await channel.pickVideoFolder();
      if (folder == null || !context.mounted) return;
      final videos = await channel.listFolderVideos(folder);
      if (!context.mounted) return;
      if (videos.isEmpty) {
        _videoFolderMessage(context, 'No videos found in that folder.');
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Wallpaper folder'),
          content: Text('${videos.length} ${videos.length == 1 ? 'video' : 'videos'} found'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Select this folder'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
      await settings.setVideoFolderOptions(saver, folder: folder, category: '');
      if (!saver) await settings.setHomeVideoFolderEnabled(true);
    } on PlatformException catch (error) {
      if (context.mounted) _videoFolderMessage(context, error.message ?? 'Could not open the video folder.');
    }
  }

  Future<void> _chooseVideoCategory(
    BuildContext context, SettingsService settings, bool saver
  ) async {
    try {
      final options = settings.videoFolderOptions(saver);
      final entries = await FLauncherChannel().listFolderVideos(options.folder);
      final categories = {
        for (final video in entries)
          if (video['category'] case final String category when category.isNotEmpty) category,
      }.toList()..sort();
      if (!context.mounted) return;
      final selected = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Video category'),
          children: [
            for (final category in ['', ...categories])
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, category),
                child: Text(category.isEmpty ? 'All categories' : category),
              ),
          ],
        ),
      );
      if (selected != null) await settings.setVideoFolderOptions(saver, category: selected);
    } on PlatformException catch (error) {
      if (context.mounted) _videoFolderMessage(context, error.message ?? 'Could not read categories.');
    }
  }

  void _videoFolderMessage(BuildContext context, String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
