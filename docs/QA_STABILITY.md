# WaveDrive Stability Update 1.2.1 – QA plan

Baseline: WaveDrive 1.2.0, commit 32a1ae7bdec4367273405bdde96527867f32795c.

## Automated regression coverage

- Global and country search query construction.
- Release notes ordering and translations.
- Track history deduplication and clear, listening time accounting, codec/bitrate and MB/h estimate.
- Recover valid station and song records from mixed invalid records.
- Serialize player mutations and continue after failed operations.
- Reject draft/prerelease/wrong-ABI/wrong-source/unuploaded update assets.
- Verify artwork cache identity changes with the URL and enforce disk quota without touching unrelated data.
- Compile the Android application with a pinned Flutter SDK; fail on analyzer warnings/errors.
- Release build uses the persistent signing key and publishes only after all assets are uploaded.

## Device acceptance checklist (not yet verified by automated tests)

Use the signed APK upgrade from 1.2.0 to 1.2.1. Do not clear storage before the upgrade.

| ID | Scenario | Expected result |
|---|---|---|
| A01 | Select several stations rapidly, then Pause during buffering | Last command wins; no stale stream begins after Pause |
| A02 | Play, Pause, Resume, Next/Previous repeatedly | Playback and current station match controls |
| A03 | Wi-Fi to mobile data and back; disconnect network for 15–60 seconds | Controlled reconnect while playback remains requested; Pause cancels retry |
| A04 | Disconnect for longer than retry window | Unavailable state, manual Play can retry; no endless battery drain |
| A05 | Lock screen, leave app, answer a call, unplug headset | Android audio-focus/noisy-route behavior is appropriate; no unintended playback |
| A06 | Sleep timer expires while reconnecting | Stops and cancels outstanding loads and retries |
| A07 | Upgrade with favorites, groups, custom stations, history, alarm, theme, EQ | User records remain intact |
| A08 | Save/edit/delete custom station; open Android Auto favorites/recent | Updated URL/artwork appears; deleted station is not returned from stale cache |
| A09 | Alarm with permission granted; deny/revoke permission; edit repeat days | Successful schedule reported accurately; invalid or denied schedule not reported saved |
| A10 | Alarm after reboot/unlock, with screen locked | Plays configured station if network, alarm volume and Android allow it |
| A11 | Bluetooth selected device connects while app active, backgrounded and cold | Resume last station when Android permits; ignore unselected device and duplicate broadcasts |
| A12 | Android Auto cold start, connect/disconnect and station browse | WaveDrive shown; controls operate in car, not by opening phone UI |
| A13 | GitHub APK update with permission already granted; then denied/cancelled | One explicit WaveDrive approval; Android may additionally require source permission or a system confirmation; cancellation and errors recover; no unexpected reinstall |
| A14 | Google Play build | No sideload update permission or GitHub update prompt |
| A15 | 30 min / 1 h / 4 h / 8 h listening | Record interruptions, reconnects, memory and battery; no sustained unexpected growth |
| A16 | Swedish, Croatian and English; light and dark themes | Controls readable and correct, no missing localized stability messages |

Android Auto, alarms, Bluetooth cold-start and battery measurements require physical device verification. Android background-launch restrictions may prevent a Bluetooth-triggered cold start. A passing build is not proof of those behaviors.

## Measurement protocol

Start with the same station, device, signal strength, network type, volume and screen state for both versions. Use Android Studio Profiler or adb dumpsys meminfo for memory, Android battery usage and dumpsys batterystats for power, and logcat for service crashes/reconnects. Do not include private stream URLs, device addresses or personal data in public issue reports. Do not infer battery improvements from the 75% reduction in periodic statistics writes alone.

### Pixel / adb baseline snapshots

Measure each version on the same physical phone, station, signal and screen state. For a useful RAM comparison record PSS (not just virtual memory), at startup, after 30 minutes and after 60 minutes. Android's RAM cache management and battery estimates are device-dependent.

```bash
adb shell dumpsys package com.wavedrive.wavedrive | grep -E 'versionName=|versionCode='
adb shell dumpsys meminfo com.wavedrive.wavedrive
adb shell dumpsys battery | grep -E 'level:|temperature:|charge counter:'
```

Record snapshots locally and repeat for 1.2.1. Battery level and charge counter describe the whole device, not WaveDrive alone; keep other activity and charging conditions matched. Android Settings > Battery > Battery usage can supplement this with app-attributed estimates. These commands do not reset battery stats or alter preferences. Do not publish complete dumpsys output containing unrelated device information.

## Smart Live Resume (1.2.4)

| Scenario | Expected result |
|---|---|
| Incoming call lasting 10 minutes | Stream closes during temporary audio-focus loss; reconnect to current broadcaster stream when focus returns, not old buffered audio |
| Manual pause for 10 minutes | Press Play to open a fresh stream; no automatic restart |
| Stop or sleep timer while a call is in progress | No playback when audio focus returns |
| Radio already paused when a call arrives | No unexpected playback after the call |
| Duplicate transient loss, then focus gain | At most one automatic resume |
| Navigation prompt requesting ducking | Volume temporarily reduced; no reconnect |
| Permanent focus loss to another media app | No automatic resume |
| Headset unplugged / noisy audio route | Close stream; no unexpected resume |
| New station selected during transient loss | Do not play while audio focus is interrupted; reconnect to selected station after focus returns |
| Phone locked or Android Auto connected during call | Media session remains available for focus gain; verify on device |

Unit tests cover resume-intent policy, not the Android telephony or audio-focus implementation. Verify real calls and navigation on a physical Android device; actual live delay also depends on the station's stream format and server.

## Android Auto Experience (1.2.5)

| Scenario | Expected result |
|---|---|
| Reboot phone; connect car without opening phone app | Media root and presets appear; selecting a station starts live audio without launching phone UI |
| Add, reorder and remove ten car presets | Car list matches phone order; removed favorites disappear from presets |
| Same station in favorites, presets and a country | Each selection creates the queue from that exact browse folder |
| Skip previous/next and choose queue entry | Only the active queue is used; wrapping follows order |
| Add/remove favorite using car custom action | Phone and car favorites update; stale action for another station is ignored |
| Tunnel / airplane mode / Wi-Fi to mobile | No repeated network loads when offline; recovery uses a fresh live stream; a healthy stream is not interrupted by a network-type event |
| Extended network outage | Previously working stream retries at bounded frequency while requested; manual stop cancels retry |
| Missing, large or slow station logo | Fallback displays, playing artwork gets priority, cache remains bounded |
| Artist - title and title-only metadata | Display accurate provided values without inventing an artist; queue retains station titles |

Unit tests cover preset normalization, scoped IDs and metadata parsing. Android Auto UI layout and custom action placement are host-controlled; cold start, actual car buttons and network transitions must be verified on a real device or Desktop Head Unit. A passed APK build does not prove car compatibility.

### Alarm volume regression (1.2.6)
On a physical Android phone, schedule an alarm with media volume zero and alarm volume audible. Repeat in silent and vibrate modes with DND off. Confirm the alarm is audible and that Android's volume levels have not changed. Repeat with alarm volume zero and with DND disallowing alarms; respect the system policy. Start ordinary radio, then trigger the alarm, stop it, and manually resume or select another station: playback must use media volume again. Test reconnect during alarm, alarm while radio is already playing, and interrupted focus. Verify ordinary radio and Android Auto remain on media volume. These are physical-device acceptance tests, not evidence of a passed device test.

### Android Auto cold-start discovery (1.2.7)

- Install from Google Play internal/closed testing when possible. For the GitHub APK, check Android Auto's developer setting for unknown sources and its Customize launcher setting separately. Do not spoof the installer identity or bypass Android Auto's eligibility checks.
- Launch WaveDrive once after installation if Android has left it in the stopped state. Pause/stop playback, disconnect from the vehicle, swipe away the phone activity, and allow the process to go idle. Connect again without opening WaveDrive. The icon should appear; select it and browse the root, presets, favorites, recent, popular, countries and genres. Select a station and verify live playback without launching the phone UI.
- Repeat after a phone reboot and unlock, and while the phone screen is locked. Compare the Play-distributed and sideloaded APK behavior. Force-stop from Android Settings is a separate OS restriction and is not the normal cold-start scenario.
- Verify no autoplay on connection alone, no permanent wake lock or foreground playback notification just for discovery, no second Flutter engine, and no loss of normal playback, radio alarm or Bluetooth auto play.
- On a connected test device, record `adb logcat -s WaveDriveCar` while connecting. Expected sequence: native service ready for discovery, media browser root, native browse root returned; then Dart content is available on actual browse or play. Missing root calls suggest Android Auto filtering/discovery rather than a Dart catalog timeout. These are acceptance criteria, not completed physical tests.

## Android Auto 1.2.11
- Four native root folders: Car presets, Favorites, Recent, Discover; Popular, Countries and Genres remain under Discover. Native root does not wait on Flutter startup.
- Recover local media-browser connection suspension/failure up to three times (250/500/1000 ms); do not launch MainActivity or restart playback. Cancel pending retries when the engine detaches. If lazy browse initialization fails, request at most one refresh per folder.
- Physical test: connect while parked with phone app unopened; verify launcher visibility and open media full-screen. Repeat after phone lock, unplug/replug, a call and five cold-start cycles. Only test while parked; do not bypass host driving restrictions.
- Diagnostic command: `adb logcat -s WaveDriveCar`. Expected native discovery, root returned, local browser connected, Dart configured. A missing root callback points toward host eligibility/installation rather than a browse callback. Capture logs on a failed and successful connection; no need to change updater or playback settings.
- Emulator smoke verifies service resolution plus existing install/upgrade/startup/update gates. It does not emulate Android Auto host UI, and cannot prove that the real car issue is fixed.
