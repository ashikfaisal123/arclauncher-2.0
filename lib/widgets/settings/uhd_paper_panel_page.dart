import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_service.dart';
import '../../providers/uhd_paper_feed.dart';
import '../../providers/uhd_paper_screensaver.dart';
import '../../providers/wallpaper_service.dart';
import '../rounded_switch_list_tile.dart';
import 'focusable_settings_tile.dart';
import 'settings_theme.dart';

class UhdPaperPanelPage extends StatelessWidget {
  const UhdPaperPanelPage({super.key, this.screensaver = false});
  final bool screensaver;
  static const routeName = 'uhdpaper_wallpaper_panel';
  static const saverRouteName = 'uhdpaper_screensaver_panel';
  static const _collections = {'All collections': '', ...UhdPaperFeed.labels};
  static const _intervals = {
    '5 minutes': 5, '10 minutes': 10, '30 minutes': 30,
    '1 hour': 60, '3 hours': 180, '6 hours': 360, 'Daily': 1440,
  };

  Future<T?> _pick<T>(BuildContext context, String title, Map<String, T> choices, T current) =>
      showDialog<T>(
        context: context,
        builder: (dialog) => SimpleDialog(
          title: Text(title),
          children: [
            for (final choice in choices.entries)
              TextButton.icon(
                autofocus: choice.value == current,
                icon: Icon(choice.value == current
                    ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                label: Text(choice.key),
                onPressed: () => Navigator.pop(dialog, choice.value),
              ),
          ],
        ),
      );

  Future<void> _topics(BuildContext context, SettingsService settings) async {
    final selected = settings.uhdPaperOptions(screensaver: screensaver).topics
        .split(',').where((s) => s.isNotEmpty).toSet();
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Choose up to eight themes'),
          content: SizedBox(
            width: 360,
            height: 300,
            child: ListView(
              children: [
                for (final topic in UhdPaperFeed.topics.entries)
                  CheckboxListTile(
                    autofocus: topic.key == UhdPaperFeed.topics.keys.first,
                    title: Text(topic.key),
                    value: selected.contains(topic.value),
                    onChanged: selected.contains(topic.value) || selected.length < 8
                        ? (checked) => update(() {
                            if (checked == true) {
                              selected.add(topic.value);
                            } else {
                              selected.remove(topic.value);
                            }
                          })
                        : null,
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.pop(dialog, selected.take(8).join(',')),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result != null) await settings.setUhdPaperOptions(screensaver: screensaver, topics: result);
  }

  Future<void> _keywords(BuildContext context, SettingsService settings) async {
    var value = settings.uhdPaperOptions(screensaver: screensaver).topics;
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Search keywords'),
        content: TextFormField(
          initialValue: value,
          autofocus: true,
          maxLength: 240,
          decoration: const InputDecoration(
            helperText: 'Separate themes with commas. Leave blank for any theme.',
          ),
          onChanged: (text) => value = text,
          onFieldSubmitted: (text) => Navigator.pop(dialog, text),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialog, value), child: const Text('Save')),
        ],
      ),
    );
    if (result != null) {
      final queries = result.split(',').map((query) => query.trim()).where((query) => query.isNotEmpty)
          .toSet().take(8).join(',');
      await settings.setUhdPaperOptions(screensaver: screensaver, topics: queries);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final options = settings.uhdPaperOptions(screensaver: screensaver);
    final busy = screensaver
        ? context.select<UhdPaperScreensaver, bool>((wallpaper) => wallpaper.busy)
        : context.select<WallpaperService, bool>((wallpaper) => wallpaper.uhdPaperBusy);
    final collection = _collections.entries.where((entry) => entry.value == options.label).firstOrNull;
    final intervals = screensaver ? {'1 minute': 1, ..._intervals} : _intervals;
    final interval = intervals.entries.where((entry) => entry.value == options.interval).firstOrNull;
    final topics = options.topics.split(',').where((item) => item.isNotEmpty).length;
    final title = screensaver ? null : settings.uhdPaperTitle;
    return Column(
      children: [
        SettingsPageHeader(title: screensaver ? 'UHD Paper screensaver' : 'UHD Paper'),
        Expanded(
          child: ListView(
            children: [
              if (!screensaver) RoundedSwitchListTile(
                autofocus: true,
                secondary: const Icon(Icons.wallpaper_outlined),
                title: const Text('Use UHD Paper'),
                value: settings.uhdPaperEnabled,
                onChanged: settings.setUhdPaperEnabled,
              ),
              FocusableSettingsTile(
                autofocus: screensaver,
                title: const Text('Wallpaper collection'),
                subtitle: Text(collection?.key ?? 'All collections'),
                onPressed: () async {
                  final value = await _pick(context, 'Wallpaper collection', _collections, options.label);
                  if (value != null) await settings.setUhdPaperOptions(screensaver: screensaver, label: value);
                },
              ),
              FocusableSettingsTile(
                title: const Text('Themes'),
                subtitle: Text(topics == 0 ? 'Any theme' : '$topics selected'),
                onPressed: () => _topics(context, settings),
              ),
              FocusableSettingsTile(
                title: const Text('Search keywords'),
                subtitle: Text(options.topics.isEmpty ? 'Any theme' : options.topics,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                onPressed: () => _keywords(context, settings),
              ),
              FocusableSettingsTile(
                title: const Text('Preferred image quality'),
                subtitle: Text(UhdPaperFeed.qualities[options.quality] ?? '4K UHD'),
                onPressed: () async {
                  final value = await _pick(context, 'Image quality',
                    {for (final entry in UhdPaperFeed.qualities.entries) entry.value: entry.key},
                    options.quality,
                  );
                  if (value != null) await settings.setUhdPaperOptions(screensaver: screensaver, quality: value);
                },
              ),
              FocusableSettingsTile(
                title: const Text('Change every'),
                subtitle: Text(interval?.key ?? '${options.interval} minutes'),
                onPressed: () async {
                  final value = await _pick(context, 'Rotation interval', intervals, options.interval);
                  if (value != null) await settings.setUhdPaperOptions(screensaver: screensaver, interval: value);
                },
              ),
              RoundedSwitchListTile(
                secondary: const Icon(Icons.shuffle),
                title: const Text('Shuffle results'),
                subtitle: const Text('Turn off to show newer posts first'),
                value: options.shuffle,
                onChanged: (value) => settings.setUhdPaperOptions(screensaver: screensaver, shuffle: value),
              ),
              FocusableSettingsTile(
                leading: const Icon(Icons.skip_next),
                title: Text(busy ? 'Loading wallpaper…' : 'Next wallpaper'),
                subtitle: title == null ? null :
                    Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                onPressed: (!screensaver && !settings.uhdPaperEnabled) || busy ? null : () async {
                  final success = screensaver
                      ? await context.read<UhdPaperScreensaver>().next()
                      : await context.read<WallpaperService>().advanceUhdPaper();
                  if (context.mounted && (!success || screensaver)) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(success
                          ? 'Screensaver wallpaper ready'
                          : 'No new image available. Try another theme or collection.'),
                    ));
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
