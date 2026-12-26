import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:intl/intl.dart';

import '../viewmodels/badge_view_model.dart';
import '../viewmodels/chat_view_model.dart';
import '../widgets/chat/call_logs_tab.dart';
import '../widgets/pulsing_online_dot.dart';
import '../widgets/robust_avatar.dart';
import '../widgets/shimmer_utils.dart';

typedef ChatMap = Map<String, dynamic>;

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  late final TabController _tabController;

  String _activeFilter = 'All'; // All, Unread, Direct, Groups

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_handleTabChange);
  }

  void _handleTabChange() {
    if (!mounted) return;
    if (_tabController.index == 1 && !_tabController.indexIsChanging) {
      ref.read(badgeProvider.notifier).clearMissedCallsBadge();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String _formatFirstName(String raw) {
    final tokens = raw
        .trim()
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll(RegExp(r'^[^a-zA-Z0-9]+|[^a-zA-Z0-9]+$'), ''))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return 'Alumni';
    final first = tokens.first;
    if (first.length > 1 && first == first.toUpperCase()) {
      return first[0].toUpperCase() + first.substring(1).toLowerCase();
    }
    return first;
  }

  ChatMap _getOtherParticipant(ChatMap conversation, String myId) {
    if (conversation['isGroup'] == true) {
      final groupRaw = conversation['groupId'];
      if (groupRaw is Map) {
        final group = Map<String, dynamic>.from(groupRaw);
        return {
          '_id': (group['_id'] ?? '').toString(),
          'fullName': group['name']?.toString() ??
              conversation['groupName']?.toString() ??
              "Group",
          'profilePicture': group['icon']?.toString() ??
              conversation['groupIcon']?.toString() ??
              '',
          'isOnline': false,
          'isGroup': true,
        };
      }
      return {
        '_id': (groupRaw ?? '').toString(),
        'fullName': conversation['groupName']?.toString() ?? "Group Chat",
        'profilePicture': conversation['groupIcon']?.toString() ?? '',
        'isGroup': true,
        'isOnline': false,
      };
    }

    final participants = conversation['participants'] as List?;
    if (participants == null || participants.isEmpty) {
      return {'_id': '', 'fullName': 'Unknown User', 'profilePicture': ''};
    }

    final otherRaw = participants.firstWhere(
      (p) => p is Map && p['_id']?.toString() != myId,
      orElse: () => {
        '_id': '',
        'fullName': 'Deleted User',
        'profilePicture': '',
        'isOnline': false,
      },
    );

    if (otherRaw is Map) {
      return Map<String, dynamic>.from(otherRaw);
    }
    return {'_id': '', 'fullName': 'Unknown User', 'profilePicture': ''};
  }

  int _readUnreadCount(ChatMap chat) {
    final raw = chat['unreadCount'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw?.toString() ?? '') ?? 0;
  }

  void _openChat(ChatMap user, String? conversationId) {
    final String targetId = (user['_id'] ?? '').toString();
    final bool isGroup = user['isGroup'] == true;
    if (targetId.isEmpty && (conversationId == null || conversationId.isEmpty)) {
      return;
    }

    context.push('/chat_detail', extra: {
      'conversationId': conversationId,
      'receiverId': targetId,
      'receiverName': user['fullName']?.toString() ??
          (isGroup ? 'Group Chat' : 'Alumni Member'),
      'receiverProfilePic': user['profilePicture']?.toString(),
      'isOnline': user['isOnline'] == true,
      'lastSeen': user['lastSeen']?.toString(),
      'isGroup': isGroup,
      'groupId': isGroup && targetId.isNotEmpty ? targetId : null,
    }).then((_) {
      if (mounted) {
        ref.read(chatProvider.notifier).loadConversations();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider);
    final badgeState = ref.watch(badgeProvider);
    final notifier = ref.read(chatProvider.notifier);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final accentColor = isDark ? Colors.green[300]! : primaryColor;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final subtleFill =
        isDark ? const Color(0xFF262626) : const Color(0xFFF3F4F6);

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 1. COMPACT CONTENT-FIRST HEADER (SEARCH + SEGMENTED SWITCHER)
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: cardColor,
                border: Border(
                  bottom: BorderSide(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.grey.withValues(alpha: 0.14),
                  ),
                ),
                boxShadow: [
                  if (!isDark)
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                      children: [
                        // Search Bar + Quick New Chat Button
                        Row(
                          children: [
                            Expanded(
                              child: ValueListenableBuilder<TextEditingValue>(
                                valueListenable: _searchController,
                                builder: (_, value, __) {
                                  return TextField(
                                    controller: _searchController,
                                    onChanged: notifier.searchConversations,
                                    style: AppFonts.text(
                                      fontSize: 14,
                                      color: textColor,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: "Search conversations...",
                                      hintStyle: AppFonts.text(
                                        color: Colors.grey[500],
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
                                        borderRadius: BorderRadius.circular(30),
                                        borderSide: BorderSide.none,
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(30),
                                        borderSide: BorderSide.none,
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(30),
                                        borderSide: BorderSide(
                                          color: accentColor,
                                          width: 1.4,
                                        ),
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 11,
                                      ),
                                      suffixIcon: value.text.isNotEmpty
                                          ? IconButton(
                                              icon: const Icon(
                                                Icons.close_rounded,
                                                size: 18,
                                              ),
                                              onPressed: () {
                                                _searchController.clear();
                                                notifier
                                                    .searchConversations("");
                                              },
                                            )
                                          : null,
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Tooltip(
                              message: "Start New Chat",
                              child: InkWell(
                                onTap: () => context.go('/directory'),
                                borderRadius: BorderRadius.circular(22),
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: primaryColor.withValues(
                                      alpha: isDark ? 0.28 : 0.12,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.edit_square,
                                    color: accentColor,
                                    size: 19,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Modern Segmented Pill Switcher (Chats | Call Logs)
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: subtleFill,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              _buildSegmentTab(
                                index: 0,
                                label: "Chats",
                                icon: Icons.chat_bubble_rounded,
                                badgeCount: badgeState.unreadMessageCount,
                                badgeColor: primaryColor,
                                isDark: isDark,
                                cardColor: cardColor,
                                accentColor: accentColor,
                                subTextColor: subTextColor,
                              ),
                              _buildSegmentTab(
                                index: 1,
                                label: "Call Logs",
                                icon: Icons.call_rounded,
                                badgeCount: badgeState.missedCallsCount,
                                badgeColor: Colors.redAccent,
                                isDark: isDark,
                                cardColor: cardColor,
                                accentColor: accentColor,
                                subTextColor: subTextColor,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
            ),

            // 2. FULL-WIDTH CONTENT AREA (CHATS + CALL LOGS)
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  chatState.isLoading && chatState.conversations.isEmpty
                      ? const ChatListSkeleton()
                      : RefreshIndicator(
                          color: accentColor,
                          onRefresh: () async {
                            await notifier.loadConversations();
                          },
                          child: _buildChatListTab(
                            chatState: chatState,
                            notifier: notifier,
                            isDark: isDark,
                            cardColor: cardColor,
                            primaryColor: primaryColor,
                            accentColor: accentColor,
                            textColor: textColor,
                            subTextColor: subTextColor,
                          ),
                        ),
                  const CallLogsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentTab({
    required int index,
    required String label,
    required IconData icon,
    required int badgeCount,
    required Color badgeColor,
    required bool isDark,
    required Color cardColor,
    required Color accentColor,
    required Color subTextColor,
  }) {
    final bool isSelected = _tabController.index == index;

    return Expanded(
      child: GestureDetector(
        onTap: () => _tabController.animateTo(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
          decoration: BoxDecoration(
            color: isSelected ? cardColor : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isSelected && !isDark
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
              Icon(
                icon,
                size: 16,
                color: isSelected ? accentColor : subTextColor,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: AppFonts.text(
                  fontSize: 13.5,
                  fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                  color: isSelected ? accentColor : subTextColor,
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: badgeColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeCount > 99 ? "99+" : "$badgeCount",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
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

  Widget _buildChatListTab({
    required ChatState chatState,
    required ChatNotifier notifier,
    required bool isDark,
    required Color cardColor,
    required Color primaryColor,
    required Color accentColor,
    required Color textColor,
    required Color subTextColor,
  }) {
    final List<ChatMap> allFiltered = chatState.filteredConversations
        .whereType()
        .map((c) => Map<String, dynamic>.from(c))
        .toList();

    final int unreadTotalCount =
        allFiltered.where((c) => _readUnreadCount(c) > 0).length;
    final int groupTotalCount =
        allFiltered.where((c) => c['isGroup'] == true).length;

    final List<ChatMap> displayedChats = allFiltered.where((c) {
      if (_activeFilter == 'Unread') return _readUnreadCount(c) > 0;
      if (_activeFilter == 'Groups') return c['isGroup'] == true;
      if (_activeFilter == 'Direct') return c['isGroup'] != true;
      return true;
    }).toList();

    final Set<String> seenOnlineIds = {};
    final List<ChatMap> onlineChats = [];
    for (final raw in chatState.onlineUsers.whereType()) {
      final chat = Map<String, dynamic>.from(raw);
      if (chat['isGroup'] == true) continue;
      final peer = _getOtherParticipant(chat, chatState.myId);
      final peerId = (peer['_id'] ?? '').toString().trim();
      if (peerId.isEmpty ||
          peerId == chatState.myId ||
          !seenOnlineIds.add(peerId)) {
        continue;
      }
      onlineChats.add(chat);
    }

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        // A. QUICK FILTER CHIPS (All, Unread, Direct, Groups)
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _buildFilterPill(
                  label: "All",
                  selected: _activeFilter == 'All',
                  isDark: isDark,
                  primaryColor: primaryColor,
                  onTap: () => setState(() => _activeFilter = 'All'),
                ),
                const SizedBox(width: 8),
                _buildFilterPill(
                  label: unreadTotalCount > 0
                      ? "Unread ($unreadTotalCount)"
                      : "Unread",
                  selected: _activeFilter == 'Unread',
                  isDark: isDark,
                  primaryColor: primaryColor,
                  onTap: () => setState(() => _activeFilter = 'Unread'),
                ),
                const SizedBox(width: 8),
                _buildFilterPill(
                  label: "Direct",
                  selected: _activeFilter == 'Direct',
                  isDark: isDark,
                  primaryColor: primaryColor,
                  onTap: () => setState(() => _activeFilter = 'Direct'),
                ),
                const SizedBox(width: 8),
                _buildFilterPill(
                  label: groupTotalCount > 0
                      ? "Groups ($groupTotalCount)"
                      : "Groups",
                  selected: _activeFilter == 'Groups',
                  isDark: isDark,
                  primaryColor: primaryColor,
                  onTap: () => setState(() => _activeFilter = 'Groups'),
                ),
              ],
            ),
          ),
        ),

        // B. ACTIVE NOW STRIP (ONLINE PEERS)
        if (onlineChats.isNotEmpty && _activeFilter != 'Groups')
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Row(
                    children: [
                      Text(
                        "Online Now",
                        style: AppFonts.text(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 92,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: onlineChats.length,
                    itemBuilder: (context, index) {
                      final chat = onlineChats[index];
                      final user = _getOtherParticipant(chat, chatState.myId);
                      return _buildActiveUserBubble(
                        user: user,
                        conversationId: chat['_id']?.toString(),
                        isDark: isDark,
                        textColor: textColor,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

        // C. MESSAGES SECTION LABEL
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Text(
                  _activeFilter == 'All'
                      ? "Messages"
                      : "$_activeFilter Conversations",
                  style: AppFonts.text(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: subTextColor,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(width: 8),
                if (displayedChats.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      "${displayedChats.length}",
                      style: AppFonts.text(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),

        // D. EMPTY STATE OR CONVERSATION CARDS
        if (displayedChats.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _activeFilter == 'Unread'
                            ? Icons.mark_chat_read_outlined
                            : Icons.chat_bubble_outline_rounded,
                        size: 38,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _activeFilter == 'Unread'
                          ? "You're all caught up!"
                          : (_searchController.text.trim().isNotEmpty
                              ? "No matching conversations"
                              : "No conversations yet"),
                      style: AppFonts.text(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _activeFilter == 'Unread'
                          ? "All your messages have been read."
                          : "Start a conversation with fellow ASCON alumni.",
                      textAlign: TextAlign.center,
                      style: AppFonts.text(
                        fontSize: 13,
                        color: subTextColor,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_activeFilter != 'All' ||
                        _searchController.text.trim().isNotEmpty)
                      OutlinedButton(
                        onPressed: () {
                          _searchController.clear();
                          notifier.searchConversations("");
                          setState(() => _activeFilter = 'All');
                        },
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: accentColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        child: Text(
                          "Show All Chats",
                          style: AppFonts.text(
                            fontWeight: FontWeight.w800,
                            color: accentColor,
                          ),
                        ),
                      )
                    else
                      ElevatedButton.icon(
                        onPressed: () => context.go('/directory'),
                        icon: const Icon(Icons.people_alt_rounded, size: 16),
                        label: Text(
                          "Explore Alumni Directory",
                          style: AppFonts.text(fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _buildChatCard(
                  chat: displayedChats[index],
                  myId: chatState.myId,
                  typingStatus: chatState.typingStatus,
                  notifier: notifier,
                  isDark: isDark,
                  cardColor: cardColor,
                  primaryColor: primaryColor,
                  accentColor: accentColor,
                  textColor: textColor,
                  subTextColor: subTextColor,
                ),
                childCount: displayedChats.length,
              ),
            ),
          ),

        const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
      ],
    );
  }

  Widget _buildFilterPill({
    required String label,
    required bool selected,
    required bool isDark,
    required Color primaryColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6.5),
        decoration: BoxDecoration(
          color: selected
              ? primaryColor
              : (isDark ? const Color(0xFF222222) : Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? primaryColor
                : (isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.grey.withValues(alpha: 0.25)),
          ),
        ),
        child: Text(
          label,
          style: AppFonts.text(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: selected
                ? Colors.white
                : (isDark ? Colors.grey[300] : const Color(0xFF374151)),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveUserBubble({
    required ChatMap user,
    required String? conversationId,
    required bool isDark,
    required Color textColor,
  }) {
    final String fullName = user['fullName']?.toString() ?? 'Alumni';
    final String firstName = _formatFirstName(fullName);

    return GestureDetector(
      onTap: () => _openChat(user, conversationId),
      child: Padding(
        padding: const EdgeInsets.only(right: 14),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFF10B981), Color(0xFFD4AF37)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      shape: BoxShape.circle,
                    ),
                    child: RobustAvatar(
                      imageUrl: user['profilePicture']?.toString(),
                      name: fullName,
                      radius: 25,
                      isDark: isDark,
                    ),
                  ),
                ),
                const Positioned(
                  right: 1,
                  bottom: 1,
                  child: PulsingOnlineDot(),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 62,
              child: Text(
                firstName,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.text(
                  fontSize: 11.5,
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

  Widget _buildChatCard({
    required ChatMap chat,
    required String myId,
    required Map<String, bool> typingStatus,
    required ChatNotifier notifier,
    required bool isDark,
    required Color cardColor,
    required Color primaryColor,
    required Color accentColor,
    required Color textColor,
    required Color subTextColor,
  }) {
    final other = _getOtherParticipant(chat, myId);
    final String convId = chat['_id']?.toString() ?? '';
    final String displayName = other['fullName']?.toString() ?? 'Alumni Member';

    String lastMessageText = "Message";
    String? senderId;

    final String status = chat['lastMessageStatus']?.toString() ?? 'sent';
    final bool isRead = chat['lastMessageIsRead'] == true || status == 'read';

    final dynamic lastMsgObj = chat['lastMessage'];
    if (lastMsgObj is Map) {
      lastMessageText = (lastMsgObj['text'] ??
              (lastMsgObj['fileUrl'] != null ? "Attachment" : "Message"))
          .toString();
      senderId = lastMsgObj['senderId']?.toString();
      if (senderId == null && lastMsgObj['sender'] != null) {
        senderId = lastMsgObj['sender'] is Map
            ? lastMsgObj['sender']['_id']?.toString()
            : lastMsgObj['sender']?.toString();
      }
    } else if (lastMsgObj is String && lastMsgObj.trim().isNotEmpty) {
      lastMessageText = lastMsgObj;
    }

    if (senderId == null && chat['lastMessageSender'] != null) {
      final rawSender = chat['lastMessageSender'];
      senderId = rawSender is Map
          ? rawSender['_id']?.toString()
          : rawSender.toString();
    }

    final int unreadCount = _readUnreadCount(chat);
    final bool hasUnread = unreadCount > 0;
    final bool isOnline = other['isOnline'] == true;
    final bool isTyping = typingStatus[convId] ?? false;
    final String time = _formatTime(chat['lastMessageAt']?.toString());
    final bool isGroup = chat['isGroup'] == true;
    final bool isMe = senderId != null && senderId == myId;

    IconData tickIcon = Icons.check_rounded;
    Color tickColor = Colors.grey;
    if (status == 'read' || isRead) {
      tickIcon = Icons.done_all_rounded;
      tickColor = const Color(0xFF3B82F6);
    } else if (status == 'delivered') {
      tickIcon = Icons.done_all_rounded;
      tickColor = Colors.grey;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Dismissible(
          key: Key(convId.isNotEmpty ? convId : displayName),
          direction: convId.isNotEmpty
              ? DismissDirection.endToStart
              : DismissDirection.none,
          background: Container(
            color: Colors.redAccent,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 22),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Delete",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                SizedBox(width: 6),
                Icon(Icons.delete_outline_rounded, color: Colors.white),
              ],
            ),
          ),
          confirmDismiss: (_) async {
            return await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                title: Text(
                  "Delete Chat?",
                  style: AppFonts.text(fontWeight: FontWeight.w900),
                ),
                content: Text(
                  "This conversation will be removed from your list.",
                  style: AppFonts.text(fontSize: 14),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text("Cancel"),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text(
                      "Delete",
                      style: TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
          onDismissed: (_) => notifier.deleteConversation(convId),
          child: Material(
            color: hasUnread
                ? (isDark
                    ? const Color(0xFF17281F)
                    : const Color(0xFFF1F9F4))
                : cardColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: hasUnread
                    ? accentColor.withValues(alpha: isDark ? 0.35 : 0.25)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.07)
                        : Colors.grey.withValues(alpha: 0.14)),
              ),
            ),
            child: InkWell(
              onTap: () => _openChat(other, convId),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    // Avatar with online pulse or group badge
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        RobustAvatar(
                          imageUrl: other['profilePicture']?.toString(),
                          name: displayName,
                          radius: 26,
                          isDark: isDark,
                        ),
                        if (isOnline && !isGroup)
                          const Positioned(
                            right: 0,
                            bottom: 0,
                            child: PulsingOnlineDot(),
                          )
                        else if (isGroup)
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: Container(
                              padding: const EdgeInsets.all(3.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1B5E3A),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: cardColor,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.groups_rounded,
                                size: 11,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 14),

                    // Name, Group Pill, Timestamp, Message Preview, Unread Pill
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppFonts.text(
                                          fontWeight: hasUnread
                                              ? FontWeight.w900
                                              : FontWeight.w800,
                                          fontSize: 15.5,
                                          color: textColor,
                                        ),
                                      ),
                                    ),
                                    if (isGroup) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFD4AF37)
                                              .withValues(
                                            alpha: isDark ? 0.16 : 0.14,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          "GROUP",
                                          style: AppFonts.text(
                                            fontSize: 8.5,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.5,
                                            color: isDark
                                                ? const Color(0xFFF0C95C)
                                                : const Color(0xFF9E7B14),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                time,
                                style: AppFonts.text(
                                  fontSize: 11.5,
                                  color: hasUnread ? accentColor : subTextColor,
                                  fontWeight: hasUnread
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Expanded(
                                child: isTyping
                                    ? Row(
                                        children: [
                                          Icon(
                                            Icons.more_horiz_rounded,
                                            size: 16,
                                            color: accentColor,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            "Typing...",
                                            style: AppFonts.text(
                                              color: accentColor,
                                              fontStyle: FontStyle.italic,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                        ],
                                      )
                                    : Row(
                                        children: [
                                          if (isMe && !isGroup) ...[
                                            Icon(
                                              tickIcon,
                                              size: 16,
                                              color: tickColor,
                                            ),
                                            const SizedBox(width: 5),
                                          ],
                                          Expanded(
                                            child: Text(
                                              lastMessageText,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppFonts.text(
                                                color: hasUnread
                                                    ? textColor
                                                    : subTextColor,
                                                fontWeight: hasUnread
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                              if (hasUnread)
                                Container(
                                  margin: const EdgeInsets.only(left: 10),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 22,
                                  ),
                                  decoration: BoxDecoration(
                                    color: primaryColor,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    unreadCount > 99 ? "99+" : "$unreadCount",
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                    ),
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
          ),
        ),
      ),
    );
  }

  String _formatTime(String? dateString) {
    if (dateString == null || dateString.trim().isEmpty) return "";
    final parsed = DateTime.tryParse(dateString);
    if (parsed == null) return "";
    final date = parsed.toLocal();
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final dateStart = DateTime(date.year, date.month, date.day);
    final dayDiff = todayStart.difference(dateStart).inDays;

    if (dayDiff <= 0) {
      return DateFormat('h:mm a').format(date);
    } else if (dayDiff == 1) {
      return "Yesterday";
    } else if (dayDiff < 7) {
      return DateFormat('E').format(date);
    }
    return DateFormat('dd/MM').format(date);
  }
}