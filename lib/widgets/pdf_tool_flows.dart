import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/scanned_doc.dart';
import '../services/db_service.dart';
import '../services/pdf_tools_service.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';

/// Selected PDF input for any tool (either from SQLite Library or external device storage).
class PdfSourceSelection {
  const PdfSourceSelection({
    required this.path,
    required this.title,
    required this.fileSizeBytes,
    required this.pageCount,
    required this.isLocked,
    this.thumbnailPath,
  });

  final String path;
  final String title;
  final int fileSizeBytes;
  final int pageCount;
  final bool isLocked;
  final String? thumbnailPath;
}

/// Shows a bottom sheet to choose a PDF from the Library or external Device Storage.
Future<PdfSourceSelection?> pickPdfSourceSheet(
  BuildContext context, {
  required String title,
  bool onlyLocked = false,
  bool onlyUnlocked = false,
}) async {
  final allDocs = await DbService.instance.fetchDocuments();
  final docs = allDocs.where((doc) {
    if (onlyLocked && !doc.isLocked) return false;
    if (onlyUnlocked && doc.isLocked) return false;
    return File(doc.filePath).existsSync();
  }).toList();

  if (!context.mounted) return null;
  final colors = context.colors;

  return showModalBottomSheet<PdfSourceSelection>(
    context: context,
    backgroundColor: colors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.88,
          expand: false,
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.borderStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await _pickExternalPdf(sheetContext);
                      if (picked != null && sheetContext.mounted) {
                        Navigator.of(sheetContext).pop(picked);
                      }
                    },
                    icon: const Icon(Icons.folder_open_outlined, size: 20),
                    label: const Text('Browse Device Storage'),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Saved Documents',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: docs.isEmpty
                        ? Center(
                            child: Text(
                              onlyLocked
                                  ? 'No locked PDFs in your library yet.\nUse "Browse Device Storage" to pick an external locked PDF.'
                                  : onlyUnlocked
                                      ? 'No unlocked PDFs in your library yet.'
                                      : 'No saved PDFs yet.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.textSecondary,
                              ),
                            ),
                          )
                        : ListView.separated(
                            controller: scrollController,
                            itemCount: docs.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final doc = docs[index];
                              return ListTile(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: colors.border),
                                ),
                                leading: Icon(
                                  doc.isLocked
                                      ? Icons.lock_outline
                                      : Icons.picture_as_pdf_outlined,
                                  color: doc.isLocked
                                      ? const Color(0xFFD97706)
                                      : colors.primary,
                                ),
                                title: Text(
                                  doc.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  doc.formattedMetadata,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.textSecondary,
                                  ),
                                ),
                                onTap: () {
                                  Navigator.of(sheetContext).pop(
                                    PdfSourceSelection(
                                      path: doc.filePath,
                                      title: doc.title,
                                      fileSizeBytes: doc.fileSizeBytes,
                                      pageCount: doc.pageCount,
                                      isLocked: doc.isLocked,
                                      thumbnailPath: doc.thumbnailPath,
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}

Future<PdfSourceSelection?> _pickExternalPdf(BuildContext context) async {
  try {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    final file = result?.files.singleOrNull;
    final path = file?.path;
    if (path == null || path.isEmpty) return null;

    final info = await PdfToolsService.instance.getPdfInfo(path);
    return PdfSourceSelection(
      path: path,
      title: file!.name,
      fileSizeBytes: info.fileSizeBytes,
      pageCount: info.pageCount,
      isLocked: info.isEncrypted,
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not read PDF: $e')),
      );
    }
    return null;
  }
}

/// Prompts for a password, saves `<filename>_locked.pdf` as a new file, and keeps the original intact.
Future<ScannedDoc?> runLockPdfFlow(
  BuildContext context, {
  required String sourcePath,
  required String sourceTitle,
  String? fallbackThumbnailPath,
}) async {
  final password = await _showPasswordDialog(
    context,
    title: 'Lock PDF',
    subtitle: 'Saves a new password-protected copy and keeps the original intact.',
    confirmPassword: true,
    actionLabel: 'Lock PDF',
  );
  if (password == null || !context.mounted) return null;

  return _runWithProgress<ScannedDoc>(
    context,
    message: 'Encrypting PDF...',
    task: () => PdfToolsService.instance.lockPdf(
      sourcePath: sourcePath,
      sourceTitle: sourceTitle,
      password: password,
      fallbackThumbnailPath: fallbackThumbnailPath,
    ),
    onSuccessMessage: (doc) => 'Saved "${doc.title}"',
  );
}

/// Prompts for the current password, saves `<filename>_unlocked.pdf` as a new file, and keeps the original intact.
Future<ScannedDoc?> runUnlockPdfFlow(
  BuildContext context, {
  required String sourcePath,
  required String sourceTitle,
}) async {
  final password = await _showPasswordDialog(
    context,
    title: 'Unlock PDF',
    subtitle: 'Enter the PDF password to save an unlocked copy ("_unlocked.pdf").',
    confirmPassword: false,
    actionLabel: 'Unlock PDF',
  );
  if (password == null || !context.mounted) return null;

  return _runWithProgress<ScannedDoc>(
    context,
    message: 'Unlocking PDF...',
    task: () => PdfToolsService.instance.unlockPdf(
      sourcePath: sourcePath,
      sourceTitle: sourceTitle,
      password: password,
    ),
    onSuccessMessage: (doc) => 'Saved "${doc.title}"',
  );
}

/// Prompts for a password to temporarily open a locked PDF in the viewer.
Future<String?> promptUnlockForViewing(
  BuildContext context, {
  required String title,
}) {
  return _showPasswordDialog(
    context,
    title: 'Password Required',
    subtitle: 'Enter password to view "$title".',
    confirmPassword: false,
    actionLabel: 'Open',
  );
}

/// Lets the user choose compression quality and saves `<filename>_compressed.pdf`.
Future<ScannedDoc?> runCompressPdfFlow(
  BuildContext context, {
  required String sourcePath,
  required String sourceTitle,
  required int fileSizeBytes,
}) async {
  final colors = context.colors;
  var selected = AppPreferences.instance.defaultQuality;

  final chosen = await showModalBottomSheet<PdfQuality>(
    context: context,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setState) {
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.borderStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Compress PDF',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$sourceTitle • Original: ${ScannedDoc.formatFileSize(fileSizeBytes)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: colors.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      for (var i = 0; i < PdfQuality.values.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: _CompressQualityTile(
                            quality: PdfQuality.values[i],
                            selected: selected == PdfQuality.values[i],
                            onTap: () =>
                                setState(() => selected = PdfQuality.values[i]),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.of(sheetContext).pop(selected),
                    child: const Text('Compress & Save Copy'),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  if (chosen == null || !context.mounted) return null;

  return _runWithProgress<ScannedDoc>(
    context,
    message: 'Compressing PDF...',
    task: () => PdfToolsService.instance.compressPdf(
      sourcePath: sourcePath,
      sourceTitle: sourceTitle,
      quality: chosen,
    ),
    onSuccessMessage: (doc) =>
        'Saved "${doc.title}" (${ScannedDoc.formatFileSize(doc.fileSizeBytes)})',
  );
}

/// Lets the user split every page or extract a custom page range into new library PDF(s).
Future<List<ScannedDoc>?> runSplitPdfFlow(
  BuildContext context, {
  required String sourcePath,
  required String sourceTitle,
  required int pageCount,
}) async {
  final colors = context.colors;

  final config = await showModalBottomSheet<({bool splitAll, List<int> pages})>(
    context: context,
    backgroundColor: colors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _SplitPdfSheet(
      sourceTitle: sourceTitle,
      pageCount: pageCount,
    ),
  );

  if (config == null || !context.mounted) return null;

  return _runWithProgress<List<ScannedDoc>>(
    context,
    message: 'Splitting PDF...',
    task: () => PdfToolsService.instance.splitPdf(
      sourcePath: sourcePath,
      sourceTitle: sourceTitle,
      pages: config.splitAll ? null : config.pages,
      splitAll: config.splitAll,
    ),
    onSuccessMessage: (docs) => docs.length == 1
        ? 'Saved "${docs.first.title}"'
        : 'Created ${docs.length} split PDFs in Library',
  );
}

Future<String?> _showPasswordDialog(
  BuildContext context, {
  required String title,
  required String subtitle,
  required bool confirmPassword,
  required String actionLabel,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PasswordDialog(
      title: title,
      subtitle: subtitle,
      confirmPassword: confirmPassword,
      actionLabel: actionLabel,
    ),
  );
}

class _SplitPdfSheet extends StatefulWidget {
  const _SplitPdfSheet({
    required this.sourceTitle,
    required this.pageCount,
  });

  final String sourceTitle;
  final int pageCount;

  @override
  State<_SplitPdfSheet> createState() => _SplitPdfSheetState();
}

class _SplitPdfSheetState extends State<_SplitPdfSheet> {
  late final TextEditingController _rangeController;
  bool _splitAll = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _rangeController = TextEditingController(
      text: widget.pageCount > 1 ? '1-${widget.pageCount}' : '1',
    );
  }

  @override
  void dispose() {
    _rangeController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_splitAll) {
      Navigator.of(context).pop(
        (splitAll: true, pages: const <int>[]),
      );
      return;
    }
    final parsed = PdfToolsService.parsePageRanges(
      _rangeController.text,
      widget.pageCount,
    );
    if (parsed.isEmpty) {
      setState(
        () => _errorText =
            'Enter valid page numbers between 1 and ${widget.pageCount}',
      );
      return;
    }
    Navigator.of(context).pop(
      (splitAll: false, pages: parsed),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.borderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Split PDF',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.sourceTitle} • ${widget.pageCount} ${widget.pageCount == 1 ? 'page' : 'pages'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              _SplitOptionRow(
                selected: !_splitAll,
                title: 'Extract page range into 1 PDF',
                subtitle: 'Example: 1-3, 5',
                onTap: () => setState(() {
                  _splitAll = false;
                  _errorText = null;
                }),
              ),
              if (!_splitAll) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _rangeController,
                  decoration: InputDecoration(
                    hintText: 'e.g. 1-3, 5',
                    errorText: _errorText,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              _SplitOptionRow(
                selected: _splitAll,
                title: 'Split every page into separate PDFs',
                subtitle: 'Creates ${widget.pageCount} individual files',
                onTap: () => setState(() {
                  _splitAll = true;
                  _errorText = null;
                }),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _submit,
                child: const Text('Split & Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({
    required this.title,
    required this.subtitle,
    required this.confirmPassword,
    required this.actionLabel,
  });

  final String title;
  final String subtitle;
  final bool confirmPassword;
  final String actionLabel;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final TextEditingController _passController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  bool _obscurePass = true;
  bool _obscureConfirm = true;
  String? _errorText;

  @override
  void dispose() {
    _passController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    final pass = _passController.text;
    if (pass.isEmpty) {
      setState(() => _errorText = 'Password cannot be empty');
      return;
    }
    if (widget.confirmPassword && pass != _confirmController.text) {
      setState(() => _errorText = 'Passwords do not match');
      return;
    }
    Navigator.of(context).pop(pass);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.subtitle,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passController,
              obscureText: _obscurePass,
              autofocus: true,
              textInputAction: widget.confirmPassword
                  ? TextInputAction.next
                  : TextInputAction.done,
              onSubmitted: widget.confirmPassword ? null : (_) => _submit(),
              decoration: InputDecoration(
                hintText: 'Password',
                errorText: widget.confirmPassword ? null : _errorText,
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscurePass = !_obscurePass),
                  icon: Icon(
                    _obscurePass
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                ),
              ),
            ),
            if (widget.confirmPassword) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _confirmController,
                obscureText: _obscureConfirm,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  hintText: 'Confirm password',
                  errorText: _errorText,
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                    icon: Icon(
                      _obscureConfirm
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 42)),
          onPressed: _submit,
          child: Text(widget.actionLabel),
        ),
      ],
    );
  }
}

Future<T?> _runWithProgress<T>(
  BuildContext context, {
  required String message,
  required Future<T> Function() task,
  required String Function(T result) onSuccessMessage,
}) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 18),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );

  try {
    final result = await task();
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(onSuccessMessage(result))),
      );
    }
    return result;
  } on PlatformException catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      final msg = e.code == 'INVALID_PASSWORD'
          ? 'Incorrect password. Please try again.'
          : (e.message ?? 'PDF operation failed.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
    return null;
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF operation failed: $e')),
      );
    }
    return null;
  }
}

class _CompressQualityTile extends StatelessWidget {
  const _CompressQualityTile({
    required this.quality,
    required this.selected,
    required this.onTap,
  });

  final PdfQuality quality;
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
          height: 78,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                quality.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: selected ? colors.primaryDark : colors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                quality == PdfQuality.high
                    ? 'Crisp'
                    : quality == PdfQuality.medium
                        ? 'Balanced'
                        : 'Smallest',
                style: TextStyle(fontSize: 11, color: colors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SplitOptionRow extends StatelessWidget {
  const _SplitOptionRow({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 20,
              color: selected ? colors.primary : colors.textSecondary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
