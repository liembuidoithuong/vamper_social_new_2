import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../../controllers/group_chat_controller.dart';
import '../../models/chat_theme.dart';
import '../../models/group_chat_model.dart';
import 'group_chat_screen.dart';

class GroupConversationsScreen extends StatelessWidget {
  const GroupConversationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(GroupChatController());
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
              return TweenAnimationBuilder<double>(
                key: ValueKey(group.id),
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: 240 + index * 35),
                curve: Curves.easeOutCubic,
                builder: (_, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - value)),
                    child: child,
                  ),
                ),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Get.to(() => GroupChatScreen(group: group)),
                    child: Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.black12, width: 0.5),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: const BoxDecoration(
                              gradient: AppColors.primaryGradient,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              group.title.isEmpty
                                  ? '?'
                                  : group.title.trim()[0].toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 19,
                              ),
                            ),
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
      Get.to(() => GroupChatScreen(group: group));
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
