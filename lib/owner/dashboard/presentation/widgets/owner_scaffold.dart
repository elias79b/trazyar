import 'package:flutter/material.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_navigation.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_shell.dart';

class OwnerScaffold extends StatelessWidget {
  const OwnerScaffold({
    super.key, required this.currentRoute, required this.title, required this.body,
  });
  final String currentRoute;
  final String title;
  final Widget body;

  @override
  Widget build(BuildContext context) => WorkspaceShell(
    navigation: WorkspaceNavigation.owner,
    location: currentRoute,
    title: title,
    body: LayoutBuilder(builder: (context, constraints) {
      return SingleChildScrollView(
        padding: EdgeInsets.all(constraints.maxWidth < 600 ? 12 : 24),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: SizedBox(width: double.infinity, child: body),
        )),
      );
    }),
  );
}
