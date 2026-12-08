import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';

const double navH = 66;
const double navGap = 4;
const double navInset = 12;
const double navLift = 36;
const double humpW = 88;
const double barRadius = 26;

/// css .bottom-nav --nav-dot: #f8fafc (white in light mode); the palette token is not near-white in every dark theme
const Color _navDotDark = Color(0xFFF8FAFC);

class NavItemSpec {
  const NavItemSpec(this.tab, this.labelKey, this.icon, this.path, {this.badge = 0});
  final NavTab tab;
  final String labelKey;
  final String icon;
  final String path;
  final int badge;
}

/// The floating rounded bar (js .bottom-nav): a rounded rectangle, one bulge ("hump") that rises above its top edge and
/// slides under the active item, and a raised bubble with the active icon. Slots are equal; the bar has 3 or 5 slots.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({super.key, required this.items, required this.active, required this.onTap, this.reduceMotion = false});
  final List<NavItemSpec> items;
  final NavTab? active;
  final ValueChanged<NavItemSpec> onTap;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final dur = reduceMotion ? Duration.zero : const Duration(milliseconds: 420);
    return SizedBox(
      height: navH,
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final padX = 34.0;
        final slot = (w - padX * 2) / items.length;
        final idx = items.indexWhere((i) => i.tab == active);
        final on = idx >= 0;
        final cx = on ? padX + slot * idx + slot / 2 : w + humpW + 40;
        final half = humpW / 2;
        final rl = on ? (cx - half).clamp(0.0, barRadius) : barRadius;
        final rr = on ? (w - cx - half).clamp(0.0, barRadius) : barRadius;
        return Stack(clipBehavior: Clip.none, children: [
          // the bar (corners next to the hump flatten, like the web)
          Positioned.fill(
            child: AnimatedContainer(
              duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 400),
              curve: Curves.easeOut,
              decoration: BoxDecoration(
                color: k.surface,
                borderRadius: BorderRadius.only(topLeft: Radius.circular(rl), topRight: Radius.circular(rr), bottomLeft: const Radius.circular(barRadius), bottomRight: const Radius.circular(barRadius)),
                border: Border(top: BorderSide(color: k.border)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.28 : 0.14), blurRadius: dark ? 24 : 22, offset: const Offset(0, 8))],
              ),
            ),
          ),
          // the hump
          AnimatedPositioned(
            key: const ValueKey('navHump'),
            duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 400),
            curve: const Cubic(0.34, 1.2, 0.64, 1),
            top: -14,
            left: cx - half,
            width: humpW,
            height: 16,
            child: CustomPaint(painter: _HumpPainter(k.surface, k.border)),
          ),
          for (var i = 0; i < items.length; i++)
            Positioned(
              left: padX + slot * i,
              width: slot,
              top: 0,
              height: navH,
              child: _NavItem(spec: items[i], active: items[i].tab == active, onTap: () => onTap(items[i]), dur: dur),
            ),
        ]);
      }),
    );
  }
}

/// saturate(.78)
const ColorFilter _desat = ColorFilter.matrix(<double>[
  0.8394, 0.1432, 0.0144, 0, 0, //
  0.0394, 0.9432, 0.0144, 0, 0, //
  0.0394, 0.1432, 0.8144, 0, 0, //
  0, 0, 0, 1, 0,
]);

class _NavItem extends StatelessWidget {
  const _NavItem({required this.spec, required this.active, required this.onTap, required this.dur});
  final NavItemSpec spec;
  final bool active;
  final VoidCallback onTap;
  final Duration dur;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final light = Theme.of(context).brightness == Brightness.light;
    final label = context.t(spec.labelKey);
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: ExcludeSemantics(
        child: InkWell(
          key: ValueKey('nav-${spec.tab.name}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
            Positioned(
              top: 10,
              child: AnimatedSlide(
                duration: dur,
                curve: const Cubic(0.34, 1.56, 0.64, 1),
                offset: Offset(0, active ? -28 / 28 : 0),
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                    // the bubble is 52 wide inside a 28 box (css .nav-icon::before): positioned so the box does not clamp it
                    Positioned(
                      left: -12,
                      top: -12,
                      width: 52,
                      height: 52,
                      child: AnimatedScale(
                      duration: dur,
                      curve: const Cubic(0.34, 1.56, 0.64, 1),
                      scale: active ? 1 : 0.4,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        opacity: active ? 1 : 0,
                        child: Container(
                          key: active ? const ValueKey('navBubble') : null,
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: light ? Colors.white : _navDotDark,
                            // css: 0 0 0 3px surface ring, then the accent glow
                            boxShadow: [BoxShadow(color: k.surface, spreadRadius: 3), BoxShadow(color: k.accent.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 6))],
                          ),
                        ),
                      ),
                    ),
                    ),
                    // css .nav-rich: active ×1.3, inactive opacity .82 and saturation .78
                    Transform.scale(
                      scale: active ? 1.3 : 1,
                      child: Opacity(
                        opacity: active ? 1 : .82,
                        child: ColorFiltered(colorFilter: active ? const ColorFilter.mode(Color(0x00000000), BlendMode.dst) : _desat, child: GsMenuIcon(spec.icon, visual: GsMenuIcon.navVisual, color: active ? k.navIco : k.textMuted)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            Positioned(
              top: 10 + 28 + 2,
              left: 2,
              right: 2,
              child: Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.3, fontWeight: active ? FontWeight.w700 : FontWeight.w600, color: active ? k.accentText(Theme.of(context).brightness) : k.textMuted)),
            ),
            if (spec.badge > 0)
              Positioned(
                top: -2,
                right: 6,
                child: Container(
                  key: ValueKey('navBadge-${spec.tab.name}'),
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(9), border: Border.all(color: k.bg, width: 2)),
                  child: Text(spec.badge > 9 ? '9+' : '${spec.badge}', style: GsText.badge.copyWith(color: Colors.white, fontSize: 11, height: 1)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _HumpPainter extends CustomPainter {
  _HumpPainter(this.fill, this.line);
  final Color fill;
  final Color line;
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 88, sy = size.height / 16;
    Path curve() => Path()
      ..moveTo(0, 14.5 * sy)
      ..cubicTo(18 * sx, 14.5 * sy, 20 * sx, 0.5 * sy, 44 * sx, 0.5 * sy)
      ..cubicTo(68 * sx, 0.5 * sy, 70 * sx, 14.5 * sy, 88 * sx, 14.5 * sy);
    final f = curve()..lineTo(88 * sx, 16 * sy)..lineTo(0, 16 * sy)..close();
    canvas.drawPath(f, Paint()..color = fill);
    canvas.drawPath(curve(), Paint()..color = line..style = PaintingStyle.stroke..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_HumpPainter old) => old.fill != fill || old.line != line;
}
