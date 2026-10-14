# mobile_ssh_client

Built on [`dartssh2`](https://pub.dev/packages/dartssh2) (SSH) and
[`xterm`](https://pub.dev/packages/xterm) (terminal emulator widget).

## Setup

```sh
flutter pub get
flutter run              # pick a device: windows, android phone/emulator
```

release mode:

```sh
flutter run --release
flutter build apk --release
```

Network permissions are already set: `INTERNET` in the Android main manifest,
`com.apple.security.network.client` in both macOS entitlements files.

Web is not supported (browsers can't open raw TCP sockets).

