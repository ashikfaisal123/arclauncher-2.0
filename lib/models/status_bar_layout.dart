enum StatusBarItem { settings, refresh, network, wifiUsage, date, time }

enum StatusBarSide {
  left('Left'),
  center('Center'),
  right('Right');

  const StatusBarSide(this.label);
  final String label;
}

class StatusBarLayout {
  const StatusBarLayout(this._groups);

  static const defaults = StatusBarLayout({
    StatusBarSide.left: [
      StatusBarItem.settings, StatusBarItem.refresh, StatusBarItem.network, StatusBarItem.wifiUsage,
    ],
    StatusBarSide.right: [StatusBarItem.date, StatusBarItem.time],
  });

  final Map<StatusBarSide, List<StatusBarItem>> _groups;

  List<StatusBarItem> items(StatusBarSide side) => _groups[side] ?? const [];

  StatusBarSide sideOf(StatusBarItem item) =>
      StatusBarSide.values.firstWhere((side) => items(side).contains(item));

  static StatusBarLayout fromPreferences(List<String>? saved) {
    if (saved == null) return defaults;
    final groups = {for (final side in StatusBarSide.values) side: <StatusBarItem>[]};
    final seen = <StatusBarItem>{};
    for (final entry in saved) {
      final parts = entry.split(':');
      if (parts.length != 2) continue;
      final side = StatusBarSide.values.asNameMap()[parts.first];
      final item = StatusBarItem.values.asNameMap()[parts.last];
      if (side != null && item != null && seen.add(item)) groups[side]!.add(item);
    }
    for (final side in StatusBarSide.values) {
      groups[side]!.addAll(defaults.items(side).where((item) => !seen.contains(item)));
    }
    return StatusBarLayout({
      for (final entry in groups.entries) entry.key: List.unmodifiable(entry.value),
    });
  }

  List<String> toPreferences() => [
    for (final side in StatusBarSide.values)
      for (final item in items(side)) '${side.name}:${item.name}',
  ];

  StatusBarLayout move(StatusBarItem item, StatusBarSide side, {StatusBarItem? after}) {
    final updated = {
      for (final group in StatusBarSide.values)
        group: items(group).where((entry) => entry != item).toList(),
    };
    final target = updated[side]!;
    target.insert(after == null ? 0 : target.indexOf(after) + 1, item);
    return StatusBarLayout({
      for (final entry in updated.entries) entry.key: List.unmodifiable(entry.value),
    });
  }
}
