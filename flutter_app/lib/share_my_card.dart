/// "Share my card" on My profile (js openShareCard()): builds the player card from the shared stats engine
/// (statsEngineProvider, same scope as the Stats page) and opens the share sheet. Filled into AccountSlots.shareCard.
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/core.dart';
import 'core/ui/ui.dart';
import 'features/rank_home/logic/stats_core.dart' show statsScopes;
import 'features/rank_home/state/providers.dart';
import 'features/tournament/_contracts.dart' show tnImageProvider;
import 'features/tournament/my_card_player.dart';
import 'features/tournament/my_cards_base.dart';

Future<ui.Image?> _load(ImageProvider p) {
  final done = Completer<ui.Image?>();
  final stream = p.resolve(ImageConfiguration.empty);
  late ImageStreamListener l;
  l = ImageStreamListener((info, _) {
    if (!done.isCompleted) done.complete(info.image.clone());
    stream.removeListener(l);
  }, onError: (_, _) {
    if (!done.isCompleted) done.complete(null);
    stream.removeListener(l);
  });
  stream.addListener(l);
  return done.future.timeout(const Duration(seconds: 6), onTimeout: () => null);
}

/// js shareCardData: every number comes from the stats engine
Future<PlayerCard> buildPlayerCard(WidgetRef ref, String uid) async {
  final e = ref.read(statsEngineProvider);
  final scope = ref.read(statsScopeProvider);
  final users = ref.read(usersByIdProvider);
  final me = users[uid];
  final sf = e.statsFor(uid, scope);
  final bp = e.bestPartnerOf(uid, scope);
  final tr = e.ratingTrend(uid, scope);
  final nameOf = ref.read(userNameProvider);
  ui.Image? avatar;
  final url = me?.avatarUrl;
  if (url != null && url.isNotEmpty) {
    final prov = await ref.read(tnImageProvider(url).future);
    if (prov != null) avatar = await _load(prov);
  }
  final scopeKey = statsScopes.firstWhere((s) => s.$1 == scope, orElse: () => statsScopes.first).$2;
  return PlayerCard(
    name: nameOf(uid),
    level: me?.selfLevel?.short ?? '',
    rank: e.rankOf(uid, scope),
    rating: e.elo.ratingText(uid),
    winRate: sf.winRate,
    played: sf.played,
    streak: sf.streakNow,
    partner: bp == null ? null : PlayerCardPartner(name: nameOf(bp.uid), n: bp.n, ratePct: (bp.rate * 100).round()),
    trend: tr != null && tr.vals.length > 2 ? tr.vals : null,
    form: [for (final g in e.formStrip(uid, 5)) g.won],
    period: t(scopeKey),
    group: ref.read(currentGroupProvider)?.name ?? '',
    avatar: avatar,
  );
}

/// Build my card and open the share sheet (web openShareCard)
Future<void> openMyCardSheet(BuildContext context, WidgetRef ref) async {
  final uid = ref.read(currentUidProvider);
  if (uid == null) return;
  final card = await buildPlayerCard(ref, uid);
  if (!context.mounted) return;
  await showMyCardSheet(context, ref, card);
}

/// The share icon beside my name on My profile
class ShareMyCardButton extends ConsumerWidget {
  const ShareMyCardButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUidProvider);
    if (uid == null) return const SizedBox.shrink();
    final tk = AppTokens.of(context);
    return IconButton(
      key: const ValueKey('profileShareCard'),
      tooltip: t('shareMyCard'),
      onPressed: () async {
        final card = await buildPlayerCard(ref, uid);
        if (!context.mounted) return;
        await showMyCardSheet(context, ref, card);
      },
      icon: GsIcon('shareOut', size: 20, color: tk.text),
    );
  }
}
