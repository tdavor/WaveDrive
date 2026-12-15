# WaveDrive AdMob footer

Version 1.2.8 (29) uses Google Mobile Ads Flutter SDK and UMP. All regular phone pages share the 320 × 50 dp footer; on main tabs it sits above navigation, and elsewhere in the safe-area footer. No ads in splash, dialogs, Driving Mode, Android Auto, background, or while typing. The banner disappears when it fails to load. Only the current resumed route mounts a banner.

## Production configuration

1. The release workflow is configured with the supplied WaveDrive Android app ID and banner ad unit ID for `com.wavedrive.wavedrive`.
2. To replace the pair later, use both GitHub repository variables `WAVEDRIVE_ADMOB_APP_ID` and `WAVEDRIVE_ADMOB_BANNER_ID` (Settings → Secrets and variables → Actions → Variables). These are public identifiers, not credentials. The build rejects mismatched or malformed IDs. Validation builds use Google's sample IDs. Local builds without either ID or explicit test mode do not request ads.
3. Publish the appropriate European regulations message in AdMob Privacy & messaging; link WaveDrive to the message and review consent requirements. Confirm Google Play's ads declaration and Data Safety answers against the actual Google SDK configuration before publishing. See https://developers.google.com/admob/android/privacy/play-data-disclosure.
4. For local test builds, set `WAVEDRIVE_ADMOB_TEST=1` with neither production ID present. Use test ads/test devices only in testing. UMP requires a configured message to verify the real consent flow; test the production app ID using a registered test device and appropriate debug settings, not live ad clicks.

## Acceptance checks

- Verify all four tabs, full player, settings, radio alarm, equalizer, favorite groups, custom stations, statistics, appearance, Bluetooth auto play and car presets.
- No banner or empty reservation when offline, not configured, consent not available or failed ad load. Confirm scrolling and navigation remain usable, including narrow windows, keyboard open, rotation and the floating add-station button.
- Verify consent message, declining or accepting choices, changing preferences in Settings, and a fresh launch. Verify audio playback is unaffected, including Android Auto cold start and radio alarm. No mobile ad requests from a headless Flutter engine or when the app is backgrounded.
- Compile and test APK and Play AAB before release. These checks are not yet completed.
