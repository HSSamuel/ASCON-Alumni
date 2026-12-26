import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ascon_mobile/config/theme.dart';

import '../../../viewmodels/updates_view_model.dart';
import '../../../screens/alumni_detail_screen.dart';
import '../../robust_avatar.dart';

class LikesSheet extends ConsumerStatefulWidget {
  final String postId;

  const LikesSheet({super.key, required this.postId});

  static void show(BuildContext context, String postId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => LikesSheet(postId: postId),
    );
  }

  @override
  ConsumerState<LikesSheet> createState() => _LikesSheetState();
}

class _LikesSheetState extends ConsumerState<LikesSheet> {
  late Future<List<dynamic>> _likersFuture;

  @override
  void initState() {
    super.initState();
    _likersFuture =
        ref.read(updatesProvider.notifier).fetchLikers(widget.postId);
  }

  void _viewProfile(BuildContext context, Map<String, dynamic> user) {
    final userId = user['_id'] ?? user['userId'] ?? user['id'];
    if (userId == null) return;

    final alumniData = {
      ...user,
      'userId': userId,
      '_id': userId,
      'fullName': user['fullName'] ?? "User",
    };
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
          builder: (_) => AlumniDetailScreen(alumniData: alumniData)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (_, scrollController) {
        return FutureBuilder<List<dynamic>>(
          future: _likersFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text("Failed to load likes",
                        style: AppFonts.text(color: Colors.grey)),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => setState(() {
                        _likersFuture = ref
                            .read(updatesProvider.notifier)
                            .fetchLikers(widget.postId);
                      }),
                      child: const Text("Retry"),
                    ),
                  ],
                ),
              );
            }
            final likers = snapshot.data ?? [];

            return Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text("Likes",
                    style: AppFonts.text(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: textColor)),
                const Divider(),
                Expanded(
                  child: likers.isEmpty
                      ? Center(
                          child: Text("No likes yet",
                              style: AppFonts.text(color: Colors.grey)))
                      : SafeArea(
                          top: false,
                          child: ListView.builder(
                            controller: scrollController,
                            itemCount: likers.length,
                          itemBuilder: (context, index) {
                            final user = likers[index] is Map
                                ? Map<String, dynamic>.from(
                                    likers[index] as Map)
                                : <String, dynamic>{};
                            final bool isOnline = user['isOnline'] == true;

                            return ListTile(
                              onTap: () => _viewProfile(context, user),
                              leading: Stack(
                                children: [
                                  RobustAvatar(
                                    imageUrl:
                                        user['profilePicture']?.toString(),
                                    radius: 20,
                                    isDark: isDark,
                                  ),
                                  if (isOnline)
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: Colors.green,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Theme.of(context)
                                                .scaffoldBackgroundColor,
                                            width: 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              title: Text(
                                user['fullName']?.toString() ?? "Unknown",
                                style: AppFonts.text(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                (user['jobTitle'] ?? '').toString().trim().isNotEmpty
                                    ? user['jobTitle'].toString().trim()
                                    : "Member",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          },
                        ),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}