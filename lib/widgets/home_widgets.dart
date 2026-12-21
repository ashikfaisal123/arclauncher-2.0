import 'dart:async';
import 'wallpaper_glass.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:arclauncher/providers/wallpaper_service.dart';
import 'package:arclauncher/providers/settings_service.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'weather_glyph.dart';
import 'weather_source.dart';
import 'settings/widget_dimension_dialog.dart';

const _catalog = <String, (String, IconData)>{
  'clock': ('Clock', Icons.schedule),
  'weather': ('Weather', Icons.cloud_outlined),
  'system': ('System Monitor', Icons.monitor_heart_outlined),
  'music': ('Music Controls', Icons.music_note),
  'photos': ('Photo Slideshow', Icons.photo_library_outlined),
  'date': ('Calendar Date', Icons.calendar_today),
};

bool _isInstalledWidget(String id) => id.startsWith('installed:');
int _installedId(String id) => int.parse(id.substring('installed:'.length));
(String, IconData) _widgetInfo(SharedPreferences prefs, String id) =>
    _catalog[id] ??
    (
      prefs.getString('arc_installed_label_$id') ?? 'App widget',
      Icons.widgets_outlined,
    );

const _platform = MethodChannel('me.efesser.flauncher/method');
const _widgetProviders = EventChannel('local.minipc.arc/widget-providers');
final _homeWidgets = ChangeNotifier();
(String, String, String?)? _dimensionDraft;
(String, String, int)? _appearanceDraft;
List<String>? _widgetOrderDraft;
String? _placementResetDraft;
const _enabledKey = 'arc_home_widgets';
const _cityKey = 'arc_widget_city';
const _photoKey = 'arc_widget_photos';

class HomeWidgetSettings extends StatefulWidget {
  static const routeName = '/home-widgets';
  const HomeWidgetSettings({super.key});

  @override
  State<HomeWidgetSettings> createState() => _HomeWidgetSettingsState();
}

class _HomeWidgetSettingsState extends State<HomeWidgetSettings> {
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() => _prefs = prefs);
    });
  }

  Future<void> _update(Future<bool> result) async {
    if (await result) _homeWidgets.notifyListeners();
    if (mounted) setState(() {});
  }

  bool _installingWidget = false;

  Future<void> _chooseInstalledWidget(SharedPreferences prefs) async {
    if (_installingWidget) return;
    setState(() => _installingWidget = true);
    try {
      final providers = _widgetProviders.receiveBroadcastStream().map(
        (event) => (event as List).cast<Map<Object?, Object?>>(),
      );
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => StreamBuilder<List<Map<Object?, Object?>>>(
          stream: providers,
          builder: (context, snapshot) {
            final results = snapshot.data;
            return SimpleDialog(
              title: const Text('Widgets from installed apps'),
              children: [
                if (results == null || results.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      snapshot.hasError
                          ? 'Could not scan installed widgets.'
                          : results == null
                          ? 'Scanning installed apps…'
                          : 'No installed apps expose a home screen widget.',
                    ),
                  ),
                for (final (index, info) in (results ?? []).indexed)
                  TextButton(
                    key: ValueKey(info['provider']),
                    autofocus: index == 0,
                    onPressed: () =>
                        Navigator.pop(context, info['provider'] as String),
                    child: Text("${info['app']} · ${info['label']}"),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        ),
      );
      if (choice == null || !mounted) return;
      final added = await _platform.invokeMapMethod<String, dynamic>(
        'arcAddInstalledWidget',
        choice,
      );
      if (added == null) return;
      final id = 'installed:${added['id']}';
      await prefs.setString(
        'arc_installed_label_$id',
        added['label'] as String? ?? 'App widget',
      );
      await prefs.setInt(
        'arc_installed_width_$id',
        added['width'] as int? ?? 0,
      );
      await prefs.setInt(
        'arc_installed_height_$id',
        added['height'] as int? ?? 0,
      );
      final current = prefs.getStringList(_enabledKey) ?? [];
      await _update(prefs.setStringList(_enabledKey, [...current, id]));
    } on PlatformException catch (error) {
      if (mounted)
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            content: Text(error.message ?? 'Could not add this widget'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
            ],
          ),
        );
    } finally {
      if (mounted) setState(() => _installingWidget = false);
    }
  }

  Future<void> _removeInstalledWidget(
    SharedPreferences prefs,
    String id,
  ) async {
    if (_installingWidget) return;
    setState(() => _installingWidget = true);
    try {
      final current = prefs.getStringList(_enabledKey) ?? [];
      if (!await prefs.setStringList(
        _enabledKey,
        current.where((item) => item != id).toList(),
      ))
        return;
      _homeWidgets.notifyListeners();
      await _platform.invokeMethod<void>(
        'arcRemoveInstalledWidget',
        _installedId(id),
      );
      for (final key
          in prefs.getKeys().where((key) => key.endsWith('_$id')).toList()) {
        await prefs.remove(key);
      }
    } finally {
      if (mounted) setState(() => _installingWidget = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = _prefs;
    if (prefs == null) return const Center(child: CircularProgressIndicator());
    final enabled = prefs.getStringList(_enabledKey) ?? [];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Add Widget', style: Theme.of(context).textTheme.headlineSmall),
        const Text(
          'On Home, hold OK to move a widget. Press OK twice for options.',
        ),
        OutlinedButton.icon(
          onPressed: _installingWidget
              ? null
              : () => _chooseInstalledWidget(prefs),
          icon: const Icon(Icons.widgets_outlined),
          label: const Text('Add widget from installed app'),
        ),
        for (final id in enabled.where(_isInstalledWidget))
          TextButton(
            onPressed: _installingWidget
                ? null
                : () => _removeInstalledWidget(prefs, id),
            child: Text('Remove ' + _widgetInfo(prefs, id).$1),
          ),
        for (final entry in _catalog.entries) ...[
          OutlinedButton.icon(
            autofocus: entry.key == 'clock',
            onPressed: () => _update(
              prefs.setStringList(
                _enabledKey,
                enabled.contains(entry.key)
                    ? enabled.where((id) => id != entry.key).toList()
                    : [...enabled, entry.key],
              ),
            ),
            icon: Icon(entry.value.$2),
            label: Text(
              '${enabled.contains(entry.key) ? 'Remove' : 'Add'} ${entry.value.$1}',
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

const _themes = {
  'Arc': (Color(0xff101c2b), Color(0xff82e6dc)),
  'Monochrome': (Color(0xff202020), Color(0xffeeeeee)),
  'Aurora': (Color(0xff271643), Color(0xffd0a9ff)),
  'Amber': (Color(0xff392414), Color(0xffffca83)),
  'Glacier': (Color(0xff10283b), Color(0xffa0d4ff)),
  'Ember': (Color(0xff361921), Color(0xffffa0a4)),
  'Forest': (Color(0xff142c24), Color(0xfface2ab)),
  'Plum': (Color(0xff361d36), Color(0xffffb2e3)),
};
const _styles = {
  'clock': [
    'Digital',
    'Analog',
    'Split',
    'Terminal',
    'Date and time',
    'Orbit',
    'Obsidian Analog',
    'Noir Analog',
    'Halo Analog',
    'Midnight Digital',
    'Glass Digital',
    'Mono Digital',
  ],
  'weather': ['Conditions', 'Hourly', 'Five days', 'Details', 'Minimal'],
  'system': ['Bars', 'Meter', 'Percentage', 'Line', 'Dial'],
  'music': ['Now playing', 'Transport', 'Play only', 'Track skip'],
  'photos': ['Fill', 'Fit', 'Still', 'Framed'],
  'date': ['Full date', 'Day tile', 'ISO', 'Week number'],
};

String _option(
  SharedPreferences prefs,
  String id,
  String key,
  String fallback,
) {
  final draft = _dimensionDraft;
  return draft != null && draft.$1 == id && draft.$2 == key
      ? draft.$3 ?? fallback
      : prefs.getString('arc_widget_${key}_$id') ?? fallback;
}

Future<void> _saveWidget(Future<bool> result) async {
  if (await result) _homeWidgets.notifyListeners();
}

enum HomeWidgetAppearance {
  content('Content opacity'),
  background('Background opacity'),
  blend('Wallpaper color blend');

  const HomeWidgetAppearance(this.label);
  final String label;
}

Future<void> editHomeWidgetAppearance(
  BuildContext context, String id, HomeWidgetAppearance appearance, int current,
  Future<void> Function(int) save, {Alignment alignment = Alignment.bottomCenter}
) async {
  try {
    final value = await editWidgetDimension(
      context, title: appearance.label, unit: '%', current: current,
      suggested: current, minimum: 0, maximum: 100, divisions: 20,
      automaticLabel: null, alignment: alignment,
      onPreview: (value) {
        _appearanceDraft = (id, appearance.name, value);
        _homeWidgets.notifyListeners();
      },
    );
    if (value != null && value != current && context.mounted) await save(value);
  } finally {
    _appearanceDraft = null;
    _homeWidgets.notifyListeners();
  }
}

Future<bool?> _editWidget(
  BuildContext context,
  SharedPreferences prefs,
  String id,
) {
  var previewing = false;
  final box = context.findRenderObject() as RenderBox?;
  final middle = MediaQuery.sizeOf(context).height / 2;
  final center = box == null ? null : box.localToGlobal(box.size.center(Offset.zero));
  final alignment = (center?.dy ?? 0) < middle
      ? Alignment.bottomCenter : Alignment.topCenter;
  return showDialog<bool>(
  context: context,
  barrierColor: Colors.transparent,
  builder: (context) => StatefulBuilder(
    builder: (context, refresh) {
      if (previewing) return const SizedBox.shrink();
      final settings = context.watch<SettingsService>();
      final enabled = prefs.getStringList(_enabledKey) ?? [];
      Future<void> save(Future<bool> result) async {
        await _saveWidget(result);
        if (context.mounted) refresh(() {});
      }

      Future<T?> preview<T>(Future<T?> Function() open) async {
        refresh(() => previewing = true);
        try {
          return await open();
        } finally {
          _dimensionDraft = null;
          _appearanceDraft = null;
          _widgetOrderDraft = null;
          _placementResetDraft = null;
          _homeWidgets.notifyListeners();
          if (context.mounted) refresh(() => previewing = false);
        }
      }

      Widget percent(HomeWidgetAppearance appearance, int current, Future<void> Function(int) save) =>
          _WidgetChoice(
            label: appearance.label,
            value: '$current%',
            onPressed: () => preview(() async {
              await editHomeWidgetAppearance(
                context, id, appearance, current, save, alignment: alignment,
              );
              return true;
            }),
          );

      Widget choice(
        String label,
        String key,
        List<String> options, {
        String? target,
      }) {
        final item = target ?? id;
        return _WidgetChoice(
          label: label,
          value: _option(prefs, item, key, options.first),
          onPressed: () async {
            final value = await preview(() => editWidgetChoice(
              context, title: label, current: _option(prefs, item, key, options.first),
              choices: options, label: (value) => value, alignment: alignment,
              onPreview: (value) {
                _dimensionDraft = (item, key, value);
                _homeWidgets.notifyListeners();
              },
            ));
            if (value != null && context.mounted) {
              await save(prefs.setString('arc_widget_${key}_$item', value));
            }
          },
        );
      }

      Widget dimension(String label, String key, String unit, int min, int max, int suggested) {
        final current = _option(prefs, id, key, 'Size preset');
        return _WidgetChoice(
          label: label,
          value: current,
          onPressed: () async {
            refresh(() => previewing = true);
            try {
              final value = await editWidgetDimension(
                context, title: label, unit: unit,
                current: int.tryParse(current.replaceAll(unit, '')) ?? 0,
                suggested: suggested, minimum: min, maximum: max,
                alignment: alignment,
                onPreview: (value) {
                  _dimensionDraft = (id, key, value == 0 ? null : '$value$unit');
                  _homeWidgets.notifyListeners();
                },
              );
              if (value == null || !context.mounted) return;
              final prefKey = 'arc_widget_${key}_$id';
              await save(value == 0
                  ? prefs.remove(prefKey)
                  : prefs.setString(prefKey, '$value$unit'));
            } finally {
              _dimensionDraft = null;
              _homeWidgets.notifyListeners();
              if (context.mounted) refresh(() => previewing = false);
            }
          },
        );
      }

      return AlertDialog(
        title: Text('Customize ${_widgetInfo(prefs, id).$1}'),
        content: SizedBox(
          width: 460,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (_styles.containsKey(id))
                choice(
                  id == 'clock' ? 'Watch face' : 'Style',
                  'style',
                  _styles[id]!,
                ),
              choice('Theme', 'theme', _themes.keys.toList()),
              choice('Shape', 'shape', const [
                'Rounded',
                'Square',
                'Pill',
                'Outline radius',
              ]),
              if (_option(prefs, id, 'shape', 'Rounded') == 'Outline radius')
                choice('Corner radius', 'radius', const [
                  '8 dp',
                  '16 dp',
                  '25 dp',
                  '48 dp',
                ]),
              if (id != 'weather') choice('Border', 'border', const [
                'Subtle',
                'Off',
                'Accent',
                'Strong',
              ]),
              dimension('Width (length)', 'width', '%', 12, 100, 33),
              dimension('Height', 'height', ' dp', 110, 600, _defaultWidgetHeight(prefs, id).round()),
              choice('Accent motion', 'motion', const [
                'Off',
                'Soft glow',
                'Focus lift',
              ]),
              choice('Show title', 'title', const ['On', 'Off']),
              choice('Size', 'size', const [
                'Medium',
                'Small',
                'Wide',
                'Large',
              ]),
              if (id == 'photos')
                OutlinedButton(
                  onPressed: (prefs.getStringList(_photoKey) ?? []).isEmpty
                      ? null
                      : () => Navigator.pop(context, true),
                  child: const Text('Play fullscreen slideshow'),
                ),
              if (prefs.containsKey('arc_widget_xy_$id'))
                _WidgetChoice(
                  label: 'Placement',
                  value: 'Custom',
                  onPressed: () async {
                    final reset = await preview(() => editWidgetChoice(
                      context, title: 'Placement', current: false, choices: [false, true],
                      label: (value) => value ? 'Use shelf placement' : 'Custom',
                      alignment: alignment,
                      onPreview: (value) {
                        _placementResetDraft = value ? id : null;
                        _homeWidgets.notifyListeners();
                      },
                    ));
                    if (reset == true && context.mounted) {
                      await save(prefs.remove('arc_widget_xy_$id'));
                    }
                  },
                ),
              if (enabled.length > 1)
                _WidgetChoice(
                  label: 'Position',
                  value: '${enabled.indexOf(id) + 1}',
                  onPressed: () async {
                    List<String> ordered(int index) => [...enabled]
                        ..remove(id)
                        ..insert(index, id);
                    final value = await preview(() => editWidgetChoice(
                      context, title: 'Position', current: enabled.indexOf(id),
                      choices: [for (var i = 0; i < enabled.length; i++) i],
                      label: (value) => '${value + 1}', alignment: alignment,
                      onPreview: (value) {
                        _widgetOrderDraft = ordered(value);
                        _homeWidgets.notifyListeners();
                      },
                    ));
                    if (value != null && context.mounted) {
                      await save(prefs.setStringList(_enabledKey, ordered(value)));
                    }
                  },
                ),
              choice('Shelf alignment', 'alignment', const [
                'Left',
                'Center',
                'Right',
              ], target: 'shelf'),
              if (id == 'clock')
                choice('Time format', 'format', const [
                  'System',
                  '12 hour',
                  '24 hour',
                ]),
              if (id == 'system')
                choice('Metric', 'metric', const [
                  'Overview',
                  'RAM',
                  'Disk used',
                  'Download',
                  'Upload',
                  'Arc CPU',
                ]),
              if (id == 'photos') ...[
                choice('Slide interval', 'interval', const [
                  '12 sec',
                  '6 sec',
                  '30 sec',
                  '60 sec',
                ]),
                choice('Slide order', 'order', const ['In order', 'Shuffle']),
                choice('Transition', 'transition', const [
                  'Crossfade',
                  'Slide',
                  'Zoom',
                  'None',
                ]),
                OutlinedButton(
                  onPressed: () async {
                    await _manageWidgetPhotos(context, prefs);
                    if (context.mounted) refresh(() {});
                  },
                  child: Text(
                    'Manage photos (' +
                        (prefs.getStringList(_photoKey)?.length ?? 0)
                            .toString() +
                        ')',
                  ),
                ),
              ],
              if (id == 'music')
                choice('Catalog', 'catalog', const [
                  'Audius',
                  'Song previews',
                  'Independent releases',
                ]),
              if (id == 'weather') ...[
                choice('Weather animation', 'animation', const ['On', 'Off']),
                choice('Units', 'units', const ['Celsius', 'Fahrenheit']),
                _WidgetChoice(
                  label: 'Location',
                  value: prefs.getString(_cityKey) ?? 'Choose city',
                  onPressed: () async {
                    final place = await showDialog<Map<String, dynamic>>(
                      context: context,
                      builder: (_) => const _WeatherLocation(),
                    );
                    if (place == null) return;
                    await prefs.setString(
                      'arc_weather_place',
                      jsonEncode(place),
                    );
                    await save(prefs.setString(_cityKey, _placeName(place)));
                  },
                ),

              ],
              percent(HomeWidgetAppearance.content, settings.homeWidgetContentOpacity(id),
                  (value) => settings.setHomeWidgetContentOpacity(id, value)),
              percent(HomeWidgetAppearance.background, settings.homeWidgetBackgroundOpacity(id),
                  (value) => settings.setHomeWidgetBackgroundOpacity(id, value)),
              percent(HomeWidgetAppearance.blend, settings.homeWidgetWallpaperBlend(id),
                  (value) => settings.setHomeWidgetWallpaperBlend(id, value)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      );
    },
  ),
  );
}

class _WidgetChoice extends StatelessWidget {
  final String label, value;
  final VoidCallback onPressed;
  const _WidgetChoice({
    required this.label,
    required this.value,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: OutlinedButton(
      onPressed: onPressed,
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Flexible(
            child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    ),
  );
}

Future<Map<String, dynamic>> _weatherJson(Uri uri) async {
  final client = http.Client();
  try {
    final response = await client.get(uri).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200)
      throw HttpException('Weather HTTP ${response.statusCode}');
    return jsonDecode(response.body) as Map<String, dynamic>;
  } finally {
    client.close();
  }
}

Future<List<Map<String, dynamic>>> _places(String query) async {
  final data = await _weatherJson(
    Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': query,
      'count': '6',
      'language': 'en',
    }),
  );
  return (data['results'] as List? ?? []).cast<Map<String, dynamic>>();
}

String _placeName(Map<String, dynamic> place) => [
  place['name'],
  place['admin1'],
  place['country'],
].whereType<String>().toSet().join(', ');

Future<void> chooseScreensaverWeatherLocation(BuildContext context) async {
  final place = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => const _WeatherLocation(),
  );
  if (place == null) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('arc_weather_place', jsonEncode(place));
  await prefs.setString(_cityKey, _placeName(place));
}

Future<void> manageScreensaverPhotos(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  if (context.mounted) await _manageWidgetPhotos(context, prefs);
}

Future<List<String>> screensaverPhotoPaths() async =>
    (await SharedPreferences.getInstance()).getStringList(_photoKey) ?? [];

class ScreensaverWeather extends StatefulWidget {
  const ScreensaverWeather({
    required this.layout,
    required this.animate,
    required this.decoration,
    this.wallpaperAccent,
    this.contentOpacity = 1,
    this.wallpaperBlend = .85,
    super.key,
  });

  final String layout;
  final bool animate;
  final BoxDecoration decoration;
  final Color? wallpaperAccent;
  final double contentOpacity;
  final double wallpaperBlend;

  @override
  State<ScreensaverWeather> createState() => _ScreensaverWeatherState();
}

class _ScreensaverWeatherState extends State<ScreensaverWeather> {
  Timer? _timer;
  int _request = 0;
  Map<String, dynamic>? _forecast;
  String _place = '';
  String _units = 'Celsius';

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _timer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => unawaited(_refresh()),
    );
  }

  @override
  void didUpdateWidget(ScreensaverWeather oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.layout != oldWidget.layout) unawaited(_refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _showCachedForecast(SharedPreferences prefs, String city, String units) {
    if (city.isEmpty) return;
    final saved = prefs.getString('arc_weather_cache');
    if (saved == null) return;
    try {
      final cache = jsonDecode(saved);
      if (cache is! Map || cache['key'] != '$city|$units') return;
      final data = cache['data'];
      if (data is Map<String, dynamic> &&
          (data['current'] as Map?)?['temperature_2m'] is num) {
        _showForecast(
          data,
          cache['name'] as String? ?? city,
          units,
        );
      }
    } on FormatException {
      // An unreadable cache should not prevent a live request.
    } on TypeError {
      // An old cache may have a different structure.
    }
  }

  void _showForecast(
    Map<String, dynamic> data,
    String place,
    String units,
  ) {
    setState(() {
      _forecast = data;
      _place = place;
      _units = units;
    });
  }

  Future<void> _refresh() async {
    final request = ++_request;
    final hourly = widget.layout == 'Hourly forecast';
    final daily = widget.layout == 'Five-day forecast';
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || request != _request) return;
      final city = prefs.getString(_cityKey) ?? '';
      final units = _option(prefs, 'weather', 'units', 'Celsius');
      if (_forecast == null) _showCachedForecast(prefs, city, units);

      final saved = prefs.getString('arc_weather_place');
      Map<String, dynamic>? place;
      if (saved != null) {
        place = jsonDecode(saved) as Map<String, dynamic>;
      } else if (city.isNotEmpty) {
        final matches = await _places(city);
        place = matches.firstOrNull;
      }
      if (place == null || !mounted || request != _request) return;

      final result = await _weatherJson(
        Uri.https('api.open-meteo.com', '/v1/forecast', {
          'latitude': '${place['latitude']}',
          'longitude': '${place['longitude']}',
          'current': 'temperature_2m,apparent_temperature,weather_code,is_day',
          if (hourly) 'hourly': 'temperature_2m,weather_code,is_day',
          if (daily) 'daily': 'temperature_2m_max,temperature_2m_min,weather_code',
          if (hourly || daily) 'forecast_days': daily ? '5' : '2',
          'timezone': 'auto',
          'temperature_unit': units == 'Fahrenheit' ? 'fahrenheit' : 'celsius',
        }),
      );
      if (!mounted || request != _request) return;
      if ((result['current'] as Map?)?['temperature_2m'] is! num) return;
      _showForecast(result, place['name']?.toString() ?? city, units);
    } catch (_) {
      // Keep the last available forecast during a connection failure.
    }
  }

  @override
  Widget build(BuildContext context) {
    final forecast = _forecast;
    if (forecast == null) return const SizedBox.shrink();

    return DecoratedBox(
      decoration: widget.decoration,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: Opacity(
          opacity: widget.contentOpacity,
          child: _ForecastCard(
            wallpaperAccent: widget.wallpaperAccent,
            wallpaperBlend: widget.wallpaperBlend,
            data: forecast,
            place: _place,
            units: _units,
            animate: widget.animate,
            style: switch (widget.layout) {
              'Hourly forecast' => 'Hourly',
              'Five-day forecast' => 'Five days',
              _ => 'Conditions',
            },
          ),
        ),
      ),
    );
  }
}

class _WeatherLocation extends StatefulWidget {
  const _WeatherLocation();
  @override
  State<_WeatherLocation> createState() => _WeatherLocationState();
}

class _WeatherLocationState extends State<_WeatherLocation> {
  final _query = TextEditingController();
  bool _busy = false;
  String? _status;
  List<Map<String, dynamic>> _results = [];
  Future<void> _search() async {
    if (_busy) return;
    final query = _query.text.trim();
    if (query.length < 2) {
      setState(() => _status = 'Enter a city or postal code.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _status = null;
      _results = [];
    });
    try {
      final results = await _places(query);
      if (mounted)
        setState(() {
          _results = results;
          if (results.isEmpty) _status = 'No matching locations.';
        });
    } catch (_) {
      if (mounted)
        setState(
          () => _status =
              'Location search failed. Check the connection and try again.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Weather location'),
    content: SizedBox(
      width: 460,
      child: ListView(
        shrinkWrap: true,
        children: [
          TextField(
            controller: _query,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'City or postal code'),
            onSubmitted: (_) => _search(),
          ),
          OutlinedButton(
            onPressed: _busy ? null : _search,
            child: Text(_busy ? 'Searching…' : 'Search'),
          ),
          if (_status != null) Text(_status!),
          for (var i = 0; i < _results.length; i++)
            TextButton(
              autofocus: i == 0,
              onPressed: () => Navigator.pop(context, _results[i]),
              child: Text(_placeName(_results[i])),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
    ],
  );
}

class _ClockFace extends StatelessWidget {
  final DateTime now;
  final String style, format;
  final Color accent;
  const _ClockFace({
    required this.now,
    required this.style,
    required this.format,
    required this.accent,
  });
  @override
  Widget build(BuildContext context) {
    final time = switch (format) {
      '12 hour' => DateFormat('h:mm a').format(now),
      '24 hour' => DateFormat.Hm().format(now),
      _ => MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(now),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      ),
    };
    if (style == 'Date and time')
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            child: Text(
              time,
              style: TextStyle(
                color: accent,
                fontSize: 27,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Text(
            DateFormat.MMMEd().format(now),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      );
    if (style == 'Analog' || style.endsWith(' Analog')) {
      return SizedBox.square(
        dimension: 94,
        child: CustomPaint(painter: _ClockPainter(now, accent, style)),
      );
    }
    if (style == 'Orbit') {
      return SizedBox(
        width: 105,
        height: 54,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _DigitalOutline(accent, .55)),
            ),
            Text(
              time,
              maxLines: 1,
              style: TextStyle(color: accent, fontSize: 23),
            ),
          ],
        ),
      );
    }
    if (style.endsWith(' Digital')) {
      final color = accent;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black.withValues(
            alpha: style == 'Glass Digital' ? .17 : .28,
          ),
          border: style == 'Glass Digital'
              ? Border.all(color: color.withValues(alpha: .45))
              : null,
          borderRadius: BorderRadius.circular(
            style == 'Glass Digital' ? 15 : 5,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Text(
            time,
            style: TextStyle(
              color: color,
              fontSize: 34,
              fontWeight: style == 'Midnight Digital'
                  ? FontWeight.w300
                  : FontWeight.w600,
              fontFamily: style == 'Mono Digital' ? 'monospace' : null,
              letterSpacing: style == 'Midnight Digital' ? 3.5 : 1.2,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: style == 'Split'
          ? Row(
              children: [
                for (final part in time.split(':'))
                  Container(
                    margin: const EdgeInsets.only(right: 5),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      part,
                      style: TextStyle(
                        color: accent,
                        fontSize: 27,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            )
          : Text(
              style == 'Terminal' ? '> $time' : time,
              style: TextStyle(
                color: accent,
                fontSize: 34,
                fontWeight: FontWeight.w600,
                fontFamily: style == 'Terminal' ? 'monospace' : null,
              ),
            ),
    );
  }
}

class _DigitalOutline extends CustomPainter {
  final Color color;
  final double alpha;
  _DigitalOutline(this.color, this.alpha);
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    ),
    Paint()
      ..color = color.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2,
  );
  @override
  bool shouldRepaint(_DigitalOutline oldDelegate) =>
      oldDelegate.color != color || oldDelegate.alpha != alpha;
}

class _ClockPainter extends CustomPainter {
  final DateTime time;
  final Color accent;
  final String face;
  _ClockPainter(this.time, this.accent, this.face);
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final ink = Paint()..strokeCap = StrokeCap.round;
    final noir = face == 'Noir Analog';
    final obsidian = face == 'Obsidian Analog';
    final halo = face == 'Halo Analog';
    final color = accent;
    Offset point(double turn, double scale) {
      final angle = 2 * math.pi * turn - math.pi / 2;
      return center + Offset(math.cos(angle), math.sin(angle)) * radius * scale;
    }

    if (obsidian || noir)
      canvas.drawCircle(
        center,
        radius * .96,
        ink..color = Colors.black.withValues(alpha: .31),
      );
    if (halo) {
      canvas.drawCircle(
        center,
        radius * .88,
        ink
          ..color = color.withValues(alpha: .28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7,
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius * .88),
        -math.pi / 2,
        time.minute / 60 * 2 * math.pi,
        false,
        ink
          ..color = color
          ..strokeWidth = 2.4,
      );
      ink.style = PaintingStyle.fill;
    }
    for (var i = 0; i < 12; i++) {
      if (noir && i % 3 != 0) continue;
      if (halo) {
        canvas.drawCircle(
          point(i / 12, .74),
          i % 3 == 0 ? 1.6 : 1.0,
          ink..color = color,
        );
      } else {
        canvas.drawLine(
          point(i / 12, obsidian && i % 3 == 0 ? .72 : .82),
          point(i / 12, .93),
          ink
            ..color = color.withValues(alpha: obsidian && i % 3 != 0 ? .55 : 1)
            ..strokeWidth = i % 3 == 0 ? 2.2 : 1.45,
        );
      }
    }
    canvas.drawLine(
      center,
      point((time.hour + time.minute / 60) / 12, .50),
      ink
        ..color = color
        ..strokeWidth = noir ? 4.5 : 3.8,
    );
    canvas.drawLine(
      center,
      point(time.minute / 60, .70),
      ink..strokeWidth = noir ? 2 : 2.4,
    );
    canvas.drawCircle(center, 2.7, ink);
  }

  @override
  bool shouldRepaint(_ClockPainter oldDelegate) =>
      oldDelegate.time.hour != time.hour ||
      oldDelegate.time.minute != time.minute ||
      oldDelegate.face != face ||
      oldDelegate.accent != accent;
}

const _forecastCanvasHeight = 136.0;

bool _showsForecastRow(String style) => style == 'Hourly' || style == 'Five days';

class _ForecastCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final String place, units, style;
  final bool animate;
  final VoidCallback? onEdit;
  final Color? wallpaperAccent;
  final double? wallpaperBlend;
  const _ForecastCard({
    required this.data,
    required this.place,
    required this.units,
    required this.style,
    required this.animate,
    this.onEdit,
    this.wallpaperAccent,
    this.wallpaperBlend,
  });
  @override
  Widget build(BuildContext context) {
    final current = data['current'] as Map;
    final daily = data['daily'] as Map? ?? const {};
    final hourly = data['hourly'] as Map? ?? const {};
    final sky = weatherSky(current['weather_code'], current['is_day']);
    final summary = weatherSkyName(sky);
    String temp(Object? value) => value is num ? '${value.round()}°' : '–';
    final hours = hourly['time'] as List? ?? [];
    final temperatures = hourly['temperature_2m'] as List? ?? [];
    final hourCodes = hourly['weather_code'] as List? ?? [];
    final daylight = hourly['is_day'] as List? ?? [];
    final currentTime = current['time'] as String? ?? '';
    final hourStart = currentTime.length >= 13
        ? currentTime.substring(0, 13)
        : '';
    final from = hours.indexWhere(
      (value) => value is String && value.compareTo(hourStart) >= 0,
    );
    final dates = daily['time'] as List? ?? [];
    final highs = daily['temperature_2m_max'] as List? ?? [];
    final lows = daily['temperature_2m_min'] as List? ?? [];
    final dayCodes = daily['weather_code'] as List? ?? [];
    final unit = units == 'Fahrenheit' ? 'F' : 'C';
    final hourlyMode = style == 'Hourly';
    final dailyMode = style == 'Five days';
    final homeAccent = context.select<WallpaperService?, Color?>((service) => service?.widgetAccent);
    final backgroundAccent = wallpaperAccent ?? homeAccent;
    final blend = wallpaperBlend ??
        context.select<SettingsService?, double>((settings) =>
            (settings?.weatherWallpaperBlend(screensaver: false) ?? 85) / 100);
    final tint = HSLColor.fromColor(weatherSkyTint(sky, backgroundAccent, blend));
    const textShadow = [Shadow(color: Colors.black87, blurRadius: 3, offset: Offset(0, 1))];
    final caption = TextStyle(
      color: tint.withLightness(.80).toColor().withValues(alpha: .90),
      fontSize: 12,
      fontWeight: FontWeight.w600,
      shadows: textShadow,
    );
    Widget forecastLabel(String text, WeatherSky condition) {
      final tone = HSLColor.fromColor(weatherSkyTint(condition, backgroundAccent, blend));
      final labelStyle = TextStyle(
        color: tone.withLightness(.83).toColor().withValues(alpha: .92),
        fontSize: 12,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
        shadows: const [],
      );
      final labelEdge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round
        ..color = tone.withLightness(.10).toColor();
      final edgeStyle = TextStyle(
        foreground: labelEdge,
        fontSize: labelStyle.fontSize,
        fontWeight: labelStyle.fontWeight,
        fontFeatures: labelStyle.fontFeatures,
        shadows: const [],
      );
      return Stack(
        clipBehavior: Clip.none,
        children: [
          ExcludeSemantics(child: Text(text, style: edgeStyle, maxLines: 1,
            overflow: TextOverflow.ellipsis)),
          Text(text, style: labelStyle, maxLines: 1,
            overflow: TextOverflow.ellipsis),
        ],
      );
    }
    Widget item(
      String label,
      String value,
      WeatherSky sky, {
      int? hourOffset,
    }) => Expanded(
          child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          forecastLabel(label, sky),
          LayoutBuilder(
            builder: (context, constraints) => WeatherGlyph(
              sky,
              size: math.min(
                constraints.maxWidth,
                hourOffset == null ? 38.0 : 44.0,
              ),
              animated: hourOffset != null,
              wallpaperAccent: backgroundAccent,
              wallpaperBlend: blend,
              phaseOffset: (hourOffset ?? 0) * 0.17,
            ),
          ),
          forecastLabel(value, sky),
        ],
      ),
    );
    return WeatherIconMotion(
      enabled: animate,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              WeatherGlyph(
                sky,
                wallpaperAccent: backgroundAccent,
                wallpaperBlend: blend,
                size: hourlyMode || dailyMode
                    ? 58
                    : (style == 'Minimal' ? 48 : 70),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    WeatherSourceHeading(
                      onDoubleTap: onEdit,
                      child: Text(
                        place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: caption,
                      ),
                    ),
                    Text(
                      "${temp(current['temperature_2m'])}$unit",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tint.withLightness(.90).toColor().withValues(alpha: .94),
                        fontSize: style == 'Minimal' ? 24 : 30,
                        height: 1.06,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        shadows: textShadow,
                      ),
                    ),
                    Text(
                      style == 'Details'
                          ? "$summary · ${current['relative_humidity_2m'] ?? '–'}% humidity · Wind ${current['wind_speed_10m'] ?? '–'} km/h"
                          : style == 'Minimal' || hourlyMode || dailyMode
                          ? summary
                          : "$summary · Feels ${temp(current['apparent_temperature'])}$unit",
                      maxLines: style == 'Details' ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: caption,
                    ),
                  ],
                ),
              ),

            ],
          ),
          if (hourlyMode || dailyMode) const SizedBox(height: 8),
          if (hourlyMode)
            if (from < 0)
              const Text('Hourly data unavailable')
            else
              Row(
                children: [
                  for (
                    var i = from;
                    i <
                        math.min(
                          from + 6,
                          math.min(hours.length, temperatures.length),
                        );
                    i++
                  )
                    item(
                      DateFormat.Hm().format(
                        DateTime.parse(hours[i] as String),
                      ),
                      temp(temperatures[i]),
                      weatherSky(
                        i < hourCodes.length ? hourCodes[i] : null,
                        i < daylight.length ? daylight[i] : null,
                      ),
                      hourOffset: i - from + 1,
                    ),
                ],
              )
          else if (dailyMode)
            Row(
              children: [
                for (
                  var i = 0;
                  i <
                      math.min(
                        dates.length,
                        math.min(highs.length, lows.length),
                      );
                  i++
                )
                  item(
                    DateFormat.E().format(DateTime.parse(dates[i] as String)),
                    '${temp(highs[i])}/${temp(lows[i])}',
                    weatherSky(i < dayCodes.length ? dayCodes[i] : null, 1),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

Future<List<Map<String, String>>> _deezerTracks(String input) async {
  final data = await _archiveJson(
    Uri.https('api.deezer.com', '/search', {'q': input, 'limit': '28'}),
  );
  if (data['error'] != null)
    throw const HttpException('Deezer catalog unavailable');
  final ids = <String>{};
  return [
    for (final track in (data['data'] as List).whereType<Map>())
      if (track['preview'] case final String url)
        if (Uri.tryParse(url) case final Uri uri)
          if (uri.scheme == 'https' &&
              (uri.host == 'dzcdn.net' || uri.host.endsWith('.dzcdn.net')) &&
              ids.add(
                '${track['title']}|${(track['artist'] as Map?)?['name']}',
              ))
            {
              'url': url,
              'title': track['title'].toString(),
              'artist': (track['artist'] as Map?)?['name']?.toString() ?? '',
              'source': 'Deezer preview',
            },
  ];
}

Future<void> _addWidgetPhotos(
  BuildContext context,
  SharedPreferences prefs,
) async {
  try {
    final result = await _platform.invokeMapMethod<String, dynamic>(
      'arcWidgetPickPhotos',
    );
    if (result == null) return;
    final choices = (result['photos'] as List).cast<Map>();
    final files = prefs.getStringList(_photoKey) ?? [];
    for (final choice in choices) {
      final path = choice['path'] as String;
      await prefs.setString('arc_photo_name_$path', choice['name'] as String);
      files.add(path);
    }
    if (choices.isNotEmpty)
      await _saveWidget(prefs.setStringList(_photoKey, files));
    if (context.mounted && (result['failed'] as int) > 0) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(
            "Imported ${choices.length}. Couldn't open ${result['failed']} selected photos.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  } on PlatformException catch (error) {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(error.message ?? 'Could not open the photo picker.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

Future<void> _manageWidgetPhotos(
  BuildContext context,
  SharedPreferences prefs,
) => showDialog<void>(
  context: context,
  builder: (context) => StatefulBuilder(
    builder: (context, refresh) {
      final files = prefs.getStringList(_photoKey) ?? [];
      return AlertDialog(
        title: const Text('Slideshow photos'),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (files.isEmpty) const Text('Add photos to start a slideshow.'),
              for (var i = 0; i < files.length; i++)
                ListTile(
                  leading: Image.file(
                    File(files[i]),
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    cacheWidth: 96,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.broken_image_outlined),
                  ),
                  title: Text(
                    prefs.getString('arc_photo_name_${files[i]}') ??
                        'Photo ${i + 1}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove photo',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () async {
                      final path = files[i];
                      final remaining = [...files]..removeAt(i);
                      if (await prefs.setStringList(_photoKey, remaining)) {
                        await prefs.remove('arc_photo_name_$path');
                        _homeWidgets.notifyListeners();
                        try {
                          await File(path).delete();
                        } on FileSystemException {}
                      }
                      if (context.mounted) refresh(() {});
                    },
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await _addWidgetPhotos(context, prefs);
              if (context.mounted) refresh(() {});
            },
            child: const Text('Add photos'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      );
    },
  ),
);

Future<Map<String, dynamic>> _archiveJson(Uri uri) async {
  final response = await http.get(uri).timeout(const Duration(seconds: 12));
  if (response.statusCode != 200)
    throw HttpException('Music catalog HTTP ${response.statusCode}');
  return jsonDecode(response.body) as Map<String, dynamic>;
}

Future<List<Map<String, String>>> _archiveTracks(String input) async {
  final query = input
      .replaceAll(RegExp(r'[^a-zA-Z0-9 \u0080-\uFFFF-]'), ' ')
      .trim();
  if (query.isEmpty) return [];
  final search = await _archiveJson(
    Uri.https('archive.org', '/advancedsearch.php', {
      'q':
          'collection:netlabels AND mediatype:audio AND licenseurl:*creativecommons* AND "$query"',
      'fl[]': ['identifier', 'title', 'creator'],
      'rows': '7',
      'output': 'json',
    }),
  );
  final docs = (search['response'] as Map)['docs'] as List;
  final releases = await Future.wait(
    docs.map((doc) async {
      final id = doc['identifier'];
      if (id is! String || id.isEmpty) return <Map<String, String>>[];
      try {
        final data = await _archiveJson(
          Uri(
            scheme: 'https',
            host: 'archive.org',
            pathSegments: ['metadata', id],
          ),
        );
        final files = (data['files'] as List)
            .whereType<Map>()
            .where(
              (file) =>
                  file['name'] is String &&
                  (file['name'] as String).toLowerCase().endsWith('.mp3') &&
                  file['private'] != 'true',
            )
            .take(5);
        final creator = doc['creator'];
        return files.map((file) {
          final name = file['name'] as String;
          return <String, String>{
            'title':
                file['title']?.toString() ??
                name.substring(0, name.length - 4).replaceAll('_', ' '),
            'artist': creator is List
                ? creator.join(', ')
                : creator?.toString() ?? doc['title'].toString(),
            'url': Uri(
              scheme: 'https',
              host: 'archive.org',
              pathSegments: ['download', id, ...name.split('/')],
            ).toString(),
          };
        }).toList();
      } catch (_) {
        return <Map<String, String>>[];
      }
    }),
  );
  return releases.expand((tracks) => tracks).take(30).toList();
}

class _FullscreenPhotos extends StatefulWidget {
  final List<String> photos;
  final int initial, seconds;
  final bool shuffle;
  final String transition;
  const _FullscreenPhotos({
    required this.photos,
    required this.initial,
    required this.seconds,
    required this.shuffle,
    required this.transition,
  });
  @override
  State<_FullscreenPhotos> createState() => _FullscreenPhotosState();
}

class _FullscreenPhotosState extends State<_FullscreenPhotos> {
  late int _index = widget.initial;
  Timer? _timer;
  final _random = math.Random();
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(Duration(seconds: widget.seconds), (_) {
      _step(
        widget.shuffle && widget.photos.length > 1
            ? 1 + _random.nextInt(widget.photos.length - 1)
            : 1,
      );
    });
  }

  void _step(int change) =>
      setState(() => _index = (_index + change) % widget.photos.length);
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          _step(-1);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
          _step(1);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.escape ||
            event.logicalKey == LogicalKeyboardKey.goBack) {
          Navigator.pop(context);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: SizedBox.expand(
        child: AnimatedSwitcher(
          duration:
              widget.transition == 'None' ||
                  MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 500),
          layoutBuilder: (current, previous) => Stack(
            fit: StackFit.expand,
            children: [...previous, if (current != null) current],
          ),
          transitionBuilder: (child, animation) =>
              _photoTransition(widget.transition, child, animation),
          child: Image.file(
            File(widget.photos[_index]),
            key: ValueKey(widget.photos[_index]),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                const Center(child: Text('Photo unavailable')),
          ),
        ),
      ),
    ),
  );
}

Widget _photoTransition(
  String transition,
  Widget child,
  Animation<double> animation,
) {
  final fade = FadeTransition(opacity: animation, child: child);
  return switch (transition) {
    'Slide' => SlideTransition(
      position: animation.drive(
        Tween(begin: const Offset(.12, 0), end: Offset.zero),
      ),
      child: fade,
    ),
    'Zoom' => ScaleTransition(
      scale: animation.drive(Tween(begin: .92, end: 1.0)),
      child: fade,
    ),
    _ => fade,
  };
}

const _metricLabels = {
  'ram': 'RAM',
  'disk': 'Disk used',
  'download': 'Download',
  'upload': 'Upload',
  'launcherCpu': 'Arc CPU',
};

bool _isRate(String metric) => metric == 'download' || metric == 'upload';
String _metricValue(String metric, double value) {
  if (!_isRate(metric)) return '${(value * 100).round()}%';
  if (value >= 1048576) return '${(value / 1048576).toStringAsFixed(1)} MB/s';
  return '${(value / 1024).toStringAsFixed(1)} KB/s';
}

class _HistoryLine extends CustomPainter {
  final List<double> samples;
  final Color color;
  _HistoryLine(this.samples, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty) return;
    final path = Path();
    final step = size.width / math.max(1, samples.length - 1);
    for (var i = 0; i < samples.length; i++) {
      final y = 2 + (size.height - 4) * (1 - samples[i]);
      if (i == 0) {
        path.moveTo(0, y);
      } else {
        path.lineTo(i * step, y);
      }
    }
    if (samples.length == 1) path.relativeLineTo(size.width, 0);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_HistoryLine oldDelegate) => true;
}

class HomeWidgetShelf extends StatefulWidget {
  final double minimumHeight;
  final VoidCallback onFocused;
  final ValueChanged<bool> onPlacementChanged;
  final Widget Function(double reservedHeight) buildContent;
  const HomeWidgetShelf({
    super.key,
    required this.minimumHeight,
    required this.onFocused,
    required this.onPlacementChanged,
    required this.buildContent,
  });

  @override
  State<HomeWidgetShelf> createState() => _HomeWidgetShelfState();
}

Future<List<Map<String, String>>> _audiusTracks(String input) async {
  final data = await _archiveJson(
    Uri.https('api.audius.co', '/v1/tracks/search', {
      'query': input,
      'limit': '28',
      'app_name': 'ArcLauncher',
    }),
  );
  return [
    for (final track in (data['data'] as List).whereType<Map>())
      if (track['id'] case final String id)
        if (track['is_streamable'] == true &&
            track['is_stream_gated'] != true &&
            (track['duration'] as num? ?? 0) > 0)
          {
            'title': track['title'].toString(),
            'artist': (track['user'] as Map?)?['name']?.toString() ?? '',
            'source': 'Audius',
            'url': Uri.https('api.audius.co', '/v1/tracks/$id/stream', {
              'app_name': 'ArcLauncher',
            }).toString(),
          },
  ];
}

class _CardSlot {
  final String id;
  final Size size;
  const _CardSlot(this.id, this.size);
}

class _WidgetPlacement {
  final SharedPreferences prefs;
  final String id;
  Size travel;
  Offset position;
  bool confirmPressed = false;
  _WidgetPlacement(this.prefs, this.id, this.travel, this.position);

  void step(double x, double y) {
    final middle = travel.width / 2;
    final nextX = (position.dx + x).clamp(0.0, travel.width);
    final crossesMiddle = (position.dx < middle && nextX > middle) ||
        (position.dx > middle && nextX < middle);
    position = Offset(
      crossesMiddle ? middle : nextX,
      (position.dy + y).clamp(0.0, travel.height),
    );
  }

  void fit(Size available) {
    if (available == travel) return;
    position = Offset(
      position.dx.clamp(0.0, available.width),
      position.dy.clamp(0.0, available.height),
    );
    travel = available;
  }

  Future<bool> save() => prefs.setStringList('arc_widget_xy_$id', [
    (travel.width == 0 ? 0 : position.dx / travel.width).toString(),
    (travel.height == 0 ? 0 : position.dy / travel.height).toString(),
    'screen',
  ]);
}

class _PlacementGrid extends CustomPainter {
  const _PlacementGrid(this.position, this.travel);

  final Offset position;
  final Size travel;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = Colors.white24;
    for (var i = 1; i < 8; i++) {
      final column = size.width * i / 8;
      canvas.drawLine(Offset(column, 0), Offset(column, size.height), grid);
    }
    for (var i = 1; i < 4; i++) {
      final row = size.height * i / 4;
      canvas.drawLine(Offset(0, row), Offset(size.width, row), grid);
    }
    for (var i = 0; i < 3; i++) {
      final column = 1 + (size.width - 2) * i / 2;
      final aligned = (position.dx - travel.width * i / 2).abs() < .5;
      final guide = Paint()
        ..color = aligned ? const Color(0xFF69F0AE) : Colors.white54
        ..strokeWidth = aligned ? 3 : 1;
      canvas.drawLine(Offset(column, 0), Offset(column, size.height), guide);
      final row = 1 + (size.height - 2) * i / 2;
      final verticallyAligned = (position.dy - travel.height * i / 2).abs() < .5;
      final horizontalGuide = Paint()
        ..color = verticallyAligned ? const Color(0xFF69F0AE) : Colors.white54
        ..strokeWidth = verticallyAligned ? 3 : 1;
      canvas.drawLine(Offset(0, row), Offset(size.width, row), horizontalGuide);
    }
  }

  @override
  bool shouldRepaint(_PlacementGrid oldDelegate) =>
      oldDelegate.position != position || oldDelegate.travel != travel;
}

Offset _placedOffset(
  SharedPreferences prefs,
  String id,
  Size travel,
  Size legacyTravel,
  Offset legacyOrigin,
  Offset fallback,
) {
  final value = _placementResetDraft == id ? null : prefs.getStringList('arc_widget_xy_$id');
  if (value == null || value.length < 2) {
    return Offset(fallback.dx.clamp(0.0, travel.width), fallback.dy.clamp(0.0, travel.height));
  }
  final x = double.tryParse(value[0]);
  final y = double.tryParse(value[1]);
  if (x == null || y == null || !x.isFinite || !y.isFinite) return fallback;
  final isFullScreen = value.length == 3 && value[2] == 'screen';
  final area = isFullScreen ? travel : legacyTravel;
  final origin = isFullScreen ? Offset.zero : legacyOrigin;
  return Offset(
    (origin.dx + x.clamp(0, 1) * area.width).clamp(0.0, travel.width),
    (origin.dy + y.clamp(0, 1) * area.height).clamp(0.0, travel.height),
  );
}

class _HomeWidgetShelfState extends State<HomeWidgetShelf> {
  final _prefs = SharedPreferences.getInstance();
  _WidgetPlacement? _placement;

  @override
  void dispose() {
    if (_placement != null) widget.onPlacementChanged(false);
    super.dispose();
  }

  void _setPlacement(_WidgetPlacement? placement) {
    setState(() => _placement = placement);
    widget.onPlacementChanged(placement != null);
  }

  Widget _underlay(double topInset, double height) => Padding(
    padding: EdgeInsets.only(top: topInset),
    child: widget.buildContent(height),
  );

  Widget _positionedCard(
    SharedPreferences prefs,
    _CardSlot card,
    double width,
    double height,
    double legacyHeight,
    Offset legacyOrigin,
    Offset fallback,
  ) {
    final id = card.id;
    final travel = Size(
      math.max(0, width - card.size.width),
      math.max(0, height - card.size.height),
    );
    final moving = _placement?.id == id;
    if (moving) _placement!.fit(travel);
    final location = moving
        ? _placement!.position
        : _placedOffset(
            prefs, id, travel,
            Size(math.max(0, width - 48 - card.size.width), math.max(0, legacyHeight - card.size.height)),
            legacyOrigin, fallback,
          );
    return Positioned(
      key: ValueKey(id),
      left: location.dx,
      top: location.dy,
      width: card.size.width,
      height: card.size.height,
      child: _WidgetCard(
        id: id,
        prefs: prefs,
        onFocused: widget.onFocused,
        city: prefs.getString(_cityKey) ?? '',
        photos: prefs.getStringList(_photoKey) ?? [],
        moving: moving,
        onStartMove: () => _setPlacement(
          _WidgetPlacement(prefs, id, travel, location),
        ),
        onMoveKey: _handleMoveKey,
      ),
    );
  }

  KeyEventResult _handleMoveKey(KeyEvent event) {
    final placement = _placement;
    if (placement == null) return KeyEventResult.ignored;
    final confirm = const [
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.numpadEnter,
      LogicalKeyboardKey.gameButtonA,
    ].contains(event.logicalKey);
    if (confirm && event is KeyDownEvent) placement.confirmPressed = true;
    if (event is KeyUpEvent) {
      if (confirm && placement.confirmPressed) {
        unawaited(_saveWidget(placement.save()));
        _setPlacement(null);
      }
      return KeyEventResult.handled;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        setState(() => placement.step(-16, 0));
      case LogicalKeyboardKey.arrowRight:
        setState(() => placement.step(16, 0));
      case LogicalKeyboardKey.arrowUp:
        setState(() => placement.step(0, -16));
      case LogicalKeyboardKey.arrowDown:
        setState(() => placement.step(0, 16));
      case LogicalKeyboardKey.escape:
      case LogicalKeyboardKey.goBack:
        _setPlacement(null);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _prefs,
    builder: (context, snapshot) {
      final prefs = snapshot.data;
      final topInset = MediaQuery.paddingOf(context).top;
      if (prefs == null) return _underlay(topInset, widget.minimumHeight);
      return ListenableBuilder(
        listenable: _homeWidgets,
        builder: (context, _) {
          final enabled = (_widgetOrderDraft ?? prefs.getStringList(_enabledKey) ?? [])
              .where((id) => _catalog.containsKey(id) || _isInstalledWidget(id))
              .toList();
          if (enabled.isEmpty) return _underlay(topInset, widget.minimumHeight);
          return LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 780
                  ? 3
                  : constraints.maxWidth >= 480
                  ? 2
                  : 1;
              final available = math.max(0.0, constraints.maxWidth - 48);
              final width = (available - (columns - 1) * 12) / columns;
              final cards = <_CardSlot>[
                for (final id in enabled)
                  _CardSlot(
                    id,
                    Size(
                      _customWidgetWidth(prefs, id, available) ??
                          (_isInstalledWidget(id)
                              ? math.min(
                                  available,
                                  math.max(
                                    width,
                                    (prefs.getInt('arc_installed_width_$id') ??
                                            0) +
                                        24,
                                  ),
                                )
                              : null) ??
                          switch (_option(prefs, id, 'size', 'Medium')) {
                            'Small' => math.min(
                              available,
                              math.max(195, width * .75),
                            ),
                            'Wide' ||
                            'Large' => math.min(available, width * 1.65),
                            _ => width,
                          },
                      math.min(constraints.maxHeight, _customWidgetHeight(prefs, id) ??
                          (_isInstalledWidget(id)
                              ? math
                                    .max(
                                      145,
                                      (prefs.getInt(
                                                'arc_installed_height_$id',
                                              ) ??
                                              0) +
                                          49,
                                    )
                                    .toDouble()
                              : null) ??
                          _defaultWidgetHeight(prefs, id)),
                    ),
                  ),
              ];
              final rows = <List<_CardSlot>>[[]];
              double occupied = 0;
              for (final card in cards) {
                if (rows.last.isNotEmpty &&
                    occupied + 12 + card.size.width > available + .001) {
                  rows.add([]);
                  occupied = 0;
                }
                if (rows.last.isNotEmpty) occupied += 12;
                rows.last.add(card);
                occupied += card.size.width;
              }
              final defaults = <String, Offset>{};
              final origin = Offset(24, topInset + 6);
              double top = 0;
              final alignment = _option(prefs, 'shelf', 'alignment', 'Left');
              for (final row in rows) {
                final total =
                    row.fold<double>(0, (sum, card) => sum + card.size.width) +
                    12 * (row.length - 1);
                double left = switch (alignment) {
                  'Center' => (available - total) / 2,
                  'Right' => available - total,
                  _ => 0,
                };
                for (final card in row) {
                  defaults[card.id] = origin + Offset(left, top);
                  left += card.size.width + 12;
                }
                top +=
                    row.fold<double>(
                      0,
                      (height, card) => math.max(height, card.size.height),
                    ) +
                    12;
              }
              final legacyHeight = math.max(top - 12, widget.minimumHeight - 18);
              final selected = _placement?.id;
              final paintOrder = [
                ...cards.where((card) => card.id != selected),
                ...cards.where((card) => card.id == selected),
              ];
              return PopScope(
                canPop: selected == null,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop && selected != null)
                    _setPlacement(null);
                },
                child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _underlay(topInset, legacyHeight + 18),
                        for (final card in paintOrder)
                          _positionedCard(
                            prefs,
                            card,
                            constraints.maxWidth,
                            constraints.maxHeight,
                            legacyHeight,
                            origin,
                            defaults[card.id]!,
                          ),
                        if (_placement case final placement?)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _PlacementGrid(placement.position, placement.travel),
                              ),
                            ),
                          ),
                        if (selected != null)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: IgnorePointer(
                              child: Center(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.black87,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 6,
                                    ),
                                    child: Text(
                                      'D-pad moves widget  ·  OK saves  ·  Back cancels',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                ),
              );
            },
          );
        },
      );
    },
  );
}

double? _customWidgetWidth(
  SharedPreferences prefs,
  String id,
  double available,
) {
  final percent = double.tryParse(
    _option(prefs, id, 'width', '').replaceAll('%', ''),
  );
  return percent == null
      ? null
      : math.min(available, math.max(195, available * percent / 100));
}

double? _customWidgetHeight(SharedPreferences prefs, String id) =>
    double.tryParse(_option(prefs, id, 'height', '').split(' ').first);

double _defaultWidgetHeight(SharedPreferences prefs, String id) {
  if (_option(prefs, id, 'size', 'Medium') == 'Large') return 204;
  if (id == 'weather' && _showsForecastRow(_option(prefs, id, 'style', ''))) {
    return 184;
  }
  return 145;
}

class _WidgetCard extends StatefulWidget {
  final String id;
  final SharedPreferences prefs;
  final bool moving;
  final VoidCallback onStartMove;
  final KeyEventResult Function(KeyEvent) onMoveKey;
  final VoidCallback onFocused;
  final String city;
  final List<String> photos;
  const _WidgetCard({
    super.key,
    required this.id,
    required this.prefs,
    required this.moving,
    required this.onStartMove,
    required this.onMoveKey,
    required this.onFocused,
    required this.city,
    required this.photos,
  });

  @override
  State<_WidgetCard> createState() => _WidgetCardState();
}

class _WidgetCardState extends State<_WidgetCard> {
  Timer? _timer, _hold, _tap;
  bool _secondTap = false;
  bool _focused = false, _editing = false, _readingMusic = false, _held = false;
  Map<String, dynamic> _music = {};
  final _random = math.Random();
  int _weatherRequest = 0;
  Map<String, dynamic>? _forecast;
  String _place = '';
  String get _style => _option(
    widget.prefs,
    widget.id,
    'style',
    _styles[widget.id]?.first ?? '',
  );
  late String _units;
  bool _sampling = false;
  int _photo = 0, _photoElapsed = 0;
  String _weather = 'Loading weather…';

  late final FocusNode _cardFocus = FocusNode(
    debugLabel: 'Widget ' + widget.id,
  );
  final FocusNode _searchFocus = FocusNode();
  final TextEditingController _songQuery = TextEditingController();
  bool _searching = false, _showSearch = false;
  String? _searchMessage;
  int _searchRequest = 0;
  List<Map<String, String>> _tracks = [];
  final _history = <String, List<double>>{};
  bool _fullscreen = false;

  @override
  void initState() {
    super.initState();
    _units = _option(widget.prefs, widget.id, 'units', 'Celsius');
    unawaited(_refresh());
    final seconds = switch (widget.id) {
      'weather' => 900,
      'photos' => 6,
      'system' => 1,
      'music' => 2,
      _ => _isInstalledWidget(widget.id) ? 0 : 15,
    };
    if (seconds > 0)
      _timer = Timer.periodic(
        Duration(seconds: seconds),
        (_) => unawaited(_refresh()),
      );
  }

  @override
  void didUpdateWidget(covariant _WidgetCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final units = _option(widget.prefs, widget.id, 'units', 'Celsius');
    if (widget.id == 'weather' &&
        (widget.city != oldWidget.city || units != _units)) {
      _units = units;
      _forecast = null;
      _weather = 'Loading weather…';
      unawaited(_refresh());
    }
  }

  @override
  void dispose() {
    _cardFocus.dispose();
    _songQuery.dispose();
    _searchFocus.dispose();
    _timer?.cancel();
    _hold?.cancel();
    _tap?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (widget.id == 'weather') {
      final request = ++_weatherRequest;
      final city = widget.city;
      if (city.isEmpty) {
        setState(() => _weather = 'Choose a city');
        return;
      }
      final identity = '$city|$_units';
      const cacheKey = 'arc_weather_cache';
      try {
        if (_forecast == null) {
          final saved = widget.prefs.getString(cacheKey);
          if (saved != null) {
            final cache = jsonDecode(saved) as Map;
            if (cache['key'] == identity &&
                cache['data'] is Map<String, dynamic>) {
              setState(() {
                _forecast = cache['data'] as Map<String, dynamic>;
                _place = cache['name'] as String;
              });
            }
          }
        }
        final location = widget.prefs.getString('arc_weather_place');
        final chosen = location == null
            ? null
            : jsonDecode(location) as Map<String, dynamic>;
        final places = chosen != null && _placeName(chosen) == city
            ? [chosen]
            : await _places(city);
        if (!mounted || request != _weatherRequest) return;
        if (places.isEmpty) {
          setState(
            () => _weather =
                'City not found',
          );
          return;
        }
        final place = places.first;
        final result = await _weatherJson(
          Uri.https('api.open-meteo.com', '/v1/forecast', {
            'latitude': '${place['latitude']}',
            'longitude': '${place['longitude']}',
            'current':
                'temperature_2m,apparent_temperature,weather_code,relative_humidity_2m,wind_speed_10m,is_day',
            'hourly': 'temperature_2m,weather_code,is_day',
            'daily': 'temperature_2m_max,temperature_2m_min,weather_code',
            'forecast_days': '5',
            'timezone': 'auto',
            'temperature_unit': _units == 'Fahrenheit'
                ? 'fahrenheit'
                : 'celsius',
          }),
        );
        if (result['current'] is! Map || result['daily'] is! Map)
          throw const FormatException('Incomplete forecast');
        if (!mounted || request != _weatherRequest) return;
        setState(() {
          _forecast = result;
          _place = '${place['name']}';
        });
        await widget.prefs.setString(
          cacheKey,
          jsonEncode({'key': identity, 'data': result, 'name': _place}),
        );
      } catch (_) {
        if (mounted && request == _weatherRequest)
          setState(() {
            _weather = 'Weather unavailable';
          });
      }
    } else if (widget.id == 'music') {
      await _refreshMusic();
    } else if (widget.id == 'system') {
      if (_sampling) return;
      _sampling = true;
      try {
        final stats = await _platform.invokeMapMethod<String, num>(
          'arcWidgetStats',
        );
        if (mounted && stats != null)
          setState(() {
            for (final sample in stats.entries) {
              final series = _history.putIfAbsent(sample.key, () => []);
              series.add(sample.value.toDouble());
              if (series.length > 36) series.removeAt(0);
            }
          });
      } on PlatformException {
        // Keep the previous chart when a sample is unavailable.
      } finally {
        _sampling = false;
      }
    } else if (mounted) {
      setState(() {
        if (widget.id == 'photos' &&
            widget.photos.isNotEmpty &&
            _style != 'Still') {
          final interval =
              int.tryParse(
                _option(
                  widget.prefs,
                  'photos',
                  'interval',
                  '12 sec',
                ).split(' ').first,
              ) ??
              12;
          _photoElapsed += 6;
          if (_photoElapsed >= interval) {
            _photoElapsed -= interval;
            final length = widget.photos.length;
            final step =
                _option(widget.prefs, 'photos', 'order', 'In order') ==
                        'Shuffle' &&
                    length > 1
                ? 1 + _random.nextInt(length - 1)
                : 1;
            _photo = (_photo + step) % length;
          }
        }
      });
    }
  }

  Future<void> _openEditor() async {
    if (!mounted || _editing) return;
    _editing = true;
    try {
      final fullscreen = await _editWidget(context, widget.prefs, widget.id);
      if (fullscreen == true && mounted && widget.id == 'photos') {
        await _showFullscreenPhotos();
      }
      if (mounted && widget.id == 'weather') unawaited(_refresh());
    } finally {
      _editing = false;
    }
  }

  void _startMoving() {
    if (_held) return;
    _held = true;
    _hold?.cancel();
    _tap?.cancel();
    _secondTap = false;
    _cardFocus.requestFocus();
    widget.onStartMove();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (widget.moving) return widget.onMoveKey(event);

    if (!node.hasPrimaryFocus ||
        !const [
          LogicalKeyboardKey.select,
          LogicalKeyboardKey.enter,
          LogicalKeyboardKey.numpadEnter,
          LogicalKeyboardKey.gameButtonA,
          LogicalKeyboardKey.space,
        ].contains(event.logicalKey))
      return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      _held = false;
      _secondTap = _tap?.isActive ?? false;
      _tap?.cancel();
      _hold?.cancel();
      _hold = Timer(const Duration(milliseconds: 500), _startMoving);
    } else if (event is KeyRepeatEvent) {
      _startMoving();
    } else if (event is KeyUpEvent) {
      _hold?.cancel();
      if (!_held && _secondTap) {
        _secondTap = false;
        unawaited(_openEditor());
      } else if (!_held) {
        _tap = Timer(const Duration(milliseconds: 420), () {
          if (mounted && _cardFocus.hasPrimaryFocus && widget.id == 'music')
            _openSearch();
        });
      }
    }
    return KeyEventResult.handled;
  }

  Future<void> _refreshMusic() async {
    if (_readingMusic) return;
    _readingMusic = true;
    try {
      final data = await _platform.invokeMapMethod<String, dynamic>(
        'arcWidgetMediaState',
      );
      if (mounted && data != null) setState(() => _music = data);
    } on PlatformException {
      // Keep the last readable session while the player reloads.
    } finally {
      _readingMusic = false;
    }
  }

  Future<void> _mediaAction(String action) async {
    try {
      await _platform.invokeMethod<bool>('arcWidgetMedia', action);
      if (mounted) await _refreshMusic();
    } on PlatformException {
      if (mounted)
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Could not send playback control.')),
        );
    }
  }

  Widget _mediaButton(String label, IconData icon, String action) => IconButton(
    tooltip: label,
    onPressed: _music['active'] != true || _music[action] == false
        ? null
        : () => _mediaAction(action),
    icon: Icon(icon),
  );

  void _openSearch() {
    if (_showSearch) return;
    setState(() => _showSearch = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _showSearch) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    ++_searchRequest;
    setState(() {
      _showSearch = false;
      _searching = false;
    });
    _cardFocus.requestFocus();
  }

  Future<void> _searchSongs() async {
    final query = _songQuery.text.trim();
    if (query.length < 2 || _searching) return;
    final catalog = _option(widget.prefs, widget.id, 'catalog', 'Audius');
    final current = ++_searchRequest;
    setState(() {
      _searching = true;
      _searchMessage = null;
      _tracks = [];
    });
    try {
      final previews = catalog == 'Song previews';
      final results = switch (catalog) {
        'Song previews' => await _deezerTracks(query),
        'Independent releases' => await _archiveTracks(query),
        _ => await _audiusTracks(query),
      };
      if (!mounted || current != _searchRequest) return;
      setState(() {
        _tracks = results;
        if (results.isEmpty)
          _searchMessage = previews
              ? 'No song previews found.'
              : 'No streamable tracks found.';
      });
    } catch (_) {
      if (mounted && current == _searchRequest)
        setState(() => _searchMessage = 'Search failed. Try again.');
    } finally {
      if (mounted && current == _searchRequest)
        setState(() => _searching = false);
    }
  }

  Future<void> _playTrack(int index) async {
    try {
      await _platform.invokeMethod<void>('arcWidgetStream', {
        'tracks': _tracks,
        'index': index,
      });
      if (mounted) {
        _closeSearch();
        await _refreshMusic();
      }
    } on PlatformException {
      if (mounted)
        setState(() => _searchMessage = 'Could not start this stream.');
    }
  }

  Widget _searchContent() => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _songQuery,
              focusNode: _searchFocus,
              onSubmitted: (_) => _searchSongs(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                labelText: switch (_option(
                  widget.prefs,
                  widget.id,
                  'catalog',
                  'Audius',
                )) {
                  'Song previews' => 'Deezer · song previews',
                  'Independent releases' => 'Search Archive music',
                  _ => 'Audius · full audio',
                },
              ),
            ),
          ),
          IconButton(
            onPressed: _searching ? null : _searchSongs,
            tooltip: 'Search tracks',
            icon: const Icon(Icons.search),
          ),
          IconButton(
            onPressed: _closeSearch,
            tooltip: 'Close song search',
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      Expanded(
        child: _searching
            ? const Center(child: Text('Searching…'))
            : _searchMessage != null
            ? Center(child: Text(_searchMessage!))
            : ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: _tracks.length,
                itemBuilder: (context, index) => Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _playTrack(index),
                    child: Text(
                      _tracks[index]['title']! +
                          ' · ' +
                          _tracks[index]['artist']!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
      ),
    ],
  );

  Future<void> _showFullscreenPhotos() async {
    if (_fullscreen || widget.photos.isEmpty || !mounted) return;
    _fullscreen = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _FullscreenPhotos(
            photos: List.of(widget.photos),
            initial: _style == 'Still' ? 0 : _photo % widget.photos.length,
            seconds:
                int.tryParse(
                  _option(
                    widget.prefs,
                    'photos',
                    'interval',
                    '12 sec',
                  ).split(' ').first,
                ) ??
                12,
            shuffle:
                _option(widget.prefs, 'photos', 'order', 'In order') ==
                'Shuffle',
            transition: _option(
              widget.prefs,
              'photos',
              'transition',
              'Crossfade',
            ),
          ),
        ),
      );
      if (mounted) _cardFocus.requestFocus();
    } finally {
      _fullscreen = false;
    }
  }

  Widget _metrics(Color accent) {
    final selected = _option(widget.prefs, 'system', 'metric', 'Overview');
    if (_history.isEmpty) return const Text('Waiting for system data…');
    if (selected == 'Overview') {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final metric in _metricLabels.keys)
            if (_history[metric]?.isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _metricLabels[metric]!,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Expanded(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(
                          end: _isRate(metric)
                              ? (_history[metric]!.last / 1048576).clamp(
                                  0.0,
                                  1.0,
                                )
                              : _history[metric]!.last.clamp(0.0, 1.0),
                        ),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => LinearProgressIndicator(
                          value: value,
                          color: accent,
                          minHeight: 3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    SizedBox(
                      width: 65,
                      child: Text(
                        _metricValue(metric, _history[metric]!.last),
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      );
    }
    final entry = _metricLabels.entries.firstWhere(
      (entry) => entry.value == selected,
      orElse: () => _metricLabels.entries.first,
    );
    final samples = _history[entry.key];
    if (samples == null || samples.isEmpty)
      return Text(selected + ' unavailable');
    final peak = _isRate(entry.key)
        ? samples.fold<double>(1024, math.max)
        : 1.0;
    final values = samples.map((x) => (x / peak).clamp(0.0, 1.0)).toList();
    final current = values.last;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 700);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          selected + '  ' + _metricValue(entry.key, samples.last),
          style: TextStyle(color: accent, fontSize: 22),
        ),
        const SizedBox(height: 6),
        if (_style == 'Line')
          SizedBox(
            height: 39,
            width: double.infinity,
            child: CustomPaint(painter: _HistoryLine(values, accent)),
          ),
        if (_style == 'Dial' || _style == 'Meter')
          TweenAnimationBuilder<double>(
            tween: Tween(end: current),
            duration: duration,
            curve: Curves.easeOut,
            builder: (context, value, _) => _style == 'Dial'
                ? SizedBox.square(
                    dimension: 38,
                    child: CircularProgressIndicator(
                      value: value,
                      color: accent,
                    ),
                  )
                : LinearProgressIndicator(value: value, color: accent),
          ),
        if (_style == 'Bars')
          SizedBox(
            height: 37,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final value in values)
                  Expanded(
                    child: AnimatedContainer(
                      height: 2 + 34 * value,
                      margin: const EdgeInsets.only(right: 2),
                      duration: duration,
                      curve: Curves.easeOut,
                      color: accent,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _musicContent(Color accent) {
    if (_showSearch) return Expanded(child: _searchContent());
    final active = _music['active'] == true;
    final playing = _music['playing'] == true;
    final title = _music['title'] as String?;
    final artist = _music['artist'] as String?;
    final progress = (_music['progress'] as num?)?.toDouble();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_style == 'Now playing') ...[
          Text(
            _music['error'] as String? ??
                (_music['loading'] == true
                    ? 'Buffering…'
                    : active
                    ? [title, artist, _music['source'] as String?]
                          .whereType<String>()
                          .where((value) => value.isNotEmpty)
                          .join(' · ')
                    : 'Search music'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: accent),
          ),
          if (progress != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: LinearProgressIndicator(
                value: progress,
                color: accent,
                minHeight: 2,
              ),
            ),
        ],
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_style != 'Play only')
                _mediaButton('Previous track', Icons.skip_previous, 'previous'),
              if (_style != 'Track skip')
                _mediaButton(
                  playing ? 'Pause' : 'Play or pause',
                  playing ? Icons.pause : Icons.play_arrow,
                  'playPause',
                ),
              if (_style != 'Play only')
                _mediaButton('Next track', Icons.skip_next, 'next'),
              IconButton(
                onPressed: _openSearch,
                tooltip: 'Search songs',
                icon: const Icon(Icons.search),
              ),
              if (_music['nativeStream'] == true)
                IconButton(
                  onPressed: () async {
                    await _platform.invokeMethod<void>('arcWidgetStopStream');
                    if (mounted) await _refreshMusic();
                  },
                  tooltip: 'Stop stream',
                  icon: const Icon(Icons.stop),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _photoContent(Color? tint) {
    if (widget.photos.isEmpty)
      return const Text('Press OK twice to add photos');
    final path =
        widget.photos[_style == 'Still' ? 0 : _photo % widget.photos.length];
    final transition = _option(
      widget.prefs,
      'photos',
      'transition',
      'Crossfade',
    );
    final duration =
        transition == 'None' || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 440);
    return Expanded(
      child: Padding(
        padding: EdgeInsets.all(_style == 'Framed' ? 6 : 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_style == 'Framed' ? 10 : 6),
          child: AnimatedSwitcher(
            duration: duration,
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [...previous, if (current != null) current],
            ),
            transitionBuilder: (child, animation) => switch (transition) {
              'Slide' => SlideTransition(
                position: animation.drive(
                  Tween(begin: const Offset(.12, 0), end: Offset.zero),
                ),
                child: FadeTransition(opacity: animation, child: child),
              ),
              'Zoom' => ScaleTransition(
                scale: animation.drive(Tween(begin: .92, end: 1.0)),
                child: FadeTransition(opacity: animation, child: child),
              ),
              _ => FadeTransition(opacity: animation, child: child),
            },
            child: Image.file(
              File(path),
              key: ValueKey(path),
              width: double.infinity,
              color: tint,
              colorBlendMode: BlendMode.srcATop,
              fit: _style == 'Fit' || _style == 'Framed'
                  ? BoxFit.contain
                  : BoxFit.cover,
              cacheWidth: 1000,
              errorBuilder: (_, _, _) => const Center(
                child: Text(
                  'Photo unavailable. Open widget options to replace it.',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _widgetInfo(widget.prefs, widget.id);
    final now = DateTime.now();
    final (themeBackground, themeAccent) =
        _themes[_option(widget.prefs, widget.id, 'theme', 'Arc')] ??
        _themes['Arc']!;
    final id = widget.id;
    final (savedContent, savedBackground, savedBlend) =
        context.select<SettingsService, (int, int, int)>((settings) => (
          settings.homeWidgetContentOpacity(id),
          settings.homeWidgetBackgroundOpacity(id),
          settings.homeWidgetWallpaperBlend(id),
        ));
    final wallpaper = context.select<WallpaperService, Color?>(
      (wallpaper) => wallpaper.widgetAccent,
    );
    int appearance(String key, int saved) {
      final draft = _appearanceDraft;
      return draft != null && draft.$1 == id && draft.$2 == key ? draft.$3 : saved;
    }
    final contentOpacity = appearance('content', savedContent);
    final backgroundOpacity = appearance('background', savedBackground);
    final blend = appearance('blend', savedBlend) / 100;
    final accent = Color.lerp(themeAccent, wallpaper ?? themeAccent, blend)!;
    final background = wallpaper == null || id == 'weather' ? themeBackground
        : Color.lerp(themeBackground, HSLColor.fromColor(wallpaper)
            .withLightness(.18).toColor(), blend * .45)!;
    final radius = switch (_option(
      widget.prefs,
      widget.id,
      'shape',
      'Rounded',
    )) {
      'Square' => 2.0,
      'Pill' => 60.0,
      'Outline radius' =>
        double.tryParse(
              _option(
                widget.prefs,
                widget.id,
                'radius',
                '8 dp',
              ).split(' ').first,
            ) ??
            8.0,
      _ => 14.0,
    };
    final border = _option(widget.prefs, widget.id, 'border', 'Subtle');
    final motion = MediaQuery.disableAnimationsOf(context)
        ? 'Off'
        : _option(widget.prefs, widget.id, 'motion', 'Off');
    final showTitle = _option(widget.prefs, widget.id, 'title', 'On') == 'On';
    final Widget content = _isInstalledWidget(widget.id)
        ? Expanded(
            child: AndroidView(
              viewType: 'arc-installed-widget',
              creationParams: _installedId(widget.id),
              creationParamsCodec: const StandardMessageCodec(),
            ),
          )
        : switch (widget.id) {
            'clock' => _ClockFace(
              now: now,
              style: _style,
              accent: accent,
              format: _option(widget.prefs, widget.id, 'format', 'System'),
            ),
            'date' => Text(
              switch (_style) {
                'Day tile' => DateFormat('EEE · d').format(now),
                'ISO' => DateFormat('yyyy-MM-dd').format(now),
                'Week number' =>
                  'Week ' +
                      ((DateTime.utc(
                                    now.year,
                                    now.month,
                                    now.day,
                                  ).difference(DateTime.utc(now.year)).inDays ~/
                                  7) +
                              1)
                          .toString(),
                _ => DateFormat.yMMMMEEEEd().format(now),
              },
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accent,
                fontSize: _style == 'Day tile' ? 25 : 16,
              ),
            ),
            'weather' =>
              _forecast == null
                  ? Text(_weather, maxLines: 3, overflow: TextOverflow.ellipsis)
                  : _ForecastCard(
                      wallpaperBlend: blend,
                      data: _forecast!,
                      place: _place,
                      units: _units,
                      animate:
                          _option(widget.prefs, widget.id, 'animation', 'On') !=
                          'Off',
                      style: _style,
                      onEdit: _openEditor,
                    ),
            'music' => _musicContent(accent),
            'photos' => _photoContent(wallpaper?.withValues(alpha: blend * .22)),
            _ => _metrics(accent),
          };
    final active = _focused ||
        (_dimensionDraft?.$1 == widget.id && _dimensionDraft?.$2 == 'motion');
    return Focus(
        focusNode: _cardFocus,
        skipTraversal: true,
        descendantsAreTraversable: _showSearch,
        onKeyEvent: _handleKey,
        onFocusChange: (focused) {
          if (focused) {
            widget.onFocused();
            Scrollable.ensureVisible(
              context,
              duration: const Duration(milliseconds: 100),
              curve: Curves.easeOut,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
            );
          } else {
            _hold?.cancel();
            _tap?.cancel();
            _secondTap = false;
          }
          if (mounted) setState(() => _focused = focused);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _cardFocus.requestFocus,
          onLongPress: () {
            _held = false;
            _startMoving();
          },
          onDoubleTap: _openEditor,
          child: AnimatedScale(
            scale: motion == 'Focus lift' && active ? 1.02 : 1,
            duration: motion == 'Off'
                ? Duration.zero
                : const Duration(milliseconds: 180),
            child: AnimatedContainer(
              duration: motion == 'Off'
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              decoration: BoxDecoration(
                color: background.withValues(
                  alpha: backgroundOpacity.clamp(0, 100) / 100,
                ),
                borderRadius: BorderRadius.circular(radius),
                border: widget.id != 'weather' && (active || border != 'Off')
                    ? Border.all(
                        color:
                            active || border == 'Accent' || border == 'Strong'
                            ? accent
                            : Colors.white24,
                        width: active || border == 'Strong' ? 2 : 1,
                      )
                    : null,
                boxShadow: motion == 'Soft glow' && active
                    ? [
                        BoxShadow(
                          color: accent.withValues(alpha: .4),
                          blurRadius: 16,
                        ),
                      ]
                    : null,
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: DefaultTextStyle(
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    shadows: [Shadow(color: Colors.black, blurRadius: 5)],
                  ),
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      final natural =
                          _isInstalledWidget(widget.id) ||
                          widget.id == 'photos' ||
                          (widget.id == 'music' && _showSearch);
                      Widget column = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (showTitle)
                            Row(
                              children: [
                                Icon(title.$2, size: 17, color: accent),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    title.$1,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          if (showTitle) const SizedBox(height: 7),
                          if (natural)
                            content
                          else
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, area) {
                                  if (area.maxWidth <= 0 || area.maxHeight <= 0)
                                    return const SizedBox.shrink();
                                  if (widget.id == 'clock')
                                    return SizedBox.expand(
                                      child: FittedBox(
                                        fit: BoxFit.contain,
                                        child: content,
                                      ),
                                    );
                                  final forecast =
                                      widget.id == 'weather' && _showsForecastRow(_style);
                                  final canvasHeight = switch (widget.id) {
                                    'system' => 95.0,
                                    'weather' when forecast => _forecastCanvasHeight,
                                    _ => 82.0,
                                  };
                                  final canvasWidth = math.max(
                                    220.0,
                                    canvasHeight *
                                        area.maxWidth /
                                        area.maxHeight,
                                  );
                                  return FittedBox(
                                    alignment: Alignment.centerLeft,
                                    fit: BoxFit.contain,
                                    child: SizedBox(
                                      width: canvasWidth,
                                      height: forecast ? null : canvasHeight,
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: content,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                        ],
                      );
                      return contentOpacity == 100
                          ? column
                          : Opacity(opacity: contentOpacity / 100, child: column);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
    );
  }
}
