import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Privacy-safe wrapper around Firebase Analytics & Crashlytics.
/// Never logs document titles, file paths, or user-identifying content.
class AnalyticsService {
  AnalyticsService._();

  static final AnalyticsService instance = AnalyticsService._();

  bool _initialized = false;
  FirebaseAnalytics? _analytics;

  bool get isInitialized => _initialized;

  Future<void> init() async {
    if (_initialized) return;
    try {
      await Firebase.initializeApp();
      _analytics = FirebaseAnalytics.instance;

      FlutterError.onError =
          FirebaseCrashlytics.instance.recordFlutterFatalError;
      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };

      _initialized = true;
    } catch (e, stack) {
      debugPrint('Firebase initialization skipped: $e');
      debugPrintStack(stackTrace: stack);
    }
  }

  List<NavigatorObserver> get navigatorObservers {
    if (!_initialized || _analytics == null) return const [];
    return [FirebaseAnalyticsObserver(analytics: _analytics!)];
  }

  Future<void> logScanCompleted({required int pageCount}) => _logEvent(
        'scan_completed',
        {'page_count': pageCount},
      );

  Future<void> logPdfSaved({
    required String quality,
    required int pageCount,
    required bool shared,
  }) =>
      _logEvent(
        'pdf_saved',
        {
          'quality': quality,
          'page_count': pageCount,
          'and_share': shared ? 1 : 0,
        },
      );

  Future<void> logToolUsed({
    required String tool,
    int? pageCount,
  }) =>
      _logEvent(
        'tool_used',
        {
          'tool': tool,
          'page_count': ?pageCount,
        },
      );

  Future<void> logPdfShared() => _logEvent('pdf_shared');

  Future<void> logPdfDownloaded() => _logEvent('pdf_downloaded');

  Future<void> logProAction(String action) => _logEvent(
        'pro_action',
        {'action': action},
      );

  Future<void> logPreferenceChanged({
    required String setting,
    required String value,
  }) =>
      _logEvent(
        'preference_changed',
        {'setting': setting, 'value': value},
      );

  Future<void> recordNonFatal(Object error, StackTrace stack) async {
    if (!_initialized) return;
    try {
      await FirebaseCrashlytics.instance.recordError(error, stack, fatal: false);
    } catch (_) {
      // Ignore reporting errors so app flows never break.
    }
  }

  Future<void> _logEvent(
    String name, [
    Map<String, Object>? parameters,
  ]) async {
    if (!_initialized || _analytics == null) return;
    try {
      await _analytics!.logEvent(name: name, parameters: parameters);
    } catch (_) {
      // Ignore analytics errors.
    }
  }
}
