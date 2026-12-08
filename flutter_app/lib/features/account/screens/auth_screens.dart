import 'dart:async';

import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../data/auth_api.dart';
import '../logic/auth_logic.dart';
import '../logic/phone.dart';
import '../state/account_prefs.dart';
import '../state/providers.dart';
import '../../../core/ui/ui.dart';
import '../widgets/account_widgets.dart';

String authErrorText(Object e) {
  if (e is AuthFailure) {
    final k = authErrorKey(e.code);
    return k != null ? t(k) : e.message;
  }
  return e.toString();
}

/// A button (or link) that counts down so people see why it is off (js _mailCountdown)
class MailCooldownLink extends StatefulWidget {
  const MailCooldownLink({super.key, required this.kind, required this.label, required this.onSend, required this.prefs, this.link = false, this.canSend});
  final String kind;
  final String label;
  final Future<void> Function() onSend;
  final AccountPrefs prefs;
  final bool link;

  /// checked before the cooldown starts; return false (after showing why) to send nothing and not start it (js: the e-mail box is empty)
  final bool Function()? canSend;
  @override
  State<MailCooldownLink> createState() => _MailCooldownLinkState();
}

class _MailCooldownLinkState extends State<MailCooldownLink> {
  Timer? _timer;
  int _left = 0;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  void _tick() {
    final left = widget.prefs.mailWaitLeft(widget.kind, DateTime.now());
    if (mounted) setState(() => _left = left);
    _timer?.cancel();
    if (left > 0) _timer = Timer(const Duration(seconds: 1), _tick);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _press() async {
    if (_left > 0) {
      gsToast(context, t('mailWait', {'n': _left}));
      return;
    }
    if (widget.canSend != null && !widget.canSend!()) return;
    await widget.prefs.markMail(widget.kind, DateTime.now()); // count from the press, so errors can not be spammed either
    _tick();
    await widget.onSend();
  }

  @override
  Widget build(BuildContext context) {
    final label = _left > 0 ? '${widget.label} (${_left}s)' : widget.label;
    if (widget.link) {
      return _LinkButton(label, onTap: _left > 0 ? null : _press);
    }
    return GsButton(label: label, kind: GsButtonKind.secondary, onPressed: _left > 0 ? null : _press);
  }
}

/// web `.link-btn`: a text link in the accent colour (muted while it is off)
class _LinkButton extends StatelessWidget {
  const _LinkButton(this.label, {required this.onTap});
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, Gs.s3, 6, 6),
        child: Text(label, textAlign: TextAlign.center, style: GsText.chip.copyWith(fontWeight: FontWeight.w400, color: onTap == null ? tk.textMuted : tk.primaryLight)),
      ),
    );
  }
}

/// Logo + titles used by the auth pages (web `.login-logo` 56 px emoji, `.login-title` 24/700, `.login-subtitle` 14)
class _AuthHeader extends StatelessWidget {
  const _AuthHeader({required this.title, this.subtitle, this.emoji = '\u{1F3F8}'});
  final String title;
  final String? subtitle;
  final String emoji;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Column(children: [
      Text(emoji, style: const TextStyle(fontSize: 56)),
      const SizedBox(height: 20),
      Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: Gs.tXl - 4, fontWeight: FontWeight.w700, color: tk.text)),
      if (subtitle != null) Padding(padding: const EdgeInsets.only(top: Gs.s2), child: Text(subtitle!, textAlign: TextAlign.center, style: GsText.body.copyWith(color: tk.textSecondary))),
      const SizedBox(height: 32),
    ]);
  }
}

/// web `.lang-toggle.auth-toggle`: surface chip, globe + the language you switch to
class _AuthLangChip extends ConsumerWidget {
  const _AuthLangChip();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final i18n = ref.watch(i18nProvider);
    return GsPressable(
      onTap: i18n.toggle,
      semanticLabel: i18n.lang == 'la' ? 'English' : '\u0ea5\u0eb2\u0ea7',
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 18, 8),
        decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(Gs.rSm), border: Border.all(color: tk.border, width: Gs.bw)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          GsIcon.auto('globe', size: 20),
          const SizedBox(width: 12),
          Text(i18n.lang == 'la' ? 'EN' : '\u0ea5\u0eb2\u0ea7', style: GsText.seg.copyWith(color: tk.text)),
        ]),
      ),
    );
  }
}

Widget _authBody(BuildContext context, List<Widget> children) {
  final tk = AppTokens.of(context);
  return Scaffold(
    backgroundColor: tk.bg,
    body: SafeArea(
      child: Stack(children: [
        LayoutBuilder(
          builder: (c, box) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Gs.s4, 56, Gs.s4, 140),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight - 56 - 140),
              child: Center(
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: AutofillGroup(child: Column(mainAxisSize: MainAxisSize.min, children: children))),
              ),
            ),
          ),
        ),
        const Positioned(top: Gs.s3, right: Gs.s4, child: _AuthLangChip()),
      ]),
    ),
  );
}

// ================================================================ login / register

/// Route `auth`: sign in, register and forgot password (js login-page)
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  bool _register = false;
  bool _showPw = false;
  bool _busy = false;
  final _email = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    for (final c in [_email, _pw, _pw2, _name, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final err = validateAuth(
      register: _register,
      email: _email.text,
      password: _pw.text,
      name: _name.text,
      phoneInput: _phone.text,
      password2: _pw2.text,
    );
    if (err != null) {
      gsToast(context, t(err));
      return;
    }
    setState(() => _busy = true);
    final api = ref.read(authApiProvider);
    final prefs = ref.read(accountPrefsProvider);
    try {
      if (!_register) {
        await api.signIn(_email.text.trim(), _pw.text);
      } else {
        // remember the name until the profile document is written
        final ph = readPhone(_phone.text);
        await prefs.setPending(PendingProfile(email: _email.text.trim(), name: _name.text.trim(), phone: ph.value));
        await api.register(_email.text.trim(), _pw.text);
      }
    } catch (e) {
      if (mounted) gsToast(context, authErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _emailGiven() {
    if (_email.text.trim().isNotEmpty) return true;
    gsToast(context, t('enterEmailFirst'));
    return false;
  }

  Future<void> _forgot() async {
    try {
      await ref.read(authApiProvider).sendPasswordReset(_email.text.trim());
      if (mounted) gsToast(context, t('resetSent'));
    } catch (e) {
      if (mounted) gsToast(context, authErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final prefs = ref.watch(accountPrefsProvider);
    return _authBody(context, [
      _AuthHeader(title: 'Godsmash', subtitle: t('appTagline')),
      Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: GsSegmented<bool>(tabs: true, options: {false: t('signIn'), true: t('register')}, value: _register, onChanged: (v) => setState(() => _register = v)),
      ),
      if (_register) ...[
        AccountField(label: '${t('displayName')} *', controller: _name, maxLength: 40, autofill: const [AutofillHints.name]),
        AccountField(
          autofill: const [AutofillHints.telephoneNumberNational],
          label: t('phone'),
          controller: _phone,
          keyboard: TextInputType.number,
          maxLength: 8,
          prefix: phonePrefix,
          hint: 'xxxxxxxx',
          formatters: [FilteringTextInputFormatter.digitsOnly],
        ),
      ],
      AccountField(key: const ValueKey('authEmail'), label: t('emailLabel'), hint: 'name@example.com', controller: _email, keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email]),
      AccountField(
        autofill: [_register ? AutofillHints.newPassword : AutofillHints.password],
        key: const ValueKey('authPassword'),
        label: t('password'),
        controller: _pw,
        obscure: !_showPw,
        inside: PwToggle(shown: _showPw, onTap: () => setState(() => _showPw = !_showPw)),
      ),
      if (_register) AccountField(label: t('confirmPassword'), controller: _pw2, obscure: !_showPw, autofill: const [AutofillHints.newPassword]),
      GsButton(label: _register ? t('createAccount') : t('signIn'), loading: _busy, onPressed: _busy ? null : _submit),
      if (!_register)
        Center(
          child: MailCooldownLink(
            key: const ValueKey('forgotLink'),
            kind: 'reset',
            label: t('forgotPassword'),
            prefs: prefs,
            link: true,
            canSend: _emailGiven,
            onSend: _forgot,
          ),
        ),
      Container(
        margin: const EdgeInsets.only(top: Gs.groupGap),
        padding: const EdgeInsets.symmetric(horizontal: Gs.s3, vertical: 10),
        decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.border, width: Gs.bw)),
        child: Text('\u{1F517} ${t('loginInviteHint')}', textAlign: TextAlign.center, style: GsText.small.copyWith(color: tk.textMuted)),
      ),
    ]);
  }
}

// ================================================================ verify e-mail

/// "Check your email" screen for unverified accounts (js verify-page)
class VerifyScreen extends ConsumerWidget {
  const VerifyScreen({super.key, required this.email});
  final String email;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final api = ref.watch(authApiProvider);
    final prefs = ref.watch(accountPrefsProvider);
    return _authBody(context, [
      _AuthHeader(title: t('verifyTitle'), emoji: '\u2709\uFE0F'),
      Text(t('verifyText'), textAlign: TextAlign.center, style: GsText.body.copyWith(color: tk.textSecondary)),
      const SizedBox(height: 6),
      Text(email, key: const ValueKey('verifyEmail'), textAlign: TextAlign.center, style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
      const SizedBox(height: 20),
      GsButton(label: t('iVerified'), onPressed: () async {
        try {
          final ok = await api.reloadVerified();
          if (context.mounted && !ok) gsToast(context, t('notVerifiedYet'));
          if (ok) ref.invalidate(authUserProvider);
        } catch (e) {
          if (context.mounted) gsToast(context, authErrorText(e));
        }
      }),
      const SizedBox(height: Gs.s2),
      MailCooldownLink(
        kind: 'verify',
        label: t('resendEmail'),
        prefs: prefs,
        onSend: () async {
          try {
            await api.sendVerification();
            if (context.mounted) gsToast(context, t('verificationSent'));
          } catch (e) {
            if (context.mounted) gsToast(context, authErrorText(e));
          }
        },
      ),
      _LinkButton(t('useAnotherAccount'), onTap: api.signOut),
    ]);
  }
}

// ================================================================ profile setup (first time, no users doc)

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key, required this.uid, required this.email});
  final String uid;
  final String email;
  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  late final TextEditingController _name = TextEditingController(text: widget.email.split('@').first);
  final _phone = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ph = readPhone(_phone.text);
    if (!ph.ok) {
      gsToast(context, t('phoneInvalid'));
      return;
    }
    if (_name.text.trim().isEmpty) {
      gsToast(context, t('displayName'));
      return;
    }
    setState(() => _busy = true);
    try {
      final svc = ref.read(accountServiceProvider);
      await svc.createProfile(widget.uid, newProfileFields(email: widget.email, name: _name.text.trim(), phone: ph.value));
      await ref.read(accountPrefsProvider).markSubNeeded(widget.uid);
      ref.invalidate(myProfileProvider);
    } catch (e) {
      if (mounted) gsToast(context, permError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _authBody(context, [
        _AuthHeader(title: t('profileSetup'), emoji: '\u{1F44B}'),
        AccountField(label: '${t('displayName')} *', controller: _name, maxLength: 40),
        AccountField(label: t('phone'), controller: _phone, keyboard: TextInputType.number, maxLength: 8, prefix: phonePrefix, hint: 'xxxxxxxx', formatters: [FilteringTextInputFormatter.digitsOnly]),
        GsButton(label: t('save'), loading: _busy, onPressed: _busy ? null : _save),
        Center(child: _LinkButton(t('useAnotherAccount'), onTap: ref.read(authApiProvider).signOut)),
      ]);
}

// ================================================================ subscription (mock)

class PaywallScreen extends ConsumerStatefulWidget {
  const PaywallScreen({super.key, required this.uid, required this.onDone});
  final String uid;
  final VoidCallback onDone;
  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  String _plan = 'year';
  String _method = 'onepay';

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final plan = subPlans.firstWhere((p) => p.id == _plan, orElse: () => subPlans.first);
    final feats = [
      ('vote', 'subF1'),
      ('scoreboard', 'subF2'),
      ('ranking', 'subF3'),
      ('wallet', 'subF4'),
      ('globe', 'subF5'),
    ];
    final price = '${plan.price ~/ 1000}K ₭';
    return _authBody(context, [
      _AuthHeader(title: t('subTitle'), subtitle: t('subSub'), emoji: '\u{1F3C6}'),
      Row(children: [
        for (final p in subPlans)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: GsCard(
                key: ValueKey('plan_${p.id}'),
                margin: EdgeInsets.zero,
                padding: const EdgeInsets.all(Gs.s3),
                borderColor: p.id == _plan ? tk.primary : null,
                onTap: () => setState(() => _plan = p.id),
                child: Column(children: [
                  if (p.best) Text(t('subBest'), style: GsText.pill.copyWith(color: tk.accentText(Theme.of(context).brightness))),
                  Text(t(p.id == 'month' ? 'subMonthly' : 'subYearly'), style: GsText.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
                  Text('${p.price ~/ 1000}K ₭', style: GsText.stepperNum.copyWith(color: tk.accentText(Theme.of(context).brightness))),
                  Text(t(p.perKey), style: GsText.small.copyWith(color: tk.textMuted)),
                ]),
              ),
            ),
          ),
      ]),
      const SizedBox(height: Gs.groupGap),
      for (final f in feats)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [GsIcon(f.$1, size: 18, color: tk.accent), const SizedBox(width: 10), Expanded(child: Text(t(f.$2), style: GsText.body.copyWith(color: tk.text)))]),
        ),
      const SizedBox(height: Gs.s3),
      GsSegmented<String>(options: {'onepay': t('subOnePay'), 'card': t('subCard'), 'bank': t('subBank')}, value: _method, onChanged: (v) => setState(() => _method = v)),
      const SizedBox(height: Gs.groupGap),
      GsButton(label: t('subPay', {'price': price}), icon: 'check', onPressed: () async {
        await ref.read(accountPrefsProvider).payMock(widget.uid, _plan, _method, DateTime.now());
        if (context.mounted) gsToast(context, '${t('subDone')} ✔');
        widget.onDone();
      }),
      Padding(padding: const EdgeInsets.only(top: Gs.s2), child: Text(t('subDemo'), textAlign: TextAlign.center, style: GsText.small.copyWith(color: tk.textMuted))),
      Center(child: _LinkButton(t('useAnotherAccount'), onTap: ref.read(authApiProvider).signOut)),
    ]);
  }
}
