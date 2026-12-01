import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/application/workspace_providers.dart';
import 'brand_logo.dart';
import 'workspace_navigation.dart';

class WorkspaceShell extends ConsumerWidget {
  const WorkspaceShell({
    super.key,
    required this.navigation,
    required this.location,
    required this.title,
    required this.body,
    this.sidebar,
    this.actions = const [],
  });

  final WorkspaceNavigation navigation;
  final String location;
  final String title;
  final Widget body;
  final Widget? sidebar;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(workspacePreferencesProvider).valueOrNull;
    final unread =
        preferences?.showBadge == false
            ? 0
            : ref
                    .watch(workspaceNotificationsProvider)
                    .valueOrNull
                    ?.where((item) => item.isUnread(preferences?.readAt, preferences?.readIds ?? const {}))
                    .length ??
                0;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: LayoutBuilder(
        builder: (context, size) {
          final wide = size.maxWidth >= 1040;
          final menu =
              sidebar ??
              _WorkspaceMenu(
                navigation: navigation,
                location: location,
                inDrawer: !wide,
              );
          final top = AppBar(
            titleSpacing: wide ? 24 : 0,
            automaticallyImplyLeading: false,
            leading:
                wide
                    ? null
                    : Builder(
                      builder:
                          (context) => IconButton(
                            tooltip: 'باز کردن ناوبری',
                            onPressed: Scaffold.of(context).openDrawer,
                            icon: const Icon(Icons.menu_rounded),
                          ),
                    ),
            title: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            actions: [
              ...actions,
              IconButton(
                tooltip: unread == 0 ? 'اعلان‌ها' : '$unread اعلان خوانده‌نشده',
                onPressed: () => context.go('/notifications'),
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.notifications_none_rounded),
                ),
              ),
              IconButton(
                tooltip: 'حساب کاربری',
                onPressed: () => context.go('/account'),
                icon: const Icon(Icons.account_circle_outlined),
              ),
              const SizedBox(width: 8),
            ],
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1),
            ),
          );
          return Scaffold(
            appBar: wide ? null : top,
            drawer:
                wide
                    ? null
                    : Drawer(
                      width: math.min(300, size.maxWidth - 28),
                      child: SafeArea(child: menu),
                    ),
            body: SafeArea(
              top: wide,
              child:
                  wide
                      ? Row(
                        children: [
                          SizedBox(width: 250, child: menu),
                          const VerticalDivider(width: 1),
                          Expanded(
                            child: Column(
                              children: [
                                Material(child: top),
                                Expanded(
                                  child: LayoutBuilder(
                                    builder: (context, contentSize) {
                                      // صفحه‌های قدیمی هم عرض قابل استفادهٔ خودشان را دریافت می‌کنند.
                                      final media = MediaQuery.of(context);
                                      return MediaQuery(
                                        data: media.copyWith(
                                          size: Size(
                                            contentSize.maxWidth,
                                            media.size.height,
                                          ),
                                        ),
                                        child: body,
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                      : body,
            ),
          );
        },
      ),
    );
  }
}

class _WorkspaceMenu extends StatelessWidget {
  const _WorkspaceMenu({
    required this.navigation,
    required this.location,
    required this.inDrawer,
  });
  final WorkspaceNavigation navigation;
  final String location;
  final bool inDrawer;

  void _go(BuildContext context, String path) {
    if (inDrawer) Scaffold.of(context).closeDrawer();
    context.go(path);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFCFCFC),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 17, 16, 14),
            child: Row(
              children: [
                const BrandLogo(width: 82),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    navigation.label,
                    style: Theme.of(context).textTheme.labelLarge,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
              children: [
                for (final link in navigation.links)
                  if (link.children.isEmpty)
                    _tile(context, link)
                  else
                    ExpansionTile(
                      key: ValueKey('$location-${link.path}'),
                      shape: const Border(),
                      collapsedShape: const Border(),
                      initiallyExpanded: link.matches(location),
                      leading: Icon(link.icon, size: 20),
                      title: Text(link.label),
                      tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                      childrenPadding: const EdgeInsetsDirectional.only(
                        start: 10,
                      ),
                      children: [
                        for (final child in link.children)
                          _tile(context, child),
                      ],
                    ),
                const Divider(),
                _tile(
                  context,
                  const WorkspaceLink(
                    'اعلان‌ها',
                    Icons.notifications_none_rounded,
                    '/notifications',
                  ),
                ),
                _tile(
                  context,
                  const WorkspaceLink(
                    'حساب کاربری',
                    Icons.manage_accounts_outlined,
                    '/account',
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.logout_outlined),
            title: const Text('خروج از حساب'),
            onTap: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder:
                    (context) => AlertDialog(
                      title: const Text('خروج از حساب'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('انصراف'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('خروج'),
                        ),
                      ],
                    ),
              );
              if (confirmed != true || !context.mounted) return;
              try {
                await Supabase.instance.client.auth.signOut();
                if (context.mounted) _go(context, '/login');
              } catch (_) {
                if (context.mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('خروج انجام نشد. دوباره تلاش کنید.'),
                    ),
                  );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, WorkspaceLink link) {
    final selected = location == link.path;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: ListTile(
        dense: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        selected: selected,
        selectedTileColor: Brand.selected,
        selectedColor: Brand.navy,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        leading: Icon(link.icon, size: 20),
        title: Text(
          link.label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        onTap: () => _go(context, link.path),
      ),
    );
  }
}
