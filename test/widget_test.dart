import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onlypdfscanner/models/scanned_doc.dart';
import 'package:onlypdfscanner/screens/settings_screen.dart';
import 'package:onlypdfscanner/screens/tools_screen.dart';
import 'package:onlypdfscanner/services/ad_service.dart';
import 'package:onlypdfscanner/services/pdf_service.dart';
import 'package:onlypdfscanner/services/pdf_tools_service.dart';
import 'package:onlypdfscanner/services/preferences_service.dart';
import 'package:onlypdfscanner/theme/app_theme.dart';
import 'package:onlypdfscanner/widgets/ad_banner_slot.dart';
import 'package:onlypdfscanner/widgets/doc_dialogs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('ScannedDoc formats metadata and lock state cleanly', () {
    final doc = ScannedDoc(
      id: 1,
      title: 'Electricity_Bill_Dec.pdf',
      filePath: '/tmp/Electricity_Bill_Dec.pdf',
      thumbnailPath: '/tmp/thumb.png',
      pageCount: 2,
      fileSizeBytes: 840 * 1024,
      createdAt: DateTime(2026, 12, 18, 14, 30),
    );

    expect(doc.formattedMetadata, 'Dec 18 • 2 pages • 840 KB');
    expect(
      doc.copyWith(isLocked: true).formattedMetadata,
      'Locked • Dec 18 • 2 pages • 840 KB',
    );
    expect(ScannedDoc.formatFileSize(420), '420 B');
    expect(ScannedDoc.formatFileSize(1153434), '1.1 MB');
  });

  test('PdfService normalizes file names with .pdf extension', () {
    expect(
      PdfService.instance.normalizePdfFileName('Scan_20261218_1430'),
      'Scan_20261218_1430.pdf',
    );
    expect(
      PdfService.instance.normalizePdfFileName('Receipt.PDF'),
      'Receipt.PDF',
    );
    expect(
      PdfService.instance.normalizePdfFileName('Tax/2026:Return'),
      'Tax_2026_Return.pdf',
    );
  });

  test('PdfToolsService parses page ranges accurately', () {
    expect(PdfToolsService.parsePageRanges('1-3, 5, 99', 6), [1, 2, 3, 5]);
    expect(PdfToolsService.parsePageRanges('4-2, 2', 5), [2, 3, 4]);
    expect(PdfToolsService.parsePageRanges('abc, 0', 4), isEmpty);
  });

  testWidgets('SettingsScreen renders Preferences, About, and offline footer', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await AppPreferences.instance.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const SettingsScreen(),
      ),
    );

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Preferences'), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
    expect(find.text('Go Pro Remove Ads'), findsNothing);
    expect(find.text('Your scans stay on this device.'), findsOneWidget);
  });

  testWidgets('ToolsScreen displays all five PDF tool cards', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ToolsScreen(onLibraryChanged: () {}),
        ),
      ),
    );

    expect(find.text('PDF Tools'), findsOneWidget);
    expect(find.text('Compress PDF'), findsOneWidget);
    expect(find.text('Merge PDFs'), findsOneWidget);
    expect(find.text('Split PDF'), findsOneWidget);
    expect(find.text('Lock PDF'), findsOneWidget);
    expect(find.text('Unlock PDF'), findsOneWidget);
  });

  testWidgets('showRenameDocDialog disposes controller safely after closing', (
    tester,
  ) async {
    String? renamed;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  renamed = await showRenameDocDialog(
                    context,
                    currentTitle: 'Scan_1.pdf',
                  );
                },
                child: const Text('Open Rename'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Rename'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Invoice_2026');
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    expect(renamed, 'Invoice_2026.pdf');
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdBannerSlot uses debug test IDs and hides when Pro unlocked', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await AppPreferences.instance.load();

    expect(AdService.instance.bannerAdUnitId, 'ca-app-pub-3940256099942544/9214589741');
    expect(AdService.instance.interstitialAdUnitId, 'ca-app-pub-3940256099942544/1033173712');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: AdBannerSlot()),
      ),
    );
    expect(find.text('ADVERTISEMENT'), findsOneWidget);

    await AppPreferences.instance.setProUnlocked(true);
    await tester.pump();
    expect(find.text('ADVERTISEMENT'), findsNothing);
  });
}
