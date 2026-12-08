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
import '../../../core/ui/ui.dart';
import '../widgets/account_widgets.dart';
import 'groups_flow.dart';
import 'groups_screens.dart';

/// js ICON_LOOKS ids (the icon style picker): core/ui `kGsIconLooks`
const List<String> iconLooks = kGsIconLooks;

/// Looks that can animate (js iconLookAnimates: 3d and glass)
bool iconLookAnimates(String id) => id == '3d' || id == 'glass';

/// The look in use: core `gsIconLook` (unset or an old "solar" value = "3d", the web default)
String normIconLook(String? v) => gsIconLook(v);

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

    return AccountPage(title: t('navSettings'), icon: 'settings', children: [
      NavCard(rows: [NavRow(icon: 'medal', title: t('subTitleShort'), hint: subText, onTap: () => gsToast(context, subText))]),
      SettingsSection(t('secGroup')),
      NavCard(rows: [
        if (group != null) ...[
          NavRow(icon: 'users', title: group.name, hint: t('switchGroupHint'), onTap: () => showGroupSwitcher(context)),
          NavRow(icon: 'settings', title: t('groupSettings'), hint: t('groupHubHint'), badge: admin ? pending : null, onTap: () => context.goNamed(Routes.groupSettings)),
        ] else
          NavRow(icon: 'users', title: t('yourGroups'), hint: t('createGroupHint'), onTap: () => context.goNamed(Routes.groups)),
      ]),
      SettingsSection(t('secApp')),
      TitledCard(
        icon: 'globe',
        title: t('language'),
        child: GsSegmented<String>(options: const {'en': 'English', 'la': 'ລາວ'}, value: i18n.lang, onChanged: (v) => i18n.setLang(v)),
      ),
      SetFold(
        title: t('theme'),
        value: spCur != null ? t(spCur.nameKey) : t(paletteNameKey(curPal)),
        icon: 'other',
        open: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GsSegmented<bool>(options: {true: t('themeDark'), false: t('themeLight')}, value: choice.dark, onChanged: (v) {
            if (v != choice.dark) theme.toggleMode();
          }),
          const SizedBox(height: Gs.groupGap),
          Text(t('lookStyle'), style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
          const SizedBox(height: Gs.s2),
          EvenGrid(cols: 5, children: [
            for (final id in ids)
              PaletteOption(key: ValueKey('pal_$id'), name: t(paletteNameKey(id)), colors: _swatchOf(AppPalettes.byId(id)!), active: !spOn && curPal == id, onTap: () => theme.setPalette(id)),
          ]),
          const SizedBox(height: Gs.groupGap),
          Text(t('lookSpecial'), style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
          Text(t('specialThemesHint'), style: GsText.small.copyWith(color: tk.textMuted)),
          const SizedBox(height: Gs.s2),
          EvenGrid(cols: 5, children: [
            for (final sp in Specials.all)
              PaletteOption(key: ValueKey('pal_sp_${sp.id}'), name: t(sp.nameKey), colors: sp.swatches, active: spOn && choice.special == sp.id, onTap: () => theme.setSpecial(sp.id)),
          ]),
        ]),
      ),
      SetFold(
        title: t('iconStyle'),
        value: t('iconLook_$iconLook'),
        icon: 'other',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          EvenGrid(cols: 2, gap: Gs.s2, children: [
            for (final id in iconLooks)
              GsPressable(
                key: ValueKey('look_$id'),
                onTap: () => theme.setIconStyle(id),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: tk.surface,
                    borderRadius: BorderRadius.circular(Gs.rMd),
                    border: Border.all(color: iconLook == id ? tk.primaryLight : tk.border, width: Gs.bwStrong),
                    boxShadow: iconLook == id ? [BoxShadow(color: tk.accent.withValues(alpha: .25), spreadRadius: 2)] : null,
                  ),
                  child: Column(children: [
                    // the preview draws the look's own glyphs (classic = plain Solar, the others on their plate)
                    SizedBox(
                      height: 38,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (final g in const ['dashboard', 'ranking', 'globe'])
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: gsPlateOfLook(id) == null ? GsIcon(g, size: 22, color: tk.accent) : GsPlateIcon(g, size: 20, style: gsPlateOfLook(id)!),
                          ),
                      ]),
                    ),
                    const SizedBox(height: 6),
                    Text(t('iconLook_$id'), style: GsText.small.copyWith(fontWeight: FontWeight.w600, color: tk.text)),
                  ]),
                ),
              ),
          ]),
          ToggleRow(
            boxed: true,
            toggleKey: const ValueKey('iconAnim'),
            title: t('iconAnim'),
            hint: t(canAnim ? 'iconAnimHint' : 'iconAnimOnly'),
            value: canAnim && (ref.watch(sharedPrefsProvider).getBool('iconAnim') ?? false),
            onChanged: canAnim ? (v) async { await ref.read(sharedPrefsProvider).setBool('iconAnim', v); setState(() {}); } : null,
          ),
        ]),
      ),
      SettingsSection(t('secNotifData')),
      GsCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: Column(children: [
          AccountSlots.pushRows?.call(context) ?? const SlotPlaceholder('push'),
          if (group != null && admin && AccountSlots.reportsRow != null) AccountSlots.reportsRow!(context) ?? const SizedBox.shrink(),
          NavRow(last: true, icon: 'trash', title: t('recentlyDeleted'), hint: t('recentlyDeletedHint'), onTap: () => context.goNamed(Routes.trash)),
        ]),
      ),
      if (ref.watch(isSuperAdminProvider) && gid != null) _MergeCard(gid: gid),
      if (lockAvail && uid != null) ...[
        SettingsSection(t('secSecurity')),
        GsCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ToggleRow(
              toggleKey: const ValueKey('lockToggle'),
              icon: 'lock',
              title: t('lockTitle'),
              hint: t(lockApplies(lock.config, uid) ? 'lockOnHint' : 'lockHint'),
              value: lockApplies(lock.config, uid),
              onChanged: (v) => _toggleLock(uid, v),
            ),
            if (lockApplies(lock.config, uid)) ...[
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t('lockAfter'), style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text))),
              Padding(
                padding: const EdgeInsets.only(bottom: Gs.s3),
                child: GsSegmented<int>(
                  options: {for (final m in lockAfterChoices) m: t(m == 0 ? 'lockEvery' : m == 5 ? 'lock5' : 'lock30')},
                  value: lock.config!.after,
                  onChanged: (v) => ref.read(lockControllerProvider.notifier).setAfter(v),
                ),
              ),
            ],
          ]),
        ),
      ],
      const SizedBox(height: Gs.s2),
      GsButton(label: t('logout'), kind: GsButtonKind.danger, onPressed: () async {
        if (!await askYes(context, t('confirmSignOut'), yes: t('logout'))) return;
        await ref.read(authApiProvider).signOut();
      }),
      Padding(padding: const EdgeInsets.only(top: Gs.s3), child: Center(child: Text('Godsmash $appVersion', style: GsText.small.copyWith(color: tk.textMuted)))),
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
        GsSectionTitle(t('mergeTitle'), card: true),
        Text(t('mergeHint'), style: GsText.small.copyWith(color: tk.textMuted)),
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
        GsButton(label: t('mergeButton'), kind: GsButtonKind.secondary, onPressed: () async {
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
