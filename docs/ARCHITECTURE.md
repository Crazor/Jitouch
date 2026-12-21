# Jitouch Architecture

## Overview

**Jitouch** is a native macOS app (Objective-C/Cocoa) that extends the built-in multi-touch support of MacBook trackpads, the Magic Mouse and the Magic Trackpad. Users map custom gestures, and characters drawn with a finger or the mouse, to actions such as switching tabs, closing windows or changing spaces, globally or per application. It is licensed GPL-3.0-or-later.

Jitouch used to ship as a System Preferences pane with a separate helper app. It is now a single standalone app that lives in the menu bar: the gesture engine and the settings window run in one process. It targets macOS 13+.

## Top-level layout

- [Application/](../Application/): all source code, XIBs, assets, `Info.plist` and entitlements
- [Config/](../Config/): build settings (`Debug.xcconfig`, and the gitignored `Local.xcconfig` for local signing)
- [Tools/](../Tools/): icon generation. `make-icons.sh` renders the "Ji" glyph layer of the app icon (`Application/AppIcon.icon`, an Icon Composer document) and the menu bar template images from `render-icon.swift`, using the Mukta Mahee font that ships with macOS. `make-volume-icon.sh` renders the DMG's volume icon from `AppIcon.icon` during `make dist`.
- [docs/](.): this document, [GESTURES.md](GESTURES.md), [TOUCHSCREEN.md](TOUCHSCREEN.md) (why the PROLED XDR touchscreen is not supported) and the architecture decision records in [adr/](adr/)
- `Pods/` (generated, not tracked): CocoaPods dependencies (Sparkle for updates)
- [Jitouch.xcworkspace](../Jitouch.xcworkspace) and [Makefile](../Makefile): build entry points
- [appdmg.json](../appdmg.json): DMG layout for `make dist`
- [.github/workflows/](../.github/workflows/): CI build

## Key source files

- [Gesture.m](../Application/Gesture.m): the gesture engine, the heart of the app. See [GESTURES.md](GESTURES.md) for a walkthrough.
- [JitouchAppDelegate.m](../Application/JitouchAppDelegate.m): app lifecycle. Loads settings, checks the Accessibility permission, starts the gesture engine, manages the menu bar item (on/off, Settings, Launch at Login, Quit) and reloads the engine after wake.
- [JitouchPref.m](../Application/JitouchPref.m): controller of the settings window (`Preferences.xib`).
- [LoginItem.m](../Application/LoginItem.m): launch at login via `SMAppService.mainApp` (turned on at first launch of a Release build).
- [InputWatchdog.m](../Application/InputWatchdog.m): keeps the event tap and the multitouch callbacks alive. Restores a disabled or missing tap, follows the Accessibility permission, counting only access to all apps on macOS 27.3 (menu bar icon off and a "Set Up Permission…" menu entry while it is missing), and checks each input path against the other to recreate the tap or reload the devices when one goes quiet. It tells a stale entry from a missing one with TCC's private `TCCAccessPreflight`; TCC caches that answer per process, so while the entry is stale it asks a fresh `Jitouch --accessibility-preflight` process (see `main.m`).
- [AccessibilitySetup.m](../Application/AccessibilitySetup.m): the setup window shown at launch and from the menu while the permission is missing. It gives the steps for the running macOS version and opens System Settings. When Jitouch is listed but not allowed (a stale entry after a signature change), step 1 offers Reset Permission, the only place Jitouch resets its own entry, and only on the user's click; macOS would not prompt again after a reset. The window comes forward at each stage: step 2 once the old entry is gone, then the Live Activity hint once the permission is granted, then "You're all set" once the Live Activity is off.
- [LegacyCleanup.m](../Application/LegacyCleanup.m): removes what every earlier version used to start itself (LaunchAgents under three labels, 2.x login items, running 2.x copies) and offers to trash an old `Jitouch.prefPane`. Its header lists all versions.
- [TrackpadTab.m](../Application/TrackpadTab.m), [MagicMouseTab.m](../Application/MagicMouseTab.m), [RecognitionTab.m](../Application/RecognitionTab.m): the per-device settings tabs: gesture lists, per-app command tables and options.
- [GesturePreviewView.m](../Application/GesturePreviewView.m): animated illustrations of each gesture in the settings window.
- [Settings.m](../Application/Settings.m): reads and writes the settings in `~/Library/Preferences/<bundle ID>.plist` via `CFPreferences`, and creates the defaults on first launch.
- [Log.h](../Application/Log.h): logging via the unified log (`os_log`). Subsystem is the bundle identifier (`app.jitouch.Jitouch`, Debug `app.jitouch.Jitouch.debug`), with categories `gesture`, `device`, `touch` (per-frame, Debug builds only), `eventtap`, `lifecycle` and `settings`. Read with `/usr/bin/log show --info --debug --predicate 'subsystem BEGINSWITH "app.jitouch"'`.
- [KeyUtility.m](../Application/KeyUtility.m): key code handling and synthesized keystrokes for custom shortcuts.
- [CursorWindow.m](../Application/CursorWindow.m), [GestureWindow.m](../Application/GestureWindow.m): on-screen overlays, the move/resize cursor and the drawn character path.
- [AutoSetDelegate.m](../Application/AutoSetDelegate.m): the character recognition options sheet, including automatic calibration of the index-to-ring-finger distance by reading the trackpad directly.

## How it fits together

1. At launch, the app delegate loads the settings and creates a `Gesture` instance.
2. The gesture engine registers frame callbacks with the private MultitouchSupport framework for every trackpad and Magic Mouse, and installs a Quartz event tap for mouse and scroll events. The event tap needs the Accessibility permission.
3. Per-frame detectors and the character recognizer turn touches into gesture names, and `dispatchCommand` maps each name through the per-app, per-device settings to a built-in action or a synthesized keystroke. See [GESTURES.md](GESTURES.md).
4. The settings window writes changes through `Settings`, and the engine reloads its configuration (`-[Gesture reload]`). The engine also reloads on wake and on `SIGHUP`.

The app is a regular app while the settings window is open, so it appears in the Dock, and switches to a menu-bar-only accessory app when the window closes.

## Build and identities

`make build` builds the Debug app, `make release` the Release app, and `make dist` packages the Release app into a DMG with `appdmg` (npm). Debug builds are named `Jitouch Debug.app` and use the bundle ID `app.jitouch.Jitouch.debug`, so they never share permissions or settings with a release. Signing for development is described in the [README](../README.md#code-signing-for-development), and the signing identities in [ADR 0001](adr/0001-code-signing-identities.md).
