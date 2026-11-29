import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../core/constants/api_constants.dart';

enum ServerAvailability { checking, online, maintenance, offline }

class ServerAvailabilityController extends GetxController
    with WidgetsBindingObserver {
  final state = ServerAvailability.checking.obs;
  final isRetrying = false.obs;
  final maintenanceMessage =
      'We are performing scheduled maintenance. Please try again soon.'.obs;

  late final Dio _dio;
  Timer? _pollTimer;
  bool _requestInProgress = false;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
        sendTimeout: const Duration(seconds: 5),
        headers: ApiConstants.headers,
      ),
    );
    checkNow();
    _pollTimer = Timer.periodic(const Duration(seconds: 12), (_) => checkNow());
  }

  Future<void> checkNow({bool userRequested = false}) async {
    if (_requestInProgress) return;
    _requestInProgress = true;
    if (userRequested) isRetrying.value = true;

    try {
      final response = await _dio.get(ApiConstants.serviceStatus);
      final data = response.data;
      if (data is! Map || data['success'] != true) {
        state.value = ServerAvailability.offline;
        return;
      }

      final maintenance = data['maintenance'];
      final isInMaintenance =
          maintenance is Map && maintenance['enabled'] == true;
      if (isInMaintenance) {
        final message = maintenance['message']?.toString().trim() ?? '';
        if (message.isNotEmpty) maintenanceMessage.value = message;
        state.value = ServerAvailability.maintenance;
      } else {
        state.value = ServerAvailability.online;
      }
    } catch (_) {
      state.value = ServerAvailability.offline;
    } finally {
      _requestInProgress = false;
      isRetrying.value = false;
    }
  }

  void markMaintenance(String message) {
    final normalizedMessage = message.trim();
    if (normalizedMessage.isNotEmpty) {
      maintenanceMessage.value = normalizedMessage;
    }
    state.value = ServerAvailability.maintenance;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.resumed) {
      checkNow();
    }
  }

  @override
  void onClose() {
    _pollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _dio.close();
    super.onClose();
  }
}
