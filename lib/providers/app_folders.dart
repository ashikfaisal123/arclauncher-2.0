import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppFolder {
  const AppFolder(this.id, this.name, this.categoryId, this.packages, {
    this.allAppsOnly = false, this.placeBefore,
  });

  final String id;
  final String name;
  final int categoryId;
  final List<String> packages;
  final bool allAppsOnly;
  final String? placeBefore;

  Map<String, Object> toJson() =>
      {'id': id, 'name': name, 'category': categoryId, 'apps': packages,
        if (allAppsOnly) 'allAppsOnly': true,
        if (placeBefore case final anchor?) 'placeBefore': anchor};
}

class AppFolders extends ChangeNotifier {
  AppFolders(this._preferences) {
    try {
      final data = jsonDecode(_preferences.getString(_key) ?? '[]');
      if (data is List) {
        _folders = [
          for (final item in data)
            if (item is Map && item['id'] is String && item['name'] is String &&
                item['category'] is int && item['apps'] is List)
              AppFolder(item['id'], item['name'], item['category'],
                  List.unmodifiable((item['apps'] as List).whereType<String>()),
                  allAppsOnly: item['allAppsOnly'] == true,
                  placeBefore: item['placeBefore'] is String ? item['placeBefore'] as String : null),
        ];
      }
    } on FormatException {
      // Recover to an empty folder list if preferences could not be read.
    }
  }

  static const _key = 'arc_app_folders';
  final SharedPreferences _preferences;
  List<AppFolder> _folders = [];
  List<AppFolder> get folders => List.unmodifiable(_folders);

  AppFolder? containing(String packageName) {
    for (final folder in _folders) {
      if (folder.packages.contains(packageName)) return folder;
    }
    return null;
  }

  void moveApp(String packageName, String? folderId, {
    String? newName, int categoryId = 0, bool allAppsOnly = false,
  }) {
    if (folderId != null && !_folders.any((folder) => folder.id == folderId)) return;
    if (folderId != null && containing(packageName)?.id == folderId) return;
    final name = newName?.trim();
    _save([
      for (final folder in _folders)
        AppFolder(folder.id, folder.name, folder.categoryId, List.unmodifiable([
          ...folder.packages.where((app) => app != packageName),
          if (folder.id == folderId) packageName,
        ]), allAppsOnly: folder.allAppsOnly, placeBefore: folder.placeBefore),
      if (name != null && name.isNotEmpty)
        AppFolder(DateTime.now().microsecondsSinceEpoch.toString(), name, categoryId, [packageName],
            allAppsOnly: allAppsOnly),
    ]);
  }

  void rename(String id, String name) {
    if (name.trim().isEmpty) return;
    _save([
      for (final folder in _folders)
        if (folder.id == id)
          AppFolder(id, name.trim(), folder.categoryId, folder.packages,
              allAppsOnly: folder.allAppsOnly, placeBefore: folder.placeBefore)
        else folder,
    ]);
  }

  void place(String id, String? before) => _save([
    for (final folder in _folders)
      if (folder.id == id)
        AppFolder(id, folder.name, folder.categoryId, folder.packages,
            allAppsOnly: folder.allAppsOnly, placeBefore: before)
      else folder,
  ]);

  void remove(String id) => _save(_folders.where((folder) => folder.id != id).toList());

  void _save(List<AppFolder> folders) {
    _folders = folders;
    _preferences.setString(_key, jsonEncode(folders.map((folder) => folder.toJson()).toList()));
    notifyListeners();
  }
}
