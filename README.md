# PianoCars

A tiny SwiftUI iPad app that listens to a MIDI keyboard and turns piano notes into animated car lanes.

## Run on iPad

1. Open `PianoCars.xcodeproj` in Xcode.
2. Select the `PianoCars` target.
3. In **Signing & Capabilities**, choose your Apple Developer team.
4. If Xcode asks, change the bundle identifier from `com.example.pianocars` to something unique.
5. Connect your iPad, select it as the run destination, and press Run.

You can also run:

```bash
./run-ipad.sh
```

## Test with a MIDI keyboard

1. Connect a USB MIDI keyboard to the iPad with a USB-C cable or adapter, or pair a Bluetooth MIDI keyboard.
2. Launch the app.
3. Tap **Refresh**.
4. Press a piano key.

Each Note On event launches a car in one of four lanes. The app also shows the last MIDI note name, note number, velocity, and channel.

If Xcode says the iOS platform is not installed, open **Xcode > Settings > Components** and install the iOS platform/runtime first.
