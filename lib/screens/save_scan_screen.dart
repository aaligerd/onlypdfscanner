import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/scanned_doc.dart';
import '../services/analytics_service.dart';
import '../services/db_service.dart';
import '../services/pdf_service.dart';
import '../services/preferences_service.dart';
import '../services/scanner_service.dart';
import '../theme/app_theme.dart';

class SaveScanScreen extends StatefulWidget {
  const SaveScanScreen({
    super.key,
    required this.scanResult,
  });

  final ScanResult scanResult;

  @override
  State<SaveScanScreen> createState() => _SaveScanScreenState();
}

class _SaveScanScreenState extends State<SaveScanScreen> {
  late final TextEditingController _nameController;
  late PdfQuality _selectedQuality;
  int _originalFileBytes = 0;
  String? _previewThumbPath;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _nameController = TextEditingController(text: 'Scan_$stamp');
    _selectedQuality = AppPreferences.instance.defaultQuality;
    _loadPreview();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadPreview() async {
    try {
      final file = File(widget.scanResult.pdfPath);
      final bytes = await file.exists() ? await file.length() : 0;
      final tempDir = await getTemporaryDirectory();
      final previewPath = p.join(
        tempDir.path,
        'preview_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await PdfService.instance.generateThumbnail(
        pdfPath: widget.scanResult.pdfPath,
        outputPngPath: previewPath,
        targetWidth: 420,
      );
      if (!mounted) return;
      setState(() {
        _originalFileBytes = bytes;
        _previewThumbPath = previewPath;
      });
    } catch (_) {
      if (!mounted) return;
      final file = File(widget.scanResult.pdfPath);
      final bytes = await file.exists() ? await file.length() : 0;
      if (!mounted) return;
      setState(() => _originalFileBytes = bytes);
    }
  }

  String _sizeLabelFor(PdfQuality quality) {
    if (_originalFileBytes <= 0) {
      return '--';
    }
    final bytes = (_originalFileBytes * quality.sizeFactor).round();
    return ScannedDoc.formatFileSize(bytes);
  }

  Future<void> _save({required bool andShare}) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      final persisted = await PdfService.instance.savePdfAndThumbnail(
        sourcePdfPath: widget.scanResult.pdfPath,
        desiredFileName: _nameController.text,
        quality: _selectedQuality,
      );

      final doc = ScannedDoc(
        title: persisted.title,
        filePath: persisted.filePath,
        thumbnailPath: persisted.thumbnailPath,
        pageCount: widget.scanResult.pageCount,
        fileSizeBytes: persisted.fileSizeBytes,
        createdAt: DateTime.now(),
      );

      final insertedId = await DbService.instance.insertDocument(doc);
      final savedDoc = doc.copyWith(id: insertedId);
      await AnalyticsService.instance.logPdfSaved(
        quality: _selectedQuality.name,
        pageCount: widget.scanResult.pageCount,
        shared: andShare,
      );

      if (andShare) {
        await PdfService.instance.sharePdf(savedDoc);
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save PDF: $e')),
      );
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          icon: const Icon(Icons.arrow_back, size: 22),
        ),
        titleSpacing: 4,
        title: const Text('Save Document'),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildPreviewWell(colors),
                  const SizedBox(height: 24),
                  _buildFileNameField(colors),
                  const SizedBox(height: 24),
                  _buildQualitySelector(colors),
                  const SizedBox(height: 24),
                  _buildLocalProcessingNote(colors),
                ],
              ),
            ),
          ),
          _buildBottomActions(colors),
        ],
      ),
    );
  }

  Widget _buildPreviewWell(AppColors colors) {
    final pages = widget.scanResult.pageCount;
    final pageLabel = pages == 1 ? '1 Page' : '$pages Pages';
    final hasPreview =
        _previewThumbPath != null && File(_previewThumbPath!).existsSync();

    return Container(
      height: 292,
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surfaceSecondary,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 15,
            top: 15,
            child: Text(
              'SCAN PREVIEW',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.4,
                color: colors.textSecondary,
              ),
            ),
          ),
          Positioned(
            right: 14,
            top: 13,
            child: Icon(
              Icons.crop_free,
              size: 18,
              color: colors.textSecondary,
            ),
          ),
          Center(
            child: SizedBox(
              width: 147,
              height: 196,
              child: Stack(
                children: [
                  if (pages > 1)
                    Positioned(
                      left: 7,
                      top: 6,
                      child: Container(
                        width: 140,
                        height: 190,
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(color: colors.borderStrong),
                        ),
                      ),
                    ),
                  Container(
                    width: 140,
                    height: 190,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: colors.borderStrong),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: hasPreview
                        ? Image.file(
                            File(_previewThumbPath!),
                            fit: BoxFit.cover,
                          )
                        : Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.primary,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 24,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                height: 29,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: colors.pillOverlay,
                  borderRadius: BorderRadius.circular(15),
                ),
                alignment: Alignment.center,
                child: Text(
                  pageLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileNameField(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'File Name',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 54,
          child: TextField(
            controller: _nameController,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: colors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'Enter PDF file name',
              suffixIcon: IconButton(
                tooltip: 'Clear file name',
                onPressed: () => _nameController.clear(),
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQualitySelector(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PDF Quality',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < PdfQuality.values.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _QualityOptionCard(
                  quality: PdfQuality.values[i],
                  sizeLabel: _sizeLabelFor(PdfQuality.values[i]),
                  selected: _selectedQuality == PdfQuality.values[i],
                  onTap: () => setState(
                    () => _selectedQuality = PdfQuality.values[i],
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildLocalProcessingNote(AppColors colors) {
    return Container(
      height: 42,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: colors.surfaceSecondary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_outline,
            size: 16,
            color: colors.textMuted,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'PDF compression runs on your device.',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions(AppColors colors) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isSaving ? null : () => _save(andShare: false),
                  child: const Text('Save'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _isSaving ? null : () => _save(andShare: true),
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Save & Share'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QualityOptionCard extends StatelessWidget {
  const _QualityOptionCard({
    required this.quality,
    required this.sizeLabel,
    required this.selected,
    required this.onTap,
  });

  final PdfQuality quality;
  final String sizeLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: selected ? colors.primaryTint : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? colors.primary : colors.border,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 99,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _RadioDot(selected: selected),
              const SizedBox(height: 6),
              Text(
                quality.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: selected ? colors.primaryDark : colors.textPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                sizeLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? colors.primary : colors.textSecondary,
          width: 2,
        ),
      ),
      alignment: Alignment.center,
      child: selected
          ? Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
              ),
            )
          : null,
    );
  }
}
