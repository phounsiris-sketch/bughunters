import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../models/core_models.dart';
import '../state/providers.dart';
import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import 'gs_avatar.dart';
import 'gs_pressable.dart';

/// Photo source -> ImageProvider: an https address, a data URL, or an "img:{id}" reference (images/{id}, cached per run).
/// null while loading or when there is nothing to show (js avatarHtml then draws the initial).
final gsAvatarImageProvider = FutureProvider.family<ImageProvider?, String>((ref, src) async {
  ImageProvider? fromData(String d) {
    final i = d.indexOf('base64,');
    if (!d.startsWith('data:image/') || i < 0) return null;
    try {
      return MemoryImage(base64Decode(d.substring(i + 7)));
    } catch (_) {
      return null;
    }
  }

  if (src.startsWith('data:')) return fromData(src);
  if (src.startsWith('https://') || src.startsWith('http://')) return NetworkImage(src);
  final id = ImageDoc.idOf(src);
  if (id == null) return null;
  final doc = await ref.watch(reposProvider).images.getDoc(id);
  return doc == null ? null : fromData(doc.data);
});

/// js lsMockName: the practice players __p1__ .. __p6__ show their number
String? gsMockDigit(String? uid) => RegExp(r'^__p([1-6])__$').firstMatch(uid ?? '')?.group(1);

/// js plainUserName: name, else the start of the email, else "Unknown player"
String gsPlainName(UserDoc? u) {
  if (u == null) return t('unknownPlayer');
  if (u.displayName.isNotEmpty) return u.displayName;
  if (u.email.isNotEmpty) return u.email.split('@').first;
  return t('unknownPlayer');
}

/// THE person avatar: the Flutter twin of js `avatarHtml(uid, size, frame)`. The caller passes only the uid.
/// It finds the person itself (usersByIdProvider), then: photo -> coloured initial (colorFor(uid)); a practice player
/// shows its number; the person's own frame ring (size >= 22; gold crown and court shuttle from 56).
///
/// [frame]: null = the person's own frame (web `undefined`), '' = none, or gold | court | neon | dash (the chooser).
/// [user] skips the lookup (a caller that already holds the doc). [fallbackName] / [fallbackUrl] are used only when the
/// person is not in the users list (e.g. a name the screen already knows).
class GsPersonAvatar extends ConsumerWidget {
  const GsPersonAvatar({super.key, required this.uid, this.size = 32, this.frame, this.user, this.fallbackName, this.fallbackUrl});

  final String? uid;
  final double size;
  final String? frame;
  final UserDoc? user;
  final String? fallbackName;
  final String? fallbackUrl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = uid ?? '';
    final u = user ?? ref.watch(usersByIdProvider.select((m) => m[id]));
    final url = u?.avatarUrl ?? (u == null ? fallbackUrl : null);
    final image = (url == null || url.isEmpty) ? null : ref.watch(gsAvatarImageProvider(url)).value;
    var name = u != null ? gsPlainName(u) : ((fallbackName ?? '').isNotEmpty ? fallbackName! : gsPlainName(null));
    final mock = gsMockDigit(id);
    if (mock != null) name = mock;
    return GsAvatar(name: name, uid: id, image: image, size: size, frame: gsFrameFromName(frame ?? u?.frame));
  }
}

/// Photo AND name together (web personHtml / css `.person-chip`): the avatar, 6 px, the name 13 / 600.
class GsPersonName extends ConsumerWidget {
  const GsPersonName(this.uid, {super.key, this.size = 24, this.suffix, this.onTap, this.style, this.fallbackName});

  final String? uid;
  final double size;
  final String? suffix;
  final VoidCallback? onTap;
  final TextStyle? style;
  final String? fallbackName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = uid ?? '';
    final u = ref.watch(usersByIdProvider.select((m) => m[id]));
    var name = u != null ? gsPlainName(u) : ((fallbackName ?? '').isNotEmpty ? fallbackName! : gsPlainName(null));
    if (gsMockDigit(id) != null) name = t('lsMockPlayer', {'n': gsMockDigit(id)!});
    final tk = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        GsPersonAvatar(uid: id, size: size, user: u, fallbackName: fallbackName),
        const SizedBox(width: 6),
        Flexible(child: Text(suffix == null ? name : '$name · $suffix', overflow: TextOverflow.ellipsis, style: style ?? GsText.body.copyWith(color: tk.text, fontSize: 13, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}
