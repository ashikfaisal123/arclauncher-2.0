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

import 'dart:async';

import 'package:arclauncher/providers/reddit_slideshow.dart';
import 'package:arclauncher/providers/unsplash_slideshow.dart';
import 'package:arclauncher/widgets/settings/back_button_actions.dart';
import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/home_icon_style.dart';
import '../models/screensaver_widget_style.dart';
import '../models/status_bar_layout.dart';

const _appHighlightAnimationEnabledKey = "app_highlight_animation_enabled";
const _appKeyClickEnabledKey = "app_key_click_enabled";
const _autoHideAppBar = "auto_hide_app_bar";
const _hideStatusBarInGrid = "hide_status_bar_in_grid";
const _gradientUuidKey = "gradient_uuid";
const _backButtonAction = "back_button_action";
const _dateFormat = "date_format";
const _showCategoryTitles = "show_category_titles";
const _showAppNamesBelowIcons = "show_app_names_below_icons";
const _showDateInStatusBar = "show_date_in_status_bar";
const _showTimeInStatusBar = "show_time_in_status_bar";
const _timeFormat = "time_format";
const _wifiUsagePeriod = "wifi_usage_period";
const _showWifiWidgetInStatusBar = "show_wifi_widget_in_status_bar";
const String _showNetworkIndicatorInStatusBar = "show_network_indicator_in_status_bar";
const String _accentColor = "accent_color";
const String _screensaverClockStyle = "screensaver_clock_style";
const String _dockBackdropFilterDisabled = "dock_backdrop_filter_disabled";
const String _backgroundBlurDisabled = "background_blur_disabled";
const String _showWatchNextSection = "show_watch_next_section";
const String _watchNextBigPictureMode = "watch_next_big_picture_mode";
const String _watchNextHideProgramsWithoutImages = "watch_next_hide_programs_without_images";
const String _watchNextMaxItems = "watch_next_max_items";
const String _watchNextExcludedPackages = "watch_next_excluded_packages";

const List<int> WATCH_NEXT_MAX_ITEMS_OPTIONS = [0, 5, 10, 15, 20, 25, 30, 50];
const String _dockDarkBackground = "dock_dark_background";
const String _dockShadowEnabled = "dock_shadow_enabled";
const String _showFocusBorders = "show_focus_borders";
const String _focusBorderThickness = "focus_border_thickness";

// Focus border thickness options (in dp)
const double FOCUS_BORDER_THIN = 1.0;
const double FOCUS_BORDER_DEFAULT = 1.5;
const double FOCUS_BORDER_MEDIUM = 2.0;
const double FOCUS_BORDER_BOLD = 3.0;

const List<double> FOCUS_BORDER_THICKNESS_OPTIONS = [
  FOCUS_BORDER_THIN,
  FOCUS_BORDER_DEFAULT,
  FOCUS_BORDER_MEDIUM,
  FOCUS_BORDER_BOLD,
];

// WiFi usage period options
const String WIFI_USAGE_DAILY = "daily";
const String WIFI_USAGE_WEEKLY = "weekly";
const String WIFI_USAGE_MONTHLY = "monthly";

// Accent color presets (hex values)
const String ACCENT_COLOR_PURPLE = "7C4DFF";
const String ACCENT_COLOR_TEAL = "00BFA5";
const String ACCENT_COLOR_BLUE = "2979FF";
const String ACCENT_COLOR_ORANGE = "FF6D00";
const String ACCENT_COLOR_PINK = "F50057";
const String ACCENT_COLOR_GREEN = "00C853";
const String ACCENT_COLOR_WHITE = "FFFFFF";
const String ACCENT_COLOR_YELLOW = "FFD600";
const String ACCENT_COLOR_RED = "D50000";
const String ACCENT_COLOR_CYAN = "00E5FF";
const String ACCENT_COLOR_INDIGO = "536DFE";
const String ACCENT_COLOR_LIME = "AEEA00";
const String ACCENT_COLOR_AMBER = "FFAB00";
const String ACCENT_COLOR_ROSE = "FF4081";
const String ACCENT_COLOR_ICE_BLUE = "80D8FF";

class SettingsService extends ChangeNotifier {
  static final defaultDateFormat = "EEEE d";
  static final defaultTimeFormat = "H:mm";
  final SharedPreferences _sharedPreferences;
  bool get compactHomeRows => _sharedPreferences.getBool('arc_compact_home_rows') ?? true;

  void setCompactHomeRows(bool enabled) {
    _sharedPreferences.setBool('arc_compact_home_rows', enabled);
    notifyListeners();
  }

  bool get appHighlightAnimationEnabled =>
      showFocusBorders && (_sharedPreferences.getBool(_appHighlightAnimationEnabledKey) ?? false);

  bool get appKeyClickEnabled => _sharedPreferences.getBool(_appKeyClickEnabledKey) ?? true;

  bool get autoHideAppBarEnabled => _sharedPreferences.getBool(_autoHideAppBar) ?? false;

  bool get hideStatusBarInGrid => _sharedPreferences.getBool(_hideStatusBarInGrid) ?? false;

  bool get showCategoryTitles => _sharedPreferences.getBool(_showCategoryTitles) ?? false;

  bool get showAppNamesBelowIcons => _sharedPreferences.getBool(_showAppNamesBelowIcons) ?? false;

  bool get showDateInStatusBar => _sharedPreferences.getBool(_showDateInStatusBar) ?? false;

  bool get showTimeInStatusBar => _sharedPreferences.getBool(_showTimeInStatusBar) ?? true;

  String? get gradientUuid => _sharedPreferences.getString(_gradientUuidKey);

  String get backButtonAction => _sharedPreferences.getString(_backButtonAction) ?? BACK_BUTTON_ACTION_NOTHING;

  String get dateFormat => _sharedPreferences.getString(_dateFormat) ?? defaultDateFormat;

  String get timeFormat => _sharedPreferences.getString(_timeFormat) ?? defaultTimeFormat;

  String get wifiUsagePeriod => _sharedPreferences.getString(_wifiUsagePeriod) ?? WIFI_USAGE_DAILY;

  bool get showWifiWidgetInStatusBar => _sharedPreferences.getBool(_showWifiWidgetInStatusBar) ?? false;

  bool get showNetworkIndicatorInStatusBar => _sharedPreferences.getBool(_showNetworkIndicatorInStatusBar) ?? true;

  StatusBarLayout get statusBarLayout =>
      StatusBarLayout.fromPreferences(_sharedPreferences.getStringList('arc_status_bar_layout'));

  int get statusBarSpacing => _sharedPreferences.getInt('arc_status_bar_spacing') ?? 8;

  Future<void> setStatusBarLayout(StatusBarLayout layout) async {
    await _sharedPreferences.setStringList('arc_status_bar_layout', layout.toPreferences());
    notifyListeners();
  }

  Future<void> setStatusBarSpacing(int value) => _setDisplayInt('arc_status_bar_spacing', value);

  String get accentColorHex => _sharedPreferences.getString(_accentColor) ?? ACCENT_COLOR_WHITE;

  String get screensaverClockStyle => _sharedPreferences.getString(_screensaverClockStyle) ?? "minimal";

  bool get dockBackdropFilterDisabled => _sharedPreferences.getBool(_dockBackdropFilterDisabled) ?? false;

  bool get backgroundBlurDisabled => _sharedPreferences.getBool(_backgroundBlurDisabled) ?? false;

  bool get showWatchNextSection => _sharedPreferences.getBool(_showWatchNextSection) ?? false;

  bool get watchNextBigPictureMode => _sharedPreferences.getBool(_watchNextBigPictureMode) ?? false;

  bool get watchNextHideProgramsWithoutImages =>
      _sharedPreferences.getBool(_watchNextHideProgramsWithoutImages) ?? false;

  int get watchNextMaxItems => _sharedPreferences.getInt(_watchNextMaxItems) ?? 0;

  /// Hero backdrop bake scale (1.0 = full resolution). Lower values shrink the
  /// baked textures, cutting GPU memory and the re-upload burst when the
  /// surface is recreated on resume. Defaults to 0.5: the backdrop sits
  /// behind a dark scrim, which makes full resolution indistinguishable on
  /// TV hardware.
  static const List<double> heroBackdropScaleChoices = [1.0, 0.5, 0.25];

  double get heroBackdropScale => _sharedPreferences.getDouble("hero_backdrop_scale") ?? 0.5;

  Future<void> setHeroBackdropScale(double value) async {
    await _sharedPreferences.setDouble("hero_backdrop_scale", value);
    notifyListeners();
  }

  bool get dockDarkBackground => _sharedPreferences.getBool(_dockDarkBackground) ?? false;

  bool get dockShadowEnabled => _sharedPreferences.getBool(_dockShadowEnabled) ?? true;

  bool get showFocusBorders => _sharedPreferences.getBool(_showFocusBorders) ?? true;

  double get focusBorderThickness => _sharedPreferences.getDouble(_focusBorderThickness) ?? FOCUS_BORDER_DEFAULT;

  Future<void> setFocusBorderThickness(double value) async {
    await _sharedPreferences.setDouble(_focusBorderThickness, value);
    notifyListeners();
  }

  Color get accentColor {
    final hex = accentColorHex;
    return Color(int.parse("0xFF$hex"));
  }

  SettingsService(this._sharedPreferences);

  int get homeIconOpacity => (_sharedPreferences.getInt('home_icon_opacity') ?? 100).clamp(0, 100);
  int get homeWeatherOpacity => homeWidgetContentOpacity('weather');
  int get homeWeatherBackgroundOpacity => homeWidgetBackgroundOpacity('weather');

  Future<void> setHomeWeatherOpacity(int value) =>
      setHomeWidgetContentOpacity('weather', value);
  Future<void> setHomeWeatherBackgroundOpacity(int value) =>
      setHomeWidgetBackgroundOpacity('weather', value);

  int homeWidgetContentOpacity(String id) =>
      (_sharedPreferences.getInt('arc_widget_content_opacity_$id') ?? 100).clamp(0, 100);
  int homeWidgetBackgroundOpacity(String id) =>
      (_sharedPreferences.getInt('arc_widget_opacity_$id') ?? 35).clamp(0, 100);
  int homeWidgetWallpaperBlend(String id) => id == 'weather'
      ? weatherWallpaperBlend(screensaver: false)
      : (_sharedPreferences.getInt('arc_widget_wallpaper_blend_$id') ??
          (id == 'photos' || id.startsWith('installed:') ? 0 : 100)).clamp(0, 100);

  Future<void> setHomeWidgetContentOpacity(String id, int value) =>
      _setDisplayInt('arc_widget_content_opacity_$id', value.clamp(0, 100));
  Future<void> setHomeWidgetBackgroundOpacity(String id, int value) =>
      _setDisplayInt('arc_widget_opacity_$id', value.clamp(0, 100));
  Future<void> setHomeWidgetWallpaperBlend(String id, int value) => id == 'weather'
      ? setWeatherWallpaperBlend(value, screensaver: false)
      : _setDisplayInt('arc_widget_wallpaper_blend_$id', value.clamp(0, 100));

  int saverWidgetWallpaperBlend(SaverWidgetKind kind) => kind == SaverWidgetKind.weather
      ? weatherWallpaperBlend(screensaver: true)
      : (_sharedPreferences.getInt(_saverWidgetKey(kind, 'wallpaper_blend')) ?? 0).clamp(0, 100);
  Future<void> setSaverWidgetWallpaperBlend(SaverWidgetKind kind, int value) =>
      kind == SaverWidgetKind.weather
          ? setWeatherWallpaperBlend(value, screensaver: true)
          : _setDisplayInt(_saverWidgetKey(kind, 'wallpaper_blend'), value.clamp(0, 100));

  int weatherWallpaperBlend({required bool screensaver}) =>
      (_sharedPreferences.getInt(_weatherBlendKey(screensaver)) ?? 85).clamp(0, 100);
  Future<void> setWeatherWallpaperBlend(int value, {required bool screensaver}) =>
      _setDisplayInt(_weatherBlendKey(screensaver), value.clamp(0, 100));

  String _weatherBlendKey(bool screensaver) =>
      screensaver ? 'arc_saver_weather_wallpaper_blend' : 'arc_widget_weather_wallpaper_blend';
  bool get homeIconTint => _sharedPreferences.getBool('home_icon_tint') ?? true;
  bool get useXenonTheme => _sharedPreferences.getBool('arc_xenon_theme') ?? false;

  bool get doubleClickWallpaper =>
      _sharedPreferences.getBool('arc_double_click_wallpaper') ?? true;

  Future<void> setDoubleClickWallpaper(bool value) async {
    await _sharedPreferences.setBool('arc_double_click_wallpaper', value);
    notifyListeners();
  }

  Future<void> setUseXenonTheme(bool value) async {
    await _sharedPreferences.setBool('arc_xenon_theme', value);
    notifyListeners();
  }

  HomeIconPack get homeIconPack => HomeIconPack.values.firstWhere(
    (pack) => pack.name == _sharedPreferences.getString('home_icon_pack'),
    orElse: () => HomeIconPack.classic,
  );
  HomeIconPalette get homeIconPalette => HomeIconPalette.values.firstWhere(
    (palette) => palette.name == _sharedPreferences.getString('home_icon_palette'),
    orElse: () => HomeIconPalette.spectrum,
  );
  int get homeGlassDensity =>
      (_sharedPreferences.getInt('home_glass_density') ?? 45).clamp(15, 75);
  int get homeGlassIconSize =>
      (_sharedPreferences.getInt('home_glass_icon_size') ?? 100).clamp(70, 130);
  double get homeGlassBorderThickness =>
      (_sharedPreferences.getDouble('home_glass_border_thickness') ?? 1.0)
          .clamp(0.0, 3.0);
  int get homeGlassGlowIntensity {
    final intensity = _sharedPreferences.getInt('home_glass_glow_intensity');
    if (intensity != null) return intensity.clamp(0, 100);
    return _sharedPreferences.getBool('home_glass_glow') == false ? 0 : 50;
  }

  HomeIconStyle get homeIconStyle => homeIconPack.isStyled
      ? (
          density: homeGlassDensity,
          iconSize: homeGlassIconSize,
          borderThickness: homeGlassBorderThickness,
          glowIntensity: homeGlassGlowIntensity,
        )
      : (
          density: 0,
          iconSize: (_sharedPreferences.getInt('home_classic_icon_size') ?? 100)
              .clamp(70, 130),
          borderThickness:
              (_sharedPreferences.getDouble('home_classic_border_thickness') ??
                      0.0)
                  .clamp(0.0, 3.0),
          glowIntensity:
              (_sharedPreferences.getInt('home_classic_glow_intensity') ?? 0)
                  .clamp(0, 100),
        );

  ClassicIconColors get classicIconColors => (
    icon: classicIconColor(ClassicIconColorTarget.icon),
    border: classicIconColor(ClassicIconColorTarget.border),
    glow: classicIconColor(ClassicIconColorTarget.glow),
  );

  Color? classicIconColor(ClassicIconColorTarget target) {
    final value = _sharedPreferences.getInt('home_classic_${target.name}_color');
    return value == null ? null : Color(value);
  }

  Future<void> setClassicIconColor(
    ClassicIconColorTarget target,
    Color? color,
  ) async {
    final key = 'home_classic_${target.name}_color';
    if (color == null) {
      await _sharedPreferences.remove(key);
    } else {
      await Future.wait([
        _sharedPreferences.setInt(key, color.toARGB32()),
        if (target == ClassicIconColorTarget.border &&
            (_sharedPreferences.getDouble('home_classic_border_thickness') ?? 0) <= 0)
          _sharedPreferences.setDouble('home_classic_border_thickness', 1.0),
        if (target == ClassicIconColorTarget.glow &&
            (_sharedPreferences.getInt('home_classic_glow_intensity') ?? 0) <= 0)
          _sharedPreferences.setInt('home_classic_glow_intensity', 50),
      ]);
    }
    notifyListeners();
  }

  String get _homeIconStyleKey => homeIconPack.isStyled
      ? 'home_glass'
      : 'home_classic';
  int get arcSaverDelay => _sharedPreferences.getInt('arc_saver_delay') ?? 0;
  int get arcSaverDim => _sharedPreferences.getInt('arc_saver_dim') ?? 45;
  int get arcSaverSlideSeconds => _sharedPreferences.getInt('arc_saver_slide_seconds') ?? 15;
  String get arcSaverBackground => _sharedPreferences.getString('arc_saver_background') ?? 'Wallpaper';
  static const videoFolderSaverBackground = 'MotionBGs folder';
  static const saverBackgrounds = [
    'Wallpaper', 'Black', 'Photo or GIF', 'Slideshow', 'Video',
    uhdPaperSaverBackground, videoFolderSaverBackground,
  ];

  ({String folder, String category, int seconds, bool shuffle}) videoFolderOptions(bool saver) {
    final prefix = saver ? 'video_folder_saver' : 'video_folder_home';
    return (
      folder: _sharedPreferences.getString('${prefix}_uri') ?? '',
      category: _sharedPreferences.getString('${prefix}_category') ?? '',
      seconds: _sharedPreferences.getInt('${prefix}_seconds') ?? (saver ? 60 : 3600),
      shuffle: _sharedPreferences.getBool('${prefix}_shuffle') ?? true,
    );
  }

  Future<void> setVideoFolderOptions(
    bool saver, {String? folder, String? category, int? seconds, bool? shuffle}
  ) async {
    final prefix = saver ? 'video_folder_saver' : 'video_folder_home';
    if (folder != null) await _sharedPreferences.setString('${prefix}_uri', folder);
    if (category != null) await _sharedPreferences.setString('${prefix}_category', category);
    if (seconds != null) await _sharedPreferences.setInt('${prefix}_seconds', seconds);
    if (shuffle != null) await _sharedPreferences.setBool('${prefix}_shuffle', shuffle);
    notifyListeners();
  }

  bool get homeVideoFolderEnabled =>
      _sharedPreferences.getBool('video_folder_home_enabled') ?? false;

  Future<void> setHomeVideoFolderEnabled(bool value) =>
      _setDisplayBool('video_folder_home_enabled', value);
  bool get arcSaverClock => _sharedPreferences.getBool('arc_saver_clock') ?? true;
  bool get arcSaverWeather => _sharedPreferences.getBool('arc_saver_weather') ?? false;
  bool get arcSaverHourlyWeather =>
      _sharedPreferences.getBool('arc_saver_hourly_weather') ?? false;
  bool get arcSaverWeatherAnimation =>
      _sharedPreferences.getBool('arc_saver_weather_animation') ?? true;

  String _saverWidgetKey(SaverWidgetKind kind, String property) =>
      'arc_saver_widget_${kind.name}_$property';

  bool saverWidgetEnabled(SaverWidgetKind kind) => switch (kind) {
    SaverWidgetKind.weather => arcSaverWeather,
    SaverWidgetKind.clock => arcSaverClock,
    SaverWidgetKind.date => saverDateMode == SaverDateMode.independent,
    _ => _sharedPreferences.getBool(_saverWidgetKey(kind, 'enabled')) ?? false,
  };

  Future<void> setSaverWidgetEnabled(SaverWidgetKind kind, bool enabled) => switch (kind) {
    SaverWidgetKind.weather => setArcSaverWeather(enabled),
    SaverWidgetKind.clock => setArcSaverClock(enabled),
    SaverWidgetKind.date => setSaverDateMode(enabled ? SaverDateMode.independent : SaverDateMode.hidden),
    _ => _setDisplayBool(_saverWidgetKey(kind, 'enabled'), enabled),
  };

  SaverWidgetPosition saverWidgetPosition(SaverWidgetKind kind) =>
      SaverWidgetPosition.values.asNameMap()[
        _sharedPreferences.getString(_saverWidgetKey(kind, 'position'))
      ] ?? kind.position;

  SaverWidgetColor saverWidgetColor(SaverWidgetKind kind) =>
      SaverWidgetColor.values.asNameMap()[
        _sharedPreferences.getString(_saverWidgetKey(kind, 'color'))
      ] ?? SaverWidgetColor.charcoal;

  SaverDateMode get saverDateMode =>
      SaverDateMode.values.asNameMap()[_sharedPreferences.getString('arc_saver_date_mode')] ??
      SaverDateMode.linked;

  Future<void> setSaverDateMode(SaverDateMode mode) async {
    await _sharedPreferences.setString('arc_saver_date_mode', mode.name);
    notifyListeners();
  }

  SaverWidgetShape saverWidgetShape(SaverWidgetKind kind) =>
      SaverWidgetShape.values.asNameMap()[_sharedPreferences.getString(_saverWidgetKey(kind, 'shape'))] ??
      SaverWidgetShape.rounded;

  int saverWidgetTextOpacity(SaverWidgetKind kind) =>
      _sharedPreferences.getInt(_saverWidgetKey(kind, 'text_opacity')) ?? 100;

  Future<void> setSaverWidgetShape(SaverWidgetKind kind, SaverWidgetShape value) =>
      _setSaverWidgetString(kind, 'shape', value.name);
  Future<void> setSaverWidgetTextOpacity(SaverWidgetKind kind, int value) =>
      _setDisplayInt(_saverWidgetKey(kind, 'text_opacity'), value);

  int saverWidgetSize(SaverWidgetKind kind) =>
      _sharedPreferences.getInt(_saverWidgetKey(kind, 'size')) ?? 100;

  int saverWidgetWidth(SaverWidgetKind kind) =>
      _sharedPreferences.getInt(_saverWidgetKey(kind, 'width')) ?? 0;

  int saverWidgetHeight(SaverWidgetKind kind) =>
      _sharedPreferences.getInt(_saverWidgetKey(kind, 'height')) ?? 0;

  int saverWidgetOpacity(SaverWidgetKind kind) =>
      _sharedPreferences.getInt(_saverWidgetKey(kind, 'opacity')) ?? kind.opacity;

  bool saverWidgetBorder(SaverWidgetKind kind) =>
      _sharedPreferences.getBool(_saverWidgetKey(kind, 'border')) ?? false;

  Future<void> setSaverWidgetPosition(SaverWidgetKind kind, SaverWidgetPosition value) =>
      _setSaverWidgetString(kind, 'position', value.name);
  Future<void> setSaverWidgetColor(SaverWidgetKind kind, SaverWidgetColor value) =>
      _setSaverWidgetString(kind, 'color', value.name);
  Future<void> setSaverWidgetSize(SaverWidgetKind kind, int value) =>
      _setDisplayInt(_saverWidgetKey(kind, 'size'), value);
  Future<void> setSaverWidgetWidth(SaverWidgetKind kind, int value) =>
      _setDisplayInt(_saverWidgetKey(kind, 'width'), value);
  Future<void> setSaverWidgetHeight(SaverWidgetKind kind, int value) =>
      _setDisplayInt(_saverWidgetKey(kind, 'height'), value);
  Future<void> setSaverWidgetOpacity(SaverWidgetKind kind, int value) =>
      _setDisplayInt(_saverWidgetKey(kind, 'opacity'), value);
  Future<void> setSaverWidgetBorder(SaverWidgetKind kind, bool value) =>
      _setDisplayBool(_saverWidgetKey(kind, 'border'), value);

  String saverWidgetLayout(SaverWidgetKind kind) =>
      _sharedPreferences.getString(_saverWidgetKey(kind, 'layout')) ??
      (kind == SaverWidgetKind.weather
          ? (arcSaverHourlyWeather ? 'Hourly forecast' : 'Current conditions')
          : switch (kind) {
              SaverWidgetKind.photos => 'Crop to fill',
              SaverWidgetKind.date => 'System format',
              _ => 'Overview',
            });

  Future<void> setSaverWidgetLayout(SaverWidgetKind kind, String value) =>
      _setSaverWidgetString(kind, 'layout', value);

  int get saverPhotoWidgetSeconds =>
      _sharedPreferences.getInt('arc_saver_photo_widget_seconds') ?? 15;
  Future<void> setSaverPhotoWidgetSeconds(int value) =>
      _setDisplayInt('arc_saver_photo_widget_seconds', value);

  Future<void> _setSaverWidgetString(SaverWidgetKind kind, String property, String value) async {
    await _sharedPreferences.setString(_saverWidgetKey(kind, property), value);
    notifyListeners();
  }

  Future<void> setHomeIconOpacity(int value) => _setDisplayInt('home_icon_opacity', value);
  Future<void> setArcSaverDelay(int value) => _setDisplayInt('arc_saver_delay', value);
  Future<void> setArcSaverDim(int value) => _setDisplayInt('arc_saver_dim', value);
  Future<void> setArcSaverSlideSeconds(int value) => _setDisplayInt('arc_saver_slide_seconds', value);
  Future<void> setHomeIconTint(bool value) => _setDisplayBool('home_icon_tint', value);
  Future<void> setHomeIconPack(HomeIconPack value) async {
    await _sharedPreferences.setString('home_icon_pack', value.name);
    notifyListeners();
  }

  Future<void> setHomeIconPalette(HomeIconPalette value) async {
    await _sharedPreferences.setString('home_icon_palette', value.name);
    notifyListeners();
  }

  Future<void> setHomeGlassDensity(int value) =>
      _setDisplayInt('home_glass_density', value.clamp(15, 75));

  Future<void> setHomeIconSize(int value) =>
      _setDisplayInt('${_homeIconStyleKey}_icon_size', value.clamp(70, 130));

  Future<void> setHomeIconBorderThickness(double value) async {
    await _sharedPreferences.setDouble(
      '${_homeIconStyleKey}_border_thickness',
      value.clamp(0.0, 3.0),
    );
    notifyListeners();
  }

  Future<void> setHomeIconGlowIntensity(int value) =>
      _setDisplayInt('${_homeIconStyleKey}_glow_intensity', value.clamp(0, 100));

  Future<void> setArcSaverClock(bool value) => _setDisplayBool('arc_saver_clock', value);
  Future<void> setArcSaverWeather(bool value) => _setDisplayBool('arc_saver_weather', value);
  Future<void> setArcSaverHourlyWeather(bool value) =>
      _setDisplayBool('arc_saver_hourly_weather', value);
  Future<void> setArcSaverWeatherAnimation(bool value) =>
      _setDisplayBool('arc_saver_weather_animation', value);

  Future<void> setArcSaverBackground(String value) async {
    await _sharedPreferences.setString('arc_saver_background', value);
    notifyListeners();
  }

  Future<void> _setDisplayInt(String key, int value) async {
    await _sharedPreferences.setInt(key, value);
    notifyListeners();
  }

  Future<void> _setDisplayBool(String key, bool value) async {
    await _sharedPreferences.setBool(key, value);
    notifyListeners();
  }

  Future<void> set(String key, bool value) async {
    await _sharedPreferences.setBool(key, value);
    notifyListeners();
  }

  Future<void> setAppHighlightAnimationEnabled(bool value) async {
    if (value && !showFocusBorders) {
      return;
    }
    return set(_appHighlightAnimationEnabledKey, value);
  }

  Future<void> setAppKeyClickEnabled(bool value) async {
    return set(_appKeyClickEnabledKey, value);
  }

  Future<void> setAutoHideAppBarEnabled(bool value) async {
    return set(_autoHideAppBar, value);
  }

  Future<void> setHideStatusBarInGrid(bool value) async {
    return set(_hideStatusBarInGrid, value);
  }

  Future<void> setGradientUuid(String value) async {
    await _sharedPreferences.setString(_gradientUuidKey, value);
    notifyListeners();
  }

  Future<void> setBackButtonAction(String value) async {
    await _sharedPreferences.setString(_backButtonAction, value);
    notifyListeners();
  }

  Future<void> setDateTimeFormat(String dateFormatString, String timeFormatString) async {
    await Future.wait([
      _sharedPreferences.setString(_dateFormat, dateFormatString),
      _sharedPreferences.setString(_timeFormat, timeFormatString),
    ]);
    notifyListeners();
  }

  Future<void> setShowCategoryTitles(bool show) async {
    return set(_showCategoryTitles, show);
  }

  Future<void> setShowAppNamesBelowIcons(bool show) async {
    return set(_showAppNamesBelowIcons, show);
  }

  Future<void> setShowDateInStatusBar(bool show) async {
    return set(_showDateInStatusBar, show);
  }

  Future<void> setShowTimeInStatusBar(bool show) async {
    return set(_showTimeInStatusBar, show);
  }

  Future<void> setWifiUsagePeriod(String period) async {
    await _sharedPreferences.setString(_wifiUsagePeriod, period);
    notifyListeners();
  }

  Future<void> setShowWifiWidgetInStatusBar(bool show) async {
    return set(_showWifiWidgetInStatusBar, show);
  }

  Future<void> setShowNetworkIndicatorInStatusBar(bool show) async {
    return set(_showNetworkIndicatorInStatusBar, show);
  }

  Future<void> setAccentColor(String colorHex) async {
    await _sharedPreferences.setString(_accentColor, colorHex);
    notifyListeners();
  }

  Future<void> setScreensaverClockStyle(String style) async {
    await _sharedPreferences.setString(_screensaverClockStyle, style);
    notifyListeners();
  }

  Future<void> setDockBackdropFilterDisabled(bool value) async {
    return set(_dockBackdropFilterDisabled, value);
  }

  Future<void> setBackgroundBlurDisabled(bool value) async {
    return set(_backgroundBlurDisabled, value);
  }

  Future<void> setShowWatchNextSection(bool value) async {
    return set(_showWatchNextSection, value);
  }

  Future<void> setWatchNextBigPictureMode(bool value) async {
    return set(_watchNextBigPictureMode, value);
  }

  Future<void> setWatchNextHideProgramsWithoutImages(bool value) async {
    return set(_watchNextHideProgramsWithoutImages, value);
  }

  Future<void> setWatchNextMaxItems(int value) async {
    await _sharedPreferences.setInt(_watchNextMaxItems, value);
    notifyListeners();
  }

  List<String> get watchNextExcludedPackages =>
      _sharedPreferences.getStringList(_watchNextExcludedPackages) ?? const [];

  Future<void> setWatchNextExcludedPackages(List<String> packages) async {
    await _sharedPreferences.setStringList(_watchNextExcludedPackages, packages);
    notifyListeners();
  }

  Future<void> toggleWatchNextExcludedPackage(String packageName) async {
    final current = List<String>.from(watchNextExcludedPackages);
    if (current.contains(packageName)) {
      current.remove(packageName);
    } else {
      current.add(packageName);
    }
    await setWatchNextExcludedPackages(current);
  }

  bool isWatchNextPackageExcluded(String packageName) =>
      watchNextExcludedPackages.contains(packageName);

  Future<void> setDockDarkBackground(bool value) async {
    return set(_dockDarkBackground, value);
  }

  Future<void> setDockShadowEnabled(bool value) async {
    return set(_dockShadowEnabled, value);
  }

  Future<void> setShowFocusBorders(bool value) async {
    await set(_showFocusBorders, value);
    if (!value) {
      await setAppHighlightAnimationEnabled(false);
    }
  }

  bool get timeBasedWallpaperEnabled => _sharedPreferences.getBool("time_based_wallpaper_enabled") ?? false;

  Future<void> setTimeBasedWallpaperEnabled(bool enabled) async {
    if (enabled) {
      await _sharedPreferences.setBool('uhdpaper_enabled', false);
      await _sharedPreferences.setBool('video_folder_home_enabled', false);
    }
    await _sharedPreferences.setBool("time_based_wallpaper_enabled", enabled);
    notifyListeners();
  }

  /// Hour at which the day wallpaper takes over; the night wallpaper follows
  /// [timeBasedNightStartHour]. Defaults keep the historical 06:00-18:00 split.
  int get timeBasedDayStartHour => _sharedPreferences.getInt("time_based_day_start_hour") ?? 6;

  int get timeBasedNightStartHour => _sharedPreferences.getInt("time_based_night_start_hour") ?? 18;

  Future<void> setTimeBasedDayStartHour(int value) async {
    await _sharedPreferences.setInt("time_based_day_start_hour", value);
    notifyListeners();
  }

  Future<void> setTimeBasedNightStartHour(int value) async {
    await _sharedPreferences.setInt("time_based_night_start_hour", value);
    notifyListeners();
  }

  /// Uuid of the selected Projectivy wallpaper provider plugin, null = none.
  String? get wallpaperProviderUuid => _sharedPreferences.getString("wallpaper_provider_uuid");

  Future<void> setWallpaperProviderUuid(String? value) async {
    if (value == null) {
      await _sharedPreferences.remove("wallpaper_provider_uuid");
    } else {
      await _sharedPreferences.setString("wallpaper_provider_uuid", value);
      await _disableOtherWallpaperSources(keep: "plugins");
    }
    notifyListeners();
  }

  /// Dynamic wallpaper sources act as a selector: enabling one disables the
  /// others, so no background source keeps downloading wallpapers it can
  /// never display. [keep] is the source being enabled.
  Future<void> _disableOtherWallpaperSources({required String keep}) async {
    await _sharedPreferences.setBool('video_folder_home_enabled', false);
    if (keep != "unsplash") {
      await _sharedPreferences.setBool("unsplash_slideshow_enabled", false);
    }
    if (keep != "reddit") {
      await _sharedPreferences.setBool("reddit_wallpaper_enabled", false);
    }
    if (keep != "openverse") {
      await _sharedPreferences.setBool("openverse_slideshow_enabled", false);
    }
    if (keep != "uhdpaper") {
      await _sharedPreferences.setBool("uhdpaper_enabled", false);
    }
    if (keep != "plugins") {
      await _sharedPreferences.remove("wallpaper_provider_uuid");
    }
  }

  /// Each user brings their own Unsplash API access key (Demo apps are limited to 50 requests/hour).
  String get unsplashAccessKey => _sharedPreferences.getString("unsplash_access_key") ?? "";

  Future<void> setUnsplashAccessKey(String key) async {
    await _sharedPreferences.setString("unsplash_access_key", key.trim());
    if (key.trim().isEmpty) {
      await _sharedPreferences.setBool("unsplash_slideshow_enabled", false);
    }
    notifyListeners();
  }

  /// The slideshow only runs with an access key.
  bool get unsplashSlideshowEnabled =>
      unsplashAccessKey.isNotEmpty && (_sharedPreferences.getBool("unsplash_slideshow_enabled") ?? false);

  static const List<int> unsplashIntervalChoices = [5, 10, 30, 60];

  int get unsplashIntervalMinutes => _sharedPreferences.getInt("unsplash_interval_minutes") ?? 10;

  Future<void> setUnsplashIntervalMinutes(int minutes) async {
    await _sharedPreferences.setInt("unsplash_interval_minutes", minutes);
    notifyListeners();
  }

  // Openverse slideshow: keyless, CC-licensed source (api.openverse.org).
  bool get openverseSlideshowEnabled => _sharedPreferences.getBool("openverse_slideshow_enabled") ?? false;

  static const List<int> openverseIntervalChoices = [5, 10, 30, 60];

  int get openverseIntervalMinutes => _sharedPreferences.getInt("openverse_interval_minutes") ?? 10;

  String get openverseQuery => _sharedPreferences.getString("openverse_query") ?? "nature landscape";

  Future<void> setOpenverseSlideshowEnabled(bool value) async {
    await _sharedPreferences.setBool("openverse_slideshow_enabled", value);
    if (value) {
      await _disableOtherWallpaperSources(keep: "openverse");
    }
    notifyListeners();
  }

  Future<void> setOpenverseIntervalMinutes(int minutes) async {
    await _sharedPreferences.setInt("openverse_interval_minutes", minutes);
    notifyListeners();
  }

  Future<void> setOpenverseQuery(String query) async {
    await _sharedPreferences.setString("openverse_query", query);
    notifyListeners();
  }

  bool get uhdPaperEnabled => _sharedPreferences.getBool('uhdpaper_enabled') ?? false;
  int get uhdPaperInterval => _sharedPreferences.getInt('uhdpaper_interval') ?? 60;
  String get uhdPaperQuality => _sharedPreferences.getString('uhdpaper_quality') ?? '4k';
  String get uhdPaperLabel => _sharedPreferences.getString('uhdpaper_label') ?? '4K-Wallpaper';
  String get uhdPaperTopics => _sharedPreferences.getString('uhdpaper_topics') ?? 'nature,dark abstract';
  bool get uhdPaperShuffle => _sharedPreferences.getBool('uhdpaper_shuffle') ?? true;
  String? get uhdPaperTitle => _sharedPreferences.getString('uhdpaper_title');
  static const uhdPaperSaverBackground = 'UHD Paper';

  ({int interval, String quality, String label, String topics, bool shuffle}) uhdPaperOptions({
    bool screensaver = false,
  }) => screensaver
      ? (
          interval: _sharedPreferences.getInt('uhdpaper_saver_interval') ?? 5,
          quality: _sharedPreferences.getString('uhdpaper_saver_quality') ?? '4k',
          label: _sharedPreferences.getString('uhdpaper_saver_label') ?? '4K-Wallpaper',
          topics: _sharedPreferences.getString('uhdpaper_saver_topics') ?? 'nature,dark abstract',
          shuffle: _sharedPreferences.getBool('uhdpaper_saver_shuffle') ?? true,
        )
      : (interval: uhdPaperInterval, quality: uhdPaperQuality, label: uhdPaperLabel,
          topics: uhdPaperTopics, shuffle: uhdPaperShuffle);

  Future<void> setUhdPaperEnabled(bool value) async {
    if (value) {
      await _disableOtherWallpaperSources(keep: 'uhdpaper');
      await _sharedPreferences.setBool("time_based_wallpaper_enabled", false);
    }
    await _sharedPreferences.setBool('uhdpaper_enabled', value);
    notifyListeners();
  }

  Future<void> setUhdPaperOptions({bool screensaver = false, int? interval, String? quality, String? label,
      String? topics, bool? shuffle}) async {
    final prefix = screensaver ? 'uhdpaper_saver_' : 'uhdpaper_';
    if (interval != null) await _sharedPreferences.setInt('${prefix}interval', interval);
    if (quality != null) await _sharedPreferences.setString('${prefix}quality', quality);
    if (label != null) await _sharedPreferences.setString('${prefix}label', label);
    if (topics != null) await _sharedPreferences.setString('${prefix}topics', topics);
    if (shuffle != null) await _sharedPreferences.setBool('${prefix}shuffle', shuffle);
    notifyListeners();
  }

  Future<bool> setUhdPaperTitle(String title) =>
      _sharedPreferences.setString('uhdpaper_title', title);

  /// Slideshow sources: search keywords, "topics:ID,ID" or "collections:ID,ID".
  /// Slideshow category keys (see slideshowSources) used from 6h to 18h, and the rest of the time.
  List<String> get unsplashDaySources =>
      _sharedPreferences.getStringList("unsplash_day_sources") ?? defaultDaySlideshowSources;

  List<String> get unsplashNightSources =>
      _sharedPreferences.getStringList("unsplash_night_sources") ?? defaultNightSlideshowSources;

  Future<void> setUnsplashSources({required bool day, required List<String> keys}) async {
    await _sharedPreferences.setStringList(day ? "unsplash_day_sources" : "unsplash_night_sources", keys);
    notifyListeners();
  }

  Future<void> setUnsplashSlideshowEnabled(bool enabled) async {
    await _sharedPreferences.setBool("unsplash_slideshow_enabled", enabled);
    if (enabled) {
      await _disableOtherWallpaperSources(keep: "unsplash");
    }
    notifyListeners();
  }

  /// Photographer of the slideshow image on screen, kept across restarts for attribution.
  String? get unsplashAuthor => _sharedPreferences.getString("unsplash_author");

  Future<void> setUnsplashAuthor(String author) => _sharedPreferences.setString("unsplash_author", author);

  // Reddit Wallpaper Settings

  bool get redditWallpaperEnabled => _sharedPreferences.getBool("reddit_wallpaper_enabled") ?? false;

  Future<void> setRedditWallpaperEnabled(bool enabled) async {
    await _sharedPreferences.setBool("reddit_wallpaper_enabled", enabled);
    if (enabled) {
      await _disableOtherWallpaperSources(keep: "reddit");
    }
    notifyListeners();
  }

  static const List<int> redditIntervalChoices = [5, 10, 30, 60, 360, 720, 1440];

  int get redditIntervalMinutes => _sharedPreferences.getInt("reddit_interval_minutes") ?? 10;

  Future<void> setRedditIntervalMinutes(int minutes) async {
    await _sharedPreferences.setInt("reddit_interval_minutes", minutes);
    notifyListeners();
  }

  List<String> get redditSubreddits => _sharedPreferences.getStringList("reddit_subreddits") ?? defaultRedditSubreddits;

  Future<void> setRedditSubreddits(List<String> subreddits) async {
    await _sharedPreferences.setStringList("reddit_subreddits", subreddits);
    notifyListeners();
  }

  String get redditSort => _sharedPreferences.getString("reddit_sort") ?? RedditSort.hot.key;

  Future<void> setRedditSort(String sort) async {
    await _sharedPreferences.setString("reddit_sort", sort);
    notifyListeners();
  }

  String get redditClientId => _sharedPreferences.getString("reddit_client_id") ?? "";

  Future<void> setRedditClientId(String clientId) async {
    await _sharedPreferences.setString("reddit_client_id", clientId.trim());
    notifyListeners();
  }

  String get redditClientSecret => _sharedPreferences.getString("reddit_client_secret") ?? "";

  Future<void> setRedditClientSecret(String secret) async {
    await _sharedPreferences.setString("reddit_client_secret", secret.trim());
    notifyListeners();
  }

  String? get redditCurrentTitle => _sharedPreferences.getString("reddit_current_title");
  String? get redditCurrentAuthor => _sharedPreferences.getString("reddit_current_author");
  String? get redditCurrentSubreddit => _sharedPreferences.getString("reddit_current_subreddit");

  Future<void> setRedditWallpaperInfo({
    required String title,
    required String author,
    required String subreddit,
  }) async {
    await _sharedPreferences.setString("reddit_current_title", title);
    await _sharedPreferences.setString("reddit_current_author", author);
    await _sharedPreferences.setString("reddit_current_subreddit", subreddit);
    notifyListeners();
  }
}
