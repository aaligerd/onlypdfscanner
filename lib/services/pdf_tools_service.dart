import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/scanned_doc.dart';
import 'analytics_service.dart';
import 'db_service.dart';
import 'pdf_service.dart';
import 'preferences_service.dart';

/// Basic metadata inspected from a local PDF file via native PDFBox.
class PdfInfoResult {
  const PdfInfoResult({
    required this.pageCount,
    required this.isEncrypted,
    required this.fileSizeBytes,
  });

  final int pageCount;
  final bool isEncrypted;
  final int fileSizeBytes;
}

/// Offline PDF manipulation service backed by native Android `PDFBox-Android`.
class PdfToolsService {
  PdfToolsService._();

  static final PdfToolsService instance = PdfToolsService._();

  static const MethodChannel _channel =
      MethodChannel('com.onlypdfscanner/pdf_tools');

  /// Inspects page count, encryption state, and file size of [inputPath].
  Future<PdfInfoResult> getPdfInfo(
    String inputPath, {
    String? password,
  }) async {
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'getPdfInfo',
      {
        'inputPath': inputPath,
        'password': ?password,
      },
    );

    return PdfInfoResult(
      pageCount: (res?['pageCount'] as num?)?.toInt() ?? 0,
      isEncrypted: res?['isEncrypted'] as bool? ?? false,
      fileSizeBytes: (res?['fileSizeBytes'] as num?)?.toInt() ?? 0,
    );
  }

  /// Creates a new password-protected copy named `<base>_locked.pdf`, leaving the original intact.
  Future<ScannedDoc> lockPdf({
    required String sourcePath,
    required String sourceTitle,
    required String password,
    String? fallbackThumbnailPath,
  }) async {
    final scansDir = await PdfService.instance.getScansDirectory();
    final baseName = _stripSuffixes(p.basenameWithoutExtension(sourceTitle));
    final desiredTitle =
        PdfService.instance.normalizePdfFileName('${baseName}_locked');
    final outputPath =
        await PdfService.instance.uniqueFilePath(scansDir.path, desiredTitle);

    // Render thumbnail before encrypting when no existing thumbnail is available.
    final thumbPath = await PdfService.instance.createThumbnailForStoredPdf(
      pdfPath: sourcePath,
      fallbackThumbPath: fallbackThumbnailPath,
    );

    final res = await _channel.invokeMapMethod<String, dynamic>(
      'lockPdf',
      {
        'inputPath': sourcePath,
        'outputPath': outputPath,
        'password': password,
      },
    );

    final doc = ScannedDoc(
      title: p.basename(outputPath),
      filePath: outputPath,
      thumbnailPath: thumbPath,
      pageCount: (res?['pageCount'] as num?)?.toInt() ?? 1,
      fileSizeBytes: (res?['fileSizeBytes'] as num?)?.toInt() ??
          await File(outputPath).length(),
      createdAt: DateTime.now(),
      isLocked: true,
    );

    final id = await DbService.instance.insertDocument(doc);
    await AnalyticsService.instance.logToolUsed(
      tool: 'lock',
      pageCount: doc.pageCount,
    );
    return doc.copyWith(id: id);
  }

  /// Creates a new unlocked copy named `<base>_unlocked.pdf`, leaving the original intact.
  Future<ScannedDoc> unlockPdf({
    required String sourcePath,
    required String sourceTitle,
    required String password,
  }) async {
    final scansDir = await PdfService.instance.getScansDirectory();
    final baseName = _stripSuffixes(p.basenameWithoutExtension(sourceTitle));
    final desiredTitle =
        PdfService.instance.normalizePdfFileName('${baseName}_unlocked');
    final outputPath =
        await PdfService.instance.uniqueFilePath(scansDir.path, desiredTitle);

    final res = await _channel.invokeMapMethod<String, dynamic>(
      'unlockPdf',
      {
        'inputPath': sourcePath,
        'outputPath': outputPath,
        'password': password,
      },
    );

    final thumbPath = await PdfService.instance.createThumbnailForStoredPdf(
      pdfPath: outputPath,
    );

    final doc = ScannedDoc(
      title: p.basename(outputPath),
      filePath: outputPath,
      thumbnailPath: thumbPath,
      pageCount: (res?['pageCount'] as num?)?.toInt() ?? 1,
      fileSizeBytes: (res?['fileSizeBytes'] as num?)?.toInt() ??
          await File(outputPath).length(),
      createdAt: DateTime.now(),
      isLocked: false,
    );

    final id = await DbService.instance.insertDocument(doc);
    await AnalyticsService.instance.logToolUsed(
      tool: 'unlock',
      pageCount: doc.pageCount,
    );
    return doc.copyWith(id: id);
  }

  /// Merges [inputPaths] in order into a new library PDF document.
  Future<ScannedDoc> mergePdfs({
    required List<String> inputPaths,
    required String desiredFileName,
  }) async {
    final scansDir = await PdfService.instance.getScansDirectory();
    final normalizedTitle =
        PdfService.instance.normalizePdfFileName(desiredFileName);
    final outputPath =
        await PdfService.instance.uniqueFilePath(scansDir.path, normalizedTitle);

    final res = await _channel.invokeMapMethod<String, dynamic>(
      'mergePdfs',
      {
        'inputPaths': inputPaths,
        'outputPath': outputPath,
      },
    );

    final thumbPath = await PdfService.instance.createThumbnailForStoredPdf(
      pdfPath: outputPath,
    );

    final doc = ScannedDoc(
      title: p.basename(outputPath),
      filePath: outputPath,
      thumbnailPath: thumbPath,
      pageCount: (res?['pageCount'] as num?)?.toInt() ?? 1,
      fileSizeBytes: (res?['fileSizeBytes'] as num?)?.toInt() ??
          await File(outputPath).length(),
      createdAt: DateTime.now(),
    );

    final id = await DbService.instance.insertDocument(doc);
    await AnalyticsService.instance.logToolUsed(
      tool: 'merge',
      pageCount: doc.pageCount,
    );
    return doc.copyWith(id: id);
  }

  /// Splits [sourcePath] into either individual pages or a single extracted range PDF.
  Future<List<ScannedDoc>> splitPdf({
    required String sourcePath,
    required String sourceTitle,
    List<int>? pages,
    bool splitAll = false,
  }) async {
    final scansDir = await PdfService.instance.getScansDirectory();
    final baseName = _stripSuffixes(p.basenameWithoutExtension(sourceTitle));

    final rawList = await _channel.invokeListMethod<dynamic>(
      'splitPdf',
      {
        'inputPath': sourcePath,
        'outputDir': scansDir.path,
        'baseName': baseName,
        'pages': ?pages,
        'splitAll': splitAll,
      },
    );

    final createdDocs = <ScannedDoc>[];
    for (final entry in rawList ?? const []) {
      final map = Map<String, dynamic>.from(entry as Map);
      final outputPath = map['outputPath'] as String;
      final thumbPath = await PdfService.instance.createThumbnailForStoredPdf(
        pdfPath: outputPath,
      );
      final doc = ScannedDoc(
        title: map['title'] as String? ?? p.basename(outputPath),
        filePath: outputPath,
        thumbnailPath: thumbPath,
        pageCount: (map['pageCount'] as num?)?.toInt() ?? 1,
        fileSizeBytes: (map['fileSizeBytes'] as num?)?.toInt() ??
            await File(outputPath).length(),
        createdAt: DateTime.now(),
      );
      final id = await DbService.instance.insertDocument(doc);
      createdDocs.add(doc.copyWith(id: id));
    }

    await AnalyticsService.instance.logToolUsed(
      tool: splitAll ? 'split_all' : 'split_range',
      pageCount: createdDocs.length,
    );
    return createdDocs;
  }

  /// Compresses [inputPath] directly to [outputPath] without inserting a SQLite row.
  Future<Map<String, dynamic>> compressRaw({
    required String inputPath,
    required String outputPath,
    required PdfQuality quality,
  }) async {
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'compressPdf',
      {
        'inputPath': inputPath,
        'outputPath': outputPath,
        'quality': quality.name,
      },
    );
    return res ?? const {};
  }

  /// Creates a compressed copy named `<base>_compressed.pdf` and adds it to the library.
  Future<ScannedDoc> compressPdf({
    required String sourcePath,
    required String sourceTitle,
    required PdfQuality quality,
  }) async {
    final scansDir = await PdfService.instance.getScansDirectory();
    final baseName = _stripSuffixes(p.basenameWithoutExtension(sourceTitle));
    final desiredTitle =
        PdfService.instance.normalizePdfFileName('${baseName}_compressed');
    final outputPath =
        await PdfService.instance.uniqueFilePath(scansDir.path, desiredTitle);

    final res = await compressRaw(
      inputPath: sourcePath,
      outputPath: outputPath,
      quality: quality,
    );

    final thumbPath = await PdfService.instance.createThumbnailForStoredPdf(
      pdfPath: outputPath,
    );

    final doc = ScannedDoc(
      title: p.basename(outputPath),
      filePath: outputPath,
      thumbnailPath: thumbPath,
      pageCount: (res['pageCount'] as num?)?.toInt() ?? 1,
      fileSizeBytes: (res['fileSizeBytes'] as num?)?.toInt() ??
          await File(outputPath).length(),
      createdAt: DateTime.now(),
    );

    final id = await DbService.instance.insertDocument(doc);
    await AnalyticsService.instance.logToolUsed(
      tool: 'compress_${quality.name}',
      pageCount: doc.pageCount,
    );
    return doc.copyWith(id: id);
  }

  /// Creates a temporary unlocked copy in cache for viewing encrypted PDFs with `pdfx`.
  Future<String> decryptTempCopyForViewing({
    required String encryptedPath,
    required String password,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final tempOut = p.join(
      tempDir.path,
      'view_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    await _channel.invokeMapMethod<String, dynamic>(
      'unlockPdf',
      {
        'inputPath': encryptedPath,
        'outputPath': tempOut,
        'password': password,
      },
    );
    return tempOut;
  }

  /// Parses page range expressions like `"1-3, 5, 7-8"` into 1-indexed unique page numbers.
  static List<int> parsePageRanges(String input, int maxPages) {
    if (maxPages <= 0) return const [];
    final pages = <int>{};
    final tokens = input.split(',');

    for (final raw in tokens) {
      final token = raw.trim();
      if (token.isEmpty) continue;

      if (token.contains('-')) {
        final parts = token.split('-');
        if (parts.length != 2) continue;
        final start = int.tryParse(parts[0].trim());
        final end = int.tryParse(parts[1].trim());
        if (start == null || end == null) continue;
        final lo = start < end ? start : end;
        final hi = start < end ? end : start;
        for (var pNum = lo; pNum <= hi; pNum++) {
          if (pNum >= 1 && pNum <= maxPages) {
            pages.add(pNum);
          }
        }
      } else {
        final page = int.tryParse(token);
        if (page != null && page >= 1 && page <= maxPages) {
          pages.add(page);
        }
      }
    }

    return pages.toList()..sort();
  }

  String _stripSuffixes(String name) {
    return name.replaceFirst(
      RegExp(r'(_locked|_unlocked|_compressed)$', caseSensitive: false),
      '',
    );
  }
}
