import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/scanned_doc.dart';
import '../services/ad_service.dart';
import '../services/analytics_service.dart';
import '../services/db_service.dart';
import '../services/pdf_service.dart';
import '../services/pdf_tools_service.dart';
import '../services/scanner_service.dart';
import '../theme/app_theme.dart';
import '../widgets/doc_dialogs.dart';
import '../widgets/pdf_tool_flows.dart';
import 'pdf_viewer_screen.dart';
import 'save_scan_screen.dart';
import 'settings_screen.dart';

enum _DocMenuAction { share, compress, split, lock, unlock, rename, delete }

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.refreshSignal,
  });

  final ValueListenable<int>? refreshSignal;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<ScannedDoc> _docs = const [];
  bool _isLoading = true;
  bool _isScanning = false;

  @override
  void initState() {
    super.initState();
    widget.refreshSignal?.addListener(_onRefreshSignal);
    _loadDocuments();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      oldWidget.refreshSignal?.removeListener(_onRefreshSignal);
      widget.refreshSignal?.addListener(_onRefreshSignal);
    }
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_onRefreshSignal);
    _searchController.dispose();
    super.dispose();
  }

  void _onRefreshSignal() {
    _loadDocuments();
  }

  Future<void> _loadDocuments() async {
    try {
      final docs = await DbService.instance.fetchDocuments(
        query: _searchController.text,
      );
      if (!mounted) return;
      setState(() {
        _docs = docs;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _startScan() async {
    if (_isScanning) return;
    setState(() => _isScanning = true);

    try {
      final result = await ScannerService.instance.scanDocument();
      if (!mounted || result == null) return;
      await AnalyticsService.instance.logScanCompleted(
        pageCount: result.pageCount,
      );
      if (!mounted) return;

      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => SaveScanScreen(scanResult: result),
        ),
      );
      if (saved == true) {
        await _loadDocuments();
        await AdService.instance.showInterstitialIfReady();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to start scanner: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
  }

  Future<void> _openViewer(ScannedDoc doc) async {
    String? tempViewPath;
    if (doc.isLocked) {
      final password = await promptUnlockForViewing(context, title: doc.title);
      if (password == null || !mounted) return;
      try {
        tempViewPath = await PdfToolsService.instance.decryptTempCopyForViewing(
          encryptedPath: doc.filePath,
          password: password,
        );
      } on PlatformException catch (e) {
        if (!mounted) return;
        final msg = e.code == 'INVALID_PASSWORD'
            ? 'Incorrect password.'
            : (e.message ?? 'Unable to open locked PDF.');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        return;
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open locked PDF: $e')),
        );
        return;
      }
    }

    if (!mounted) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PdfViewerScreen(
          document: doc,
          viewFilePath: tempViewPath,
        ),
      ),
    );
    if (changed == true) {
      await _loadDocuments();
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const SettingsScreen(),
      ),
    );
  }

  Future<void> _handleDocAction(
    _DocMenuAction action,
    ScannedDoc doc,
  ) async {
    switch (action) {
      case _DocMenuAction.share:
        try {
          await PdfService.instance.sharePdf(doc);
          await AnalyticsService.instance.logPdfShared();
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not share file: $e')),
          );
        }
      case _DocMenuAction.compress:
        final created = await runCompressPdfFlow(
          context,
          sourcePath: doc.filePath,
          sourceTitle: doc.title,
          fileSizeBytes: doc.fileSizeBytes,
        );
        if (created != null) {
          await _loadDocuments();
        }
      case _DocMenuAction.split:
        final created = await runSplitPdfFlow(
          context,
          sourcePath: doc.filePath,
          sourceTitle: doc.title,
          pageCount: doc.pageCount,
        );
        if (created != null && created.isNotEmpty) {
          await _loadDocuments();
        }
      case _DocMenuAction.lock:
        final created = await runLockPdfFlow(
          context,
          sourcePath: doc.filePath,
          sourceTitle: doc.title,
          fallbackThumbnailPath: doc.thumbnailPath,
        );
        if (created != null) {
          await _loadDocuments();
        }
      case _DocMenuAction.unlock:
        final created = await runUnlockPdfFlow(
          context,
          sourcePath: doc.filePath,
          sourceTitle: doc.title,
        );
        if (created != null) {
          await _loadDocuments();
        }
      case _DocMenuAction.rename:
        if (doc.id == null) return;
        final newTitle = await showRenameDocDialog(
          context,
          currentTitle: doc.title,
        );
        if (newTitle == null || newTitle == doc.title) return;
        await DbService.instance.renameDocument(doc.id!, newTitle);
        await _loadDocuments();
      case _DocMenuAction.delete:
        if (doc.id == null) return;
        final confirmed = await showDeleteDocDialog(
          context,
          title: doc.title,
        );
        if (!confirmed) return;
        await PdfService.instance.deleteLocalFiles(doc);
        await DbService.instance.deleteDocument(doc.id!);
        await _loadDocuments();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasSearch = _searchController.text.trim().isNotEmpty;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          _buildTopBar(colors),
          Expanded(
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    children: [
                      _buildSearchField(colors, hasSearch),
                      const SizedBox(height: 24),
                      _buildCollectionHeader(colors),
                      const SizedBox(height: 12),
                      Expanded(
                        child: _isLoading
                            ? const Center(child: CircularProgressIndicator())
                            : _docs.isEmpty
                                ? _buildEmptyState(colors, hasSearch)
                                : RefreshIndicator(
                                    onRefresh: _loadDocuments,
                                    child: ListView.separated(
                                      padding:
                                          const EdgeInsets.only(bottom: 92),
                                      itemCount: _docs.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 12),
                                      itemBuilder: (context, index) =>
                                          _DocumentCard(
                                        doc: _docs[index],
                                        onTap: () => _openViewer(_docs[index]),
                                        onSelected: (action) =>
                                            _handleDocAction(
                                                action, _docs[index]),
                                      ),
                                    ),
                                  ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: FloatingActionButton.extended(
                    onPressed: _isScanning ? null : _startScan,
                    icon: _isScanning
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.camera_alt_outlined, size: 22),
                    label: Text(_isScanning ? 'Opening...' : 'Scan'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(AppColors colors) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: colors.background,
      child: Row(
        children: [
          Expanded(
            child: Text(
              'OnlyPDF Scanner',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -1.0,
                height: 1.25,
                color: colors.textPrimary,
              ),
            ),
          ),
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              tooltip: 'Settings',
              onPressed: _openSettings,
              icon: Icon(
                Icons.settings_outlined,
                size: 22,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField(AppColors colors, bool hasSearch) {
    return SizedBox(
      height: 54,
      child: TextField(
        controller: _searchController,
        onChanged: (_) {
          setState(() {});
          _loadDocuments();
        },
        textInputAction: TextInputAction.search,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          color: colors.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: 'Search documents...',
          prefixIcon: Icon(
            Icons.search,
            size: 22,
            color: colors.textSecondary,
          ),
          suffixIcon: hasSearch
              ? IconButton(
                  tooltip: 'Clear search',
                  onPressed: () {
                    _searchController.clear();
                    setState(() {});
                    _loadDocuments();
                  },
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildCollectionHeader(AppColors colors) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Text(
              'Documents',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.35,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(width: 9),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.surfaceSecondary,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(
                '${_docs.length}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: colors.offlineBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: colors.offlineFg,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Offline',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colors.offlineFg,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(AppColors colors, bool hasSearch) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 72, left: 24, right: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: colors.surfaceSecondary,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.border),
              ),
              child: Icon(
                hasSearch
                    ? Icons.search_off_rounded
                    : Icons.document_scanner_outlined,
                size: 32,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              hasSearch ? 'No matching documents' : 'No scanned PDFs yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasSearch
                  ? 'Try a different filename or clear the search filter.'
                  : 'Tap Scan below to capture a document offline on your device.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.doc,
    required this.onTap,
    required this.onSelected,
  });

  final ScannedDoc doc;
  final VoidCallback onTap;
  final ValueChanged<_DocMenuAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 88,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                _ThumbnailBox(
                  thumbnailPath: doc.thumbnailPath,
                  isLocked: doc.isLocked,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        doc.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        doc.formattedMetadata,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<_DocMenuAction>(
                  tooltip: 'More options',
                  icon: Icon(
                    Icons.more_vert,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                  onSelected: onSelected,
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: _DocMenuAction.share,
                      child: Row(
                        children: [
                          Icon(Icons.share_outlined, size: 18),
                          SizedBox(width: 10),
                          Text('Share'),
                        ],
                      ),
                    ),
                    if (!doc.isLocked) ...[
                      const PopupMenuItem(
                        value: _DocMenuAction.compress,
                        child: Row(
                          children: [
                            Icon(Icons.compress_rounded, size: 18),
                            SizedBox(width: 10),
                            Text('Compress PDF'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: _DocMenuAction.split,
                        child: Row(
                          children: [
                            Icon(Icons.call_split_rounded, size: 18),
                            SizedBox(width: 10),
                            Text('Split PDF'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: _DocMenuAction.lock,
                        child: Row(
                          children: [
                            Icon(Icons.lock_outline_rounded, size: 18),
                            SizedBox(width: 10),
                            Text('Lock PDF'),
                          ],
                        ),
                      ),
                    ] else
                      const PopupMenuItem(
                        value: _DocMenuAction.unlock,
                        child: Row(
                          children: [
                            Icon(Icons.lock_open_rounded, size: 18),
                            SizedBox(width: 10),
                            Text('Unlock PDF'),
                          ],
                        ),
                      ),
                    const PopupMenuItem(
                      value: _DocMenuAction.rename,
                      child: Row(
                        children: [
                          Icon(Icons.drive_file_rename_outline, size: 18),
                          SizedBox(width: 10),
                          Text('Rename'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: _DocMenuAction.delete,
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
          ),
        ),
      ),
    );
  }
}

class _ThumbnailBox extends StatelessWidget {
  const _ThumbnailBox({
    required this.thumbnailPath,
    required this.isLocked,
  });

  final String thumbnailPath;
  final bool isLocked;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasThumb =
        thumbnailPath.isNotEmpty && File(thumbnailPath).existsSync();

    return Stack(
      children: [
        Container(
          width: 48,
          height: 64,
          decoration: BoxDecoration(
            color: colors.surfaceSecondary,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: colors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: hasThumb
              ? Image.file(
                  File(thumbnailPath),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _fallbackPlaceholder(colors),
                )
              : _fallbackPlaceholder(colors),
        ),
        if (isLocked)
          Positioned(
            right: 3,
            bottom: 3,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: colors.pillOverlay.withValues(alpha: 0.88),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.lock_rounded,
                size: 11,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }

  Widget _fallbackPlaceholder(AppColors colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 11,
            decoration: BoxDecoration(
              color: colors.primaryTint,
              borderRadius: BorderRadius.circular(2),
            ),
            alignment: Alignment.center,
            child: Text(
              'PDF',
              style: TextStyle(
                fontSize: 5,
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ),
          const SizedBox(height: 6),
          _line(colors, 26),
          const SizedBox(height: 4),
          _line(colors, 20),
          const SizedBox(height: 4),
          _line(colors, 25),
          const SizedBox(height: 4),
          _line(colors, 17),
        ],
      ),
    );
  }

  Widget _line(AppColors colors, double width) {
    return Container(
      width: width,
      height: 1.5,
      decoration: BoxDecoration(
        color: colors.borderStrong,
        borderRadius: BorderRadius.circular(1),
      ),
    );
  }
}
