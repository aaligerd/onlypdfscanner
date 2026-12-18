import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../services/pdf_service.dart';
import '../theme/app_theme.dart';

/// Prompts the user to rename a PDF document and returns the normalized `.pdf` title,
/// or `null` if cancelled.
Future<String?> showRenameDocDialog(
  BuildContext context, {
  required String currentTitle,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _RenameDocDialog(currentTitle: currentTitle),
  );
}

class _RenameDocDialog extends StatefulWidget {
  const _RenameDocDialog({required this.currentTitle});

  final String currentTitle;

  @override
  State<_RenameDocDialog> createState() => _RenameDocDialogState();
}

class _RenameDocDialogState extends State<_RenameDocDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: p.basenameWithoutExtension(widget.currentTitle),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = 'File name cannot be empty');
      return;
    }
    Navigator.of(context).pop(
      PdfService.instance.normalizePdfFileName(trimmed),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename Document'),
      content: SingleChildScrollView(
        child: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: 'Enter file name',
            suffixText: '.pdf',
            errorText: _errorText,
          ),
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(88, 42),
          ),
          onPressed: _submit,
          child: const Text('Rename'),
        ),
      ],
    );
  }
}

/// Prompts the user for confirmation before permanently deleting a document from disk.
Future<bool> showDeleteDocDialog(
  BuildContext context, {
  required String title,
}) async {
  final colors = context.colors;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Delete Document?'),
        content: Text(
          '"$title" will be permanently deleted from this device. This action cannot be undone.',
          style: TextStyle(color: colors.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              minimumSize: const Size(88, 42),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      );
    },
  );

  return confirmed ?? false;
}
