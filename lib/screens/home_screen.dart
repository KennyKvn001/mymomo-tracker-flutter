import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../services/budget_store.dart';
import '../services/money_store.dart';
import '../theme/app_theme.dart';
import 'analytics_view.dart';
import 'budget_view.dart';
import 'expenses_view.dart';
import 'home_view.dart';

const _insightsIndex = 3;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  final PageController _pageController = PageController();
  final MoneyStore _money = MoneyStore()..load();
  final BudgetStore _budget = BudgetStore()..load();

  static const List<_NavItem> _navItems = [
    _NavItem(icon: LucideIcons.house, label: 'Home'),
    _NavItem(icon: LucideIcons.receipt, label: 'Expenses'),
    _NavItem(icon: LucideIcons.target, label: 'Budget'),
    _NavItem(icon: LucideIcons.chartColumn, label: 'Insights'),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    _money.dispose();
    _budget.dispose();
    super.dispose();
  }

  void _onItemTapped(int index) {
    if (index == _selectedIndex) return;
    final distance = (index - _selectedIndex).abs();
    setState(() {
      _selectedIndex = index;
    });
    _pageController.animateToPage(
      index,
      // Slightly longer when jumping across multiple tabs so the slide
      // still feels paced rather than blurred.
      duration: Duration(milliseconds: 320 + (distance - 1) * 60),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Every screen has a light background, so the status bar icons are dark.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColors.paper,
        extendBody: true,
        body: PageView(
          controller: _pageController,
          // Taps only: a horizontal swipe would fight the charts and lists.
          physics: const NeverScrollableScrollPhysics(),
          onPageChanged: (i) => setState(() => _selectedIndex = i),
          children: [
            HomeView(
              store: _money,
              onOpenInsights: () => _onItemTapped(_insightsIndex),
            ),
            ExpensesView(store: _money),
            BudgetView(store: _money, budget: _budget),
            AnalyticsView(store: _money),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.pill,
                border: Border.all(color: AppColors.line),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.ink.withValues(alpha: 0.06),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(_navItems.length, (index) {
                  final item = _navItems[index];
                  final isSelected = _selectedIndex == index;
                  return _NavBarItem(
                    item: item,
                    isSelected: isSelected,
                    onTap: () => _onItemTapped(index),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  const _NavItem({required this.icon, required this.label});
}

class _NavBarItem extends StatelessWidget {
  final _NavItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavBarItem({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: item.label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: isSelected ? 18 : 14,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.ink : Colors.transparent,
            borderRadius: AppRadius.pill,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                item.icon,
                size: 20,
                color: isSelected ? AppColors.accent : AppColors.inkSoft,
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: isSelected
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          item.label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.1,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
