import 'package:flutter/material.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_navigation.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_shell.dart';

class ConsultantScaffold extends StatelessWidget {
  const ConsultantScaffold({
    super.key, required this.currentRoute, required this.title, required this.body,
  });
  final String currentRoute;
  final String title;
  final Widget body;

  @override
  Widget build(BuildContext context) => WorkspaceShell(
    navigation: WorkspaceNavigation.consultant,
    location: currentRoute,
    title: title,
    body: body,
  );
}
