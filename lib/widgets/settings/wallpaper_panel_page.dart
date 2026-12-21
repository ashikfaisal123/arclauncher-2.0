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
import 'package:arclauncher/widgets/settings/local_wallpaper_rotation_controls.dart';
import 'package:arclauncher/widgets/settings/arc_display_page.dart';

import 'package:arclauncher/providers/settings_service.dart';
import 'package:arclauncher/providers/wallpaper_service.dart';
import 'package:arclauncher/widgets/settings/focusable_settings_tile.dart';
import 'package:arclauncher/widgets/settings/gradient_panel_page.dart';
import 'package:arclauncher/widgets/settings/wallpaper_hour_page.dart';
import 'package:arclauncher/widgets/settings/wallpaper_sources_page.dart';
import 'package:arclauncher/widgets/tv_media_picker.dart';
import 'package:arclauncher/widgets/home_widgets.dart';
import 'package:arclauncher/widgets/settings/settings_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:arclauncher/l10n/app_localizations.dart';

import 'package:arclauncher/widgets/rounded_switch_list_tile.dart';

class WallpaperPanelPage extends StatelessWidget {
  static const String routeName = "wallpaper_panel";

  const WallpaperPanelPage({super.key});

  @override
  Widget build(BuildContext context) {
    AppLocalizations localizations = AppLocalizations.of(context)!;

    return Column(
      children: [
        SettingsPageHeader(title: localizations.wallpaper),
        Expanded(
          child: ListView(
            children: [
              FocusableSettingsTile(
                autofocus: true,
                leading: const Icon(Icons.image_outlined),
                title: Text(localizations.picture),
                onPressed: () => _pickWallpaper(
                  context, (service, media) => service.importLiveWallpaper(media.uri, video: false), false,
                ),
              ),
              FocusableSettingsTile(
                showChevron: true,
                leading: const Icon(Icons.animation),
                title: const Text('Live wallpaper'),
                onPressed: () => Navigator.of(context).pushNamed(ArcDisplayPage.wallpaperRoute),
              ),
              FocusableSettingsTile(
                showChevron: true,
                leading: const Icon(Icons.gradient),
                title: Text(localizations.gradient),
                onPressed: () => Navigator.of(context).pushNamed(GradientPanelPage.routeName),
              ),
              FocusableSettingsTile(
                showChevron: true,
                leading: const Icon(Icons.burst_mode),
                title: Text(localizations.wallpaperDynamicSources),
                onPressed: () => Navigator.of(context).pushNamed(WallpaperSourcesPage.routeName),
              ),
              const SettingsSectionDivider(),
              const LocalWallpaperRotationControls(),
              Consumer<SettingsService>(
                builder: (_, settings, __) => Column(
                  children: [
                    _weatherAppearance(
                      context,
                      'Weather text and icon opacity',
                      HomeWidgetAppearance.content,
                      settings.homeWeatherOpacity,
                      settings.setHomeWeatherOpacity,
                    ),
                    _weatherAppearance(
                      context,
                      'Weather background opacity',
                      HomeWidgetAppearance.background,
                      settings.homeWeatherBackgroundOpacity,
                      settings.setHomeWeatherBackgroundOpacity,
                    ),
                    _weatherAppearance(
                      context,
                      'Weather wallpaper color blend',
                      HomeWidgetAppearance.blend,
                      settings.weatherWallpaperBlend(screensaver: false),
                      (value) => settings.setWeatherWallpaperBlend(value, screensaver: false),
                    ),
                  ],
                ),
              ),
              Consumer<SettingsService>(
                builder: (_, settings, __) => RoundedSwitchListTile(
                  title: const Text('Double-click to change wallpaper'),
                  secondary: const Icon(Icons.mouse_outlined),
                  value: settings.doubleClickWallpaper,
                  onChanged: settings.setDoubleClickWallpaper,
                ),
              ),
              Consumer<SettingsService>(
                builder: (_, settings, __) {
                  return RoundedSwitchListTile(
                    value: !settings.backgroundBlurDisabled,
                    onChanged: (value) => settings.setBackgroundBlurDisabled(!value),
                    title: Text(localizations.backgroundBlur),
                    secondary: const Icon(Icons.blur_on),
                  );
                },
              ),
              Consumer<SettingsService>(
                builder: (_, settings, __) {
                  return RoundedSwitchListTile(
                    title: Text(localizations.timeBasedWallpaper),
                    secondary: Icon(Icons.access_time),
                    value: settings.timeBasedWallpaperEnabled,
                    onChanged: (value) => settings.setTimeBasedWallpaperEnabled(value),
                  );
                },
              ),
              Consumer<SettingsService>(
                builder: (_, settings, __) {
                  if (settings.timeBasedWallpaperEnabled) {
                    return Column(
                      children: [
                        FocusableSettingsTile(
                          showChevron: true,
                          leading: Icon(Icons.wb_sunny),
                          title: Text(localizations.dayStartsAt),
                          onPressed: () => Navigator.of(context)
                              .pushNamed(WallpaperHourPage.routeName, arguments: WallpaperDayNight.day),
                        ),
                        FocusableSettingsTile(
                          showChevron: true,
                          leading: Icon(Icons.nights_stay),
                          title: Text(localizations.nightStartsAt),
                          onPressed: () => Navigator.of(context)
                              .pushNamed(WallpaperHourPage.routeName, arguments: WallpaperDayNight.night),
                        ),
                        FocusableSettingsTile(
                          leading: Icon(Icons.wb_sunny),
                          title: Text(localizations.pickDayWallpaper),
                          onPressed: () =>
                              _pickWallpaper(context, (s, media) => s.pickWallpaperDayFromUri(media.uri), false),
                        ),
                        FocusableSettingsTile(
                          leading: Icon(Icons.videocam_outlined),
                          title: Text(localizations.pickDayVideoWallpaper),
                          onPressed: () =>
                              _pickWallpaper(context, (s, media) => s.pickVideoWallpaperDay(File(media.path!)), true),
                        ),
                        FocusableSettingsTile(
                          leading: Icon(Icons.nights_stay),
                          title: Text(localizations.pickNightWallpaper),
                          onPressed: () =>
                              _pickWallpaper(context, (s, media) => s.pickWallpaperNightFromUri(media.uri), false),
                        ),
                        FocusableSettingsTile(
                          leading: Icon(Icons.videocam_outlined),
                          title: Text(localizations.pickNightVideoWallpaper),
                          onPressed: () =>
                              _pickWallpaper(context, (s, media) => s.pickVideoWallpaperNight(File(media.path!)), true),
                        ),
                      ],
                    );
                  } else {
                    return const SizedBox.shrink();
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _weatherAppearance(
    BuildContext context, String label, HomeWidgetAppearance appearance,
    int value, Future<void> Function(int) change,
  ) => FocusableSettingsTile(
    title: Text(label),
    subtitle: Text('$value%'),
    showChevron: true,
    onPressed: () => editHomeWidgetAppearance(context, 'weather', appearance, value, change),
  );

  Future<void> _pickWallpaper(
    BuildContext context,
    Future<void> Function(WallpaperService, TvMediaSelection) action,
    bool isVideo,
  ) async {
    try {
      final media = await TvMediaPicker.show(context, mode: isVideo ? TvMediaPickerMode.video : TvMediaPickerMode.image);
      if (media != null && context.mounted) {
        await action(context.read<WallpaperService>(), media);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the selected wallpaper.')),
        );
      }
    }
  }
}
