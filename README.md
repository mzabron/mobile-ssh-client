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


## Built-in AI

The default AI provider goes through a Cloudflare Worker in `ai-proxy/`. The
Worker holds the Gemini API key and only accepts requests carrying the app token,
so no provider key ships inside the app.

Deploy the Worker (once):

```
cd ai-proxy
npm install
npx wrangler login
npx wrangler deploy
npx wrangler secret put GEMINI_API_KEY
npx wrangler secret put APP_TOKEN
```

Copy `ai.local.example.json` to `ai.local.json` (git-ignored), fill in the
Worker URL and the same app token, then build with it:

```
flutter build apk --dart-define-from-file=ai.local.json
flutter run -d windows --release --dart-define-from-file=ai.local.json
```

Without this file the app builds normally; the built-in provider is just
hidden and users pick their own provider and key in Settings.
