import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../../controllers/group_chat_controller.dart';
import '../../models/group_chat_model.dart';

class GroupChatScreen extends StatefulWidget {
  final GroupChatModel group;

  const GroupChatScreen({super.key, required this.group});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final TextEditingController _textController = TextEditingController();
  late final GroupChatController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(GroupChatController());
    _controller.startPolling(widget.group.id);
  }

  @override
  void dispose() {
    _controller.stopPolling();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _textController.text;
    if (text.trim().isEmpty) return;
    _textController.clear();
    await _controller.sendMessage(
      groupId: widget.group.id,
      content: text,
    );
  }

  void _showMembers() {
    Get.bottomSheet(
      SafeArea(
        child: Container(
          constraints: const BoxConstraints(maxHeight: 520),
          color: Colors.white,
          padding: const EdgeInsets.only(top: 12),
          child: Obx(() {
            if (_controller.members.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }
            return ListView.builder(
              itemCount: _controller.members.length,
              itemBuilder: (_, index) {
                final member = _controller.members[index];
                return ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.person),
                  ),
                  title: Text(member['full_name']?.toString() ?? 'Member'),
                  subtitle: Text(member['role']?.toString() ?? 'member'),
                  trailing: member['role'] == 'member'
                      ? PopupMenuButton<String>(
                          onSelected: (value) async {
                            final userId =
                                int.tryParse(member['user_id'].toString()) ??
                                    0;
                            if (value == 'admin') {
                              await _controller.setRole(
                                widget.group.id,
                                userId,
                                'admin',
                              );
                            } else if (value == 'remove') {
                              await _controller.removeMember(
                                widget.group.id,
                                userId,
                              );
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'admin',
                              child: Text('Make admin'),
                            ),
                            PopupMenuItem(
                              value: 'remove',
                              child: Text('Remove'),
                            ),
                          ],
                        )
                      : null,
                );
              },
            );
          }),
        ),
      );
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.group.title),
            Obx(() {
              final count = _controller.members.length;
              return Text(
                count == 0 ? 'Group' : '$count members',
                style: const TextStyle(fontSize: 12),
              );
            }),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _showMembers,
            icon: const Icon(Icons.people),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'leave') {
                final left = await _controller.leaveGroup(widget.group.id);
                if (left) Get.back();
              } else if (value == 'invite') {
                final details = await _controller.getGroup(widget.group.id);
                final token =
                    details?['invite_link_token']?.toString();
                if (token != null && token.isNotEmpty) {
                  Get.defaultDialog(
                    title: 'Invite link',
                    middleText: 'Invite token: $token',
                  );
                }
              } else if (value == 'add') {
                final controller = TextEditingController();
                final confirmed = await Get.defaultDialog<bool>(
                  title: 'Add member',
                  content: TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'User ID',
                    ),
                  ),
                  confirm: ElevatedButton(
                    onPressed: () => Get.back(result: true),
                    child: const Text('Add'),
                  ),
                  cancel: TextButton(
                    onPressed: () => Get.back(result: false),
                    child: const Text('Cancel'),
                  ),
                );
                if (confirmed == true) {
                  final userId = int.tryParse(controller.text.trim());
                  if (userId != null) {
                    await _controller.addMember(widget.group.id, userId);
                  }
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'invite',
                child: Text('Invite link'),
              ),
              PopupMenuItem(
                value: 'add',
                child: Text('Add member'),
              ),
              PopupMenuItem(
                value: 'leave',
                child: Text('Leave group'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Obx(() {
              if (_controller.messages.isEmpty) {
                return const Center(child: Text('No messages yet'));
              }
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _controller.messages.length,
                itemBuilder: (_, index) {
                  final message = _controller.messages[index];
                  return Align(
                    alignment: message.senderId ==
                            _controller.currentUserId
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: GestureDetector(
                      onLongPress: () => _showMessageActions(message),
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.78,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: message.isDeleted
                              ? Colors.grey.shade300
                              : AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (message.senderName != null)
                              Text(
                                message.senderName!,
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            Text(
                              message.isDeleted
                                  ? 'Message deleted'
                                  : message.content ?? message.messageType,
                            ),
                            if (message.isEdited)
                              const Text(
                                'edited',
                                style: TextStyle(
                                  color: AppColors.textLight,
                                  fontSize: 10,
                                ),
                              ),
                            if (message.reactionCount > 0)
                              Text(
                                '${message.reactionCount} reactions',
                                style: const TextStyle(fontSize: 11),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            }),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      maxLines: 4,
                      minLines: 1,
                      decoration: const InputDecoration(
                        hintText: 'Message',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Obx(
                    () => IconButton(
                      onPressed:
                          _controller.isSending.value ? null : _send,
                      icon: const Icon(Icons.send),
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showMessageActions(GroupMessageModel message) {
    Get.bottomSheet(
      SafeArea(
        child: Container(
          color: Colors.white,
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
              ListTile(
                leading: const Icon(Icons.push_pin),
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
                leading: const Icon(Icons.delete),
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
