import 'package:flutter/material.dart';

import '../services/ad_service.dart';
import '../theme/app_theme.dart';
import '../widgets/pdf_tool_flows.dart';
import 'merge_pdfs_screen.dart';
import 'settings_screen.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({
    super.key,
    required this.onLibraryChanged,
  });

  final VoidCallback onLibraryChanged;

  Future<void> _openSettings(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  Future<void> _handleCompress(BuildContext context) async {
    final source = await pickPdfSourceSheet(
      context,
      title: 'Select PDF to Compress',
      onlyUnlocked: true,
    );
    if (source == null || !context.mounted) return;
    if (source.isLocked) {
      _showLockedHint(context, 'Unlock this PDF before compressing.');
      return;
    }

    final created = await runCompressPdfFlow(
      context,
      sourcePath: source.path,
      sourceTitle: source.title,
      fileSizeBytes: source.fileSizeBytes,
    );
    if (created != null) {
      await _onToolFinished();
    }
  }

  Future<void> _handleMerge(BuildContext context) async {
    final merged = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const MergePdfsScreen()),
    );
    if (merged == true) {
      await _onToolFinished();
    }
  }

  Future<void> _handleSplit(BuildContext context) async {
    final source = await pickPdfSourceSheet(
      context,
      title: 'Select PDF to Split',
      onlyUnlocked: true,
    );
    if (source == null || !context.mounted) return;
    if (source.isLocked) {
      _showLockedHint(context, 'Unlock this PDF before splitting.');
      return;
    }

    final created = await runSplitPdfFlow(
      context,
      sourcePath: source.path,
      sourceTitle: source.title,
      pageCount: source.pageCount,
    );
    if (created != null && created.isNotEmpty) {
      await _onToolFinished();
    }
  }

  Future<void> _handleLock(BuildContext context) async {
    final source = await pickPdfSourceSheet(
      context,
      title: 'Select PDF to Lock',
      onlyUnlocked: true,
    );
    if (source == null || !context.mounted) return;
    if (source.isLocked) {
      _showLockedHint(context, 'This PDF is already password-protected.');
      return;
    }

    final created = await runLockPdfFlow(
      context,
      sourcePath: source.path,
      sourceTitle: source.title,
      fallbackThumbnailPath: source.thumbnailPath,
    );
    if (created != null) {
      await _onToolFinished();
    }
  }

  Future<void> _handleUnlock(BuildContext context) async {
    final source = await pickPdfSourceSheet(
      context,
      title: 'Select Locked PDF to Unlock',
      onlyLocked: true,
    );
    if (source == null || !context.mounted) return;
    if (!source.isLocked) {
      _showLockedHint(context, 'This PDF is not password-protected.');
      return;
    }

    final created = await runUnlockPdfFlow(
      context,
      sourcePath: source.path,
      sourceTitle: source.title,
    );
    if (created != null) {
      await _onToolFinished();
    }
  }

  Future<void> _onToolFinished() async {
    onLibraryChanged();
    await AdService.instance.showInterstitialIfReady();
  }

  void _showLockedHint(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            color: colors.background,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'PDF Tools',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.0,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                SizedBox(
                  width: 44,
                  height: 44,
                  child: IconButton(
                    tooltip: 'Settings',
                    onPressed: () => _openSettings(context),
                    icon: Icon(
                      Icons.settings_outlined,
                      size: 22,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceSecondary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          size: 16,
                          color: colors.offlineFg,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'All PDF tools run 100% offline on your device.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: colors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 12.0;
                      final cardWidth = (constraints.maxWidth - gap) / 2;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          _ToolCard(
                            width: cardWidth,
                            icon: Icons.compress_rounded,
                            iconColor: colors.primary,
                            title: 'Compress PDF',
                            subtitle: 'Reduce file size for sharing',
                            onTap: () => _handleCompress(context),
                          ),
                          _ToolCard(
                            width: cardWidth,
                            icon: Icons.merge_type_rounded,
                            iconColor: const Color(0xFF0284C7),
                            title: 'Merge PDFs',
                            subtitle: 'Combine multiple PDFs in order',
                            onTap: () => _handleMerge(context),
                          ),
                          _ToolCard(
                            width: cardWidth,
                            icon: Icons.call_split_rounded,
                            iconColor: const Color(0xFF7C3AED),
                            title: 'Split PDF',
                            subtitle: 'Extract pages or split all',
                            onTap: () => _handleSplit(context),
                          ),
                          _ToolCard(
                            width: cardWidth,
                            icon: Icons.lock_outline_rounded,
                            iconColor: const Color(0xFFD97706),
                            title: 'Lock PDF',
                            subtitle: 'Protect with a password',
                            onTap: () => _handleLock(context),
                          ),
                          _ToolCard(
                            width: cardWidth,
                            icon: Icons.lock_open_rounded,
                            iconColor: const Color(0xFF059669),
                            title: 'Unlock PDF',
                            subtitle: 'Remove password protection',
                            onTap: () => _handleUnlock(context),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.width,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final double width;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SizedBox(
      width: width,
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 20, color: iconColor),
                ),
                const SizedBox(height: 14),
                Text(
                  title,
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
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
