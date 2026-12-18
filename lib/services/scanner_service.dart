import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';

/// Result returned from a completed ML Kit document scan.
class ScanResult {
  const ScanResult({
    required this.pdfPath,
    required this.pageCount,
  });

  final String pdfPath;
  final int pageCount;
}

/// Wrapper around `google_mlkit_document_scanner` configured for offline PDF scanning.
class ScannerService {
  ScannerService._();

  static final ScannerService instance = ScannerService._();

  /// Launches the ML Kit document scanner UI.
  /// Returns `null` if the user cancels or no PDF is produced.
  Future<ScanResult?> scanDocument() async {
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: {DocumentFormat.pdf},
        mode: ScannerMode.full,
        isGalleryImport: true,
        pageLimit: 20,
      ),
    );

    try {
      final result = await scanner.scanDocument();
      final pdf = result.pdf;
      if (pdf == null || pdf.uri.isEmpty) {
        return null;
      }

      final filePath = _normalizeUriToPath(pdf.uri);
      if (!await File(filePath).exists()) {
        return null;
      }

      return ScanResult(
        pdfPath: filePath,
        pageCount: pdf.pageCount > 0 ? pdf.pageCount : 1,
      );
    } on PlatformException catch (e) {
      // ML Kit returns a cancellation code when the user backs out of the camera flow.
      final code = e.code.toLowerCase();
      final msg = (e.message ?? '').toLowerCase();
      if (code.contains('cancel') || msg.contains('cancel')) {
        return null;
      }
      rethrow;
    } finally {
      await scanner.close();
    }
  }

  String _normalizeUriToPath(String uriString) {
    if (uriString.startsWith('file://')) {
      return Uri.parse(uriString).toFilePath();
    }
    return uriString;
  }
}
