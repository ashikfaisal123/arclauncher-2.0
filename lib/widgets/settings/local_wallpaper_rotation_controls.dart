import 'package:arclauncher/providers/settings_service.dart';
import 'package:arclauncher/providers/wallpaper_service.dart';
import 'package:arclauncher/widgets/settings/focusable_settings_tile.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class LocalWallpaperRotationControls extends StatefulWidget {
  const LocalWallpaperRotationControls({super.key});

  @override
  State<LocalWallpaperRotationControls> createState() =>
      _LocalWallpaperRotationControlsState();
}

class _LocalWallpaperRotationControlsState
    extends State<LocalWallpaperRotationControls> {
  static const modes = {
    'shuffle': 'Shuffle',
    'ordered': 'In order',
    'off': 'Off',
  };
  static const intervals = {
    10: '10 seconds (test)',
    300: '5 minutes',
    900: '15 minutes',
    1800: '30 minutes',
    3600: '1 hour',
    7200: '2 hours',
    14400: '4 hours',
    43200: '12 hours',
    86400: '1 day',
  };
  bool _saving = false;
  String? _message;

  Future<T?> _choose<T>(String title, Map<T, String> labels, T selected) =>
      showDialog<T>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(title),
          children: [
            for (final entry in labels.entries)
              FocusableSettingsTile(
                autofocus: entry.key == selected,
                leading: Icon(
                  entry.key == selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                frameLeading: false,
                title: Text(entry.value),
                onPressed: () => Navigator.of(context).pop(entry.key),
              ),
          ],
        ),
      );

  Future<void> _apply(
    WallpaperService wallpaper, {
    String? mode,
    int? seconds,
    bool next = false,
  }) async {
    final settings = context.read<SettingsService>();
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      if (next || (mode != null && mode != 'off')) {
        await settings.setTimeBasedWallpaperEnabled(false);
        await settings.setOpenverseSlideshowEnabled(false);
        await settings.setUhdPaperEnabled(false);
        await settings.setUnsplashSlideshowEnabled(false);
        await settings.setRedditWallpaperEnabled(false);
        await settings.setWallpaperProviderUuid(null);
        await wallpaper.cleanVideoWallpaperFiles();
      }
      if (next) {
        final updated = await wallpaper.nextLocalWallpaper();
        if (mounted)
          setState(
            () => _message = updated
                ? 'Wallpaper changed'
                : 'No other readable wallpapers',
          );
      } else {
        await wallpaper.setLocalRotation(
          mode: mode ?? wallpaper.localRotationMode,
          seconds: seconds ?? wallpaper.localRotationSeconds,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallpaper = context.watch<WallpaperService>();
    final ready = !_saving && wallpaper.localRotationReady;
    final mode = wallpaper.localRotationMode,
        seconds = wallpaper.localRotationSeconds;
    return Column(
      children: [
        FocusableSettingsTile(
          leading: const Icon(Icons.shuffle),
          title: const Text('Rotation mode'),
          subtitle: Text(modes[mode] ?? mode),
          showChevron: true,
          onPressed: !ready
              ? null
              : () async {
                  final selection = await _choose('Rotation mode', modes, mode);
                  if (selection != null && mounted)
                    await _apply(wallpaper, mode: selection);
                },
        ),
        FocusableSettingsTile(
          leading: const Icon(Icons.timer_outlined),
          title: const Text('Rotation interval'),
          subtitle: Text(intervals[seconds] ?? '$seconds seconds'),
          showChevron: true,
          onPressed: !ready
              ? null
              : () async {
                  final selection = await _choose(
                    'Rotation interval',
                    intervals,
                    seconds,
                  );
                  if (selection != null && mounted)
                    await _apply(wallpaper, seconds: selection);
                },
        ),
        FocusableSettingsTile(
          leading: const Icon(Icons.skip_next_outlined),
          title: const Text('Next wallpaper'),
          subtitle: Text(_message ?? 'Pictures / Arc-TV-Dark'),
          onPressed: !ready ? null : () => _apply(wallpaper, next: true),
        ),
      ],
    );
  }
}
