import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/notifications.dart';
import '../state/providers.dart';
import '../../../core/ui/gs_text_util.dart';
import 'rh_widgets.dart';

/// Open the bell: a panel under the header with the list, the filter chips, "clear all" and the two push rows.
/// Opening marks everything as seen (js toggleNotifications).
Future<void> showBellPanel(BuildContext context, WidgetRef ref) {
  ref.read(notifSeenProvider.notifier).markNow(ref.read(nowFnProvider)());
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: context.t('close'),
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 160),
    // css .notif-panel: under the 46 px header, 10 px from the sides
    pageBuilder: (ctx, _, _) => Padding(padding: EdgeInsets.fromLTRB(10, MediaQuery.of(ctx).padding.top + 46 + 18, 10, 0), child: const Align(alignment: Alignment.topCenter, child: BellPanel())),
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(opacity: anim, child: SlideTransition(position: Tween(begin: const Offset(0, -0.04), end: Offset.zero).animate(anim), child: child)),
  );
}

class BellPanel extends ConsumerStatefulWidget {
  const BellPanel({super.key});
  @override
  ConsumerState<BellPanel> createState() => _BellPanelState();
}

class _BellPanelState extends ConsumerState<BellPanel> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final events = ref.watch(notificationsProvider);
    final seen = ref.read(notifSeenProvider);
    final now = ref.read(nowFnProvider)();
    final counts = {'all': events.length, 'remind': events.where((e) => e.cat == 'remind').length, 'notif': events.where((e) => e.cat == 'notif').length};
    final list = events.where((e) => _filter == 'all' || e.cat == _filter).toList();
    final unseenLog = (ref.watch(pushLatestProvider).value ?? 0) > ref.watch(pushSeenProvider);
    final st = ref.watch(pushStateProvider);
    final maxH = MediaQuery.of(context).size.height * 0.78;
    return Material(
      color: Colors.transparent,
      child: Container(
        key: const ValueKey('bellPanel'),
        constraints: BoxConstraints(maxWidth: 480, maxHeight: maxH),
        decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rMenu), border: Border.all(color: k.border, width: Gs.bw), boxShadow: Gs.shadowMenu),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 4),
            child: Row(children: [
              Expanded(child: Text(hasLao(context.t('notifications')) ? context.t('notifications') : context.t('notifications').toUpperCase(), style: GsText.cardTitle.copyWith(fontSize: 14, color: k.accentText(Theme.of(context).brightness), letterSpacing: hasLao(context.t('notifications')) ? 0 : 2))),
              if (events.isNotEmpty)
                GsPressable(
                  key: const ValueKey('bellClear'),
                  onTap: () => ref.read(notifHiddenProvider.notifier).clearAll(now),
                  child: Padding(padding: const EdgeInsets.all(Gs.s2), child: Row(mainAxisSize: MainAxisSize.min, children: [GsIcon('trash', size: 16, color: k.textMuted), const SizedBox(width: 4), Text(context.t('clearAll'), style: GsText.btnSm.copyWith(color: k.textMuted))])),
                ),
            ]),
          ),
          _PushRow(
            key: const ValueKey('bellPushState'),
            leading: Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: _stColor(st, k))),
            text: '📱 ${context.t('pbThisPhone')}: ${context.t('pbSt_$st')}',
            onTap: () {
              Navigator.of(context).pop();
              showPushStateSheet(context, ref);
            },
          ),
          _PushRow(
            key: const ValueKey('bellPushLog'),
            leading: GsIcon.auto('bell', size: 20),
            text: context.t('pbLogLink'),
            dot: unseenLog,
            last: true,
            onTap: () {
              Navigator.of(context).pop();
              showPushLogSheet(context, ref);
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gs.s3, Gs.s2, Gs.s3, Gs.s1),
            child: Wrap(spacing: Gs.s2, runSpacing: Gs.s2, children: [
              for (final f in [('all', context.t('allWord')), ('remind', context.t('reminders')), ('notif', context.t('notificationsWord'))])
                GsChip('${f.$2} ${counts[f.$1]}', key: ValueKey('bellFilter-${f.$1}'), selected: _filter == f.$1, onTap: () => setState(() => _filter = f.$1)),
            ]),
          ),
          Flexible(
            child: list.isEmpty
                ? Padding(padding: const EdgeInsets.all(24), child: Text(context.t('noNotifications'), textAlign: TextAlign.center, style: GsText.emptyText.copyWith(color: k.textMuted, fontSize: 15)))
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: list.length,
                    itemBuilder: (ctx, i) => _NotifTile(
                      ev: list[i],
                      unread: list[i].time > seen,
                      now: now,
                      onOpen: () {
                        Navigator.of(ctx).pop();
                        context.go(list[i].route);
                      },
                      onDelete: () => ref.read(notifHiddenProvider.notifier).dismiss(list[i].id),
                    ),
                  ),
          ),
        ]),
      ),
    );
  }
}

Color _stColor(String st, AppTokens k) => switch (st) { 'on' => k.stSettled, 'off' => k.cRemind, 'blocked' => k.red, _ => k.textMuted };

class _PushRow extends StatelessWidget {
  const _PushRow({super.key, required this.leading, required this.text, required this.onTap, this.dot = false, this.last = false});
  final Widget leading;
  final String text;
  final VoidCallback onTap;
  final bool dot;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        margin: const EdgeInsets.symmetric(horizontal: Gs.s3 - 4),
        padding: const EdgeInsets.symmetric(horizontal: Gs.s3, vertical: Gs.s2),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: k.border, width: Gs.bw), bottom: last ? BorderSide(color: k.border, width: Gs.bw) : BorderSide.none)),
        child: Row(children: [
          SizedBox(width: 24, child: Center(child: leading)),
          const SizedBox(width: Gs.s3),
          Expanded(child: Text(text, style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w600, fontSize: 16))),
          if (dot) Container(key: const ValueKey('pbNew'), width: 8, height: 8, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(color: k.red, shape: BoxShape.circle)),
          GsIcon('chevron', size: 18, color: k.textMuted),
        ]),
      ),
    );
  }
}

class _NotifTile extends StatelessWidget {
  const _NotifTile({required this.ev, required this.unread, required this.now, required this.onOpen, required this.onDelete});
  final NotifEvent ev;
  final bool unread;
  final int now;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final remind = ev.cat == 'remind';
    final c = remind ? k.cRemind : k.cNotif;
    return Material(
      color: unread ? c.withValues(alpha: remind ? 0.12 : 0.10) : Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: c, width: 3))),
          padding: const EdgeInsets.fromLTRB(10, 8, 0, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 32, height: 32, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: 0.2)), child: GsIcon(ev.icon, size: 18, color: c)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(remind ? context.t('reminderTag') : context.t('notificationTag'), style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w800)),
                Text(ev.text, style: TextStyle(color: k.text, fontSize: 14)),
                Text(timeAgo(ev.time, now, (key, [v]) => context.t(key, v)), style: TextStyle(color: k.textMuted, fontSize: 12)),
              ]),
            ),
            Tooltip(message: context.t('delete'), child: GsPressable(onTap: onDelete, child: Padding(padding: const EdgeInsets.all(Gs.s3), child: GsIcon('close', size: 18, color: k.textMuted)))),
          ]),
        ),
      ),
    );
  }
}

/// js pbOpen: this phone's push state with its explanation. Turning push on or off belongs to the push package (P6).
Future<void> showPushStateSheet(BuildContext context, WidgetRef ref) {
  final st = ref.read(pushStateProvider);
  return showRhSheet<void>(
    context,
    title: '${context.t('pbLabel')}: ${context.t('pbSt_$st')}',
    full: false,
    builder: (ctx) {
      final k = AppTokens.of(ctx);
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ctx.t('pbText_$st'), style: TextStyle(color: k.textSecondary)),
          if (st == 'blocked') ...[
            const SizedBox(height: 8),
            for (final key in ['pbHowAndroid', 'pbHowSamsung', 'pbHowIos']) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• ${ctx.t(key)}', style: TextStyle(color: k.textSecondary))),
          ],
          const SizedBox(height: 12),
          GsButton(
            kind: GsButtonKind.secondary,
            icon: 'bell',
            label: ctx.t('pbLogLink'),
            onPressed: () {
              Navigator.of(ctx).pop();
              showPushLogSheet(context, ref);
            },
          ),
        ]),
      );
    },
  );
}

/// js pbLogHtml kinds
String _kindIcon(String kind) => switch (kind) { 'poll' => 'polls', 'session' => 'sessions', 'payment' => 'wallet', 'invite' || 'group' => 'users', _ => 'bell' };

/// js pbLogGo: pushes carry links like #session=ID, #polls, #payments
String? pushLinkToRoute(String link) {
  if (!RegExp(r'^#[\w=-]{1,100}$').hasMatch(link)) return null;
  final m = RegExp(r'^#session=([\w-]+)').firstMatch(link);
  if (m != null) return Routes.sessionPath(m.group(1)!);
  return switch (link) { '#polls' => '/polls', '#payments' => '/payments', '#public' => '/public', '#buddies' => Routes.publicPath(tab: 'buddies'), '#settings' => '/group-members', _ => null };
}

/// js pbLogOpen: the newest 20 push messages grouped by day. Reading them marks the log as seen.
Future<void> showPushLogSheet(BuildContext context, WidgetRef ref) {
  return showRhSheet<void>(context, title: context.t('pbLogLink'), icon: 'bell', builder: (ctx) => _PushLog(parent: context));
}

class _PushLog extends ConsumerWidget {
  const _PushLog({required this.parent});
  final BuildContext parent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final log = ref.watch(pushLogProvider);
    return log.when(
      loading: () => Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(context.t('loading')))),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(context.t('pbLogErr'), style: TextStyle(color: k.red)),
          const SizedBox(height: 8),
          GsButton(expand: false, onPressed: () => ref.invalidate(pushLogProvider), label: context.t('pbRetry')),
        ]),
      ),
      data: (items) {
        if (items.isNotEmpty) {
          final newest = items.first.atMs ?? 0;
          Future.microtask(() {
            if (newest > ref.read(pushSeenProvider)) ref.read(pushSeenProvider.notifier).markSeen(newest);
          });
        }
        if (items.isEmpty) return Padding(padding: const EdgeInsets.all(24), child: Text(context.t('pbLogEmpty'), textAlign: TextAlign.center, style: TextStyle(color: k.textMuted)));
        final rows = <Widget>[Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(context.t('pbLogHint'), style: TextStyle(color: k.textMuted, fontSize: 13)))];
        var day = '';
        final nowMs = ref.read(nowFnProvider)();
        for (final it in items) {
          final ms = it.atMs ?? nowMs;
          final d = DateTime.fromMillisecondsSinceEpoch(ms);
          final key = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
          if (key != day) {
            day = key;
            final today = DateTime.fromMillisecondsSinceEpoch(nowMs), yest = today.subtract(const Duration(days: 1));
            String kk(DateTime x) => '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
            rows.add(Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: Text(key == kk(today) ? context.t('today') : key == kk(yest) ? context.t('pbYesterday') : fmtDateIso(key, lang: context.lang), style: TextStyle(color: k.textSecondary, fontWeight: FontWeight.w700, fontSize: 13))));
          }
          final ok = it.raw['ok'] != false;
          final route = pushLinkToRoute(it.raw['link'] is String ? it.raw['link'] as String : '');
          rows.add(ListTile(
            onTap: route == null
                ? null
                : () {
                    Navigator.of(context).pop();
                    parent.go(route);
                  },
            leading: GsIcon(_kindIcon(it.kind), size: 24, color: ok ? k.accent : k.red),
            title: Text(it.title, style: TextStyle(color: k.text, fontWeight: FontWeight.w700)),
            subtitle: Text('${it.body}\n${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} · ${ok ? context.t('pbDelivered') : context.t('pbNotDelivered')}', style: TextStyle(color: k.textMuted)),
            isThreeLine: true,
          ));
        }
        return ListView(shrinkWrap: true, children: rows);
      },
    );
  }
}
