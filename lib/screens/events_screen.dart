import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ascon_mobile/config/theme.dart';
import '../config.dart';
import '../viewmodels/dashboard_view_model.dart';
import '../viewmodels/events_view_model.dart';
import '../viewmodels/profile_view_model.dart';
import '../widgets/editorial_detail_widgets.dart';
import '../widgets/robust_avatar.dart';
import '../widgets/shimmer_utils.dart';
import 'admin/add_content_screen.dart';

typedef _EventMap = Map<String, dynamic>;

enum _TimeHorizon { all, upcoming, saved, past }

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  static const String _savedEventsPrefsKey = 'saved_event_ids_v1';

  static const Color _deepEmerald = Color(0xFF0B3521);
  static const Color _brandEmerald = Color(0xFF1B5E3A);
  static const Color _brightEmerald = Color(0xFF2B7A50);
  static const Color _freshMint = Color(0xFF10B981);
  static const Color _champagneGold = Color(0xFFE6C367);
  static const Color _coralAccent = Color(0xFFF43F5E);

  static const List<String> _categories = [
    "All",
    "News",
    "Event",
    "Reunion",
    "Webinar",
    "Seminar",
    "Conference",
    "Workshop",
    "Symposium",
    "AGM",
    "Induction",
  ];

  final TextEditingController _searchController = TextEditingController();
  final PageController _spotlightController =
      PageController(viewportFraction: 0.92);

  _TimeHorizon _horizon = _TimeHorizon.all;
  String _selectedCategory = "All";
  int _spotlightIndex = 0;
  Set<String> _savedEventIds = {};

  @override
  void initState() {
    super.initState();
    _loadSavedEventIds();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _spotlightController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedEventIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_savedEventsPrefsKey) ?? const [];
      if (mounted) {
        setState(() => _savedEventIds = list.toSet());
      }
    } catch (_) {}
  }

  Future<void> _toggleSaved(String eventId, String title) async {
    if (eventId.isEmpty) return;
    if (!kIsWeb) {
      HapticFeedback.selectionClick();
    }

    final bool wasSaved = _savedEventIds.contains(eventId);
    final Set<String> nextSet = Set<String>.from(_savedEventIds);
    if (wasSaved) {
      nextSet.remove(eventId);
    } else {
      nextSet.add(eventId);
    }
    setState(() => _savedEventIds = nextSet);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_savedEventsPrefsKey, nextSet.toList());
    } catch (_) {}

    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            wasSaved ? 'Removed from Saved' : 'Saved "$title"',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          action: wasSaved
              ? null
              : SnackBarAction(
                  label: 'View Saved',
                  onPressed: () {
                    if (mounted) {
                      setState(() => _horizon = _TimeHorizon.saved);
                    }
                  },
                ),
        ),
      );
  }

  String _eventId(_EventMap event) =>
      (event['_id'] ?? event['id'] ?? '').toString().trim();

  DateTime? _parseEventLocalDate(_EventMap event) {
    final raw = (event['rawDate'] ?? event['date'] ?? '').toString().trim();
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  /// Days from today (0 = today, >0 = upcoming, <0 = past). Null if unparseable.
  int? _daysFromToday(DateTime? eventDate) {
    if (eventDate == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(eventDate.year, eventDate.month, eventDate.day);
    return target.difference(today).inDays;
  }

  bool _isUpcoming(_EventMap event) {
    final diff = _daysFromToday(_parseEventLocalDate(event));
    return diff != null && diff >= 0;
  }

  bool _isPast(_EventMap event) {
    final diff = _daysFromToday(_parseEventLocalDate(event));
    return diff != null && diff < 0;
  }

  bool _supportsRsvp(String type) => type.trim().toUpperCase() != 'NEWS';

  String _firstNameOf(String? fullName) {
    final trimmed = (fullName ?? '').trim();
    if (trimmed.isEmpty) return 'Alumnus';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  String _buildAttendeeSummary({
    required int count,
    required bool isAttending,
    required List<_EventMap> preview,
    required String? myId,
  }) {
    if (count <= 0) return "Be the first to RSVP";
    final otherNames = preview
        .where((p) =>
            myId == null ||
            myId.isEmpty ||
            (p['userId'] ?? p['_id'])?.toString() != myId)
        .map((p) => _firstNameOf(p['fullName']?.toString()))
        .toList();

    if (isAttending) {
      if (count == 1) return "You're attending";
      if (count == 2 && otherNames.isNotEmpty) {
        return "You & ${otherNames.first} going";
      }
      if (otherNames.isNotEmpty) {
        final remaining = count - 2;
        return "You, ${otherNames.first} & $remaining ${remaining == 1 ? 'other' : 'others'} going";
      }
      return "You & ${count - 1} alumni going";
    }

    if (count == 1 && otherNames.isNotEmpty) {
      return "${otherNames.first} is going";
    }
    if (count == 2 && otherNames.length >= 2) {
      return "${otherNames[0]} & ${otherNames[1]} going";
    }
    if (otherNames.isNotEmpty) {
      final remaining = count - 1;
      return "${otherNames.first} & $remaining ${remaining == 1 ? 'alumnus' : 'alumni'} going";
    }
    return "$count ${count == 1 ? 'alumnus' : 'alumni'} going";
  }

  Future<void> _handleToggleRsvp(_EventMap event) async {
    final String id = _eventId(event);
    if (id.isEmpty) return;
    if (!kIsWeb) {
      HapticFeedback.mediumImpact();
    }

    final myProfile = ref.read(profileProvider).userProfile;
    final result = await ref
        .read(eventsProvider.notifier)
        .toggleRsvp(id, currentUserProfile: myProfile);

    if (!mounted) return;
    if (result == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text("Could not update RSVP. Please try again."),
            backgroundColor: _coralAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  void _showAttendeesSheet(String eventId, String eventTitle) {
    if (eventId.isEmpty) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final accentColor = isDark ? const Color(0xFF34D399) : _brandEmerald;

    Future<List<dynamic>> attendeesFuture =
        ref.read(eventsProvider.notifier).fetchEventAttendees(eventId);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: cardColor,
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.62,
              minChildSize: 0.4,
              maxChildSize: 0.9,
              builder: (_, scrollCtrl) => Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10, bottom: 12),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
                    child: Row(
                      children: [
                        Icon(Icons.groups_rounded, color: accentColor, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Alumni Attending",
                                style: AppFonts.display(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: textColor,
                                ),
                              ),
                              Text(
                                eventTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.text(
                                  fontSize: 12,
                                  color: subTextColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, color: subTextColor),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: borderColor),
                  Expanded(
                    child: FutureBuilder<List<dynamic>>(
                      future: attendeesFuture,
                      builder: (_, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return Center(
                            child: CircularProgressIndicator(color: accentColor),
                          );
                        }
                        if (snapshot.hasError) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  "Could not load attendees.",
                                  style: AppFonts.text(color: subTextColor),
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: () => setSheetState(() {
                                    attendeesFuture = ref
                                        .read(eventsProvider.notifier)
                                        .fetchEventAttendees(eventId);
                                  }),
                                  child: const Text("Retry"),
                                ),
                              ],
                            ),
                          );
                        }

                        final attendees = (snapshot.data ?? [])
                            .whereType()
                            .map((m) => Map<String, dynamic>.from(m))
                            .toList();

                        if (attendees.isEmpty) {
                          return Center(
                            child: Text(
                              "No RSVPs yet. Be the first to join!",
                              style: AppFonts.text(color: subTextColor),
                            ),
                          );
                        }

                        return ListView.separated(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          itemCount: attendees.length,
                          separatorBuilder: (_, __) =>
                              Divider(height: 1, indent: 64, color: borderColor),
                          itemBuilder: (_, index) {
                            final person = attendees[index];
                            final name =
                                person['fullName']?.toString() ?? 'Alumnus';
                            final job =
                                (person['jobTitle'] ?? '').toString().trim();
                            final org =
                                (person['organization'] ?? '').toString().trim();
                            final year =
                                (person['yearOfAttendance'] ?? '').toString().trim();
                            final subtitle = [
                              if (job.isNotEmpty) job,
                              if (org.isNotEmpty) org,
                              if (RegExp(r'^\d{4}$').hasMatch(year))
                                "Class of $year",
                            ].join(' • ');
                            final bool isOnline = person['isOnline'] == true;

                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 4),
                              onTap: () {
                                Navigator.pop(sheetCtx);
                                context.push('/alumni_detail',
                                    extra: {'alumniData': person});
                              },
                              leading: Stack(
                                children: [
                                  RobustAvatar(
                                    imageUrl:
                                        person['profilePicture']?.toString(),
                                    name: name,
                                    radius: 22,
                                    isDark: isDark,
                                  ),
                                  if (isOnline)
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        width: 11,
                                        height: 11,
                                        decoration: BoxDecoration(
                                          color: _freshMint,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: cardColor,
                                            width: 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              title: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.display(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: textColor,
                                ),
                              ),
                              subtitle: Text(
                                subtitle.isNotEmpty
                                    ? subtitle
                                    : "ASCON Alumni Member",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.text(
                                  fontSize: 12,
                                  color: subTextColor,
                                ),
                              ),
                              trailing: Icon(
                                Icons.chevron_right_rounded,
                                color: subTextColor,
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAttendeeStackRow({
    required _EventMap event,
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
  }) {
    final String id = _eventId(event);
    final String title = (event['title'] ?? 'Event').toString().trim();
    final bool isAttending = event['isAttending'] == true;
    final int count = event['attendeesCount'] is num
        ? (event['attendeesCount'] as num).toInt()
        : 0;
    final List<_EventMap> preview = (event['attendeePreview'] is List)
        ? (event['attendeePreview'] as List)
            .whereType()
            .map((m) => _EventMap.from(m))
            .take(3)
            .toList()
        : const [];
    final myProfile = ref.read(profileProvider).userProfile;
    final String? myId =
        (myProfile?['userId'] ?? myProfile?['_id'])?.toString();

    final String summary = _buildAttendeeSummary(
      count: count,
      isAttending: isAttending,
      preview: preview,
      myId: myId,
    );

    return InkWell(
      onTap: count > 0 ? () => _showAttendeesSheet(id, title) : null,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            if (preview.isNotEmpty) ...[
              SizedBox(
                width: 24.0 + (preview.length - 1) * 15.0,
                height: 24,
                child: Stack(
                  children: List.generate(preview.length, (i) {
                    final attendee = preview[i];
                    return Positioned(
                      left: i * 15.0,
                      child: Container(
                        padding: const EdgeInsets.all(1.5),
                        decoration: BoxDecoration(
                          color: cardColor,
                          shape: BoxShape.circle,
                        ),
                        child: RobustAvatar(
                          imageUrl: attendee['profilePicture']?.toString(),
                          name: attendee['fullName']?.toString(),
                          radius: 10.5,
                          isDark: isDark,
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(width: 8),
            ] else ...[
              Icon(
                Icons.groups_outlined,
                size: 16,
                color: subTextColor,
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.text(
                  fontSize: 11.5,
                  fontWeight: count > 0 ? FontWeight.w700 : FontWeight.w500,
                  color: isAttending ? accentColor : subTextColor,
                ),
              ),
            ),
            if (count > 0)
              Icon(
                Icons.chevron_right_rounded,
                size: 15,
                color: subTextColor,
              ),
          ],
        ),
      ),
    );
  }

  String? _countdownLabel(DateTime? eventDate, String eventType) {
    final diff = _daysFromToday(eventDate);
    if (diff == null) return null;
    if (diff == 0) return 'TODAY';
    if (diff == 1) return 'TOMORROW';
    if (diff > 1 && diff <= 14) return 'IN $diff DAYS';
    if (diff > 14 && diff <= 60) return 'IN ${(diff / 7).ceil()} WKS';
    if (diff > 60) return DateFormat('MMM d').format(eventDate!);
    if (eventType.toUpperCase() == 'NEWS') {
      final ago = -diff;
      if (ago == 1) return '1D AGO';
      if (ago < 7) return '${ago}D AGO';
      return null;
    }
    return 'PAST';
  }

  String _stripMarkdown(String raw) {
    return raw
        .replaceAll(RegExp(r'\[([^\]]+)\]\([^\)]+\)'), r'$1')
        .replaceAll(RegExp(r'(\*\*|\*|~~|__|`)'), '')
        .replaceAll(RegExp(r'^\s*#+\s+', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-*•]\s+', multiLine: true), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Color _typeColor(String type) {
    switch (type.toUpperCase()) {
      case 'REUNION':
        return const Color(0xFF9333EA);
      case 'WEBINAR':
        return const Color(0xFF2563EB);
      case 'WORKSHOP':
        return const Color(0xFFEA580C);
      case 'NEWS':
        return _freshMint;
      case 'SEMINAR':
        return const Color(0xFF0D9488);
      case 'CONFERENCE':
        return const Color(0xFF4F46E5);
      case 'SYMPOSIUM':
        return const Color(0xFFDB2777);
      case 'AGM':
        return const Color(0xFFB45309);
      case 'INDUCTION':
        return const Color(0xFF0891B2);
      default:
        return _brandEmerald;
    }
  }

  IconData _categoryIcon(String category) {
    switch (category.toUpperCase()) {
      case 'ALL':
        return Icons.auto_awesome_rounded;
      case 'NEWS':
        return Icons.newspaper_rounded;
      case 'EVENT':
        return Icons.event_rounded;
      case 'REUNION':
        return Icons.celebration_rounded;
      case 'WEBINAR':
        return Icons.ondemand_video_rounded;
      case 'SEMINAR':
        return Icons.record_voice_over_rounded;
      case 'CONFERENCE':
        return Icons.groups_rounded;
      case 'WORKSHOP':
        return Icons.handyman_rounded;
      case 'SYMPOSIUM':
        return Icons.forum_rounded;
      case 'AGM':
        return Icons.account_balance_rounded;
      case 'INDUCTION':
        return Icons.school_rounded;
      default:
        return Icons.label_outline_rounded;
    }
  }

  void _openEventDetail(_EventMap event) {
    final String resolvedId = _eventId(event);
    final safeData = <String, dynamic>{
      ...event,
      '_id': resolvedId,
    };
    context.push('/event_detail', extra: {'eventData': safeData});
  }

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      context.go('/home');
    }
  }

  Future<void> _shareEvent(_EventMap event) async {
    final String id = _eventId(event);
    final String shareCode = (event['shareCode'] ?? '').toString().trim();
    final String publicId = shareCode.isNotEmpty ? shareCode : id;
    final String title = (event['title'] ?? 'ASCON Event').toString().trim();
    final String link = publicId.isNotEmpty
        ? AppConfig.shareUrl('event', publicId)
        : AppConfig.webAppUrl;
    final String shareText = "$title\n$link";

    try {
      await SharePlus.instance.share(
        ShareParams(text: shareText, subject: "ASCON Alumni: $title"),
      );
    } catch (_) {
      try {
        await Clipboard.setData(ClipboardData(text: shareText));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Event link copied to clipboard"),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (_) {}
    }
  }

  /// Timezone-accurate Google Calendar export using UTC Z-timestamps (WAT = UTC+1)
  /// and range-tolerant time parsing (e.g. "10:00 AM", "10:00 AM - 2:00 PM WAT").
  Future<void> _addToCalendar(_EventMap event) async {
    try {
      final rawDesc = _stripMarkdown((event['description'] ?? '').toString());
      final clippedDesc =
          rawDesc.length > 500 ? "${rawDesc.substring(0, 500)}..." : rawDesc;
      final title = (event['title'] ?? "ASCON Event").toString().trim();
      final location = (event['location'] ?? "ASCON / Online").toString().trim();

      final rawParsed =
          DateTime.tryParse((event['rawDate'] ?? event['date'] ?? '').toString());
      // Interpret event wall-clock dates in Africa/Lagos (WAT = UTC+1, no DST)
      final DateTime baseWat = rawParsed != null
          ? rawParsed.toUtc().add(const Duration(hours: 1))
          : DateTime.now().toUtc().add(const Duration(hours: 1));

      DateTime startWat = baseWat;
      DateTime? endWat;

      final String rawTime = (event['time'] ?? '').toString().trim();
      final timeMatches = RegExp(
        r'(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?',
        caseSensitive: false,
      ).allMatches(rawTime).toList();

      DateTime? applyTime(RegExpMatch m, DateTime dayRef) {
        int hour = int.tryParse(m.group(1) ?? '') ?? -1;
        final int minute = int.tryParse(m.group(2) ?? '0') ?? 0;
        final String? meridiem = m.group(3)?.toUpperCase();
        if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
        if (meridiem == 'PM' && hour < 12) hour += 12;
        if (meridiem == 'AM' && hour == 12) hour = 0;
        if (hour > 23) return null;
        return DateTime.utc(dayRef.year, dayRef.month, dayRef.day, hour, minute);
      }

      if (timeMatches.isNotEmpty) {
        final parsedStart = applyTime(timeMatches.first, baseWat);
        if (parsedStart != null) startWat = parsedStart;
        if (timeMatches.length >= 2) {
          final parsedEnd = applyTime(timeMatches[1], baseWat);
          if (parsedEnd != null && parsedEnd.isAfter(startWat)) {
            endWat = parsedEnd;
          }
        }
      }

      final DateTime startUtc = startWat.subtract(const Duration(hours: 1));
      final DateTime endUtc =
          (endWat ?? startWat.add(const Duration(hours: 2)))
              .subtract(const Duration(hours: 1));

      final fmt = DateFormat("yyyyMMdd'T'HHmmss'Z'");
      final dates = "${fmt.format(startUtc)}/${fmt.format(endUtc)}";

      final uri = Uri.parse(
        "https://www.google.com/calendar/render?action=TEMPLATE"
        "&text=${Uri.encodeComponent(title)}"
        "&dates=$dates"
        "&details=${Uri.encodeComponent(clippedDesc)}"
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

  Future<void> _confirmDelete(String id, String title) async {
    if (id.isEmpty) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          "Delete Event?",
          style: AppFonts.display(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        content: Text(
          'Permanently delete "$title"? This action cannot be undone.',
          style: AppFonts.body(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text("Cancel"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            style: FilledButton.styleFrom(
              backgroundColor: _coralAccent,
              foregroundColor: Colors.white,
            ),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await ref.read(eventsProvider.notifier).deleteEvent(id);
      if (!mounted) return;
      if (success) {
        ref.read(dashboardProvider.notifier).loadData(isRefresh: true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Event deleted"),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to delete event."),
            backgroundColor: _coralAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildNetworkImage(String url, {BoxFit fit = BoxFit.cover}) {
    if (kIsWeb) {
      return Image.network(
        url,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildEditorialFallback(),
      );
    }
    return CachedNetworkImage(
      imageUrl: url,
      fit: fit,
      memCacheWidth: 900,
      placeholder: (_, __) => _buildEditorialFallback(subtle: true),
      errorWidget: (_, __, ___) => _buildEditorialFallback(),
    );
  }

  Widget _buildEditorialFallback({bool subtle = false}) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: subtle
              ? [const Color(0xFF14452B), const Color(0xFF1B5E3A)]
              : const [_deepEmerald, _brandEmerald, _brightEmerald],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -36,
            right: -24,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _champagneGold.withValues(alpha: 0.24),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: Icon(
              Icons.event_note_rounded,
              size: 46,
              color: Colors.white.withValues(alpha: 0.25),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final eventsState = ref.watch(eventsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? const Color(0xFF34D399) : _brandEmerald;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final subtleFill =
        isDark ? const Color(0xFF222B27) : const Color(0xFFF1F5F9);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    // Safe Map extraction (fixes untyped whereType)
    final List<_EventMap> allEvents = eventsState.events
        .whereType()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final int upcomingCount = allEvents.where(_isUpcoming).length;
    final int pastCount = allEvents.where(_isPast).length;
    final int savedCount =
        allEvents.where((e) => _savedEventIds.contains(_eventId(e))).length;

    // Count per category for smart badges
    final Map<String, int> categoryCounts = {};
    for (final e in allEvents) {
      final type = (e['type'] ?? 'News').toString().trim();
      categoryCounts[type] = (categoryCounts[type] ?? 0) + 1;
    }

    final String query = _searchController.text.trim().toLowerCase();

    final List<_EventMap> filteredEvents = allEvents.where((event) {
      if (_horizon == _TimeHorizon.upcoming && !_isUpcoming(event)) {
        return false;
      }
      if (_horizon == _TimeHorizon.past && !_isPast(event)) {
        return false;
      }
      if (_horizon == _TimeHorizon.saved &&
          !_savedEventIds.contains(_eventId(event))) {
        return false;
      }

      final type = (event['type'] ?? 'News').toString().trim();
      if (_selectedCategory != "All" && type != _selectedCategory) {
        return false;
      }

      if (query.isNotEmpty) {
        final title = (event['title'] ?? '').toString().toLowerCase();
        final desc = (event['description'] ?? '').toString().toLowerCase();
        final loc = (event['location'] ?? '').toString().toLowerCase();
        return title.contains(query) ||
            desc.contains(query) ||
            loc.contains(query) ||
            type.toLowerCase().contains(query);
      }
      return true;
    }).toList();

    // Spotlight picks: prioritize upcoming events, then freshest posts
    final List<_EventMap> upcomingSorted = allEvents.where(_isUpcoming).toList()
      ..sort((a, b) {
        final da = _parseEventLocalDate(a) ?? DateTime(2099);
        final db = _parseEventLocalDate(b) ?? DateTime(2099);
        return da.compareTo(db);
      });
    final List<_EventMap> spotlightPool = upcomingSorted.isNotEmpty
        ? upcomingSorted.take(4).toList()
        : allEvents.take(4).toList();

    final bool showSpotlight = spotlightPool.isNotEmpty &&
        query.isEmpty &&
        _selectedCategory == "All" &&
        (_horizon == _TimeHorizon.all || _horizon == _TimeHorizon.upcoming);

    final int clampedSpotlightIdx = spotlightPool.isEmpty
        ? 0
        : _spotlightIndex.clamp(0, spotlightPool.length - 1);

    final bool hasActiveFilters = query.isNotEmpty ||
        _selectedCategory != "All" ||
        _horizon != _TimeHorizon.all;

    return Scaffold(
      backgroundColor: scaffoldBg,
      floatingActionButton: eventsState.isAdmin
          ? FloatingActionButton.extended(
              onPressed: () {
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(
                    builder: (_) => const AddContentScreen(type: 'Event'),
                  ),
                );
              },
              backgroundColor: _brandEmerald,
              foregroundColor: Colors.white,
              elevation: 3,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(
                "Publish Event",
                style: AppFonts.text(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: Colors.white,
                ),
              ),
            )
          : null,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 1. EDITORIAL HEADER + SEARCH + HORIZON SWITCHER
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: cardColor,
                border: Border(bottom: BorderSide(color: borderColor)),
                boxShadow: [
                  if (!isDark)
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                ],
              ),
              child: Align(
                alignment: Alignment.center,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Tooltip(
                              message: "Back",
                              child: Material(
                                color: subtleFill,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: _handleBack,
                                  child: SizedBox(
                                    width: 38,
                                    height: 38,
                                    child: Icon(
                                      Icons.arrow_back_rounded,
                                      size: 20,
                                      color: textColor,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Events & News",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.display(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w800,
                                      color: textColor,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  Text(
                                    upcomingCount > 0
                                        ? "$upcomingCount upcoming • ${allEvents.length} total stories"
                                        : "ASCON gatherings, webinars & briefs",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.text(
                                      fontSize: 12,
                                      color: subTextColor,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (savedCount > 0)
                              Tooltip(
                                message: "Saved Events",
                                child: Material(
                                  color: _horizon == _TimeHorizon.saved
                                      ? _brandEmerald
                                      : _freshMint.withValues(
                                          alpha: isDark ? 0.16 : 0.10),
                                  borderRadius: BorderRadius.circular(20),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: () => setState(() {
                                      _horizon = _horizon == _TimeHorizon.saved
                                          ? _TimeHorizon.all
                                          : _TimeHorizon.saved;
                                    }),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 11, vertical: 7),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.bookmark_rounded,
                                            size: 15,
                                            color:
                                                _horizon == _TimeHorizon.saved
                                                    ? Colors.white
                                                    : accentColor,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            "$savedCount",
                                            style: AppFonts.text(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color:
                                                  _horizon == _TimeHorizon.saved
                                                      ? Colors.white
                                                      : accentColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Search Bar with instant clear
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _searchController,
                          builder: (_, value, __) {
                            return TextField(
                              controller: _searchController,
                              onChanged: (_) => setState(() {}),
                              style: AppFonts.text(
                                fontSize: 14,
                                color: textColor,
                              ),
                              decoration: InputDecoration(
                                hintText:
                                    "Search reunions, webinars, venues...",
                                hintStyle: AppFonts.text(
                                  color: subTextColor,
                                  fontSize: 13.5,
                                ),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  color: accentColor,
                                  size: 20,
                                ),
                                filled: true,
                                fillColor: subtleFill,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(28),
                                  borderSide: BorderSide(color: borderColor),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(28),
                                  borderSide: BorderSide(color: borderColor),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(28),
                                  borderSide: BorderSide(
                                    color: accentColor,
                                    width: 1.4,
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                suffixIcon: value.text.isNotEmpty
                                    ? IconButton(
                                        icon: Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                          color: subTextColor,
                                        ),
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() {});
                                        },
                                      )
                                    : null,
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 10),

                        // Segmented Time-Horizon Switcher
                        Container(
                          padding: const EdgeInsets.all(3.5),
                          decoration: BoxDecoration(
                            color: subtleFill,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              _buildHorizonTab(
                                label: "All",
                                count: allEvents.length,
                                selected: _horizon == _TimeHorizon.all,
                                isDark: isDark,
                                cardColor: cardColor,
                                accentColor: accentColor,
                                subTextColor: subTextColor,
                                onTap: () =>
                                    setState(() => _horizon = _TimeHorizon.all),
                              ),
                              _buildHorizonTab(
                                label: "Upcoming",
                                count: upcomingCount,
                                selected: _horizon == _TimeHorizon.upcoming,
                                isDark: isDark,
                                cardColor: cardColor,
                                accentColor: accentColor,
                                subTextColor: subTextColor,
                                onTap: () => setState(
                                    () => _horizon = _TimeHorizon.upcoming),
                              ),
                              _buildHorizonTab(
                                label: "Saved",
                                count: savedCount,
                                selected: _horizon == _TimeHorizon.saved,
                                isDark: isDark,
                                cardColor: cardColor,
                                accentColor: accentColor,
                                subTextColor: subTextColor,
                                onTap: () => setState(
                                    () => _horizon = _TimeHorizon.saved),
                              ),
                              _buildHorizonTab(
                                label: "Past",
                                count: pastCount,
                                selected: _horizon == _TimeHorizon.past,
                                isDark: isDark,
                                cardColor: cardColor,
                                accentColor: accentColor,
                                subTextColor: subTextColor,
                                onTap: () => setState(
                                    () => _horizon = _TimeHorizon.past),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 2. MAIN SCROLLABLE DISCOVERY FEED
            Expanded(
              child: eventsState.isLoading && allEvents.isEmpty
                  ? const EventListSkeleton()
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final double horizontalPad =
                            constraints.maxWidth > 1180
                                ? ((constraints.maxWidth - 1180) / 2) + 16
                                : 16;
                        final bool isWide = constraints.maxWidth >= 880;
                        final int gridCols = constraints.maxWidth >= 1120
                            ? 3
                            : (isWide ? 2 : 1);

                        return RefreshIndicator(
                          onRefresh: () async =>
                              ref.read(eventsProvider.notifier).loadEvents(),
                          color: accentColor,
                          backgroundColor: cardColor,
                          child: CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              // A. CATEGORY FILTER RAIL
                              SliverToBoxAdapter(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  padding: EdgeInsets.fromLTRB(
                                    horizontalPad,
                                    14,
                                    horizontalPad,
                                    4,
                                  ),
                                  child: Row(
                                    children: _categories.map((cat) {
                                      final bool selected =
                                          _selectedCategory == cat;
                                      final int count = cat == "All"
                                          ? allEvents.length
                                          : (categoryCounts[cat] ?? 0);
                                      final Color chipColor = cat == "All"
                                          ? _brandEmerald
                                          : _typeColor(cat);

                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: GestureDetector(
                                          onTap: () {
                                            if (!kIsWeb) {
                                              HapticFeedback.selectionClick();
                                            }
                                            setState(
                                                () => _selectedCategory = cat);
                                          },
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                                milliseconds: 180),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? chipColor
                                                  : cardColor,
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              border: Border.all(
                                                color: selected
                                                    ? chipColor
                                                    : borderColor,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  _categoryIcon(cat),
                                                  size: 14,
                                                  color: selected
                                                      ? Colors.white
                                                      : (isDark
                                                          ? Colors.grey[300]
                                                          : chipColor),
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  cat,
                                                  style: AppFonts.text(
                                                    fontSize: 12.5,
                                                    fontWeight: selected
                                                        ? FontWeight.w800
                                                        : FontWeight.w600,
                                                    color: selected
                                                        ? Colors.white
                                                        : textColor,
                                                  ),
                                                ),
                                                if (count > 0 && cat != "All") ...[
                                                  const SizedBox(width: 5),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 5.5,
                                                      vertical: 1,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: selected
                                                          ? Colors.white
                                                              .withValues(
                                                                  alpha: 0.22)
                                                          : subtleFill,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                    ),
                                                    child: Text(
                                                      "$count",
                                                      style: AppFonts.text(
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: selected
                                                            ? Colors.white
                                                            : subTextColor,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ),

                              // B. ERROR BANNER (NON-BLOCKING)
                              if (eventsState.errorMessage != null)
                                SliverToBoxAdapter(
                                  child: Container(
                                    margin: EdgeInsets.fromLTRB(
                                      horizontalPad,
                                      10,
                                      horizontalPad,
                                      4,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 10),
                                    decoration: BoxDecoration(
                                      color:
                                          _coralAccent.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: _coralAccent.withValues(
                                            alpha: 0.3),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.cloud_off_rounded,
                                            size: 18, color: _coralAccent),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            eventsState.errorMessage!,
                                            style: AppFonts.text(
                                              color: _coralAccent,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => ref
                                              .read(eventsProvider.notifier)
                                              .loadEvents(),
                                          child: const Text("Retry"),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                              // C. SPOTLIGHT HERO CAROUSEL
                              if (showSpotlight)
                                SliverToBoxAdapter(
                                  child: _buildSpotlightSection(
                                    spotlights: spotlightPool,
                                    currentIndex: clampedSpotlightIdx,
                                    horizontalPad: horizontalPad,
                                    isWide: isWide,
                                    isDark: isDark,
                                    textColor: textColor,
                                    subTextColor: subTextColor,
                                    accentColor: accentColor,
                                    cardColor: cardColor,
                                    borderColor: borderColor,
                                  ),
                                ),

                              // D. SECTION HEADER
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    horizontalPad,
                                    showSpotlight ? 18 : 16,
                                    horizontalPad,
                                    10,
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        _sectionHeading(),
                                        style: AppFonts.display(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          color: textColor,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _freshMint.withValues(
                                              alpha: isDark ? 0.16 : 0.11),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          "${filteredEvents.length}",
                                          style: AppFonts.text(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: accentColor,
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      if (hasActiveFilters)
                                        GestureDetector(
                                          onTap: () {
                                            _searchController.clear();
                                            setState(() {
                                              _horizon = _TimeHorizon.all;
                                              _selectedCategory = "All";
                                            });
                                          },
                                          child: Text(
                                            "Reset",
                                            style: AppFonts.text(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: accentColor,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),

                              // E. EMPTY STATE OR RESPONSIVE EDITORIAL CARDS
                              if (filteredEvents.isEmpty)
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: _buildEmptyState(
                                    isDark: isDark,
                                    textColor: textColor,
                                    subTextColor: subTextColor,
                                    accentColor: accentColor,
                                    hasActiveFilters: hasActiveFilters,
                                  ),
                                )
                              else if (gridCols > 1)
                                SliverPadding(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: horizontalPad),
                                  sliver: SliverGrid(
                                    delegate: SliverChildBuilderDelegate(
                                      (context, index) => _buildEditorialCard(
                                        event: filteredEvents[index],
                                        isAdmin: eventsState.isAdmin,
                                        isDark: isDark,
                                        cardColor: cardColor,
                                        textColor: textColor,
                                        subTextColor: subTextColor,
                                        subtleFill: subtleFill,
                                        borderColor: borderColor,
                                        accentColor: accentColor,
                                        isGridItem: true,
                                      ),
                                      childCount: filteredEvents.length,
                                    ),
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: gridCols,
                                      mainAxisExtent: 396 *
                                          MediaQuery.textScalerOf(context)
                                              .scale(1.0)
                                              .clamp(1.0, 1.25),
                                      crossAxisSpacing: 14,
                                      mainAxisSpacing: 14,
                                    ),
                                  ),
                                )
                              else
                                SliverPadding(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: horizontalPad),
                                  sliver: SliverList(
                                    delegate: SliverChildBuilderDelegate(
                                      (context, index) => Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 14),
                                        child: _buildEditorialCard(
                                          event: filteredEvents[index],
                                          isAdmin: eventsState.isAdmin,
                                          isDark: isDark,
                                          cardColor: cardColor,
                                          textColor: textColor,
                                          subTextColor: subTextColor,
                                          subtleFill: subtleFill,
                                          borderColor: borderColor,
                                          accentColor: accentColor,
                                          isGridItem: false,
                                        ),
                                      ),
                                      childCount: filteredEvents.length,
                                    ),
                                  ),
                                ),

                              const SliverPadding(
                                  padding: EdgeInsets.only(bottom: 100)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _sectionHeading() {
    if (_searchController.text.trim().isNotEmpty) return "Search Results";
    if (_selectedCategory != "All") return "$_selectedCategory Feed";
    switch (_horizon) {
      case _TimeHorizon.upcoming:
        return "Upcoming Schedule";
      case _TimeHorizon.saved:
        return "Your Saved Events";
      case _TimeHorizon.past:
        return "Past Highlights";
      case _TimeHorizon.all:
        return "All Events & Briefs";
    }
  }

  Widget _buildHorizonTab({
    required String label,
    required int count,
    required bool selected,
    required bool isDark,
    required Color cardColor,
    required Color accentColor,
    required Color subTextColor,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? cardColor : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: selected && !isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.text(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? accentColor : subTextColor,
                  ),
                ),
              ),
              if (count > 0 && label != "All") ...[
                const SizedBox(width: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected
                        ? accentColor.withValues(alpha: 0.14)
                        : (isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.06)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    "$count",
                    style: AppFonts.text(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? accentColor : subTextColor,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // SPOTLIGHT HERO CAROUSEL
  // =========================================================================
  Widget _buildSpotlightSection({
    required List<_EventMap> spotlights,
    required int currentIndex,
    required double horizontalPad,
    required bool isWide,
    required bool isDark,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
    required Color cardColor,
    required Color borderColor,
  }) {
    final double heroHeight = isWide ? 290 : 254;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(horizontalPad, 16, horizontalPad, 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: _champagneGold.withValues(alpha: isDark ? 0.18 : 0.22),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 14,
                  color: isDark ? _champagneGold : const Color(0xFFB45309),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                "Spotlight",
                style: AppFonts.display(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const Spacer(),
              if (spotlights.length > 1 && isWide) ...[
                _buildCarouselNavBtn(
                  icon: Icons.chevron_left_rounded,
                  enabled: currentIndex > 0,
                  cardColor: cardColor,
                  borderColor: borderColor,
                  textColor: textColor,
                  onTap: () => _spotlightController.previousPage(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                  ),
                ),
                const SizedBox(width: 6),
                _buildCarouselNavBtn(
                  icon: Icons.chevron_right_rounded,
                  enabled: currentIndex < spotlights.length - 1,
                  cardColor: cardColor,
                  borderColor: borderColor,
                  textColor: textColor,
                  onTap: () => _spotlightController.nextPage(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(
          height: heroHeight,
          child: isWide
              ? Padding(
                  padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                  child: PageView.builder(
                    controller: _spotlightController,
                    itemCount: spotlights.length,
                    onPageChanged: (i) => setState(() => _spotlightIndex = i),
                    itemBuilder: (context, index) => Padding(
                      padding: EdgeInsets.only(
                        right: index < spotlights.length - 1 ? 12 : 0,
                      ),
                      child: _buildSpotlightHeroCard(
                        spotlights[index],
                        isDark: isDark,
                      ),
                    ),
                  ),
                )
              : PageView.builder(
                  controller: _spotlightController,
                  itemCount: spotlights.length,
                  onPageChanged: (i) => setState(() => _spotlightIndex = i),
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: _buildSpotlightHeroCard(
                      spotlights[index],
                      isDark: isDark,
                    ),
                  ),
                ),
        ),
        if (spotlights.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(spotlights.length, (index) {
              final bool active = index == currentIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 20 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active
                      ? accentColor
                      : subTextColor.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }

  Widget _buildCarouselNavBtn({
    required IconData icon,
    required bool enabled,
    required Color cardColor,
    required Color borderColor,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: cardColor,
      shape: CircleBorder(side: BorderSide(color: borderColor)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: 30,
          height: 30,
          child: Icon(
            icon,
            size: 18,
            color: enabled ? textColor : textColor.withValues(alpha: 0.25),
          ),
        ),
      ),
    );
  }

  Widget _buildSpotlightHeroCard(_EventMap event, {required bool isDark}) {
    final String id = _eventId(event);
    final String title = (event['title'] ?? 'Untitled Event').toString().trim();
    final String type = (event['type'] ?? 'News').toString().trim();
    final String location = (event['location'] ?? '').toString().trim();
    final DateTime? parsedDate = _parseEventLocalDate(event);
    final String dateStr = parsedDate != null
        ? DateFormat('EEE, MMM d').format(parsedDate)
        : 'Upcoming';
    final String rawTime = (event['time'] ?? '').toString().trim();
    final String metaLine = [
      dateStr,
      if (rawTime.isNotEmpty) rawTime,
      if (location.isNotEmpty) location,
    ].join(' • ');

    final String? countdown = _countdownLabel(parsedDate, type);
    final bool isToday = countdown == 'TODAY';
    final bool isSaved = _savedEventIds.contains(id);
    final List<String> images = extractEditorialImages(event);
    final String? coverUrl = images.isNotEmpty && images.first.startsWith('http')
        ? images.first
        : null;

    return _BouncingEventCard(
      onTap: () => _openEventDetail(event),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF092A1B)
                  .withValues(alpha: isDark ? 0.45 : 0.16),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (coverUrl != null)
                _buildNetworkImage(coverUrl, fit: BoxFit.cover)
              else
                _buildEditorialFallback(),

              // Editorial dark gradient scrim for crisp legibility
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.35, 1.0],
                    colors: [
                      Colors.black.withValues(alpha: 0.35),
                      Colors.black.withValues(alpha: 0.15),
                      Colors.black.withValues(alpha: 0.88),
                    ],
                  ),
                ),
              ),

              // Top Row: Countdown + Category & Floating Bookmark/Share
              Positioned(
                top: 14,
                left: 14,
                right: 14,
                child: Row(
                  children: [
                    if (countdown != null && countdown != 'PAST')
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: isToday
                              ? _freshMint
                              : _champagneGold,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isToday) ...[
                              Container(
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                            ],
                            Text(
                              countdown,
                              style: AppFonts.text(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                                color: isToday
                                    ? Colors.white
                                    : const Color(0xFF0B3521),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (countdown != null && countdown != 'PAST')
                      const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Text(
                        type.toUpperCase(),
                        style: AppFonts.text(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const Spacer(),
                    _buildGlassCircleBtn(
                      icon: isSaved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      iconColor: isSaved ? _champagneGold : Colors.white,
                      tooltip: isSaved ? "Unsave" : "Save",
                      onTap: () => _toggleSaved(id, title),
                    ),
                    const SizedBox(width: 6),
                    _buildGlassCircleBtn(
                      icon: Icons.share_outlined,
                      iconColor: Colors.white,
                      tooltip: "Share",
                      onTap: () => _shareEvent(event),
                    ),
                  ],
                ),
              ),

              // Bottom Editorial Content
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.display(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.2,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            metaLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.text(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.85),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                "Explore",
                                style: AppFonts.text(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: _deepEmerald,
                                ),
                              ),
                              const SizedBox(width: 3),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 13,
                                color: _deepEmerald,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGlassCircleBtn({
    required IconData icon,
    required Color iconColor,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        shape: CircleBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 17, color: iconColor),
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // MAGAZINE EDITORIAL EVENT CARD
  // =========================================================================
  Widget _buildEditorialCard({
    required _EventMap event,
    required bool isAdmin,
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color subtleFill,
    required Color borderColor,
    required Color accentColor,
    required bool isGridItem,
  }) {
    final String id = _eventId(event);
    final String title = (event['title'] ?? 'Event').toString().trim();
    final String type = (event['type'] ?? 'News').toString().trim();
    final String location = (event['location'] ?? '').toString().trim();
    final String teaser =
        _stripMarkdown((event['description'] ?? '').toString());
    final Color typeAccent = _typeColor(type);

    final DateTime? parsedDate = _parseEventLocalDate(event);
    final String day =
        parsedDate != null ? DateFormat('d').format(parsedDate) : '--';
    final String month = parsedDate != null
        ? DateFormat('MMM').format(parsedDate).toUpperCase()
        : 'TBA';
    final String rawTime = (event['time'] ?? '').toString().trim();
    final String timeLabel = rawTime.isNotEmpty
        ? rawTime
        : (parsedDate != null ? DateFormat('h:mm a').format(parsedDate) : 'TBA');

    final String? countdown = _countdownLabel(parsedDate, type);
    final bool isSaved = _savedEventIds.contains(id);
    final bool canRsvp = _supportsRsvp(type);
    final bool isAttending = event['isAttending'] == true;
    final List<String> images = extractEditorialImages(event);
    final String? coverUrl = images.isNotEmpty && images.first.startsWith('http')
        ? images.first
        : null;
    final bool showCover = coverUrl != null || isGridItem;

    return _BouncingEventCard(
      onTap: () => _openEventDetail(event),
      child: Container(
        key: ValueKey(id.isNotEmpty ? id : title),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: countdown == 'TODAY'
                ? _freshMint.withValues(alpha: 0.45)
                : borderColor,
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.045),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: isGridItem ? MainAxisSize.max : MainAxisSize.min,
            children: [
              // Cover Media Header (when photo exists or in desktop grid)
              if (showCover)
                SizedBox(
                  height: isGridItem ? 148 : 168,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (coverUrl != null)
                        _buildNetworkImage(coverUrl, fit: BoxFit.cover)
                      else
                        _buildEditorialFallback(),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.25),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.35),
                            ],
                          ),
                        ),
                      ),
                      // Calendar Tear-Off Badge
                      Positioned(
                        top: 10,
                        left: 10,
                        child: _buildCalendarBadge(
                          month: month,
                          day: day,
                          isDark: isDark,
                          textColor: textColor,
                        ),
                      ),
                      // Photo count pill if multiple flyers
                      if (images.length > 1)
                        Positioned(
                          bottom: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.photo_library_outlined,
                                    size: 11.5, color: Colors.white),
                                const SizedBox(width: 4),
                                Text(
                                  "${images.length}",
                                  style: AppFonts.text(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Top-Right Bookmark Button
                      Positioned(
                        top: 10,
                        right: 10,
                        child: _buildGlassCircleBtn(
                          icon: isSaved
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_border_rounded,
                          iconColor: isSaved ? _champagneGold : Colors.white,
                          tooltip: isSaved ? "Unsave" : "Save",
                          onTap: () => _toggleSaved(id, title),
                        ),
                      ),
                    ],
                  ),
                ),

              // Body Content
              Padding(
                padding: EdgeInsets.fromLTRB(14, showCover ? 12 : 14, 14, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!showCover) ...[
                      _buildCalendarBadge(
                        month: month,
                        day: day,
                        isDark: isDark,
                        textColor: textColor,
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Category + Countdown Row
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: typeAccent.withValues(
                                      alpha: isDark ? 0.22 : 0.11),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  type.toUpperCase(),
                                  style: AppFonts.text(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                    color: isDark ? Colors.white : typeAccent,
                                  ),
                                ),
                              ),
                              if (countdown != null) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7.5, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: countdown == 'TODAY'
                                        ? _freshMint.withValues(
                                            alpha: isDark ? 0.24 : 0.14)
                                        : (countdown == 'PAST'
                                            ? subtleFill
                                            : _champagneGold.withValues(
                                                alpha: isDark ? 0.18 : 0.22)),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    countdown,
                                    style: AppFonts.text(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                      color: countdown == 'TODAY'
                                          ? accentColor
                                          : (countdown == 'PAST'
                                              ? subTextColor
                                              : (isDark
                                                  ? _champagneGold
                                                  : const Color(0xFF92400E))),
                                    ),
                                  ),
                                ),
                              ],
                              const Spacer(),
                              if (!showCover)
                                GestureDetector(
                                  onTap: () => _toggleSaved(id, title),
                                  child: Icon(
                                    isSaved
                                        ? Icons.bookmark_rounded
                                        : Icons.bookmark_border_rounded,
                                    size: 20,
                                    color:
                                        isSaved ? accentColor : subTextColor,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Title
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.display(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                              height: 1.25,
                            ),
                          ),

                          if (teaser.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              teaser,
                              maxLines: isGridItem ? 2 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.body(
                                fontSize: 12.5,
                                color: subTextColor,
                                height: 1.4,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),

                          // Time & Location Metadata
                          Row(
                            children: [
                              Icon(Icons.schedule_rounded,
                                  size: 13.5, color: accentColor),
                              const SizedBox(width: 4),
                              Text(
                                timeLabel,
                                style: AppFonts.text(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: subTextColor,
                                ),
                              ),
                              if (location.isNotEmpty) ...[
                                const SizedBox(width: 10),
                                Icon(Icons.location_on_outlined,
                                    size: 13.5, color: subTextColor),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    location,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.text(
                                      fontSize: 11.5,
                                      color: subTextColor,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (canRsvp) ...[
                            const SizedBox(height: 8),
                            _buildAttendeeStackRow(
                              event: event,
                              isDark: isDark,
                              cardColor: cardColor,
                              textColor: textColor,
                              subTextColor: subTextColor,
                              accentColor: accentColor,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              if (isGridItem) const Spacer(),

              // Action Footer Bar
              Divider(height: 1, color: borderColor),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Row(
                  children: [
                    if (canRsvp) ...[
                      Material(
                        color: isAttending
                            ? _brandEmerald
                            : _freshMint.withValues(
                                alpha: isDark ? 0.16 : 0.11),
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          onTap: () => _handleToggleRsvp(event),
                          borderRadius: BorderRadius.circular(18),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 6.5),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isAttending
                                      ? Icons.check_circle_rounded
                                      : Icons.event_available_rounded,
                                  size: 14.5,
                                  color: isAttending
                                      ? Colors.white
                                      : accentColor,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  isAttending ? "Going" : "Attend",
                                  style: AppFonts.text(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: isAttending
                                        ? Colors.white
                                        : accentColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    _buildCardFooterAction(
                      icon: Icons.calendar_month_outlined,
                      label: "Calendar",
                      color: canRsvp ? subTextColor : accentColor,
                      onTap: () => _addToCalendar(event),
                    ),
                    const SizedBox(width: 4),
                    _buildCardFooterAction(
                      icon: Icons.share_outlined,
                      label: "Share",
                      color: subTextColor,
                      onTap: () => _shareEvent(event),
                    ),
                    const Spacer(),
                    if (isAdmin && id.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: _coralAccent, size: 19),
                        tooltip: "Delete Event",
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _confirmDelete(id, title),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarBadge({
    required String month,
    required String day,
    required bool isDark,
    required Color textColor,
  }) {
    return Container(
      width: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 3),
              color: _brandEmerald,
              alignment: Alignment.center,
              child: Text(
                month,
                style: AppFonts.text(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: 0.7,
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 5),
              color: isDark ? const Color(0xFF1F2A26) : Colors.white,
              alignment: Alignment.center,
              child: Text(
                day,
                style: AppFonts.display(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardFooterAction({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15.5, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: AppFonts.text(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required bool isDark,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
    required bool hasActiveFilters,
  }) {
    final bool isSavedTab = _horizon == _TimeHorizon.saved;
    final IconData icon = isSavedTab
        ? Icons.bookmark_border_rounded
        : Icons.event_busy_rounded;
    final String heading = isSavedTab
        ? "No saved events yet"
        : (_horizon == _TimeHorizon.upcoming
            ? "No upcoming events right now"
            : "No matching events found");
    final String body = isSavedTab
        ? "Tap the bookmark icon on any event or webinar to keep it handy here."
        : "Try switching tabs, clearing your search, or check back soon for new ASCON announcements.";

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: accentColor),
            ),
            const SizedBox(height: 14),
            Text(
              heading,
              textAlign: TextAlign.center,
              style: AppFonts.display(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: AppFonts.body(
                fontSize: 13,
                color: subTextColor,
                height: 1.45,
              ),
            ),
            if (hasActiveFilters) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _horizon = _TimeHorizon.all;
                    _selectedCategory = "All";
                  });
                },
                icon: Icon(Icons.explore_outlined, size: 17, color: accentColor),
                label: Text(
                  "Browse All Events",
                  style: AppFonts.text(
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: accentColor.withValues(alpha: 0.6)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BouncingEventCard extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const _BouncingEventCard({required this.child, required this.onTap});

  @override
  State<_BouncingEventCard> createState() => _BouncingEventCardState();
}

class _BouncingEventCardState extends State<_BouncingEventCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 95),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}