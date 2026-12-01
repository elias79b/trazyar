import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_navigation.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_shell.dart';

class CompanyAdminScaffold extends StatelessWidget {
  const CompanyAdminScaffold({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final navigation = WorkspaceNavigation.companyAdmin;
    return WorkspaceShell(
      navigation: navigation,
      location: location,
      title: navigation.labelFor(location) ?? 'مدیر شرکت',
      body: child,
    );
  }
}
