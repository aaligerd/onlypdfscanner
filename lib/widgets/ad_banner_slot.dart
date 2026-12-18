import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/ad_service.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';

/// Adaptive AdMob banner pinned at the bottom of the main navigation shell.
/// Automatically hides for Pro users and falls back cleanly when offline.
class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({super.key});

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  BannerAd? _bannerAd;
  AdSize? _adSize;
  bool _isLoaded = false;
  bool _isLoading = false;
  double? _loadedForWidth;

  @override
  void initState() {
    super.initState();
    AppPreferences.instance.addListener(_onPrefsChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadBannerIfNeeded();
  }

  @override
  void dispose() {
    AppPreferences.instance.removeListener(_onPrefsChanged);
    _bannerAd?.dispose();
    super.dispose();
  }

  void _onPrefsChanged() {
    if (AppPreferences.instance.isPro) {
      _bannerAd?.dispose();
      _bannerAd = null;
      if (mounted) {
        setState(() => _isLoaded = false);
      }
    } else {
      _loadBannerIfNeeded();
    }
  }

  Future<void> _loadBannerIfNeeded() async {
    if (!AdService.instance.shouldShowAds || _isLoading) return;

    final availableWidth = MediaQuery.sizeOf(context).width - 32;
    if (availableWidth <= 0) return;
    if (_loadedForWidth == availableWidth && _bannerAd != null) return;

    _isLoading = true;
    _loadedForWidth = availableWidth;

    final adaptiveSize =
        await AdSize.getLargeAnchoredAdaptiveBannerAdSize(
              availableWidth.truncate(),
            ) ??
            AdSize.banner;

    if (!mounted || !AdService.instance.shouldShowAds) {
      _isLoading = false;
      return;
    }

    await _bannerAd?.dispose();
    _isLoaded = false;

    final ad = BannerAd(
      adUnitId: AdService.instance.bannerAdUnitId,
      size: adaptiveSize,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() {
            _bannerAd = ad as BannerAd;
            _adSize = adaptiveSize;
            _isLoaded = true;
            _isLoading = false;
          });
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          if (!mounted) return;
          setState(() {
            _bannerAd = null;
            _isLoaded = false;
            _isLoading = false;
          });
          debugPrint('Banner load failed: ${error.message}');
        },
      ),
    );

    await ad.load();
  }

  @override
  Widget build(BuildContext context) {
    if (AppPreferences.instance.isPro) {
      return const SizedBox.shrink();
    }

    final colors = context.colors;
    final height =
        (_isLoaded && _adSize != null) ? _adSize!.height.toDouble() : 50.0;

    return Container(
      color: colors.background,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: colors.surfaceSecondary,
          borderRadius: BorderRadius.circular(8),
        ),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        child: _isLoaded && _bannerAd != null
            ? SizedBox(
                width: _adSize!.width.toDouble(),
                height: _adSize!.height.toDouble(),
                child: AdWidget(ad: _bannerAd!),
              )
            : Text(
                'ADVERTISEMENT',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.4,
                  color: colors.textSecondary,
                ),
              ),
      ),
    );
  }
}
