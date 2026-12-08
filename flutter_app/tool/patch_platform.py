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

# minSdk >= 23 (firebase_auth/messaging, local_auth). Only the untouched template form is rewritten, so reruns do nothing.
for g in gradle:
    def minsdk(s, g=g):
        if g.endswith(".kts"):
            return re.sub(r"minSdk(Version)?\s*=\s*flutter\.minSdkVersion", "minSdk = maxOf(flutter.minSdkVersion, 23)", s)
        return re.sub(r"minSdk(Version)?\s+flutter\.minSdkVersion", "minSdkVersion Math.max(flutter.minSdkVersion, 23)", s)
    edit(g, minsdk)

PERMS = [
    '<uses-permission android:name="android.permission.INTERNET"/>',
    '<uses-permission android:name="android.permission.USE_BIOMETRIC"/>',
    '<uses-permission android:name="android.permission.CAMERA"/>',
    '<uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>',
    '<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>',
    '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>',
    '<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>',
    '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>',
]
CHANNEL = '<meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="godsmash_default"/>'


def manifest(s):
    s = s.replace('android:label="godsmash"', 'android:label="Godsmash"')
    add = [p for p in PERMS if re.search(re.escape(re.search(r'android:name="([^"]+)"', p).group(1)) + '"', s) is None]
    if add:
        s = s.replace("<application", "\n    ".join(add) + "\n    <application", 1)
    if "default_notification_channel_id" not in s:
        s = s.replace("</application>", "    " + CHANNEL + "\n    </application>", 1)
    return s


edit("android/app/src/main/AndroidManifest.xml", manifest)

# MainActivity must extend FlutterFragmentActivity (local_auth biometric prompt)
kt = glob.glob("android/app/src/main/kotlin/**/MainActivity.kt", recursive=True)
assert kt, "no MainActivity.kt"
for k in kt:
    edit(k, lambda s: re.sub(r"\bFlutterActivity\b", "FlutterFragmentActivity", s))
    assert "FlutterFragmentActivity" in open(k, encoding="utf-8").read(), "MainActivity not patched"

# iOS bundle id (also the RunnerTests id, which starts with the same text)
pbx = "ios/Runner.xcodeproj/project.pbxproj"
edit(pbx, lambda s: s.replace(OLD, NEW))
assert NEW in open(pbx, encoding="utf-8").read(), "bundle id not patched"


def plist(s):
    s = re.sub(r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)", r"\g<1>Godsmash\g<2>", s)
    return re.sub(r"(<key>CFBundleName</key>\s*<string>)[^<]*(</string>)", r"\g<1>Godsmash\g<2>", s)


IOS_KEYS = {
    "NSFaceIDUsageDescription": "Godsmash uses Face ID to unlock the app.",
    "NSCameraUsageDescription": "Godsmash uses the camera to take player photos.",
    "NSPhotoLibraryUsageDescription": "Godsmash reads your photos so you can pick player pictures.",
    "NSLocationWhenInUseUsageDescription": "Godsmash uses your location to tag where a game was played.",
}


def plist_perms(s):
    for k, v in IOS_KEYS.items():
        if "<key>" + k + "</key>" not in s:
            s = s.replace("</dict>\n</plist>", "\t<key>%s</key>\n\t<string>%s</string>\n</dict>\n</plist>" % (k, v), 1)
    return s


edit("ios/Runner/Info.plist", lambda s: plist_perms(plist(s)))
for k in IOS_KEYS:
    assert k in open("ios/Runner/Info.plist", encoding="utf-8").read(), k + " missing in Info.plist"
