import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../services/data_service.dart';
import '../widgets/editorial_detail_widgets.dart';
import '../widgets/full_screen_image.dart';
import '../widgets/updates/post_image_gallery.dart';

class ProgrammeDetailScreen extends StatefulWidget {
  final Map<String, dynamic> programme;

  const ProgrammeDetailScreen({super.key, required this.programme});

  @override
  State<ProgrammeDetailScreen> createState() => _ProgrammeDetailScreenState();
}

class _ProgrammeDetailScreenState extends State<ProgrammeDetailScreen> {
  final DataService _dataService = DataService();
  late Map<String, dynamic> _programme;
  bool _isLoading = false;
  String? _fetchError;

  @override
  void initState() {
    super.initState();
    _programme = Map<String, dynamic>.from(widget.programme);

    final String? idToFetch = (_programme['id'] ?? _programme['_id'])?.toString();
    if ((_programme['description'] == null || _programme['fee'] == null) &&
        idToFetch != null &&
        idToFetch.isNotEmpty) {
      _fetchFullProgrammeDetails(idToFetch);
    }
  }

  Future<void> _fetchFullProgrammeDetails(String id) async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _fetchError = null;
    });
    try {
      final fullData = await _dataService.fetchProgrammeById(id);
      if (!mounted) return;
      if (fullData != null) {
        setState(() {
          _programme = fullData;
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _fetchError = "Could not load programme details.";
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _fetchError = "Could not load programme details.";
        });
      }
    }
  }

  void _handleBack() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      context.go('/home');
    }
  }

  bool _isMeaningfulValue(String val) {
    final lower = val.trim().toLowerCase();
    if (lower.isEmpty) return false;
    const ignored = {
      'nil',
      'n/a',
      'none',
      '-',
      'tba',
      'tbd',
      'check flyer',
      'see flyer',
      'check poster',
      'not specified',
    };
    return !ignored.contains(lower);
  }

  void _openFlyerViewer(List<String> images, String id) {
    if (images.isEmpty) return;
    final bool allNetwork =
        images.length > 1 && images.every((u) => u.startsWith('http'));
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => allNetwork
            ? FullScreenGallery(images: images, initialIndex: 0)
            : FullScreenImage(
                imageUrl: images.first,
                heroTag: 'prog_img_${id}_0',
              ),
      ),
    );
  }

  Future<void> _shareProgramme(
    String id,
    String title,
    String duration,
    String fee,
    String location,
    String description,
  ) async {
    try {
      final String shareCode =
          (_programme['shareCode'] ?? '').toString().trim();
      final String publicId = shareCode.isNotEmpty ? shareCode : id;
      final String link = publicId.isNotEmpty
          ? AppConfig.shareUrl('programme', publicId)
          : AppConfig.webAppUrl;
      final String shareText = "$title\n$link";

      await SharePlus.instance.share(
        ShareParams(text: shareText, subject: "ASCON Programme: $title"),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? const Color(0xFF34D399) : primaryColor;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    final String rawId = (_programme['id'] ?? _programme['_id'] ?? '').toString();
    final String id = rawId.isNotEmpty ? rawId : 'prog';
    final List<String> images = extractEditorialImages(_programme);
    final String title =
        (_programme['title'] ?? 'ASCON Programme').toString().trim();
    final String rawDescription =
        (_programme['description'] ?? '').toString().trim();
    final String duration = (_programme['duration'] ?? '').toString().trim();
    final String fee = (_programme['fee'] ?? '').toString().trim();
    final String location = (_programme['location'] ?? '').toString().trim();

    final bool hasDuration = _isMeaningfulValue(duration);
    final bool hasFee = _isMeaningfulValue(fee);
    final bool hasLocation = _isMeaningfulValue(location);

    final DateTime? createdAt =
        DateTime.tryParse((_programme['createdAt'] ?? '').toString())
            ?.toLocal();
    final String publishedDate =
        createdAt != null ? DateFormat('MMM d, y').format(createdAt) : '';

    Widget buildActionBar() {
      final Widget shareBtn = OutlinedButton.icon(
        onPressed: () =>
            _shareProgramme(rawId, title, duration, fee, location, rawDescription),
        icon: Icon(Icons.share_outlined, size: 17, color: textColor),
        label: Text(
          images.isNotEmpty ? "Share" : "Share Programme Brief",
          style: AppFonts.text(
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
            color: textColor,
          ),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: cardColor,
          side: BorderSide(color: borderColor),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );

      if (images.isEmpty) {
        return SizedBox(width: double.infinity, child: shareBtn);
      }

      return Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _openFlyerViewer(images, id),
              icon: const Icon(Icons.open_in_full_rounded, size: 17),
              label: Text(
                images.length > 1
                    ? "View Flyers (${images.length})"
                    : "View Full Flyer",
                style: AppFonts.text(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          shareBtn,
        ],
      );
    }

    Widget buildContentColumn() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981)
                      .withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  "ASCON PROGRAMME",
                  style: AppFonts.text(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: isDark
                        ? const Color(0xFF34D399)
                        : const Color(0xFF047857),
                  ),
                ),
              ),
              if (publishedDate.isNotEmpty)
                Text(
                  "Posted $publishedDate",
                  style: AppFonts.text(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: subTextColor,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: AppFonts.display(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: textColor,
              height: 1.22,
              letterSpacing: -0.3,
            ),
          ),
          if (hasDuration || hasFee || hasLocation) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (hasDuration)
                  EditorialMetaPill(
                    icon: Icons.timer_outlined,
                    text: duration,
                  ),
                if (hasFee)
                  EditorialMetaPill(
                    icon: Icons.payments_outlined,
                    text: fee,
                    highlight: true,
                  ),
                if (hasLocation)
                  EditorialMetaPill(
                    icon: Icons.location_on_outlined,
                    text: location,
                  ),
              ],
            ),
          ],
          if (rawDescription.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              "About this Programme",
              style: AppFonts.display(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: borderColor),
                boxShadow: [
                  if (!isDark)
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                ],
              ),
              child: EditorialRichContent(text: rawDescription),
            ),
          ],
        ],
      );
    }

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: cardColor,
        foregroundColor: textColor,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _handleBack,
        ),
        title: Text(
          "Programme Details",
          style: AppFonts.display(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: textColor,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: borderColor),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: accentColor))
          : (_fetchError != null && rawDescription.isEmpty && images.isEmpty)
              ? EditorialErrorState(
                  message: _fetchError!,
                  onRetry: () {
                    if (rawId.isNotEmpty) _fetchFullProgrammeDetails(rawId);
                  },
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final bool isWide = constraints.maxWidth >= 900;

                    if (isWide) {
                      return Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1180),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Left Prominent Flyer Showcase + Actions
                              Expanded(
                                flex: 5,
                                child: SingleChildScrollView(
                                  padding:
                                      const EdgeInsets.fromLTRB(24, 24, 16, 40),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      EditorialMediaCarousel(
                                        images: images,
                                        heroPrefix: 'prog_img_$id',
                                        fallbackIcon: Icons.school_rounded,
                                        height: 480,
                                      ),
                                      const SizedBox(height: 16),
                                      buildActionBar(),
                                    ],
                                  ),
                                ),
                              ),
                              // Right Editorial Content
                              Expanded(
                                flex: 6,
                                child: SingleChildScrollView(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 24, 24, 48),
                                  child: buildContentColumn(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    // Mobile Clean Single-Column Flow
                    return SafeArea(
                      top: false,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            EditorialMediaCarousel(
                              images: images,
                              heroPrefix: 'prog_img_$id',
                              fallbackIcon: Icons.school_rounded,
                              height: 280,
                            ),
                            const SizedBox(height: 18),
                            buildContentColumn(),
                            const SizedBox(height: 20),
                            buildActionBar(),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}