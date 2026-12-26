import 'package:flutter/material.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../utils/call_utils.dart';
import '../viewmodels/profile_view_model.dart';
import '../widgets/full_screen_image.dart';
import '../widgets/robust_avatar.dart';
import 'alumni_detail_screen.dart';
import 'chat_screen.dart';

typedef CallLogEntry = Map<String, dynamic>;

class CallLogDetailScreen extends ConsumerWidget {
  final String name;
  final String? avatar;
  final String? callerId;
  final List<CallLogEntry> logs;

  const CallLogDetailScreen({
    super.key,
    required this.name,
    this.avatar,
    this.callerId,
    required this.logs,
  });

  bool get _hasCallerId => callerId != null && callerId!.trim().isNotEmpty;

  void _startCall(BuildContext context, WidgetRef ref, bool isVideo) {
    if (!_hasCallerId) return;
    final userProfile = ref.read(profileProvider).userProfile;
    final currentUserName = userProfile?['fullName'] ?? "Alumni User";
    final currentUserAvatar = userProfile?['profilePicture'];

    context.push('/call', extra: {
      'isGroupCall': false,
      'isVideoCall': isVideo,
      'remoteId': callerId!.trim(),
      'remoteName': name,
      'remoteAvatar': avatar,
      'channelName': generateCallChannelName(),
      'isIncoming': false,
      'currentUserName': currentUserName,
      'currentUserAvatar': currentUserAvatar,
    });
  }

  void _openChat(BuildContext context) {
    if (!_hasCallerId) return;
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          receiverId: callerId!.trim(),
          receiverName: name,
          receiverProfilePic: avatar,
          isOnline: false,
          isGroup: false,
        ),
      ),
    );
  }

  void _openProfile(BuildContext context) {
    if (!_hasCallerId) return;
    final id = callerId!.trim();
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => AlumniDetailScreen(
          alumniData: {
            'userId': id,
            '_id': id,
            'fullName': name,
            if (avatar != null && avatar!.trim().isNotEmpty)
              'profilePicture': avatar!.trim(),
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final primaryColor = Theme.of(context).primaryColor;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final subtleFill =
        isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF1F5F9);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    final int missedCount = logs.where((l) {
      final t = l['type']?.toString() ?? '';
      final s = l['status']?.toString() ?? '';
      return t == 'missed' || s == 'declined' || s == 'rejected';
    }).length;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: cardColor,
        foregroundColor: textColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: textColor),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          "Call Info",
          style: AppFonts.display(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: textColor,
          ),
        ),
        actions: [
          if (_hasCallerId)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Material(
                  color: subtleFill,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    onTap: () => _openProfile(context),
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_outline_rounded,
                            size: 15,
                            color: textColor,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            "Profile",
                            style: AppFonts.text(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: borderColor),
        ),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool isWide = constraints.maxWidth >= 840;

            final Widget contactCard = Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderColor),
                boxShadow: [
                  if (!isDark)
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                ],
              ),
              child: Column(
                children: [
                  _buildAvatar(
                    context,
                    avatar: avatar,
                    name: name,
                    radius: 44,
                    isDark: isDark,
                    cardColor: cardColor,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: AppFonts.display(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: subtleFill,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          "${logs.length} ${logs.length == 1 ? 'call' : 'calls'}",
                          style: AppFonts.text(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: subTextColor,
                          ),
                        ),
                      ),
                      if (missedCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF43F5E)
                                .withValues(alpha: isDark ? 0.16 : 0.10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            "$missedCount missed",
                            style: AppFonts.text(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFF43F5E),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (_hasCallerId) ...[
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: _buildActionButton(
                            icon: Icons.call_rounded,
                            label: "Voice",
                            bgColor: primaryColor.withValues(
                                alpha: isDark ? 0.22 : 0.10),
                            fgColor: isDark
                                ? const Color(0xFF6EE7B7)
                                : primaryColor,
                            borderColor: primaryColor.withValues(
                                alpha: isDark ? 0.35 : 0.18),
                            onTap: () => _startCall(context, ref, false),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildActionButton(
                            icon: Icons.videocam_rounded,
                            label: "Video",
                            bgColor: const Color(0xFF10B981)
                                .withValues(alpha: isDark ? 0.18 : 0.10),
                            fgColor: isDark
                                ? const Color(0xFF34D399)
                                : const Color(0xFF047857),
                            borderColor: const Color(0xFF10B981)
                                .withValues(alpha: isDark ? 0.30 : 0.20),
                            onTap: () => _startCall(context, ref, true),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildActionButton(
                            icon: Icons.chat_bubble_outline_rounded,
                            label: "Message",
                            bgColor: subtleFill,
                            fgColor: textColor,
                            borderColor: borderColor,
                            onTap: () => _openChat(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );

            final Widget historySection = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      Text(
                        "CALL HISTORY",
                        style: AppFonts.text(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: subTextColor,
                          letterSpacing: 0.7,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: subtleFill,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          "${logs.length}",
                          style: AppFonts.text(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (logs.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        vertical: 32, horizontal: 16),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: [
                        Icon(Icons.history_rounded,
                            size: 32, color: subTextColor),
                        const SizedBox(height: 8),
                        Text(
                          "No call records yet",
                          style: AppFonts.text(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: subTextColor,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderColor),
                      boxShadow: [
                        if (!isDark)
                          BoxShadow(
                            color: const Color(0xFF0F172A)
                                .withValues(alpha: 0.03),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                      ],
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: logs.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        indent: 66,
                        endIndent: 16,
                        color: borderColor,
                      ),
                      itemBuilder: (context, index) {
                        final log = logs[index];
                        final String type =
                            log['type']?.toString() ?? 'dialed';
                        final String callType =
                            log['callType']?.toString() ?? 'voice';
                        final String status = log['status']?.toString() ?? '';
                        final num durationNum = log['duration'] is num
                            ? log['duration'] as num
                            : 0;

                        final bool isMissedOrDeclined = type == 'missed' ||
                            status == 'declined' ||
                            status == 'rejected';
                        final Color statusColor = _getStatusColor(
                          type,
                          status,
                          isDark: isDark,
                        );

                        final String dateStr =
                            _formatFullDate(log['createdAt']?.toString());
                        final String detailSuffix = isMissedOrDeclined
                            ? (status == 'declined' || status == 'rejected'
                                ? "Declined"
                                : "Unanswered")
                            : (durationNum > 0
                                ? _formatDuration(durationNum)
                                : "");

                        return Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 13),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(
                                      alpha: isDark ? 0.16 : 0.10),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  _getIcon(type, callType),
                                  color: statusColor,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _getTypeLabel(type, callType),
                                      style: AppFonts.text(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: isMissedOrDeclined
                                            ? const Color(0xFFF43F5E)
                                            : textColor,
                                      ),
                                    ),
                                    const SizedBox(height: 2.5),
                                    Text(
                                      detailSuffix.isNotEmpty
                                          ? "$dateStr • $detailSuffix"
                                          : dateStr,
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
                              const SizedBox(width: 12),
                              Text(
                                _formatTime(log['createdAt']?.toString()),
                                style: AppFonts.text(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: subTextColor,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );

            if (isWide) {
              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: contactCard),
                        const SizedBox(width: 24),
                        Expanded(flex: 7, child: historySection),
                      ],
                    ),
                  ),
                ),
              );
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  contactCard,
                  const SizedBox(height: 20),
                  historySection,
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color bgColor,
    required Color fgColor,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: fgColor, size: 21),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.text(
                  color: fgColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(
    BuildContext context, {
    required String? avatar,
    required String name,
    required double radius,
    required bool isDark,
    required Color cardColor,
  }) {
    final String cleanUrl = avatar?.trim() ?? '';
    final String heroTag = "avatar_detail_${callerId ?? name}";

    return GestureDetector(
      onTap: () {
        if (cleanUrl.isNotEmpty) {
          Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => FullScreenImage(
                imageUrl: cleanUrl,
                heroTag: heroTag,
              ),
            ),
          );
        }
      },
      child: Hero(
        tag: heroTag,
        child: Container(
          padding: const EdgeInsets.all(2.5),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [Color(0xFF14532D), Color(0xFF10B981)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: cardColor,
              shape: BoxShape.circle,
            ),
            child: RobustAvatar(
              imageUrl: cleanUrl,
              name: name,
              radius: radius,
              isDark: isDark,
            ),
          ),
        ),
      ),
    );
  }

  IconData _getIcon(String type, String callType) {
    if (callType == 'video') {
      switch (type) {
        case 'missed':
          return Icons.missed_video_call_rounded;
        case 'dialed':
          return Icons.videocam_outlined;
        case 'received':
          return Icons.videocam_rounded;
        default:
          return Icons.videocam_rounded;
      }
    } else {
      switch (type) {
        case 'missed':
          return Icons.call_missed_rounded;
        case 'dialed':
          return Icons.call_made_rounded;
        case 'received':
          return Icons.call_received_rounded;
        default:
          return Icons.call_rounded;
      }
    }
  }

  Color _getStatusColor(String type, String status, {required bool isDark}) {
    if (type == 'missed' || status == 'declined' || status == 'rejected') {
      return const Color(0xFFF43F5E);
    }
    switch (type) {
      case 'received':
        return const Color(0xFF10B981);
      case 'dialed':
        return isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
      default:
        return isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    }
  }

  String _getTypeLabel(String type, String callType) {
    final bool isVideo = callType == 'video';
    switch (type) {
      case 'missed':
        return isVideo ? "Missed Video Call" : "Missed Call";
      case 'dialed':
        return isVideo ? "Outgoing Video Call" : "Outgoing Call";
      case 'received':
        return isVideo ? "Incoming Video Call" : "Incoming Call";
      default:
        return isVideo ? "Video Call" : "Call";
    }
  }

  String _formatFullDate(String? iso) {
    if (iso == null || iso.isEmpty) return "";
    final parsed = DateTime.tryParse(iso)?.toLocal();
    if (parsed == null) return "";
    return DateFormat('MMM d, yyyy').format(parsed);
  }

  String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return "";
    final parsed = DateTime.tryParse(iso)?.toLocal();
    if (parsed == null) return "";
    return DateFormat('h:mm a').format(parsed);
  }

  String _formatDuration(dynamic durationData) {
    if (durationData == null) return "0s";

    int totalSeconds = 0;
    if (durationData is int) {
      totalSeconds = durationData;
    } else if (durationData is double) {
      totalSeconds = durationData.round();
    } else {
      totalSeconds = int.tryParse(durationData.toString()) ?? 0;
    }

    if (totalSeconds <= 0) return "0s";
    if (totalSeconds < 60) return "${totalSeconds}s";

    final int minutes = totalSeconds ~/ 60;
    final int seconds = totalSeconds % 60;

    if (minutes < 60) {
      return "${minutes}m ${seconds > 0 ? '${seconds}s' : ''}".trim();
    }

    final int hours = minutes ~/ 60;
    final int remainingMinutes = minutes % 60;
    return "${hours}h ${remainingMinutes}m";
  }
}