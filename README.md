# Drop Rush

A bright, fast tower-drop game built with Flutter.
Turn the tower, drop the ball through the gaps, and stay off each level's danger colour.
Fall through 3 floors in one go and the ball smashes whatever it lands on.

<p align="center">
  <img src="screenshots/splash.png" width="200" alt="Splash screen with the drop rush logo">
  <img src="screenshots/menu.png" width="200" alt="Menu: level number, Play, Levels and Endless">
  <img src="screenshots/level_4.png" width="200" alt="Level 4: the ball falls through green floors with a x4 smash ready">
  <img src="screenshots/levels.png" width="200" alt="Level map with stars">
</p>

<p align="center">
  <img src="screenshots/level_8.png" width="200" alt="Level 8 in its own colours">
  <img src="screenshots/level_14.png" width="200" alt="Level 14 in its own colours">
  <img src="screenshots/level_20.png" width="200" alt="Level 20 in its own colours">
</p>

## Features

- **60 levels**, from 12 to 48 floors, plus an **Endless** mode with a best score.
- **Every level looks different**: its own sky, floors, pole, ball and danger colour.
- **Smash combo**: drop through 3 or more floors without touching one and the ball breaks through the next floor, danger colour included.
- **Stars** for fewer bounces, and a level map to replay any level you have reached.
- **Continue where you left off**: unlocked levels, stars, best scores and the run in progress are saved. A saved run carries the level's signature, so an old save never lands on a changed level.
- **3D tower drawn by the app itself**, smooth on ordinary phones.
- Sound on/off, How to Play, and an animated splash with a hand-drawn logo.

## How to play

1. Swipe left or right to turn the tower.
2. The ball keeps bouncing. Turn a gap under it and it falls to the next floor.
3. Do not land on the danger colour (it changes from level to level).
4. Reach the bottom floor to finish the level.

## Run it

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.38 or newer.

```bash
flutter pub get
flutter run
```

## Build an Android APK

```bash
flutter build apk --release
```

The file is written to `build/app/outputs/flutter-apk/app-release.apk`.
It is signed with Flutter's default debug key, which is fine for installing on your own phone.
Publishing to the Play Store needs your own release key.

## Tests and screenshots

```bash
flutter test
SNAPSHOT_DIR=screenshots FONT_DIR=<flutter sdk>/bin/cache/artifacts/material_fonts flutter test test/snapshot_test.dart
MAKE_ICON=1 flutter test test/icon_test.dart && dart run flutter_launcher_icons
```

The snapshot test writes the README screenshots to `screenshots/`, and working shots (splash frames, all 60 colour sets) to `screenshots/dev/`, which is not committed.

## Project layout

| Path | What it holds |
|---|---|
| `lib/engine.dart` | Rules, levels and the ball (pure Dart) |
| `lib/tower.dart` | Draws the tower in 3D, and the 60 colour sets |
| `lib/splash.dart` | The hand-drawn logo and the splash screen |
| `lib/menu.dart`, `lib/game.dart` | Menu, level map and game screens |
| `lib/progress.dart` | Saved levels, stars, scores and the run in progress |
| `lib/sound.dart` | Sound effects and haptics |
| `assets/` | Sounds and app icon |
| `test/` | Rules and level tests, screenshots, icon |

Package `whirl_drop`, Android id `com.hafsa.whirl_drop`.

## Built with

Flutter, Dart, `shared_preferences`, `audioplayers`, `google_fonts` (Outfit), `flutter_launcher_icons`, `flutter_native_splash`.
The app icon and sound effects were made for this game.
