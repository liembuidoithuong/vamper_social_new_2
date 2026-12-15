import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class PublicUserIdLabel extends StatelessWidget {
  const PublicUserIdLabel({
    super.key,
    required this.userId,
    this.color = Colors.black54,
    this.fontSize = 12,
  });

  final String userId;
  final Color color;
  final double fontSize;

  Future<void> _copyId() async {
    try {
      await Clipboard.setData(ClipboardData(text: userId));
      Get.snackbar(
        'Copied'.tr,
        'ID copied'.tr,
        backgroundColor: const Color(0xFF2E7D32),
        colorText: Colors.white,
        icon: const Icon(Icons.check_circle, color: Colors.white),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 2),
      );
    } catch (error) {
      Get.snackbar(
        'Unable to copy ID'.tr,
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _copyId,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'ID: $userId',
                style: TextStyle(
                  color: color,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.copy_rounded, size: fontSize, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
