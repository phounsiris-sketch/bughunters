#!/usr/bin/env python3
"""Generates lib/core/theme/app_tokens.dart and app_palettes.dart from the web css/styles.css.

Reads the :root block, [data-theme="light"], body[data-palette=...] (5 dark palettes incl. navy = :root),
body[data-theme="light"][data-lpalette=...] (5 light palettes incl. mint = [data-theme="light"]) and
body[data-special=...] (8 specials). Names and colours only: effects (canvas painters, backgrounds) come later in P1.

Run from the repo root:  python3 flutter_app/tool/gen_tokens.py [path/to/styles.css]
The output is committed; run this again only when the web palettes change.
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
css_path = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "css" / "styles.css"
css = css_path.read_text(encoding="utf-8")
OUT = ROOT / "flutter_app" / "lib" / "core" / "theme"


def block(selector_re, start=0):
    m = re.compile(selector_re + r"\s*\{", re.M).search(css, start)
    if not m:
        raise SystemExit("css block not found: " + selector_re)
    i, depth = m.end(), 1
    while depth:
        ch = css[i]
        depth += (ch == "{") - (ch == "}")
        i += 1
    return css[m.end(): i - 1]


def decls(text):
    out = {}
    for m in re.finditer(r"(--[a-z0-9-]+)\s*:\s*([^;]+);", text):
        out[m.group(1)] = m.group(2).strip()
    return out


root = decls(block(r"^:root"))
light_base = decls(block(r'^\[data-theme="light"\]'))
dark = {"navy": dict(root)}
for pid in ["violet", "court", "clean", "midnight"]:
    d = dict(root)
    d.update(decls(block(r'^body\[data-palette="%s"\]:not\(\[data-theme="light"\]\)' % pid)))
    dark[pid] = d
light = {"mint": {**root, **light_base}}
for pid in ["lilac", "sky", "paper", "sunrise"]:
    d = {**root, **light_base}
    d.update(decls(block(r'^body\[data-theme="light"\]\[data-lpalette="%s"\]' % pid)))
    light[pid] = d
special = {}
for sid in ["halloween", "cny", "orbs", "pirate", "reaper", "doraemon", "valentine", "jujutsu"]:
    text = block(r'^body\[data-special="%s"\]:not\(\[data-theme="light"\]\)' % sid)
    d = dict(root)
    d.update(decls(text))
    # simple vertical backdrop: background-image: linear-gradient(180deg, #a 0%, #b 60%, #c 100%) as the only layer
    m = re.search(r"background-image:\s*linear-gradient\(180deg,([^)]*)\)\s*;", text)
    d["_backdrop"] = re.findall(r"#[0-9a-fA-F]{6}", m.group(1)) if m else []
    special[sid] = d


def color(v):
    v = v.strip()
    m = re.fullmatch(r"#([0-9a-fA-F]{6})", v)
    if m:
        return "Color(0xFF%s)" % m.group(1).upper()
    m = re.fullmatch(r"rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([\d.]+)\s*)?\)", v)
    if m:
        r, g, b = (int(m.group(i)) for i in (1, 2, 3))
        a = float(m.group(4)) if m.group(4) is not None else 1.0
        return "Color(0x%02X%02X%02X%02X)" % (round(a * 255), r, g, b)
    raise SystemExit("cannot parse colour: " + v)


def gradient(v):
    v = v.strip()
    m = re.fullmatch(r"linear-gradient\(\s*(\d+)deg\s*,\s*(#[0-9a-fA-F]{6})\s+0%\s*,\s*(#[0-9a-fA-F]{6})\s+100%\s*\)", v) \
        or re.fullmatch(r"linear-gradient\(\s*(\d+)deg\s*,\s*(#[0-9a-fA-F]{6})\s*,\s*(#[0-9a-fA-F]{6})\s*\)", v)
    if m:
        import math
        ang = math.radians(int(m.group(1)))
        dx, dy = math.sin(ang), -math.cos(ang)
        return "LinearGradient(begin: Alignment(%.3f, %.3f), end: Alignment(%.3f, %.3f), colors: [%s, %s])" % (
            -dx, -dy, dx, dy, color(m.group(2)), color(m.group(3)))
    c = color(v)  # a solid colour: a gradient of one colour
    return "LinearGradient(colors: [%s, %s])" % (c, c)


def shadow(v):
    m = re.fullmatch(r"(-?\d+)(?:px)?\s+(-?\d+)(?:px)?\s+(\d+)(?:px)?\s+(rgba?\([^)]*\))", v.strip())
    if not m:
        raise SystemExit("cannot parse shadow: " + v)
    return "[BoxShadow(color: %s, offset: Offset(%s, %s), blurRadius: %s)]" % (color(m.group(4)), m.group(1), m.group(2), m.group(3))


# (dart field, css var, kind, doc)
FIELDS = [
    ("primary", "--primary", "c", "Main brand colour (buttons, links)"),
    ("primaryLight", "--primary-light", "c", "Lighter primary"),
    ("accent", "--accent", "c", "Accent: highlights, numbers, active text"),
    ("blue", "--blue", "c", "Secondary blue (css --blue, differs per palette)"),
    ("orange", "--orange", "c", "Warning orange"),
    ("red", "--red", "c", "Danger red"),
    ("shareGreen", "--share-green", "c", "Share / messenger green"),
    ("bg", "--bg", "c", "Page background"),
    ("surface", "--surface", "c", "Inner box between page and card"),
    ("card", "--card", "c", "Card"),
    ("border", "--border", "c", "Border"),
    ("controlBorder", "--control-border", "c", "Border of inputs and controls (specials only; others use border)"),
    ("text", "--text", "c", "Primary text"),
    ("textSecondary", "--text-secondary", "c", "Secondary text"),
    ("textMuted", "--text-muted", "c", "Muted text"),
    ("textDim", "--text-dim", "c", "Dim text"),
    ("inputBg", "--input-bg", "c", "Input background"),
    ("chipBg", "--chip-bg", "c", "Chip background"),
    ("cardShadow", "--card-shadow", "s", "Card shadow"),
    ("pollCardBg", "--poll-card-bg", "g", "Poll card gradient"),
    ("pollCardBorder", "--poll-card-border", "c", "Poll card border"),
    ("pollOptionBg", "--poll-option-bg", "c", "Poll option background"),
    ("payBannerBg", "--pay-banner-bg", "g", "Pay banner gradient"),
]
# tokens that are the same in every palette (css has them as plain colours in components)
FIXED = [
    ("navDot", "Color(0xFFF8FAFC)", "Color(0xFFFFFFFF)", "Bubble of the active nav item"),
    ("cRemind", "Color(0xFFF59E0B)", None, "Bell: reminder chip"),
    ("cNotif", "Color(0xFF60A5FA)", None, "Bell: notification chip"),
    ("podGold", "Color(0xFFF5C542)", None, "Podium 1st colour"),
    ("podGoldBg", "Color(0x52F5C542)", None, "Podium 1st fill"),
    ("podSilver", "Color(0xFFC9D2DE)", None, "Podium 2nd colour"),
    ("podSilverBg", "Color(0x47C9D2DE)", None, "Podium 2nd fill"),
    ("podBronze", "Color(0xFFD08A4C)", None, "Podium 3rd colour"),
    ("podBronzeBg", "Color(0x4DD08A4C)", None, "Podium 3rd fill"),
    ("stUpcoming", "Color(0xFF2563EB)", None, "Status chip: upcoming (solid, white text)"),
    ("stCosts", "Color(0xFFD97706)", None, "Status chip: costs to enter"),
    ("stUnpaid", "Color(0xFFDC2626)", None, "Status chip: unpaid"),
    ("stSettled", "Color(0xFF16A34A)", None, "Status chip: settled"),
    ("stUpcomingText", "Color(0xFF60A5FA)", "Color(0xFF1D4ED8)", "Status text on a tinted chip: upcoming"),
    ("stCostsText", "Color(0xFFF59E0B)", "Color(0xFFB45309)", "Status text on a tinted chip: costs"),
    ("stUnpaidText", "Color(0xFFF87171)", "Color(0xFFB91C1C)", "Status text on a tinted chip: unpaid"),
    ("stSettledText", "Color(0xFF4ADE80)", "Color(0xFF15803D)", "Status text on a tinted chip: settled"),
    ("vizCourt", "Color(0xFF3987E5)", "Color(0xFF2A78D6)", "Spending chart: court"),
    ("vizShuttle", "Color(0xFFD95926)", "Color(0xFFEB6834)", "Spending chart: shuttle"),
    ("vizOther", "Color(0xFF199E70)", "Color(0xFF1BAF7A)", "Spending chart: other"),
    ("vizDinner", "Color(0xFFC98500)", "Color(0xFFEDA100)", "Spending chart: dinner"),
]


def conv(kind, v):
    return {"c": color, "g": gradient, "s": shadow}[kind](v)


def tokens_of(d, light_mode):
    vals = {}
    for name, var, kind, _ in FIELDS:
        v = d.get(var)
        if v is None and name == "controlBorder":
            v = d["--border"]
        if v is None and name == "shareGreen":
            v = "#25D366"
        vals[name] = conv(kind, v)
    for name, dark_v, light_v, _ in FIXED:
        vals[name] = (light_v if (light_mode and light_v) else dark_v)
    return vals


# ------------------------------------------------------------------ app_tokens.dart
doc_fields = FIELDS + [(n, None, "f", dd) for n, _, _, dd in FIXED]
lines = []
w = lines.append
w("// GENERATED by tool/gen_tokens.py from css/styles.css. Do not edit by hand.")
w("// Names and colours only; effects come later (P1).")
w("import 'package:material_ui/material_ui.dart';")
w("")
w("import 'app_palettes.dart';")
w("")
w("/// Colour tokens of one palette (the web CSS variables of :root / body[data-palette] / [data-lpalette] / [data-special]).")
w("/// Read them with `AppTokens.of(context)`; the active palette is a ThemeExtension.")
w("@immutable")
w("class AppTokens extends ThemeExtension<AppTokens> {")
w("  const AppTokens({")
for n, _, k, _ in doc_fields:
    w("    required this.%s," % n)
w("  });")
w("")
types = {"c": "Color", "f": "Color", "s": "List<BoxShadow>", "g": "LinearGradient"}
for n, _, k, dd in doc_fields:
    w("  /// %s" % dd)
    w("  final %s %s;" % (types[k], n))
w("")
w("  /// The active tokens of this context; the navy dark palette when the theme has none.")
w("  static AppTokens of(BuildContext context) => Theme.of(context).extension<AppTokens>() ?? AppPalettes.navy;")
w("")
w("  /// css `--nav-ico`: solid primary darkened toward navy until it holds contrast on the nav circle")
w("  Color get navIco => Color.lerp(const Color(0xFF0B1220), primary, 0.62)!;")
w("")
w("  /// css `--accent-rgb` as a colour with alpha, e.g. accentWith(0.18)")
w("  Color accentWith(double opacity) => accent.withValues(alpha: opacity);")
w("")
w("  @override")
w("  AppTokens copyWith({")
for n, _, k, _ in doc_fields:
    w("    %s? %s," % (types[k], n))
w("  }) {")
w("    return AppTokens(")
for n, _, k, _ in doc_fields:
    w("      %s: %s ?? this.%s," % (n, n, n))
w("    );")
w("  }")
w("")
w("  @override")
w("  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {")
w("    if (other is! AppTokens) return this;")
w("    return AppTokens(")
for n, _, k, _ in doc_fields:
    if k in ("c", "f"):
        w("      %s: Color.lerp(%s, other.%s, t)!," % (n, n, n))
    elif k == "s":
        w("      %s: BoxShadow.lerpList(%s, other.%s, t)!," % (n, n, n))
    else:
        w("      %s: LinearGradient.lerp(%s, other.%s, t)!," % (n, n, n))
w("    );")
w("  }")
w("}")
(OUT / "app_tokens.dart").write_text("\n".join(lines) + "\n", encoding="utf-8")

# ------------------------------------------------------------------ app_palettes.dart
L = []
w = L.append
w("// GENERATED by tool/gen_tokens.py from css/styles.css. Do not edit by hand.")
w("import 'package:material_ui/material_ui.dart';")
w("")
w("import 'app_tokens.dart';")
w("")
w("/// The 10 palettes of the web app (5 dark, 5 light). Navy is the web default dark, mint the default light.")
w("class AppPalettes {")
w("  AppPalettes._();")
w("")


def emit(const_name, d, light_mode, doc):
    vals = tokens_of(d, light_mode)
    w("  /// %s" % doc)
    w("  static const AppTokens %s = AppTokens(" % const_name)
    for n, _, _, _ in doc_fields:
        w("    %s: %s," % (n, vals[n]))
    w("  );")
    w("")


for pid in ["navy", "violet", "court", "clean", "midnight"]:
    emit(pid, dark[pid], False, "Dark palette: %s" % pid)
for pid in ["mint", "lilac", "sky", "paper", "sunrise"]:
    emit(pid, light[pid], True, "Light palette: %s" % pid)
for sid in special:
    emit("sp" + sid.capitalize(), special[sid], False, "Special theme tokens: %s (always dark)" % sid)
w("  /// Dark palette ids in picker order")
w("  static const List<String> darkIds = ['navy', 'violet', 'court', 'clean', 'midnight'];")
w("")
w("  /// Light palette ids in picker order")
w("  static const List<String> lightIds = ['mint', 'lilac', 'sky', 'paper', 'sunrise'];")
w("")
w("  /// Palette by id (dark or light); null when unknown")
w("  static AppTokens? byId(String id) => _byId[id];")
w("")
w("  static const Map<String, AppTokens> _byId = {")
for pid in ["navy", "violet", "court", "clean", "midnight", "mint", "lilac", "sky", "paper", "sunrise"]:
    w("    '%s': %s," % (pid, pid))
w("  };")
w("")
w("  /// Tokens of a special theme by its id (halloween, cny, orbs, pirate, reaper, doraemon, valentine, jujutsu)")
w("  static AppTokens? special(String id) => _specials[id];")
w("")
w("  static const Map<String, AppTokens> _specials = {")
for sid in special:
    w("    '%s': sp%s," % (sid, sid.capitalize()))
w("  };")
w("")
w("  /// Plain top-to-bottom backdrop colours of a special theme (css background-image linear-gradient(180deg, ...)).")
w("  /// Empty when the backdrop is a layered scene (halloween); P1 paints those with the effects.")
w("  static const Map<String, List<Color>> specialBackdrop = {")
for sid in special:
    cols = ", ".join(color(c) for c in special[sid]["_backdrop"])
    w("    '%s': [%s]," % (sid, cols))
w("  };")
w("}")
(OUT / "app_palettes.dart").write_text("\n".join(L) + "\n", encoding="utf-8")
print("wrote", OUT / "app_tokens.dart", OUT / "app_palettes.dart")
