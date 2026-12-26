import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;

class FullScreenImage extends StatefulWidget {
  final String? imageUrl;
  final String heroTag;

  const FullScreenImage({
    super.key,
    required this.imageUrl,
    required this.heroTag,
  });

  @override
  State<FullScreenImage> createState() => _FullScreenImageState();
}

// ✅ FIX: Added SingleTickerProviderStateMixin for the Double-tap Zoom Animation
class _FullScreenImageState extends State<FullScreenImage>
    with SingleTickerProviderStateMixin {
  static const int _maxShareBytes = 20 * 1024 * 1024; // 20 MB cap
  bool _showUI = true;
  bool _isSharing = false;
  bool _enteredImmersive = false;
  Uint8List? _decodedBase64Bytes;

  static const double _maxScale = 8.0;

  late TransformationController _transformationController;
  late AnimationController _animationController;
  Animation<Matrix4>? _animation;
  TapDownDetails? _doubleTapDetails;

  ImageStream? _imageStream;
  ImageStreamListener? _imageStreamListener;
  Size? _naturalImageSize;
  Size _viewportSize = Size.zero;
  bool _isClamping = false;

  @override
  void initState() {
    super.initState();
    _decodeBase64IfNeeded();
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
  void didUpdateWidget(covariant FullScreenImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _decodeBase64IfNeeded();
      _naturalImageSize = null;
      _transformationController.value = Matrix4.identity();
      _resolveImageSize();
    }
  }

  void _decodeBase64IfNeeded() {
    _decodedBase64Bytes = null;
    final url = widget.imageUrl;
    if (url == null || url.isEmpty || url.startsWith('http')) return;
    try {
      final cleanBase64 = url.contains(',') ? url.split(',').last : url;
      _decodedBase64Bytes = base64Decode(cleanBase64);
    } catch (_) {
      _decodedBase64Bytes = null;
    }
  }

  ImageProvider<Object>? _currentImageProvider() {
    final url = widget.imageUrl;
    if (url != null && url.startsWith('http')) {
      if (kIsWeb) {
        return NetworkImage(url);
      }
      return CachedNetworkImageProvider(url);
    }
    if (_decodedBase64Bytes != null) {
      return MemoryImage(_decodedBase64Bytes!);
    }
    return null;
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
    final provider = _currentImageProvider();
    if (provider == null) return;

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
    if (_isClamping || _viewportSize == Size.zero) return;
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

  @override
  void dispose() {
    _detachImageStream();
    if (!kIsWeb && _enteredImmersive) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _transformationController.removeListener(_onTransformationChanged);
    _transformationController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  // ✅ Register double-tap location to zoom into the specific tapped point
  void _handleDoubleTapDown(TapDownDetails details) {
    _doubleTapDetails = details;
  }

  void _handleDoubleTap() {
    if (_animationController.isAnimating) return;

    final position = _doubleTapDetails?.localPosition;
    if (position == null) return;

    final Size viewport =
        _viewportSize != Size.zero ? _viewportSize : MediaQuery.sizeOf(context);
    final bool isZoomed =
        _transformationController.value.getMaxScaleOnAxis() > 1.05;

    if (isZoomed) {
      // Zoom out to normal
      _animation = Matrix4Tween(
        begin: _transformationController.value,
        end: Matrix4.identity(),
      ).animate(
          CurveTween(curve: Curves.easeInOut).animate(_animationController));
      _animationController.forward(from: 0);
    } else {
      // Zoom to fill viewport without exposing empty dark space around the image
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

  (String ext, String mime) _resolveImageFormat(String? contentType) {
    final ct = (contentType ?? '').toLowerCase();
    if (ct.contains('jpeg') || ct.contains('jpg')) {
      return ('jpg', 'image/jpeg');
    }
    if (ct.contains('webp')) return ('webp', 'image/webp');
    if (ct.contains('gif')) return ('gif', 'image/gif');
    if (ct.contains('png')) return ('png', 'image/png');

    final urlLower = (widget.imageUrl ?? '').toLowerCase();
    if (urlLower.contains('.jpg') || urlLower.contains('.jpeg')) {
      return ('jpg', 'image/jpeg');
    }
    if (urlLower.contains('.webp')) return ('webp', 'image/webp');
    if (urlLower.contains('.gif')) return ('gif', 'image/gif');
    return ('png', 'image/png');
  }

  Future<void> _shareImage(BuildContext context) async {
    if (_isSharing || widget.imageUrl == null || widget.imageUrl!.isEmpty) {
      return;
    }
    setState(() => _isSharing = true);

    try {
      Uint8List bytes;
      String? detectedContentType;

      if (widget.imageUrl!.startsWith('http')) {
        final response = await http
            .get(Uri.parse(widget.imageUrl!))
            .timeout(const Duration(seconds: 15));
        if (response.statusCode != 200) {
          throw Exception("HTTP ${response.statusCode}");
        }
        if (response.bodyBytes.length > _maxShareBytes) {
          throw Exception("Image too large to share");
        }
        bytes = response.bodyBytes;
        detectedContentType = response.headers['content-type'];
      } else {
        if (_decodedBase64Bytes == null) {
          throw Exception("Invalid image data");
        }
        bytes = _decodedBase64Bytes!;
        if (widget.imageUrl!.startsWith('data:')) {
          detectedContentType =
              widget.imageUrl!.split(';').first.replaceFirst('data:', '');
        }
      }

      final (ext, mime) = _resolveImageFormat(detectedContentType);
      final String fileName = "ascon_shared_image.$ext";

      if (kIsWeb) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(bytes, mimeType: mime, name: fileName)],
            text: 'Check out this image!',
          ),
        );
      } else {
        final tempDir = await getTemporaryDirectory();
        final file = File('${tempDir.path}/$fileName');
        await file.writeAsBytes(bytes, flush: true);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: mime)],
            text: 'Check out this image!',
          ),
        );
      }
    } catch (e) {
      debugPrint("Share Error: $e");
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Could not share image"),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true, 
      
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: IgnorePointer(
          ignoring: !_showUI,
          child: AnimatedOpacity(
            opacity: _showUI ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 250),
            child: AppBar(
            backgroundColor: Colors.black.withValues(alpha: 0.4),
            elevation: 0,
            iconTheme: const IconThemeData(color: Colors.white),
            leading: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
            actions: [
              IconButton(
                icon: _isSharing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.share),
                onPressed: _isSharing ? null : () => _shareImage(context),
                tooltip: "Share Image",
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
        ),
      ),
      
      body: LayoutBuilder(
        builder: (context, constraints) {
          _viewportSize = constraints.biggest;
          return GestureDetector(
            onTap: () {
              setState(() {
                _showUI = !_showUI;
                if (!kIsWeb) {
                  if (_showUI) {
                    SystemChrome.setEnabledSystemUIMode(
                        SystemUiMode.edgeToEdge);
                    _enteredImmersive = false;
                  } else {
                    SystemChrome.setEnabledSystemUIMode(
                        SystemUiMode.immersiveSticky);
                    _enteredImmersive = true;
                  }
                }
              });
            },
            onDoubleTapDown: _handleDoubleTapDown,
            onDoubleTap: _handleDoubleTap,
            child: SizedBox.expand(
              child: InteractiveViewer(
                transformationController: _transformationController,
                panEnabled: true,
                boundaryMargin: EdgeInsets.zero,
                minScale: 1.0,
                maxScale: _maxScale,
                child: Hero(
                  tag: widget.heroTag,
                  child: SizedBox.expand(
                    child: _buildSafeImage(),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSafeImage() {
    if (widget.imageUrl != null && widget.imageUrl!.startsWith('http')) {
      if (kIsWeb) {
        return Image.network(
          widget.imageUrl!,
          fit: BoxFit.contain,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return const Center(
              child: CircularProgressIndicator(color: Colors.white),
            );
          },
          errorBuilder: (context, error, stackTrace) => _buildFallbackIcon(),
        );
      }
      return CachedNetworkImage(
        imageUrl: widget.imageUrl!,
        fit: BoxFit.contain,
        placeholder: (context, url) => const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
        errorWidget: (context, url, error) => _buildFallbackIcon(),
      );
    }

    if (_decodedBase64Bytes != null) {
      return Image.memory(
        _decodedBase64Bytes!,
        fit: BoxFit.contain,
        errorBuilder: (c, e, s) => _buildFallbackIcon(),
      );
    }

    return _buildFallbackIcon();
  }

  Widget _buildFallbackIcon() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min, 
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.broken_image, size: 60, color: Colors.white38), 
          SizedBox(height: 12),
          Text(
            "Image could not load", 
            style: TextStyle(color: Colors.white38, fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}