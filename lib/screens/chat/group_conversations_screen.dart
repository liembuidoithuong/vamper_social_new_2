import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/group_chat_controller.dart';
import '../../models/chat_theme.dart';
import '../../models/group_chat_model.dart';
import 'group_chat_screen.dart';

class GroupConversationsScreen extends StatelessWidget {
  const GroupConversationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(GroupChatController());
    final authController = Get.find<AuthController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Group chats'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            onPressed: () => _showJoinGroup(context, controller),
            icon: const Icon(Icons.link),
            tooltip: 'Join with invite',
          ),
          IconButton(
            onPressed: controller.fetchGroups,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showCreateGroup(context, controller),
        backgroundColor: AppColors.primary,
        child: const Icon(Icons.group_add),
      ),
      body: Obx(() {
        if (controller.isLoading.value && controller.groups.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (controller.groups.isEmpty) {
          return RefreshIndicator(
            onRefresh: controller.fetchGroups,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: MediaQuery.of(context).size.height * 0.68,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(
                          gradient: AppColors.primaryGradient,
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.2),
                              blurRadius: 22,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.forum_rounded,
                          color: Colors.white,
                          size: 42,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Your group chats start here',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        'Create a group and bring your people together.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: controller.fetchGroups,
          child: ListView.separated(
            itemCount: controller.groups.length,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
            separatorBuilder: (_, __) => const SizedBox(height: 9),
            itemBuilder: (_, index) {
              final group = controller.groups[index];
              final theme = chatThemeForId(group.chatThemeId);
              return Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => Get.to(
                    () => GroupChatScreen(group: group),
                    transition: Transition.noTransition,
                  ),
                  onLongPress: () => _showGroupActions(group, controller),
                  child: Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.black12, width: 0.5),
                      ),
                      child: Row(
                        children: [
                          Builder(
                            builder: (_) {
                              final photoUrl =
                                  authController.getFullImageUrl(group.photoUrl);
                              return CircleAvatar(
                                radius: 27,
                                backgroundColor: AppColors.primary,
                                backgroundImage: photoUrl == null
                                    ? null
                                    : NetworkImage(photoUrl),
                                child: photoUrl == null
                                    ? Text(
                                        group.title.isEmpty
                                            ? '?'
                                            : group.title
                                                .trim()[0]
                                                .toUpperCase(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 19,
                                        ),
                                      )
                                    : null,
                              );
                            },
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  group.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  group.lastMessagePreview ??
                                      '${group.memberCount} members',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.grey.shade600,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (group.unreadCount > 0)
                            Container(
                              constraints: const BoxConstraints(minWidth: 24),
                              height: 24,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 7),
                              decoration: BoxDecoration(
                                color: theme.accentColor,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '${group.unreadCount}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            )
                          else
                            Icon(
                              Icons.chevron_right_rounded,
                              color: theme.accentColor,
                            ),
                        ],
                      ),
                    ),
                  ),
              );
            },
          ),
        );
      }),
    );
  }

  Future<void> _showCreateGroup(
    BuildContext context,
    GroupChatController controller,
  ) async {
    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    final created = await Get.defaultDialog<bool>(
      title: 'Create group',
      content: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: 'Group name'),
              autofocus: true,
            ),
            TextField(
              controller: descriptionController,
              decoration: const InputDecoration(labelText: 'Description'),
              maxLines: 2,
            ),
          ],
        ),
      ),
      confirm: ElevatedButton(
        onPressed: () => Get.back(result: true),
        child: const Text('Create'),
      ),
      cancel: TextButton(
        onPressed: () => Get.back(result: false),
        child: const Text('Cancel'),
      ),
    );
    if (created != true) {
      titleController.dispose();
      descriptionController.dispose();
      return;
    }
    final title = titleController.text.trim();
    final description = descriptionController.text.trim();
    titleController.dispose();
    descriptionController.dispose();
    if (title.isEmpty) {
      Get.snackbar(
        'Unable to create group',
        'Enter a group name.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    final group = await controller.createGroup(
      title: title,
      description: description,
    );
    if (group != null) {
      Get.to(
        () => GroupChatScreen(group: group),
        transition: Transition.noTransition,
      );
    }
  }

  Future<void> _showGroupActions(
    GroupChatModel group,
    GroupChatController controller,
  ) async {
    final isOwner = group.ownerId == controller.currentUserId;

    final action = await Get.bottomSheet<String>(
      SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: isOwner
                ? [
                    ListTile(
                      leading: const Icon(Icons.edit_outlined),
                      title: const Text('Edit group'),
                      onTap: () => Get.back(result: 'edit'),
                    ),
                    ListTile(
                      leading: const Icon(
                        Icons.delete_outline,
                        color: Colors.red,
                      ),
                      title: const Text(
                        'Delete group',
                        style: TextStyle(color: Colors.red),
                      ),
                      onTap: () => Get.back(result: 'delete'),
                    ),
                  ]
                : [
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

    if (action == 'edit') {
      await _editGroup(group, controller);
    } else if (action == 'delete') {
      await _confirmDeleteGroup(group, controller);
    } else if (action == 'leave') {
      await _confirmLeaveGroup(group, controller);
    }
  }

  Future<void> _confirmLeaveGroup(
    GroupChatModel group,
    GroupChatController controller,
  ) async {
    var preventReinvite = false;
    final confirmed = await Get.dialog<bool>(
      StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Leave group?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You will leave “${group.title}” and stop receiving its messages.',
              ),
              CheckboxListTile(
                value: preventReinvite,
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text('Do not let admins invite me back'),
                onChanged: (value) {
                  setDialogState(() => preventReinvite = value ?? false);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Get.back(result: true),
              child: const Text('Leave'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;

    final left = await controller.leaveGroup(
      group.id,
      preventReinvite: preventReinvite,
    );
    if (left) {
      Get.snackbar(
        'You left the group',
        group.title,
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _editGroup(
    GroupChatModel group,
    GroupChatController controller,
  ) async {
    final titleController = TextEditingController(text: group.title);
    final descriptionController = TextEditingController(
      text: group.description ?? '',
    );
    final confirmed = await Get.defaultDialog<bool>(
      title: 'Edit group',
      content: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              maxLength: 128,
              decoration: const InputDecoration(labelText: 'Group name'),
            ),
            TextField(
              controller: descriptionController,
              maxLength: 255,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
          ],
        ),
      ),
      confirm: ElevatedButton(
        onPressed: () => Get.back(result: true),
        child: const Text('Save'),
      ),
      cancel: TextButton(
        onPressed: () => Get.back(result: false),
        child: const Text('Cancel'),
      ),
    );
    final title = titleController.text.trim();
    final description = descriptionController.text.trim();
    titleController.dispose();
    descriptionController.dispose();

    if (confirmed != true) return;
    if (title.isEmpty) {
      Get.snackbar(
        'Unable to edit group',
        'Enter a group name.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    await controller.updateGroupInfo(
      groupId: group.id,
      title: title,
      description: description,
    );
  }

  Future<void> _confirmDeleteGroup(
    GroupChatModel group,
    GroupChatController controller,
  ) async {
    final confirmed = await Get.defaultDialog<bool>(
      title: 'Delete group?',
      middleText:
          '“${group.title}” will be removed from all members’ group lists.',
      confirm: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.red,
          foregroundColor: Colors.white,
        ),
        onPressed: () => Get.back(result: true),
        child: const Text('Delete'),
      ),
      cancel: TextButton(
        onPressed: () => Get.back(result: false),
        child: const Text('Cancel'),
      ),
    );
    if (confirmed != true) return;

    final deleted = await controller.deleteGroup(group.id);
    if (deleted) {
      Get.snackbar(
        'Group deleted',
        'The group is no longer available to its members.',
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _showJoinGroup(
    BuildContext context,
    GroupChatController controller,
  ) async {
    final tokenController = TextEditingController();
    final confirmed = await Get.defaultDialog<bool>(
      title: 'Join group',
      content: TextField(
        controller: tokenController,
        decoration: const InputDecoration(labelText: 'Invite token'),
      ),
      confirm: ElevatedButton(
        onPressed: () => Get.back(result: true),
        child: const Text('Join'),
      ),
      cancel: TextButton(
        onPressed: () => Get.back(result: false),
        child: const Text('Cancel'),
      ),
    );
    if (confirmed != true) return;
    final response = await controller.joinWithInvite(
      tokenController.text.trim(),
    );
    if (response != null) {
      await controller.fetchGroups();
      Get.snackbar(
        'Join group',
        response['pending'] == true
            ? 'Your request is pending approval'
            : 'You joined the group',
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }
}
