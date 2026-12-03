#!/usr/bin/env bash
# The Google Play version: an Android App Bundle (.aab) from Godot 3.6's gradle "custom build",
# targeting Android 16 (API 36, what Play requires of new apps and updates since 31 Aug 2026).
# It is the only build with ads: rewarded ads (AdMob), watched from the main menu for coins.
# The plugin (tools/play/ads) goes into the gradle build here, with its AdMob dependencies and the
# AdMob app id from scripts/ads_config.gd.
# Godot 3.6.2's build template targets API 35, so this raises compileSdk/targetSdk to 36.
# The bundle is signed with the UPLOAD key; Google signs what players get (Play App Signing).
#
# needs: Godot 3.6 + its export templates (android_source.zip), JDK 17, an Android SDK with
#   "platforms;android-36" and "build-tools;36.0.0", and network to services.gradle.org,
#   dl.google.com (google maven) and repo.maven.apache.org.
# make the upload key once (keep it and its password safe, outside the repository):
#   keytool -genkeypair -keystore upload.keystore -alias upload -keyalg RSA -keysize 2048 \
#     -validity 10000 -dname "CN=epikdata"     (password into upload.pass)
#
# usage: tools/play/build_play.sh <godot 3.6 binary> <android sdk> <dir with upload.keystore, upload.pass>
#        [version code] [version name] [out dir]
set -euo pipefail
G="$(realpath "$1")"
SDK="$(realpath "$2")"
K="$(realpath "$3")"
CODE="${4:-47}"
NAME="${5:-4.6}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(realpath -m "${6:-$ROOT/build/play}")"
PKG="${PKG:-com.epikdata.sahur}"   # the Play Store package name: permanent once uploaded
PASS="$(tr -d '\r\n' <"$K/upload.pass")"
VER="$("$G" --version | grep -oE '^[0-9]+\.[0-9]+(\.[0-9]+)?\.[a-z0-9]+' | head -1)"
TPL="$HOME/.local/share/godot/templates/$VER/android_source.zip"
test -f "$TPL" || { echo "no android build template at $TPL"; exit 1; }
W="$(mktemp -d)"
ES="$HOME/.config/godot/editor_settings-3.tres"
cp "$ES" "$W.editor_settings"
cleanup() { cp "$W.editor_settings" "$ES"; rm -f "$W.editor_settings"; if [ -z "${KEEP:-}" ]; then rm -rf "$W"; else echo "kept $W"; fi; }
trap cleanup EXIT
run() { if command -v xvfb-run >/dev/null; then xvfb-run -a -s "-screen 0 960x540x24" "$G" "$@"; else "$G" "$@"; fi; }

# a copy of the project with the gradle build template installed, raised to API 36
tar -C "$ROOT" --exclude=.git --exclude=build --exclude=.sign -cf - . | tar -C "$W" -xf -
rm -rf "$W/android" && mkdir -p "$W/android/build"
unzip -q "$TPL" -d "$W/android/build"
echo "$VER" >"$W/android/.build_version"
touch "$W/android/.gdignore"
sed -i -E "s/(compileSdk +: )[0-9]+/\136/; s/(targetSdk +: )[0-9]+/\136/; s/(buildTools +: )'[^']*'/\1'36.0.0'/" "$W/android/build/config.gradle"
printf '\nandroid.suppressUnsupportedCompileSdk=36\n' >>"$W/android/build/gradle.properties"
# android 16 lets apps rotate freely on tablets unless they say they are a game
sed -i 's/android:isGame="true"/android:isGame="true" android:appCategory="game"/' "$W/android/build/AndroidManifest.xml"
grep -q 'android:appCategory="game"' "$W/android/build/AndroidManifest.xml" || { echo "could not mark the app as a game"; exit 1; }
grep -E 'compileSdk|targetSdk|buildTools' "$W/android/build/config.gradle" | head -3

# rewarded ads: the plugin's source, AdMob + Google's consent sdk, the app id and the plugin's entry
APP_ID="$(grep -oE 'APP_ID := "[^"]+"' "$ROOT/scripts/ads_config.gd" | cut -d'"' -f2)"
test -n "$APP_ID" || { echo "no APP_ID in scripts/ads_config.gd"; exit 1; }
cp -r "$ROOT/tools/play/ads/com" "$W/android/build/src/"
sed -i "/\/\/CHUNK_DEPENDENCIES_END/a\\    implementation 'com.google.android.gms:play-services-ads:23.6.0'\n    implementation 'com.google.android.ump:user-messaging-platform:3.1.0'" "$W/android/build/build.gradle"
python3 - "$W/android/build/AndroidManifest.xml" "$APP_ID" <<'PY'
import sys
p, app = sys.argv[1:]
s = open(p).read()
meta = ('        <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="%s"/>\n'
        '        <meta-data android:name="org.godotengine.plugin.v1.SahurAds" android:value="com.epikdata.sahurads.SahurAds"/>\n\n' % app)
k = '<!-- Custom application XML added by add-ons. -->'
assert k in s
open(p, 'w').write(s.replace(k, meta + k))
PY
grep -q 'play-services-ads' "$W/android/build/build.gradle" || { echo "could not add the ads sdk"; exit 1; }
echo "ads: app $APP_ID"

# the Play preset: the Android preset, as a signed gradle AAB with the upload key
n=$(grep -c '^\[preset\.[0-9]*\]' "$W/export_presets.cfg")
python3 - "$W/export_presets.cfg" "$n" "$K/upload.keystore" "$PASS" "$CODE" "$NAME" "$PKG" <<'EOF'
import re, sys
path, n, ks, pw, code, name, pkg = sys.argv[1:]
s = open(path).read()
m = re.search(r'(\[preset\.(\d+)\]\n(?:(?!\[preset).*\n)*?name="Android"\n(?:(?!\[preset).*\n)*)(\[preset\.\2\.options\]\n(?:(?!\[preset).*\n?)*)', s)
head, opts = m.group(1), m.group(3)
i = m.group(2)
head = head.replace('[preset.%s]' % i, '[preset.%s]' % n).replace('name="Android"', 'name="Android Play"')
head = re.sub(r'export_path="[^"]*"', 'export_path="build/play/sahur.aab"', head)
head = re.sub(r'exclude_filter="([^"]*)"', lambda k: 'exclude_filter="%s, android/*"' % k.group(1), head)
opts = opts.replace('[preset.%s.options]' % i, '[preset.%s.options]' % n)
def put(key, val):
    global opts
    opts = re.sub(r'^%s=.*$' % re.escape(key), '%s=%s' % (key, val), opts, flags=re.M)
put('custom_build/use_custom_build', 'true')
put('custom_build/export_format', '1')
put('custom_build/min_sdk', '""')
put('custom_build/target_sdk', '"36"')
put('keystore/release', '"%s"' % ks)
put('keystore/release_user', '"upload"')
put('keystore/release_password', '"%s"' % pw)
put('version/code', code)
put('version/name', '"%s"' % name)
put('package/signed', 'true')
put('package/unique_name', '"%s"' % pkg)
put('package/name', '"Sahur"')
open(path, 'a').write('\n' + head + '\n' + opts.rstrip('\n') + '\n')
EOF
# the editor's android settings: this sdk, and java 17 (godot 3.6's gradle build refuses any other)
JDK="${JAVA17_HOME:-$(ls -d /usr/lib/jvm/java-17-openjdk* 2>/dev/null | head -1)}"
test -x "$JDK/bin/java" || { echo "needs a JDK 17 (set JAVA17_HOME)"; exit 1; }
for kv in "android_sdk_path=$SDK" "java_sdk_path=$JDK"; do
	k="${kv%%=*}"; v="${kv#*=}"
	sed -i -E "s#^export/android/$k = .*#export/android/$k = \"$v\"#" "$ES"
	grep -q "^export/android/$k" "$ES" || echo "export/android/$k = \"$v\"" >>"$ES"
done
export JAVA_HOME="$JDK" PATH="$JDK/bin:$PATH"

mkdir -p "$W/build/play" "$OUT"
export ANDROID_HOME="$SDK" ANDROID_SDK_ROOT="$SDK"
run --path "$W" --export "Android Play" "$W/build/play/sahur.aab" >"$OUT/export.log" 2>&1 || true
test -s "$W/build/play/sahur.aab" || { grep -iE 'error|failed|what went wrong' -A3 "$OUT/export.log" | head -40; exit 1; }
cp "$W/build/play/sahur.aab" "$OUT/sahur-$NAME.aab"
echo "play bundle: $OUT/sahur-$NAME.aab"
