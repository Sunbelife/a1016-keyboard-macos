---
name: pair-a1016-keyboard
description: Pair or reconnect the original white four-AA Apple Wireless Keyboard A1016 on a Mac, including cases where discovery succeeds but no PIN appears. 适用于白色透明底、滑动开关的苹果 G5 老蓝牙键盘。
---

# Pair an Apple A1016 keyboard

Use the bundled [a1016-pair](scripts/a1016-pair) as the logged-in Mac user. It requires Python 3.9+, Apple's command line tools and blueutil (tested with 2.14.0). If blueutil is missing, Homebrew provides it via `brew install blueutil`.

1. Identify the physical keyboard and its Bluetooth address. Run `scripts/a1016-pair scan` from the skill folder while its green light is flashing. If multiple devices share its name, compare the results with this keyboard switched off and on before selecting its address.
2. Run `scripts/a1016-pair status ADDRESS`. If already paired and connected, ask the user to type in a text field. For a saved but disconnected device, `pair ADDRESS` first attempts to reconnect. If that fails, explain the stale record and get the user's agreement before forgetting this specific keyboard in Bluetooth settings.
3. For first pairing, have the user keep the physical keyboard within reach. Explain that the helper will temporarily change the system-wide `ClassicPairingEnabled` preference and that macOS may request administrator authorization. Run `scripts/a1016-pair pair ADDRESS` with live output. The administrator prompt belongs on the Mac.
4. At **SCAN NOW**, have the user cycle the keyboard's sliding switch. At **PAIR NOW**, promptly tell them to type **000000** on the white keyboard's top number row and press **Return**. They can do this as soon as this message appears, even without an on-screen PIN box. The tool targets the exact address just rediscovered and allows one pairing attempt per run.
5. Verify both `paired=True` and `connected=True` after cleanup, then ask for a typing test. `hidutil list | grep -F 'Apple Wireless Keyboard'` can confirm a registered HID keyboard. A cached name or a successful pair command alone cannot confirm input.

A failed fresh scan, a timed-out Bluetooth link, and a rejected PIN are different outcomes. Report the stage that was actually reached. HCI status `0x04` is Page Timeout and `0x22` is LMP Response Timeout on a classic link. macOS can log “Unsupported legacy Q6 keyboard” after either failure; this same keyboard subsequently paired and typed. Preserve other devices' records and the user's working Bluetooth configuration.
