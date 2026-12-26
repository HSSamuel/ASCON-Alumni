import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/data_service.dart';
import '../widgets/editorial_detail_widgets.dart';

class EventDetailScreen extends StatefulWidget {
  final Map<String, dynamic> eventData;

  const EventDetailScreen({super.key, required this.eventData});

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  final DataService _dataService = DataService();
  late Map<String, dynamic> _event;
  bool _isLoading = false;
  String? _fetchError;

  @override
  void initState() {
    super.initState();
    _event = Map<String, dynamic>.from(widget.eventData);

    final String? idToFetch = (_event['id'] ?? _event['_id'])?.toString();
    if ((_event['date'] == null || _event['description'] == null) &&
        idToFetch != null &&
        idToFetch.isNotEmpty) {
      _fetchFullEventDetails(idToFetch);
    }
  }

  Future<void> _fetchFullEventDetails(String id) async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _fetchError = null;
    });
    try {
      final fullData = await _dataService.fetchEventById(id);
      if (!mounted) return;
      if (fullData != null) {
        setState(() {
          _event = fullData;
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _fetchError = "Could not load event details.";
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _fetchError = "Could not load event details.";
        });
      }
    }
  }

  void _handleBack() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      context.go('/events');
    }
  }

  Color _badgeColor(String type) {
    switch (type.toUpperCase()) {
      case 'REUNION':
        return Colors.purple;
      case 'WEBINAR':
        return Colors.blue;
      case 'WORKSHOP':
        return Colors.orange;
      case 'NEWS':
        return const Color(0xFF10B981);
      case 'SEMINAR':
        return Colors.teal;
      case 'CONFERENCE':
        return Colors.indigo;
      case 'AGM':
        return Colors.brown;
      case 'INDUCTION':
        return Colors.cyan;
      default:
        return const Color(0xFF1B5E3A);
    }
  }

  Future<void> _addToCalendar(String title, String description, String location) async {
    try {
      DateTime start =
          DateTime.tryParse((_event['rawDate'] ?? _event['date'] ?? '').toString())
                  ?.toLocal() ??
              DateTime.now();

      final String rawTime = (_event['time'] ?? '').toString().trim();
      final timeMatch =
          RegExp(r'^(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?$', caseSensitive: false)
              .firstMatch(rawTime);
      if (timeMatch != null) {
        int hour = int.tryParse(timeMatch.group(1) ?? '') ?? start.hour;
        final int minute = int.tryParse(timeMatch.group(2) ?? '0') ?? 0;
        final String? meridiem = timeMatch.group(3)?.toUpperCase();
        if (meridiem == 'PM' && hour < 12) hour += 12;
        if (meridiem == 'AM' && hour == 12) hour = 0;
        if (hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59) {
          start = DateTime(start.year, start.month, start.day, hour, minute);
        }
      }

      final DateTime end = start.add(const Duration(hours: 2));
      final fmt = DateFormat("yyyyMMdd'T'HHmmss");
      final dates = "${fmt.format(start)}/${fmt.format(end)}";
      final clippedDetails = description.length > 500
          ? "${description.substring(0, 500)}..."
          : description;

      final uri = Uri.parse(
        "https://www.google.com/calendar/render?action=TEMPLATE"
        "&text=${Uri.encodeComponent(title)}"
        "&dates=$dates"
        "&ctz=Africa/Lagos"
        "&details=${Uri.encodeComponent(clippedDetails)}"
        "&location=${Uri.encodeComponent(location)}",
      );

      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not open calendar.")),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not open calendar.")),
        );
      }
    }
  }

  Future<void> _shareEvent(
    String id,
    String title,
    String displayDateTime,
    String location,
    String description,
  ) async {
    try {
      final String link = id.isNotEmpty
          ? AppConfig.shareUrl('event', id)
          : AppConfig.webAppUrl;
      final String shareText = "$title\n$link";

      await SharePlus.instance.share(
        ShareParams(text: shareText, subject: "ASCON Alumni: $title"),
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
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    final String rawId = (_event['id'] ?? _event['_id'] ?? '').toString();
    final String id = rawId.isNotEmpty ? rawId : 'event';
    final List<String> images = extractEditorialImages(_event);
    final String title =
        (_event['title'] ?? 'Event Details').toString().trim();
    final String eventType = (_event['type'] ?? 'News').toString().trim();
    final Color typeAccent = _badgeColor(eventType);

    final String location = (_event['location'] ?? '').toString().trim();
    final String rawDescription =
        (_event['description'] ?? '').toString().trim();
    final String description = rawDescription;

    String formattedDate = '';
    final String rawDate =
        (_event['rawDate'] ?? _event['date'] ?? '').toString().trim();
    if (rawDate.isNotEmpty) {
      final parsed = DateTime.tryParse(rawDate)?.toLocal();
      if (parsed != null) {
        formattedDate = DateFormat("EEE, d MMM y").format(parsed);
      } else if (rawDate.length > 5) {
        formattedDate = rawDate;
      }
    }
    final String eventTime = (_event['time'] ?? '').toString().trim();
    final String displayDateTime = formattedDate.isNotEmpty
        ? (eventTime.isNotEmpty ? "$formattedDate • $eventTime" : formattedDate)
        : eventTime;

    Widget buildActionRow() {
      return Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _addToCalendar(title, description, location),
              icon: const Icon(Icons.event_available_rounded, size: 17),
              label: Text(
                "Add to Calendar",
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
          OutlinedButton.icon(
            onPressed: () =>
                _shareEvent(rawId, title, displayDateTime, location, description),
            icon: Icon(Icons.share_outlined, size: 17, color: textColor),
            label: Text(
              "Share",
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
          ),
        ],
      );
    }

    Widget buildContentColumn() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
            decoration: BoxDecoration(
              color: typeAccent.withValues(alpha: isDark ? 0.2 : 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              eventType.toUpperCase(),
              style: AppFonts.text(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: isDark ? Colors.white : typeAccent,
              ),
            ),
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
          if (displayDateTime.isNotEmpty || location.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (displayDateTime.isNotEmpty)
                  EditorialMetaPill(
                    icon: Icons.calendar_today_rounded,
                    text: displayDateTime,
                    highlight: true,
                  ),
                if (location.isNotEmpty)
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
              "About this Event",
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
              child: EditorialRichContent(text: description),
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
          eventType,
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
                    if (rawId.isNotEmpty) _fetchFullEventDetails(rawId);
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
                              // Left Prominent Media + Actions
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
                                        heroPrefix: 'event_img_$id',
                                        fallbackIcon: Icons.event_note_rounded,
                                        height: 480,
                                      ),
                                      const SizedBox(height: 16),
                                      buildActionRow(),
                                    ],
                                  ),
                                ),
                              ),
                              // Right Editorial Details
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
                              heroPrefix: 'event_img_$id',
                              fallbackIcon: Icons.event_note_rounded,
                              height: 280,
                            ),
                            const SizedBox(height: 18),
                            buildContentColumn(),
                            const SizedBox(height: 20),
                            buildActionRow(),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}