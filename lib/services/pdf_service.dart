import 'dart:io';
import 'dart:ui';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:share_plus/share_plus.dart';

import '../models/scanned_doc.dart';
import 'pdf_tools_service.dart';
import 'preferences_service.dart';

/// Paths and metadata produced after persisting a scanned PDF locally.
class PersistedPdfResult {
  const PersistedPdfResult({
    required this.title,
    required this.filePath,
    required this.thumbnailPath,
    required this.fileSizeBytes,
  });

  final String title;
  final String filePath;
  final String thumbnailPath;
  final int fileSizeBytes;
}

/// Manages local PDF storage, thumbnail generation, sharing, and Downloads export.
class PdfService {
  PdfService._();

  static final PdfService instance = PdfService._();

  Future<Directory> getScansDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docsDir.path, 'scans'));
    await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> getThumbnailsDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docsDir.path, 'thumbnails'));
    await dir.create(recursive: true);
    return dir;
  }

  /// Ensures `.pdf` extension and strips unsafe filesystem characters.
  String normalizePdfFileName(String rawName) {
    var sanitized = rawName.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (sanitized.isEmpty) {
      sanitized = 'Scan_${DateTime.now().millisecondsSinceEpoch}';
    }
    if (!sanitized.toLowerCase().endsWith('.pdf')) {
      sanitized = '$sanitized.pdf';
    }
    return sanitized;
  }

  /// Copies (or compresses) the temporary ML Kit PDF into permanent app storage and renders Page 1 PNG thumbnail.
  Future<PersistedPdfResult> savePdfAndThumbnail({
    required String sourcePdfPath,
    required String desiredFileName,
    PdfQuality quality = PdfQuality.medium,
  }) async {
    final scansDir = await getScansDirectory();
    final normalizedTitle = normalizePdfFileName(desiredFileName);
    final uniquePdf = await uniqueFilePath(scansDir.path, normalizedTitle);

    late File savedFile;
    if (quality != PdfQuality.high && Platform.isAndroid) {
      try {
        await PdfToolsService.instance.compressRaw(
          inputPath: sourcePdfPath,
          outputPath: uniquePdf,
          quality: quality,
        );
        savedFile = File(uniquePdf);
      } catch (_) {
        savedFile = await File(sourcePdfPath).copy(uniquePdf);
      }
    } else {
      savedFile = await File(sourcePdfPath).copy(uniquePdf);
    }

    final fileSizeBytes = await savedFile.length();
    final thumbPath = await createThumbnailForStoredPdf(pdfPath: savedFile.path);

    return PersistedPdfResult(
      title: p.basename(savedFile.path),
      filePath: savedFile.path,
      thumbnailPath: thumbPath,
      fileSizeBytes: fileSizeBytes,
    );
  }

  /// Creates a thumbnail inside the permanent thumbnails directory for [pdfPath],
  /// or copies [fallbackThumbPath] if provided and [pdfPath] is encrypted.
  Future<String> createThumbnailForStoredPdf({
    required String pdfPath,
    String? fallbackThumbPath,
  }) async {
    final thumbsDir = await getThumbnailsDirectory();
    final thumbFileName =
        '${p.basenameWithoutExtension(pdfPath)}_${DateTime.now().millisecondsSinceEpoch}.png';
    final thumbPath = p.join(thumbsDir.path, thumbFileName);

    if (fallbackThumbPath != null &&
        fallbackThumbPath.isNotEmpty &&
        await File(fallbackThumbPath).exists()) {
      await File(fallbackThumbPath).copy(thumbPath);
      return thumbPath;
    }

    try {
      await generateThumbnail(pdfPath: pdfPath, outputPngPath: thumbPath);
      return thumbPath;
    } catch (_) {
      return '';
    }
  }

  /// Renders Page 1 of [pdfPath] into a PNG image at [outputPngPath].
  Future<String> generateThumbnail({
    required String pdfPath,
    required String outputPngPath,
    double targetWidth = 360,
  }) async {
    PdfDocument? document;
    PdfPage? page;
    try {
      document = await PdfDocument.openFile(pdfPath);
      page = await document.getPage(1);

      final aspectRatio = page.height / page.width;
      final renderWidth = targetWidth;
      final renderHeight = (renderWidth * aspectRatio).clamp(120.0, 1200.0);

      final pageImage = await page.render(
        width: renderWidth,
        height: renderHeight,
        format: PdfPageImageFormat.png,
        backgroundColor: '#FFFFFF',
      );

      if (pageImage != null) {
        await File(outputPngPath).writeAsBytes(pageImage.bytes, flush: true);
      }
      return outputPngPath;
    } finally {
      await page?.close();
      await document?.close();
    }
  }

  /// Shares [doc] using the native share sheet.
  Future<void> sharePdf(
    ScannedDoc doc, {
    Rect? sharePositionOrigin,
  }) async {
    final file = File(doc.filePath);
    if (!await file.exists()) {
      throw const FileSystemException('PDF file could not be found on device.');
    }

    await Share.shareXFiles(
      [XFile(doc.filePath, mimeType: 'application/pdf', name: doc.title)],
      subject: doc.title,
      fileNameOverrides: [doc.title],
      sharePositionOrigin: sharePositionOrigin,
    );
  }

  /// Saves a copy of [doc] to the device Downloads directory.
  Future<String> saveToDownloads(ScannedDoc doc) async {
    final source = File(doc.filePath);
    if (!await source.exists()) {
      throw const FileSystemException('PDF file could not be found on device.');
    }

    final fileName = normalizePdfFileName(doc.title);

    if (Platform.isAndroid) {
      final publicDownloads = Directory('/storage/emulated/0/Download');
      try {
        if (await publicDownloads.exists()) {
          final destPath = await uniqueFilePath(publicDownloads.path, fileName);
          await source.copy(destPath);
          return destPath;
        }
      } catch (_) {
        // Fall back to app-scoped external downloads directory if public path is restricted.
      }

      final externalDownloads = await getExternalStorageDirectories(
        type: StorageDirectory.downloads,
      );
      if (externalDownloads != null && externalDownloads.isNotEmpty) {
        final dir = externalDownloads.first;
        await dir.create(recursive: true);
        final destPath = await uniqueFilePath(dir.path, fileName);
        await source.copy(destPath);
        return destPath;
      }
    }

    final downloadsDir =
        await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
    await downloadsDir.create(recursive: true);
    final destPath = await uniqueFilePath(downloadsDir.path, fileName);
    await source.copy(destPath);
    return destPath;
  }

  /// Deletes both the PDF file and its PNG thumbnail from local storage.
  Future<void> deleteLocalFiles(ScannedDoc doc) async {
    final pdfFile = File(doc.filePath);
    if (await pdfFile.exists()) {
      await pdfFile.delete();
    }
    if (doc.thumbnailPath.isNotEmpty) {
      final thumbFile = File(doc.thumbnailPath);
      if (await thumbFile.exists()) {
        await thumbFile.delete();
      }
    }
  }

  Future<String> uniqueFilePath(String directoryPath, String fileName) async {
    final base = p.basenameWithoutExtension(fileName);
    final ext = p.extension(fileName);
    var candidate = p.join(directoryPath, fileName);
    var counter = 1;

    while (await File(candidate).exists()) {
      candidate = p.join(directoryPath, '${base}_$counter$ext');
      counter++;
    }
    return candidate;
  }
}
