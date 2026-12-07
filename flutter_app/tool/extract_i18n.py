#!/usr/bin/env python3
"""Extract the EN and LA strings of the web app into flutter_app/assets/i18n/en.json and la.json.

Source of truth: js/i18n.js on origin/main (the `translations` object: `en: {...}` and `la: {...}`).
The file is evaluated by node in an empty sandbox (it is plain data plus tiny helpers), so quoting,
escapes, duplicate keys and multi-line values behave exactly as in the browser. Keys are kept as they
are (about 2,050 per language, camelCase like loginTitle, tabPlayers, lsSingleGame): QA docs and the owner's
Lao review map 1:1. Key order of the source is kept.

Usage (repo root):
    python3 flutter_app/tool/extract_i18n.py                      # reads origin/main:js/i18n.js
    python3 flutter_app/tool/extract_i18n.py --ref origin/main
    python3 flutter_app/tool/extract_i18n.py --file js/i18n.js    # a local file instead of a git ref
Needs: python3, node, and git for --ref. The output is committed; run again when the web strings change.

Flutter-only strings are NOT written here (they would be overwritten): they live in
assets/i18n/fl_en.json and fl_la.json with the prefix `fl_`.
"""
import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "flutter_app" / "assets" / "i18n"

NODE_SCRIPT = r"""
var vm = require("vm"), fs = require("fs");
var src = fs.readFileSync(process.argv[1], "utf8");
var ctx = { localStorage: { getItem: function () { return null; }, setItem: function () {} }, document: {}, window: {}, console: console };
vm.createContext(ctx);
vm.runInContext(src, ctx, { filename: "i18n.js" });
var T = ctx.translations;
if (!T || !T.en || !T.la) { console.error("translations.en / translations.la not found"); process.exit(2); }
process.stdout.write(JSON.stringify({ en: T.en, la: T.la }));
"""


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--ref", default="origin/main", help="git ref to read js/i18n.js from (default origin/main)")
    ap.add_argument("--file", help="read this file instead of a git ref")
    args = ap.parse_args()

    if args.file:
        src_path = Path(args.file)
        label = str(src_path)
    else:
        text = subprocess.run(["git", "show", "%s:js/i18n.js" % args.ref], cwd=ROOT, check=True,
                              capture_output=True, text=True, encoding="utf-8").stdout
        tmp = tempfile.NamedTemporaryFile("w", suffix=".js", delete=False, encoding="utf-8")
        tmp.write(text)
        tmp.close()
        src_path = Path(tmp.name)
        sha = subprocess.run(["git", "rev-parse", "--short", args.ref], cwd=ROOT, capture_output=True, text=True).stdout.strip()
        label = "%s (%s)" % (args.ref, sha)

    res = subprocess.run(["node", "-e", NODE_SCRIPT, str(src_path)], capture_output=True, text=True, encoding="utf-8")
    if res.returncode != 0:
        sys.exit("node failed: " + res.stderr)
    data = json.loads(res.stdout)

    OUT.mkdir(parents=True, exist_ok=True)
    for lang in ("en", "la"):
        clean = {}
        for k, v in data[lang].items():
            if isinstance(v, str):
                clean[k] = v
            else:
                print("skip non-string %s.%s" % (lang, k))
        (OUT / ("%s.json" % lang)).write_text(json.dumps(clean, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        print("%s: %d keys" % (lang, len(clean)))
    missing_la = [k for k in data["en"] if k not in data["la"]]
    missing_en = [k for k in data["la"] if k not in data["en"]]
    print("source:", label)
    print("keys in EN but not in LA: %d" % len(missing_la), missing_la[:10])
    print("keys in LA but not in EN: %d" % len(missing_en), missing_en[:10])


if __name__ == "__main__":
    main()
