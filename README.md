# Trackdown for iOS

Native SwiftUI app for [trackdown.nl](https://trackdown.nl). iPhone only for v1.

## Requirements

- Xcode 27.1 or later (iOS 27.1 SDK, needed for full-screen iPhone Duo)
- iOS 27 deployment target
- Swift 6 language mode, strict concurrency set to complete

## Build

1. Create your local secrets file and fill in the values:

   ```sh
   cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
   ```

   | Setting | Used for |
   | --- | --- |
   | `TRACKDOWN_CLIENT_KEY` | `Trackdown-Client-Key` header on API calls |
   | `POSTHOG_PROJECT_TOKEN` | PostHog analytics; leave empty to disable |
   | `DEVELOPMENT_TEAM` | Signing for device builds |
   | `TRACKDOWN_API_BASE_URL` | Optional override of the API base URL |

   The app builds without this file, with an empty client key and analytics off.

2. Open `Trackdown.xcodeproj` and run the `Trackdown` scheme, or build from the command line:

   ```sh
   xcodebuild -project Trackdown.xcodeproj -scheme Trackdown \
     -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
   ```

3. Run the tests (Swift Testing suites in the local packages):

   ```sh
   xcodebuild -project Trackdown.xcodeproj -scheme Trackdown \
     -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
   ```

4. Lint with `swift-format` (ships with Xcode; config in `.swift-format`):

   ```sh
   xcrun swift-format lint --strict --recursive --parallel Trackdown Packages
   ```

   Fix formatting in place with `xcrun swift-format format --in-place --recursive --parallel Trackdown Packages`.

## CI

`.github/workflows/ci.yml` runs on every pull request and on pushes to `main`, on the `xcode-27` runner with Xcode 27.1 selected:

- **Lint**: `swift-format lint --strict`.
- **Build and test**: builds the app and its test bundles for the iOS Simulator with warnings treated as errors in the app target and our local packages (`TRACKDOWN_WARNINGS_AS_ERRORS=YES`, read by `Config/Base.xcconfig` and each local `Package.swift`; never set `SWIFT_TREAT_WARNINGS_AS_ERRORS` on the command line, it conflicts with remote packages), then runs the Swift Testing suites of every package with a `Tests` folder using `swift test` on the macOS host. Running on the host skips a 3+ minute simulator boot. SPM dependencies are cached, keyed on `Package.resolved` and the local `Package.swift` files.

A package with tests must list `.macOS("27.0")` in its `platforms`, and its tested code must build for macOS. Keep iOS-only code (UIKit, iOS-only SwiftUI) out of those packages or behind `#if os(iOS)`. Run the same tests locally with:

```sh
swift test --package-path Packages/TrackdownAPI
```

Also add new test targets to the `Trackdown` scheme's Test action, so `xcodebuild test` keeps running them on the simulator.

## Layout

```
Trackdown/            App target: entry point and wiring only
Config/               xcconfigs and Info.plist keys
scripts/              Maintenance scripts (sync-openapi.sh)
Packages/
  TrackdownAPI/       Client for trackdown.nl /api/v1
  GameCore/           Game rules, state and statistics
  DesignSystem/       Design tokens and Liquid Glass components
  Railway/            The 3D model railway the game is played out on (docs/railway.md)
  GameScreens/        Game screens and their models (Playing, Results, Statistics, Choose network, Archive)
  Analytics/          Analytics protocol on top of PostHog
  Notifications/      Push notification topics, keeping the device registered with the server, and the daily reminder
```

Feature code goes in a package. The app target only builds the configuration and passes it to the packages.

## Coding standards

See [docs/ios-standards.md](docs/ios-standards.md) for concurrency, SwiftUI, testing, localization, layout and Liquid Glass rules.

## Configuration

### Universal links

The app declares `applinks:www.trackdown.nl` and `applinks:trackdown.nl` and handles HTTPS
links on both hosts to `/{network}` and `/{network}/archief/{number}`, with an optional
`/en`, `/de` or `/fr` prefix. The site lives on `www`: the bare domain answers every
request, `apple-app-site-association` included, with a `308` to `www`, and Apple does
not follow redirects when it fetches that file. So `www` is the domain that actually
verifies; the bare one stays declared in case the redirect goes away. Unknown paths open
today's puzzle on the current network. Missing archive puzzles or a failed archive
lookup leave the app on today's puzzle in the requested network.

Device delivery also requires the website's `apple-app-site-association` file to
authorize the signed app's application identifier (website issue #94), and the
Associated Domains capability on the signing profile. Verify cold and warm launches
with a signed device build after that website configuration is deployed.

### Push notifications

The `aps-environment` entitlement comes from `TRACKDOWN_APS_ENVIRONMENT`: `development`
in Debug, `production` in Release. It decides which APNs environment the device token
belongs to. The app sends the same value to the server with the token, so the server
picks the matching APNs host. The App ID and its signing profiles need the Push
Notifications capability.

`DeviceRegistrar` (in `Notifications`) keeps the device registered at
`/api/v1/devices/{token}` with its topics, network, language and time zone. It checks at
launch, when the app comes to the foreground, and when the network or time zone changes,
and calls the server only when something changed or the last registration is 7 days old.
A failed call is made again at the next check. Without topics, or without permission to
show notifications, it removes the device from the server if it was registered, and
otherwise does not ask Apple for a token.

`NotificationSettings` (also in `Notifications`) holds the player's choices and the
system permission. The app never asks for permission at launch. It asks when the player
turns something on for the first time (Notify me on an upcoming network, or a setting on
the Notifications screen, opened from How to play), or else when the results of the first
finished game close. After a yes there, the Notifications screen opens, because nothing is
on by default. New networks, News and each Notify me are topics on the server. The Daily
reminder stays on the device.

`DailyReminder` (also in `Notifications`) schedules it as local notifications, one for each
of the next 30 days, because a repeating one cannot skip a day. Someone who does not open
the app for 30 days gets no more of them. A reminder comes at the time the player picked
(09:00 by default) on their own clock, or at midnight in Amsterdam if that day's puzzle is
not out by then, as in East Asia and Oceania. The puzzle the player finished on the network
being played is skipped. Everything is scheduled again when the app opens, when a game ends,
and when the setting, the network or the time zone changes. A player who travels without
opening the app gets the reminders at the same time of day in the new time zone.

`AppDelegate` is the notification center's delegate. A tapped notification becomes an
`OpenedNotification` (in `Notifications`), which reads `link` and `notificationId` from the
payload. The link opens like a website link, on a warm launch and a cold one. While the app
is open, notifications still show as a banner and in the list.

App Attest sends one call at a time, so the check waits for today's puzzle and a device
call gets 10 seconds, to keep it from holding up the game.

### Build settings

`Config/Debug.xcconfig` and `Config/Release.xcconfig` include `Base.xcconfig` first and the untracked `Secrets.xcconfig` last, so local values win. `Config/Info.plist` exposes the values to the app as `TrackdownAPIBaseURL`, `TrackdownClientKey`, `TrackdownAPSEnvironment`, `PostHogHost`, `PostHogProjectToken` and `PostHogEnvironment`, read by `AppConfiguration`.

In xcconfig files `//` starts a comment, so write URLs as `https:/$()/host/path`.

## Analytics

See [docs/analytics.md](docs/analytics.md) for how PostHog is set up and what every event carries, and [docs/privacy.md](docs/privacy.md) for the consent prompt, the privacy manifest and the App Store privacy answers.

## API client

App Attest enrollment, signing, and coordinated backend rollout: [docs/app-attest.md](docs/app-attest.md).

`TrackdownAPI` generates its client from `Packages/TrackdownAPI/openapi/v1.json` at build time with the [Swift OpenAPI Generator](https://github.com/apple/swift-openapi-generator) build plugin. The spec comes from `trackdown-website`; never edit it by hand. Refresh it from the live site (or a local one) with:

```sh
scripts/sync-openapi.sh
```

`Sources/TrackdownAPI/openapi.json` is a symlink to the vendored spec, because the plugin only reads a file with that name in the target. Create the client with `Client(apiConfiguration:)`: it adds the `Trackdown-Client-Key` and `Trackdown-App-Version` headers to every call and strips `Origin`, which the server rejects with `403 cross_origin`.

The spec has no `servers` entry and its paths already start with `/api/v1`, so `TRACKDOWN_API_BASE_URL` is the site's origin without a path.

The first time Xcode builds the package it asks you to trust the `OpenAPIGenerator` plugin. Command-line builds need `-skipPackagePluginValidation`.
