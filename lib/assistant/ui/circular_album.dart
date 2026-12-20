import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tablet_clock/assistant/album.dart';
import 'package:tablet_clock/theme/clock_theme.dart';

/// Circular auto-scrolling photo frame for the assistant home.
/// Photos fill the circle with [BoxFit.cover] — never stretched.
class CircularAlbum extends StatefulWidget {
  const CircularAlbum({
    super.key,
    required this.photos,
    required this.size,
    this.interval = const Duration(seconds: 6),
  });

  final List<AlbumPhoto> photos;
  final double size;
  final Duration interval;

  @override
  State<CircularAlbum> createState() => _CircularAlbumState();
}

class _CircularAlbumState extends State<CircularAlbum> {
  late final PageController _pages;
  Timer? _tick;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _pages = PageController();
    _arm();
  }

  @override
  void didUpdateWidget(CircularAlbum oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photos.length != widget.photos.length ||
        oldWidget.interval != widget.interval) {
      _index = 0;
      _arm();
    }
  }

  void _arm() {
    _tick?.cancel();
    if (widget.photos.length < 2) return;
    _tick = Timer.periodic(widget.interval, (_) {
      if (!mounted || !_pages.hasClients) return;
      _index = (_index + 1) % widget.photos.length;
      _pages.animateToPage(
        _index,
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _pages.dispose();
    super.dispose();
  }

  Widget _frame(Widget child) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: ClockColors.orange.withValues(alpha: 0.7),
            width: 3,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: ClipOval(
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _image(AlbumPhoto photo) {
    final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 2.0;
    // Decode at display pixel width only. Forcing a square decode size
    // squeezed the 1920×1280 family photo.
    final decodeWidth = (widget.size * dpr).round().clamp(128, 1024);
    Image image;
    if (photo.bytes != null && photo.bytes!.isNotEmpty) {
      image = Image.memory(
        photo.bytes!,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
      );
    } else {
      image = Image.asset(
        photo.asset ?? kDefaultAlbumAsset,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        cacheWidth: decodeWidth,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => const ColoredBox(
          color: ClockColors.surface,
          child: Icon(Icons.photo, color: ClockColors.orange, size: 56),
        ),
      );
    }
    return SizedBox.expand(child: image);
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos.isEmpty
        ? const <AlbumPhoto>[AlbumPhoto.family]
        : widget.photos;
    return KeyedSubtree(
      key: const ValueKey('assistant-album'),
      child: _frame(
        photos.length == 1
            ? _image(photos.first)
            : PageView.builder(
                controller: _pages,
                itemCount: photos.length,
                onPageChanged: (index) => _index = index,
                itemBuilder: (context, index) => _image(photos[index]),
              ),
      ),
    );
  }
}
