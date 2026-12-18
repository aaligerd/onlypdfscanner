import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/scanned_doc.dart';
import '../services/pdf_tools_service.dart';
import '../theme/app_theme.dart';
import '../widgets/pdf_tool_flows.dart';

class MergePdfsScreen extends StatefulWidget {
  const MergePdfsScreen({super.key});

  @override
  State<MergePdfsScreen> createState() => _MergePdfsScreenState();
}

class _MergePdfsScreenState extends State<MergePdfsScreen> {
  final List<PdfSourceSelection> _selected = [];
  late final TextEditingController _nameController;
  bool _isMerging = false;

  @override
  void initState() {
    super.initState();
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    _nameController = TextEditingController(text: 'Merged_$stamp');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _addDocument() async {
    final picked = await pickPdfSourceSheet(
      context,
      title: 'Add PDF to Merge',
      onlyUnlocked: true,
    );
    if (picked == null || !mounted) return;
    if (picked.isLocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please unlock password-protected PDFs before merging.'),
        ),
      );
      return;
    }
    setState(() => _selected.add(picked));
  }

  Future<void> _mergeAndSave() async {
    if (_selected.length < 2 || _isMerging) return;
    setState(() => _isMerging = true);

    try {
      final doc = await PdfToolsService.instance.mergePdfs(
        inputPaths: _selected.map((e) => e.path).toList(),
        desiredFileName: _nameController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Merged into "${doc.title}" (${doc.pageCount} pages)',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Merge failed')),
      );
      setState(() => _isMerging = false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Merge failed: $e')),
      );
      setState(() => _isMerging = false);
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
          onPressed: _isMerging ? null : () => Navigator.of(context).pop(false),
          icon: const Icon(Icons.arrow_back, size: 22),
        ),
        titleSpacing: 4,
        title: const Text('Merge PDFs'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Output File Name',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 54,
                  child: TextField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      hintText: 'Merged_document',
                      suffixIcon: IconButton(
                        onPressed: () => _nameController.clear(),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Selected PDFs (${_selected.length})',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _isMerging ? null : _addDocument,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add PDF'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _selected.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.merge_type_rounded,
                            size: 40,
                            color: colors.textSecondary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Add at least 2 PDFs to merge them in order.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: _selected.length,
                    onReorderItem: (oldIndex, newIndex) {
                      setState(() {
                        final item = _selected.removeAt(oldIndex);
                        _selected.insert(newIndex, item);
                      });
                    },
                    itemBuilder: (context, index) {
                      final item = _selected[index];
                      return Container(
                        key: ValueKey('${item.path}_$index'),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.border),
                        ),
                        child: ListTile(
                          leading: Icon(
                            Icons.drag_handle_rounded,
                            color: colors.textSecondary,
                          ),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            '${item.pageCount} pages • ${ScannedDoc.formatFileSize(item.fileSizeBytes)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textSecondary,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: 'Remove',
                            onPressed: _isMerging
                                ? null
                                : () => setState(() => _selected.removeAt(index)),
                            icon: Icon(
                              Icons.close,
                              size: 18,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Container(
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: (_selected.length < 2 || _isMerging)
                        ? null
                        : _mergeAndSave,
                    child: _isMerging
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _selected.length < 2
                                ? 'Select at least 2 PDFs'
                                : 'Merge ${_selected.length} PDFs',
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
