import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// UHD Paper's first-party Blogger feed and public image variants.
class UhdPaperFeed {
  static const topics = <String, String>{
    'Nature': 'nature',
    'Mountains': 'mountain',
    'Forest': 'forest',
    'Ocean': 'ocean',
    'Night sky': 'night sky',
    'Space': 'space',
    'Cityscapes': 'city',
    'Architecture': 'architecture',
    'Dark abstract': 'dark abstract',
    'Minimalism': 'minimalism',
    'Fantasy': 'fantasy',
    'Anime': 'anime',
    'Gaming': 'game',
    'Movies': 'movie',
    'Cars': 'car',
    'Animals': 'animal',
    'Seasonal': 'holiday',
  };
  static const labels = <String, String>{
    'Desktop · 4K collection': '4K-Wallpaper',
    'Desktop · 8K collection': '8K-Wallpaper',
    'Ultrawide collection': 'Ultrawide',
    'Featured': 'Featured',
  };
  static const qualities = <String, String>{
    'hd': 'Full HD · 1080p',
    '2k': 'QHD · 1440p',
    '4k': '4K UHD',
    '8k': '8K UHD',
  };
  static const _feedHost = 'www.uhdpaper.com';
  static const _imageHost = 'img.uhdpaper.com';
  static const _maxImageBytes = 25 * 1024 * 1024;
  static const _requestTimeout = Duration(seconds: 12);
  List<UhdPaperPost> _posts = [];
  String? _key;
  DateTime? _loadedAt;
  final _recent = <String>[];

  static Uri feedUri(String label, String query) => Uri(
    scheme: 'https',
    host: _feedHost,
    pathSegments: ['feeds', 'posts', 'default', '-', 'SFW', if (label.isNotEmpty) label],
    queryParameters: {'alt': 'json', 'max-results': '12', if (query.isNotEmpty) 'q': query},
  );

  static List<UhdPaperPost> parse(String json) {
    final root = jsonDecode(json);
    if (root is! Map || root['feed'] is! Map) return [];
    final entries = root['feed']['entry'];
    if (entries is! List) return [];
    final result = <UhdPaperPost>[];
    final imageTag = RegExp(
      r'''<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    );
    for (final entry in entries.whereType<Map>()) {
      final categories = entry['category'];
      if (categories is! List) continue;
      final labels = categories.whereType<Map>().map((item) => item['term']).toSet();
      if (!labels.contains('SFW') || labels.contains('NSFW')) continue;
      final content = entry['content'];
      if (content is! Map<String, dynamic> || content[r'$t'] is! String) continue;
      Uri? preview;
      for (final match in imageTag.allMatches(content[r'$t'] as String)) {
        final raw = match[1]!.replaceAll('&amp;', '&');
        final uri = Uri.tryParse(raw.startsWith('//') ? 'https:$raw' : raw);
        if (uri != null && uri.scheme == 'https' && uri.host == _imageHost &&
            uri.path.startsWith('/wallpaper/')) {
          preview = uri;
          break;
        }
      }
      if (preview == null) continue;
      final title = entry['title'];
      final published = entry['published'];
      final links = entry['link'];
      Uri? postUrl;
      if (links is List) {
        for (final link in links.whereType<Map>()) {
          if (link['rel'] != 'alternate' || link['href'] is! String) continue;
          final uri = Uri.tryParse(link['href'] as String);
          if (uri != null && uri.scheme == 'https' &&
              (uri.host == _feedHost || uri.host == 'uhdpaper.com')) {
            postUrl = uri;
            break;
          }
        }
      }
      result.add(UhdPaperPost(
        preview,
        title is Map && title[r'$t'] is String ? title[r'$t'] as String : 'UHD Paper',
        published is Map ? DateTime.tryParse('${published[r'$t']}') : null,
        labels.contains('8K-Wallpaper'),
        postUrl,
      ));
    }
    return result;
  }

  Future<({UhdPaperPost post, Uint8List bytes})?> next({
    required String label,
    required List<String> queries,
    required String quality,
    required bool shuffle,
  }) async {
    final key = jsonEncode([label, queries, quality, shuffle]);
    final client = HttpClient()..connectionTimeout = _requestTimeout;
    try {
      if (_key != key || _loadedAt == null ||
          DateTime.now().difference(_loadedAt!) >= const Duration(minutes: 30)) {
        final results = await Future.wait([
          for (final query in queries.isEmpty ? [''] : queries.take(8))
            _fetch(client, label, query),
        ]);
        final merged = {
          for (final list in results)
            for (final post in list) post.preview: post,
        }.values.toList();
        if (merged.isNotEmpty || _key != key) {
          if (_key != key) _recent.clear();
          _posts = merged;
          _key = key;
          _loadedAt = merged.isEmpty ? null : DateTime.now();
        }
      }
      final candidates = _posts.where((post) => !_recent.contains(post.preview.toString())).toList();
      if (candidates.isEmpty && _posts.length > 1) {
        final last = _recent.lastOrNull;
        _recent.clear();
        if (last != null) _recent.add(last);
        candidates.addAll(_posts.where((post) => post.preview.toString() != last));
      }
      if (shuffle) {
        candidates.shuffle();
      } else {
        final oldest = DateTime.fromMillisecondsSinceEpoch(0);
        candidates.sort((a, b) => (b.published ?? oldest).compareTo(a.published ?? oldest));
      }
      for (final post in candidates.take(5)) {
        for (final uri in post.variants(quality)) {
          try {
            final bytes = await _get(client, uri, _maxImageBytes, image: true, referrer: post.url);
            return (post: post, bytes: bytes);
          } on IOException {
            // An unavailable variant should not interrupt rotation.
          } on TimeoutException {
            // Try another available variant.
          }
        }
      }
      return null;
    } finally {
      client.close(force: true);
    }
  }

  void markDisplayed(UhdPaperPost post) {
    _recent.add(post.preview.toString());
    if (_recent.length > 60) _recent.removeAt(0);
  }

  static Future<List<UhdPaperPost>> _fetch(HttpClient client, String label, String query) async {
    try {
      return parse(utf8.decode(await _get(client, feedUri(label, query), 2 * 1024 * 1024)));
    } on Object {
      // A feed can be unavailable or a particular search may return no posts.
      return [];
    }
  }

  static Future<Uint8List> _get(HttpClient client, Uri url, int maxBytes,
      {bool image = false, Uri? referrer, int redirects = 0}) async {
    final request = await client.getUrl(url).timeout(_requestTimeout);
    request.followRedirects = false;
    if (referrer != null) request.headers.set('referer', referrer.toString());
    final response = await request.close().timeout(_requestTimeout);
    if (image && response.statusCode >= 300 && response.statusCode < 400 && redirects < 3) {
      final location = response.headers.value(HttpHeaders.locationHeader);
      final target = location == null ? null : url.resolve(location);
      if (target != null && target.scheme == 'https' && target.port == 443 &&
          target.userInfo.isEmpty &&
          (target.host == _imageHost || RegExp(r'^image(-\d+)?\.uhdpaper\.com$').hasMatch(target.host))) {
        await response.drain<void>().timeout(_requestTimeout);
        return _get(client, target, maxBytes, image: true, referrer: referrer, redirects: redirects + 1);
      }
    }
    if (response.statusCode != HttpStatus.ok || response.contentLength > maxBytes ||
        (image && response.headers.contentType?.primaryType != 'image')) {
      request.abort();
      throw const HttpException('UHD Paper response unavailable');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final part in response.timeout(_requestTimeout)) {
      if (bytes.length + part.length > maxBytes) throw const HttpException('UHD Paper response too large');
      bytes.add(part);
    }
    return bytes.takeBytes();
  }
}

class UhdPaperPost {
  const UhdPaperPost(this.preview, this.title, this.published, this.is8k, this.url);
  final Uri preview;
  final String title;
  final DateTime? published;
  final bool is8k;
  final Uri? url;

  Iterable<Uri> variants(String quality) sync* {
    // Current feed images have extensionless paths. Older entries may already
    // link a concrete image and are used directly.
    if (preview.pathSegments.last.contains('@') && !preview.pathSegments.last.contains('.')) {
      final tiers = <String>[
        if (quality == '8k' && is8k) '8k',
        if (quality == '8k' || quality == '4k') '4k',
        if (quality != 'hd') '2k',
        'hd',
      ];
      for (final tier in tiers) {
        yield Uri(scheme: 'https', host: preview.host, path: '${preview.path}-pc-$tier.jpg');
      }
    }
    yield preview;
  }
}
