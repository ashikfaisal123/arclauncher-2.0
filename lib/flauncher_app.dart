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

import 'package:arclauncher/actions.dart';
import 'package:arclauncher/providers/apps_service.dart';
import 'package:arclauncher/providers/settings_service.dart';
import 'package:arclauncher/providers/launcher_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:arclauncher/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

import 'flauncher.dart';

class FLauncherApp extends StatelessWidget
{
  static const PrioritizedIntents _backIntents = PrioritizedIntents(orderedIntents: [
    DismissIntent(),
    BackIntent()
  ]);

  static const MaterialColor _swatch = MaterialColor(0xFF011526, <int, Color>{
    50: Color(0xFF36A0FA),
    100: Color(0xFF067BDE),
    200: Color(0xFF045CA7),
    300: Color(0xFF033662),
    400: Color(0xFF022544),
    500: Color(0xFF011526),
    600: Color(0xFF000508),
    700: Color(0xFF000000),
    800: Color(0xFF000000),
    900: Color(0xFF000000),
  });

  const FLauncherApp();

  static final _launcherScale =
      const EventChannel('local.minipc.arc/launcher-scale')
          .receiveBroadcastStream()
          .cast<double>();

  @override
  Widget build(BuildContext context) {
    AppsService appsService = context.read<AppsService>();
    LauncherState launcherState = context.read<LauncherState>();
    launcherState.refresh(appsService);

    return Selector<SettingsService, (Color, bool)>(
      selector: (_, settings) => (settings.accentColor, settings.useXenonTheme),
      builder: (context, appearance, _) {
        final (savedAccent, xenon) = appearance;
        final accentColor = xenon ? const Color(0xFF67E8F9) : savedAccent;
        final surface = xenon ? const Color(0xFF101D31) : const Color(0xFF1E1E1E);
        final background = xenon ? const Color(0xFF070D18) : const Color(0xFF121212);

        return MaterialApp(
      builder: (context, child) => StreamBuilder<double>(
        stream: _launcherScale,
        builder: (context, snapshot) {
          final scale = snapshot.data ?? 1.0;
          final media = MediaQuery.of(context);
          final size = media.size * scale;
          // Keep the UI's apparent size stable when Android fits the larger or
          // smaller render surface into the physical display.
          return FittedBox(
            fit: BoxFit.fill,
            child: SizedBox.fromSize(
              size: size,
              child: MediaQuery(
                data: media.copyWith(
                  size: size,
                  devicePixelRatio: media.devicePixelRatio / scale,
                  padding: media.padding * scale,
                  viewPadding: media.viewPadding * scale,
                  viewInsets: media.viewInsets * scale,
                  systemGestureInsets: media.systemGestureInsets * scale,
                ),
                child: child!,
              ),
            ),
          );
        },
      ),
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        overscroll: false,
      ),
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.escape): _backIntents,
        const SingleActivator(LogicalKeyboardKey.gameButtonB): _backIntents,
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent()
      },
      actions: {
        ...WidgetsApp.defaultActions,
        BackIntent: BackAction(context),
        DirectionalFocusIntent: SoundFeedbackDirectionalFocusAction(context)
      },
      localizationsDelegates: [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      title: 'FLauncher',
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          // Use ColorScheme based on accent color
          colorScheme: ColorScheme.fromSeed(
            seedColor: accentColor,
            brightness: Brightness.dark,
            primary: accentColor,
            secondary: accentColor,
            surface: surface,
            background: background,
          ),
          cardColor: surface,
          canvasColor: background,
          scaffoldBackgroundColor: background,
          textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: Colors.white, // Revert to white for settings list
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              )
          ),
          dialogTheme: DialogThemeData(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            backgroundColor: surface,
            titleTextStyle: Typography.material2018().white.titleLarge,
            contentTextStyle: Typography.material2018().white.bodyMedium,
          ),
          appBarTheme: const AppBarTheme(elevation: 0, backgroundColor: Colors.transparent),
          typography: Typography.material2018(),
          inputDecorationTheme: InputDecorationTheme(
            focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white)),
            labelStyle: Typography.material2018().white.bodyMedium,
          ),
          textSelectionTheme: TextSelectionThemeData(
            cursorColor: accentColor,
            selectionColor: accentColor.withOpacity(0.4),
            selectionHandleColor: accentColor,
          ),
          progressIndicatorTheme: ProgressIndicatorThemeData(color: accentColor),
          sliderTheme: SliderThemeData(
            activeTrackColor: accentColor,
            thumbColor: accentColor,
            inactiveTrackColor: accentColor.withOpacity(0.3),
          ),
          toggleButtonsTheme: ToggleButtonsThemeData(
            selectedColor: accentColor,
            fillColor: accentColor.withOpacity(0.1),
          ),
          switchTheme: SwitchThemeData(
            thumbColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) return accentColor;
              return null;
            }),
            trackColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) return accentColor.withOpacity(0.5);
              return null;
            }),
          ), tabBarTheme: TabBarThemeData(indicatorColor: accentColor),
        ),
      home: Builder(
        builder: (context) => PopScope(
          canPop: false,
          child: ExcludeSemantics(
            child: FLauncher(),
          ),
          onPopInvoked: (didPop) {
            LauncherState launcherState = context.read<LauncherState>();
            launcherState.handleBackNavigation(context);
          }
        )
      ),
      );
    });
  }
}
