// TEMP until P0 core / the shared widget kit lands: small widgets the account screens need.
// They only use AppTokens colours, so the swap for the shared Avatar / Toast / ConfirmSheet is a rename.
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart' show AccountWriteRefused;
import '../state/providers.dart';

const List<Color> avatarColors = [
  Color(0xFF4F46E5),
  Color(0xFF059669),
  Color(0xFFD97706),
  Color(0xFFDC2626),
  Color(0xFF7C3AED),
  Color(0xFF0891B2),
  Color(0xFFDB2777),
  Color(0xFF65A30D),
];

/// js colorFor: same colour for the same person everywhere
Color colorFor(String? uid) {
  var h = 0;
  for (final c in (uid ?? '').codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return avatarColors[h % avatarColors.length];
}

const List<String> avatarFrames = ['gold', 'court', 'neon', 'dash'];

/// js showToast
void gsToast(BuildContext context, String msg) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 3)));
}

/// A string that may not be in the i18n files yet (TEMP until P0 adds the fl_ key): uses the key when it exists.
String xt(String key, String en, String la) => I18n.instance.has(key) ? t(key) : (I18n.instance.lang == 'la' ? la : en);

/// js _permError: a readable text for a failed write
String permError(Object e) {
  final s = e.toString();
  if (s.contains('permission-denied')) return xt('permissionDenied', 'You do not have permission for this.', 'ທ່ານບໍ່ມີສິດເຮັດສິ່ງນີ້');
  if (e is LiveWriteBlocked || e is AccountWriteRefused) {
    return xt('fl_liveReadOnly', 'This build only reads the live data and cannot save.', 'ສະບັບນີ້ອ່ານຂໍ້ມູນຈິງໄດ້ຢ່າງດຽວ ບັນທຶກບໍ່ໄດ້');
  }
  return s.replaceFirst('Exception: ', '');
}

/// js askYes: a confirm sheet. true = confirmed.
Future<bool> askYes(BuildContext context, String message, {String? yes, bool danger = false}) async {
  final tk = AppTokens.of(context);
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(yes ?? t('confirm'), style: TextStyle(color: danger ? tk.red : tk.accent, fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
  return r == true;
}

/// A text prompt sheet (js askConfirm with input). Returns the text or null when cancelled.
Future<String?> askText(BuildContext context, {required String title, String? hint, String? yes, TextInputType? keyboard, String initial = ''}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, keyboardType: keyboard, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(t('cancel'))),
        TextButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: Text(yes ?? t('confirm'))),
      ],
    ),
  );
}

/// The photo (or the first letter) with the person's frame (js avatarHtml)
class GsAvatar extends ConsumerWidget {
  const GsAvatar({super.key, required this.uid, this.size = 32, this.frame, this.user});
  final String uid;
  final double size;

  /// null = the person's own frame; '' = none
  final String? frame;
  final UserDoc? user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = user ?? ref.watch(usersByIdProvider)[uid];
    final fr = frame ?? u?.frame ?? '';
    final inner = _Face(user: u, uid: uid, size: size);
    if (!avatarFrames.contains(fr) || size < 22) return inner;
    return AvatarFrame(frame: fr, size: size, child: inner);
  }
}

class _Face extends ConsumerWidget {
  const _Face({required this.user, required this.uid, required this.size});
  final UserDoc? user;
  final String uid;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = user?.avatarUrl;
    Widget letter() {
      final n = (user?.name ?? '?').trim();
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: colorFor(uid), shape: BoxShape.circle),
        child: Text(n.isEmpty ? '?' : String.fromCharCode(n.runes.first).toUpperCase(),
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.42)),
      );
    }

    if (url == null) return letter();
    final bytes = ref.watch(imageBytesProvider(url));
    return bytes.when(
      data: (b) => b == null ? letter() : ClipOval(child: Image.memory(b, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true)),
      loading: () => letter(),
      error: (_, _) => letter(),
    );
  }
}

/// Photo frame ring (js .avf f-gold / f-court / f-neon / f-dash)
class AvatarFrame extends StatelessWidget {
  const AvatarFrame({super.key, required this.frame, required this.size, required this.child});
  final String frame;
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final r = (size * 0.075).roundToDouble().clamp(2, 99).toDouble();
    final BoxDecoration d = switch (frame) {
      'gold' => BoxDecoration(shape: BoxShape.circle, gradient: const SweepGradient(colors: [Color(0xFFF59E0B), Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFB45309), Color(0xFFF59E0B)])),
      'court' => BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF16A34A), border: Border.all(color: Colors.white, width: r / 3)),
      'neon' => BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFF22D3EE), width: r), boxShadow: const [BoxShadow(color: Color(0xAA22D3EE), blurRadius: 8)]),
      _ => const BoxDecoration(shape: BoxShape.circle),
    };
    final dim = size + r * 2;
    Widget ring = Container(width: dim, height: dim, padding: EdgeInsets.all(r), decoration: d, child: child);
    if (frame == 'dash') ring = CustomPaint(foregroundPainter: _DashRing(r), child: ring);
    return ring;
  }
}

class _DashRing extends CustomPainter {
  _DashRing(this.w);
  final double w;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFF8FAFC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    final rect = Offset.zero & size;
    final c = rect.center;
    final rad = (size.width - w) / 2;
    const n = 24;
    for (var i = 0; i < n; i++) {
      final a = i * 6.2831853 / n;
      canvas.drawArc(Rect.fromCircle(center: c, radius: rad), a, 6.2831853 / n * 0.55, false, p);
    }
  }

  @override
  bool shouldRepaint(covariant _DashRing old) => old.w != w;
}

// ---------------------------------------------------------------- layout pieces (css .card, .nav-row, .settings-section, .seg)

class GsCard extends StatelessWidget {
  const GsCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.danger = false});
  final Widget child;
  final EdgeInsets padding;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final r = BorderRadius.circular(Gs.rLg);
    // The colour sits on a Material (not a DecoratedBox) so ListTile / ExpansionTile ink shows inside the card
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(borderRadius: r, boxShadow: tk.cardShadow),
      child: Material(
        color: tk.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: r, side: BorderSide(color: danger ? tk.red.withValues(alpha: .5) : tk.border)),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.danger = false});
  final String text;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Text(text.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .6, color: danger ? tk.red : tk.textMuted)),
    );
  }
}

class NavRow extends StatelessWidget {
  const NavRow({super.key, required this.icon, required this.title, this.hint, this.onTap, this.trailing, this.badge});
  final IconData icon;
  final String title;
  final String? hint;
  final VoidCallback? onTap;
  final Widget? trailing;
  final int? badge;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: tk.chipBg, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 20, color: tk.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: tk.text))),
                if (badge != null && badge! > 0)
                  Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: BoxDecoration(color: tk.red, borderRadius: BorderRadius.circular(10)),
                    child: Text('$badge', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
              ]),
              if (hint != null && hint!.isNotEmpty) Text(hint!, style: TextStyle(fontSize: 12, color: tk.textMuted)),
            ]),
          ),
          trailing ?? (onTap == null ? const SizedBox.shrink() : Icon(Icons.chevron_right, size: 18, color: tk.textMuted)),
        ]),
      ),
    );
  }
}

/// css .seg: a row of exclusive buttons
class Seg<T> extends StatelessWidget {
  const Seg({super.key, required this.options, required this.value, required this.onChanged, this.wrap = false});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool wrap;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final items = [
      for (final o in options)
        GestureDetector(
          onTap: () => onChanged(o.$1),
          child: AnimatedContainer(
            duration: Gs.durFast,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: o.$1 == value ? tk.primary : tk.chipBg,
              borderRadius: BorderRadius.circular(Gs.rMd),
              border: Border.all(color: o.$1 == value ? tk.primary : tk.border),
            ),
            child: Text(o.$2, style: TextStyle(fontWeight: FontWeight.w600, color: o.$1 == value ? Colors.white : tk.text)),
          ),
        ),
    ];
    return wrap ? Wrap(spacing: 8, runSpacing: 8, children: items) : Row(children: [for (final w in items) Expanded(child: Padding(padding: const EdgeInsets.only(right: 6), child: w))]);
  }
}

class FormGroup extends StatelessWidget {
  const FormGroup({super.key, required this.label, required this.child, this.hint, this.trailing});
  final String label;
  final Widget child;
  final String? hint;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: tk.textSecondary))),
          ?trailing,
        ]),
        const SizedBox(height: 6),
        child,
        if (hint != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(hint!, style: TextStyle(fontSize: 12, color: tk.textMuted))),
      ]),
    );
  }
}

class GsButton extends StatelessWidget {
  const GsButton(this.label, {super.key, required this.onPressed, this.kind = 'primary', this.icon});
  final String label;
  final VoidCallback? onPressed;

  /// primary | secondary | danger
  final String kind;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final (bg, fg, border) = switch (kind) {
      'danger' => (Colors.transparent, tk.red, tk.red),
      'secondary' => (tk.chipBg, tk.text, tk.border),
      _ => (tk.primary, Colors.white, tk.primary),
    };
    return SizedBox(
      width: double.infinity,
      child: TextButton.icon(
        onPressed: onPressed,
        icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 18, color: fg),
        label: Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700)),
        style: TextButton.styleFrom(
          backgroundColor: bg,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gs.rMd), side: BorderSide(color: border)),
        ),
      ),
    );
  }
}

/// A themed text field (css .form-input)
class GsField extends StatelessWidget {
  const GsField({super.key, this.controller, this.hint, this.keyboard, this.obscure = false, this.maxLength, this.onChanged, this.enabled = true, this.maxLines = 1, this.prefix, this.suffix, this.formatters, this.autofillHints});
  final TextEditingController? controller;
  final String? hint;
  final TextInputType? keyboard;
  final bool obscure;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final int maxLines;
  final String? prefix;
  final Widget? suffix;
  final List<TextInputFormatter>? formatters;
  final Iterable<String>? autofillHints;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final b = OutlineInputBorder(borderRadius: BorderRadius.circular(Gs.rMd), borderSide: BorderSide(color: tk.border));
    return TextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      keyboardType: keyboard,
      maxLength: maxLength,
      maxLines: maxLines,
      onChanged: onChanged,
      inputFormatters: formatters,
      autofillHints: autofillHints,
      style: TextStyle(color: tk.text),
      decoration: InputDecoration(
        counterText: '',
        hintText: hint,
        prefixText: prefix == null ? null : '$prefix ',
        suffixIcon: suffix,
        filled: true,
        fillColor: tk.inputBg,
        border: b,
        enabledBorder: b,
        focusedBorder: b.copyWith(borderSide: BorderSide(color: tk.primary, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }
}

/// A page with an app bar, back button and a padded list (the account pages share it)
class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.title, required this.children, this.actions, this.onRefresh});
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final Future<void> Function()? onRefresh;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    Widget list = ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 32), children: children);
    if (onRefresh != null) list = RefreshIndicator(onRefresh: onRefresh!, child: list);
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions, backgroundColor: Colors.transparent, foregroundColor: tk.text, elevation: 0),
      body: SafeArea(child: list),
    );
  }
}

/// A group logo (round picture) or its first letter on the app colours (js groupLogoHtml)
class GroupLogo extends ConsumerWidget {
  const GroupLogo({super.key, required this.group, this.size = 36});
  final GroupDoc? group;
  final double size;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    Widget letter() => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [tk.primary, tk.accent])),
          child: Text(((group?.name ?? '?').isEmpty ? '?' : String.fromCharCode((group?.name ?? '?').runes.first).toUpperCase()),
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * .45)),
        );
    final logo = group?.logo;
    if (logo == null) return letter();
    return ref.watch(imageBytesProvider(logo)).when(
          data: (b) => b == null ? letter() : ClipOval(child: Image.memory(b, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true)),
          loading: letter,
          error: (_, _) => letter(),
        );
  }
}
