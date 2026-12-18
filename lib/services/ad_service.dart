import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'analytics_service.dart';
import 'preferences_service.dart';

/// Manages Google AdMob SDK initialization, banner unit IDs, and cooldown-gated interstitials.
/// Uses Google's official test Ad Unit IDs in debug builds so testing never risks policy violations.
class AdService {
  AdService._();

  static final AdService instance = AdService._();

  static const _prodBannerId = 'ca-app-pub-8643170935326571/7749430134';
  static const _prodInterstitialId = 'ca-app-pub-8643170935326571/6022928269';

  // Official Google AdMob test unit IDs for Android.
  static const _testBannerId = 'ca-app-pub-3940256099942544/9214589741';
  static const _testInterstitialId = 'ca-app-pub-3940256099942544/1033173712';

  static const _debugCooldown = Duration(seconds: 30);
  static const _releaseCooldown = Duration(seconds: 90);

  bool _initialized = false;
  InterstitialAd? _interstitialAd;
  bool _isLoadingInterstitial = false;
  DateTime? _lastInterstitialShownAt;

  bool get isInitialized => _initialized;
  bool get shouldShowAds =>
      _initialized && !AppPreferences.instance.isPro && Platform.isAndroid;

  String get bannerAdUnitId => kDebugMode ? _testBannerId : _prodBannerId;
  String get interstitialAdUnitId =>
      kDebugMode ? _testInterstitialId : _prodInterstitialId;

  Future<void> init() async {
    if (_initialized) return;
    if (!(Platform.isAndroid || Platform.isIOS)) return;
    try {
      await MobileAds.instance.initialize();
      _initialized = true;
      preloadInterstitial();
    } catch (e) {
      debugPrint('AdMob initialization skipped: $e');
    }
  }

  void preloadInterstitial() {
    if (!shouldShowAds || _isLoadingInterstitial || _interstitialAd != null) {
      return;
    }

    _isLoadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _isLoadingInterstitial = false;
          _interstitialAd = ad;
        },
        onAdFailedToLoad: (error) {
          _isLoadingInterstitial = false;
          _interstitialAd = null;
          debugPrint('Interstitial load failed: ${error.message}');
        },
      ),
    );
  }

  /// Shows a preloaded interstitial ad if the user is not Pro and the cooldown has elapsed.
  Future<void> showInterstitialIfReady() async {
    if (!shouldShowAds) return;

    final cooldown = kDebugMode ? _debugCooldown : _releaseCooldown;
    if (_lastInterstitialShownAt != null &&
        DateTime.now().difference(_lastInterstitialShownAt!) < cooldown) {
      return;
    }

    final ad = _interstitialAd;
    if (ad == null) {
      preloadInterstitial();
      return;
    }

    _interstitialAd = null;
    final completer = Completer<void>();

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        _lastInterstitialShownAt = DateTime.now();
        AnalyticsService.instance.logProAction('interstitial_shown');
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        preloadInterstitial();
        if (!completer.isCompleted) completer.complete();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        preloadInterstitial();
        if (!completer.isCompleted) completer.complete();
      },
    );

    await ad.show();
    await completer.future;
  }
}
