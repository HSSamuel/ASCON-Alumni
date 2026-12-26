import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../viewmodels/dashboard_view_model.dart';
import '../viewmodels/events_view_model.dart';
import '../widgets/shimmer_utils.dart'; 
import 'event_detail_screen.dart';
import 'admin/add_content_screen.dart'; // ✅ Import Add Content Screen

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedCategory = "All";
  final List<String> _categories = [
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _addToCalendar(Map<String, dynamic> event) async {
    try {
      final rawDesc = (event['description'] ?? "").toString();
      final clippedDesc =
          rawDesc.length > 500 ? "${rawDesc.substring(0, 500)}..." : rawDesc;
      final title = Uri.encodeComponent((event['title'] ?? "ASCON Event").toString());
      final details = Uri.encodeComponent(clippedDesc);
      final location = Uri.encodeComponent((event['location'] ?? "Online").toString());
      
      DateTime start =
          DateTime.tryParse(event['date']?.toString() ?? '')?.toLocal() ??
              DateTime.now();

      final String rawTime = (event['time'] ?? '').toString().trim();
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

      DateTime end = start.add(const Duration(hours: 2));

      final fmt = DateFormat("yyyyMMdd'T'HHmmss");
      final dates = "${fmt.format(start)}/${fmt.format(end)}";

      final urlString = "https://www.google.com/calendar/render?action=TEMPLATE&text=$title&dates=$dates&ctz=Africa/Lagos&details=$details&location=$location";
      
      if (await canLaunchUrl(Uri.parse(urlString))) {
        await launchUrl(Uri.parse(urlString), mode: LaunchMode.externalApplication);
      } else {
        if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Could not open calendar.")));
      }
    } catch (e) {
      debugPrint("Calendar Error: $e");
    }
  }

  // ✅ NEW: Confirm Delete Dialog for Admins
  Future<void> _confirmDelete(String id) async {
    final confirm = await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Delete Event?"),
        content: const Text("This action cannot be undone."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text("Cancel")),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text("Delete", style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm == true) {
      final success = await ref.read(eventsProvider.notifier).deleteEvent(id);
      if (!mounted) return;
      if (success) {
        ref.read(dashboardProvider.notifier).loadData(isRefresh: true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Event deleted")),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Failed to delete event."),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // ✅ WATCH PROVIDER STATE
    final eventsState = ref.watch(eventsProvider);
    final allEvents = eventsState.events;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final textColor = Theme.of(context).textTheme.bodyLarge?.color;

    // Filter Logic (Local to View)
    final query = _searchController.text.toLowerCase();
    final filteredEvents = allEvents.where((event) {
      final title = (event['title'] ?? "").toString().toLowerCase();
      final type = (event['type'] ?? "General").toString();
      
      final matchesSearch = title.contains(query);
      final matchesCategory = _selectedCategory == "All" || type == _selectedCategory;

      return matchesSearch && matchesCategory;
    }).toList();

    final featuredEvents = allEvents.take(3).toList();
    final bool showFeatured = featuredEvents.isNotEmpty &&
        _searchController.text.isEmpty &&
        _selectedCategory == "All";

    // Calculate card width
    final screenWidth = MediaQuery.of(context).size.width;
    double cardWidth = (screenWidth - 48) / 2;
    if (cardWidth < 140) cardWidth = 140; 

    return Scaffold(
      backgroundColor: scaffoldBg,
      // ✅ FAB for Admins to Add Events
      floatingActionButton: eventsState.isAdmin ? FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const AddContentScreen(type: 'Event')));
        },
        backgroundColor: primaryColor,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text("Add Event", style: TextStyle(color: Colors.white)),
      ) : null,

      body: SafeArea(
        child: Column(
          children: [
            // 1. CUSTOM HEADER
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardColor,
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))
                ]
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (Navigator.canPop(context)) ...[
                        IconButton(
                          icon: Icon(Icons.arrow_back, color: textColor),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => Navigator.pop(context),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Text(
                        "Events",
                        style: AppFonts.text(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() {}), // Trigger rebuild to filter
                    decoration: InputDecoration(
                      hintText: "Find events...",
                      prefixIcon: Icon(Icons.search, color: Colors.grey[400]),
                      filled: true,
                      fillColor: isDark ? Colors.grey[800] : Colors.grey[100],
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    ),
                  ),
                ],
              ),
            ),

            // 2. SCROLLABLE CONTENT
            Expanded(
              child: eventsState.isLoading
                  ? const EventListSkeleton()
                  : RefreshIndicator(
                      onRefresh: () async => ref.read(eventsProvider.notifier).loadEvents(),
                      color: primaryColor,
                      child: CustomScrollView(
                        slivers: [
                          // A. FEATURED CAROUSEL
                          if (showFeatured)
                            SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                                    child: Text("Featured", style: AppFonts.text(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey[600])),
                                  ),
                                  SizedBox(
                                    height: 200,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      padding: const EdgeInsets.symmetric(horizontal: 16),
                                      itemCount: featuredEvents.length,
                                      separatorBuilder: (c, i) => const SizedBox(width: 16), 
                                      itemBuilder: (context, index) =>
                                          _buildFeaturedCard(
                                        context,
                                        Map<String, dynamic>.from(
                                            featuredEvents[index] as Map),
                                        cardWidth,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          // B. CATEGORY CHIPS (✅ Modified for single-line horizontal scroll)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(horizontal: 16), // Adds padding to ends but allows edge scrolling
                                child: Row(
                                  children: _categories.map((cat) {
                                    final isSelected = _selectedCategory == cat;
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8.0),
                                      child: ChoiceChip(
                                        label: Text(cat),
                                        selected: isSelected,
                                        selectedColor: primaryColor.withValues(alpha: 0.2),
                                        labelStyle: TextStyle(
                                          color: isSelected ? primaryColor : Colors.grey[600],
                                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal
                                        ),
                                        onSelected: (val) {
                                          setState(() {
                                            _selectedCategory = cat;
                                          });
                                        },
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                          ),

                          if (eventsState.errorMessage != null)
                            SliverToBoxAdapter(
                              child: Container(
                                margin:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 12),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.redAccent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  eventsState.errorMessage!,
                                  style: const TextStyle(
                                    color: Colors.redAccent,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),

                          // C. EVENTS LIST
                          if (filteredEvents.isEmpty)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.all(40.0),
                                child: Center(child: Text("No events found.", style: AppFonts.text(color: Colors.grey))),
                              ),
                            )
                          else
                            SliverList(
                              delegate: SliverChildBuilderDelegate(
                                // ✅ Updated to pass isAdmin
                                (context, index) => _buildEventRow(
                                  Map<String, dynamic>.from(
                                      filteredEvents[index] as Map),
                                  eventsState.isAdmin,
                                ),
                                childCount: filteredEvents.length,
                              ),
                            ),
                            
                          const SliverPadding(padding: EdgeInsets.only(bottom: 80)), // Extra padding for FAB
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeaturedCard(
      BuildContext context, Map<String, dynamic> event, double cardWidth) {
    final title = event['title']?.toString() ?? "Untitled";
    final parsedDate =
        DateTime.tryParse(event['date']?.toString() ?? '')?.toLocal();
    final String dateStr = parsedDate != null
        ? DateFormat("EEE, MMM d").format(parsedDate)
        : "Upcoming";

    String image = (event['image'] ?? event['imageUrl'] ?? '').toString();
    if (image.isEmpty &&
        event['images'] is List &&
        (event['images'] as List).isNotEmpty) {
      image = event['images'][0].toString();
    }
    final id = (event['_id'] ?? event['id'] ?? title).toString();

    return Container(
      width: cardWidth,
      key: ValueKey(id),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned.fill(
              child: image.startsWith('http')
                  ? CachedNetworkImage(
                      imageUrl: image,
                      fit: BoxFit.cover,
                      errorWidget: (c, u, e) => Container(
                          color: Colors.grey[300],
                          child: const Icon(Icons.event,
                              size: 50, color: Colors.grey)),
                    )
                  : Container(
                      color: Colors.grey[300],
                      child: const Icon(Icons.event,
                          size: 50, color: Colors.grey)),
            ),
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black.withValues(alpha: 0.8)],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 12, left: 10, right: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(color: const Color(0xFFD4AF37), borderRadius: BorderRadius.circular(6)),
                    child: Text(dateStr, style: const TextStyle(color: Colors.black, fontSize: 9, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 4, 
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.text(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    final String resolvedId =
                        (event['_id'] ?? event['id'] ?? '').toString();
                    final safeData = <String, dynamic>{
                      ...event,
                      '_id': resolvedId,
                    };
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute(
                        builder: (_) => EventDetailScreen(eventData: safeData),
                      ),
                    );
                  },
                ),
              ),
            )
          ],
        ),
      ),
    );
  }

  // ✅ Updated to accept isAdmin parameter
  Widget _buildEventRow(Map<String, dynamic> event, bool isAdmin) {
    final title = event['title'] ?? "Event";
    final location = (event['location'] ?? '').toString().trim();
    final id = event['_id'] ?? event['id'] ?? DateTime.now().toString();
    
    final DateTime? parsedDate =
        DateTime.tryParse(event['date']?.toString() ?? '')?.toLocal();
    final day = parsedDate != null ? DateFormat("d").format(parsedDate) : "--";
    final month = parsedDate != null
        ? DateFormat("MMM").format(parsedDate).toUpperCase()
        : "TBA";
    final rawTime = event['time']?.toString().trim() ?? '';
    final time = rawTime.isNotEmpty
        ? rawTime
        : (parsedDate != null ? DateFormat("h:mm a").format(parsedDate) : "TBA");

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Theme.of(context).textTheme.bodyLarge?.color;

    return Container(
      key: ValueKey(id),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.1)),
      ),
      child: InkWell(
        onTap: () {
          final String resolvedId =
              (event['_id'] ?? event['id'] ?? '').toString();
          final safeData = <String, dynamic>{
            ...event,
            '_id': resolvedId,
          };
          Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => EventDetailScreen(eventData: safeData),
            ),
          );
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Container(
                width: 50, height: 50,
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[800] : const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(month, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green[700])),
                    Text(day, style: AppFonts.text(fontSize: 18, fontWeight: FontWeight.w900, color: textColor)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppFonts.text(fontWeight: FontWeight.bold, fontSize: 16, color: textColor)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.access_time, size: 12, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Text(time, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                        if (location.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Icon(Icons.location_on,
                              size: 12, color: Colors.grey[500]),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              location,
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey[600]),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    )
                  ],
                ),
              ),
              // ✅ CONDITIONAL BUTTON: Delete if Admin, Calendar if User
              if (isAdmin)
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => _confirmDelete(id.toString()),
                  tooltip: "Delete Event",
                )
              else
                IconButton(
                  icon: const Icon(Icons.calendar_today_outlined, size: 20, color: Colors.blue),
                  onPressed: () => _addToCalendar(event),
                  tooltip: "Add to Calendar",
                )
            ],
          ),
        ),
      ),
    );
  }
}