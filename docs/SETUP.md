# Setting up this fork

What has to be set outside the code for this fork (yhur/sill) to work as it is used: on the Mac, on the iPhone, and
the switches that have no row in Settings. Building and installing is in docs/BUILD-AND-RUN.md and
docs/DEVELOPMENT.md. Each step says whether it was tried or only read; the iOS paths are from iOS 27.3 where tried.

## The Mac

1. Build and open Sill.app: `swift build -c release`, `Scripts/make-app.sh`, `open .build/Sill.app`.
2. Grant what it asks for, in System Settings › Privacy & Security: **Screen Recording** (the picture) and
   **Accessibility** (the device's clicks and keys, and the input mask). Tried.
3. Sill's Settings: Remote Access on (to reach the Mac from away), Virtual Desktop on. Tried.
4. This fork's switches: Settings › Devices, Remote use (and Wait for a device in the background above it). Each is a
   key in the fork's own domain, `com.tosshub.sill.mac`, so `defaults write` sets the same thing. They change nothing
   outside Sill, and a change counts from the next time a device connects.

| Settings › Devices | Key | Unset | What it does |
| --- | --- | --- | --- |
| Hide this Mac's screens by mirroring | `blankByMirror` | off | The Mac's screens show nothing during a session either way. On (as used), they mirror the Virtual Desktop, so the Dock, the menu bar and new windows are on the device. Off, they are covered in black. |
| Keep this Mac's keyboard and trackpad out | `maskLocalInput` | on | Keys and clicks at the Mac do nothing while a device is connected or awaited; ⌃⌘Q and the password take it back. |
| Smooth pointer | `pointerEcho` | on | The Mac sends its pointer's position and the device draws it between frames. Off, the pointer is part of the picture. |
| Send sound while this Mac is silent | `sendSilence` | off | Off, a silent Mac sends no sound. |
| Wait for a device in the background | `awayHold` | 1800 | Seconds the Mac waits, dark and unlocked, for a device that went without Disconnect before it locks. `0` locks at once. |

"Unset" is what Sill does when the key was never set. `cursorInPicture` has no row: the pointer is drawn into the picture
for any device that is not sent its position, unless the key is set to false.

To see what is set: `defaults read com.tosshub.sill.mac`. To take one back: `defaults delete com.tosshub.sill.mac <key>`.

## The iPhone

1. Install Sill from this fork (docs/BUILD-AND-RUN.md) and pair it with the Mac from Sill's menu, at the Mac. Tried.
2. **A mouse needs AssistiveTouch.** Settings › Accessibility › Touch › AssistiveTouch, on. Without it an iPhone
   passes a mouse's travel but not its buttons or wheel (docs/steps/2026-12-13-desktop-only.md). Tried.
   - The mouse itself: Bluetooth, or its USB receiver on a USB-C adapter or hub (a Logitech Bolt receiver avoids
     Bluetooth, which shares the radio with Wi-Fi).
   - AssistiveTouch's own floating menu button is not needed: AssistiveTouch › Always Show Menu off hides it while a
     mouse is connected. Read from Apple's guide, not tried.
3. **The on-screen keyboard with a mouse attached.** iOS hides its keyboard while it believes a hardware keyboard is
   attached, and some mice and receivers report themselves as one. Settings › Accessibility › Touch › AssistiveTouch ›
   Show Onscreen Keyboard, on. Then Sill's Keyboard button brings the keyboard up. Tried.
4. **AssistiveTouch's pointer, the circle.** iOS draws it above every app and no app can hide or move it on an iPhone.
   To make it less visible: Settings › Accessibility › Pointer Control (shown while a mouse is connected): Pointer Size
   to the smallest, Color to none, Automatically Hide Pointer on. Tried: "a little bit better".
5. In Sill's own Settings on the phone: Sound and Arrow Keys as wanted. Upright, the row over the pad has Keyboard,
   Tab and Esc.

## The iPad

Install and pair as the iPhone. iPadOS passes a mouse whole and lets Sill lock and hide its pointer, so none of the
AssistiveTouch steps apply.

## Leaving and coming back

- **Sill to the background** (another app, the Home Screen): iOS ends the connection. The Mac stays dark and silent and
  waits `awayHold` seconds; open Sill again in that time and the desktop is back with no password. While it waits, the Mac's own keyboard and trackpad are kept
  from it; ⌃⌘Q, then the password and Return, take it back.
- **Disconnect** in Sill: the Mac locks at once.
- **Sill swiped away in the app switcher, straight from Sill**: as Disconnect, the Mac locks at once.
- **Sill swiped away after a while behind another app**: iOS ends a suspended app without telling it, so the Mac
  cannot tell it from the background: it waits, then locks.

## When something does not work

- No click from the mouse on the iPhone: AssistiveTouch is off, or the build is older than 2026-12-16.
- No keyboard on the iPhone with a mouse attached: step 3.
- The Mac's own keyboard does nothing: a device is connected (`maskLocalInput`); ⌃⌘Q and the password take the Mac back.
- An install fails with "developer disk image could not be mounted": the device is locked.
- The Mac's log: `~/Library/Logs/Sill/Sill.log`.
