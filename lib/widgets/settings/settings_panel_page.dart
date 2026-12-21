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

import 'package:arclauncher/widgets/home_widgets.dart';
import '../../flauncher_channel.dart';
import 'display_patterns.dart';
import 'package:arclauncher/providers/apps_service.dart';
import 'package:arclauncher/providers/update_service.dart';
import 'package:arclauncher/build_flags.dart';
import 'package:arclauncher/widgets/settings/applications_panel_page.dart';
import 'package:arclauncher/widgets/settings/flauncher_about_dialog.dart';
import 'package:arclauncher/widgets/settings/interface_settings_page.dart';
import 'package:arclauncher/widgets/settings/update_dialogs.dart';
import 'package:arclauncher/widgets/settings/general_settings_page.dart';
import 'package:arclauncher/widgets/settings/settings_theme.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:arclauncher/l10n/app_localizations.dart';

import 'focusable_settings_tile.dart';
import 'arc_display_page.dart';
import 'wallpaper_panel_page.dart';

class SettingsPanelPage extends StatelessWidget {
  static const String routeName = "settings_panel";

  @override
  Widget build(BuildContext context) {
    AppLocalizations localizations = AppLocalizations.of(context)!;

    return Column(
      children: [
        SettingsPageHeader(title: localizations.settings),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              children: [
                FocusableSettingsTile(
                  autofocus: true,
                  showChevron: true,
                  leading: const Icon(Icons.apps),
                  title: Text(localizations.applications, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => Navigator.of(context).pushNamed(ApplicationsPanelPage.routeName),
                ),
                FocusableSettingsTile(
                  showChevron: true,
                  leading: const Icon(Icons.auto_awesome_mosaic_outlined),
                  title: Text(localizations.interface, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => Navigator.of(context).pushNamed(InterfaceSettingsPage.routeName),
                ),
                FocusableSettingsTile(
                  showChevron: true,
                  leading: const Icon(Icons.settings_suggest_outlined),
                  title: Text(localizations.system, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => Navigator.of(context).pushNamed(GeneralSettingsPage.routeName),
                ),
                FocusableSettingsTile(
                  showChevron: true,
                  leading: const Icon(Icons.widgets_outlined),
                  title: const Text('Add Widget'),
                  onPressed: () => Navigator.of(context).pushNamed(HomeWidgetSettings.routeName),
                ),
                for (final (label, icon, route) in [
                  ('Home icons', Icons.opacity, ArcDisplayPage.iconsRoute),
                  (localizations.wallpaper, Icons.wallpaper_outlined, WallpaperPanelPage.routeName),
                  ('Screensaver', Icons.nightlight_outlined, ArcDisplayPage.saverRoute),
                ])
                  FocusableSettingsTile(
                    showChevron: true,
                    leading: Icon(icon),
                    title: Text(label),
                    onPressed: () => Navigator.of(context).pushNamed(route),
                  ),
                const SettingsSectionDivider(),
                FocusableSettingsTile(
                  leading: const Icon(Icons.monitor_outlined),
                  title: const Text('Display test patterns'),
                  onPressed: () => DisplayPatterns.open(context),
                ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.home_outlined),
                  title: const Text('Default Home app'),
                  onPressed: () async {
                    final opened = await FLauncherChannel().openHomeAppSettings();
                    if (!opened && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('This Android build has no Home app settings screen.')),
                      );
                    }
                  },
                ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.rocket_launch_outlined),
                  title: const Text('App at startup'),
                  subtitle: const Text('When Arc is the default Home app'),
                  onPressed: () => _chooseStartupApp(context),
                ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: Text(localizations.systemSettings, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => context.read<AppsService>().openSettings(),
                ),
                if (kEnableSelfUpdater)
                  FocusableSettingsTile(
                    leading: const Icon(Icons.system_update_alt),
                    title: Text(localizations.updateCheck, style: Theme.of(context).textTheme.bodyMedium),
                    onPressed: () => _checkForUpdates(context),
                  ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text(localizations.aboutFlauncher, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => FutureBuilder<PackageInfo>(
                      future: PackageInfo.fromPlatform(),
                      builder: (context, snapshot) => snapshot.connectionState == ConnectionState.done && snapshot.hasData
                          ? LTvLauncherAboutDialog(packageInfo: snapshot.data!)
                          : Container(),
                    )))
      ])))
    ]);
  }
}

Future<void> _chooseStartupApp(BuildContext context) async {
  final channel = FLauncherChannel();
  final apps = context.read<AppsService>().applications.where(
    (app) => !app.hidden && app.action == null && app.packageName != 'local.minipc.arc',
  ).toList();
  final selected = await channel.getStartupApp();
  if (!context.mounted) return;
  final choice = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Open an app at startup'),
      children: [
        for (final (name, package) in [('Off', ''), ...apps.map((app) => (app.name, app.packageName))])
          FocusableSettingsTile(
            autofocus: package == selected,
            leading: Icon(package == selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
            title: Text(name),
            onPressed: () => Navigator.of(context).pop(package),
          ),
      ],
    ),
  );
  if (choice != null) await channel.setStartupApp(choice);
}

Future<void> _checkForUpdates(BuildContext context) async {
  if (!kEnableSelfUpdater) {
    return;
  }

  final localizations = AppLocalizations.of(context)!;
  final updateService = UpdateService();
  final navigator = Navigator.of(context, rootNavigator: true);

  showUpdateProgressDialog(
    context,
    label: localizations.updateCheck,
  );

  try {
    final update = await updateService.checkForUpdate();
    if (navigator.canPop()) {
      navigator.pop();
    }
    if (!context.mounted) {
      return;
    }

    if (!update.updateAvailable) {
      await showNoUpdateDialog(
        context,
        localizations,
        currentVersion: update.currentVersion,
        changelog: update.releaseNotes,
      );
      return;
    }

    final download = await showUpdateAvailableDialog(
      context,
      localizations,
      latestVersion: update.latestVersion,
      currentVersion: update.currentVersion,
      changelog: update.releaseNotes,
    );

    if (!download) {
      return;
    }

    showUpdateProgressDialog(
      context,
      label: localizations.updateDownloadButton,
    );

    final downloadedApk = await updateService.downloadApk(update);
    if (navigator.canPop()) {
      navigator.pop();
    }
    if (!context.mounted) {
      return;
    }

    final install = await showReadyToInstallDialog(
      context,
      localizations,
      latestVersion: downloadedApk.version,
    );

    if (!install) {
      return;
    }

    final installerOpened = await updateService.installApk(downloadedApk.path);
    if (!context.mounted || installerOpened) {
      return;
    }

    await showInstallPermissionDialog(
      context,
      localizations,
      onOpenPermissionSettings: () =>
          updateService.requestInstallUnknownAppsPermission(),
    );
  } catch (_) {
    if (navigator.canPop()) {
      navigator.pop();
    }
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(localizations.updateErrorGeneric)),
    );
  }
}
