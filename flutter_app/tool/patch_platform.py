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


# ---------------------------------------------------------------------------------------- permissions + plugins (P1-P6)
ANDROID_PERMS = [
    "android.permission.INTERNET",
    "android.permission.USE_BIOMETRIC",
    "android.permission.CAMERA",
    "android.permission.READ_MEDIA_IMAGES",
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.POST_NOTIFICATIONS",
]
CHANNEL_META = (
    '        <meta-data android:name="com.google.firebase.messaging.default_notification_channel_id"\n'
    '            android:value="godsmash_default" />\n'
)


def manifest(s):
    perms = "".join(
        '    <uses-permission android:name="%s" />\n' % p for p in ANDROID_PERMS if p not in s
    )
    # gal (Save image): Android 9 and older need write access; 10+ saves through MediaStore with no permission
    if "WRITE_EXTERNAL_STORAGE" not in s:
        perms += '    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28" />\n'
    if perms:
        s = re.sub(r"(<manifest[^>]*>\n)", lambda m: m.group(1) + perms, s, count=1)
    if "godsmash_default" not in s:
        s = s.replace("</application>", CHANNEL_META + "    </application>", 1)
    return s


edit("android/app/src/main/AndroidManifest.xml", manifest)
_m = open("android/app/src/main/AndroidManifest.xml", encoding="utf-8").read()
assert "USE_BIOMETRIC" in _m and "godsmash_default" in _m, "manifest not patched"

# local_auth needs FlutterFragmentActivity
for path in glob.glob("android/app/src/main/**/MainActivity.*", recursive=True):
    def activity(s):
        s = s.replace("import io.flutter.embedding.android.FlutterActivity",
                      "import io.flutter.embedding.android.FlutterFragmentActivity")
        return re.sub(r":\s*FlutterActivity\(\)", ": FlutterFragmentActivity()", s)
    edit(path, activity)
    assert "FlutterFragmentActivity" in open(path, encoding="utf-8").read(), "MainActivity not patched"


# firebase needs minSdk 23; flutter_local_notifications needs core library desugaring
def gradle_plugins(s, kts):
    s = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 23", s)
    s = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 23", s)
    # flutter_local_notifications + androidx.core 1.19 need compileSdk 37
    s = re.sub(r"compileSdk\s*=\s*flutter\.compileSdkVersion", "compileSdk = 37", s)
    s = re.sub(r"compileSdkVersion\s+flutter\.compileSdkVersion", "compileSdkVersion 37", s)
    if "oreLibraryDesugaring" not in s:
        flag = "isCoreLibraryDesugaringEnabled = true" if kts else "coreLibraryDesugaringEnabled true"
        s = re.sub(r"(compileOptions\s*\{)", lambda m: m.group(1) + "\n        " + flag, s, count=1)
        dep = 'coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")' if kts else 'coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.1.4"'
        s += "\ndependencies {\n    " + dep + "\n}\n"
    return s


for g in gradle:
    edit(g, lambda s, g=g: gradle_plugins(s, g.endswith(".kts")))
    assert "oreLibraryDesugaring" in open(g, encoding="utf-8").read(), "desugaring not patched in " + g


def plist_perms(s):
    keys = {
        "NSFaceIDUsageDescription": "Godsmash uses Face ID to unlock the app.",
        "NSCameraUsageDescription": "Godsmash uses the camera to take a profile or session photo.",
        "NSPhotoLibraryUsageDescription": "Godsmash reads your photos so you can pick a profile or session picture.",
        "NSPhotoLibraryAddUsageDescription": "Godsmash saves share cards to your photos.",
        "NSLocationWhenInUseUsageDescription": "Godsmash uses your location to find courts and restaurants near you.",
    }
    add = "".join("\t<key>%s</key>\n\t<string>%s</string>\n" % (k, v) for k, v in keys.items() if k not in s)
    return s.replace("</dict>\n</plist>", add + "</dict>\n</plist>", 1) if add else s


edit("ios/Runner/Info.plist", plist_perms)
assert "NSFaceIDUsageDescription" in open("ios/Runner/Info.plist", encoding="utf-8").read(), "Info.plist not patched"
