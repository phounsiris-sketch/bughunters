import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../data/photo_picker.dart';
import '../logic/dates.dart';
import '../logic/image_logic.dart';
import '../logic/phone.dart';
import '../logic/profile_logic.dart';
import '../slots.dart';
import '../state/providers.dart';
import '../../../core/ui/ui.dart';
import '../widgets/account_widgets.dart';
import '../widgets/level_widgets.dart';
import 'qr_card.dart';

/// Role / rights badges of a person (js _permBadges)
class PermBadges extends StatelessWidget {
  const PermBadges({super.key, this.member, this.superAdmin = false, this.perms = const {}});
  final MemberDoc? member;
  final bool superAdmin;
  final Map<String, dynamic> perms;
  @override
  Widget build(BuildContext context) {
    Widget chip(String text, bool strong) => RoleChip(text, strong: strong);
    if (superAdmin) return Wrap(children: [chip(t('superAdmin'), true)]);
    final m = member;
    if (m != null && m.role.isAdmin) return Wrap(children: [chip(t('role_${m.role.wire}'), true)]);
    final src = m?.perms ?? perms;
    final on = [for (final k in const ['createPoll', 'editSession', 'editBill', 'editConfig']) if (src[k] == true) k];
    if (on.isEmpty) return Wrap(children: [chip(t('roleMember'), false)]);
    return Wrap(children: [for (final k in on) chip(t('perm_$k'), true)]);
  }
}

// ================================================================ my profile

/// Route `profile`: hero with photo and name, then rows to my pages (js _renderProfileTab)
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final uid = ref.watch(currentUidProvider);
    final me = ref.watch(myProfileProvider).value;
    final email = me?.email.isNotEmpty == true ? me!.email : (ref.watch(authUserProvider).value?.email ?? '');
    if (uid == null) return AccountPage(title: t('myProfile'), children: const []);
    final lvl = me?.selfLevel;
    final member = ref.watch(currentMemberProvider);
    final photo = me?.avatarUrl;
    return AccountPage(title: t('myProfile'), icon: 'user', children: [
      GsCard(
        padding: const EdgeInsets.all(Gs.s4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            SizedBox(
              width: 76,
              height: 84,
              child: Stack(children: [
                GestureDetector(onTap: photo == null ? null : () => _viewPhoto(context, ref, photo), child: AccountAvatar(uid: uid, size: 72, user: me)),
                Positioned(
                  left: 4,
                  bottom: 0,
                  child: GsPressable(
                    key: const ValueKey('avatarEdit'),
                    onTap: () => _changeAvatar(context, ref, uid),
                    semanticLabel: t('changePhoto'),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(color: tk.primary, shape: BoxShape.circle, border: Border.all(color: tk.card, width: 2)),
                      child: const Center(child: GsIcon('camera', size: 14, color: Colors.white)),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Flexible(child: Text(me?.displayName ?? '', style: GsText.modalTitle.copyWith(color: tk.text))), const SizedBox(width: 6), LevelBadge(level: lvl)]),
                Text(email, style: GsText.formLabel.copyWith(fontWeight: FontWeight.w400, color: tk.textMuted)),
                const SizedBox(height: 6),
                PermBadges(member: member, superAdmin: ref.watch(isSuperAdminProvider)),
              ]),
            ),
            if (AccountSlots.shareCard != null) AccountSlots.shareCard!(context),
          ]),
          if (photo != null)
            Padding(
              padding: const EdgeInsets.only(top: Gs.s2),
              child: GsButton(label: t('removePhoto'), kind: GsButtonKind.danger, size: GsButtonSize.small, expand: false, onPressed: () => _removeAvatar(context, ref, uid)),
            ),
          if (AccountSlots.statsTiles != null) Padding(padding: const EdgeInsets.only(top: Gs.s3), child: AccountSlots.statsTiles!(context, uid)),
        ]),
      ),
      NavCard(rows: [
        NavRow(icon: 'user', title: t('pfPersonal'), hint: t('pfPersonalHint'), onTap: () => context.goNamed(Routes.profileSub, pathParameters: {'sub': 'about'})),
        NavRow(icon: 'qr', title: t('pfQr'), hint: t('pfQrHint'), onTap: () => context.goNamed(Routes.profileSub, pathParameters: {'sub': 'qr'})),
      ]),
    ]);
  }

  Future<void> _changeAvatar(BuildContext context, WidgetRef ref, String uid) async {
    final bytes = await ref.read(photoPickerProvider).pick();
    if (bytes == null) return;
    if (context.mounted) gsToast(context, t('loading'));
    try {
      await ref.read(accountServiceProvider).updateUser(uid, {'avatarUrl': avatarToDataUrl(bytes)});
      if (context.mounted) gsToast(context, '${t('changePhoto')} ✔');
    } catch (e) {
      if (context.mounted) gsToast(context, e is FormatException ? e.message : permError(e));
    }
  }

  Future<void> _removeAvatar(BuildContext context, WidgetRef ref, String uid) async {
    if (!await askYes(context, t('confirmRemovePhoto'), danger: true)) return;
    try {
      await ref.read(accountServiceProvider).updateUser(uid, {'avatarUrl': null});
    } catch (e) {
      if (context.mounted) gsToast(context, permError(e));
    }
  }
}

/// js openImage: full photo
Future<void> _viewPhoto(BuildContext context, WidgetRef ref, String urlOrRef) async {
  final bytes = await ref.read(imageBytesProvider(urlOrRef).future);
  if (bytes == null || !context.mounted) return;
  await showDialog<void>(context: context, builder: (c) => GestureDetector(onTap: () => Navigator.pop(c), child: Dialog(backgroundColor: Colors.black, child: InteractiveViewer(child: Image.memory(bytes)))));
}

Future<void> viewPhoto(BuildContext context, WidgetRef ref, String urlOrRef) => _viewPhoto(context, ref, urlOrRef);

// ================================================================ profile sub pages

/// Route `profile-sub`: about (Personal / Badminton / Health tabs), frame, story, gear, health, qr
class ProfileSubScreen extends ConsumerStatefulWidget {
  const ProfileSubScreen({super.key, required this.sub});
  final String sub;
  @override
  ConsumerState<ProfileSubScreen> createState() => _ProfileSubScreenState();
}

class _ProfileSubScreenState extends ConsumerState<ProfileSubScreen> {
  late String _tab = switch (widget.sub) { 'gear' => 'badminton', 'health' => 'health', _ => 'personal' };

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    if (uid == null) return AccountPage(title: t('myProfile'), children: const []);
    void toProfile() => context.goNamed(Routes.profile);
    final crumb = t('myProfile');
    switch (widget.sub) {
      case 'qr':
        return AccountPage(title: t('pfQr'), icon: 'qr', crumb: crumb, onCrumb: toProfile, children: [QrCard(ownerUid: uid, title: t('myQrCodes'), hint: t('myQrHint'))]);
      case 'frame':
        return AccountPage(title: t('frameTitle'), icon: 'user', crumb: crumb, onCrumb: toProfile, children: [FrameChooser(uid: uid)]);
      case 'story':
        return AccountPage(title: t('storyTitle'), icon: 'camera', crumb: crumb, onCrumb: toProfile, children: [_story(uid)]);
      default:
        final tabs = {'personal': t('pfPersonalTab'), 'badminton': t('pfBadmintonTab'), 'health': t('pfHealthTab')};
        return AccountPage(title: t('pfPersonal'), icon: 'user', crumb: crumb, onCrumb: toProfile, children: [
          Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: TabStrip<String>(options: tabs, value: _tab, onChanged: (v) => setState(() => _tab = v))),
          if (_tab == 'personal') ...[FrameChooser(uid: uid), _story(uid), AboutCard(key: const ValueKey('about_personal'), part: 'personal')],
          if (_tab == 'badminton') ...[
            AboutCard(key: const ValueKey('about_badminton'), part: 'badminton'),
            AccountSlots.gear?.call(context, uid, true) ?? const SlotPlaceholder('gear'),
          ],
          if (_tab == 'health') AccountSlots.healthForm?.call(context) ?? const SlotPlaceholder('health'),
        ]);
    }
  }

  Widget _story(String uid) => AccountSlots.story?.call(context, uid, true) ?? const SlotPlaceholder('story');
}

// ================================================================ frame

/// js frameChooserHtml: a ring round the photo, saved at once
class FrameChooser extends ConsumerWidget {
  const FrameChooser({super.key, required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final me = ref.watch(myProfileProvider).value;
    final cur = me?.frame ?? '';
    final opts = [('', 'frameNone'), ('gold', 'frameGold'), ('court', 'frameCourt'), ('dash', 'frameDash'), ('neon', 'frameNeon')];
    return TitledCard(
      icon: 'user',
      title: t('frameTitle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('frameHint'), style: GsText.sheetBody.copyWith(color: tk.textMuted)),
        const SizedBox(height: Gs.s3),
        EvenGrid(cols: 3, gap: Gs.s2, children: [
          for (final o in opts)
            GsPressable(
              key: ValueKey('frame_${o.$1}'),
              onTap: () async {
                try {
                  await ref.read(accountServiceProvider).updateUser(uid, {'frame': o.$1.isEmpty ? null : o.$1});
                  if (context.mounted) gsToast(context, '${t('frameSaved')} ✔');
                } catch (e) {
                  if (context.mounted) gsToast(context, permError(e));
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                decoration: BoxDecoration(
                  color: tk.surface,
                  borderRadius: BorderRadius.circular(Gs.rMenu),
                  border: Border.all(color: cur == o.$1 ? tk.accent : tk.border, width: Gs.bwStrong),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  AccountAvatar(uid: uid, size: 56, frame: o.$1, user: me),
                  const SizedBox(height: 6),
                  Text(t(o.$2), style: GsText.formLabel.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }
}

// ================================================================ about (personal + badminton)

/// Who can see this field (js .vis-select)
class VisSelect extends StatelessWidget {
  const VisSelect({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: tk.inputBg, borderRadius: BorderRadius.circular(Gs.rInput), border: Border.all(color: tk.controlBorder, width: Gs.bw)),
      child: DropdownButton<String>(
        value: visChoices.contains(value) ? value : 'groups',
        isDense: true,
        underline: const SizedBox.shrink(),
        dropdownColor: tk.card,
        style: GsText.small.copyWith(color: tk.textSecondary),
        items: [for (final v in visChoices) DropdownMenuItem(value: v, child: Text(t('vis_$v')))],
        onChanged: (v) => onChanged(v ?? 'groups'),
      ),
    );
  }
}

/// The About form: [part] personal (who I am) or badminton (how I play); one Save writes both (js aboutCardHtml)
class AboutCard extends ConsumerStatefulWidget {
  const AboutCard({super.key, required this.part});
  final String part;
  @override
  ConsumerState<AboutCard> createState() => _AboutCardState();
}

class _AboutCardState extends ConsumerState<AboutCard> {
  AboutForm? _f;
  bool _privFilled = false;
  final _first = TextEditingController(), _last = TextEditingController(), _nick = TextEditingController(), _name = TextEditingController(), _phone = TextEditingController();
  String _dobD = '', _dobM = '', _dobY = '';

  AboutForm get f => _f!;

  void _init(UserDoc? me) {
    final a = me?.about ?? {};
    _f = AboutForm(
      name: me?.displayName ?? '',
      phone: phoneDigits(me?.phone),
      firstName: me?.firstName ?? '',
      lastName: me?.lastName ?? '',
      nickname: me?.raw['nickname'] is String ? me!.raw['nickname'] as String : '',
      gender: me?.gender ?? '',
      selfLevel: me?.selfLevel?.wire ?? '',
      hand: me?.hand ?? '',
      position: me?.position ?? '',
      homeCourtId: me?.homeCourtId ?? '',
      daysFree: [...(a['daysFree'] is List ? (a['daysFree'] as List).whereType<num>().map((e) => e.toInt()) : <int>[])],
      relationship: a['relationship'] is String ? a['relationship'] as String : '',
      timeFrom: me?.timeFrom ?? '',
      timeTo: me?.timeTo ?? '',
      vis: {...visDefault, for (final e in (me?.vis ?? {}).entries) if (e.value is String) e.key: e.value as String},
    );
    _first.text = f.firstName;
    _last.text = f.lastName;
    _nick.text = f.nickname;
    _name.text = f.name;
    _phone.text = f.phone;
  }

  /// js _aboutFillFromMine + _setDobParts: fields kept to myself come back from userPrivate
  void _fillPrivate(UserPrivateDoc? p) {
    if (_privFilled || p == null) return;
    _privFilled = true;
    final m = p.mine;
    final a = m['about'] is Map ? Map<String, dynamic>.from(m['about'] as Map) : <String, dynamic>{};
    if (f.phone.isEmpty && m['phone'] is String) {
      f.phone = phoneDigits(m['phone'] as String);
      _phone.text = f.phone;
    }
    if (f.firstName.isEmpty && m['firstName'] is String) _first.text = f.firstName = m['firstName'] as String;
    if (f.lastName.isEmpty && m['lastName'] is String) _last.text = f.lastName = m['lastName'] as String;
    if (f.gender.isEmpty) f.gender = a['gender'] as String? ?? '';
    if (f.hand.isEmpty) f.hand = a['hand'] as String? ?? '';
    if (f.position.isEmpty) f.position = a['position'] as String? ?? '';
    if (f.homeCourtId.isEmpty) f.homeCourtId = a['homeCourtId'] as String? ?? '';
    if (f.timeFrom.isEmpty) f.timeFrom = a['timeFrom'] as String? ?? '';
    if (f.timeTo.isEmpty) f.timeTo = a['timeTo'] as String? ?? '';
    if (f.daysFree.isEmpty && a['daysFree'] is List) f.daysFree = [...(a['daysFree'] as List).whereType<num>().map((e) => e.toInt())];
    f.dob = p.dob;
    final parts = p.dob.split('-');
    _dobY = parts.isNotEmpty ? parts[0] : '';
    _dobM = parts.length > 1 ? '${int.tryParse(parts[1]) ?? ''}' : '';
    _dobD = parts.length > 2 ? '${int.tryParse(parts[2]) ?? ''}' : '';
    if (f.relationship.isEmpty) f.relationship = p.relationship;
  }

  void _setDob() {
    if (_dobD.isNotEmpty && _dobM.isNotEmpty && _dobY.isNotEmpty) {
      final last = DateTime(int.parse(_dobY), int.parse(_dobM) + 1, 0).day;
      if (int.parse(_dobD) > last) _dobD = '$last';
      f.dob = '$_dobY-${_dobM.padLeft(2, '0')}-${_dobD.padLeft(2, '0')}';
    } else {
      f.dob = '';
    }
  }

  @override
  void dispose() {
    for (final c in [_first, _last, _nick, _name, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    f
      ..firstName = _first.text
      ..lastName = _last.text
      ..nickname = _nick.text
      ..name = _name.text
      ..phone = _phone.text.replaceAll(RegExp(r'\D'), '');
    if ((_dobD.isNotEmpty || _dobM.isNotEmpty || _dobY.isNotEmpty) && f.dob.isEmpty) {
      gsToast(context, t('dobIncomplete'));
      return;
    }
    final r = buildAboutSave(f, now: DateTime.now());
    if (r.errorKey != null) {
      gsToast(context, r.errorKey == 'displayName' ? '${t('displayName')} *' : t(r.errorKey!));
      return;
    }
    final svc = ref.read(accountServiceProvider);
    try {
      await Future.wait([svc.updateUser(uid, r.userUpdate!), svc.savePrivate(uid, r.privateDoc!)]);
      if (mounted) gsToast(context, '${t('profileSaved')} ✔');
    } catch (e) {
      if (mounted) gsToast(context, permError(e));
    }
  }

  Widget _row(String label, String? visKey, Widget input, {String? hint}) => FormGroup(
        label: label,
        hint: hint,
        trailing: visKey == null ? null : VisSelect(value: f.vis[visKey] ?? visDefault[visKey] ?? 'groups', onChanged: (v) => setState(() => f.vis[visKey] = v)),
        child: input,
      );

  Widget _seg(String field, List<String> opts, String prefix, String Function() get, void Function(String) set) => GsChips(
        margin: EdgeInsets.zero,
        children: [for (final o in opts) GsChip(t('$prefix$o'), selected: get() == o, onTap: () => setState(() => set(get() == o ? '' : o)))],
      );

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(myProfileProvider).value;
    if (_f == null) {
      if (!ref.watch(myProfileProvider).hasValue) return const GsCard(child: SizedBox(height: 40));
      _init(me);
    }
    _fillPrivate(ref.watch(myPrivateProvider).value);
    final tk = AppTokens.of(context);
    final age = ageFromDob(f.dob);
    final email = me?.email.isNotEmpty == true ? me!.email : (ref.watch(authUserProvider).value?.email ?? '');
    final courts = ref.watch(courtsProvider).value ?? const <CourtDoc>[];
    final y0 = DateTime.now().year;
    final personal = widget.part == 'personal';
    return TitledCard(
      icon: personal ? 'user' : 'shuttle',
      title: personal ? t('personalInfo') : t('howIPlay'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(t('aboutHint'), style: GsText.sheetBody.copyWith(color: tk.textMuted))),
        if (personal) ...[
          _row(t('fullName'), 'fullName', Row(children: [
            Expanded(child: AccountField(key: const ValueKey('pfFirst'), controller: _first, maxLength: 30, hint: t('firstName'))),
            const SizedBox(width: 8),
            Expanded(child: AccountField(key: const ValueKey('pfLast'), controller: _last, maxLength: 30, hint: t('lastName'))),
          ])),
          _row(t('nickname'), null, AccountField(controller: _nick, maxLength: 20, hint: t('nicknameHint'))),
          _row('${t('displayName')} *', null, AccountField(key: const ValueKey('pfName'), controller: _name, maxLength: 40), hint: t('displayNameHint')),
          _row(t('phone'), 'phone', AccountField(key: const ValueKey('pfPhone'), controller: _phone, keyboard: TextInputType.number, maxLength: 8, prefix: phonePrefix, hint: 'xxxxxxxx')),
          _row(t('emailLabel'), null, AccountField(controller: TextEditingController(text: email), enabled: false)),
          _row(t('gender'), 'gender', _seg('gender', const ['male', 'female', 'na'], 'gender_', () => f.gender, (v) => f.gender = v)),
          _row(
            t('dateOfBirth'),
            'age',
            Row(children: [
              Expanded(child: _dd(t('day'), _dobD, [for (var d = 1; d <= 31; d++) ('$d', '$d')], (v) => setState(() { _dobD = v; _setDob(); }))),
              const SizedBox(width: 6),
              Expanded(child: _dd(t('month'), _dobM, [for (var m = 1; m <= 12; m++) ('$m', monthShort(m - 1))], (v) => setState(() { _dobM = v; _setDob(); }))),
              const SizedBox(width: 6),
              Expanded(child: _dd(t('year'), _dobY, [for (var y = y0; y >= y0 - 90; y--) ('$y', '$y')], (v) => setState(() { _dobY = v; _setDob(); }))),
            ]),
            hint: '${t('dobHint')}${age != null ? ' · ${t('ageN', {'n': age})}' : ''}',
          ),
          _row(t('relationship'), 'relationship', _dd('—', f.relationship, [for (final o in const ['single', 'relationship', 'married', 'na']) (o, t('rel_$o'))], (v) => setState(() => f.relationship = v))),
        ] else ...[
          _row(t('selfLevel'), 'selfLevel', LevelPicker(selected: Level.parse(f.selfLevel), onChanged: (l) => setState(() => f.selfLevel = l?.wire ?? ''))),
          _row(t('hand'), 'hand', _seg('hand', const ['right', 'left'], 'hand_', () => f.hand, (v) => f.hand = v)),
          _row(t('position'), 'position', _seg('position', const ['front', 'back', 'both'], 'pos_', () => f.position, (v) => f.position = v)),
          _row(t('homeCourt'), 'homeCourtId', _dd('—', f.homeCourtId, [for (final c in courts) (c.id, c.name)], (v) => setState(() => f.homeCourtId = v))),
          _row(
            t('daysFree'),
            'daysFree',
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              GsChips(margin: EdgeInsets.zero, children: [
                for (final d in [1, 2, 3, 4, 5, 6, 0])
                  GsChip(weekdayShort(d), key: ValueKey('day_$d'), selected: f.daysFree.contains(d), onTap: () => setState(() => f.daysFree.contains(d) ? f.daysFree.remove(d) : f.daysFree.add(d))),
              ]),
              const SizedBox(height: 10),
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t('timeUsuallyFree'), style: GsText.formLabel.copyWith(color: tk.textSecondary))),
              Row(children: [
                Expanded(child: GsButton(label: f.timeFrom.isEmpty ? t('timeFrom') : f.timeFrom, kind: GsButtonKind.secondary, onPressed: () => _pickTime(true))),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('–', style: TextStyle(color: tk.textMuted))),
                Expanded(child: GsButton(label: f.timeTo.isEmpty ? t('timeTo') : f.timeTo, kind: GsButtonKind.secondary, onPressed: () => _pickTime(false))),
              ]),
            ]),
          ),
        ],
        GsButton(label: t('save'), onPressed: _save),
      ]),
    );
  }

  Future<void> _pickTime(bool from) async {
    final cur = (from ? f.timeFrom : f.timeTo).split(':');
    final init = cur.length == 2 ? TimeOfDay(hour: int.tryParse(cur[0]) ?? 18, minute: int.tryParse(cur[1]) ?? 0) : const TimeOfDay(hour: 18, minute: 0);
    final r = await showTimePicker(context: context, initialTime: init);
    if (r == null) return;
    final s = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}';
    setState(() => from ? f.timeFrom = s : f.timeTo = s);
  }

  Widget _dd(String hint, String value, List<(String, String)> items, ValueChanged<String> onChanged) => DropdownButtonFormField<String>(
        key: ValueKey('dd_${hint}_$value'),
        initialValue: items.any((e) => e.$1 == value) ? value : null,
        isExpanded: true,
        hint: Text(hint),
        items: [for (final i in items) DropdownMenuItem(value: i.$1, child: Text(i.$2, overflow: TextOverflow.ellipsis))],
        onChanged: (v) => onChanged(v ?? ''),
      );
}
