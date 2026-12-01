import 'package:flutter/material.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_navigation.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_shell.dart';

class AccountantScaffold extends StatelessWidget {
  const AccountantScaffold({
    super.key,
    required this.currentRoute,
    required this.title,
    required this.body,
    this.hrWorkspace = false,
  });
  final String currentRoute;
  final String title;
  final Widget body;
  final bool hrWorkspace;

  @override
  Widget build(BuildContext context) => WorkspaceShell(
    navigation:
        hrWorkspace ? WorkspaceNavigation.hr : WorkspaceNavigation.accountant,
    location:
        hrWorkspace
            ? currentRoute.replaceFirst('/accountant/payroll', '/hr')
            : currentRoute,
    title: title,
    body: body,
  );
}
