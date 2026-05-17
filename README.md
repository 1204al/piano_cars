# PianoCars

PianoCars is a tiny SwiftUI iPad app that turns piano practice into a visual game. A child follows the highlighted note, plays the matching MIDI key, and watches a car drive from the piano to the note on the score.

The idea is simple: build extra associations around every note. The note name, the glowing piano key, the score highlight, and the car color all point to the same pitch, so reading music starts to feel less abstract and more like matching a familiar pattern.

## Preview

These screenshots show the lesson after two score rows are filled with parked cars, plus two more completed notes on the next line. Dark and light themes use the same note-to-key color mapping.

| Dark Landscape | Light Landscape |
| --- | --- |
| <img src="docs/images/pianocars-landscape.png" alt="PianoCars in dark landscape orientation with cars parked on completed notes" width="520"> | <img src="docs/images/pianocars-light-landscape.png" alt="PianoCars in light landscape orientation with cars parked on completed notes" width="520"> |

| Dark Portrait | Light Portrait |
| --- | --- |
| <img src="docs/images/pianocars-portrait.png" alt="PianoCars in dark portrait orientation with cars parked on completed notes" width="320"> | <img src="docs/images/pianocars-light-portrait.png" alt="PianoCars in light portrait orientation with cars parked on completed notes" width="320"> |

## Real Setup

<img src="docs/images/pianocars-real-keyboard-setup.jpeg" alt="PianoCars running on an iPad above a Yamaha keyboard with colored stickers on the piano keys" width="360">

The colors are not random decoration. Each sticker color is a deliberate cue that connects the real piano key to the same pitch color in the app: the glowing on-screen key, the highlighted score note, and the car that parks on the note all use the same association. In the photo, the iPad is connected above the keyboard so the child can see the screen, the real keys, and the matching color system at the same time.

Many digital pianos and keyboards have a USB-B port, the same square-looking connector often used by printers. With a standard USB-B cable and the right USB-C or Lightning adapter, you can connect the piano directly to an iPad or laptop and use it as a MIDI keyboard.

## How It Works

1. The app highlights the next note in the song.
2. The matching piano key glows with the same color as the note.
3. When the player presses the correct key, a car drives to that note.
4. Completed notes keep their cars parked on the score.
5. The next note lights up, building a note-to-key-to-color association step by step.

The current song is **Happy Birthday to You**, arranged as a beginner-friendly practice view.

## Run on iPad

1. Open `PianoCars.xcodeproj` in Xcode.
2. Select the `PianoCars` target.
3. In **Signing & Capabilities**, choose your Apple Developer team.
4. If Xcode asks, change the bundle identifier from `com.example.pianocars` to something unique.
5. Connect your iPad, select it as the run destination, and press Run.

You can also build and install from the terminal:

```bash
./run-ipad.sh
```

## Test with a MIDI Keyboard

1. Connect a USB MIDI keyboard to the iPad with a USB-C cable or adapter, or pair a Bluetooth MIDI keyboard.
2. Launch the app.
3. Tap **Connect Piano** or **Refresh** if the keyboard is not detected automatically.
4. Press the glowing piano key.

Each correct Note On event advances the song and parks a car on the score. The app can also be played from the on-screen piano in the simulator or directly on the iPad.

If Xcode says the iOS platform is not installed, open **Xcode > Settings > Components** and install the iOS platform/runtime first.
