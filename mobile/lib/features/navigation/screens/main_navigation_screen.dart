import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../bookmarks/screens/bookmarks_screen.dart';
import '../../home/screens/home_screen.dart';
import '../../matching/screens/matching_screen.dart';
import '../../profile/screens/profile_screen.dart';

/// SCR-09: Four-tab bottom navigation shell.
class MainNavigationScreen extends StatefulWidget {
  final int initialIndex;

  const MainNavigationScreen({super.key, this.initialIndex = 0});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  late int _currentIndex;
  late int _previousIndex;

  final List<Widget> _screens = const [
    HomeScreen(),
    MatchingScreen(),
    BookmarksScreen(),
    ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _previousIndex = widget.initialIndex;
  }

  @override
  Widget build(BuildContext context) {
    final movingForward = _currentIndex >= _previousIndex;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: List.generate(_screens.length, (i) {
          final isActive = i == _currentIndex;
          return IgnorePointer(
            ignoring: !isActive,
            child: TickerMode(
              enabled: isActive,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                curve: const Cubic(0.19, 1.0, 0.22, 1.0),
                opacity: isActive ? 1.0 : 0.0,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 300),
                  curve: const Cubic(0.19, 1.0, 0.22, 1.0),
                  offset: isActive
                      ? Offset.zero
                      : Offset(movingForward ? 0.08 : -0.08, 0.0),
                  child: _screens[i],
                ),
              ),
            ),
          );
        }),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          if (index == _currentIndex) return;
          setState(() {
            _previousIndex = _currentIndex;
            _currentIndex = index;
          });
        },
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.primaryLight,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.work_outline),
            selectedIcon: Icon(Icons.work, color: AppColors.primary),
            label: 'Jobs',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome, color: AppColors.primary),
            label: 'Matches',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_outline),
            selectedIcon: Icon(Icons.bookmark, color: AppColors.primary),
            label: 'Saved',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: AppColors.primary),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
