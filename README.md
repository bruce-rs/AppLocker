# App Locker

An iOS app that blocks the apps you choose all day, except during the time windows you allow. For example, Instagram can be open only from 12:00 to 13:30 and from 19:00 to 20:30.

It uses Apple's Screen Time APIs, so blocked apps show a system block screen and can't be used. App Locker doesn't need to be running for this to work.

## Features

- **Allowed time windows:** choose apps, categories or websites to block, and set up to 10 daily windows when they're allowed.
- **Emergency unlocks:** open a blocked app from its block screen for a short time. You set the length and how many you get per day. All locked apps stay unlocked until the time is up.
- **NFC tags:** register up to 10 NFC tags, for example one in the kitchen and one in the car. While blocking is on, turning it off or changing any setting needs a scan of one of them.
- **Stays on your device:** settings are kept on the device, and nothing is sent anywhere.

## Requirements

- Xcode with the iOS 27 SDK
- An iPhone running iOS 27. The Screen Time APIs don't work in the Simulator.
- An Apple Developer account
- NFC tags (optional). Any tag the iPhone can read works, since App Locker only uses the tag's hardware ID (stored as a SHA-256 hash).

## Project structure

| Target                  | What it does                                                                                           |
| ----------------------- | ------------------------------------------------------------------------------------------------------ |
| `AppLocker`             | The main app: choosing apps, windows, emergency settings and NFC tags                                  |
| `AppLockerMonitor`      | Device Activity Monitor extension: blocks and unblocks apps when windows and emergencies start and end |
| `AppLockerShieldConfig` | Shield Configuration extension: how the block screen looks                                             |
| `AppLockerShieldAction` | Shield Action extension: handles the buttons on the block screen, including Emergency                  |

The targets share their settings through an App Group. The code they share is in `AppLocker/Shared/`; each file there is also a member of the three extension targets.

## Building it yourself

The project is signed with my team and identifiers (they are public but won't work for you), so change these first:

1. In each of the 4 targets, under **Signing & Capabilities**, select your own team.
2. Change the bundle identifiers from `pub.brs.applocker…` to your own prefix.
3. Change the App Group `group.pub.brs.applocker` to your own:
   - in all 4 `.entitlements` files
   - in `appGroupID` in `AppLocker/Shared/AppGroup.swift`
4. Build and run the `AppLocker` scheme on your iPhone, then allow Screen Time access when asked.

The Family Controls capability works for development builds. Distributing the app through TestFlight or the App Store also needs Apple to approve the Family Controls (Distribution) entitlement.

## Tests

`AppLockerTests` covers the logic that decides when apps are locked, what the extensions do when a window or emergency starts or ends, the block screen's text, and loading settings saved by older versions. Run them with ⌘U on the `AppLocker` scheme, on any iOS Simulator. The parts that need a real iPhone (Screen Time shields, schedules and NFC) aren't unit tested.

## Secret scanning

A pre-commit hook runs [gitleaks](https://github.com/gitleaks/gitleaks) on staged changes and stops the commit if it finds a key, token or password. Enable it once after cloning:

```sh
brew install gitleaks
git config core.hooksPath .githooks
```

## License

MIT. See [LICENSE](LICENSE).
