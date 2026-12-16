import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../../controllers/group_chat_controller.dart';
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
          return const Center(
            child: Text('No groups yet'),
          );
        }
        return RefreshIndicator(
          onRefresh: controller.fetchGroups,
          child: ListView.separated(
            itemCount: controller.groups.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, index) {
              final group = controller.groups[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.primary,
                  child: Text(
                    group.title.isEmpty
                        ? '?'
                        : group.title.trim()[0].toUpperCase(),
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                title: Text(
                  group.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  group.lastMessagePreview ?? '${group.memberCount} members',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: group.unreadCount > 0
                    ? CircleAvatar(
                        radius: 12,
                        backgroundColor: AppColors.primary,
                        child: Text(
                          '${group.unreadCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                          ),
                        ),
                      )
                    : null,
                onTap: () => Get.to(() => GroupChatScreen(group: group)),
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
