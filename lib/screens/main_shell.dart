import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/ad_banner_slot.dart';
import 'home_screen.dart';
import 'tools_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;
  final ValueNotifier<int> _libraryRefreshSignal = ValueNotifier<int>(0);

  @override
  void dispose() {
    _libraryRefreshSignal.dispose();
    super.dispose();
  }

  void _notifyLibraryChanged() {
    _libraryRefreshSignal.value++;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.background,
      body: IndexedStack(
        index: _currentIndex,
        children: [
          HomeScreen(refreshSignal: _libraryRefreshSignal),
          ToolsScreen(onLibraryChanged: _notifyLibraryChanged),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AdBannerSlot(),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: NavigationBar(
              selectedIndex: _currentIndex,
              backgroundColor: colors.surface,
              indicatorColor: colors.primaryTint,
              height: 68,
              onDestinationSelected: (index) {
                setState(() => _currentIndex = index);
                if (index == 0) {
                  _notifyLibraryChanged();
                }
              },
              destinations: [
                NavigationDestination(
                  icon: Icon(
                    Icons.folder_copy_outlined,
                    color: colors.textSecondary,
                  ),
                  selectedIcon: Icon(
                    Icons.folder_copy_rounded,
                    color: colors.primary,
                  ),
                  label: 'Library',
                ),
                NavigationDestination(
                  icon: Icon(
                    Icons.handyman_outlined,
                    color: colors.textSecondary,
                  ),
                  selectedIcon: Icon(
                    Icons.handyman_rounded,
                    color: colors.primary,
                  ),
                  label: 'Tools',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
