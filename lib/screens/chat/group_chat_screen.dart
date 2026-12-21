import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme/app_colors.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/group_chat_controller.dart';
import '../../core/constants/api_constants.dart';
import '../../models/chat_sticker.dart';
import '../../models/chat_theme.dart';
import '../../models/group_chat_model.dart';
import '../../utils/keyboard_sticker_utils.dart';
import '../../widgets/group_inline_video.dart';

class GroupChatScreen extends StatefulWidget {
  final GroupChatModel group;

  const GroupChatScreen({super.key, required this.group});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();
  final AuthController _authController = Get.find<AuthController>();
  late final GroupChatController _controller;
  bool _isStarting = true;
  late String _groupTitle;
  String? _groupPhotoUrl;

  @override
  void initState() {
    super.initState();
    _groupTitle = widget.group.title;
    _groupPhotoUrl = widget.group.photoUrl;
    _controller = Get.put(GroupChatController());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controller.startPolling(
        widget.group.id,
        initialThemeId: widget.group.chatThemeId,
      );
      setState(() => _isStarting = false);
    });
  }

  Uri? _groupPhotoUri(String? photoUrl) {
    final resolved = _authController.getFullImageUrl(photoUrl);
    if (resolved == null || resolved.isEmpty) return null;
    return Uri.tryParse(resolved);
  }

  Future<void> _showGroupInfo() async {
    final canEdit =
        widget.group.ownerId == _controller.currentUserId ||
        const {'owner', 'admin'}.contains(widget.group.role.toLowerCase());
    final titleController = TextEditingController(text: _groupTitle);
    var saving = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final photoUri = _groupPhotoUri(_groupPhotoUrl);
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Row(
              children: [
                const Expanded(child: Text('Group information')),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 48,
                        backgroundColor: AppColors.primary.withValues(
                          alpha: 0.12,
                        ),
                        backgroundImage: photoUri == null
                            ? null
                            : NetworkImage(photoUri.toString()),
                        child: photoUri == null
                            ? Text(
                                _groupTitle.trim().isEmpty
                                    ? '?'
                                    : _groupTitle.trim()[0].toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                      ),
                      if (canEdit)
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Material(
                            color: AppColors.primary,
                            shape: const CircleBorder(),
                            child: IconButton(
                              tooltip: 'Change group photo',
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final image = await _picker.pickImage(
                                        source: ImageSource.gallery,
                                        imageQuality: 85,
                                      );
                                      if (image == null || !mounted) return;
                                      setDialogState(() => saving = true);
                                      final uploaded = await _controller
                                          .updateGroupPhoto(
                                            groupId: widget.group.id,
                                            imageFile: image,
                                          );
                                      if (uploaded != null && mounted) {
                                        setState(
                                          () => _groupPhotoUrl = uploaded,
                                        );
                                        setDialogState(() {});
                                      }
                                      if (mounted)
                                        setDialogState(() => saving = false);
                                    },
                              icon: const Icon(
                                Icons.camera_alt_outlined,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: titleController,
                    enabled: canEdit && !saving,
                    maxLength: 128,
                    textAlign: TextAlign.center,
                    decoration: InputDecoration(
                      labelText: 'Group name',
                      suffixIcon: canEdit
                          ? const Icon(Icons.edit_outlined)
                          : null,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  if (!canEdit)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Only group admins can edit this information.',
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              if (canEdit)
                FilledButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          final title = titleController.text.trim();
                          if (title.isEmpty) return;
                          setDialogState(() => saving = true);
                          final updated = await _controller.updateGroupInfo(
                            groupId: widget.group.id,
                            title: title,
                            description: widget.group.description ?? '',
                          );
                          if (!mounted) return;
                          setDialogState(() => saving = false);
                          if (updated) {
                            setState(() => _groupTitle = title);
                            Navigator.of(dialogContext).pop();
                          }
                        },
                  icon: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: const Text('Save changes'),
                ),
            ],
          );
        },
      ),
    );
    titleController.dispose();
  }

  @override
  void dispose() {
    _controller.stopPolling();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _textController.text;
    if (text.trim().isEmpty || _controller.isSending.value) return;
    final sent = await _controller.sendMessage(
      groupId: widget.group.id,
      content: text,
    );
    if (!mounted) return;
    if (sent && _textController.text == text) {
      _textController.clear();
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _pickAndSendGif() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['gif'],
        withData: true,
      );
      if (result == null || !mounted) return;

      final file = result.files.single;
      if (file.size > 10 * 1024 * 1024) {
        Get.snackbar(
          'GIF too large',
          'Choose a GIF that is 10 MB or smaller.',
          snackPosition: SnackPosition.BOTTOM,
        );
        return;
      }
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw StateError('The selected GIF could not be read.');
      }

      final sent = await _controller.sendGifMessage(
        groupId: widget.group.id,
        gifFile: XFile.fromData(bytes, name: file.name, mimeType: 'image/gif'),
      );
      if (mounted && sent) _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      Get.snackbar(
        'Unable to send GIF',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _sendKeyboardSticker(KeyboardInsertedContent content) async {
    final bytes = content.data;
    if (bytes == null || bytes.isEmpty) {
      _showMediaError(
        'Unable to read keyboard sticker',
        'The keyboard did not provide image data.',
      );
      return;
    }
    final mimeType = keyboardStickerMimeType(content.mimeType, bytes);
    final extension = mimeType == null
        ? null
        : keyboardStickerExtensionForMimeType(mimeType);
    if (mimeType == null || extension == null) {
      _showMediaError(
        'Unsupported keyboard sticker',
        'This sticker or GIF format is not supported.',
      );
      return;
    }
    final maxBytes = keyboardStickerMaxBytesForMimeType(mimeType);
    if (bytes.length > maxBytes) {
      _showMediaError(
        'Keyboard sticker too large',
        mimeType == 'image/gif'
            ? 'GIF files must be 10 MB or smaller.'
            : 'Sticker images must be 5 MB or smaller.',
      );
      return;
    }

    final file = XFile.fromData(
      bytes,
      name: 'keyboard_sticker.$extension',
      mimeType: mimeType,
    );
    final sent = mimeType == 'image/gif'
        ? await _controller.sendGifMessage(
            groupId: widget.group.id,
            gifFile: file,
          )
        : await _controller.sendStickerImageMessage(
            groupId: widget.group.id,
            stickerFile: file,
          );
    if (mounted && sent) _scrollToBottom();
  }

  void _showMediaPicker() {
    Get.bottomSheet(
      SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take a photo'),
                onTap: () {
                  Get.back();
                  _pickAndSendImage(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose photo'),
                onTap: () {
                  Get.back();
                  _pickAndSendImage(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.videocam_outlined),
                title: const Text('Record video'),
                onTap: () {
                  Get.back();
                  _pickAndSendVideo(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.video_library_outlined),
                title: const Text('Choose video'),
                onTap: () {
                  Get.back();
                  _pickAndSendVideo(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.attach_file_rounded),
                title: const Text('Choose document'),
                onTap: () {
                  Get.back();
                  _pickAndSendDocument();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 75,
        maxWidth: 2048,
      );
      if (file == null || !mounted) return;
      await _sendMedia(file, 'image');
    } catch (error) {
      if (!mounted) return;
      _showMediaError('Unable to choose image', error);
    }
  }

  Future<void> _pickAndSendVideo(ImageSource source) async {
    try {
      final file = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(minutes: 2),
      );
      if (file == null || !mounted) return;
      await _sendMedia(file, 'video');
    } catch (error) {
      if (!mounted) return;
      _showMediaError('Unable to choose video', error);
    }
  }

  Future<void> _pickAndSendDocument() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'pdf',
          'txt',
          'csv',
          'doc',
          'docx',
          'xls',
          'xlsx',
          'ppt',
          'pptx',
        ],
        withData: true,
      );
      if (result == null || !mounted) return;
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw StateError('The selected document could not be read.');
      }
      await _sendMedia(XFile.fromData(bytes, name: file.name), 'file');
    } catch (error) {
      if (!mounted) return;
      _showMediaError('Unable to choose document', error);
    }
  }

  Future<void> _sendMedia(XFile file, String messageType) async {
    final sent = await _controller.sendMediaMessage(
      groupId: widget.group.id,
      mediaFile: file,
      messageType: messageType,
    );
    if (mounted && sent) _scrollToBottom();
  }

  void _showMediaError(String title, Object error) {
    Get.snackbar(
      title,
      error.toString().replaceFirst('Bad state: ', ''),
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  Future<void> _openMedia(String? url) async {
    if (url == null || url.isEmpty) return;
    try {
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        Get.snackbar(
          'Unable to open attachment',
          'No app is available to open this file.',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    } catch (error) {
      if (mounted) _showMediaError('Unable to open attachment', error);
    }
  }

  Future<void> _sendSticker(ChatSticker sticker) async {
    Get.back();
    final sent = await _controller.sendMessage(
      groupId: widget.group.id,
      content: sticker.id,
      messageType: 'sticker',
    );
    if (mounted && sent) _scrollToBottom();
  }

  void _showStickerPicker() {
    Get.bottomSheet(
      SafeArea(
        child: Container(
          height: 360,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Vamper stickers',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: GridView.builder(
                  itemCount: vamperChatStickers.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemBuilder: (context, index) {
                    final sticker = vamperChatStickers[index];
                    return InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _sendSticker(sticker),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            sticker.emoji,
                            style: const TextStyle(fontSize: 32),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            sticker.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      isScrollControlled: true,
    );
  }

  void _showThemePicker() {
    Get.bottomSheet(
      SafeArea(
        child: Container(
          height: MediaQuery.of(context).size.height * 0.68,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Group theme',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'The selected theme is shared with everyone in this group.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Obx(() {
                  final selectedThemeId = _controller.activeThemeId.value;
                  return ListView.separated(
                    itemCount: chatThemeOptions.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final theme = chatThemeOptions[index];
                      final selected = selectedThemeId == theme.id;
                      return ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                          side: BorderSide(
                            color: selected
                                ? theme.accentColor
                                : Colors.grey.shade200,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        leading: Container(
                          width: 48,
                          height: 38,
                          decoration: BoxDecoration(
                            color: theme.backgroundColor,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              width: 25,
                              height: 18,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                color: theme.sentBubbleColor,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                        title: Text(theme.label.tr),
                        trailing: selected
                            ? Icon(Icons.check_circle, color: theme.accentColor)
                            : null,
                        onTap: () async {
                          Get.back();
                          await _controller.updateGroupTheme(
                            widget.group.id,
                            theme.id,
                          );
                        },
                      );
                    },
                  );
                }),
              ),
            ],
          ),
        ),
      ),
      isScrollControlled: true,
    );
  }

  Future<void> _showMembers() async {
    await _controller.fetchMembers(widget.group.id);
    if (!mounted) return;
    Get.bottomSheet(
      SafeArea(
        child: Container(
          constraints: const BoxConstraints(maxHeight: 520),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.only(top: 12),
          child: Obx(() {
            if (_controller.members.isEmpty) {
              return const Center(child: Text('No members found'));
            }
            final currentUserCanManage = _currentUserCanManageMembers(
              _controller.members,
            );
            return ListView.builder(
              itemCount: _controller.members.length,
              itemBuilder: (_, index) {
                final member = _controller.members[index];
                final name = member['full_name']?.toString() ?? 'Member';
                final canManageMember =
                    currentUserCanManage && _canManageMember(member);
                final muteStatus = _memberMuteStatus(member);
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                    child: Text(
                      name.isEmpty ? '?' : name[0].toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(name),
                  subtitle: Text(
                    muteStatus == null
                        ? (member['role']?.toString() ?? 'member')
                        : '${member['role'] ?? 'member'} · $muteStatus',
                  ),
                  trailing: canManageMember
                      ? const Icon(Icons.more_horiz_rounded)
                      : null,
                  onTap: canManageMember
                      ? () => _showMemberActions(member)
                      : null,
                );
              },
            );
          }),
        ),
      ),
    );
  }

  bool _currentUserCanManageMembers(List<Map<String, dynamic>> members) {
    if (_controller.currentUserId == widget.group.ownerId) return true;
    for (final member in members) {
      final memberId = int.tryParse(member['user_id']?.toString() ?? '');
      final canManage =
          member['can_manage_members'] == true ||
          member['can_manage_members']?.toString() == '1';
      if (memberId == _controller.currentUserId) return canManage;
    }
    return false;
  }

  bool _canManageMember(Map<String, dynamic> member) {
    final targetId = int.tryParse(member['user_id']?.toString() ?? '');
    if (targetId == null ||
        targetId == _controller.currentUserId ||
        member['role'] == 'owner') {
      return false;
    }
    final isOwner = _controller.currentUserId == widget.group.ownerId;
    return member['role'] != 'admin' || isOwner;
  }

  String? _memberMuteStatus(Map<String, dynamic> member) {
    final rawMutedUntil = member['muted_until']?.toString();
    if (rawMutedUntil == null || rawMutedUntil.isEmpty) return null;
    if (rawMutedUntil.startsWith('9999')) return 'Muted permanently';
    final utcValue = rawMutedUntil.replaceFirst(' ', 'T');
    final mutedUntil = DateTime.tryParse('${utcValue}Z');
    if (mutedUntil == null || !mutedUntil.isAfter(DateTime.now().toUtc())) {
      return null;
    }
    return 'Muted until ${DateFormat('MMM d, HH:mm').format(mutedUntil.toLocal())}';
  }

  Future<void> _showMemberActions(Map<String, dynamic> member) async {
    if (!_currentUserCanManageMembers(_controller.members) ||
        !_canManageMember(member)) {
      return;
    }
    final targetId = int.tryParse(member['user_id']?.toString() ?? '');
    if (targetId == null) return;
    final isOwner = _controller.currentUserId == widget.group.ownerId;
    final isAdmin = member['role'] == 'admin';
    final muteStatus = _memberMuteStatus(member);
    final action = await Get.bottomSheet<String>(
      SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (muteStatus == null)
                ListTile(
                  leading: const Icon(Icons.volume_off_outlined),
                  title: const Text('Mute messages'),
                  onTap: () => Get.back(result: 'mute'),
                )
              else
                ListTile(
                  leading: const Icon(Icons.volume_up_outlined),
                  title: const Text('Unmute messages'),
                  subtitle: Text(muteStatus),
                  onTap: () => Get.back(result: 'unmute'),
                ),
              if (isOwner)
                ListTile(
                  leading: Icon(
                    isAdmin
                        ? Icons.admin_panel_settings
                        : Icons.shield_outlined,
                  ),
                  title: Text(isAdmin ? 'Remove admin role' : 'Make admin'),
                  onTap: () => Get.back(result: 'role'),
                ),
              ListTile(
                leading: const Icon(
                  Icons.person_remove_outlined,
                  color: Colors.red,
                ),
                title: const Text(
                  'Kick from group',
                  style: TextStyle(color: Colors.red),
                ),
                onTap: () => Get.back(result: 'kick'),
              ),
            ],
          ),
        ),
      ),
    );

    switch (action) {
      case 'mute':
        await _showMuteDurationPicker(targetId);
      case 'unmute':
        await _controller.unmuteMember(widget.group.id, targetId);
      case 'role':
        await _controller.setRole(
          widget.group.id,
          targetId,
          isAdmin ? 'member' : 'admin',
        );
      case 'kick':
        await _confirmKickMember(
          targetId,
          member['full_name']?.toString() ?? 'this member',
        );
    }
  }

  Future<void> _showMuteDurationPicker(int targetId) async {
    final durationSeconds = await Get.bottomSheet<int>(
      SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.schedule),
                title: const Text('Mute for 1 hour'),
                onTap: () => Get.back(result: 3600),
              ),
              ListTile(
                leading: const Icon(Icons.today_outlined),
                title: const Text('Mute for 24 hours'),
                onTap: () => Get.back(result: 86400),
              ),
              ListTile(
                leading: const Icon(Icons.date_range_outlined),
                title: const Text('Mute for 7 days'),
                onTap: () => Get.back(result: 604800),
              ),
              ListTile(
                leading: const Icon(Icons.block_outlined, color: Colors.red),
                title: const Text('Mute permanently'),
                onTap: () => Get.back(result: 0),
              ),
            ],
          ),
        ),
      ),
    );
    if (durationSeconds == null) return;
    await _controller.muteMember(widget.group.id, targetId, durationSeconds);
  }

  Future<void> _confirmKickMember(int targetId, String name) async {
    final confirmed = await Get.defaultDialog<bool>(
      title: 'Kick member?',
      middleText: '$name will be removed from this group.',
      confirm: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.red,
          foregroundColor: Colors.white,
        ),
        onPressed: () => Get.back(result: true),
        child: const Text('Kick'),
      ),
      cancel: TextButton(
        onPressed: () => Get.back(result: false),
        child: const Text('Cancel'),
      ),
    );
    if (confirmed != true) return;
    await _controller.kickMember(widget.group.id, targetId);
  }

  Future<void> _showGroupActions() async {
    final canAddMembers =
        _controller.currentUserId == widget.group.ownerId ||
        const {'owner', 'admin'}
            .contains(widget.group.role.toLowerCase());
    final action = await Get.bottomSheet<String>(
      SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.link_rounded),
                title: const Text('Invite link'),
                onTap: () => Get.back(result: 'invite'),
              ),
              if (canAddMembers)
                ListTile(
                  leading: const Icon(Icons.person_add_alt_1_rounded),
                  title: const Text('Add member'),
                  onTap: () => Get.back(result: 'add'),
                ),
              if (canAddMembers)
                ListTile(
                  leading: const Icon(Icons.how_to_reg_outlined),
                  title: const Text('Join requests'),
                  onTap: () => Get.back(result: 'join_requests'),
                ),
              ListTile(
                leading: const Icon(Icons.logout_rounded),
                title: const Text('Leave group'),
                onTap: () => Get.back(result: 'leave'),
              ),
            ],
          ),
        ),
      ),
    );

    if (action == 'leave') {
      var preventReinvite = false;
      final shouldLeave = await Get.dialog<bool>(
        StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Leave group?'),
            content: CheckboxListTile(
              value: preventReinvite,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text('Do not let admins invite me back'),
              onChanged: (value) {
                setDialogState(() => preventReinvite = value ?? false);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Get.back(result: false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Get.back(result: true),
                child: const Text('Leave'),
              ),
            ],
          ),
        ),
      );
      if (shouldLeave != true) return;
      final left = await _controller.leaveGroup(
        widget.group.id,
        preventReinvite: preventReinvite,
      );
      if (left && mounted) Get.back();
    } else if (action == 'invite') {
      await _showInviteLink();
    } else if (action == 'add') {
      await _addMemberDialog();
    } else if (action == 'join_requests') {
      await _showJoinRequests();
    }
  }

  Future<void> _showJoinRequests() async {
    await _controller.fetchJoinRequests(widget.group.id);
    if (!mounted) return;
    await Get.dialog<void>(
      AlertDialog(
        title: const Text('Join requests'),
        content: SizedBox(
          width: 380,
          height: 420,
          child: Obx(() {
            if (_controller.joinRequests.isEmpty) {
              return const Center(child: Text('No pending requests'));
            }
            return ListView.builder(
              itemCount: _controller.joinRequests.length,
              itemBuilder: (_, index) {
                final request = _controller.joinRequests[index];
                final name =
                    request['full_name']?.toString() ?? 'Requested user';
                final targetId = int.tryParse(
                  request['user_id']?.toString() ?? '',
                );
                if (targetId == null) return const SizedBox.shrink();
                return ListTile(
                  title: Text(name),
                  subtitle: Text(
                    request['public_user_id']?.toString().isNotEmpty == true
                        ? 'ID ${request['public_user_id']}'
                        : 'User ID $targetId',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Decline',
                        icon: const Icon(Icons.close, color: Colors.red),
                        onPressed: () => _controller.reviewJoinRequest(
                          groupId: widget.group.id,
                          targetUserId: targetId,
                          decision: 'reject',
                        ),
                      ),
                      IconButton(
                        tooltip: 'Approve',
                        icon: const Icon(Icons.check, color: Colors.green),
                        onPressed: () => _controller.reviewJoinRequest(
                          groupId: widget.group.id,
                          targetUserId: targetId,
                          decision: 'approve',
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          }),
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _showInviteLink() async {
    try {
      final details = await _controller.getGroup(widget.group.id);
      final token = details?['invite_link_token']?.toString();
      if (token == null || token.isEmpty) {
        throw StateError('This group does not have an invite code.');
      }

      if (!mounted) return;
      await Get.dialog<void>(
        AlertDialog(
          title: const Text('Invite link'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Copy this invite code. They can paste it in Join with invite.',
              ),
              const SizedBox(height: 12),
              SelectableText(token),
            ],
          ),
          actions: [
            TextButton(onPressed: Get.back, child: const Text('Close')),
            FilledButton.icon(
              onPressed: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: token));
                  Get.back();
                  Get.snackbar(
                    'Copied',
                    'Invite code copied to clipboard.',
                    snackPosition: SnackPosition.BOTTOM,
                  );
                } catch (error) {
                  Get.snackbar(
                    'Unable to copy invite code',
                    error.toString(),
                    snackPosition: SnackPosition.BOTTOM,
                  );
                }
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy invite code'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      Get.snackbar(
        'Unable to get invite code',
        error.toString().replaceFirst('Bad state: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _addMemberDialog() async {
    final searchController = TextEditingController();
    var searching = false;
    var results = <Map<String, dynamic>>[];
    await Get.dialog<void>(
      StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> search() async {
            final query = searchController.text.trim();
            if (query.isEmpty) return;
            setDialogState(() => searching = true);
            try {
              final response = await _authController.apiService.get(
                ApiConstants.searchGlobal,
                params: {
                  'q': query,
                  'type': 'users',
                  'user_id': _controller.currentUserId,
                },
              );
              final data = response.data['data'];
              final users = data is Map
                  ? (data['users'] as List? ?? const [])
                  : const [];
              setDialogState(() {
                results = users
                    .whereType<Map>()
                    .map((item) => Map<String, dynamic>.from(item))
                    .toList();
              });
            } catch (error) {
              Get.snackbar(
                'Search failed',
                error.toString(),
                snackPosition: SnackPosition.BOTTOM,
              );
            } finally {
              setDialogState(() => searching = false);
            }
          }

          return AlertDialog(
            title: const Text('Add member'),
            content: SizedBox(
              width: 360,
              height: 360,
              child: Column(
                children: [
                  TextField(
                    controller: searchController,
                    decoration: InputDecoration(
                      labelText: 'Name or 7-digit ID',
                      suffixIcon: IconButton(
                        tooltip: 'Search',
                        onPressed: search,
                        icon: const Icon(Icons.search),
                      ),
                    ),
                    onSubmitted: (_) => search(),
                  ),
                  const SizedBox(height: 8),
                  if (searching)
                    const Expanded(
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (results.isEmpty)
                    const Expanded(
                      child: Center(child: Text('Search for a user')),
                    )
                  else
                    Expanded(
                      child: ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (_, index) {
                          final user = results[index];
                          final name =
                              user['full_name']?.toString() ?? 'User';
                          final publicId =
                              user['public_user_id']?.toString();
                          return ListTile(
                            title: Text(name),
                            subtitle: Text(publicId == null
                                ? 'ID ${user['id']}'
                                : 'ID $publicId'),
                            trailing: const Icon(Icons.person_add_alt_1),
                            onTap: () async {
                              final targetId =
                                  int.tryParse(user['id']?.toString() ?? '');
                              if (targetId == null) return;
                              final added = await _controller.addMember(
                                widget.group.id,
                                targetId,
                              );
                              if (added) {
                                Get.back();
                                await _controller.fetchGroups();
                                Get.snackbar(
                                  'Member added',
                                  name,
                                  snackPosition: SnackPosition.BOTTOM,
                                );
                              }
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: Get.back,
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      ),
    );
    searchController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final theme = chatThemeForId(_controller.activeThemeId.value);
      return Scaffold(
        backgroundColor: theme.backgroundColor,
        appBar: AppBar(
          backgroundColor: theme.headerColor,
          foregroundColor: theme.headerTextColor,
          elevation: 0,
          titleSpacing: 0,
          title: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _showGroupInfo,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: AppColors.primary,
                  backgroundImage: _groupPhotoUri(_groupPhotoUrl) == null
                      ? null
                      : NetworkImage(
                          _groupPhotoUri(_groupPhotoUrl)!.toString(),
                        ),
                  child: _groupPhotoUri(_groupPhotoUrl) == null
                      ? Text(
                          _groupTitle.trim().isEmpty
                              ? '?'
                              : _groupTitle.trim()[0].toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _groupTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Obx(
                        () => Text(
                          '${_controller.members.length} members',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.secondaryTextColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Group theme',
              onPressed: _showThemePicker,
              icon: Icon(Icons.palette_outlined, color: theme.accentColor),
            ),
            IconButton(
              tooltip: 'Members',
              onPressed: _showMembers,
              icon: Icon(Icons.people_alt_outlined, color: theme.accentColor),
            ),
            IconButton(
              tooltip: 'Group options',
              onPressed: _showGroupActions,
              icon: Icon(Icons.more_vert, color: theme.headerTextColor),
            ),
          ],
        ),
        body: Container(
          color: theme.backgroundColor,
          child: Column(
            children: [
              Expanded(
                child: Obx(() {
                  if (_isStarting ||
                      (_controller.isLoading.value &&
                          _controller.messages.isEmpty)) {
                    return Center(
                      child: CircularProgressIndicator(
                        color: theme.accentColor,
                      ),
                    );
                  }
                  if (_controller.messages.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 84,
                              height: 84,
                              decoration: BoxDecoration(
                                color: theme.accentColor.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.forum_rounded,
                                size: 38,
                                color: theme.accentColor,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'Start the conversation',
                              style: TextStyle(
                                color: theme.textColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 18,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Send a message, GIF or sticker to the group.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: theme.secondaryTextColor,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(14, 16, 14, 20),
                    itemCount: _controller.messages.length,
                    itemBuilder: (_, index) {
                      final message = _controller.messages[index];
                      return _buildMessage(message, theme);
                    },
                  );
                }),
              ),
              _buildComposer(theme),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildComposer(ChatThemeOption theme) {
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: theme.composerColor,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: theme.accentColor.withValues(alpha: 0.12)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.07),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Attach photo, video or document',
              onPressed: _showMediaPicker,
              icon: Icon(Icons.add_circle_outline, color: theme.accentColor),
            ),
            IconButton(
              tooltip: 'Choose GIF',
              onPressed: _pickAndSendGif,
              icon: Icon(Icons.gif, color: theme.accentColor, size: 29),
            ),
            IconButton(
              tooltip: 'Choose sticker',
              onPressed: _showStickerPicker,
              icon: Icon(
                Icons.emoji_emotions_outlined,
                color: theme.accentColor,
              ),
            ),
            Expanded(
              child: TextField(
                controller: _textController,
                contentInsertionConfiguration: ContentInsertionConfiguration(
                  allowedMimeTypes: keyboardStickerImageMimeTypes,
                  onContentInserted: _sendKeyboardSticker,
                ),
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                style: TextStyle(color: theme.textColor),
                decoration: InputDecoration(
                  hintText: 'Message the group',
                  hintStyle: TextStyle(color: theme.secondaryTextColor),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            Obx(
              () => _controller.isSending.value
                  ? Padding(
                      padding: const EdgeInsets.all(10),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.accentColor,
                        ),
                      ),
                    )
                  : IconButton(
                      onPressed: _send,
                      icon: const Icon(Icons.send_rounded),
                      color: theme.accentColor,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessage(GroupMessageModel message, ChatThemeOption theme) {
    final isMine = message.senderId == _controller.currentUserId;
    final mediaUrl = _authController.getFullImageUrl(message.mediaUrl);
    final sticker = message.messageType == 'sticker';
    final isRecalledOrDeleted =
        message.isDeleted || message.messageType == 'recalled';
    final recalledTextColor = Color.lerp(
      theme.secondaryTextColor,
      Colors.grey.shade700,
      0.65,
    )!;
    final videoWidth = (MediaQuery.sizeOf(context).width * 0.72)
        .clamp(0.0, 360.0)
        .toDouble();

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => _showMessageActions(message),
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: sticker
              ? const EdgeInsets.all(6)
              : const EdgeInsets.fromLTRB(13, 9, 13, 7),
          decoration: sticker
              ? null
              : BoxDecoration(
                  color: message.isDeleted
                      ? Colors.grey.shade300
                      : isMine
                      ? theme.sentBubbleColor
                      : theme.receivedBubbleColor,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(isMine ? 18 : 5),
                    bottomRight: Radius.circular(isMine ? 5 : 18),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.045),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isMine && message.senderName != null && !sticker)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    message.senderName!,
                    style: TextStyle(
                      color: theme.accentColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (message.messageType == 'recalled')
                Text(
                  message.content ?? '[Message recalled]',
                  style: TextStyle(
                    color: recalledTextColor,
                    fontStyle: FontStyle.italic,
                  ),
                )
              else if (message.isDeleted)
                Text(
                  'Message deleted',
                  style: TextStyle(
                    color: recalledTextColor,
                    fontStyle: FontStyle.italic,
                  ),
                )
              else if (sticker && mediaUrl != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.network(
                    mediaUrl,
                    width: 190,
                    height: 190,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      width: 150,
                      height: 100,
                      child: Center(child: Icon(Icons.broken_image_outlined)),
                    ),
                  ),
                )
              else if (sticker)
                Text(
                  chatStickerEmoji(message.content),
                  style: const TextStyle(fontSize: 54),
                )
              else if (message.messageType == 'gif' && mediaUrl != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Image.network(
                    mediaUrl,
                    width: 230,
                    height: 180,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      width: 200,
                      height: 120,
                      child: Center(child: Icon(Icons.broken_image_outlined)),
                    ),
                  ),
                )
              else if (message.messageType == 'image' && mediaUrl != null)
                InkWell(
                  onTap: () => _openMedia(mediaUrl),
                  borderRadius: BorderRadius.circular(13),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Image.network(
                      mediaUrl,
                      width: 240,
                      height: 200,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        width: 220,
                        height: 120,
                        child: Center(child: Icon(Icons.broken_image_outlined)),
                      ),
                    ),
                  ),
                )
              else if (message.messageType == 'video' && mediaUrl != null)
                SizedBox(
                  width: videoWidth,
                  height: videoWidth * 9 / 16,
                  child: GroupInlineVideo(
                    key: ValueKey('group-video-${message.id}'),
                    url: mediaUrl,
                  ),
                )
              else if (message.messageType == 'file' && mediaUrl != null)
                _buildAttachmentTile(
                  icon: Icons.description_outlined,
                  title: message.mediaName ?? message.content ?? 'Document',
                  subtitle: _formatMediaSize(message.mediaSize),
                  color: theme.accentColor,
                  onTap: () => _openMedia(mediaUrl),
                )
              else
                Text(
                  message.content ?? message.messageType,
                  style: TextStyle(
                    color: isMine ? Colors.white : theme.textColor,
                    fontSize: 15,
                    height: 1.3,
                  ),
                ),
              if (!sticker)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (message.isEdited)
                        Text(
                          'edited · ',
                          style: TextStyle(
                            color: isMine
                                ? Colors.white70
                                : theme.secondaryTextColor,
                            fontSize: 10,
                          ),
                        ),
                      Text(
                        DateFormat('HH:mm').format(message.createdAt),
                        style: TextStyle(
                          color: isRecalledOrDeleted
                              ? recalledTextColor
                              : isMine
                              ? Colors.white70
                              : theme.secondaryTextColor,
                          fontSize: 10,
                        ),
                      ),
                      if (message.reactionCount > 0) ...[
                        const SizedBox(width: 7),
                        Icon(
                          Icons.favorite_rounded,
                          size: 12,
                          color: isMine ? Colors.white70 : theme.accentColor,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${message.reactionCount}',
                          style: TextStyle(
                            color: isMine
                                ? Colors.white70
                                : theme.secondaryTextColor,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAttachmentTile({
    required IconData icon,
    required String title,
    required String? subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 230,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: color.withValues(alpha: 0.75),
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.open_in_new_rounded, color: color, size: 18),
          ],
        ),
      ),
    );
  }

  String? _formatMediaSize(int? size) {
    if (size == null || size <= 0) return null;
    if (size < 1024 * 1024) return '${(size / 1024).ceil()} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  void _showMessageActions(GroupMessageModel message) {
    if (message.isDeleted || message.messageType == 'recalled') return;
    Get.bottomSheet(
      SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Text('❤️'),
                title: const Text('React'),
                onTap: () async {
                  Get.back();
                  await _controller.react(
                    groupId: widget.group.id,
                    messageId: message.id,
                    reaction: '❤️',
                  );
                  await _controller.fetchMessages(widget.group.id);
                },
              ),
              if (message.senderId == _controller.currentUserId &&
                  message.messageType != 'gift')
                ListTile(
                  leading: const Icon(Icons.undo_rounded),
                  title: const Text('Recall for everyone'),
                  onTap: () async {
                    Get.back();
                    await _controller.recallMessage(
                      groupId: widget.group.id,
                      messageId: message.id,
                    );
                  },
                ),
              ListTile(
                leading: const Icon(Icons.push_pin_outlined),
                title: const Text('Pin'),
                onTap: () async {
                  Get.back();
                  await _controller.pinMessage(
                    groupId: widget.group.id,
                    messageId: message.id,
                  );
                  await _controller.fetchMessages(widget.group.id);
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete'),
                onTap: () async {
                  Get.back();
                  await _controller.deleteMessage(
                    groupId: widget.group.id,
                    messageId: message.id,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
