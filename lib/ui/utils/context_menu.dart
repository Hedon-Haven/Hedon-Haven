import 'package:material_ui/material_ui.dart';

import '/ui/utils/screen_size.dart';

typedef ContextMenuAction = ({IconData icon, String label, VoidCallback onTap});

/// Touch: bottom sheet on compact and medium, popup menu on large.
/// Mouse: always a popup menu at [position].
/// The menu closes before [ContextMenuAction.onTap] runs
void showContextMenu(
    BuildContext context, Offset position, List<ContextMenuAction> actions,
    {bool fromMouse = false, String? routeName}) {
  if (!fromMouse && context.screenSize != ScreenSize.large) {
    showModalBottomSheet(
        context: context,
        routeSettings: RouteSettings(name: routeName),
        builder: (context) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final action in actions)
                ListTile(
                    leading: Icon(action.icon),
                    title: Text(action.label),
                    onTap: () {
                      Navigator.pop(context);
                      action.onTap();
                    })
            ])));
  } else {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    showMenu(
        context: context,
        position: RelativeRect.fromRect(
            position & Size.zero, Offset.zero & overlay.size),
        items: [
          for (final action in actions)
            PopupMenuItem(
                onTap: action.onTap,
                child: Row(spacing: 12, children: [
                  Icon(action.icon),
                  Text(action.label),
                ]))
        ]);
  }
}
