# YouTubeVR-iOS

VR-first YouTube client for iPhone and iPad. The app combines a familiar YouTube browser with a SceneKit VR menu, CoreMotion head tracking, Google authorization and left Joy-Con controller support.

## Возможности

- **Google OAuth 2.0**: native iOS flow, PKCE (S256), `state`, refresh tokens and Keychain storage.
- **YouTube Data API v3**: trending videos, search, subscriptions and channel videos. Without credentials the app shows a small built-in featured list.
- **VR menu**: SceneKit cards, a dark virtual room, mono/stereo modes and head rotation through CoreMotion.
- **Left Joy-Con over Bluetooth**: GameController input for stick, D-pad, L, ZL, minus and Capture.
- **Green left Joy-Con 3D model**: generated in SceneKit; the stick tilts and pressed buttons light up with live input.
- **YouTube playback**: official YouTube IFrame embed in a full-screen player.
- **Settings**: OAuth Client ID, optional web-client redirect URI, API key, stereo mode and device status.
- **iOS 18+**: deployment target is iOS 18.0 with no artificial upper version limit.

## Требования

- macOS with Xcode 16 or newer (Xcode 16 is needed for the iOS 18 SDK).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- An iOS 18+ device or simulator for running the app.
- A Google Cloud project for real YouTube API/OAuth access.
- An Apple Developer team and signing certificate/provisioning profile only when you want a signed, installable IPA.

## Локальная сборка

```bash
brew install xcodegen       # skip if already installed
xcodegen generate --spec project.yml
open YouTubeVR.xcodeproj
```

In Xcode select your development team under **YouTubeVR → Signing & Capabilities**. The bundle identifier is:

```text
com.youtubevr.app
```

The generated `.xcodeproj` is intentionally ignored by Git; `project.yml` is the source of truth.

## Google authorization and YouTube API

Credentials are user-specific and are **not** committed to this repository.

1. Open [Google Cloud Console](https://console.cloud.google.com/) and create/select a project.
2. Enable **YouTube Data API v3** under **APIs & Services → Library**.
3. Configure the OAuth consent screen. If it is in Testing mode, add your Google account as a test user.
4. Under **APIs & Services → Credentials**, create an **OAuth client ID** of type **iOS**.
5. Use bundle ID `com.youtubevr.app` and, when requested, your Apple Team ID.
6. Copy the Client ID into the app under **Settings → Google OAuth → Client ID**, then save and open sign-in.
7. Optionally add a YouTube Data API key under **Settings → YouTube Data API v3** for browsing without signing in.

For a native iOS client, the app derives the callback from the reversed Client ID and uses PKCE. The callback scheme is passed to `ASWebAuthenticationSession`; the bundle-ID scheme `com.youtubevr.app` is also registered in `Info.plist` as a fallback/custom-scheme option. If you use a **web** OAuth client instead, set its exact authorized redirect URI in **Settings → Redirect URI override**. Google iOS clients do not have a client secret; leave that field empty.

Official references:

- [OAuth 2.0 for installed apps](https://developers.google.com/identity/protocols/oauth2/native-app)
- [Sign in with Google for iOS](https://developers.google.com/identity/sign-in/ios/start-integrating)

## Left Joy-Con

1. Hold the SYNC button on the left Joy-Con until its LEDs flash.
2. Open iOS **Settings → Bluetooth** and pair **Joy-Con (L)**.
3. Open the app’s **Joy-Con** tab to see the green 3D model and live input.
4. Open **VR** to control the menu.

| Joy-Con input | Action |
| --- | --- |
| Left stick / D-pad | Move menu focus |
| L or stick click | Open selected video/channel |
| ZL | Back / close player |
| Minus (−) | Next VR section |
| Capture | Recenter head tracking |

The app uses Apple’s GameController framework, so controller availability depends on the iOS version and how the Joy-Con is paired. The green model is a procedural 3D model, not a copyrighted external asset.

## GitHub Actions и IPA

The workflow is [`.github/workflows/ios.yml`](.github/workflows/ios.yml). It runs on pushes to the current Arena branch and can also be started manually with **Actions → Build YouTubeVR IPA → Run workflow**.

The workflow:

1. installs XcodeGen on a macOS runner;
2. generates `YouTubeVR.xcodeproj`;
3. validates the plist and asset catalogs;
4. builds a Release archive for a generic iOS device;
5. packages `Payload/YouTubeVR.app` as `YouTubeVR-unsigned.ipa`;
6. uploads it as the **YouTubeVR-unsigned-IPA** artifact.

**Important:** the current workflow deliberately produces an **unsigned** IPA because no Apple signing secrets are stored in the repository. An unsigned archive is useful for inspection/CI, but installing it on a phone requires signing with your Apple Developer certificate and provisioning profile. To export a signed archive locally, build with signing enabled and use:

```bash
xcodebuild -exportArchive \
  -archivePath YouTubeVR.xcarchive \
  -exportOptionsPlist ExportOptions.plist \
  -exportPath ./ipa
```

Do not commit certificates, provisioning profiles, OAuth secrets or API keys.

## Project structure

```text
project.yml                         XcodeGen specification
YouTubeVR/
  YouTubeVRApp.swift                app entry point
  Info.plist                        permissions and OAuth configuration
  Models/Models.swift               domain models and API DTOs
  Services/                         OAuth, YouTube API, CoreMotion, GameController
  Views/                            SwiftUI, SceneKit VR menu and green Joy-Con
  Assets.xcassets/                  app icon and accent color
.github/workflows/ios.yml           GitHub Actions IPA build
ExportOptions.plist                 signing export options
```

## Compatibility note

The minimum deployment target is iOS 18.0. There is no hard-coded iOS 27 cutoff; later releases are supported as long as Apple continues to provide the used APIs (SwiftUI, SceneKit, CoreMotion, GameController, AuthenticationServices and WebKit). A device/simulator and real Google/Apple credentials are required to verify the complete sign-in and controller flow.
