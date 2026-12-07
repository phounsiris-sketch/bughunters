#!/usr/bin/env python3
"""Run in flutter_app/ right after `flutter create --platforms=android,ios --org app.godsmash --project-name godsmash .`

flutter create builds the id as <org>.<project> = app.godsmash.godsmash. The owner's id is
app.godsmash.badminton, so this rewrites the Android applicationId and the iOS bundle id,
and sets the visible app name. The Android namespace and the Kotlin package stay as generated.
Release signing in the generated Android template already uses the debug key.
"""
import glob
import re

OLD, NEW = "app.godsmash.godsmash", "app.godsmash.badminton"


def edit(path, fn):
    s = open(path, encoding="utf-8").read()
    t = fn(s)
    if t != s:
        open(path, "w", encoding="utf-8").write(t)
        print("patched", path)


# Android applicationId (kts: applicationId = "x", groovy: applicationId "x")
gradle = glob.glob("android/app/build.gradle*")
assert gradle, "no android/app/build.gradle(.kts)"
for g in gradle:
    edit(g, lambda s: re.sub(r'(applicationId\s*=?\s*")' + re.escape(OLD) + '"', r'\g<1>' + NEW + '"', s))
    assert NEW in open(g, encoding="utf-8").read(), "applicationId not patched in " + g

edit("android/app/src/main/AndroidManifest.xml", lambda s: s.replace('android:label="godsmash"', 'android:label="Godsmash"'))

# iOS bundle id (also the RunnerTests id, which starts with the same text)
pbx = "ios/Runner.xcodeproj/project.pbxproj"
edit(pbx, lambda s: s.replace(OLD, NEW))
assert NEW in open(pbx, encoding="utf-8").read(), "bundle id not patched"


def plist(s):
    s = re.sub(r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)", r"\g<1>Godsmash\g<2>", s)
    return re.sub(r"(<key>CFBundleName</key>\s*<string>)[^<]*(</string>)", r"\g<1>Godsmash\g<2>", s)


edit("ios/Runner/Info.plist", plist)
