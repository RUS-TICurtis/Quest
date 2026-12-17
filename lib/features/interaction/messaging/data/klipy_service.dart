import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:quest/core/env/env.dart';

class KlipyMediaItem {
  final String id;
  final String title;
  final String previewUrl;
  final String mediaUrl;
  final int width;
  final int height;
  final bool isSticker;

  const KlipyMediaItem({
    required this.id,
    required this.title,
    required this.previewUrl,
    required this.mediaUrl,
    this.width = 0,
    this.height = 0,
    this.isSticker = false,
  });

  factory KlipyMediaItem.fromKlipy(
    Map<String, dynamic> json, {
    bool isSticker = false,
  }) {
    final formats = json['media_formats'] as Map<String, dynamic>? ?? {};
    final tinyGif = formats['tinygif'] as Map<String, dynamic>?;
    final gif = formats['gif'] as Map<String, dynamic>?;
    final webp = formats['webp'] as Map<String, dynamic>?;
    final tinyWebp = formats['tinywebp'] as Map<String, dynamic>?;

    // Stickers prefer transparent WebP/GIF; GIFs prefer tinygif preview + full gif.
    final preview = isSticker
        ? (tinyWebp?['url'] ?? webp?['url'] ?? tinyGif?['url'] ?? gif?['url'] ?? '')
            .toString()
        : (tinyGif?['url'] ?? webp?['url'] ?? gif?['url'] ?? '').toString();
    final full = isSticker
        ? (webp?['url'] ?? gif?['url'] ?? tinyWebp?['url'] ?? tinyGif?['url'] ?? '')
            .toString()
        : (gif?['url'] ?? webp?['url'] ?? tinyGif?['url'] ?? '').toString();

    final dims = (gif?['dims'] ?? webp?['dims'] ?? tinyGif?['dims']) as List?;
    final w = dims != null && dims.isNotEmpty ? (dims[0] as num?)?.toInt() ?? 0 : 0;
    final h = dims != null && dims.length > 1 ? (dims[1] as num?)?.toInt() ?? 0 : 0;

    return KlipyMediaItem(
      id: (json['id'] ?? '').toString(),
      title: (json['content_description'] ?? json['title'] ?? '').toString(),
      previewUrl: preview,
      mediaUrl: full,
      width: w,
      height: h,
      isSticker: isSticker,
    );
  }
}

class KlipyService {
  static const String _baseUrl = 'https://api.klipy.com/v2';

  static final Map<String, List<KlipyMediaItem>> _cache = {};

  String get _apiKey => Env.klipyApiKey;

  Future<List<KlipyMediaItem>> getTrending({
    bool stickers = false,
    int limit = 24,
  }) async {
    if (_apiKey.isEmpty) return const [];
    final cacheKey = 'trending_${stickers ? 's' : 'g'}_$limit';
    final cached = _cache[cacheKey];
    if (cached != null && cached.isNotEmpty) return cached;

    final uri = Uri.parse('$_baseUrl/featured').replace(
      queryParameters: {
        'key': _apiKey,
        'limit': '$limit',
        if (stickers) 'searchfilter': 'sticker',
      },
    );
    final items = await _fetch(uri, isSticker: stickers);
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  Future<List<KlipyMediaItem>> search(
    String query, {
    bool stickers = false,
    int limit = 24,
  }) async {
    final trimmed = query.trim();
    if (_apiKey.isEmpty || trimmed.isEmpty) {
      return getTrending(stickers: stickers, limit: limit);
    }
    final cacheKey = 'search_${stickers ? 's' : 'g'}_${trimmed}_$limit';
    final cached = _cache[cacheKey];
    if (cached != null && cached.isNotEmpty) return cached;

    final uri = Uri.parse('$_baseUrl/search').replace(
      queryParameters: {
        'key': _apiKey,
        'q': trimmed,
        'limit': '$limit',
        if (stickers) 'searchfilter': 'sticker',
      },
    );
    final items = await _fetch(uri, isSticker: stickers);
    if (items.isNotEmpty) _cache[cacheKey] = items;
    return items;
  }

  Future<List<KlipyMediaItem>> _fetch(
    Uri uri, {
    required bool isSticker,
  }) async {
    final client = HttpClient();
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
      req.headers.set('Accept', 'application/json');
      req.headers.set('X-API-Key', _apiKey);
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        debugPrint('[KlipyService] HTTP ${res.statusCode}');
        return const [];
      }
      final raw = await res.transform(utf8.decoder).join();
      final body = jsonDecode(raw) as Map<String, dynamic>;
      final results = body['results'] as List<dynamic>? ?? const [];
      return results
          .whereType<Map<String, dynamic>>()
          .map((e) => KlipyMediaItem.fromKlipy(e, isSticker: isSticker))
          .where((e) => e.mediaUrl.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('[KlipyService] Error: $e');
      return const [];
    } finally {
      client.close();
    }
  }
}
