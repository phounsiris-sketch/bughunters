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
import '../widgets/gs_widgets.dart';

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
    final tk = AppTokens.of(context);
    if (widget.link) {
      return TextButton(onPressed: _left > 0 ? null : _press, child: Text(label, style: TextStyle(color: _left > 0 ? tk.textMuted : tk.accent)));
    }
    return GsButton(label, kind: 'secondary', onPressed: _left > 0 ? null : _press);
  }
}

/// Logo + titles used by the auth pages
class _AuthHeader extends StatelessWidget {
  const _AuthHeader({required this.title, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Column(children: [
      const SizedBox(height: 24),
      Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(color: tk.primary, borderRadius: BorderRadius.circular(20)),
        child: const Icon(Icons.sports_tennis, color: Colors.white, size: 38),
      ),
      const SizedBox(height: 16),
      Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: tk.text)),
      if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(color: tk.textSecondary))),
      const SizedBox(height: 20),
    ]);
  }
}

Widget _authBody(BuildContext context, List<Widget> children) {
  final tk = AppTokens.of(context);
  return Scaffold(
    backgroundColor: tk.bg,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: children),
        ),
      ),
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
      _AuthHeader(title: t('loginTitle'), subtitle: t('loginSubtitle')),
      Seg<bool>(options: [(false, t('signIn')), (true, t('register'))], value: _register, onChanged: (v) => setState(() => _register = v)),
      const SizedBox(height: 16),
      if (_register) ...[
        FormGroup(label: '${t('displayName')} *', child: GsField(controller: _name, maxLength: 40, autofillHints: const [AutofillHints.name])),
        FormGroup(
          label: t('phone'),
          child: GsField(
            controller: _phone,
            keyboard: TextInputType.number,
            maxLength: 8,
            prefix: phonePrefix,
            hint: 'xxxxxxxx',
            formatters: [FilteringTextInputFormatter.digitsOnly],
          ),
        ),
      ],
      FormGroup(label: t('emailLabel'), child: GsField(key: const ValueKey('authEmail'), controller: _email, keyboard: TextInputType.emailAddress, autofillHints: const [AutofillHints.email])),
      FormGroup(
        label: t('password'),
        child: GsField(
          key: const ValueKey('authPassword'),
          controller: _pw,
          obscure: !_showPw,
          autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
          suffix: IconButton(icon: Icon(_showPw ? Icons.visibility_off : Icons.visibility, color: tk.textMuted), tooltip: t(_showPw ? 'hidePw' : 'showPw'), onPressed: () => setState(() => _showPw = !_showPw)),
        ),
      ),
      if (_register) FormGroup(label: t('confirmPassword'), child: GsField(controller: _pw2, obscure: !_showPw)),
      GsButton(_register ? t('createAccount') : t('signIn'), onPressed: _busy ? null : _submit),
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
      const SizedBox(height: 12),
      Text(t('loginInviteHint'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: tk.textMuted)),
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
      _AuthHeader(title: t('verifyTitle')),
      Text(t('verifyText'), textAlign: TextAlign.center, style: TextStyle(color: tk.textSecondary)),
      const SizedBox(height: 6),
      Text(email, key: const ValueKey('verifyEmail'), textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: tk.text)),
      const SizedBox(height: 20),
      GsButton(t('iVerified'), onPressed: () async {
        try {
          final ok = await api.reloadVerified();
          if (context.mounted && !ok) gsToast(context, t('notVerifiedYet'));
          if (ok) ref.invalidate(authUserProvider);
        } catch (e) {
          if (context.mounted) gsToast(context, authErrorText(e));
        }
      }),
      const SizedBox(height: 8),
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
      TextButton(onPressed: api.signOut, child: Text(t('useAnotherAccount'), style: TextStyle(color: tk.accent))),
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
        _AuthHeader(title: t('profileSetup')),
        FormGroup(label: '${t('displayName')} *', child: GsField(controller: _name, maxLength: 40)),
        FormGroup(label: t('phone'), child: GsField(controller: _phone, keyboard: TextInputType.number, maxLength: 8, prefix: phonePrefix, hint: 'xxxxxxxx', formatters: [FilteringTextInputFormatter.digitsOnly])),
        GsButton(t('save'), onPressed: _busy ? null : _save),
        TextButton(onPressed: ref.read(authApiProvider).signOut, child: Text(t('useAnotherAccount'))),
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
      (Icons.how_to_vote_outlined, 'subF1'),
      (Icons.scoreboard_outlined, 'subF2'),
      (Icons.leaderboard_outlined, 'subF3'),
      (Icons.account_balance_wallet_outlined, 'subF4'),
      (Icons.public, 'subF5'),
    ];
    final price = '${plan.price ~/ 1000}K ₭';
    return _authBody(context, [
      _AuthHeader(title: t('subTitle'), subtitle: t('subSub')),
      Row(children: [
        for (final p in subPlans)
          Expanded(
            child: GestureDetector(
              key: ValueKey('plan_${p.id}'),
              onTap: () => setState(() => _plan = p.id),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: tk.card,
                  borderRadius: BorderRadius.circular(Gs.rLg),
                  border: Border.all(color: p.id == _plan ? tk.primary : tk.border, width: p.id == _plan ? 2 : 1),
                ),
                child: Column(children: [
                  if (p.best) Text(t('subBest'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: tk.accent)),
                  Text(t(p.id == 'month' ? 'subMonthly' : 'subYearly'), style: TextStyle(fontWeight: FontWeight.w800, color: tk.text)),
                  Text('${p.price ~/ 1000}K ₭', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: tk.accent)),
                  Text(t(p.perKey), style: TextStyle(fontSize: 12, color: tk.textMuted)),
                ]),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 14),
      for (final f in feats)
        Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [Icon(f.$1, size: 18, color: tk.accent), const SizedBox(width: 10), Expanded(child: Text(t(f.$2), style: TextStyle(color: tk.text)))])),
      const SizedBox(height: 12),
      Seg<String>(options: [('onepay', t('subOnePay')), ('card', t('subCard')), ('bank', t('subBank'))], value: _method, onChanged: (v) => setState(() => _method = v)),
      const SizedBox(height: 14),
      GsButton(t('subPay', {'price': price}), icon: Icons.check, onPressed: () async {
        await ref.read(accountPrefsProvider).payMock(widget.uid, _plan, _method, DateTime.now());
        if (context.mounted) gsToast(context, '${t('subDone')} ✔');
        widget.onDone();
      }),
      Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('subDemo'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: tk.textMuted))),
      TextButton(onPressed: ref.read(authApiProvider).signOut, child: Text(t('useAnotherAccount'))),
    ]);
  }
}
