import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../logic/buddy_logic.dart';
import '../logic/market_logic.dart';
import '../providers.dart';
import '../widgets/court_ui.dart' show fmtMoney;
import '../widgets/gear_ui.dart';
import '../widgets/person_menu.dart';
import 'public_screen.dart';

/// Gear market (js social.js _renderMarket): items listed for sale with scope "public". Search, type, price range, sort.
class MarketTab extends ConsumerStatefulWidget {
  const MarketTab({super.key});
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
    return ListView(padding: const EdgeInsets.all(12), children: [
      const CityFilter(),
      Text(t('marketHint'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 6),
      TextField(onChanged: (v) => setState(() => f = f.copyWith(q: v)), decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('marketSearch'), isDense: true)),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final x in [('', t('allTypes')), for (final k in ['racket', 'shoes', 'other']) (k, t('gearKind_$k'))])
            Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: Text(x.$2), selected: f.kind == x.$1, onSelected: (_) => setState(() => f = f.copyWith(kind: x.$1)))),
        ]),
      ),
      Row(children: [
        Expanded(child: TextField(keyboardType: TextInputType.number, onChanged: (v) => setState(() => f = f.copyWith(min: v)), decoration: InputDecoration(hintText: t('priceFrom'), isDense: true))),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('–')),
        Expanded(child: TextField(keyboardType: TextInputType.number, onChanged: (v) => setState(() => f = f.copyWith(max: v)), decoration: InputDecoration(hintText: t('priceTo'), isDense: true))),
        if (f.active) IconButton(onPressed: () => setState(() => f = const MarketFilter()), icon: const Icon(Icons.close), tooltip: t('clear')),
      ]),
      DropdownButtonFormField<String>(
        initialValue: f.sort,
        isDense: true,
        items: [for (final o in [('', 'marketSortNew'), ('priceAsc', 'marketSortLow'), ('priceDesc', 'marketSortHigh'), ('az', 'marketSortAz')]) DropdownMenuItem(value: o.$1, child: Text(t(o.$2)))],
        onChanged: (v) => setState(() => f = f.copyWith(sort: v ?? '')),
      ),
      if (async.isLoading && market.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      if (!async.isLoading && items.isEmpty) EmptyBox(t(market.isNotEmpty ? 'noMatch' : 'marketEmpty'), icon: Icons.sports_tennis),
      for (final g in items) _MarketCard(g, me: me),
      const SizedBox(height: 80),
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
    return GsCard(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GsImage(g.photo, size: 84, placeholder: g.kind == 'other' ? Icons.work_outline : Icons.sports_tennis),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700))),
              Text(g.salePrice != null ? fmtMoney(g.salePrice!, cur.symbol) : t('priceAsk'), style: TextStyle(fontWeight: FontWeight.w800, color: AppTokens.of(context).accent)),
            ]),
            Text('${t('gearKind_${g.kind}')}${g.brand.isEmpty ? '' : ' · ${g.brand}'}${(g.raw['saleCity'] as String?)?.isNotEmpty == true ? ' · ${t(City.i18nKey(g.raw['saleCity'] as String))}' : ''}', style: Theme.of(context).textTheme.bodySmall),
            if (listed != null) Text(t('postedAt', {'when': _when(listed)}), style: Theme.of(context).textTheme.bodySmall),
            if (g.note.isNotEmpty) Text(g.note),
            InkWell(onTap: () => context.push(Routes.userPath(g.uid)), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: u == null ? Text(seller) : PersonLine(g.uid, size: 24, suffix: g.uid == me ? t('you') : null))),
            Wrap(spacing: 8, children: [
              if (g.uid == me) ...[
                FilledButton(onPressed: () => markGearSold(context, ref, g), child: Text(t('markSold'))),
                OutlinedButton(onPressed: () => removeFromSale(context, ref, g), child: Text(t('removeSale'))),
              ] else ...[
                if (phone.isNotEmpty)
                  FilledButton(
                    onPressed: () => launchUrl(Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(t('marketAskText', {'item': g.name}))}'), mode: LaunchMode.externalApplication),
                    child: const Text('WhatsApp'),
                  ),
                OutlinedButton(onPressed: () => context.push(Routes.userPath(g.uid)), child: Text(t('viewSeller'))),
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
