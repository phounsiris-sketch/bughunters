import 'package:material_ui/material_ui.dart';

/// Places in the account screens that other packages fill in at integration time (set them once in app_routes.dart).
/// An empty slot shows a named placeholder, so nothing is missing silently.
class AccountSlots {
  AccountSlots._();

  /// P6: story photos card of my profile (up to 5 photos). Args: uid, editable.
  static Widget Function(BuildContext, String uid, bool editable)? story;

  /// P6: gear card (rackets, shoes). Args: uid, editable.
  static Widget Function(BuildContext, String uid, bool editable)? gear;

  /// P6: health form on my profile (Health info tab)
  static WidgetBuilder? healthForm;

  /// P5: rating / games / win-rate tiles and badges on my profile and on a player's page. Arg: uid.
  static Widget Function(BuildContext, String uid)? statsTiles;

  /// P6: courts, restaurants and shuttle bodies of the group config tabs (tab id: courts, restaurants, shuttle)
  static Widget Function(BuildContext, String tab)? configTab;

  /// P6: push notification rows in Settings
  static WidgetBuilder? pushRows;

  /// P6: reports inbox row in Settings (admins). Return null when there is nothing to show.
  static Widget? Function(BuildContext)? reportsRow;

  /// P5: "share my card" button on my profile
  static Widget Function(BuildContext)? shareCard;

  /// P5: the other packages' per-player action menu on a player page (block / report): arg uid
  static Widget Function(BuildContext, String uid)? personMenu;
}

/// The placeholder shown while a slot is empty
class SlotPlaceholder extends StatelessWidget {
  const SlotPlaceholder(this.name, {super.key});
  final String name;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(border: Border.all(color: Colors.grey), borderRadius: BorderRadius.circular(12)),
        child: Text('[$name]', key: ValueKey('slot_$name')),
      );
}
