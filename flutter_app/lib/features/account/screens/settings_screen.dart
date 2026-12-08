import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../data/auth_api.dart';
import '../logic/lock_logic.dart';
import '../slots.dart';
import '../state/account_prefs.dart';
import '../state/lock_controller.dart';
import '../widgets/gs_widgets.dart';
import 'groups_flow.dart';
import 'groups_screens.dart';

/// js ICON_LOOKS ids (the icon style picker)
const List<String> iconLooks = ['classic', '3d', 'clay', 'sticker', 'glass'];

/// Looks that can animate (js iconLookAnimates: 3d and glass)
bool iconLookAnimates(String id) => id == '3d' || id == 'glass';

/// The look in use: an old saved value ("solar") counts as classic
String normIconLook(String? v) => iconLooks.contains(v) ? v! : 'classic';

/// Id of the i18n name of a palette ("navy" -> palNavy)
String paletteNameKey(String id) => 'pal${id[0].toUpperCase()}${id.substring(1)}';

/// Route `settings`: group, language, theme, icon style, notifications and data, security, sign out (js _renderSettingsPage)
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const String appVersion = 'v288';

  Widget _fold(String title, String current, IconData icon, Widget body, {bool open = false}) {
    final tk = AppTokens.of(context);
    return GsCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: open,
          leading: Icon(icon, size: 18, color: tk.accent),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [Text(current, style: TextStyle(fontSize: 12, color: tk.textMuted)), const Icon(Icons.expand_more, size: 18)]),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [body],
        ),
      ),
    );
  }

  Widget _swatch(List<Color> cols, bool on) {
    final tk = AppTokens.of(context);
    return Stack(children: [
      ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(height: 34, child: Row(children: [for (final c in cols) Expanded(child: ColoredBox(color: c, child: const SizedBox.expand()))]))),
      if (on) Positioned(right: 4, top: 4, child: Container(decoration: BoxDecoration(color: tk.primary, shape: BoxShape.circle), padding: const EdgeInsets.all(2), child: const Icon(Icons.check, size: 11, color: Colors.white))),
    ]);
  }

  Widget _paletteOpt(String id, String nameKey, List<Color> sw, bool on, VoidCallback onTap) {
    final tk = AppTokens.of(context);
    return SizedBox(
      width: 100,
      child: GestureDetector(
        key: ValueKey('pal_$id'),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: tk.chipBg, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: on ? tk.primary : tk.border, width: on ? 2 : 1)),
          child: Column(children: [_swatch(sw, on), const SizedBox(height: 4), Text(t(nameKey), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600), textAlign: TextAlign.center)]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final choice = ref.watch(themeChoiceProvider);
    final theme = ref.read(themeChoiceProvider.notifier);
    final i18n = ref.watch(i18nProvider);
    final group = ref.watch(currentGroupProvider);
    final admin = isGroupAdminMe(ref);
    final prefs = ref.watch(accountPrefsProvider);
    final uid = ref.watch(currentUidProvider);
    final lock = ref.watch(lockControllerProvider);
    final lockAvail = ref.watch(lockAvailableProvider).value ?? false;
    final gid = ref.watch(currentGroupIdProvider);
    final members = gid == null ? const <MemberDoc>[] : (ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[]);
    final pending = members.where((m) => m.status == 'pending').length;
    final light = !choice.dark;
    final spOn = choice.dark && choice.special.isNotEmpty;
    final ids = light ? AppPalettes.lightIds : AppPalettes.darkIds;
    final curPal = light ? choice.paletteLight : choice.palette;
    final sub = uid == null ? null : prefs.subActive(uid);
    final subText = sub == null ? t('subNone') : t('subActiveDemo', {'plan': t(sub['plan'] == 'year' ? 'subYearly' : 'subMonthly')});
    final iconLook = normIconLook(choice.iconStyle);
    final canAnim = iconLookAnimates(iconLook);
    final spCur = spOn ? Specials.byId(choice.special) : null;

    return AccountPage(title: t('navSettings'), children: [
      GsCard(child: NavRow(icon: Icons.workspace_premium_outlined, title: t('subTitleShort'), hint: subText, onTap: () => gsToast(context, subText))),
      SectionTitle(t('secGroup')),
      GsCard(
        child: Column(children: [
          if (group != null) ...[
            NavRow(icon: Icons.groups_outlined, title: group.name, hint: t('switchGroupHint'), onTap: () => showGroupSwitcher(context)),
            NavRow(icon: Icons.settings_outlined, title: t('groupSettings'), hint: t('groupHubHint'), badge: admin ? pending : null, onTap: () => context.goNamed(Routes.groupSettings)),
          ] else ...[
            NavRow(icon: Icons.groups_outlined, title: t('yourGroups'), hint: t('createGroupHint'), onTap: () => context.goNamed(Routes.groups)),
          ],
        ]),
      ),
      SectionTitle(t('secApp')),
      GsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(Icons.language, size: 16, color: tk.accent), const SizedBox(width: 6), Text(t('language'), style: const TextStyle(fontWeight: FontWeight.w800))]),
          const SizedBox(height: 10),
          Seg<String>(options: const [('en', 'English'), ('la', 'ລາວ')], value: i18n.lang, onChanged: (v) => i18n.setLang(v)),
        ]),
      ),
      _fold(
        t('theme'),
        spCur != null ? t(spCur.nameKey) : t(paletteNameKey(curPal)),
        Icons.palette_outlined,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Seg<bool>(options: [(true, t('themeDark')), (false, t('themeLight'))], value: choice.dark, onChanged: (v) {
            if (v != choice.dark) theme.toggleMode();
          }),
          const SizedBox(height: 14),
          Text(t('lookStyle'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final id in ids)
              _paletteOpt(id, paletteNameKey(id), _swatchOf(AppPalettes.byId(id)!), !spOn && curPal == id, () => theme.setPalette(id)),
          ]),
          const SizedBox(height: 14),
          Text(t('lookSpecial'), style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(t('specialThemesHint'), style: TextStyle(fontSize: 12, color: tk.textMuted)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final sp in Specials.all) _paletteOpt('sp_${sp.id}', sp.nameKey, sp.swatches, spOn && choice.special == sp.id, () => theme.setSpecial(sp.id)),
          ]),
        ]),
        open: true,
      ),
      _fold(
        t('iconStyle'),
        t('iconLook_$iconLook'),
        Icons.apps_outlined,
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final id in iconLooks)
              GestureDetector(
                key: ValueKey('look_$id'),
                onTap: () => theme.setIconStyle(id),
                child: Container(
                  width: 100,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: tk.chipBg, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: iconLook == id ? tk.primary : tk.border, width: iconLook == id ? 2 : 1)),
                  child: Column(children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.dashboard_outlined, size: 20, color: tk.accent), Icon(Icons.leaderboard_outlined, size: 20, color: tk.accent), Icon(Icons.public, size: 20, color: tk.accent)]),
                    const SizedBox(height: 6),
                    Text(t('iconLook_$id'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
          ]),
          const SizedBox(height: 10),
          SwitchListTile(
            key: const ValueKey('iconAnim'),
            contentPadding: EdgeInsets.zero,
            title: Text(t('iconAnim'), style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(t(canAnim ? 'iconAnimHint' : 'iconAnimOnly'), style: const TextStyle(fontSize: 12)),
            value: canAnim && (ref.watch(sharedPrefsProvider).getBool('iconAnim') ?? false),
            onChanged: canAnim ? (v) async { await ref.read(sharedPrefsProvider).setBool('iconAnim', v); setState(() {}); } : null,
          ),
        ]),
      ),
      SectionTitle(t('secNotifData')),
      GsCard(
        child: Column(children: [
          AccountSlots.pushRows?.call(context) ?? const SlotPlaceholder('push'),
          if (group != null && admin && AccountSlots.reportsRow != null) AccountSlots.reportsRow!(context) ?? const SizedBox.shrink(),
          NavRow(icon: Icons.delete_outline, title: t('recentlyDeleted'), hint: t('recentlyDeletedHint'), onTap: () => context.goNamed(Routes.trash)),
        ]),
      ),
      if (ref.watch(isSuperAdminProvider) && gid != null) _MergeCard(gid: gid),
      if (lockAvail && uid != null) ...[
        SectionTitle(t('secSecurity')),
        GsCard(
          child: Column(children: [
            SwitchListTile(
              key: const ValueKey('lockToggle'),
              contentPadding: EdgeInsets.zero,
              secondary: Icon(Icons.lock_outline, color: tk.accent),
              title: Text(t('lockTitle'), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(t(lockApplies(lock.config, uid) ? 'lockOnHint' : 'lockHint'), style: const TextStyle(fontSize: 12)),
              value: lockApplies(lock.config, uid),
              onChanged: (v) => _toggleLock(uid, v),
            ),
            if (lockApplies(lock.config, uid)) ...[
              Align(alignment: Alignment.centerLeft, child: Text(t('lockAfter'), style: const TextStyle(fontWeight: FontWeight.w700))),
              const SizedBox(height: 6),
              Seg<int>(
                options: [for (final m in lockAfterChoices) (m, t(m == 0 ? 'lockEvery' : m == 5 ? 'lock5' : 'lock30'))],
                value: lock.config!.after,
                onChanged: (v) => ref.read(lockControllerProvider.notifier).setAfter(v),
              ),
            ],
          ]),
        ),
      ],
      const SizedBox(height: 8),
      GsButton(t('logout'), kind: 'danger', onPressed: () async {
        if (!await askYes(context, t('confirmSignOut'), yes: t('logout'))) return;
        await ref.read(authApiProvider).signOut();
      }),
      Padding(padding: const EdgeInsets.only(top: 12), child: Center(child: Text('Godsmash $appVersion', style: TextStyle(fontSize: 12, color: tk.textMuted)))),
    ]);
  }

  List<Color> _swatchOf(AppTokens p) => [p.bg, p.card, p.primary, p.accent];

  Future<void> _toggleLock(String uid, bool on) async {
    final ctl = ref.read(lockControllerProvider.notifier);
    if (on) {
      final err = await ctl.enable(uid, t('lockTitle'));
      if (!mounted) return;
      gsToast(context, err == null ? t('lockIsOn') : (err == 'cancelled' ? t('lockCancelled') : t('lockFailed')));
    } else {
      if (!await askYes(context, t('lockOffAsk'), yes: t('lockTurnOff'))) return;
      final err = await ctl.disable(t('lockTitle'));
      if (!mounted) return;
      gsToast(context, err == null ? t('lockIsOff') : '${err == 'cancelled' ? t('lockCancelled') : t('lockFailed')} ${t('lockOffHelp')}');
    }
  }
}

/// js _renderMergeCard (app owner): fold a manual player into my account
class _MergeCard extends ConsumerStatefulWidget {
  const _MergeCard({required this.gid});
  final String gid;
  @override
  ConsumerState<_MergeCard> createState() => _MergeCardState();
}

class _MergeCardState extends ConsumerState<_MergeCard> {
  String _pick = '';
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final manual = (ref.watch(usersProvider).value ?? const <UserDoc>[]).where((u) => u.manual && u.groupId == widget.gid).toList();
    if (manual.isEmpty) return const SizedBox.shrink();
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('mergeTitle'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(t('mergeHint'), style: TextStyle(fontSize: 12, color: tk.textMuted)),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: ValueKey('merge_$_pick'),
          initialValue: _pick.isEmpty ? null : _pick,
          isExpanded: true,
          hint: Text(t('mergePick')),
          items: [for (final u in manual) DropdownMenuItem(value: u.id, child: Text(u.name))],
          onChanged: (v) => setState(() => _pick = v ?? ''),
        ),
        const SizedBox(height: 10),
        GsButton(t('mergeButton'), kind: 'secondary', onPressed: () async {
          final m = manual.where((u) => u.id == _pick).toList();
          final me = ref.read(currentUidProvider);
          if (m.isEmpty || me == null) return gsToast(context, t('mergePick'));
          if (!await askYes(context, t('mergeConfirm', {'name': m.first.name}))) return;
          if (context.mounted) gsToast(context, t('loading'));
          try {
            await ref.read(accountServiceProvider).mergeManualPlayer(manual: m.first, me: me, gid: widget.gid, deletedBy: me);
            if (context.mounted) gsToast(context, t('mergeDone', {'name': m.first.name}));
          } catch (e) {
            if (context.mounted) gsToast(context, permError(e));
          }
        }),
      ]),
    );
  }
}
