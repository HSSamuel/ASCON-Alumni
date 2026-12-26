import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:ascon_mobile/config/theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart'; 
import 'package:http/http.dart' as http; 
import 'package:url_launcher/url_launcher.dart'; 

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../viewmodels/profile_view_model.dart';

import '../config.dart'; 
import '../services/data_service.dart';
import '../services/auth_service.dart';
import '../services/api_client.dart'; 
import '../services/socket_service.dart';
import '../utils/call_utils.dart';
import 'package:go_router/go_router.dart';
import 'alumni_detail_screen.dart';
import '../widgets/full_screen_image.dart';
import '../widgets/robust_avatar.dart';

class GroupInfoScreen extends ConsumerStatefulWidget {
  final String groupId;
  final String groupName;

  const GroupInfoScreen({super.key, required this.groupId, required this.groupName});

  @override
  ConsumerState<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends ConsumerState<GroupInfoScreen> {
  final DataService _dataService = DataService();
  final ApiClient _api = ApiClient();
  final ImagePicker _picker = ImagePicker();
  
  Map<String, dynamic>? _groupData;
  List<dynamic> _allMembers = [];
  List<dynamic> _filteredMembers = [];
  List<dynamic> _admins = [];
  
  bool _isLoading = true;
  bool _isCurrentUserAdmin = false;
  String? _myUserId;
  
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _setupSocketListener();
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) _loadGroupInfo();
      });
    });
  }

  @override
  void dispose() {
    SocketService().socket?.off('removed_from_group', _onRemovedFromGroup);
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onRemovedFromGroup(dynamic data) {
    if (!mounted || data is! Map) return;
    if (data['groupId']?.toString() == widget.groupId) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          title: const Text("Access Revoked"),
          content: const Text("You have been removed from this group."),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(c);
                if (mounted) {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                }
              },
              child: const Text("OK"),
            )
          ],
        ),
      );
    }
  }

  void _setupSocketListener() {
    final socket = SocketService().socket;
    if (socket == null) return;
    socket.off('removed_from_group', _onRemovedFromGroup);
    socket.on('removed_from_group', _onRemovedFromGroup);
  }

  Future<void> _loadGroupInfo() async {
    _myUserId = await AuthService().currentUserId;
    final result = await _dataService.fetchGroupInfo(widget.groupId);
    
    if (mounted) {
      List<dynamic> members = List.from(result?['members'] ?? []);

      members.sort((a, b) {
        final bool isAdminA = a['isAdmin'] ?? false;
        final bool isAdminB = b['isAdmin'] ?? false;

        if (isAdminA && !isAdminB) return -1;
        if (!isAdminA && isAdminB) return 1;
        return (a['fullName'] ?? "").toString().compareTo(b['fullName'] ?? "");
      });

      setState(() {
        _groupData = result;
        _allMembers = members;
        _filteredMembers = members; 
        _admins = result?['admins'] ?? [];
        _isCurrentUserAdmin = result?['isCurrentUserAdmin'] ?? false;
        _isLoading = false;
      });
    }
  }

  ImageProvider? _getSafeImageProvider(String? imgUrl) {
    if (imgUrl == null || imgUrl.trim().isEmpty) return null;
    final cleanUrl = imgUrl.toLowerCase().trim();
    if (cleanUrl.contains('default-user')) return null;
    if (cleanUrl.startsWith('http')) return CachedNetworkImageProvider(imgUrl);
    return null;
  }

  void _filterMembers(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredMembers = _allMembers;
      } else {
        _filteredMembers = _allMembers.where((m) {
          final name = (m['fullName'] ?? "").toString().toLowerCase();
          final job = (m['jobTitle'] ?? "").toString().toLowerCase();
          return name.contains(query.toLowerCase()) || job.contains(query.toLowerCase());
        }).toList();
      }
    });
  }

  Future<void> _handleGroupIconOptions() async {
    showModalBottomSheet(
      context: context, 
      builder: (ctx) => Wrap(
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text("Choose from Gallery"),
            onTap: () { Navigator.pop(ctx); _pickAndUploadIcon(); }
          ),
          if (_groupData?['icon'] != null && _groupData!['icon'] != "")
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text("Remove Icon (Revert to Default)", style: TextStyle(color: Colors.red)),
              onTap: () { Navigator.pop(ctx); _revertIcon(); }
            ),
        ],
      )
    );
  }

  Future<void> _pickAndUploadIcon() async {
    final XFile? image =
        await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (image == null || !mounted) return;
    setState(() => _isLoading = true);
    final success = await _dataService.updateGroupIcon(widget.groupId, image);
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Group Icon Updated!")));
      _loadGroupInfo();
    } else {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Failed to update icon.")));
    }
  }

  Future<void> _revertIcon() async {
    setState(() => _isLoading = true);
    final success = await _dataService.removeGroupIcon(widget.groupId);
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Icon removed.")));
      _loadGroupInfo();
    } else {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Failed to remove icon.")));
    }
  }

  void _initiateGroupCall() {
    final String uniqueChannel = generateCallChannelName(groupId: widget.groupId);

    final userProfile = ref.read(profileProvider).userProfile;
    final currentUserName = userProfile?['fullName'] ?? "Alumni User";
    final currentUserAvatar = userProfile?['profilePicture'];

    List<String> targets = _allMembers
        .map((m) => m['_id'].toString())
        .where((id) => id != _myUserId)
        .toList();

    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No other members in group to call.")),
      );
      return;
    }

    final safeTargets = targets.take(15).toList();

    context.push('/call', extra: {
      'isGroupCall': true,
      'isVideoCall': false,
      'groupId': widget.groupId,
      'targetIds': safeTargets,
      'remoteName': widget.groupName,
      'remoteId': null,
      'channelName': uniqueChannel,
      'remoteAvatar': _groupData?['icon'],
      'isIncoming': false,
      'currentUserName': currentUserName,
      'currentUserAvatar': currentUserAvatar,
    });
  }

  void _openDocsSheet() {
    final theme = Theme.of(context);
    final docsFuture = _api.get('/api/groups/${widget.groupId}/documents');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.cardColor,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("📂 Group Documents", style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  IconButton(
                    onPressed: () => _uploadFile(sheetContext),
                    icon: const Icon(Icons.upload_file, color: Colors.blue),
                  ),
                ],
              ),
              const Divider(),
              Expanded(
                child: FutureBuilder(
                  future: docsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                    if (snapshot.hasError) return const Center(child: Text("Error loading files"));

                    List files = [];
                    try {
                      final apiResponse = snapshot.data;
                      if (apiResponse != null) {
                        if (apiResponse['data'] is Map) {
                          final body = apiResponse['data'];
                          if (body['data'] is List) {
                            files = body['data'];
                          }
                        } else if (apiResponse['data'] is List) {
                          files = apiResponse['data'];
                        }
                      }
                    } catch (e) {
                      debugPrint("Docs Parse Error: $e");
                    }

                    if (files.isEmpty) {
                      return Center(child: Text("No documents yet.", style: theme.textTheme.bodyMedium));
                    }

                    return ListView.builder(
                      controller: scrollCtrl,
                      itemCount: files.length,
                      itemBuilder: (context, index) {
                        final rawFile = files[index];
                        final file = rawFile is Map
                            ? Map<String, dynamic>.from(rawFile)
                            : <String, dynamic>{};
                        final String fileName =
                            file['fileName']?.toString() ?? "Unknown File";
                        final parsedDate = DateTime.tryParse(
                                file['createdAt']?.toString() ?? '')
                            ?.toLocal();
                        final String date = parsedDate != null
                            ? DateFormat('MMM d').format(parsedDate)
                            : "Unknown Date";
                        final String url = file['fileUrl']?.toString() ?? "";
                        final String docId = (file['_id'] ?? '').toString();
                        final String uploaderId = file['uploader'] is Map
                            ? (file['uploader']['_id'] ?? '').toString()
                            : (file['uploader'] ?? '').toString();

                        final bool canDelete = docId.isNotEmpty &&
                            (_isCurrentUserAdmin || (uploaderId == _myUserId));

                        return ListTile(
                          leading: const Icon(Icons.insert_drive_file, color: Colors.redAccent),
                          title: Text(fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text("Uploaded $date"),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.download_rounded, size: 20, color: Colors.grey),
                                onPressed: () async {
                                  final uri = Uri.tryParse(url);
                                  if (uri != null &&
                                      (uri.scheme == 'http' ||
                                          uri.scheme == 'https') &&
                                      await canLaunchUrl(uri)) {
                                    await launchUrl(uri,
                                        mode: LaunchMode.externalApplication);
                                  }
                                },
                              ),
                              if (canDelete)
                                IconButton(
                                  icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                                  onPressed: () =>
                                      _deleteDocument(sheetContext, docId),
                                ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _uploadFile(BuildContext sheetContext) async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        withData: kIsWeb,
      );

      if (result != null && result.files.isNotEmpty) {
        final platformFile = result.files.single;
        if (!mounted) return;

        final allowedExt = RegExp(
          r'\.(pdf|doc|docx|xls|xlsx|ppt|pptx|txt|csv|zip|jpg|jpeg|png|webp)$',
          caseSensitive: false,
        );
        if (!allowedExt.hasMatch(platformFile.name)) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Unsupported document format."),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }
        if (platformFile.size > 15 * 1024 * 1024) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("File exceeds the 15 MB limit."),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }

        if (sheetContext.mounted) {
          Navigator.pop(sheetContext);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Uploading file..."),
              duration: Duration(seconds: 1)),
        );

        Future<http.Response> sendUpload(String activeToken) async {
          final request = http.MultipartRequest(
            'POST',
            Uri.parse(
                '${AppConfig.baseUrl}/api/groups/${widget.groupId}/documents'),
          );
          request.headers['auth-token'] = activeToken;
          request.headers['Authorization'] = 'Bearer $activeToken';

          if (kIsWeb) {
            if (platformFile.bytes != null) {
              request.files.add(http.MultipartFile.fromBytes(
                'file',
                platformFile.bytes!,
                filename: platformFile.name,
              ));
            } else {
              throw Exception("File bytes are missing. Cannot upload on Web.");
            }
          } else if (platformFile.path != null) {
            request.files.add(
                await http.MultipartFile.fromPath('file', platformFile.path!));
          } else {
            throw Exception("File path is missing.");
          }

          final streamed = await request.send().timeout(AppConfig.apiTimeout);
          return http.Response.fromStream(streamed)
              .timeout(AppConfig.apiTimeout);
        }

        String? token = await AuthService().getToken();
        if (token == null || token.isEmpty) {
          throw Exception("Session expired. Please log in again.");
        }

        var response = await sendUpload(token);
        if (response.statusCode == 401 && _api.onTokenRefresh != null) {
          final refreshed = await _api.onTokenRefresh!();
          if (refreshed != null && refreshed.isNotEmpty) {
            response = await sendUpload(refreshed);
          }
        }

        if (!mounted) return;

        if (response.statusCode >= 200 && response.statusCode < 300) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("File uploaded successfully!")),
          );
          _openDocsSheet();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Upload failed: ${response.statusCode}")),
          );
        }
      }
    } catch (e) {
      debugPrint("Upload Error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
      }
    }
  }

  Future<void> _deleteDocument(BuildContext sheetContext, String docId) async {
    if (sheetContext.mounted) {
      Navigator.pop(sheetContext);
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Deleting file...")));

    final success = await _dataService.deleteGroupDocument(widget.groupId, docId);

    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("File deleted.")));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Failed to delete file.")));
      }
      _openDocsSheet(); 
    }
  }

  void _openNoticeBoard() {
    final theme = Theme.of(context);
    final noticesFuture = _api.get('/api/groups/${widget.groupId}/notices');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scrollController) => Container(
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: theme.dividerColor))
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text("📢 Notice Board", style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                    if (_isCurrentUserAdmin)
                      TextButton.icon(
                        onPressed: () => _postOrEditNotice(sheetContext, null),
                        icon: const Icon(Icons.add, size: 18), 
                        label: const Text("Post")
                      )
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder(
                  future: noticesFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return const Center(child: Text("Failed to load notices"));
                    }
                    
                    List<dynamic> notices = [];
                    try {
                      final apiResponse = snapshot.data;
                      if (apiResponse != null) {
                        if (apiResponse['data'] is Map) {
                          final body = apiResponse['data']; 
                          if (body['data'] is List) {
                            notices = body['data'];
                          } else if (body is List) {
                            notices = body; 
                          }
                        } else if (apiResponse['data'] is List) {
                          notices = apiResponse['data']; 
                        }
                      }
                    } catch (e) {
                      debugPrint("Notice Parsing Error: $e");
                    }

                    if (notices.isEmpty) {
                      return Center(child: Text("No notices yet.", style: theme.textTheme.bodyMedium));
                    }

                    return ListView.builder(
                      controller: scrollController,
                      itemCount: notices.length,
                      itemBuilder: (context, index) {
                        final notice = notices[index];
                        final dynamic postedBy = notice['postedBy'];
                        final String? posterId = postedBy is Map
                            ? postedBy['_id']?.toString()
                            : postedBy?.toString();
                        final bool isPoster =
                            posterId != null && posterId == _myUserId;
                        final bool canManage = _isCurrentUserAdmin || isPoster;

                        return Card(
                          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          elevation: 0,
                          color: Colors.amber.withValues(alpha: 0.1),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.amber.withValues(alpha: 0.2))),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.push_pin, size: 16, color: Colors.amber),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        notice['title'] ?? "Notice", 
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: theme.textTheme.bodyLarge?.color)
                                      )
                                    ),
                                    
                                    if (canManage)
                                      PopupMenuButton<String>(
                                        onSelected: (val) {
                                          if (val == 'edit') {
                                            _postOrEditNotice(
                                                sheetContext, notice);
                                          }
                                          if (val == 'delete') {
                                            _deleteNotice(
                                                sheetContext,
                                                notice['_id'].toString());
                                          }
                                        },
                                        itemBuilder: (c) => [
                                          const PopupMenuItem(value: 'edit', child: Text("Edit")),
                                          const PopupMenuItem(value: 'delete', child: Text("Delete", style: TextStyle(color: Colors.red))),
                                        ],
                                        child: Icon(Icons.more_vert, size: 18, color: theme.iconTheme.color),
                                      )
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  notice['content'] ?? "", 
                                  style: TextStyle(color: theme.textTheme.bodyMedium?.color)
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  "Posted on ${DateFormat('MMM d, y').format(DateTime.tryParse(notice['createdAt']?.toString() ?? '')?.toLocal() ?? DateTime.now())}",
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: theme.textTheme.bodySmall?.color ??
                                          Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _postOrEditNotice(
      BuildContext parentContext, Map<String, dynamic>? existingNotice) async {
    final isEditing = existingNotice != null;
    final titleCtrl =
        TextEditingController(text: isEditing ? existingNotice['title'] : "");
    final bodyCtrl =
        TextEditingController(text: isEditing ? existingNotice['content'] : "");

    try {
      final Map<String, String>? result = await showDialog(
        context: parentContext,
        builder: (c) => AlertDialog(
          title: Text(isEditing ? "Edit Notice" : "Post Announcement"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  maxLength: 200,
                  decoration: const InputDecoration(
                      labelText: "Title", border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 3,
                  maxLength: 3000,
                  decoration: const InputDecoration(
                      labelText: "Content", border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c), child: const Text("Cancel")),
            ElevatedButton(
              onPressed: () {
                final t = titleCtrl.text.trim();
                final b = bodyCtrl.text.trim();
                if (t.isEmpty || b.isEmpty) return;
                Navigator.pop(c, {'title': t, 'content': b});
              },
              child: Text(isEditing ? "Save" : "Post"),
            ),
          ],
        ),
      );

      if (result == null || !mounted) return;

      if (isEditing) {
        final ok = await _dataService.editGroupNotice(
          widget.groupId,
          existingNotice['_id'].toString(),
          result['title']!,
          result['content']!,
        );
        if (!ok) {
          throw Exception("Failed to update notice.");
        }
      } else {
        await _api.post('/api/groups/${widget.groupId}/notices', result);
      }

      if (!mounted) return;
      if (parentContext.mounted) Navigator.pop(parentContext);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isEditing ? "Notice Updated" : "Notice Posted")),
      );
      _openNoticeBoard();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text("Notice failed: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      titleCtrl.dispose();
      bodyCtrl.dispose();
    }
  }

  Future<void> _deleteNotice(BuildContext sheetContext, String noticeId) async {
    if (sheetContext.mounted) Navigator.pop(sheetContext);
    final success =
        await _dataService.deleteGroupNotice(widget.groupId, noticeId);
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Notice deleted.")));
      _openNoticeBoard();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Failed to delete notice."),
            backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _toggleAdmin(String userId, String name) async {
    final ok = await _dataService.toggleGroupAdmin(widget.groupId, userId);
    if (!mounted) return;
    if (ok) {
      _loadGroupInfo();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Role updated for $name")));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Failed to update role."),
            backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _removeMember(String userId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Remove Member?"),
        content: const Text("Remove this member from the group?"),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Cancel")),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Remove", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final ok = await _dataService.removeGroupMember(widget.groupId, userId);
    if (!mounted) return;
    if (ok) {
      _loadGroupInfo();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Failed to remove member."),
            backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _viewProfile(String userId) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final fullProfile = await _dataService.fetchAlumniById(userId);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      if (fullProfile != null) {
        Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => AlumniDetailScreen(alumniData: fullProfile)),
        );
      }
    } catch (_) {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color deepEmerald = Color(0xFF0B3521);
    const Color brandEmerald = Color(0xFF1B5E3A);
    const Color brightEmerald = Color(0xFF257048);
    const Color champagneGold = Color(0xFFE6C367);

    final String? iconUrl = _groupData?['icon']?.toString().trim();
    final bool hasCustomIcon = iconUrl != null && iconUrl.startsWith('http');
    final String groupType =
        (_groupData?['type']?.toString().trim().isNotEmpty == true)
            ? _groupData!['type'].toString().trim()
            : 'Community';
    final String description =
        (_groupData?['description'] ?? '').toString().trim();
    final int memberCount = _allMembers.length;
    final String memberLabel =
        "$memberCount ${memberCount == 1 ? 'Member' : 'Members'}";

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = theme.cardColor;
    final primaryColor = theme.primaryColor;
    final accentColor = isDark ? const Color(0xFF34D399) : brandEmerald;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final subtleFill =
        isDark ? const Color(0xFF222B27) : const Color(0xFFF1F5F9);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final String heroTag = "group_icon_${widget.groupId}";
    final double topPad = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: accentColor))
          : Stack(
              children: [
                CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    // 1. EXECUTIVE EMERALD HERO HEADER
                    SliverToBoxAdapter(
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                        child: Container(
                          height: topPad + 236,
                          width: double.infinity,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                deepEmerald,
                                brandEmerald,
                                brightEmerald,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (hasCustomIcon)
                                GestureDetector(
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => FullScreenImage(
                                          imageUrl: iconUrl,
                                          heroTag: heroTag,
                                        ),
                                      ),
                                    );
                                  },
                                  child: Hero(
                                    tag: heroTag,
                                    child: kIsWeb
                                        ? Image.network(
                                            iconUrl,
                                            fit: BoxFit.cover,
                                          )
                                        : CachedNetworkImage(
                                            imageUrl: iconUrl,
                                            fit: BoxFit.cover,
                                          ),
                                  ),
                                )
                              else ...[
                                Positioned(
                                  top: -50,
                                  right: -30,
                                  child: Container(
                                    width: 210,
                                    height: 210,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: RadialGradient(
                                        colors: [
                                          champagneGold.withValues(alpha: 0.22),
                                          Colors.transparent,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  bottom: -70,
                                  left: -30,
                                  child: Container(
                                    width: 220,
                                    height: 220,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: RadialGradient(
                                        colors: [
                                          Colors.white.withValues(alpha: 0.12),
                                          Colors.transparent,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Center(
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      top: topPad * 0.5,
                                      bottom: 44,
                                    ),
                                    child: Container(
                                      width: 78,
                                      height: 78,
                                      decoration: BoxDecoration(
                                        color: Colors.white
                                            .withValues(alpha: 0.14),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: champagneGold.withValues(
                                              alpha: 0.65),
                                          width: 1.8,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.groups_rounded,
                                        size: 40,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              IgnorePointer(
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.black.withValues(
                                            alpha: hasCustomIcon ? 0.35 : 0.10),
                                        Colors.transparent,
                                        Colors.black.withValues(
                                            alpha: hasCustomIcon ? 0.78 : 0.45),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 20,
                                left: 20,
                                right: _isCurrentUserAdmin ? 78 : 20,
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 820),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: champagneGold.withValues(
                                                  alpha: 0.2),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: champagneGold.withValues(
                                                    alpha: 0.5),
                                              ),
                                            ),
                                            child: Text(
                                              "${groupType.toUpperCase()} GROUP",
                                              style: AppFonts.text(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 1.0,
                                                color: champagneGold,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            widget.groupName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppFonts.display(
                                              fontSize: 25,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                              letterSpacing: -0.3,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            description.isNotEmpty
                                                ? "$memberLabel • $description"
                                                : "$memberLabel • ASCON Alumni",
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppFonts.text(
                                              color: Colors.white
                                                  .withValues(alpha: 0.82),
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (_isCurrentUserAdmin)
                                Positioned(
                                  bottom: 20,
                                  right: 20,
                                  child: Tooltip(
                                    message: "Change Group Photo",
                                    child: Material(
                                      color: Colors.white,
                                      shape: const CircleBorder(),
                                      elevation: 3,
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: _handleGroupIconOptions,
                                        child: SizedBox(
                                          width: 44,
                                          height: 44,
                                          child: Icon(
                                            Icons.camera_alt_rounded,
                                            color: primaryColor,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // 2. CENTERED RESPONSIVE BODY
                    SliverToBoxAdapter(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Quick Actions Row
                                Row(
                                  children: [
                                    _buildActionBtn(
                                      icon: Icons.call_rounded,
                                      label: "Call",
                                      subtitle: "Voice room",
                                      onTap: _initiateGroupCall,
                                      color: const Color(0xFF10B981),
                                      cardColor: cardColor,
                                      borderColor: borderColor,
                                      textColor: textColor,
                                      subTextColor: subTextColor,
                                      isDark: isDark,
                                    ),
                                    const SizedBox(width: 10),
                                    _buildActionBtn(
                                      icon: Icons.campaign_rounded,
                                      label: "Notices",
                                      subtitle: "Announcements",
                                      onTap: _openNoticeBoard,
                                      color: const Color(0xFFF59E0B),
                                      cardColor: cardColor,
                                      borderColor: borderColor,
                                      textColor: textColor,
                                      subTextColor: subTextColor,
                                      isDark: isDark,
                                    ),
                                    const SizedBox(width: 10),
                                    _buildActionBtn(
                                      icon: Icons.description_rounded,
                                      label: "Docs",
                                      subtitle: "Shared files",
                                      onTap: _openDocsSheet,
                                      color: const Color(0xFF3B82F6),
                                      cardColor: cardColor,
                                      borderColor: borderColor,
                                      textColor: textColor,
                                      subTextColor: subTextColor,
                                      isDark: isDark,
                                    ),
                                  ],
                                ),

                                // Admin Claim Banner (only if no admins)
                                if (_groupData != null && _admins.isEmpty) ...[
                                  const SizedBox(height: 16),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF59E0B)
                                          .withValues(alpha: 0.10),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: const Color(0xFFF59E0B)
                                            .withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.shield_outlined,
                                          color: Color(0xFFD97706),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            "This group has no admin yet.",
                                            style: AppFonts.text(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
                                              color: textColor,
                                            ),
                                          ),
                                        ),
                                        ElevatedButton(
                                          onPressed: _myUserId == null
                                              ? null
                                              : () => _toggleAdmin(
                                                    _myUserId!,
                                                    "Yourself",
                                                  ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFFD97706),
                                            foregroundColor: Colors.white,
                                            elevation: 0,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                          ),
                                          child: const Text("Claim Admin"),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],

                                const SizedBox(height: 18),

                                // Member Search Bar
                                TextField(
                                  controller: _searchController,
                                  onChanged: _filterMembers,
                                  style: AppFonts.bodyCopy(color: textColor),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    hintText: "Search members by name or role...",
                                    hintStyle:
                                        AppFonts.bodyCopy(color: subTextColor),
                                    prefixIcon: Icon(
                                      Icons.search_rounded,
                                      color: accentColor,
                                      size: 20,
                                    ),
                                    prefixIconConstraints: const BoxConstraints(
                                      minWidth: 42,
                                      minHeight: 40,
                                    ),
                                    filled: true,
                                    fillColor: cardColor,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide:
                                          BorderSide(color: borderColor),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide:
                                          BorderSide(color: borderColor),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: BorderSide(
                                        color: accentColor,
                                        width: 1.4,
                                      ),
                                    ),
                                  ),
                                ),

                                const SizedBox(height: 18),

                                // Participants Header
                                Row(
                                  children: [
                                    Text(
                                      "Participants",
                                      style: AppFonts.display(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: textColor,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF10B981)
                                            .withValues(
                                                alpha: isDark ? 0.18 : 0.12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        "${_filteredMembers.length}",
                                        style: AppFonts.text(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: accentColor,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    if (_isCurrentUserAdmin &&
                                        _allMembers.length > 1)
                                      Text(
                                        "Long-press to manage",
                                        style: AppFonts.meta(
                                          color: subTextColor,
                                        ),
                                      ),
                                  ],
                                ),

                                const SizedBox(height: 10),

                                // Participants Surface Card
                                if (_filteredMembers.isEmpty)
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 28,
                                      horizontal: 16,
                                    ),
                                    decoration: BoxDecoration(
                                      color: cardColor,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(color: borderColor),
                                    ),
                                    child: Center(
                                      child: Text(
                                        "No matching members found.",
                                        style: AppFonts.bodyCopy(
                                          color: subTextColor,
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  Material(
                                    color: cardColor,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      side: BorderSide(color: borderColor),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: ListView.separated(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 4),
                                      itemCount: _filteredMembers.length,
                                      separatorBuilder: (_, __) => Divider(
                                        height: 1,
                                        indent: 72,
                                        endIndent: 16,
                                        color: borderColor,
                                      ),
                                      itemBuilder: (context, index) {
                                        final rawM = _filteredMembers[index];
                                        final m = rawM is Map
                                            ? Map<String, dynamic>.from(rawM)
                                            : <String, dynamic>{};
                                        final String memberId =
                                            (m['_id'] ?? '').toString();
                                        final String memberName =
                                            m['fullName']?.toString() ??
                                                'Member';
                                        final String jobTitle =
                                            (m['jobTitle'] ?? '')
                                                .toString()
                                                .trim();
                                        final bool isAdmin =
                                            m['isAdmin'] == true;
                                        final bool isMe = memberId.isNotEmpty &&
                                            memberId == _myUserId;

                                        return InkWell(
                                          onTap: memberId.isEmpty
                                              ? null
                                              : () => _viewProfile(memberId),
                                          onLongPress: (_isCurrentUserAdmin &&
                                                  !isMe &&
                                                  memberId.isNotEmpty)
                                              ? () {
                                                  showModalBottomSheet(
                                                    context: context,
                                                    backgroundColor: cardColor,
                                                    clipBehavior:
                                                        Clip.antiAlias,
                                                    shape:
                                                        const RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.vertical(
                                                        top:
                                                            Radius.circular(20),
                                                      ),
                                                    ),
                                                    builder: (c) => SafeArea(
                                                      child: Wrap(
                                                        children: [
                                                          ListTile(
                                                            leading: const Icon(
                                                                Icons.shield),
                                                            title: Text(isAdmin
                                                                ? "Dismiss as Admin"
                                                                : "Make Group Admin"),
                                                            onTap: () {
                                                              Navigator.pop(c);
                                                              _toggleAdmin(
                                                                memberId,
                                                                memberName,
                                                              );
                                                            },
                                                          ),
                                                          ListTile(
                                                            leading: const Icon(
                                                              Icons
                                                                  .person_remove,
                                                              color: Colors.red,
                                                            ),
                                                            title: const Text(
                                                              "Remove from Group",
                                                              style: TextStyle(
                                                                color:
                                                                    Colors.red,
                                                              ),
                                                            ),
                                                            onTap: () {
                                                              Navigator.pop(c);
                                                              _removeMember(
                                                                  memberId);
                                                            },
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  );
                                                }
                                              : null,
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 11,
                                            ),
                                            child: Row(
                                              children: [
                                                Container(
                                                  padding:
                                                      const EdgeInsets.all(2),
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    gradient: isAdmin
                                                        ? const LinearGradient(
                                                            colors: [
                                                              Color(0xFF14532D),
                                                              Color(0xFF10B981),
                                                            ],
                                                          )
                                                        : null,
                                                    border: isAdmin
                                                        ? null
                                                        : Border.all(
                                                            color: borderColor,
                                                          ),
                                                  ),
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.all(
                                                            1.5),
                                                    decoration: BoxDecoration(
                                                      color: cardColor,
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: RobustAvatar(
                                                      imageUrl:
                                                          m['profilePicture']
                                                              ?.toString(),
                                                      name: memberName,
                                                      radius: 21,
                                                      isDark: isDark,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Flexible(
                                                            child: Text(
                                                              isMe
                                                                  ? "You"
                                                                  : memberName,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: AppFonts
                                                                  .display(
                                                                fontSize: 14.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color:
                                                                    textColor,
                                                              ),
                                                            ),
                                                          ),
                                                          if (isMe) ...[
                                                            const SizedBox(
                                                                width: 6),
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                horizontal: 6,
                                                                vertical: 1.5,
                                                              ),
                                                              decoration:
                                                                  BoxDecoration(
                                                                color:
                                                                    subtleFill,
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            6),
                                                              ),
                                                              child: Text(
                                                                "ME",
                                                                style: AppFonts
                                                                    .text(
                                                                  fontSize: 9,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w800,
                                                                  color:
                                                                      subTextColor,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        jobTitle.isNotEmpty
                                                            ? jobTitle
                                                            : "ASCON Alumni Member",
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: AppFonts.text(
                                                          fontSize: 12,
                                                          color: subTextColor,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (isAdmin)
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 9,
                                                      vertical: 4,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                              0xFF10B981)
                                                          .withValues(
                                                              alpha: isDark
                                                                  ? 0.18
                                                                  : 0.10),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              20),
                                                      border: Border.all(
                                                        color: const Color(
                                                                0xFF10B981)
                                                            .withValues(
                                                                alpha: 0.35),
                                                      ),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          Icons.shield_rounded,
                                                          size: 11,
                                                          color: accentColor,
                                                        ),
                                                        const SizedBox(
                                                            width: 4),
                                                        Text(
                                                          "Admin",
                                                          style: AppFonts.text(
                                                            fontSize: 10.5,
                                                            color: accentColor,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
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

                // Floating Back Button
                Positioned(
                  top: topPad + 10,
                  left: 16,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.28),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        if (Navigator.canPop(context)) {
                          Navigator.pop(context);
                        } else {
                          context.go('/chat');
                        }
                      },
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                          size: 21,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildActionBtn({
    required IconData icon,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
    required Color color,
    required Color cardColor,
    required Color borderColor,
    required Color textColor,
    required Color subTextColor,
    required bool isDark,
  }) {
    return Expanded(
      child: Material(
        color: cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.18 : 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.display(
                    color: textColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.text(
                    color: subTextColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}