# Apple Wireless Keyboard A1016 on Mac: pairing and function keys

The original white Apple Wireless Keyboard has a clear base, a sliding switch and four AA batteries. We paired one to an M6 Mac mini using its built-in Bluetooth on macOS 27.3 Beta (26C5035r) with blueutil 2.14.0. macOS registered the HID keyboard, and the owner confirmed typing. This is one tested hardware and OS combination. [中文指南](README.md)

## Use the function row after pairing

The optional A1016 Keys layout gives F1–F4 editing and screenshot actions, F5/F6 native display brightness, and the top-right ⏏ key play/pause. Build the helper locally after pairing. [Key map, installation and removal](function-keys/README.en.md)

## Pair the keyboard

1. Download `a1016-pair` from the [latest release](https://github.com/Sunbelife/a1016-keyboard-macos/releases/latest). It is a readable Python script. You need Python 3.9+, Apple's Command Line Tools (for `/usr/bin/python3`) and blueutil. If you need the command line tools, run `xcode-select --install`. With Homebrew installed, run `brew install blueutil`. Allow your terminal to use Bluetooth if macOS asks.
2. Switch the white keyboard off and on. While its green light flashes, scan for its Bluetooth address.

   ```sh
   cd ~/Downloads
   python3 ./a1016-pair scan
   ```

   Identify your keyboard in the results. If several nearby devices have the same name, compare scans with the keyboard off and on.
3. Run the following command as your regular login user. Paste the address at the prompt. Approve the macOS administrator dialog for the temporary Classic pairing setting.

   ```sh
   python3 ./a1016-pair pair
   ```

4. At **SCAN NOW**, slide the keyboard off and on again. At **PAIR NOW**, type **000000** on the white keyboard's **top number row**, then press **Return**. The tool supplies the same six digits on the Mac. You can type them on the keyboard even if macOS shows no PIN dialog.
5. Look for `paired=True  connected=True` after the temporary setting is restored. Type in a text field to verify input. To check later, run `python3 ./a1016-pair status`.

You can also pass the address as an argument to `pair` or `status`. A saved pairing gets a reconnect attempt first. If it fails, check the device in System Settings → Bluetooth, forget that A1016, then retry.

## What changes

For a new pairing, the tool temporarily writes the string `1` to the system Bluetooth preference `ClassicPairingEnabled`, notifies the Bluetooth service, and waits for a fresh sighting of the exact address. A small administrator helper restores the previous value and type on completion, failure, or loss of the caller. If the key was absent, it removes the temporary key. A hard system shutdown can prevent cleanup. The utility leaves an existing enabled setting and other devices' pairings alone. It uses the Bluetooth stack and HID driver already in macOS.

The successful sequence used `blueutil --inquiry 10` after enabling Classic pairing, then `blueutil --pair <keyboard-address> 000000` immediately after the target appeared. Substitute the actual address. Earlier four-zero attempts on this Mac failed; the successful attempt used six.

A device name in Settings may be cached. A fresh scan, a paired device, a connected link, and actual typing are separate checks. In our unsuccessful attempts we saw HCI status `0x04` (Page Timeout) and `0x22` (LMP Response Timeout). Neither attempt reached PIN verification. The same keyboard later worked after macOS had logged “Unsupported legacy Q6 keyboard.” [Bluetooth controller error codes](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-54/out/en/architecture%2C-mixing%2C-and-conventions/controller-error-codes.html)

## Install the Codex skill

Download `pair-a1016-keyboard.zip` from the [release](https://github.com/Sunbelife/a1016-keyboard-macos/releases/latest), extract it, and place the entire `pair-a1016-keyboard` directory in `~/.agents/skills/`. In a new Codex chat, ask “Use $pair-a1016-keyboard to connect my original white Apple keyboard.” The archive includes the [skill](skills/pair-a1016-keyboard/SKILL.md) and the same [CLI](skills/pair-a1016-keyboard/scripts/a1016-pair) as the standalone download. To verify all release assets, place them alongside `SHA256SUMS` and run `shasum -a 256 -c SHA256SUMS`. If you downloaded only the pairing tools, run `shasum -a 256 a1016-pair pair-a1016-keyboard.zip` and compare the two entries.

The six-digit procedure was reported by an A1016 owner on macOS 27.2.1. Thanks to the blueutil maintainers and keyboard owners who documented their results. [blueutil](https://github.com/toy/blueutil) · [Six-digit PIN report](https://www.reddit.com/r/VintageApple/comments/1t9g2l7/ive_had_this_gorgeous_a1016_wireless_keyboard_for/) · [Upstream A1016 discussion](https://github.com/toy/blueutil/issues/71)
