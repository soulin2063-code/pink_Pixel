import 'package:flutter/material.dart';

import '../core/env.dart';
import '../core/responsive.dart';
import '../core/strings_fr.dart';

class AppNavItem {
  const AppNavItem({
    required this.route,
    required this.label,
    required this.icon,
    this.selectedIcon,
  });

  final String route;
  final String label;
  final IconData icon;
  final IconData? selectedIcon;
}

class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.currentRoute,
    required this.navItems,
    required this.onNavigate,
    required this.body,
    this.userLabel,
    this.onSignOut,
    this.availableSpaces = const <String>[],
    this.selectedSpace,
    this.onSpaceChanged,
    this.floatingActionButton,
    this.actions = const <Widget>[],
  });

  final String title;
  final String currentRoute;
  final List<AppNavItem> navItems;
  final void Function(String route) onNavigate;
  final Widget body;
  final String? userLabel;
  final VoidCallback? onSignOut;
  final List<String> availableSpaces;
  final String? selectedSpace;
  final void Function(String? space)? onSpaceChanged;
  final Widget? floatingActionButton;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return ResponsiveBuilder(
      builder: (context, size, width) {
        final selectedIndex = _selectedIndex();

        switch (size) {
          case LayoutSize.compact:
            final barItems = navItems.length > 4
                ? navItems.sublist(0, 4)
                : navItems;
            final barIndex = selectedIndex < barItems.length
                ? selectedIndex
                : 0;
            return Scaffold(
              appBar: _buildAppBar(context, showMenuIcon: navItems.length > 4),
              drawer: navItems.length > 4
                  ? _buildDrawer(context, selectedIndex)
                  : null,
              body: SafeArea(child: body),
              floatingActionButton: floatingActionButton,
              bottomNavigationBar: barItems.length >= 2
                  ? NavigationBar(
                      key: const ValueKey('app_scaffold_bottom_bar'),
                      selectedIndex: barIndex,
                      onDestinationSelected: (idx) =>
                          onNavigate(barItems[idx].route),
                      destinations: barItems
                          .map(
                            (item) => NavigationDestination(
                              icon: Icon(item.icon),
                              selectedIcon: Icon(
                                item.selectedIcon ?? item.icon,
                              ),
                              label: item.label,
                            ),
                          )
                          .toList(growable: false),
                    )
                  : null,
            );

          case LayoutSize.medium:
            return Scaffold(
              appBar: _buildAppBar(context, showMenuIcon: false),
              floatingActionButton: floatingActionButton,
              body: SafeArea(
                child: Row(
                  children: [
                    if (navItems.isNotEmpty)
                      NavigationRail(
                        key: const ValueKey('app_scaffold_rail'),
                        selectedIndex: selectedIndex,
                        labelType: NavigationRailLabelType.all,
                        onDestinationSelected: (idx) =>
                            onNavigate(navItems[idx].route),
                        destinations: navItems
                            .map(
                              (item) => NavigationRailDestination(
                                icon: Icon(item.icon),
                                selectedIcon: Icon(
                                  item.selectedIcon ?? item.icon,
                                ),
                                label: Text(item.label),
                              ),
                            )
                            .toList(growable: false),
                      ),
                    if (navItems.isNotEmpty) const VerticalDivider(width: 1),
                    Expanded(child: body),
                  ],
                ),
              ),
            );

          case LayoutSize.expanded:
            return Scaffold(
              appBar: _buildAppBar(context, showMenuIcon: false),
              floatingActionButton: floatingActionButton,
              body: SafeArea(
                child: Row(
                  children: [
                    if (navItems.isNotEmpty)
                      SizedBox(
                        key: const ValueKey('app_scaffold_side_menu'),
                        width: 264,
                        child: _buildSideMenu(context, selectedIndex),
                      ),
                    if (navItems.isNotEmpty) const VerticalDivider(width: 1),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1200),
                          child: body,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
        }
      },
    );
  }

  int _selectedIndex() {
    final idx = navItems.indexWhere((e) => e.route == currentRoute);
    return idx >= 0 ? idx : 0;
  }

  AppBar _buildAppBar(BuildContext context, {required bool showMenuIcon}) {
    return AppBar(
      automaticallyImplyLeading: showMenuIcon,
      title: Row(
        children: [
          Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
          if (Env.isDemo) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 8,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                StringsFr.demoBadge,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        ...actions,
        if (availableSpaces.length > 1 && onSpaceChanged != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: PopupMenuButton<String>(
              tooltip: StringsFr.roleSwitcherLabel,
              icon: const Icon(Icons.switch_account_outlined),
              onSelected: onSpaceChanged,
              itemBuilder: (context) => availableSpaces
                  .map(
                    (sp) => PopupMenuItem<String>(
                      value: sp,
                      child: Row(
                        children: [
                          Icon(
                            sp == selectedSpace
                                ? Icons.check
                                : Icons.circle_outlined,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(sp),
                        ],
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
        if (onSignOut != null)
          IconButton(
            tooltip: StringsFr.signOut,
            icon: const Icon(Icons.logout),
            onPressed: onSignOut,
          ),
      ],
    );
  }

  Widget _buildDrawer(BuildContext context, int selectedIndex) {
    return Drawer(
      child: SafeArea(
        child: _buildSideMenu(context, selectedIndex, closeDrawerOnTap: true),
      ),
    );
  }

  Widget _buildSideMenu(
    BuildContext context,
    int selectedIndex, {
    bool closeDrawerOnTap = false,
  }) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (userLabel != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    StringsFr.signedInAs,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    userLabel!,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsetsDirectional.symmetric(
                vertical: 8,
                horizontal: 8,
              ),
              itemCount: navItems.length,
              itemBuilder: (context, index) {
                final item = navItems[index];
                final isSelected = index == selectedIndex;
                return Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 4),
                  child: ListTile(
                    selected: isSelected,
                    selectedTileColor: theme.colorScheme.primaryContainer,
                    selectedColor: theme.colorScheme.onPrimaryContainer,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    leading: Icon(
                      isSelected ? (item.selectedIcon ?? item.icon) : item.icon,
                    ),
                    title: Text(item.label),
                    onTap: () {
                      if (closeDrawerOnTap) {
                        Navigator.of(context).pop();
                      }
                      onNavigate(item.route);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
