/*
 * FLauncher
 * Copyright (C) 2024 Oscar Rojas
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

import 'package:arclauncher/widgets/rounded_switch_list_tile.dart';
import 'package:arclauncher/widgets/settings/settings_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:arclauncher/l10n/app_localizations.dart';

import '../../providers/settings_service.dart';
import '../../models/status_bar_layout.dart';
import 'focusable_settings_tile.dart';

class StatusBarPanelPage extends StatelessWidget {
  static const String routeName = "status_bar_panel";

  @override
  Widget build(BuildContext context) {
    AppLocalizations localizations = AppLocalizations.of(context)!;
    SettingsService settingsService = Provider.of(context);
    final layout = settingsService.statusBarLayout;

    return Column(
        children: [
          SettingsPageHeader(title: localizations.statusBar),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                RoundedSwitchListTile(
                  autofocus: true,
                  value: settingsService.autoHideAppBarEnabled,
                  onChanged: (value) => settingsService.setAutoHideAppBarEnabled(value),
                  title: Text(localizations.autoHideAppBar, style: Theme.of(context).textTheme.bodyMedium),
                  secondary: const Icon(Icons.visibility_off_outlined),
                ),
                RoundedSwitchListTile(
                  value: settingsService.hideStatusBarInGrid,
                  onChanged: (value) => settingsService.setHideStatusBarInGrid(value),
                  title: Text(localizations.hideStatusBarInGrid, style: Theme.of(context).textTheme.bodyMedium),
                  secondary: const Icon(Icons.grid_view_outlined),
                ),
                const SettingsSectionDivider(),
                RoundedSwitchListTile(
                  value: settingsService.showDateInStatusBar,
                  onChanged: (value) => settingsService.setShowDateInStatusBar(value),
                  title: Text(localizations.date),
                  secondary: Icon(Icons.calendar_today_outlined)
                ),
                RoundedSwitchListTile(
                  value: settingsService.showTimeInStatusBar,
                  onChanged: (value) => settingsService.setShowTimeInStatusBar(value),
                  title: Text(localizations.time),
                  secondary: Icon(Icons.watch_later_outlined)
                ),
                RoundedSwitchListTile(
                  value: settingsService.showWifiWidgetInStatusBar,
                  onChanged: (value) => settingsService.setShowWifiWidgetInStatusBar(value),
                  title: Text(localizations.wifiUsage),
                  secondary: Icon(Icons.wifi)
                ),
                RoundedSwitchListTile(
                  value: settingsService.showNetworkIndicatorInStatusBar,
                  onChanged: (value) => settingsService.setShowNetworkIndicatorInStatusBar(value),
                  title: Text(localizations.networkIndicator),
                  secondary: Icon(Icons.signal_wifi_4_bar)
                ),
                const SettingsSectionDivider(),
                FocusableSettingsTile(
                  title: const Text('Icon spacing'),
                  subtitle: Text(switch (settingsService.statusBarSpacing) {
                    4 => 'Compact',
                    16 => 'Wide',
                    _ => 'Standard',
                  }),
                  onPressed: () => settingsService.setStatusBarSpacing(
                    switch (settingsService.statusBarSpacing) {4 => 8, 8 => 16, _ => 4},
                  ),
                ),
                for (final side in StatusBarSide.values)
                  for (final (index, item) in layout.items(side).indexed)
                    FocusableSettingsTile(
                      title: Text(_label(localizations, item)),
                      subtitle: Text(index == 0 ? '${side.label} · First'
                          : '${side.label} · After ${_label(localizations, layout.items(side)[index - 1])}'),
                      showChevron: true,
                      onPressed: () => _place(context, settingsService, item),
                    ),
                FocusableSettingsTile(
                  title: const Text('Reset icon layout'),
                  onPressed: () => settingsService.setStatusBarLayout(StatusBarLayout.defaults),
                ),
              ],
            ),
          ),
        ],
      );
  }

  String _label(AppLocalizations localizations, StatusBarItem item) => switch (item) {
    StatusBarItem.settings => 'Settings',
    StatusBarItem.refresh => 'Refresh',
    StatusBarItem.network => localizations.networkIndicator,
    StatusBarItem.wifiUsage => localizations.wifiUsage,
    StatusBarItem.date => localizations.date,
    StatusBarItem.time => localizations.time,
  };

  Future<void> _place(BuildContext context, SettingsService settings, StatusBarItem item) async {
    final localizations = AppLocalizations.of(context)!;
    final layout = settings.statusBarLayout;
    final currentSide = layout.sideOf(item);
    final current = layout.items(currentSide);
    final index = current.indexOf(item);
    final currentAfter = index == 0 ? null : current[index - 1];
    final result = await showDialog<(StatusBarSide, StatusBarItem?)>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text('Place ${_label(localizations, item)}'),
        children: [
          for (final side in StatusBarSide.values)
            for (final after in <StatusBarItem?>[null, ...layout.items(side).where((entry) => entry != item)])
              FocusableSettingsTile(
                autofocus: side == currentSide && after == currentAfter,
                leading: Icon(side == currentSide && after == currentAfter
                    ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                title: Text(after == null ? '${side.label} · First'
                    : '${side.label} · After ${_label(localizations, after)}'),
                onPressed: () => Navigator.of(dialog).pop((side, after)),
              ),
        ],
      ),
    );
    if (result == null || !context.mounted) return;
    await settings.setStatusBarLayout(settings.statusBarLayout.move(item, result.$1, after: result.$2));
  }
}
