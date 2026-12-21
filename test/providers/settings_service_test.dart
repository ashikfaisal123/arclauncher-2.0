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

//import 'dart:html';

import 'package:arclauncher/models/home_icon_style.dart';
import 'package:arclauncher/models/screensaver_widget_style.dart';
import 'package:arclauncher/providers/settings_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

//import '../mocks.mocks.dart';

void main() async {
  SharedPreferencesStorePlatform.instance = InMemorySharedPreferencesStore.empty();
  final sharedPreferences = await SharedPreferences.getInstance();
  final settingsService = SettingsService(sharedPreferences);

  setUp(() async {
    await sharedPreferences.clear();
  });

  test('widget appearance is independent across widgets and screens', () async {
    await sharedPreferences.setInt('arc_widget_opacity_weather', 15);
    await settingsService.setHomeWidgetContentOpacity('clock', 50);
    await settingsService.setHomeWidgetBackgroundOpacity('clock', 25);
    await settingsService.setHomeWidgetWallpaperBlend('clock', 35);
    await settingsService.setHomeWidgetWallpaperBlend('installed:7', 55);
    await settingsService.setHomeWidgetWallpaperBlend('weather', 70);
    await settingsService.setSaverWidgetTextOpacity(SaverWidgetKind.clock, 65);
    await settingsService.setSaverWidgetWallpaperBlend(SaverWidgetKind.clock, 75);
    await sharedPreferences.reload();
    final restored = SettingsService(sharedPreferences);
    expect(restored.homeWidgetContentOpacity('clock'), 50);
    expect(restored.homeWidgetBackgroundOpacity('clock'), 25);
    expect(restored.homeWidgetWallpaperBlend('clock'), 35);
    expect(restored.homeWidgetWallpaperBlend('installed:7'), 55);
    expect(restored.homeWidgetWallpaperBlend('installed:8'), 0);
    expect(restored.homeWeatherBackgroundOpacity, 15);
    expect(restored.weatherWallpaperBlend(screensaver: false), 70);
    expect(restored.saverWidgetTextOpacity(SaverWidgetKind.clock), 65);
    expect(restored.saverWidgetWallpaperBlend(SaverWidgetKind.clock), 75);
    expect(restored.saverWidgetWallpaperBlend(SaverWidgetKind.weather), 85);
    restored.dispose();
  });

  test('Prism Glass controls preserve defaults and legacy glow', () async {
    expect(settingsService.homeGlassIconSize, 100);
    expect(settingsService.homeGlassBorderThickness, 1.0);
    expect(settingsService.homeGlassGlowIntensity, 50);

    await sharedPreferences.setBool('home_glass_glow', false);
    expect(settingsService.homeGlassGlowIntensity, 0);
    await settingsService.setHomeIconPack(HomeIconPack.glassTiles);
    await settingsService.setHomeIconSize(120);
    await settingsService.setHomeIconBorderThickness(2.5);
    await settingsService.setHomeIconGlowIntensity(75);

    await sharedPreferences.reload();
    final restored = SettingsService(sharedPreferences);
    expect(restored.homeGlassIconSize, 120);
    expect(restored.homeGlassBorderThickness, 2.5);
    expect(restored.homeGlassGlowIntensity, 75);
    restored.dispose();
  });

  test('Classic icon controls are saved separately from styled packs', () async {
    expect(settingsService.homeIconStyle.iconSize, 100);
    expect(settingsService.homeIconStyle.borderThickness, 0);
    expect(settingsService.homeIconStyle.glowIntensity, 0);

    await settingsService.setHomeIconSize(90);
    await settingsService.setHomeIconBorderThickness(2);
    await settingsService.setHomeIconGlowIntensity(75);

    await settingsService.setHomeIconPack(HomeIconPack.oled);
    expect(settingsService.homeIconStyle.iconSize, 100);
    expect(settingsService.homeIconStyle.borderThickness, 1);
    expect(settingsService.homeIconStyle.glowIntensity, 50);

    await settingsService.setHomeIconPack(HomeIconPack.classic);
    await sharedPreferences.reload();
    final restored = SettingsService(sharedPreferences);
    expect(restored.homeIconStyle.iconSize, 90);
    expect(restored.homeIconStyle.borderThickness, 2);
    expect(restored.homeIconStyle.glowIntensity, 75);
    restored.dispose();
  });

  test('Classic icon, border, and glow colors persist independently', () async {
    expect(settingsService.classicIconColors, (icon: null, border: null, glow: null));
    await settingsService.setClassicIconColor(ClassicIconColorTarget.icon, Colors.cyan);
    await settingsService.setClassicIconColor(ClassicIconColorTarget.border, Colors.green);
    await settingsService.setClassicIconColor(ClassicIconColorTarget.glow, Colors.purple);

    await sharedPreferences.reload();
    final restored = SettingsService(sharedPreferences);
    expect(restored.classicIconColors, (
      icon: const Color(0xFF00BCD4),
      border: const Color(0xFF4CAF50),
      glow: const Color(0xFF9C27B0),
    ));
    expect(restored.homeIconStyle.borderThickness, 1);
    expect(restored.homeIconStyle.glowIntensity, 50);

    await restored.setClassicIconColor(ClassicIconColorTarget.border, null);
    expect(restored.classicIconColors.border, isNull);
    expect(restored.classicIconColors.icon, const Color(0xFF00BCD4));
    expect(restored.classicIconColors.glow, const Color(0xFF9C27B0));
    restored.dispose();
  });

  test('screensaver weather layout and motion are saved independently', () async {
    expect(settingsService.arcSaverWeather, isFalse);
    expect(settingsService.arcSaverHourlyWeather, isFalse);
    expect(settingsService.arcSaverWeatherAnimation, isTrue);

    await settingsService.setArcSaverHourlyWeather(true);
    await settingsService.setArcSaverWeatherAnimation(false);
    await settingsService.setArcSaverWeather(true);
    await settingsService.setArcSaverWeather(false);
    await sharedPreferences.reload();
    final restored = SettingsService(sharedPreferences);
    expect(restored.arcSaverWeather, isFalse);
    expect(restored.arcSaverHourlyWeather, isTrue);
    expect(restored.arcSaverWeatherAnimation, isFalse);
    restored.dispose();
  });

  test("watchNextBigPictureMode default and update", () async {
    final sharedPreferences = await SharedPreferences.getInstance();
    final settingsService = SettingsService(sharedPreferences);

    expect(settingsService.watchNextBigPictureMode, isFalse);

    await settingsService.setWatchNextBigPictureMode(true);
    expect(settingsService.watchNextBigPictureMode, isTrue);

    await settingsService.setWatchNextBigPictureMode(false);
    expect(settingsService.watchNextBigPictureMode, isFalse);
  });

  test("watchNextMaxItems default and update", () async {
    final sharedPreferences = await SharedPreferences.getInstance();
    final settingsService = SettingsService(sharedPreferences);

    expect(settingsService.watchNextMaxItems, equals(0));

    await settingsService.setWatchNextMaxItems(10);
    expect(settingsService.watchNextMaxItems, equals(10));

    await settingsService.setWatchNextMaxItems(0);
    expect(settingsService.watchNextMaxItems, equals(0));
  });

  test("watchNextExcludedPackages default and toggle", () async {
    final sharedPreferences = await SharedPreferences.getInstance();
    final settingsService = SettingsService(sharedPreferences);

    expect(settingsService.watchNextExcludedPackages, isEmpty);
    expect(settingsService.isWatchNextPackageExcluded("com.plexapp.android"), isFalse);

    await settingsService.toggleWatchNextExcludedPackage("com.plexapp.android");
    expect(settingsService.watchNextExcludedPackages, ["com.plexapp.android"]);
    expect(settingsService.isWatchNextPackageExcluded("com.plexapp.android"), isTrue);

    await settingsService.toggleWatchNextExcludedPackage("com.netflix.ninja");
    expect(settingsService.watchNextExcludedPackages, ["com.plexapp.android", "com.netflix.ninja"]);

    await settingsService.toggleWatchNextExcludedPackage("com.plexapp.android");
    expect(settingsService.watchNextExcludedPackages, ["com.netflix.ninja"]);
    expect(settingsService.isWatchNextPackageExcluded("com.plexapp.android"), isFalse);
  });


  test("setUse24HourTimeFormat", () async {
    final sharedPreferences = await SharedPreferences.getInstance();
    final settingsService = SettingsService(sharedPreferences);
    final expected = "XYZ";

    await settingsService.setDateTimeFormat("", expected);

    expect(settingsService.timeFormat, expected);
  });

  test("setGradientUuid", () async {
    final sharedPreferences = await SharedPreferences.getInstance();
    final settingsService = SettingsService(sharedPreferences);

    await settingsService.setGradientUuid("4730aa2d-1a90-49a6-9942-ffe82f470e26");

    expect(sharedPreferences.getString("gradient_uuid"), "4730aa2d-1a90-49a6-9942-ffe82f470e26");
  });


  group("getGradientUuid", () {
    test("without uuid from shared preferences", () async {
      final sharedPreferences = await SharedPreferences.getInstance();
      await sharedPreferences.clear();
      final settingsService = SettingsService(sharedPreferences);

      final gradientUuid = settingsService.gradientUuid;

      expect(gradientUuid, null);
    });

    test("with uuid from shared preferences", () async {
      final sharedPreferences = await SharedPreferences.getInstance();
      await sharedPreferences.clear();
      sharedPreferences.setString("gradient_uuid", "4730aa2d-1a90-49a6-9942-ffe82f470e26");
      final settingsService = SettingsService(sharedPreferences);

      final gradientUuid = settingsService.gradientUuid;

      expect(gradientUuid, "4730aa2d-1a90-49a6-9942-ffe82f470e26");
    });
  });

  group("getDateFormat", ()  {
    test("with default", () async {
      expect(settingsService.dateFormat, SettingsService.defaultDateFormat);
    });

    test("with value set", () async {
      final expected = "XYZ";

      settingsService.setDateTimeFormat(expected, "");

      expect(settingsService.dateFormat, expected);
    });
  });

  group("unsplash slideshow", () {
    test("stays disabled without an access key", () async {
      await settingsService.setUnsplashSlideshowEnabled(true);

      expect(settingsService.unsplashSlideshowEnabled, isFalse);
    });

    test("runs once a key is set, and clearing the key disables it", () async {
      await settingsService.setUnsplashAccessKey("  abc  ");
      await settingsService.setUnsplashSlideshowEnabled(true);

      expect(settingsService.unsplashAccessKey, "abc");
      expect(settingsService.unsplashSlideshowEnabled, isTrue);

      await settingsService.setUnsplashAccessKey("");
      await settingsService.setUnsplashAccessKey("abc");

      expect(settingsService.unsplashSlideshowEnabled, isFalse);
    });

    test("has defaults for interval and sources", () {
      expect(settingsService.unsplashIntervalMinutes, 10);
      expect(settingsService.unsplashDaySources, ['nature', 'wallpapers', '3d-renders']);
      expect(settingsService.unsplashNightSources, ['milkyway']);
    });
  });

  group("hideStatusBarInGrid", () {
    test("defaults to false", () {
      expect(settingsService.hideStatusBarInGrid, isFalse);
    });

    test("persists value", () async {
      await settingsService.setHideStatusBarInGrid(true);
      expect(settingsService.hideStatusBarInGrid, isTrue);
      expect(sharedPreferences.getBool("hide_status_bar_in_grid"), isTrue);

      await settingsService.setHideStatusBarInGrid(false);
      expect(settingsService.hideStatusBarInGrid, isFalse);
      expect(sharedPreferences.getBool("hide_status_bar_in_grid"), isFalse);
    });
  });

  group("watchNextHideProgramsWithoutImages", () {
    test("defaults to false", () {
      expect(settingsService.watchNextHideProgramsWithoutImages, isFalse);
    });

    test("persists value", () async {
      await settingsService.setWatchNextHideProgramsWithoutImages(true);
      expect(settingsService.watchNextHideProgramsWithoutImages, isTrue);
      expect(sharedPreferences.getBool("watch_next_hide_programs_without_images"), isTrue);

      await settingsService.setWatchNextHideProgramsWithoutImages(false);
      expect(settingsService.watchNextHideProgramsWithoutImages, isFalse);
      expect(sharedPreferences.getBool("watch_next_hide_programs_without_images"), isFalse);
    });
  });

  group("timeBasedWallpaperHours", () {
    test("default to 06:00 and 18:00", () {
      expect(settingsService.timeBasedDayStartHour, 6);
      expect(settingsService.timeBasedNightStartHour, 18);
    });

    test("persist values", () async {
      await settingsService.setTimeBasedDayStartHour(8);
      await settingsService.setTimeBasedNightStartHour(20);
      expect(settingsService.timeBasedDayStartHour, 8);
      expect(settingsService.timeBasedNightStartHour, 20);
      expect(sharedPreferences.getInt("time_based_day_start_hour"), 8);
      expect(sharedPreferences.getInt("time_based_night_start_hour"), 20);
    });
  });
  group("dock shadow", () {
    test("is enabled by default", () {
      expect(settingsService.dockShadowEnabled, isTrue);
    });

    test("persists the choice", () async {
      await settingsService.setDockShadowEnabled(false);
      expect(settingsService.dockShadowEnabled, isFalse);

      await settingsService.setDockShadowEnabled(true);
      expect(settingsService.dockShadowEnabled, isTrue);
    });
  });

  group("heroBackdropScale", () {
    test("defaults to 0.5 (balanced)", () {
      expect(settingsService.heroBackdropScale, 0.5);
    });

    test("persists all choices", () async {
      await settingsService.setHeroBackdropScale(1.0);
      expect(settingsService.heroBackdropScale, 1.0);
      expect(sharedPreferences.getDouble("hero_backdrop_scale"), 1.0);

      await settingsService.setHeroBackdropScale(0.25);
      expect(settingsService.heroBackdropScale, 0.25);
    });
  });

  group("wallpaper source selector", () {
    test("enabling a source disables the others", () async {
      await settingsService.setRedditWallpaperEnabled(true);
      await settingsService.setOpenverseSlideshowEnabled(true);

      expect(settingsService.openverseSlideshowEnabled, isTrue);
      expect(settingsService.redditWallpaperEnabled, isFalse);

      await settingsService.setWallpaperProviderUuid("plugin-uuid");
      expect(settingsService.wallpaperProviderUuid, "plugin-uuid");
      expect(settingsService.openverseSlideshowEnabled, isFalse);
      expect(settingsService.unsplashSlideshowEnabled, isFalse);

      await settingsService.setUnsplashAccessKey("key");
      await settingsService.setUnsplashSlideshowEnabled(true);
      expect(settingsService.unsplashSlideshowEnabled, isTrue);
      expect(settingsService.wallpaperProviderUuid, isNull);
      expect(settingsService.openverseSlideshowEnabled, isFalse);
    });

    test("disabling a source does not enable any other", () async {
      await settingsService.setOpenverseSlideshowEnabled(true);
      await settingsService.setOpenverseSlideshowEnabled(false);

      expect(settingsService.openverseSlideshowEnabled, isFalse);
      expect(settingsService.redditWallpaperEnabled, isFalse);
      expect(settingsService.unsplashSlideshowEnabled, isFalse);
    });
  });
}
