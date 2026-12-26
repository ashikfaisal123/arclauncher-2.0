import 'package:arclauncher/widgets/settings/settings_panel.dart';
import 'package:flutter/material.dart';
import 'wallpaper_glass.dart';
import 'package:provider/provider.dart';

import '../models/status_bar_layout.dart';
import '../providers/launcher_state.dart';
import '../providers/network_service.dart';
import '../providers/settings_service.dart';
import 'app_bar_focus_ring.dart';
import 'daily_wifi_usage_widget.dart';
import 'date_time_widget.dart';
import 'network_widget.dart';

class FocusAwareAppBar extends StatefulWidget implements PreferredSizeWidget
{
  const FocusAwareAppBar({super.key, required this.onRefresh, this.scale = 1});

  final VoidCallback onRefresh;
  final double scale;

  @override
  State<StatefulWidget> createState() {
    return FocusAwareAppBarState();
  }

  @override
  Size get preferredSize => Size.fromHeight(kToolbarHeight * scale);
}

class FocusAwareAppBarState extends State<FocusAwareAppBar>
{
  bool focused = false;
  late FocusNode _settingsFocusNode;

  @override
  void initState() {
    super.initState();
    _settingsFocusNode = FocusNode();
  }

  @override
  void dispose() {
    _settingsFocusNode.dispose();
    super.dispose();
  }

  void focusSettings() {
    _settingsFocusNode.requestFocus();
  }

  Widget? _statusItem(BuildContext context, SettingsService settings, StatusBarItem item) {
    final iconSize = 20 * widget.scale;
    final textStyle = TextStyle(fontSize: iconSize, fontWeight: FontWeight.w600, color: Colors.white);
    return switch (item) {
      StatusBarItem.settings => AppBarFocusRing(
        focusNode: _settingsFocusNode,
        onPressed: () => SettingsPanel.open(context),
        semanticLabel: 'Settings',
        child: WallpaperGlass(child: Icon(Icons.settings_outlined, size: iconSize, color: Colors.white)),
      ),
      StatusBarItem.refresh => AppBarFocusRing(
        onPressed: widget.onRefresh,
        semanticLabel: 'Refresh · Close running apps',
        child: WallpaperGlass(child: Icon(Icons.refresh, size: iconSize, color: Colors.white)),
      ),
      StatusBarItem.network when settings.showNetworkIndicatorInStatusBar => AppBarFocusRing(
        onPressed: () => context.read<NetworkService>().openWifiSettings(),
        semanticLabel: 'Network',
        child: const WallpaperGlass(child: NetworkWidget()),
      ),
      StatusBarItem.wifiUsage when settings.showWifiWidgetInStatusBar =>
        const WallpaperGlass(child: DailyWifiUsageWidget()),
      StatusBarItem.date when settings.showDateInStatusBar => WallpaperGlass(child: DateTimeWidget(
        settings.dateFormat,
        key: const Key('statusbar_date'),
        updateInterval: const Duration(minutes: 1),
        textStyle: textStyle,
      )),
      StatusBarItem.time when settings.showTimeInStatusBar => WallpaperGlass(child: DateTimeWidget(
        settings.timeFormat,
        key: const Key('statusbar_clock'),
        updateInterval: const Duration(minutes: 1),
        textStyle: textStyle.copyWith(fontWeight: FontWeight.bold),
      )),
      _ => null,
    };
  }

  Widget _statusBar(BuildContext context, SettingsService settings) {
    final layout = settings.statusBarLayout;
    final groups = {
      for (final side in StatusBarSide.values)
        side: layout.items(side).map((item) {
          final child = _statusItem(context, settings, item);
          return child == null ? null : KeyedSubtree(key: ValueKey(item), child: child);
        }).whereType<Widget>().toList(),
    };
    Widget group(StatusBarSide side, Alignment alignment) => Expanded(
      child: FittedBox(
        alignment: alignment,
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: settings.statusBarSpacing.toDouble(),
          children: groups[side]!,
        ),
      ),
    );
    return Row(
      children: [
        group(StatusBarSide.left, Alignment.centerLeft),
        if (groups[StatusBarSide.center]!.isNotEmpty)
          group(StatusBarSide.center, Alignment.center),
        group(StatusBarSide.right, Alignment.centerRight),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Selector2<SettingsService, LauncherState, ({bool pinned, bool autoHide, bool hideInGrid, bool appGridFocused})>(
      selector: (_, settings, launcherState) => (
        pinned: settings.compactHomeRows,
        autoHide: settings.autoHideAppBarEnabled,
        hideInGrid: settings.hideStatusBarInGrid,
        appGridFocused: launcherState.appGridFocused,
      ),
      builder: (context, data, child) {
        final isVisible = data.pinned || focused || (!data.autoHide && !(data.hideInGrid && data.appGridFocused));

        return Focus(
          canRequestFocus: false,
          onFocusChange: (hasFocus) {
            if (hasFocus) {
              context.read<LauncherState>().setAppGridFocused(false);
            }
            setState(() {
              focused = hasFocus;
            });
          },
          child: IgnorePointer(
            ignoring: !isVisible,
            child: AnimatedOpacity(
              curve: Curves.easeInOut,
              duration: const Duration(milliseconds: 200),
              opacity: isVisible ? 1.0 : 0.0,
              child: ClipRect(
                child: AnimatedContainer(
                  curve: Curves.decelerate,
                  duration: const Duration(milliseconds: 200),
                  height: isVisible ? widget.preferredSize.height : 0,
                  child: OverflowBox(
                    minHeight: 0,
                    maxHeight: widget.preferredSize.height,
                    alignment: Alignment.topCenter,
                    child: child!,
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: RepaintBoundary(
        child: AppBar(
          toolbarHeight: widget.preferredSize.height,
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: Colors.transparent,
          titleSpacing: 24 * widget.scale,
          centerTitle: false,
          automaticallyImplyLeading: false,
          title: Consumer<SettingsService>(
            builder: (context, settings, _) => _statusBar(context, settings),
          ),
        ),
      ),
    );
  }
}

