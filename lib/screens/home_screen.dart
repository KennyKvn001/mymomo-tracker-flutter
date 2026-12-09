import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../services/budget_store.dart';
import '../services/label_store.dart';
import '../services/money_store.dart';
import '../services/notice_store.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ledger.dart';
import 'budget_view.dart';
import 'home_view.dart';
import 'report_view.dart';
import 'send_money_sheet.dart';
import 'transactions.dart';

const _transactionsIndex = 1;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  final PageController _pageController = PageController();
  final MoneyStore _money = MoneyStore();
  final BudgetStore _budget = BudgetStore()..load();
  final NoticeStore _notices = NoticeStore()..load();
  final LabelStore _labels = LabelStore()..load();

  /// Screens opened from a tab (e.g. the report from the bell) are pushed
  /// here, so the nav stays on screen under them.
  final _tabs = GlobalKey<NavigatorState>();

  static const List<_NavItem> _navItems = [
    _NavItem(icon: LucideIcons.house, label: 'Home'),
    // "Activity" fits the dock; the screen itself is titled Transactions.
    _NavItem(icon: LucideIcons.arrowRightLeft, label: 'Activity'),
    _NavItem(icon: LucideIcons.target, label: 'Budget'),
    _NavItem(icon: LucideIcons.fileText, label: 'Report'),
  ];

  @override
  void initState() {
    super.initState();
    // After the SMS permission prompt, so two prompts never overlap.
    _money.load().whenComplete(startNotifications);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _money.dispose();
    _budget.dispose();
    _notices.dispose();
    _labels.dispose();
    super.dispose();
  }

  void _onItemTapped(int index) {
    // Any tab tap closes a screen opened inside the tabs first.
    _tabs.currentState?.popUntil((route) => route.isFirst);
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
    // Every screen has a dark background, so the status bar icons are light.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColors.paper,
        extendBody: true,
        // System back closes a screen opened inside the tabs before the app.
        body: NavigatorPopHandler<Object?>(
          onPopWithResult: (_) => _tabs.currentState?.maybePop(),
          child: Navigator(
            key: _tabs,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => _tabPages(),
            ),
          ),
        ),
        bottomNavigationBar: _NavBar(
          items: _navItems,
          selectedIndex: _selectedIndex,
          onSelect: _onItemTapped,
          onSend: () => showSendMoneySheet(context),
        ),
      ),
    );
  }

  Widget _tabPages() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // One backdrop for every tab; the pages are transparent.
        const GrainBackdrop(),
        PageView(
          controller: _pageController,
          // Taps only: a horizontal swipe would fight the charts and lists.
          physics: const NeverScrollableScrollPhysics(),
          onPageChanged: (i) => setState(() => _selectedIndex = i),
          children: [
            HomeView(
              store: _money,
              budget: _budget,
              notices: _notices,
              onOpenTransactions: () => _onItemTapped(_transactionsIndex),
            ),
            Transactions(store: _money, labels: _labels),
            BudgetView(store: _money, budget: _budget),
            ReportView(store: _money, notices: _notices, labels: _labels),
          ],
        ),
      ],
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  const _NavItem({required this.icon, required this.label});
}

/// Nav dock: a dark brick at the bottom holding every tab (icon over a caps
/// label, lavender when open) with a round purple Send button in the middle.
class _NavBar extends StatelessWidget {
  const _NavBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.onSend,
  });

  static const _sendSize = 52.0;

  final List<_NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final half = items.length ~/ 2;
    Widget tab(int index) => Expanded(
          child: _NavBarItem(
            item: items[index],
            isSelected: index == selectedIndex,
            onTap: () => onSelect(index),
          ),
        );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.card,
            // Lifts the dock off the bricks that scroll under it.
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              for (var i = 0; i < half; i++) tab(i),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _SendButton(size: _sendSize, onTap: onSend),
              ),
              for (var i = half; i < items.length; i++) tab(i),
            ],
          ),
        ),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({required this.size, required this.onTap});

  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Send money',
      child: Semantics(
        button: true,
        label: 'Send money',
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: size,
          child: Material(
            color: AppColors.fill,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: const Icon(
                LucideIcons.send,
                size: 22,
                color: AppColors.onFill,
              ),
            ),
          ),
        ),
      ),
    );
  }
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
    final color = isSelected ? AppColors.paper : AppColors.inkSoft;
    return Semantics(
      button: true,
      selected: isSelected,
      label: item.label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.accent : Colors.transparent,
            borderRadius: AppRadius.field,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(item.icon, size: 20, color: color),
              const SizedBox(height: 5),
              // Scales a label down instead of clipping it on narrow phones
              // or with large system text.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label.toUpperCase(),
                  maxLines: 1,
                  style: kCapsLabel.copyWith(
                    fontSize: 10,
                    letterSpacing: 0.6,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
