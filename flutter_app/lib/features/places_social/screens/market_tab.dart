import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/buddy_logic.dart';
import '../logic/market_logic.dart';
import '../providers.dart';
import '../widgets/court_ui.dart' show fmtMoney;
import '../widgets/gear_ui.dart';
import '../widgets/person_menu.dart';
import '../widgets/ps_ui.dart';
import 'public_screen.dart';

/// Gear market (js social.js _renderMarket): items listed for sale with scope "public". Search, type, price range, sort.
class MarketTab extends ConsumerStatefulWidget {
  const MarketTab({super.key, this.header});
  final Widget? header;
  @override
  ConsumerState<MarketTab> createState() => _MarketTabState();
}

class _MarketTabState extends ConsumerState<MarketTab> {
  MarketFilter f = const MarketFilter();

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUidProvider) ?? '';
    final meDoc = ref.watch(myUserDocProvider);
    final users = ref.watch(usersByIdProvider);
    final async = ref.watch(forSaleGearProvider);
    final city = ref.watch(publicCityProvider);
    final market = byListedDesc(async.value ?? const <GearDoc>[]);
    final items = marketItems(market, city: city, f: f, isBlocked: (u) => isBlockedPair(meDoc, u, users[u]));
    final tk = AppTokens.of(context);
    final field = GsText.input.copyWith(color: tk.text);
    return ListView(padding: kPagePad, children: [
      ?widget.header,
      const CityFilter(),
      Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Text(t('marketHint'), style: GsText.small.copyWith(fontSize: 13, color: tk.textMuted))),
      PsSearchField(hint: t('marketSearch'), onChanged: (v) => setState(() => f = f.copyWith(q: v))),
      GsChips(children: [
        for (final x in [('', t('allTypes')), for (final k in ['racket', 'shoes', 'other']) (k, t('gearKind_$k'))]) GsChip(x.$2, selected: f.kind == x.$1, onTap: () => setState(() => f = f.copyWith(kind: x.$1))),
      ]),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: GsInput(group: false, keyboardType: TextInputType.number, hint: t('priceFrom'), onChanged: (v) => setState(() => f = f.copyWith(min: v)))),
        Padding(padding: const EdgeInsets.fromLTRB(10, 12, 10, 0), child: Text('–', style: field)),
        Expanded(child: GsInput(group: false, keyboardType: TextInputType.number, hint: t('priceTo'), onChanged: (v) => setState(() => f = f.copyWith(max: v)))),
        if (f.active) Padding(padding: const EdgeInsets.only(left: 8), child: PsIconBtn('close', tooltip: t('clear'), onTap: () => setState(() => f = const MarketFilter()))),
      ]),
      const SizedBox(height: Gs.s3),
      PsSelect<String>(
        value: f.sort,
        items: {for (final o in [('', 'marketSortNew'), ('priceAsc', 'marketSortLow'), ('priceDesc', 'marketSortHigh'), ('az', 'marketSortAz')]) o.$1: t(o.$2)},
        onChanged: (v) => setState(() => f = f.copyWith(sort: v)),
      ),
      const SizedBox(height: Gs.s3),
      if (async.isLoading && market.isEmpty) const PsSpinner(),
      if (!async.isLoading && items.isEmpty) EmptyBox(t(market.isNotEmpty ? 'noMatch' : 'marketEmpty'), icon: 'shuttle'),
      for (final g in items) _MarketCard(g, me: me),
    ]);
  }
}

class _MarketCard extends ConsumerWidget {
  const _MarketCard(this.g, {required this.me});
  final GearDoc g;
  final String me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(usersByIdProvider)[g.uid];
    final gid = ref.watch(currentGroupIdProvider);
    final inGroup = gid != null && (ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[]).any((m) => m.uid == g.uid && m.isActive);
    final seller = (u != null && u.name.isNotEmpty) ? u.name : (g.raw['sellerName'] as String? ?? '?');
    final phone = u != null && u.phone.isNotEmpty && canSeeField(u, 'phone', me: me, inMyGroup: inGroup) ? u.phone.replaceAll(RegExp(r'\D'), '') : '';
    final cur = Currency.parse(g.saleCurrency);
    final listed = (g.raw['listedAt'] as num?)?.toInt();
    final tk = AppTokens.of(context);
    final small = GsText.small.copyWith(color: tk.textMuted);
    return GsCard(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GsImage(g.photo, size: 84, placeholder: g.kind == 'other' ? 'other' : 'shuttle'),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(g.name, style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text))),
              Text(g.salePrice != null ? fmtMoney(g.salePrice!, cur.symbol) : t('priceAsk'), style: GsText.body.copyWith(fontWeight: FontWeight.w800, color: tk.accentText(Theme.of(context).brightness))),
            ]),
            Text('${t('gearKind_${g.kind}')}${g.brand.isEmpty ? '' : ' · ${g.brand}'}${(g.raw['saleCity'] as String?)?.isNotEmpty == true ? ' · ${t(City.i18nKey(g.raw['saleCity'] as String))}' : ''}', style: small),
            if (listed != null) Text(t('postedAt', {'when': _when(listed)}), style: small),
            if (g.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(g.note, style: GsText.small.copyWith(fontSize: 13, color: tk.text))),
            Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: u == null ? Text(seller, style: GsText.body.copyWith(color: tk.text)) : PersonLine(g.uid, size: 24, suffix: g.uid == me ? t('you') : null, onTap: () => context.push(Routes.userPath(g.uid)))),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (g.uid == me) ...[
                GsButton(size: GsButtonSize.small, expand: false, label: t('markSold'), onPressed: () => markGearSold(context, ref, g)),
                GsButton(size: GsButtonSize.small, expand: false, kind: GsButtonKind.secondary, label: t('removeSale'), onPressed: () => removeFromSale(context, ref, g)),
              ] else ...[
                if (phone.isNotEmpty)
                  GsButton(
                    size: GsButtonSize.small,
                    expand: false,
                    kind: GsButtonKind.share,
                    label: 'WhatsApp',
                    onPressed: () => launchUrl(Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(t('marketAskText', {'item': g.name}))}'), mode: LaunchMode.externalApplication),
                  ),
                GsButton(size: GsButtonSize.small, expand: false, kind: GsButtonKind.secondary, label: t('viewSeller'), onPressed: () => context.push(Routes.userPath(g.uid))),
              ],
            ]),
          ]),
        ),
      ]),
    );
  }

  /// js _whenShort: "3 Dec" style
  static String _when(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.day}/${d.month}/${d.year}';
  }
}
