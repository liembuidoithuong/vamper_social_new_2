import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/constants/api_constants.dart';
import '../services/api_service.dart';
import 'auth_controller.dart';

class AppOpenAdsController extends GetxController {
  final AuthController _auth = Get.find<AuthController>();
  final ApiService _api = ApiService();

  AppOpenAd? _ad;
  DateTime? _adLoadedAt;
  Map<String, dynamic>? _adConfig;
  DateTime? _configLoadedAt;
  Completer<bool>? _loadCompleter;
  Completer<void>? _showCompleter;
  StreamSubscription<AppState>? _appStateSubscription;
  Worker? _loginWorker;
  bool _isLoading = false;
  bool _isShowing = false;
  bool _hasHandledInitialLaunch = false;
  bool _hasBackgrounded = false;
  DateTime? _skipNextForegroundUntil;

  bool get _supportsAppOpenAds =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _hasActiveUser {
    final user = _auth.currentUser.value;
    return _auth.isLoggedIn.value &&
        user != null &&
        user.isActive &&
        user.role != 'admin';
  }

  @override
  void onInit() {
    super.onInit();
    if (!_supportsAppOpenAds) return;
    _loginWorker = ever<bool>(_auth.isLoggedIn, (isLoggedIn) {
      if (isLoggedIn && _hasActiveUser) {
        // Prepare the ad after login; never show it during the login flow.
        unawaited(_prepareAd());
      } else if (!isLoggedIn) {
        _disposeAd();
      }
    });
    unawaited(_listenForForegroundEvents());
  }

  Future<void> _listenForForegroundEvents() async {
    try {
      await AppStateEventNotifier.startListening();
      _appStateSubscription = AppStateEventNotifier.appStateStream.listen(
        _handleAppState,
        onError: (Object error) {
          debugPrint('App Open lifecycle listener failed: $error');
        },
      );
    } catch (error) {
      debugPrint('App Open lifecycle listener unavailable: $error');
    }
  }

  void _handleAppState(AppState state) {
    if (state == AppState.background) {
      _hasBackgrounded = true;
      return;
    }
    if (!_hasHandledInitialLaunch || !_hasBackgrounded) return;
    _hasBackgrounded = false;
    if (_isShowing || !_hasActiveUser) return;

    final skipUntil = _skipNextForegroundUntil;
    if (skipUntil != null && DateTime.now().isBefore(skipUntil)) {
      _skipNextForegroundUntil = null;
      return;
    }
    _skipNextForegroundUntil = null;
    unawaited(_showWhenResumed());
  }

  /// Called by the splash screen only when a valid user session already exists.
  /// The splash remains visible until the ad closes or loading fails/times out.
  Future<void> showOnColdStartIfEligible() async {
    if (!_supportsAppOpenAds || !_hasActiveUser || _isShowing) return;
    final ready = await _prepareAd(waitForAd: true);
    if (!ready || !_hasActiveUser) return;
    await _showLoadedAd();
  }

  /// Called once splash routing is complete; subsequent foreground events are
  /// treated as returning to the app rather than the initial launch.
  void markInitialLaunchHandled() {
    _hasHandledInitialLaunch = true;
  }

  Future<void> _showWhenResumed() async {
    if (!_hasActiveUser || _isShowing) return;
    final ready = await _prepareAd(waitForAd: false);
    if (!ready || !_hasActiveUser || _isShowing) return;
    await _showLoadedAd();
  }

  Future<bool> _prepareAd({bool waitForAd = false}) async {
    if (!_supportsAppOpenAds || !_hasActiveUser) return false;
    await _loadConfigurationIfNeeded();
    if (!_canRequestAppOpenAd) return false;

    if (_isAdAvailable) return true;
    if (!_isLoading) unawaited(_loadAd());
    if (!waitForAd) return false;

    final waiter = _loadCompleter;
    if (waiter == null) return false;
    try {
      return await waiter.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => false,
      );
    } catch (_) {
      return false;
    }
  }

  bool get _isAdAvailable {
    final loadedAt = _adLoadedAt;
    if (_ad == null || loadedAt == null) return false;
    if (DateTime.now().difference(loadedAt) >= const Duration(hours: 4)) {
      _disposeAd();
      return false;
    }
    return true;
  }

  bool get _canRequestAppOpenAd {
    final config = _adConfig;
    if (config == null || config['enabled'] != true) return false;
    final platform = defaultTargetPlatform == TargetPlatform.iOS
        ? 'ios'
        : 'android';
    final platformConfig = config['platforms'] is Map
        ? (config['platforms'] as Map)[platform]
        : null;
    if (platformConfig is! Map) return false;
    final units = platformConfig['ad_units'];
    final statuses = platformConfig['ad_unit_enabled'];
    final configuredUnit = units is Map
        ? units['app_open']?.toString().trim() ?? ''
        : '';
    final isUnitEnabled = statuses is Map
        ? statuses['app_open'] == true
        : configuredUnit.isNotEmpty;
    return configuredUnit.isNotEmpty && isUnitEnabled;
  }

  Future<void> _loadConfigurationIfNeeded() async {
    final loadedAt = _configLoadedAt;
    if (_adConfig != null &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) < const Duration(minutes: 2)) {
      return;
    }
    try {
      final response = await _api
          .get(ApiConstants.admobConfig)
          .timeout(const Duration(seconds: 5));
      if (response.data is Map && response.data['success'] == true) {
        final data = response.data['data'];
        if (data is Map) {
          _adConfig = Map<String, dynamic>.from(data);
          _configLoadedAt = DateTime.now();
        }
      }
    } catch (error) {
      debugPrint('Unable to load App Open configuration: $error');
    }
  }

  Future<void> _loadAd() async {
    if (_isLoading || !_hasActiveUser || !_canRequestAppOpenAd) return;
    final config = _adConfig;
    if (config == null) return;
    final platform = defaultTargetPlatform == TargetPlatform.iOS
        ? 'ios'
        : 'android';
    final platformConfig = (config['platforms'] as Map)[platform] as Map;
    final configuredUnit =
        ((platformConfig['ad_units'] as Map)['app_open'] ?? '')
            .toString()
            .trim();
    final testMode = config['test_mode'] == true;
    final adUnitId = testMode
        ? (platform == 'ios'
              ? 'ca-app-pub-3940256099942544/5575463023'
              : 'ca-app-pub-3940256099942544/9257395921')
        : configuredUnit;

    _isLoading = true;
    _loadCompleter = Completer<bool>();
    try {
      await AppOpenAd.load(
        adUnitId: adUnitId,
        request: const AdRequest(),
        adLoadCallback: AppOpenAdLoadCallback(
          onAdLoaded: (ad) {
            _isLoading = false;
            // The user may have logged out while the SDK was loading. Never
            // retain an ad for a logged-out account.
            if (!_hasActiveUser || !_canRequestAppOpenAd) {
              ad.dispose();
              if (!(_loadCompleter?.isCompleted ?? true)) {
                _loadCompleter!.complete(false);
              }
              return;
            }
            _ad = ad;
            _adLoadedAt = DateTime.now();
            if (!(_loadCompleter?.isCompleted ?? true)) {
              _loadCompleter!.complete(true);
            }
          },
          onAdFailedToLoad: (error) {
            _isLoading = false;
            if (!(_loadCompleter?.isCompleted ?? true)) {
              _loadCompleter!.complete(false);
            }
            debugPrint('App Open ad failed to load: $error');
          },
        ),
      );
    } catch (error) {
      _isLoading = false;
      if (!(_loadCompleter?.isCompleted ?? true)) {
        _loadCompleter!.complete(false);
      }
      debugPrint('App Open ad request failed: $error');
    }
  }

  Future<void> _showLoadedAd() async {
    if (_isShowing || !_isAdAvailable || !_hasActiveUser) return;
    final ad = _ad!;
    _ad = null;
    _adLoadedAt = null;
    _isShowing = true;
    _showCompleter = Completer<void>();

    void finish() {
      if (!_isShowing) return;
      _isShowing = false;
      ad.dispose();
      if (!(_showCompleter?.isCompleted ?? true)) {
        _showCompleter!.complete();
      }
      if (_hasActiveUser) unawaited(_reloadConfigurationAndAd());
    }

    ad.fullScreenContentCallback = FullScreenContentCallback<AppOpenAd>(
      onAdClicked: (_) {
        // Do not immediately show another app-open ad when the user returns
        // from the destination opened by this ad.
        _skipNextForegroundUntil = DateTime.now().add(
          const Duration(seconds: 60),
        );
      },
      onAdFailedToShowFullScreenContent: (_, error) {
        debugPrint('App Open ad failed to show: $error');
        finish();
      },
      onAdDismissedFullScreenContent: (_) => finish(),
    );
    try {
      await ad.show();
      await _showCompleter!.future.timeout(const Duration(minutes: 2));
    } catch (error) {
      debugPrint('App Open ad display ended: $error');
      finish();
    }
  }

  Future<void> _reloadConfigurationAndAd() async {
    _configLoadedAt = null;
    await _loadConfigurationIfNeeded();
    if (_hasActiveUser && _canRequestAppOpenAd) unawaited(_loadAd());
  }

  void _disposeAd() {
    _ad?.dispose();
    _ad = null;
    _adLoadedAt = null;
  }

  @override
  void onClose() {
    _loginWorker?.dispose();
    _appStateSubscription?.cancel();
    _disposeAd();
    super.onClose();
  }
}
