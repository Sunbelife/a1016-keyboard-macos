# A1016 Keys · Function keys for the white Apple Wireless Keyboard

Copy a selection with F2, capture part of the screen with F4 and paste the image into a chat with F3. The original ⏏ key becomes play/pause. This optional layout is for the four-AA Bluetooth A1016. [Pairing guide](../README.en.md) · [中文说明](README.md)

| Key | Action | Key | Action |
| --- | --- | --- | --- |
| F1 | Select all (⌘A) | F9 | Next desktop |
| F2 | Copy (⌘C) | F10 | Mission Control |
| F3 | Paste (⌘V) | F11 | Control Center |
| F4 | Capture a selection to the clipboard | F12 | Capture a selection to the configured save location |
| F5 | Display brightness down | F13 | Spotlight |
| F6 | Display brightness up | F14 | Open or activate WeChat |
| F7 | Previous desktop | F15 | Open or activate ChatGPT |
| F8 | Show desktop | F16 | Ordinary F16, available to apps |
| ⏏ | Play/pause | Volume and mute keys | Standard audio controls |

## Install

Pair and connect the keyboard first. Use your normal macOS login, Python 3.9+ and Apple Command Line Tools with clang and the macOS SDK. Run `xcode-select --install` if needed. Download and extract `a1016-function-keys.zip`, then run the following commands from the extracted `function-keys` directory or the directory of that name in this repository. [Download](https://github.com/Sunbelife/a1016-keyboard-macos/releases/tag/v1.1.0)

```sh
python3 ./a1016-keys list
python3 ./a1016-keys install
python3 ./a1016-keys status
```

If several A1016 keyboards are connected, pass `--location <ID>` to `install`, using an ID printed by `list`. The installer builds and ad-hoc signs the helper on your Mac. A per-user LaunchAgent runs it at login and the app reapplies the layout on reconnect.

In **System Settings → Privacy & Security → Accessibility**, enable **A1016 Keys** so it can send editing, desktop and screenshot shortcuts. To add it manually, click **+**, press ⌘⇧G and enter `~/Library/Application Support/A1016 Function Keys/A1016 Keys.app`. An updated local build can need fresh approval. If the switch is on and editing fails after an upgrade, remove the old entry and add the current app by path.

## Check the result

1. Type a couple of words in TextEdit. Press F1 and F2. Move to a new line and press F3 to paste the selection.
2. Press F4 and drag a selection. Choose **File → New from Clipboard** in Preview. F12 uses the separate system action for saving a selection.
3. Press F5 and F6 and look for the brightness indicator. While music is playing, press ⏏ twice to pause and resume.
4. Desktop navigation needs an adjacent Space. F14/F15 need their respective apps installed.

## Compatibility and shortcut conflicts

HID remapping matches Apple's vendor ID, the A1016 product ID, Bluetooth transport and the selected location ID. The original hardware test used macOS 27.3 Beta on a Mac mini with Studio Display. The owner confirmed the native brightness indicator and the physical ⏏ key pausing and resuming playback. Display brightness depends on macOS support for the attached display. The public build and mapping logic have separate checks. Use the steps above to verify editing and screenshots on your Mac.

For desktops, Control Center and screenshots, the helper reads your enabled macOS keyboard shortcuts and forwards them. Enable the corresponding actions in **System Settings → Keyboard → Keyboard Shortcuts**. `status` reports the device connection, how many of the 17 HID assignments match and which system actions are enabled. Shortcut lookup uses private system symbols that can change across macOS releases.

While the selected keyboard is connected, the helper registers the bare function keys it needs from F3/F4/F5, F7–F9, F13 and F17–F20. A second keyboard producing one of those keys can trigger the same action. Resolve any conflict with another shortcut manager and restart the login helper. F4 uses the macOS screenshot UI and replaces the clipboard when you complete the selection.

## Uninstall

Run from the downloaded `function-keys` directory. Keep the keyboard connected to restore mappings previously present in the current connection.

```sh
python3 ./a1016-keys uninstall
```

The command stops the login helper, removes the app and restores the keys it still owns. Per-connection HID mappings expire when the device disconnects. You can remove A1016 Keys from the Accessibility list with the **–** button.
