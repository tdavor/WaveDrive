#!/usr/bin/env bash
set -euo pipefail
flutter create --platforms=android --org com.wavedrive --project-name wavedrive --no-pub .
python3 - <<'PY'
from pathlib import Path
p=Path('android/app/src/main/AndroidManifest.xml')
s=p.read_text().replace('<application','<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>\n    <uses-permission android:name="android.permission.UPDATE_PACKAGES_WITHOUT_USER_ACTION"/>\n    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>\n    <uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>\n    <uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.WAKE_LOCK"/>\n    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>\n    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>\n    <application',1).replace('android:label="wavedrive"','android:label="WaveDrive" android:usesCleartextTraffic="true"')
s=s.replace('</application>','''<service android:name="com.ryanheise.audioservice.AudioService" android:label="WaveDrive" android:icon="@drawable/wavedrive_car_launcher" android:enabled="true" android:foregroundServiceType="mediaPlayback" android:exported="true" android:stopWithTask="false">
<intent-filter><action android:name="android.media.browse.MediaBrowserService"/></intent-filter>
</service>
<receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver" android:exported="true">
<intent-filter><action android:name="android.intent.action.MEDIA_BUTTON"/></intent-filter>
</receiver>
</application>''')
s=s.replace('</application>','<meta-data android:name="com.google.android.gms.car.application" android:resource="@xml/automotive_app_desc"/><meta-data android:name="androidx.car.app.TintableAttributionIcon" android:resource="@drawable/ic_wavedrive_notification"/><meta-data android:name="com.google.android.gms.car.application.theme" android:resource="@style/WaveDriveCarTheme"/></application>')
s=s.replace('</application>','''<provider android:name="androidx.core.content.FileProvider" android:authorities="${applicationId}.updates" android:exported="false" android:grantUriPermissions="true"><meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/update_paths"/></provider></application>''')
# The SDK requires an application ID even if banners are disabled.
# Use Google's sample ID only in unconfigured or explicit test builds.
import os, re
app_id=os.environ.get('WAVEDRIVE_ADMOB_APP_ID','')
banner_id=os.environ.get('WAVEDRIVE_ADMOB_BANNER_ID','')
test_ads=os.environ.get('WAVEDRIVE_ADMOB_TEST','0')=='1'
assert not test_ads or not (app_id or banner_id), 'Do not mix test and production ad IDs'
assert bool(app_id)==bool(banner_id), 'Configure both AdMob IDs or neither'
if app_id:
    assert re.fullmatch(r'ca-app-pub-[0-9]{16}~[0-9]{10}',app_id), 'Invalid AdMob app ID'
    assert re.fullmatch(r'ca-app-pub-[0-9]{16}/[0-9]{10}',banner_id), 'Invalid AdMob banner ID'
    assert app_id.split('~')[0]==banner_id.split('/')[0], 'AdMob publisher mismatch'
    assert not app_id.startswith('ca-app-pub-3940256099942544'), 'Use explicit test mode for sample IDs'
app_id=app_id or 'ca-app-pub-3940256099942544~3347511713'
s=s.replace('</application>',f'<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="{app_id}"/><meta-data android:name="com.google.android.gms.ads.DELAY_APP_MEASUREMENT_INIT" android:value="true"/></application>')
p.write_text(s)
x=Path('android/app/src/main/res/xml/automotive_app_desc.xml')
x.parent.mkdir(parents=True,exist_ok=True)
x.write_text('<automotiveApp><uses name="media"/></automotiveApp>')
x.with_name('update_paths.xml').write_text('<paths xmlns:android="http://schemas.android.com/apk/res/android"><cache-path name="updates" path="updates/"/></paths>')
res=Path('android/app/src/main/res')
(res/'drawable').mkdir(parents=True,exist_ok=True)
(res/'drawable'/'ic_wavedrive_notification.xml').write_text('<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24"><path android:fillColor="#FFFFFFFF" android:pathData="M3,10h2v4H3z M7,6h2v12H7z M11,2h2v20h-2z M15,6h2v12h-2z M19,10h2v4h-2z"/></vector>')
(res/'drawable'/'ic_car_favorite.xml').write_text('<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24"><path android:fillColor="#FFFFFFFF" android:pathData="M12,21.35L10.55,20.03C5.4,15.36 2,12.28 2,8.5C2,5.42 4.42,3 7.5,3C9.24,3 10.91,3.81 12,5.08C13.09,3.81 14.76,3 16.5,3C19.58,3 22,5.42 22,8.5C22,12.28 18.6,15.36 13.45,20.04Z"/></vector>')
(res/'drawable'/'ic_car_favorite_border.xml').write_text('<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24"><path android:fillColor="#00000000" android:strokeColor="#FFFFFFFF" android:strokeWidth="2" android:strokeLineJoin="round" android:pathData="M12,20L10.55,18.7C5.4,14 3,11.8 3,8.5C3,6 5,4 7.5,4C9.24,4 10.91,5 12,6.5C13.09,5 14.76,4 16.5,4C19,4 21,6 21,8.5C21,11.8 18.6,14 13.45,18.7Z"/></vector>')
(res/'raw').mkdir(parents=True,exist_ok=True)
(res/'raw'/'wavedrive_keep.xml').write_text('<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@drawable/ic_wavedrive_notification,@drawable/ic_car_favorite*,@drawable/audio_service_*"/>')
(res/'values').mkdir(parents=True,exist_ok=True)
(res/'values'/'wavedrive_car_theme.xml').write_text('<resources><style name="WaveDriveCarTheme" parent="@android:style/Theme.Material.NoActionBar"><item name="android:colorAccent">#38BDF8</item></style></resources>')
s=p.read_text().replace('</application>','<provider android:name=".StationArtworkProvider" android:authorities="${applicationId}.artwork" android:exported="true" android:grantUriPermissions="true"/></application>')
s=s.replace('<application','<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/><uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/><uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/><application',1)
s=s.replace('</application>','''<receiver android:name=".RadioAlarmReceiver" android:exported="false"><intent-filter><action android:name="android.intent.action.BOOT_COMPLETED"/><action android:name="android.intent.action.TIME_SET"/><action android:name="android.intent.action.TIMEZONE_CHANGED"/><action android:name="android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED"/><action android:name="android.intent.action.MY_PACKAGE_REPLACED"/></intent-filter></receiver>
<receiver android:name=".WaveDriveWidget" android:exported="false" android:label="WaveDrive"><intent-filter><action android:name="android.appwidget.action.APPWIDGET_UPDATE"/></intent-filter><meta-data android:name="android.appwidget.provider" android:resource="@xml/wavedrive_widget_info"/></receiver></application>''')
s=s.replace('<application','<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/><uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/><application',1)
s=s.replace('</application>','<receiver android:name=".WaveBluetoothReceiver" android:exported="true" android:permission="android.permission.BLUETOOTH_PRIVILEGED"><intent-filter><action android:name="android.bluetooth.a2dp.profile.action.CONNECTION_STATE_CHANGED"/><action android:name="android.bluetooth.action.LE_AUDIO_CONNECTION_STATE_CHANGED"/></intent-filter></receiver></application>')
s=s.replace('</application>','<receiver android:name=".WaveUpdateResultReceiver" android:exported="false"/></application>')
p.write_text(s)
(res/'layout').mkdir(parents=True,exist_ok=True)
(res/'layout'/'wavedrive_widget.xml').write_text('''<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android" android:layout_width="match_parent" android:layout_height="match_parent" android:background="#101520" android:gravity="center_vertical" android:padding="10dp" android:orientation="horizontal">
<ImageView android:id="@+id/widget_logo" android:layout_width="50dp" android:layout_height="50dp" android:src="@drawable/wavedrive_launch_logo" android:contentDescription="WaveDrive"/>
<LinearLayout android:layout_width="0dp" android:layout_weight="1" android:layout_height="wrap_content" android:orientation="vertical" android:paddingLeft="8dp">
<TextView android:id="@+id/widget_station" android:layout_width="match_parent" android:layout_height="wrap_content" android:textColor="#FFFFFF" android:textStyle="bold" android:singleLine="true" android:ellipsize="end" android:text="WaveDrive"/>
<TextView android:id="@+id/widget_song" android:layout_width="match_parent" android:layout_height="wrap_content" android:textColor="#38BDF8" android:singleLine="true" android:ellipsize="end"/>
<LinearLayout android:layout_width="match_parent" android:layout_height="wrap_content" android:gravity="center" android:orientation="horizontal">
<TextView android:id="@+id/widget_previous" android:layout_width="0dp" android:layout_weight="1" android:layout_height="40dp" android:gravity="center" android:text="|◀" android:textColor="#FFFFFF" android:textSize="21sp"/>
<TextView android:id="@+id/widget_toggle" android:layout_width="0dp" android:layout_weight="1" android:layout_height="40dp" android:gravity="center" android:text="▶" android:textColor="#38BDF8" android:textSize="26sp"/>
<TextView android:id="@+id/widget_next" android:layout_width="0dp" android:layout_weight="1" android:layout_height="40dp" android:gravity="center" android:text="▶|" android:textColor="#FFFFFF" android:textSize="21sp"/>
</LinearLayout></LinearLayout></LinearLayout>''')
(res/'xml'/'wavedrive_widget_info.xml').write_text('<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android" android:minWidth="250dp" android:minHeight="75dp" android:initialLayout="@layout/wavedrive_widget" android:resizeMode="horizontal|vertical" android:widgetCategory="home_screen" android:updatePeriodMillis="0"/>')
from shutil import copyfile
activity=Path('android/app/src/main/kotlin/com/wavedrive/wavedrive/MainActivity.kt')
activity.parent.mkdir(parents=True,exist_ok=True)
copyfile('android-support/MainActivity.kt',activity)
copyfile('android-support/StationArtworkProvider.kt',activity.with_name('StationArtworkProvider.kt'))
copyfile('android-support/RadioExtras.kt',activity.with_name('RadioExtras.kt'))
copyfile('android-support/WaveUpdateInstaller.kt',activity.with_name('WaveUpdateInstaller.kt'))
copyfile('android-support/WaveBluetooth.kt',activity.with_name('WaveBluetooth.kt'))
copyfile('android-support/RadioSchedule.kt',activity.with_name('RadioSchedule.kt'))
java_dir=Path('android/app/src/main/java/com/wavedrive/wavedrive')
java_dir.mkdir(parents=True,exist_ok=True)
copyfile('android-support/WeeklyTime.java',java_dir/'WeeklyTime.java')
g=Path('android/app/build.gradle.kts')
gradle=g.read_text()
debug='signingConfig = signingConfigs.getByName("debug")'
assert debug in gradle and 'buildTypes {' in gradle, 'Unexpected Flutter signing template'
gradle=gradle.replace('buildTypes {','''signingConfigs {
        create("waveRelease") {
            storeFile = file(System.getenv("WAVEDRIVE_KEYSTORE") ?: error("WAVEDRIVE_KEYSTORE missing"))
            storePassword = System.getenv("WAVEDRIVE_KEYSTORE_PASSWORD") ?: error("Signing password missing")
            storeType = "PKCS12"
            keyAlias = "wavedrive"
            keyPassword = storePassword
        }
    }
    buildTypes {''',1).replace(debug,'signingConfig = signingConfigs.getByName("waveRelease")')
# RadioExtras.kt uses MediaBrowserCompat/MediaControllerCompat directly.
# audio_service declares androidx.media as an implementation dependency,
# so its classes are not on the app module's Kotlin compile classpath.
gradle += '\n\ndependencies {\n    implementation("androidx.media:media:1.4.3")\n}\n'
# WorkManager's Room database is instantiated reflectively before Flutter starts.
# R8 full mode otherwise removes the no-arg constructor (googleads-mobile-flutter #1532).
keep = g.with_name('wavedrive-proguard.pro')
keep.write_text('-keep class androidx.work.impl.WorkDatabase_Impl { <init>(); }\n')
release_signing = 'signingConfig = signingConfigs.getByName("waveRelease")'
assert gradle.count(release_signing) == 1, 'Unexpected release signing block'
gradle = gradle.replace(release_signing, release_signing + '\n            proguardFiles("wavedrive-proguard.pro")', 1)
g.write_text(gradle)
PY
python3 scripts/generate_branding.py
flutter pub get
# google_mobile_ads 6.0.0 uses the removed Gradle configurations.all property.
# Backport the upstream configurations.any implementation without upgrading the SDK.
python3 - <<'PYADS'
import json
from pathlib import Path
from urllib.parse import urljoin, urlparse, unquote
config = Path('.dart_tool/package_config.json').resolve()
package = next(p for p in json.loads(config.read_text())['packages'] if p['name'] == 'google_mobile_ads')
root = Path(unquote(urlparse(urljoin(config.as_uri(), package['rootUri'])).path))
source = root / 'android/build.gradle'
code = source.read_text()
old = '''    def containsEmbeddingDependencies = false
    for (def configuration : configurations.all) {
        for (def dependency : configuration.dependencies) {
            if (dependency.group == 'io.flutter' &&
                    dependency.name.startsWith('flutter_embedding') &&
                    dependency.isTransitive()) {
                containsEmbeddingDependencies = true
                break
            }
        }
    }'''
new = '''    def containsEmbeddingDependencies = configurations.any { configuration ->
        configuration.dependencies.any { dependency ->
            dependency.group == 'io.flutter' &&
                    dependency.name.startsWith('flutter_embedding') &&
                    (dependency instanceof org.gradle.api.artifacts.ModuleDependency && dependency.isTransitive())
        }
    }'''
if new not in code:
    assert code.count(old) == 1, 'Unexpected google_mobile_ads Gradle source'
    code = code.replace(old, new, 1)
# The resolved webview_flutter_android dependency requires API 36 at compile time.
# Match the compile SDK requirement without changing targetSdk or minSdk.
if '    compileSdk 36\n' not in code:
    assert code.count('    compileSdk 35\n') == 1, 'Unexpected google_mobile_ads compileSdk'
    code = code.replace('    compileSdk 35\n', '    compileSdk 36\n', 1)
source.write_text(code)
print('Applied Google Mobile Ads Gradle and compileSdk 36 compatibility fixes')
PYADS
# just_audio 0.9.x does not expose ExoPlayer's network wake mode in Dart.
# Enable it on the resolved Android player; ExoPlayer releases both locks on pause/stop.
python3 - <<'PY'
import json, re
from pathlib import Path
from urllib.parse import urljoin, urlparse, unquote
config=Path('.dart_tool/package_config.json').resolve()
package=next(p for p in json.loads(config.read_text())['packages'] if p['name']=='just_audio')
root=Path(unquote(urlparse(urljoin(config.as_uri(), package['rootUri'])).path))
source=root/'android/src/main/java/com/ryanheise/just_audio/AudioPlayer.java'
code=source.read_text()
if 'setWakeMode(C.WAKE_MODE_NETWORK)' not in code:
    match=re.search(r'(?m)^(\s*)player\s*=\s*[^;\n]+\.build\(\);',code)
    assert match, 'Cannot locate just_audio ExoPlayer initialization; check package version'
    code=code[:match.end()]+ '\n'+match.group(1)+'player.setWakeMode(C.WAKE_MODE_NETWORK);'+code[match.end():]
    source.write_text(code)
# Equalizer availability differs across devices/audio outputs. Never let an
# unavailable effect prevent regular radio playback; use Android's 100 mB/dB.
edits = [
    ('''                AudioEffect audioEffect = decodeAudioEffect(rawAudioEffect, this.audioSessionId);
                if ((Boolean)json.get("enabled")) {
                    audioEffect.setEnabled(true);
                }
                audioEffects.add(audioEffect);
                audioEffectsMap.put((String)json.get("type"), audioEffect);''',
     '''                try {
                    AudioEffect audioEffect = decodeAudioEffect(rawAudioEffect, this.audioSessionId);
                    if ((Boolean)json.get("enabled")) {
                        audioEffect.setEnabled(true);
                    }
                    audioEffects.add(audioEffect);
                    audioEffectsMap.put((String)json.get("type"), audioEffect);
                } catch (RuntimeException e) {
                    if (!"AndroidEqualizer".equals(json.get("type"))) throw e;
                    android.util.Log.w("WaveDrive", "Equalizer unavailable", e);
                }'''),
    ('audioEffectsMap.get(type).setEnabled(enabled);',
     'if (audioEffectsMap.containsKey(type)) audioEffectsMap.get(type).setEnabled(enabled);'),
    ('ArrayList<Object> rawBands = new ArrayList<>();\n        for (short i = 0; i < equalizer.getNumberOfBands(); i++) {',
     '''ArrayList<Object> rawBands = new ArrayList<>();
        if (equalizer == null) return mapOf("parameters", mapOf("minDecibels", -15.0, "maxDecibels", 15.0, "bands", rawBands));
        for (short i = 0; i < equalizer.getNumberOfBands(); i++) {'''),
    ('equalizer.getBandLevel(i) / 1000.0', 'equalizer.getBandLevel(i) / 100.0'),
    ('equalizer.getBandLevelRange()[0] / 1000.0', 'equalizer.getBandLevelRange()[0] / 100.0'),
    ('equalizer.getBandLevelRange()[1] / 1000.0', 'equalizer.getBandLevelRange()[1] / 100.0'),
    ('((Equalizer)audioEffectsMap.get("AndroidEqualizer")).setBandLevel((short)bandIndex, (short)(Math.round(gain * 1000.0)));',
     '''Equalizer eq = (Equalizer)audioEffectsMap.get("AndroidEqualizer");
        if (eq != null && bandIndex < eq.getNumberOfBands()) {
            int mB = (int)Math.round(gain * 100.0);
            short[] range = eq.getBandLevelRange();
            eq.setBandLevel((short)bandIndex, (short)Math.max(range[0], Math.min(range[1], mB)));
        }''')
]
code=source.read_text()
for old,new in edits:
    if new not in code:
        assert code.count(old)==1, 'Unexpected just_audio equalizer implementation: '+old[:60]
        code=code.replace(old,new,1)
source.write_text(code)
print('Enabled ExoPlayer network wake mode and optional equalizer')
PY
python3 scripts/patch-car-startup.py
flutter analyze --no-fatal-infos lib
# Release ads are opt-in. The default unconfigured build has no ad requests.
banner_id="${WAVEDRIVE_ADMOB_BANNER_ID:-}"
if [[ "${WAVEDRIVE_ADMOB_TEST:-0}" == "1" ]]; then
  banner_id="ca-app-pub-3940256099942544/6300978111"
fi
flutter build apk --release --split-per-abi --dart-define="WAVEDRIVE_BANNER_ID=$banner_id"

# CI exercises the updater against the exact signed release candidate.
# Compile the same code as an older, ad-free fixture; never publish this APK.
if [[ "${BUILD_UPDATE_FIXTURE:-0}" == "1" ]]; then
  stage="$(mktemp -d)"
  cp build/app/outputs/flutter-apk/app-*-release.apk "$stage/"
  manifest=android/app/src/main/AndroidManifest.xml
  cp "$manifest" "$stage/AndroidManifest.xml"
  python3 - <<'PYFIXTURE'
from pathlib import Path
p=Path('android/app/src/main/AndroidManifest.xml')
s=p.read_text()
assert s.count('</application>') == 1
p.write_text(s.replace('</application>', '<meta-data android:name="com.wavedrive.CI_UPDATE_PROXY" android:value="true"/></application>'))
PYFIXTURE
  flutter build apk --release --split-per-abi --target-platform android-x64 --build-name=1.2.9 --build-number=31 --dart-define=WAVEDRIVE_APP_VERSION=1.2.9 --dart-define=WAVEDRIVE_UPDATE_FIXTURE=true --dart-define=WAVEDRIVE_BANNER_ID=
  mkdir -p build/update-fixture
  cp build/app/outputs/flutter-apk/app-x86_64-release.apk build/update-fixture/update-fixture.apk
  cp "$stage"/app-*-release.apk build/app/outputs/flutter-apk/
  cp "$stage/AndroidManifest.xml" "$manifest"
  rm -rf "$stage"
fi

# Build a Play-specific bundle after the regular GitHub APKs. Play manages
# updates itself, so the bundle does not request APK installation permission.
if [[ "${BUILD_PLAY_BUNDLE:-0}" == "1" ]]; then
python3 - <<'PYPLAY'
from pathlib import Path
p=Path('android/app/src/main/AndroidManifest.xml')
s=p.read_text()
permission='<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>'
assert permission in s, 'Expected sideload permission not found'
s=s.replace(permission, '')
s=s.replace('<uses-permission android:name="android.permission.UPDATE_PACKAGES_WITHOUT_USER_ACTION"/>','')
s=s.replace('<receiver android:name=".WaveUpdateResultReceiver" android:exported="false"/>','')
p.write_text(s)
PYPLAY
flutter build appbundle --release --dart-define=PLAY_STORE=true --dart-define="WAVEDRIVE_BANNER_ID=$banner_id"
test -s build/app/outputs/bundle/release/app-release.aab
jarsigner -verify build/app/outputs/bundle/release/app-release.aab
fi
