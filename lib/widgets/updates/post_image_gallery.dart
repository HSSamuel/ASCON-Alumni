import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

class PostImageGallery extends StatelessWidget {
  final List<String> images;
  final bool isDark;

  const PostImageGallery({super.key, required this.images, required this.isDark});

  void _openGallery(BuildContext context, int index) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => FullScreenGallery(images: images, initialIndex: index),
      ),
    );
  }

  Widget _buildNetworkImg(
    String url, {
    required BoxFit fit,
    bool isBackdrop = false,
    int cacheWidth = 900,
  }) {
    if (kIsWeb) {
      return Image.network(
        url,
        fit: fit,
        loadingBuilder: isBackdrop
            ? null
            : (context, child, progress) {
                if (progress == null) return child;
                return SizedBox(
                  height: 260,
                  width: double.infinity,
                  child: Container(
                    color: isDark ? Colors.grey[900] : Colors.grey[200],
                    alignment: Alignment.center,
                    child: const CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              },
        errorBuilder: (_, __, ___) => isBackdrop
            ? const SizedBox.shrink()
            : Container(
                height: 240,
                color: isDark ? Colors.grey[900] : Colors.grey[200],
                alignment: Alignment.center,
                child: const Icon(Icons.broken_image, color: Colors.grey),
              ),
      );
    }

    return CachedNetworkImage(
      imageUrl: url,
      memCacheWidth: isBackdrop ? 200 : cacheWidth,
      fit: fit,
      placeholder: (_, __) => isBackdrop
          ? const SizedBox.shrink()
          : Container(
              height: 260,
              color: isDark ? Colors.grey[900] : Colors.grey[200],
            ),
      errorWidget: (_, __, ___) => isBackdrop
          ? const SizedBox.shrink()
          : Container(
              height: 240,
              color: isDark ? Colors.grey[900] : Colors.grey[200],
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image, color: Colors.grey),
            ),
    );
  }

  Widget _buildGridTile(BuildContext context, int index) {
    return GestureDetector(
      onTap: () => _openGallery(context, index),
      child: _buildNetworkImg(
        images[index],
        fit: BoxFit.cover,
        cacheWidth: 800,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) return const SizedBox.shrink();

    const double spacing = 3.0;

    // 1 Image: Ambient blurred backdrop + crisp floating poster (zero grey bars, zero flyer clipping)
    if (images.length == 1) {
      final String url = images.first;
      return GestureDetector(
        onTap: () => _openGallery(context, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: double.infinity,
            height: 360,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Blurred ambient backdrop
                ClipRect(
                  child: Transform.scale(
                    scale: 1.15,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(
                        sigmaX: 22,
                        sigmaY: 22,
                        tileMode: TileMode.clamp,
                      ),
                      child: _buildNetworkImg(
                        url,
                        fit: BoxFit.cover,
                        isBackdrop: true,
                      ),
                    ),
                  ),
                ),
                // Soft contrast scrim
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: isDark ? 0.40 : 0.18),
                        Colors.black.withValues(alpha: isDark ? 0.56 : 0.30),
                      ],
                    ),
                  ),
                ),
                // Crisp centered uncropped image
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.30),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: _buildNetworkImg(
                          url,
                          fit: BoxFit.contain,
                          cacheWidth: 1200,
                        ),
                      ),
                    ),
                  ),
                ),
                // Subtle glass expand pill
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                    ),
                    child: const Icon(
                      Icons.open_in_full_rounded,
                      color: Colors.white,
                      size: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 2 Images: Split 50/50 horizontally
    if (images.length == 2) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 260,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _buildGridTile(context, 0)),
              const SizedBox(width: spacing),
              Expanded(child: _buildGridTile(context, 1)),
            ],
          ),
        ),
      );
    }

    // 3 or more Images: 1 large on left, 2 stacked on right
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 320,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 2,
              child: _buildGridTile(context, 0),
            ),
            const SizedBox(width: spacing),
            Expanded(
              flex: 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _buildGridTile(context, 1)),
                  const SizedBox(height: spacing),
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _buildGridTile(context, 2),
                        if (images.length > 3)
                          GestureDetector(
                            onTap: () => _openGallery(context, 2),
                            child: Container(
                              color: Colors.black.withValues(alpha: 0.52),
                              alignment: Alignment.center,
                              child: Text(
                                '+${images.length - 3}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Full Screen Swipeable Gallery
class FullScreenGallery extends StatefulWidget {
  final List<String> images;
  final int initialIndex;

  const FullScreenGallery({super.key, required this.images, required this.initialIndex});

  @override
  State<FullScreenGallery> createState() => _FullScreenGalleryState();
}

class _FullScreenGalleryState extends State<FullScreenGallery> {
  late PageController _pageController;
  late int _currentIndex;
  
  // ✅ FIX 1: Add a state variable to track if the current image is zoomed in
  bool _isZoomed = false;

  @override
  void initState() {
    super.initState();
    final int maxIdx = widget.images.isEmpty ? 0 : widget.images.length - 1;
    _currentIndex = widget.initialIndex.clamp(0, maxIdx);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.4),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: widget.images.length > 1 
          ? Text("${_currentIndex + 1} / ${widget.images.length}", style: const TextStyle(color: Colors.white, fontSize: 16))
          : null,
      ),
      body: PageView.builder(
        controller: _pageController,
        // ✅ FIX 2: Dynamically lock the PageView physics to prevent it from stealing the pan gesture
        physics: _isZoomed ? const NeverScrollableScrollPhysics() : const BouncingScrollPhysics(),
        itemCount: widget.images.length,
        onPageChanged: (index) => setState(() {
          _currentIndex = index;
          _isZoomed = false;
        }),
        itemBuilder: (context, index) {
          return _ZoomableGalleryImage(
            imageUrl: widget.images[index],
            // ✅ FIX 3: Receive the zoom state from the child InteractiveViewer
            onZoomChanged: (isZoomed) {
              if (mounted && _isZoomed != isZoomed) {
                setState(() => _isZoomed = isZoomed);
              }
            },
          );
        },
      ),
    );
  }
}

class _ZoomableGalleryImage extends StatefulWidget {
  final String imageUrl;
  final ValueChanged<bool> onZoomChanged; // ✅ Added callback

  const _ZoomableGalleryImage({
    required this.imageUrl, 
    required this.onZoomChanged
  });

  @override
  State<_ZoomableGalleryImage> createState() => _ZoomableGalleryImageState();
}

class _ZoomableGalleryImageState extends State<_ZoomableGalleryImage>
    with SingleTickerProviderStateMixin {
  static const double _maxScale = 6.0;

  late TransformationController _transformationController;
  late AnimationController _animationController;
  Animation<Matrix4>? _animation;
  TapDownDetails? _doubleTapDetails;

  ImageStream? _imageStream;
  ImageStreamListener? _imageStreamListener;
  Size? _naturalImageSize;
  Size _viewportSize = Size.zero;
  bool _isClamping = false;
  bool _isCurrentlyZoomed = false;

  @override
  void initState() {
    super.initState();
    _transformationController = TransformationController()
      ..addListener(_onTransformationChanged);

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    )..addListener(() {
        final anim = _animation;
        if (anim != null) {
          _transformationController.value = anim.value;
        }
      });

    _resolveImageSize();
  }

  @override
  void didUpdateWidget(covariant _ZoomableGalleryImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _naturalImageSize = null;
      _transformationController.value = Matrix4.identity();
      _resolveImageSize();
    }
  }

  void _detachImageStream() {
    if (_imageStream != null && _imageStreamListener != null) {
      _imageStream!.removeListener(_imageStreamListener!);
    }
    _imageStream = null;
    _imageStreamListener = null;
  }

  void _resolveImageSize() {
    _detachImageStream();
    if (!widget.imageUrl.startsWith('http')) return;

    final ImageProvider<Object> provider;
    if (kIsWeb) {
      provider = NetworkImage(widget.imageUrl);
    } else {
      provider = CachedNetworkImageProvider(widget.imageUrl);
    }
    final stream = provider.resolve(ImageConfiguration.empty);
    _imageStream = stream;
    _imageStreamListener = ImageStreamListener(
      (ImageInfo info, bool _) {
        final nextSize = Size(
          info.image.width.toDouble(),
          info.image.height.toDouble(),
        );
        if (mounted && _naturalImageSize != nextSize) {
          _naturalImageSize = nextSize;
          _onTransformationChanged();
        }
      },
      onError: (_, __) {},
    );
    stream.addListener(_imageStreamListener!);
  }

  Size _computeFittedSize(Size viewport) {
    final natural = _naturalImageSize;
    if (natural == null || natural.width <= 0 || natural.height <= 0) {
      return viewport;
    }
    final double fitScale = math.min(
      viewport.width / natural.width,
      viewport.height / natural.height,
    );
    return Size(natural.width * fitScale, natural.height * fitScale);
  }

  Matrix4 _clampMatrix(Matrix4 matrix, Size viewport) {
    if (viewport.width <= 0 || viewport.height <= 0) return matrix;
    final double s = matrix.getMaxScaleOnAxis().clamp(1.0, _maxScale);
    if (s <= 1.001) return Matrix4.identity();

    final Size fitted = _computeFittedSize(viewport);
    final double offsetX = (viewport.width - fitted.width) / 2.0;
    final double offsetY = (viewport.height - fitted.height) / 2.0;
    final double scaledW = fitted.width * s;
    final double scaledH = fitted.height * s;

    final double tx = matrix.storage[12];
    final double ty = matrix.storage[13];

    final double clampedTx = scaledW <= viewport.width
        ? (1.0 - s) * viewport.width / 2.0
        : tx.clamp(
            viewport.width - s * (offsetX + fitted.width),
            -s * offsetX,
          );

    final double clampedTy = scaledH <= viewport.height
        ? (1.0 - s) * viewport.height / 2.0
        : ty.clamp(
            viewport.height - s * (offsetY + fitted.height),
            -s * offsetY,
          );

    return Matrix4.diagonal3Values(s, s, 1.0)
      ..setTranslationRaw(clampedTx, clampedTy, 0.0);
  }

  void _onTransformationChanged() {
    if (_isClamping) return;

    if (_viewportSize != Size.zero) {
      final current = _transformationController.value;
      final clamped = _clampMatrix(current, _viewportSize);
      final double ds = (clamped.storage[0] - current.storage[0]).abs();
      final double dx = (clamped.storage[12] - current.storage[12]).abs();
      final double dy = (clamped.storage[13] - current.storage[13]).abs();
      if (ds > 0.001 || dx > 0.5 || dy > 0.5) {
        _isClamping = true;
        _transformationController.value = clamped;
        _isClamping = false;
      }
    }

    final scale = _transformationController.value.getMaxScaleOnAxis();
    final bool isZoomed = scale > 1.01;

    if (_isCurrentlyZoomed != isZoomed) {
      _isCurrentlyZoomed = isZoomed;
      widget.onZoomChanged(isZoomed);
    }
  }

  @override
  void dispose() {
    _detachImageStream();
    _transformationController.removeListener(_onTransformationChanged);
    _transformationController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  void _handleDoubleTapDown(TapDownDetails details) =>
      _doubleTapDetails = details;

  void _handleDoubleTap() {
    if (_animationController.isAnimating) return;
    final position = _doubleTapDetails?.localPosition;
    if (position == null) return;

    final Size viewport =
        _viewportSize != Size.zero ? _viewportSize : MediaQuery.sizeOf(context);
    final bool isZoomed =
        _transformationController.value.getMaxScaleOnAxis() > 1.05;

    if (isZoomed) {
      _animation = Matrix4Tween(
        begin: _transformationController.value,
        end: Matrix4.identity(),
      ).animate(
          CurveTween(curve: Curves.easeInOut).animate(_animationController));
      _animationController.forward(from: 0);
    } else {
      final Size fitted = _computeFittedSize(viewport);
      final double fillScale = math.max(
        fitted.width > 0 ? viewport.width / fitted.width : 1.0,
        fitted.height > 0 ? viewport.height / fitted.height : 1.0,
      );
      final double scale = fillScale.clamp(2.5, 4.5);

      final double rawX = -position.dx * (scale - 1.0);
      final double rawY = -position.dy * (scale - 1.0);
      final Matrix4 rawTarget = Matrix4.diagonal3Values(scale, scale, 1.0)
        ..setTranslationRaw(rawX, rawY, 0.0);
      final Matrix4 zoomedMatrix = _clampMatrix(rawTarget, viewport);

      _animation = Matrix4Tween(
        begin: _transformationController.value,
        end: zoomedMatrix,
      ).animate(
          CurveTween(curve: Curves.easeInOut).animate(_animationController));
      _animationController.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewportSize = constraints.biggest;
        return GestureDetector(
          onDoubleTapDown: _handleDoubleTapDown,
          onDoubleTap: _handleDoubleTap,
          child: SizedBox.expand(
            child: InteractiveViewer(
              transformationController: _transformationController,
              panEnabled: true,
              boundaryMargin: EdgeInsets.zero,
              minScale: 1.0,
              maxScale: _maxScale,
              child: SizedBox.expand(
                child: kIsWeb
                    ? Image.network(
                        widget.imageUrl,
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return const Center(
                            child:
                                CircularProgressIndicator(color: Colors.white),
                          );
                        },
                        errorBuilder: (context, error, stackTrace) =>
                            const Center(
                          child: Icon(
                            Icons.broken_image,
                            color: Colors.white38,
                            size: 60,
                          ),
                        ),
                      )
                    : CachedNetworkImage(
                        imageUrl: widget.imageUrl,
                        fit: BoxFit.contain,
                        placeholder: (context, url) => const Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                        errorWidget: (context, url, error) => const Center(
                          child: Icon(
                            Icons.broken_image,
                            color: Colors.white38,
                            size: 60,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}