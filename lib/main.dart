import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'app.dart';
import 'controllers/auth_controller.dart';
import 'controllers/app_open_ads_controller.dart';
import 'controllers/server_availability_controller.dart';
import 'l10n/app_localization.dart';
import 'services/profile_link_service.dart';

void main() async {
  print('🚀 App is starting...');
  WidgetsFlutterBinding.ensureInitialized();
  print('✅ Flutter Binding Initialized');

  if (!kIsWeb) {
    try {
      await MobileAds.instance.initialize();
      print('✅ Google Mobile Ads initialized');
    } catch (e) {
      print('ℹ️ Google Mobile Ads unavailable: $e');
    }
  }

  try {
    Get.put(ServerAvailabilityController(), permanent: true);
    print('✅ ServerAvailabilityController Injected');
    Get.put(AuthController());
    print('✅ AuthController Injected');
    final profileLinkService = Get.put(
      ProfileLinkService(),
      permanent: true,
    );
    profileLinkService.initialize();
    Get.put(AppOpenAdsController(), permanent: true);
    print('✅ AppOpenAdsController Injected');
  } catch (e) {
    print('🚨 Controller Injection Error: $e');
  }

  final initialLocale = await AppLocale.loadSaved();
  runApp(VamperApp(initialLocale: initialLocale));
  print('🎬 runApp() called');
}
