# eka Timer

A calm, distraction-free meditation timer and session log built with Flutter for iOS and Android.

<p>
  <a href="https://apps.apple.com/app/id6777131310"><img height="42" src="https://developer.apple.com/app-store/marketing/guidelines/images/badge-download-on-the-app-store.svg" alt="Download on the App Store"></a>
  &nbsp;&nbsp;
  <a href="https://play.google.com/store/apps/details?id=org.tipitakapali.ekatimer"><img height="42" src="https://upload.wikimedia.org/wikipedia/commons/7/78/Google_Play_Store_badge_EN.svg" alt="Get it on Google Play"></a>
</p>

- **Apple App Store:** https://apps.apple.com/app/id6777131310
- **Google Play Store:** https://play.google.com/store/apps/details?id=org.tipitakapali.ekatimer

<p>
  <img src="images/screenshot-1.webp" width="220" alt="Home screen — custom presets and session intentions">&nbsp;
  <img src="images/screenshot-7.webp" width="220" alt="Sessions log — filter, rate, and export CSV">&nbsp;
  <img src="images/screenshot-8.webp" width="220" alt="Calendar statistics — daily totals and active-day streaks">
</p>

---

## Overview

**eka Timer** is inspired by Trevor Slocum's [Meditation Assistant](https://codeberg.org/tslocum/meditationassistant) and reimplements many of its features in Dart/Flutter. While it is not a fork, the original project was an important source of inspiration and is gratefully acknowledged.

> This program is distributed in the hope that it will be useful, but **WITHOUT ANY WARRANTY**; without even the implied warranty of **MERCHANTABILITY** or **FITNESS FOR A PARTICULAR PURPOSE**.

---

## Features

- **Three Timer Modes**
  - **Timed:** Quick duration presets (with unlimited custom presets you can add or edit) plus recently used durations.
  - **End At:** Endless circular hour and minute pickers to finish at an exact time of day.
  - **Unlimited:** Meditate freely with no time limit and log your full session when finished.
- **Session Naming, Ratings & Notes**
  - Optionally name your meditation session / intention before starting, and record a 1–5 star rating and reflection notes afterward.
- **Authentic Sounds & Haptics**
  - 8 meditation sounds (`Sadhu`, `Bowl`, `ThreeBowl`, `BowlStrong`, `Gong`, `GardenBird`, `Bell`, `Watch`), independent start/end/interval sounds, custom volume, and 5 haptic patterns.
- **Background & Lock-Screen Experience**
  - **iOS Live Activities (ActivityKit):** Live countdown or elapsed timer, progress bar, and paused state in the Dynamic Island and Lock Screen with one-tap return to the active session.
  - **Android Ongoing Session Bar:** Silent status-bar notification with a live native countdown/elapsed timer while minimized.
  - **Guided Setup Checklist:** Built-in checks and guidance for reliable notifications, battery optimization, and Do Not Disturb / Focus mode.
- **Statistics, Calendar & CSV Data**
  - Overview metrics (total sessions, total time, average session, current & best streaks), interactive **Calendar** view, and **Weekly / Monthly / Yearly** bar charts.
  - Date-range filtering, session editing, plain-text/CSV copy, and full CSV import/export.
- **Home Screen Widgets & Daily Reminders**
  - Quick-start widgets on both iOS and Android (`End At`, `15m`, `30m`, `1h`, `1.5h`, `2h`, `2.5h`, `3h`, `3.5h`, `4h`, and `Unlimited`), plus configurable daily reminders.
- **Distraction-Free & Private**
  - Light, Dark, and System themes, Android edge-to-edge display, gentle auto-dim screen shield, optional post-session quotes (off by default), and **15 languages** (`en`, `vi`, `my`, `si`, `de`, `id`, `zh`, `th`, `hi`, `ne`, `ko`, `ja`, `km`, `ru`, `lo`).
  - 100% offline, no accounts, no ads, no tracking — free and open-source under **GPLv3**.

---

## Building & Testing

### Run tests & static analysis

```sh
flutter pub get
flutter analyze
flutter test
```

### Android — signed release

Create or edit `android/key.properties`:

```text
storePassword=your_store_password
keyPassword=your_key_password
keyAlias=your_key_alias
storeFile=/path/to/your/keystore.jks
```

Then run:

```sh
flutter build apk --release
# or
flutter build appbundle --release
```

### iOS

```sh
flutter build ios --release
# or open ios/Runner.xcodeproj in Xcode to archive and distribute
```

---

## Project Structure

```text
ekatimer/
  lib/
    main.dart                          # Entry point & edge-to-edge setup
    app.dart                           # App widget, routing, lifecycle sync
    providers/
      timer_provider.dart              # Core timer state machine & Live Activity sync
      settings_provider.dart           # Settings state management
      session_provider.dart            # Session history and statistics state
    services/
      alarm_service.dart               # Reliable background alarm bridge
      audio_service.dart               # Sound playback (audioplayers)
      background_settings_service.dart # DND, battery optimization & iOS alarm checks
      csv_data_service.dart            # CSV import / export / copy
      database_service.dart            # SQLite session storage (sqflite)
      live_activity_service.dart       # iOS ActivityKit Live Activity bridge
      notification_service.dart        # Local & Android ongoing notifications
      persistence_service.dart         # SharedPreferences key-value store
      translation_service.dart         # 15-language JSON i18n loader
      vibration_service.dart           # Haptic feedback patterns
      widget_action_handler.dart       # Widget tap → timer start bridge
      widget_data_service.dart         # Home widget data initialization
    models/
      app_settings.dart                # User settings & custom presets
      meditation_session.dart          # Session record (intention, rating, notes)
      sound_config.dart                # Sound configuration
      timer_mode.dart                  # Enum: timed, endAt, unlimited
      vibration_config.dart            # Vibration configuration
    screens/
      home_screen.dart                 # Timer setup, presets, End At picker
      meditation_screen.dart           # Active timer & auto-dim shield
      complete_screen.dart             # Post-session summary, rating & optional quote
      stats_screen.dart                # Overview, Sessions, Calendar, Weekly/Monthly/Yearly
      settings_screen.dart             # App preferences, quotes & CSV backup
      onboarding_setup_screen.dart     # First-run setup checklist (Android & iOS)
      alarm_help_screen.dart           # Alarm, battery & DND troubleshooting
    widgets/
      timer_display.dart               # Circular countdown widget
      sound_picker.dart                # Sound selection UI
      vibration_picker.dart            # Vibration selection UI
      session_card.dart                # Session list item
      stats_summary.dart               # Summary stats card
      edit_fixed_presets_dialog.dart   # Custom duration preset editor
      edit_session_dialog.dart         # Edit past session intention/rating/notes
    theme/
      app_theme.dart                   # ThemeData (light/dark)
      colors.dart                      # Color palette
    utils/
      constants.dart                   # App-wide constants
      time_utils.dart                  # Time formatting helpers
  android/
    app/src/main/
      kotlin/org/tipitakapali/ekatimer/
        MainActivity.kt                # FlutterFragmentActivity, edge-to-edge, DND/battery channel
        MeditationTimerWidget.kt       # Android home widget providers
      AndroidManifest.xml              # Permissions, receivers, widget declarations
      res/                             # Layouts, drawables, widget configs
  ios/
    Runner/
      AppDelegate.swift                # Alarm, notifications, ActivityKit Live Activity channel
      SceneDelegate.swift              # Widget URL deep-link handler
      MeditationTimerDeepLink.swift    # ekatimer:// URL scheme handler
      Info.plist                       # Bundle config, Live Activities & background modes
    MeditationWidget/
      MeditationWidget.swift           # iOS home screen quick-start widgets
      MeditationLiveActivity.swift     # Dynamic Island & Lock Screen Live Activity
      MeditationWidgetBundle.swift     # WidgetKit & Live Activity bundle entry point
  assets/
    sounds/                            # WAV meditation bell & chime files
    translations/                      # 15-language JSON translation files
  pubspec.yaml                         # Flutter dependencies
```

---

## Attribution

### Meditation Assistant

eka Timer is a Dart/Flutter reimplementation inspired by Meditation Assistant, originally authored by Trevor Slocum. While eka Timer is not a fork, many of its features and behaviors were derived from studying and reimplementing concepts found in that project.

- **Author:** Trevor Slocum
- **Source:** https://codeberg.org/tslocum/meditationassistant

### Audio

**CC0 1.0 Universal (Public Domain)**
`Bell.wav`, `GardenBird.wav`, `Bowl.wav`, `BowlStrong.wav`, `Watch.wav`
— Joseph Sardin ([BigSoundBank.com](https://bigsoundbank.com))

**Creative Commons Attribution 4.0**

| File | Author | Source |
|---|---|---|
| `ThreeBowl.wav` | naturenotesuk | https://freesound.org/s/667491/ |
| `Gong.wav` | reinsamba | https://freesound.org/s/46062/ |

---

## License

eka Timer is licensed under the **GNU General Public License v3.0 (GPLv3)**.

It is distributed under GPLv3 in recognition of the GPLv3 license applied to Meditation Assistant by Trevor Slocum, and to ensure that users continue to enjoy the same freedoms to use, study, modify, and share the software.

See the [LICENSE](LICENSE) file for the full license text.

---

## Source Code

GitHub: https://github.com/vpnry/ekatimer
