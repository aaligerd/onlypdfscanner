import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

import '../models/scanned_doc.dart';
import '../services/analytics_service.dart';
import '../services/db_service.dart';
import '../services/pdf_service.dart';
import '../theme/app_theme.dart';
import '../widgets/doc_dialogs.dart';
import '../widgets/pdf_tool_flows.dart';

enum _ViewerMenuAction { lock, unlock, rename, delete }

class PdfViewerScreen extends StatefulWidget {
  const PdfViewerScreen({
    super.key,
    required this.document,
    this.viewFilePath,
  });

  final ScannedDoc document;

  /// Optional decrypted temporary file path used when previewing a locked PDF.
  final String? viewFilePath;

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  late ScannedDoc _doc;
  late PdfControllerPinch _pdfController;
  int _currentPage = 1;
  late int _totalPages;
  bool _hasChanges = false;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _doc = widget.document;
    _totalPages = _doc.pageCount > 0 ? _doc.pageCount : 1;
    final pathToRender = widget.viewFilePath ?? _doc.filePath;
    _pdfController = PdfControllerPinch(
      document: PdfDocument.openFile(pathToRender),
    );
  }

  @override
  void dispose() {
    _pdfController.dispose();
    final tempPath = widget.viewFilePath;
    if (tempPath != null && tempPath != _doc.filePath) {
      final tempFile = File(tempPath);
      if (tempFile.existsSync()) {
        tempFile.deleteSync();
      }
    }
    super.dispose();
  }

  Future<void> _shareDocument() async {
    try {
      await PdfService.instance.sharePdf(_doc);
      await AnalyticsService.instance.logPdfShared();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not share file: $e')),
      );
    }
  }

  Future<void> _saveToDownloads() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      await PdfService.instance.saveToDownloads(_doc);
      await AnalyticsService.instance.logPdfDownloaded();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved "${_doc.title}" to Downloads')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save to Downloads: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _handleMenuAction(_ViewerMenuAction action) async {
    switch (action) {
      case _ViewerMenuAction.lock:
        final created = await runLockPdfFlow(
          context,
          sourcePath: _doc.filePath,
          sourceTitle: _doc.title,
          fallbackThumbnailPath: _doc.thumbnailPath,
        );
        if (created != null && mounted) {
          setState(() => _hasChanges = true);
        }
      case _ViewerMenuAction.unlock:
        final created = await runUnlockPdfFlow(
          context,
          sourcePath: _doc.filePath,
          sourceTitle: _doc.title,
        );
        if (created != null && mounted) {
          setState(() => _hasChanges = true);
        }
      case _ViewerMenuAction.rename:
        if (_doc.id == null) return;
        final newTitle = await showRenameDocDialog(
          context,
          currentTitle: _doc.title,
        );
        if (newTitle == null || newTitle == _doc.title) return;
        await DbService.instance.renameDocument(_doc.id!, newTitle);
        if (!mounted) return;
        setState(() {
          _doc = _doc.copyWith(title: newTitle);
          _hasChanges = true;
        });
      case _ViewerMenuAction.delete:
        if (_doc.id == null) return;
        final confirmed = await showDeleteDocDialog(
          context,
          title: _doc.title,
        );
        if (!confirmed) return;
        await PdfService.instance.deleteLocalFiles(_doc);
        await DbService.instance.deleteDocument(_doc.id!);
        if (!mounted) return;
        Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_hasChanges);
      },
      child: Scaffold(
        backgroundColor: colors.viewerCanvas,
        appBar: AppBar(
          backgroundColor: colors.surface,
          foregroundColor: colors.textPrimary,
          leading: IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(_hasChanges),
            icon: const Icon(Icons.arrow_back, size: 22),
          ),
          titleSpacing: 4,
          title: Text(
            _doc.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.32,
              color: colors.textPrimary,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Share',
              onPressed: _shareDocument,
              icon: const Icon(Icons.share_outlined, size: 21),
            ),
            IconButton(
              tooltip: 'Save to Downloads',
              onPressed: _isExporting ? null : _saveToDownloads,
              icon: _isExporting
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.primary,
                      ),
                    )
                  : const Icon(Icons.file_download_outlined, size: 21),
            ),
            PopupMenuButton<_ViewerMenuAction>(
              tooltip: 'More options',
              icon: const Icon(Icons.more_vert, size: 21),
              onSelected: _handleMenuAction,
              itemBuilder: (context) => [
                if (!_doc.isLocked)
                  const PopupMenuItem(
                    value: _ViewerMenuAction.lock,
                    child: Row(
                      children: [
                        Icon(Icons.lock_outline_rounded, size: 18),
                        SizedBox(width: 10),
                        Text('Lock PDF'),
                      ],
                    ),
                  )
                else
                  const PopupMenuItem(
                    value: _ViewerMenuAction.unlock,
                    child: Row(
                      children: [
                        Icon(Icons.lock_open_rounded, size: 18),
                        SizedBox(width: 10),
                        Text('Unlock PDF'),
                      ],
                    ),
                  ),
                const PopupMenuItem(
                  value: _ViewerMenuAction.rename,
                  child: Row(
                    children: [
                      Icon(Icons.drive_file_rename_outline, size: 18),
                      SizedBox(width: 10),
                      Text('Rename'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: _ViewerMenuAction.delete,
                  child: Row(
                    children: [
                      Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: Color(0xFFDC2626),
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Delete',
                        style: TextStyle(color: Color(0xFFDC2626)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        body: Stack(
          children: [
            Container(
              color: colors.viewerCanvas,
              child: PdfViewPinch(
                controller: _pdfController,
                padding: 16,
                onDocumentLoaded: (doc) {
                  if (!mounted) return;
                  setState(() => _totalPages = doc.pagesCount);
                },
                onPageChanged: (page) {
                  if (!mounted) return;
                  setState(() => _currentPage = page);
                },
                builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
                  options: const DefaultBuilderOptions(),
                  documentLoaderBuilder: (_) => Center(
                    child: CircularProgressIndicator(color: colors.primary),
                  ),
                  pageLoaderBuilder: (_) => Center(
                    child: CircularProgressIndicator(color: colors.primary),
                  ),
                  errorBuilder: (_, error) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Unable to render PDF.\n$error',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.textSecondary),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 24,
              child: SafeArea(
                top: false,
                child: Center(
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: colors.pillOverlay.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(17),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$_currentPage / $_totalPages',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
