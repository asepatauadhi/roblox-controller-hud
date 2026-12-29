# Roblox Controller HUD

Minimal matte-black draggable controller input overlay for Roblox. Quiet graphite surface, symbol-only controls, and smooth RGB lighting strictly on pressed inputs (**0% idle CPU**).

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/asepatauadhi/roblox-controller-hud/main/main.lua"))()
```

## Features

- **Minimal Matte-Black Deck (`264x120`)**: No noisy header banners, no footer boxes, no glowing chrome borders — only the buttons, triggers, and sticks you press light up in smooth RGB.
- **Full Controller Support (`Gamepad1`–`Gamepad8`)**:
  - Face buttons (`A / B / X / Y` or crisp PlayStation vector `✕ / ○ / □ / △`)
  - Unified D-Pad cross with vector chevrons
  - Bumpers (`LB / RB` or `L1 / R1`) and Analog Triggers (`LT / RT` or `L2 / R2`) with live pressure fill
  - Analog Thumbsticks (`L / R`) with live movement and `L3 / R3` click feedback
  - Select & Start hardware pills
- **Symbol-Only Settings Dock** (tap the quiet `•••` icon at the top center):
  - **Xbox / PlayStation icon**: switch button labels & vector icons
  - **Resize icon**: cycle `0.8x` / `1.0x` / `1.25x`
  - **Padlock icon**: lock drag position (touches pass through when locked)
  - **Minimize icon**: collapse into a compact `52x24` live-dot pill
  - **Close icon**: cleanly destroy UI and disconnect all listeners
- **Bug-Free**: Multi-touch safe drag with viewport clamping, auto-flipping settings dock, `gameProcessedEvent` bypass for gamepads, focus-loss / disconnect state reset, and safe re-execution cleanup.
