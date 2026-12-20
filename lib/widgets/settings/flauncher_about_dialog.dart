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

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:arclauncher/l10n/app_localizations.dart';

import '../weather_source.dart';

class LTvLauncherAboutDialog extends StatelessWidget {
  final PackageInfo packageInfo;

  LTvLauncherAboutDialog({
    Key? key,
    required this.packageInfo,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    AppLocalizations localizations = AppLocalizations.of(context)!;

    return AboutDialog(
      applicationName: "Arc Launcher 2.0",
      applicationVersion: "v${packageInfo.version} (${packageInfo.buildNumber})",
      applicationIcon: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset("assets/icon.png", height: 72),
      ),
      applicationLegalese: "Android TV customization by Ashik Faisal · GPL-3.0",
      children: [
        SizedBox(height: 24),
        Text(localizations.textAboutDialog("https://github.com/meddouribadis/arclauncher")),
        const Text(
          'Upstream: Arc Launcher, LTvLauncher and FLauncher.\n'
          'Icons: Arcticons. Icon Match: U²-Netp and ONNX Runtime Web.\n'
          'Wallpaper sources: Unsplash, Openverse, Reddit, UHD Paper and compatible providers.\n'
          'TV design references: Projectivy Launcher and Diggz Xenon for Kodi.\n'
          'Full acknowledgments: github.com/ashikfaisal123/arclauncher-2.0',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => showWeatherDataCredits(context),
            child: const Text('Weather data credits'),
          ),
        ),
      ],
    );
  }
}
