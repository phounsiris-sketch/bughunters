import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../logic/stats_core.dart';
import '../logic/stats_helpers.dart';
import '../screens/stats_sheets.dart' show badgeProgress;
import '../state/providers.dart';

/// js _renderProfileTab (settings.js) + badgesHtml (stats.js): on my profile the Rating / Games / Win rate tiles and
/// every badge (earned and locked); on another player's page only the earned badges (js profile.js 567).
/// All numbers come from the shared StatsEngine and badgesFor, nothing is recalculated here.
class ProfileStats extends ConsumerWidget {
  const ProfileStats({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(groupsOnProvider)) return const SizedBox.shrink();
    final k = AppTokens.of(context);
    final mine = uid == ref.watch(currentUidProvider);
    final e = ref.watch(statsEngineProvider);
    final all = badgesFor(e, uid, ref.watch(currentSessionsProvider));
    final list = [for (final b in all) if (mine || b.earned) b];
    final got = list.where((b) => b.earned).length;

    Widget tile(String key, String v, String label) => Expanded(
          child: Container(
            key: ValueKey(key),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(vertical: Gs.s3),
            decoration: BoxDecoration(color: k.bg, borderRadius: BorderRadius.circular(Gs.rMd)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(v, maxLines: 1, style: TextStyle(color: k.text, fontSize: 20, fontWeight: FontWeight.w800)),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.small.copyWith(color: k.textMuted)),
            ]),
          ),
        );

    Widget badges() => Container(
          key: const ValueKey('profileBadges'),
          margin: EdgeInsets.only(top: mine ? Gs.s3 : 0, bottom: mine ? 0 : Gs.s3),
          padding: mine ? EdgeInsets.zero : const EdgeInsets.all(Gs.s3),
          decoration: mine ? null : BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              GsIcon('medal', size: 14, color: k.text),
              const SizedBox(width: 6),
              Text(context.t('badges'), style: GsText.cardTitle.copyWith(color: k.text)),
              const SizedBox(width: 6),
              Text('$got/${list.length}', key: const ValueKey('profileBadgeCount'), style: GsText.small.copyWith(color: k.textMuted)),
            ]),
            const SizedBox(height: Gs.s2),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              childAspectRatio: 2.1,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              children: [
                for (final b in list)
                  Container(
                    key: ValueKey('pfbadge-${b.key}'),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: b.earned ? k.primaryLight : k.border)),
                    child: Opacity(
                      opacity: b.earned ? 1 : 0.6,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                        Row(children: [
                          GsIcon(b.icon, size: 20, color: b.earned ? const Color(0xFFF59E0B) : k.textMuted),
                          const SizedBox(width: 8),
                          Expanded(child: Text(context.t('badge_${b.key}'), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontWeight: FontWeight.w700, fontSize: 13))),
                        ]),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(value: b.percent / 100, minHeight: 5, color: b.earned ? const Color(0xFFF59E0B) : k.accent, backgroundColor: k.border),
                        ),
                        const SizedBox(height: 4),
                        Text(badgeProgress(context, b), style: GsText.small.copyWith(color: k.textMuted)),
                      ]),
                    ),
                  ),
              ],
            ),
          ]),
        );

    if (!mine) return list.isEmpty ? const SizedBox.shrink() : badges();
    final sf = e.statsFor(uid, 'all');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        tile('pfTileRating', e.elo.ratingText(uid), context.t('homeRating')),
        tile('pfTileGames', '${sf.played}', context.t('gamesWord')),
        tile('pfTileWinRate', pct(sf.wins, sf.decided), context.t('homeWinRate')),
      ]),
      if (list.isNotEmpty) badges(),
    ]);
  }
}
