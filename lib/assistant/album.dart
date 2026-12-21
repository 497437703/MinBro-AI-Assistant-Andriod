import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Bundled circular-album default until 百度网盘 photos load.
const kDefaultAlbumAsset = 'assets/album/family.jpg';

/// 百度网盘 folder under 全部文件. The user can change this in settings.
const kDefaultBaiduAlbumPath = '/照片/全家福';

class AlbumPhoto {
  const AlbumPhoto({
    required this.id,
    this.asset,
    this.bytes,
  });

  final String id;
  final String? asset;
  final Uint8List? bytes;

  static const family = AlbumPhoto(
    id: 'bundled-family',
    asset: kDefaultAlbumAsset,
  );
}

class BaiduAlbumResult {
  const BaiduAlbumResult({
    required this.photos,
    required this.status,
    this.oauthBlocked = true,
  });

  final List<AlbumPhoto> photos;

  /// Shown only in settings. The home screen does not use this as a caption.
  final String status;
  final bool oauthBlocked;
}

const _familyAlbum = BaiduAlbumResult(
  photos: [AlbumPhoto.family],
  status: '',
  oauthBlocked: true,
);

/// Lists the configured 百度网盘 folder. Without a token, the bundled
/// family photo is used and [BaiduAlbumResult.status] stays empty.
class BaiduAlbumClient {
  const BaiduAlbumClient({this.client});

  final http.Client? client;

  Future<BaiduAlbumResult> listFolder(
    String folderPath, {
    String accessToken = '',
  }) async {
    final token = accessToken.trim();
    if (token.isEmpty) return _familyAlbum;
    final dir = folderPath.trim().isEmpty ? kDefaultBaiduAlbumPath : folderPath.trim();
    final httpClient = client ?? http.Client();
    final closeClient = client == null;
    try {
      final listed = await httpClient
          .get(
            Uri.https('pan.baidu.com', '/rest/2.0/xpan/file', {
              'method': 'list',
              'dir': dir,
              'web': '1',
              'order': 'name',
              'access_token': token,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (listed.statusCode != 200) return _familyAlbum;
      final body = jsonDecode(listed.body);
      if (body is! Map || body['errno'] != 0) return _familyAlbum;
      final raw = body['list'];
      if (raw is! List) return _familyAlbum;
      final photos = <AlbumPhoto>[];
      for (final item in raw) {
        if (photos.length >= 8) break;
        if (item is! Map) continue;
        final name = (item['server_filename'] as String? ?? '').trim();
        if (!_isImage(name) && item['category'] != 3) continue;
        final thumbs = item['thumbs'];
        final url = _thumbUrl(thumbs);
        if (url == null) continue;
        final bytes = await _download(httpClient, url);
        if (bytes == null || bytes.isEmpty) continue;
        photos.add(AlbumPhoto(id: name.isEmpty ? url : name, bytes: bytes));
      }
      if (photos.isEmpty) {
        return const BaiduAlbumResult(
          photos: [AlbumPhoto.family],
          status: '',
          oauthBlocked: false,
        );
      }
      return BaiduAlbumResult(photos: photos, status: '', oauthBlocked: false);
    } catch (_) {
      return _familyAlbum;
    } finally {
      if (closeClient) httpClient.close();
    }
  }

  bool _isImage(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  String? _thumbUrl(Object? thumbs) {
    if (thumbs is! Map) return null;
    for (final key in ['url3', 'url2', 'url1']) {
      final value = thumbs[key];
      if (value is String && value.startsWith('https://')) return value;
    }
    return null;
  }

  Future<Uint8List?> _download(http.Client httpClient, String url) async {
    try {
      final response = await httpClient.get(Uri.parse(url)).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) return null;
      return response.bodyBytes;
    } catch (_) {
      return null;
    }
  }
}
