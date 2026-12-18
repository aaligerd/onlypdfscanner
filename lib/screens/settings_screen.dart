import 'package:flutter/material.dart';

import '../services/analytics_service.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _showPlaceholderMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _pickQuality(BuildContext context) async {
    final prefs = AppPreferences.instance;
    final selected = await _showOptionSheet<PdfQuality>(
      context: context,
      title: 'Default PDF Quality',
      options: PdfQuality.values,
      currentValue: prefs.defaultQuality,
      labelBuilder: (q) => q.label,
      subtitleBuilder: (q) {
        switch (q) {
          case PdfQuality.high:
            return 'Maximum sharpness for archival documents';
          case PdfQuality.medium:
            return 'Balanced size and clarity for everyday scans';
          case PdfQuality.small:
            return 'Compact files for quick sharing';
        }
      },
    );
    if (selected != null) {
      await prefs.setDefaultQuality(selected);
      await AnalyticsService.instance.logPreferenceChanged(
        setting: 'default_quality',
        value: selected.name,
      );
    }
  }

  Future<void> _pickThemeMode(BuildContext context) async {
    final prefs = AppPreferences.instance;
    final selected = await _showOptionSheet<ThemeMode>(
      context: context,
      title: 'App Theme',
      options: const [ThemeMode.system, ThemeMode.light, ThemeMode.dark],
      currentValue: prefs.themeMode,
      labelBuilder: (mode) {
        switch (mode) {
          case ThemeMode.system:
            return 'System';
          case ThemeMode.light:
            return 'Light';
          case ThemeMode.dark:
            return 'Dark';
        }
      },
      subtitleBuilder: (mode) {
        switch (mode) {
          case ThemeMode.system:
            return 'Match your Android system appearance';
          case ThemeMode.light:
            return 'Clean high-contrast light surface';
          case ThemeMode.dark:
            return 'Low-glare dark workspace';
        }
      },
    );
    if (selected != null) {
      await prefs.setThemeMode(selected);
      await AnalyticsService.instance.logPreferenceChanged(
        setting: 'theme_mode',
        value: selected.name,
      );
    }
  }

  Future<void> _pickPageSize(BuildContext context) async {
    final prefs = AppPreferences.instance;
    final selected = await _showOptionSheet<PdfPageSize>(
      context: context,
      title: 'Default Page Size',
      options: PdfPageSize.values,
      currentValue: prefs.defaultPageSize,
      labelBuilder: (s) => s.label,
    );
    if (selected != null) {
      await prefs.setDefaultPageSize(selected);
    }
  }

  void _showPrivacyDialog(BuildContext context) {
    final colors = context.colors;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Privacy Policy'),
        content: Text(
          'OnlyPDF Scanner processes your documents 100% locally on your device.\n\n'
          'All document detection, cropping, PDF tools (compress, merge, split, lock, unlock), and file storage stay on this device and are never uploaded.\n\n'
          'Only anonymous app usage events, crash diagnostics (never filenames or document contents), and Google AdMob ads (for free users) use network connectivity.',
          style: TextStyle(color: colors.textSecondary, height: 1.45),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(88, 42)),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final prefs = AppPreferences.instance;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back, size: 22),
        ),
        titleSpacing: 4,
        title: const Text('Settings'),
      ),
      body: ListenableBuilder(
        listenable: prefs,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPreferencesCard(context, colors, prefs),
                const SizedBox(height: 20),
                _buildAboutCard(context, colors),
                const SizedBox(height: 20),
                _buildOfflineFooter(colors),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPreferencesCard(
    BuildContext context,
    AppColors colors,
    AppPreferences prefs,
  ) {
    return _SettingsGroupCard(
      title: 'Preferences',
      children: [
        _SettingsRow(
          icon: Icons.tune_rounded,
          title: 'Default PDF quality',
          subtitle: 'Used for new scans',
          trailingText: prefs.defaultQuality.label,
          showChevron: true,
          onTap: () => _pickQuality(context),
        ),
        _SettingsRow(
          icon: Icons.palette_outlined,
          title: 'App theme',
          subtitle: 'System, Light, or Dark appearance',
          trailingText: prefs.themeModeLabel,
          showChevron: true,
          onTap: () => _pickThemeMode(context),
        ),
        _SettingsRow(
          icon: Icons.description_outlined,
          title: 'Default page size',
          subtitle: 'Paper format for exports',
          trailingText: prefs.defaultPageSize.label,
          showChevron: true,
          onTap: () => _pickPageSize(context),
        ),
        _SettingsRow(
          icon: Icons.crop_free_rounded,
          title: 'Auto-crop',
          subtitle: 'Detect page edges automatically',
          trailingWidget: Switch.adaptive(
            value: prefs.autoCrop,
            activeTrackColor: colors.primary,
            onChanged: prefs.setAutoCrop,
          ),
          onTap: () => prefs.setAutoCrop(!prefs.autoCrop),
        ),
      ],
    );
  }

  Widget _buildAboutCard(BuildContext context, AppColors colors) {
    return _SettingsGroupCard(
      title: 'About',
      children: [
        _SettingsRow(
          icon: Icons.shield_outlined,
          title: 'Privacy Policy',
          subtitle: 'How OnlyPDF Scanner handles your scans',
          showChevron: true,
          onTap: () => _showPrivacyDialog(context),
        ),
        _SettingsRow(
          icon: Icons.star_outline_rounded,
          title: 'Rate on Play Store',
          subtitle: 'Enjoying OnlyPDF Scanner? Leave a review',
          showChevron: true,
          onTap: () => _showPlaceholderMessage(
            context,
            'Play Store listing link will be active after release.',
          ),
        ),
        const _SettingsRow(
          icon: Icons.info_outline_rounded,
          title: 'App version',
          trailingText: '1.0.0',
        ),
      ],
    );
  }

  Widget _buildOfflineFooter(AppColors colors) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.verified_user_outlined,
          size: 14,
          color: colors.textSecondary,
        ),
        const SizedBox(width: 6),
        Text(
          'Your scans stay on this device.',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: colors.textSecondary,
          ),
        ),
      ],
    );
  }

  Future<T?> _showOptionSheet<T>({
    required BuildContext context,
    required String title,
    required List<T> options,
    required T currentValue,
    required String Function(T) labelBuilder,
    String Function(T)? subtitleBuilder,
  }) {
    final colors = context.colors;

    return showModalBottomSheet<T>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                for (final option in options)
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    title: Text(
                      labelBuilder(option),
                      style: TextStyle(
                        fontWeight: option == currentValue
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: option == currentValue
                            ? colors.primary
                            : colors.textPrimary,
                      ),
                    ),
                    subtitle: subtitleBuilder != null
                        ? Text(
                            subtitleBuilder(option),
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textSecondary,
                            ),
                          )
                        : null,
                    trailing: option == currentValue
                        ? Icon(Icons.check_circle, color: colors.primary)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(option),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SettingsGroupCard extends StatelessWidget {
  const _SettingsGroupCard({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: colors.textPrimary,
              ),
            ),
          ),
          for (final child in children) ...[
            Divider(height: 1, thickness: 1, color: colors.border, indent: 14, endIndent: 14),
            child,
          ],
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.trailingWidget,
    this.showChevron = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final Widget? trailingWidget;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 64,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.surfaceSecondary,
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: 18,
                  color: colors.textMuted,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailingText != null) ...[
                const SizedBox(width: 8),
                Text(
                  trailingText!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                ),
              ],
              if (trailingWidget != null) ...[
                const SizedBox(width: 8),
                trailingWidget!,
              ],
              if (showChevron) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: colors.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
