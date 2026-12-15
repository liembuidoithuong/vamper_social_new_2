import 'dart:ui' as ui;

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme/app_colors.dart';
import '../../services/profile_link_service.dart';

class ProfileQrScreen extends StatelessWidget {
  const ProfileQrScreen({
    required this.userId,
    required this.displayName,
    this.isPublicUserId = false,
    super.key,
  });

  final String userId;
  final String displayName;
  final bool isPublicUserId;

  Future<void> _shareQrCode(String profileLink) async {
    final qrPainter = QrPainter(
      data: profileLink,
      version: QrVersions.auto,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
    );
    final imageData = await qrPainter.toImageData(
      1024,
      format: ui.ImageByteFormat.png,
    );
    if (imageData == null) {
      throw StateError('Unable to generate profile QR code.');
    }

    await Share.shareXFiles(
      [
        XFile.fromData(
          imageData.buffer.asUint8List(
            imageData.offsetInBytes,
            imageData.lengthInBytes,
          ),
          mimeType: 'image/png',
          name: 'vamper_profile_$userId.png',
        ),
      ],
      subject: 'My Vamper profile'.tr,
      text: profileLink,
      fileNameOverrides: ['vamper_profile_$userId.png'],
    );
  }

  Future<void> _shareProfileLink(String profileLink) async {
    try {
      await Share.share(
        profileLink,
        subject: 'My Vamper profile'.tr,
      );
    } catch (error) {
      Get.snackbar(
        'Unable to share profile link'.tr,
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileLink = (isPublicUserId
            ? ProfileLink.forPublicUserId(userId)
            : ProfileLink.forUser(userId))
        .toString();

    return Scaffold(
      appBar: AppBar(title: Text('My profile QR code'.tr)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                Text(
                  displayName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Scan this code to open the profile in Vamper.'.tr,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 28),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: QrImageView(
                    data: profileLink,
                    version: QrVersions.auto,
                    size: 260,
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.textPrimary,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                  ),
                ),
                const SizedBox(height: 24),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.border.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: SelectableText(
                    profileLink,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: profileLink),
                          );
                          Get.snackbar(
                            'Copied'.tr,
                            'Profile link copied'.tr,
                            snackPosition: SnackPosition.BOTTOM,
                          );
                        },
                        icon: const Icon(Icons.copy),
                        label: Text('Copy link'.tr),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _shareProfileLink(profileLink),
                        icon: const Icon(Icons.share),
                        label: Text('Share'.tr),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        await _shareQrCode(profileLink);
                      } catch (error) {
                        Get.snackbar(
                          'Unable to share QR code'.tr,
                          error.toString(),
                          snackPosition: SnackPosition.BOTTOM,
                        );
                      }
                    },
                    icon: const Icon(Icons.qr_code_2),
                    label: Text('Share QR code'.tr),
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
