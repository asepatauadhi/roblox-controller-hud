# Roblox Controller Input HUD (RGB Edition)

Lightweight, matte-black draggable controller input overlay for Roblox. Every pressed button, trigger, D-Pad direction, and analog stick illuminates with a smooth synchronized RGB wave — with **0% idle CPU usage**.

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/asepatauadhi/roblox-controller-hud/main/main.lua"))()
```

## Features

- **Sleek Matte Black UI + RGB on Press**: Compact dark obsidian layout (`308x176`) that bursts into smooth rainbow RGB when pressed and glides smoothly back to black on release.
- **Full Controller Support (`Gamepad1`–`Gamepad8`)**:
  - Face buttons (`A / B / X / Y` or PlayStation vector `✕ / ○ / □ / △`)
  - D-Pad (`Up / Down / Left / Right`)
  - Bumpers (`LB / RB` or `L1 / R1`)
  - Analog Triggers (`LT / RT` or `L2 / R2`) with live pressure fill bars (`0%–100%`)
  - Analog Thumbsticks (`LS / RS`) with live directional movement + `L3 / R3` click detection
  - `View / Menu` (`Share / Options`)
  - Bottom live input readout pill showing all active inputs simultaneously
- **Smooth Draggable UI**: Works with Mouse and Mobile Touch (multi-touch isolated) with automatic viewport clamping.
- **Quick Controls**:
  - `XBOX` / `PS` — switch button labels & vector icons instantly
  - `0.8x` / `1.0x` / `1.25x` — resize HUD scale
  - `DRAG` / `LOCK` — lock position so accidental taps pass through
  - `-` / `+` — minimize to a compact status bar (still displays live RGB inputs)
  - `X` — cleanly closes and disconnects all listeners
- **Bug-Free & Lightweight**:
  - Does not drop inputs when `gameProcessedEvent` is true
  - Auto-resets states on `GamepadDisconnected` and `WindowFocusReleased` (no stuck inputs)
  - Safe re-execution cleanup (running the loadstring again replaces the previous HUD with zero leaks)
  - Works in Roblox executors (`gethui` / `CoreGui`) and Roblox Studio (`StarterPlayerScripts` / `StarterGui`)
