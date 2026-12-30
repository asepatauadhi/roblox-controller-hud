# Roblox Controller HUD

Minimal, matte-black draggable controller input overlay for Roblox featuring Apple-style spring animations, ergonomic hardware differentiation between Triggers (`L2/R2`) and Bumpers (`L1/R1`), symbol-only settings, and smooth RGB lighting strictly on pressed inputs (**0% idle CPU**).

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/asepatauadhi/roblox-controller-hud/main/main.lua"))()
```

## Highlights

- **Pro Matte-Black Deck (`256x132`)**: Quiet smoked-obsidian surface with subtle translucent hairlines, seamless D-Pad cross, and vivid RGB exclusively on active inputs.
- **Distinct Trigger vs Bumper Ergonomics**:
  - **L2 / R2 (`LT / RT`)**: Tall sculpted trigger paddles (`38x22`) with tactile top grip ridge, smooth spring analog pressure fill (`0%–100%`), and physical pull-depth travel.
  - **L1 / R1 (`LB / RB`)**: Slim wide shoulder bumper bars (`54x12`) positioned directly underneath the triggers with crisp tactile micro-squish.
- **Super-Smooth Spring Physics**: Critically damped spring animations for entrance/close, button tactile press, trigger fill, sub-pixel analog stick gliding, scale switching, floating dock slide, minimize morph, and silky jitter-free dragging — dropping to **0% CPU** once settled.
- **Symbol-Only Floating Settings Dock** (tap `•••` at top center):
  - Xbox (`⊗`) / PlayStation (`△`) layout switch
  - Resize (`⤢` with 3 step dots: `0.8x` / `1.0x` / `1.25x`)
  - Lock drag (padlock — passes touches through when locked)
  - Minimize (`—` morphs into a `52x24` live-RGB dot pill)
  - Close (`×` fades out and disconnects all listeners)
