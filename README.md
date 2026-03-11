# Tiktak-game

A modern SwiftUI Tic-Tac-Toe app for iOS with two multiplayer connection modes:

- `Game Center` (online matchmaking with GameKit)
- `Bluetooth` / nearby networking (MultipeerConnectivity over Bluetooth/Wi-Fi)

## Features

- Clean, modern SwiftUI UI
- Create or join sessions with a 4-digit code
- Turn-based multiplayer sync
- Deterministic Bluetooth roles (`Host = X`, `Join = O`)
- Winning line highlight (green)
- Light haptic feedback on win
- Starter toast message at the beginning of each round
- Nearby peers panel and connection status badges for Bluetooth mode

## Project Structure

- `Tiktak-game/Models` - game models and payloads
- `Tiktak-game/Services` - networking services (`GameKitService`, `BluetoothSessionService`)
- `Tiktak-game/ViewModels` - game orchestration/state
- `Tiktak-game/Views` - SwiftUI screens and UIKit bridges

## Requirements

- Xcode 15+
- iOS 17+ recommended
- Two real iOS devices for Bluetooth testing

## Setup

1. Open `Tiktak-game.xcodeproj` in Xcode.
2. Select the app target and set your Team + Bundle Identifier.
3. Enable the `Game Center` capability (for Game Center mode).
4. Ensure `Info.plist` contains:
   - `NSBonjourServices` (Array) with `_tiktakmatch._tcp`
   - `NSLocalNetworkUsageDescription` (String)
   - `NSBluetoothAlwaysUsageDescription` (String)

## Running

1. Build and run on a device.
2. Choose connection mode in the app:
   - `Game Center`: create/join through Apple matchmaking.
   - `Bluetooth`: host with `Create Session`, join by entering the 4-digit code and tapping `Join`.

## Testing Multiplayer

### Game Center

- Sign into Game Center on both devices.
- Use matching app/capability configuration.
- Create a session on one device and join on the other.

### Bluetooth

- Keep both devices unlocked and app in foreground.
- Turn on Bluetooth and Wi-Fi on both devices.
- Host creates session; joiner enters code and taps join.
- Wait until `Link` badge shows `Connected`.

## Troubleshooting

- If Xcode cannot write to `DerivedData`, reset permissions and free disk space.
- If Bluetooth drops, leave and recreate the session.
- If device build fails with iOS/Xcode mismatch, use a compatible Xcode version for your iOS version.

## Notes

- Bluetooth mode is nearby/local networking, not internet multiplayer.
- For stable Game Center multiplayer testing, App Store Connect configuration may be required.
