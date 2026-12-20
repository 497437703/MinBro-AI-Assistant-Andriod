import 'dart:typed_data';

/// Bundled circular-album default until 百度网盘 photos load.
const kDefaultAlbumAsset = 'assets/album/family.jpg';

/// Fixed 百度网盘 folder: 全部文件 / 照片 / 全家福. Photos still need netdisk login.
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
  final String status;
  final bool oauthBlocked;
}

/// Lists a fixed 百度网盘 folder for the home album.
///
/// This VM cannot complete Baidu OAuth (the netdisk MCP has no sign-in),
/// so the client always returns the bundled default and a status line.
/// Do not ask the user to paste app keys or tokens in chat.
class BaiduAlbumClient {
  const BaiduAlbumClient();

  static const oauthBlocked = true;

  Future<BaiduAlbumResult> listFolder(String folderPath) async {
    final path = folderPath.trim();
    if (path.isEmpty) {
      return const BaiduAlbumResult(
        photos: [AlbumPhoto.family],
        status: '未设置网盘路径，显示默认照片',
      );
    }
    return BaiduAlbumResult(
      photos: const [AlbumPhoto.family],
      status: '网盘未登录，显示默认照片（$path）',
    );
  }
}
