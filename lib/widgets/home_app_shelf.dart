import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../actions.dart';
import '../models/app.dart';
import '../models/category.dart';
import '../providers/app_folders.dart';
import '../providers/apps_service.dart';
import '../providers/settings_service.dart';
import 'app_card.dart';
import 'app_folder_widgets.dart';
import 'tv_viewing_scale.dart';

class HomeAppShelf extends StatefulWidget {
  const HomeAppShelf({super.key, required this.categories, required this.onFocused});
  final List<Category> categories;
  final VoidCallback onFocused;

  @override
  State<HomeAppShelf> createState() => _HomeAppShelfState();
}

typedef _Tile = ({App app, AppFolder? folder});
typedef _Row = ({Category category, List<_Tile> tiles});

class _HomeAppShelfState extends State<HomeAppShelf> {
  final _vertical = ScrollController();
  final Map<int, ScrollController> _horizontal = {};
  final Map<(int, String), FocusNode> _focus = {};
  final Map<int, int> _rowPosition = {};
  bool _movingFocus = false;
  bool _expanded = false;
  (int, String)? _lastFocused;

  @override
  void dispose() {
    _vertical.dispose();
    for (final controller in _horizontal.values) {
      controller.dispose();
    }
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppFolders>();
    final folders = store.folders.where((folder) => !folder.allAppsOnly);
    final grouped = folders.expand((folder) => folder.packages).toSet();
    final categories = widget.categories;
    final categoryIds = categories.map((category) => category.id).toSet();
    final firstCategory = categories.firstOrNull ?? Category(name: 'Apps');
    final rows = <_Row>[
      for (final category in categories.isEmpty ? [firstCategory] : categories)
        (category: category, tiles: _tilesFor(category, grouped, folders.where(
          (folder) => folder.categoryId == category.id ||
              (!categoryIds.contains(folder.categoryId) && category == firstCategory),
        ))),
    ].where((row) => row.tiles.isNotEmpty).toList();
    if (rows.isEmpty) return const SizedBox.shrink();

    final titles = context.select<SettingsService, bool>((settings) => settings.showCategoryTitles);
    return LayoutBuilder(builder: (context, bounds) {
      final visibleRows = _expanded ? min(2, rows.length) : 1;
      final scale = tvViewingScale(MediaQuery.sizeOf(context).shortestSide);
      final bottomInset = min(16.0 * scale, bounds.maxHeight / 10);
      final extent = min(132.0 * scale, (bounds.maxHeight - bottomInset) / 2);
      final focused = _lastFocused;
      if (focused != null &&
          !rows.any((row) => row.category.id == focused.$1 &&
              row.tiles.any((tile) => tile.app.packageName == focused.$2))) {
        _lastFocused = null;
        final key = store.containing(focused.$2)?.id;
        final row = key == null ? -1 : rows.indexWhere(
            (item) => item.tiles.any((tile) => tile.folder?.id == key));
        if (row >= 0) {
          final column = rows[row].tiles.indexWhere((tile) => tile.folder?.id == key);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && ModalRoute.isCurrentOf(context) == true) {
              _requestFocus(rows[row], row, column, visibleRows, extent, bounds.maxWidth);
            }
          });
        }
      }
      return Actions(
        actions: {
          MoveAppShelfIntent: CallbackAction<MoveAppShelfIntent>(onInvoke: (intent) {
            final focused = _lastFocused;
            final index = focused == null ? -1 : rows.indexWhere((row) => row.category.id == focused.$1);
            if (index < 0) return KeyEventResult.ignored;
            final column = rows[index].tiles.indexWhere((tile) => tile.app.packageName == focused!.$2);
            if (column < 0) return KeyEventResult.ignored;
            final key = intent.direction == TraversalDirection.down
                ? LogicalKeyboardKey.arrowDown
                : LogicalKeyboardKey.arrowUp;
            return _navigate(key, rows, index, column, visibleRows, extent, bounds.maxWidth);
          }),
        },
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: SizedBox(
                height: extent * visibleRows,
                child: ListView.builder(
                  controller: _vertical,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  itemExtent: extent,
                  itemCount: _expanded ? rows.length : 1,
                  itemBuilder: (context, rowIndex) {
                    final row = rows[rowIndex];
                    final columns = row.category.columnsCount.clamp(4, 10);
                    final tileWidth = (bounds.maxWidth - 32) / columns;
                    return Column(
                      key: ValueKey(row.category.id),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (titles)
                          Padding(
                            padding: const EdgeInsets.only(left: 24),
                            child: Text(
                              row.category.name,
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 14 * scale),
                            ),
                          ),
                        Expanded(
                          child: ListView.builder(
                            controller: _horizontal.putIfAbsent(row.category.id, ScrollController.new),
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                            itemExtent: tileWidth,
                            itemCount: row.tiles.length,
                            itemBuilder: (context, index) {
                              final tile = row.tiles[index];
                              final folder = tile.folder;
                              return Padding(
                                key: ValueKey(tile.app.packageName),
                                padding: const EdgeInsets.symmetric(horizontal: 7),
                                child: AppCard(
                                  application: tile.app,
                                  category: row.category,
                                  autofocus: rowIndex == 0 && index == 0,
                                  focusNode: _node(row, index),
                                  ensureVisibleOnFocus: false,
                                  enforceAspectRatio: false,
                                  labelScale: scale,
                                  artwork: folder == null ? null : AppFolderArtwork(folder: folder),
                                  open: folder == null ? null : () => openAppFolder(context, folder, row.category),
                                  options: folder == null ? null : () => appFolderOptions(context, folder),
                                  onFocused: () {
                                    _lastFocused = (row.category.id, tile.app.packageName);
                                    _rowPosition[row.category.id] = index;
                                    widget.onFocused();
                                  },
                                  onNavigate: (key) => _navigate(
                                    key, rows, rowIndex, index, visibleRows, extent, bounds.maxWidth,
                                  ),
                                  onMove: (direction) {
                                    final next = direction == AxisDirection.left ? index - 1
                                        : direction == AxisDirection.right ? index + 1 : index;
                                    if (next < 0 || next >= row.tiles.length || next == index) return;
                                    final apps = context.read<AppsService>();
                                    final oldIndex = row.category.applications.indexOf(tile.app);
                                    final newIndex = row.category.applications.indexOf(row.tiles[next].app);
                                    if (oldIndex < 0 || newIndex < 0) return;
                                    apps.reorderApplication(row.category, oldIndex, newIndex);
                                    apps.setPendingReorderFocus(tile.app.packageName, row.category.id);
                                  },
                                  onMoveEnd: () => context.read<AppsService>().saveApplicationOrderInCategory(row.category),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    );
                  },
              ),
            ),
          ),
        ],
        ),
      );
    });
  }

  FocusNode _node(_Row row, int index) => _focus.putIfAbsent(
      (row.category.id, row.tiles[index].app.packageName), FocusNode.new);

  List<_Tile> _tilesFor(Category category, Set<String> grouped, Iterable<AppFolder> folders) {
    final pending = folders.toList();
    _Tile folderTile(AppFolder folder) => (
      app: folderApp(folder),
      folder: folder,
    );
    final tiles = <_Tile>[];
    for (final app in category.applications) {
      if (!grouped.contains(app.packageName)) {
        tiles.add((app: app, folder: null));
        continue;
      }
      final index = pending.indexWhere((folder) => folder.packages.contains(app.packageName));
      if (index >= 0) tiles.add(folderTile(pending.removeAt(index)));
    }
    return [...tiles, ...pending.map(folderTile)];
  }

  KeyEventResult _navigate(LogicalKeyboardKey? key, List<_Row> rows, int row, int column,
      int visibleRows, double extent, double width) {
    final horizontal = key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight;
    final vertical = key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown;
    if (!horizontal && !vertical) return KeyEventResult.ignored;
    if (_movingFocus) return KeyEventResult.handled;
    if (_expanded && row == 0 && key == LogicalKeyboardKey.arrowUp) {
      if (_vertical.hasClients) _vertical.jumpTo(0);
      setState(() => _expanded = false);
      return KeyEventResult.ignored;
    }
    if (!_expanded && key == LogicalKeyboardKey.arrowDown && rows.length > 1) {
      setState(() => _expanded = true);
      final target = rows[1];
      final nextColumn = min(_rowPosition[target.category.id] ?? column, target.tiles.length - 1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.isCurrentOf(context) == true) {
          _requestFocus(target, 1, nextColumn, 2, extent, width);
        }
      });
      return KeyEventResult.handled;
    }
    final rowTo = vertical ? row + (key == LogicalKeyboardKey.arrowUp ? -1 : 1) : row;
    if (rowTo < 0) return KeyEventResult.ignored;
    if (rowTo >= rows.length) return KeyEventResult.handled;
    final target = rows[rowTo];
    final columnTo = horizontal
        ? column + (key == LogicalKeyboardKey.arrowLeft ? -1 : 1)
        : min(_rowPosition[target.category.id] ?? column, target.tiles.length - 1);
    if (columnTo < 0 || columnTo >= target.tiles.length) return KeyEventResult.handled;
    _requestFocus(target, rowTo, columnTo, visibleRows, extent, width);
    return KeyEventResult.handled;
  }

  void _requestFocus(_Row target, int row, int column, int visibleRows, double extent, double width) {
    _movingFocus = true;
    _reveal(_vertical, row, extent, extent * visibleRows);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = _horizontal[target.category.id];
      if (controller != null) {
        _reveal(controller, column,
            (width - 32) / target.category.columnsCount.clamp(4, 10), width - 32);
      }
      _node(target, column).requestFocus();
      _movingFocus = false;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _reveal(ScrollController controller, int index, double extent, double viewport) {
    if (!controller.hasClients) return;
    final start = index * extent;
    final end = start + extent;
    final offset = controller.offset;
    final target = start < offset ? start : (end > offset + viewport ? end - viewport : offset);
    if ((target - offset).abs() > 0.5) {
      controller.jumpTo(target.clamp(0.0, controller.position.maxScrollExtent));
    }
  }
}
