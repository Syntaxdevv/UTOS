# UTOS

Android TV remote control application built with Flutter.

## Features

- Android TV and Google TV discovery
- Secure device pairing
- Remote navigation controls
- Keyboard input
- Volume controls
- Power controls
- Media controls
- Saved device management
- Connection management
- Remote history
- Haptic Feedback – Optional vibration feedback for supported interactions.
- Button Sounds – Optional interface sounds for remote controls.


## Tech Stack

- Flutter
- Dart
- Protocol Buffers
- TLS
- Android TV Remote Protocol

## Requirements

- Flutter SDK
- Dart SDK
- Android device
- Compatible Android TV or Google TV
- Both devices connected to the same local network

## Installation

Clone the repository:

```bash
git clone https://github.com/Syntaxdevv/UTOS.git
```

Navigate to the project directory:

```bash
cd UTOS
```

Install dependencies:

```bash
flutter pub get
```

Run the application:

```bash
flutter run
```

## Build APK

To build a release APK:

```bash
flutter build apk --release
```

The generated APK can be found in:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## Project Structure

```text
lib/
├── core/
├── features/
├── services/
├── shared/
└── main.dart

test/
android/
pubspec.yaml
README.md
LICENSE
```

## Compatibility

UTOS is designed for compatible Android TV and Google TV devices that support the Android TV Remote Protocol.

Device compatibility and available controls may vary depending on the TV model and software version.

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.
