import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app.dart';
import '../models/category.dart';
import '../providers/app_folders.dart';
import '../providers/apps_service.dart';
import '../providers/settings_service.dart';
import 'app_card.dart';

Future<String?> _folderName(BuildContext context, String title, [String initial = '']) =>
    showDialog<String>(
      context: context,
      builder: (dialog) {
        var name = initial;
        return AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: initial,
          autofocus: true,
          maxLength: 40,
          onChanged: (value) => name = value,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: 'Folder name'),
          onFieldSubmitted: (value) => Navigator.pop(dialog, value.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialog, name.trim()), child: const Text('Save')),
        ],
      );
      },
    );

App folderApp(AppFolder folder) =>
    App(packageName: 'folder:${folder.id}', name: folder.name, version: '', hidden: false);

Future<void> chooseAppFolder(BuildContext context, App app, int categoryId,
    {bool allAppsList = false}) async {
  final store = context.read<AppFolders>();
  final current = store.containing(app.packageName);
  final selected = await showDialog<String>(
    context: context,
    builder: (dialog) => SimpleDialog(
      title: Text('Move ${app.name} to folder'),
      children: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(dialog, 'new'),
          child: const Text('New folder'),
        ),
        for (final folder in store.folders)
          if (folder.id != current?.id && (allAppsList || !folder.allAppsOnly))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, folder.id),
              child: Text(folder.name),
            ),
        if (current != null)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, 'remove'),
            child: const Text('Remove from folder'),
          ),
      ],
    ),
  );
  if (!context.mounted || selected == null) return;
  if (selected == 'new') {
    final name = await _folderName(context, 'New folder');
    if (context.mounted && name != null && name.isNotEmpty) {
      store.moveApp(app.packageName, null, newName: name,
          categoryId: current?.categoryId ?? categoryId, allAppsOnly: allAppsList);
    }
  } else {
    store.moveApp(app.packageName, selected == 'remove' ? null : selected);
  }
}

Future<void> openAppFolder(BuildContext context, AppFolder folder, Category category,
        {bool allAppsList = false}) =>
    showDialog<void>(
      context: context,
      barrierColor: Colors.black26,
      builder: (context) => Consumer2<AppFolders, AppsService>(
        builder: (context, store, apps, _) {
          final current = store.folders.where((item) => item.id == folder.id).firstOrNull;
          if (current == null) return const SizedBox.shrink();
          final members = current.packages.map(apps.getApplication)
              .whereType<App>().where((app) => !app.hidden).toList();
          return Dialog(
            alignment: Alignment.bottomCenter,
            insetPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            backgroundColor: const Color(0xEE141821),
            child: SizedBox(
              width: math.min(660, MediaQuery.sizeOf(context).width - 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(current.name, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    if (members.isEmpty)
                      const Text('This folder is empty.')
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 270),
                        child: GridView.builder(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(4),
                          itemCount: members.length,
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisExtent: 106,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                          ),
                          itemBuilder: (context, index) {
                            final app = members[index];
                            return AppCard(
                              key: ValueKey(app.packageName),
                              application: app,
                              category: category,
                              autofocus: index == 0,
                              enforceAspectRatio: false,
                              showCategoryActions: false,
                              allAppsList: allAppsList,
                              open: () {
                                Navigator.of(context).pop();
                                unawaited(apps.launchApp(app));
                              },
                              onMove: (_) {},
                              onMoveEnd: () {},
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

Future<void> appFolderOptions(BuildContext context, AppFolder folder,
    {List<App>? positionTargets}) async {
  final store = context.read<AppFolders>();
  final action = await showDialog<String>(
    context: context,
    builder: (dialog) => SimpleDialog(
      title: Text(folder.name),
      children: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(dialog, 'rename'),
          child: const Text('Rename folder'),
        ),
        if (positionTargets != null)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, 'position'),
            child: const Text('Position in All apps'),
          ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(dialog, 'remove'),
          child: const Text('Remove folder and ungroup apps'),
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  if (action == 'rename') {
    final name = await _folderName(context, 'Rename folder', folder.name);
    if (context.mounted && name != null) store.rename(folder.id, name);
  } else if (action == 'position' && positionTargets != null) {
    final before = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text('Position ${folder.name}'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, 'alphabetical'),
            child: const Text('Alphabetical order'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, ''),
            child: const Text('End of the list'),
          ),
          for (final app in positionTargets)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, app.packageName),
              child: Text('Before ${app.name}'),
            ),
        ],
      ),
    );
    if (context.mounted && before != null) store.place(folder.id, before == 'alphabetical' ? null : before);
  } else if (action == 'remove') {
    store.remove(folder.id);
  }
}

class AppFolderArtwork extends StatelessWidget {
  const AppFolderArtwork({super.key, required this.folder});
  final AppFolder folder;

  @override
  Widget build(BuildContext context) {
    final apps = context.read<AppsService>();
    final showLabel = !context.select<SettingsService, bool>((settings) => settings.showAppNamesBelowIcons);
    final members = folder.packages.map(apps.getApplication)
        .whereType<App>().where((app) => !app.hidden).take(4).toList();
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
        gradient: const LinearGradient(
          colors: [Color(0xFF30384B), Color(0xFF151923)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
              child: members.isEmpty
                  ? const Center(child: Icon(Icons.folder_outlined))
                  : LayoutBuilder(
                      builder: (context, bounds) {
                        final side = math.min(bounds.maxWidth, bounds.maxHeight);
                        return Center(
                          child: SizedBox.square(
                            dimension: side,
                            child: GridView.count(
                              crossAxisCount: 2,
                              padding: EdgeInsets.zero,
                              physics: const NeverScrollableScrollPhysics(),
                              children: [
                                for (final app in members)
                                  _FolderPreviewIcon(
                                    key: ValueKey(app.packageName),
                                    packageName: app.packageName,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
          if (showLabel) Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
            child: Text(folder.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium),
          ),
        ],
      ),
    );
  }
}

class _FolderPreviewIcon extends StatefulWidget {
  const _FolderPreviewIcon({super.key, required this.packageName});
  final String packageName;

  @override
  State<_FolderPreviewIcon> createState() => _FolderPreviewIconState();
}

class _FolderPreviewIconState extends State<_FolderPreviewIcon> {
  late final Future<Uint8List> _icon = context.read<AppsService>().getAppIcon(widget.packageName);

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _icon,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      return Padding(
        padding: const EdgeInsets.all(2),
        child: bytes != null && bytes.isNotEmpty
            ? Image.memory(bytes, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(Icons.apps))
            : const Icon(Icons.apps),
      );
    },
  );
}
