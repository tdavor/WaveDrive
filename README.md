# WaveDrive – Internet Radio with Android auto support

**Your road. Your radio.**

WaveDrive is a free, modern internet radio application for Android, designed for both everyday listening and an enhanced in-car entertainment experience with Android Auto.

Discover thousands of radio stations from around the world, organize your favorites, personalize your audio experience, and enjoy your favorite music wherever the road takes you.

## Screenshots

Actual screenshots of WaveDrive v1.1.2 on an Android emulator.

<p>
  <img src="docs/screenshots/home.png" alt="Discover and search radio stations" width="240" />
  <img src="docs/screenshots/player.png" alt="Full-screen radio player" width="240" />
  <img src="docs/screenshots/settings.png" alt="Playback settings and extra features" width="240" />
</p>

Discover and search radio stations · Full-screen radio player · Playback settings and extra features

<p>
  <img src="docs/screenshots/radio-alarm.png" alt="Radio alarm configuration" width="240" />
  <img src="docs/screenshots/whats-new.png" alt="What's New – recent release history" width="240" />
</p>

Radio alarm configuration · What's New – recent release history


## Features

### Worldwide Internet Radio
- Access thousands of online radio stations through the Radio Browser API.
- Search radio stations by name.
- Browse stations by country.
- Discover popular radio stations.
- Display station logos with the WaveDrive logo as a fallback.
- Real-time song and artist information when provided by the broadcaster.
- Automatic reconnection when a stream is interrupted.
- Smart Live Resume: discard buffered audio on pause or temporary audio-focus loss and reconnect to the live stream when playback resumes.
- Background audio playback with the phone screen turned off.

### Android Auto
- GitHub APKs require Android Auto's own developer option **Unknown sources**. If the launcher does not list WaveDrive, disconnect the car and recheck Customize launcher, clear only the Android Auto cache, and reconnect while parked. Play-installed and sideloaded builds can be treated differently by the host. A phone media card by itself does not prove native Android Auto discovery.
- Release checks use an independent Android media browser to verify service discovery, launcher resources, the native root, and a Dart-backed submenu without opening WaveDrive on the phone. Physical car validation is still required.
- Car presets: select and reorder up to ten favorites in Settings.
- Add or remove the current favorite through supported car player actions.
- Browse-folder-aware station queue, including presets and favorite groups; select a queue item or use steering-wheel skip.
- Network-aware live reconnect during outages, prioritized now-playing logos and track/artist metadata when provided.
- Dedicated Android Auto media integration.
- Browse favorites, recently played stations, popular stations, countries, and music genres.
- Access custom favorite groups.
- Display station artwork and currently playing songs.
- Playback controls directly on the car's infotainment screen.
- Steering wheel media controls.

### Favorites & Personalization
- Save unlimited favorite radio stations.
- Create, edit, and delete custom favorite groups.
- Organize stations into personal categories.
- Recently played stations history.
- Automatic resume of the last played station when starting the application.

### Audio Equalizer
- Adjustable frequency bands.
- Flat, Bass, Rock, Pop, Jazz, and Vocal presets.
- Automatically saved audio preferences.
- Equalizer support depending on device capabilities.

### Radio Alarm
- Wake up to your favorite radio station.
- Custom alarm time.
- Select repeat days of the week.
- Automatic alarm rescheduling after device restart.
- Android system alarm integration, using alarm volume instead of media volume, including Silent and Vibrate modes (subject to Do Not Disturb settings).

### Sleep Timer
- Automatically stop radio playback after a selected period.
- Available durations: 15, 30, 60, and 90 minutes.
- Remaining time countdown.
- Cancel the timer at any time.

### Home Screen Widget
- Control radio playback directly from the Android home screen.
- Display the current radio station and song information.
- Station artwork.
- Play/Pause controls.
- Previous and next station controls.

### Driving Mode
- Simplified interface with large playback controls.
- Quick access to favorite radio stations.
- Large station artwork and song information.
- Designed for easy operation while parked and for devices without Android Auto.

### Song History & Listening Statistics
- Dedicated Song history tab in the bottom navigation, with broadcaster-provided track metadata, station name and timestamp.
- Search recorded songs and open YouTube or Spotify searches.
- Save favorite songs from the full-screen player or history; search, sort, share, and keep them independently of listening history.
- Listening time by day, month and most listened stations.
- Clear song history and statistics separately.

### Custom Stations & Stream Information
- Add, edit and delete custom HTTP/HTTPS stream URLs with optional artwork and country.
- View the directory-reported codec and bitrate, with estimated MB/hour when available.
- Actual data usage may differ from the estimate.

### Bluetooth Auto Play
- Optionally resume playback on connection to a selected paired audio device.
- Requires nearby devices permission on recent Android versions; background launch depends on Android and device restrictions.

### Personalization
- Choose the accent color, original dark, AMOLED black, light or system theme.
- Original appearance remains the default.

### User Interface
- Modern dark interface with cyan accents.
- Custom WaveDrive branding and splash screen.
- Compact mini-player.
- Full-screen radio player.
- Integrated settings.
- Background battery usage assistance.

### Multilingual Support
- 🇬🇧 English
- 🇸🇪 Swedish
- 🇭🇷 Croatian

### Updates
- Automatic update checks for the GitHub APK edition.
- Integrated APK download and installation assistance.
- Manual update checks.
- Google Play-managed updates for the Play Store edition.
- Localized "What's New" notification after installing a new version.
- Version information and release notes.

### Privacy & Accessibility
- No registration or user account required.
- No subscription fees.
- Configured builds display Google AdMob footer banners with privacy choices. No ads in Android Auto or Driving Mode; no separate developer analytics SDK.
- Favorites, preferences, and playback history stored locally.
- No paid backend services.
- Independent radio broadcasts may contain advertising.

[Privacy Policy](https://github.com/tdavor/WaveDrive/blob/main/docs/PRIVACY.md)

## Technology

- Flutter & Dart
- Kotlin
- Android SDK
- Android Auto Media Integration
- Radio Browser API
- Just Audio
- Audio Service
- Local device storage

## Download

The latest Android APK and Android App Bundle are available through GitHub Releases.

[Download WaveDrive](https://github.com/tdavor/WaveDrive/releases)

## Support the Project

WaveDrive is an independent project developed by **Kutija**.

The application is free, supported by voluntary donations and configured banner advertising. If you enjoy using WaveDrive and would like to support its continued development, consider buying me a coffee.

[☕ Buy Me a Coffee](https://buymeacoffee.com/wjkrddbhyx)

---

**WaveDrive — Your road. Your radio.**

Made for radio lovers. Built for the road.
