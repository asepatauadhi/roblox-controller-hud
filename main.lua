--[[
    Roblox Controller HUD (Minimal Pro + Smooth Spring Motion)
    - Ultra-clean matte-black draggable gamepad overlay (Mouse + Multi-Touch safe)
    - Distinct ergonomic hardware design: tall sculpted analog triggers (L2/R2) above slim wide bumpers (L1/R1)
    - Apple-style critically damped spring physics & sub-pixel motion (0% CPU when idle)
    - Vivid flowing RGB lighting strictly on pressed inputs
    - Symbol-only floating settings dock: Xbox/PS layout, Scale (0.8x/1.0x/1.25x), Lock, Minimize, Close
    - Compatible with loadstring(game:HttpGet(...))() and Roblox Studio LocalScript
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

-- Configuration (strict 4px spatial grid)
local CONFIG = {
    GUI_NAME = "ControllerHUD_RGB",
    DEFAULT_LAYOUT = "XBOX", -- "XBOX" or "PS"
    SCALES = { 0.8, 1.0, 1.25 },
    DEFAULT_SCALE_INDEX = 2,
    RGB_SPEED = 0.60,
    STICK_DEADZONE = 0.14,
    STICK_VISUAL_DEADZONE = 0.03,
    TRIGGER_THRESHOLD = 0.07,
    PANEL_TRANSPARENCY = 0.16,
    DOCK_TRANSPARENCY = 0.10,
    EDGE_PADDING = 8,
    BASE_WIDTH = 256,
    BASE_HEIGHT = 132,
    MINI_WIDTH = 52,
    MINI_HEIGHT = 24,
    DOCK_WIDTH = 144,
    DOCK_HEIGHT = 32,
}

-- Pure Matte Obsidian Neutral Ramp + Whisper-Quiet Translucent White Hairlines
local THEME = {
    Surface0    = Color3.fromRGB(10, 10, 12),   -- Main panel & dock
    Surface1    = Color3.fromRGB(16, 16, 19),   -- Recessed stick wells & trigger track
    Surface2    = Color3.fromRGB(23, 23, 27),   -- Idle buttons, triggers, bumpers, D-Pad
    Surface3    = Color3.fromRGB(34, 34, 39),   -- Thumbstick caps & active lock state
    RidgeIdle   = Color3.fromRGB(54, 54, 62),   -- Trigger tactile grip ridge
    Hairline    = Color3.fromRGB(255, 255, 255),-- Used at 0.89-0.93 transparency (Apple hairline)
    FgPrimary   = Color3.fromRGB(250, 250, 252),-- Active pressed foreground
    FgSecondary = Color3.fromRGB(158, 158, 168),-- Calm idle labels & symbols
    FgMuted     = Color3.fromRGB(104, 104, 114),-- Quiet settings dots & subtle stick letters
    CloseFg     = Color3.fromRGB(214, 118, 126),-- Muted rose close symbol
    DotIdle     = Color3.fromRGB(82, 82, 92),
    DotReady    = Color3.fromRGB(164, 164, 174),
}

-- Safe Font
local FONT_BOLD = Enum.Font.SourceSansBold
pcall(function()
    if Enum.Font.GothamBold then
        FONT_BOLD = Enum.Font.GothamBold
    end
end)

-- Singleton cleanup so re-running loadstring replaces cleanly with zero leaks
local ENV = (type(getgenv) == "function" and getgenv()) or _G
if type(ENV) == "table" and type(ENV._ControllerHUD_RGB_Cleanup) == "function" then
    pcall(ENV._ControllerHUD_RGB_Cleanup)
    ENV._ControllerHUD_RGB_Cleanup = nil
end

local function getGuiParent()
    if type(gethui) == "function" then
        local ok, ui = pcall(gethui)
        if ok and ui then
            return ui
        end
    end

    local okCore, coreGui = pcall(function()
        return game:GetService("CoreGui")
    end)
    if okCore and coreGui then
        local probe = Instance.new("Folder")
        local canParent = pcall(function()
            probe.Parent = coreGui
        end)
        probe:Destroy()
        if canParent then
            return coreGui
        end
    end

    local player = Players.LocalPlayer
    if not player then
        player = Players.PlayerAdded:Wait()
    end
    return player:WaitForChild("PlayerGui")
end

local guiParent = getGuiParent()
local existing = guiParent:FindFirstChild(CONFIG.GUI_NAME)
if existing then
    pcall(function()
        existing:Destroy()
    end)
end

-- Gamepad1..Gamepad8 lookup
local GAMEPAD_SLOTS = {
    [Enum.UserInputType.Gamepad1] = 1,
    [Enum.UserInputType.Gamepad2] = 2,
    [Enum.UserInputType.Gamepad3] = 3,
    [Enum.UserInputType.Gamepad4] = 4,
    [Enum.UserInputType.Gamepad5] = 5,
    [Enum.UserInputType.Gamepad6] = 6,
    [Enum.UserInputType.Gamepad7] = 7,
    [Enum.UserInputType.Gamepad8] = 8,
}

local LABELS = {
    XBOX = {
        [Enum.KeyCode.ButtonA]     = "A",
        [Enum.KeyCode.ButtonB]     = "B",
        [Enum.KeyCode.ButtonX]     = "X",
        [Enum.KeyCode.ButtonY]     = "Y",
        [Enum.KeyCode.ButtonL1]    = "LB",
        [Enum.KeyCode.ButtonR1]    = "RB",
        [Enum.KeyCode.ButtonL2]    = "LT",
        [Enum.KeyCode.ButtonR2]    = "RT",
        [Enum.KeyCode.ButtonL3]    = "L3",
        [Enum.KeyCode.ButtonR3]    = "R3",
        [Enum.KeyCode.Thumbstick1] = "L",
        [Enum.KeyCode.Thumbstick2] = "R",
    },
    PS = {
        [Enum.KeyCode.ButtonA]     = "",
        [Enum.KeyCode.ButtonB]     = "",
        [Enum.KeyCode.ButtonX]     = "",
        [Enum.KeyCode.ButtonY]     = "",
        [Enum.KeyCode.ButtonL1]    = "L1",
        [Enum.KeyCode.ButtonR1]    = "R1",
        [Enum.KeyCode.ButtonL2]    = "L2",
        [Enum.KeyCode.ButtonR2]    = "R2",
        [Enum.KeyCode.ButtonL3]    = "L3",
        [Enum.KeyCode.ButtonR3]    = "R3",
        [Enum.KeyCode.Thumbstick1] = "L",
        [Enum.KeyCode.Thumbstick2] = "R",
    },
}

-- === SMOOTH MOTION MATH (Apple iOS Spring Physics + Exponential Smoothing) ===

local function stepSpring(val, vel, target, stiffness, damping, dt)
    local force = (target - val) * stiffness
    vel = (vel + force * dt) * math.exp(-damping * dt)
    val = val + vel * dt
    if math.abs(target - val) < 0.0008 and math.abs(vel) < 0.002 then
        return target, 0, true
    end
    return val, vel, false
end

local function stepExp(cur, target, rate, dt)
    local diff = target - cur
    if math.abs(diff) < 0.0008 then
        return target, true
    end
    local factor = 1 - math.exp(-rate * dt)
    return cur + diff * factor, false
end

-- === UI HELPER CONSTRUCTORS ===

local function addCorner(parent, radiusPx, isPill)
    local c = Instance.new("UICorner")
    c.CornerRadius = isPill and UDim.new(1, 0) or UDim.new(0, radiusPx)
    c.Parent = parent
    return c
end

local function addHairline(parent, transparency, thickness, color)
    local s = Instance.new("UIStroke")
    s.Color = color or THEME.Hairline
    s.Transparency = transparency or 0.90
    s.Thickness = thickness or 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = parent
    return s
end

local function addScale(parent, initial)
    local s = Instance.new("UIScale")
    s.Scale = initial or 1
    s.Parent = parent
    return s
end

local function createText(parent, text, textSize, color, zIndex, offsetY)
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Position = UDim2.new(0, 0, 0, offsetY or 0)
    lbl.Size = UDim2.new(1, 0, 1, -(offsetY or 0))
    lbl.Text = text
    lbl.TextSize = textSize
    lbl.Font = FONT_BOLD
    lbl.TextColor3 = color or THEME.FgSecondary
    lbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    lbl.TextStrokeTransparency = 0.92
    lbl.ZIndex = zIndex or 3
    lbl.Parent = parent
    return lbl
end

local function makeBar(parent, w, h, ox, oy, rot, color, zIndex)
    local bar = Instance.new("Frame")
    bar.AnchorPoint = Vector2.new(0.5, 0.5)
    bar.Position = UDim2.new(0.5, ox or 0, 0.5, oy or 0)
    bar.Size = UDim2.new(0, w, 0, h)
    bar.Rotation = rot or 0
    bar.BackgroundColor3 = color or THEME.FgSecondary
    bar.BorderSizePixel = 0
    bar.ZIndex = zIndex or 4
    addCorner(bar, 0, true)
    bar.Parent = parent
    return bar
end

local function tintVectorIcon(icon, color)
    if not icon then
        return
    end
    for i = 1, #icon.bars do
        icon.bars[i].BackgroundColor3 = color
    end
    for i = 1, #icon.strokes do
        icon.strokes[i].Color = color
    end
end

local function buildChevronIcon(parent, dir)
    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.Size = UDim2.new(1, 0, 1, 0)
    holder.ZIndex = 4
    holder.Parent = parent

    local bars = {}
    if dir == "UP" then
        bars[1] = makeBar(holder, 5.5, 1.6, -2, 0, -45)
        bars[2] = makeBar(holder, 5.5, 1.6, 2, 0, 45)
    elseif dir == "DOWN" then
        bars[1] = makeBar(holder, 5.5, 1.6, -2, 0, 45)
        bars[2] = makeBar(holder, 5.5, 1.6, 2, 0, -45)
    elseif dir == "LEFT" then
        bars[1] = makeBar(holder, 5.5, 1.6, 0, -2, -45)
        bars[2] = makeBar(holder, 5.5, 1.6, 0, 2, 45)
    elseif dir == "RIGHT" then
        bars[1] = makeBar(holder, 5.5, 1.6, 0, -2, 45)
        bars[2] = makeBar(holder, 5.5, 1.6, 0, 2, -45)
    end
    return { container = holder, bars = bars, strokes = {} }
end

local function buildPSIcon(parent, shape)
    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.Size = UDim2.new(1, 0, 1, 0)
    holder.Visible = false
    holder.ZIndex = 4
    holder.Parent = parent

    local bars = {}
    local strokes = {}

    if shape == "CROSS" then
        bars[1] = makeBar(holder, 9.5, 1.7, 0, 0, 45)
        bars[2] = makeBar(holder, 9.5, 1.7, 0, 0, -45)
    elseif shape == "CIRCLE" then
        local ring = Instance.new("Frame")
        ring.AnchorPoint = Vector2.new(0.5, 0.5)
        ring.Position = UDim2.new(0.5, 0, 0.5, 0)
        ring.Size = UDim2.new(0, 9, 0, 9)
        ring.BackgroundTransparency = 1
        ring.ZIndex = 4
        addCorner(ring, 0, true)
        strokes[1] = addHairline(ring, 0, 1.6, THEME.FgSecondary)
        ring.Parent = holder
    elseif shape == "SQUARE" then
        local box = Instance.new("Frame")
        box.AnchorPoint = Vector2.new(0.5, 0.5)
        box.Position = UDim2.new(0.5, 0, 0.5, 0)
        box.Size = UDim2.new(0, 8, 0, 8)
        box.BackgroundTransparency = 1
        box.ZIndex = 4
        addCorner(box, 1, false)
        strokes[1] = addHairline(box, 0, 1.6, THEME.FgSecondary)
        box.Parent = holder
    elseif shape == "TRIANGLE" then
        bars[1] = makeBar(holder, 9, 1.6, 0, 3, 0)
        bars[2] = makeBar(holder, 8.5, 1.6, -2, -1, -60)
        bars[3] = makeBar(holder, 8.5, 1.6, 2, -1, 60)
    end
    return { container = holder, bars = bars, strokes = strokes }
end

-- === CORE STATE & SPRING CHANNELS ===

local connections = {}
local destroyed = false
local closing = false
local currentLayout = CONFIG.DEFAULT_LAYOUT
local currentScaleIndex = CONFIG.DEFAULT_SCALE_INDEX
local isLocked = false
local isMinimized = false
local isDockOpen = false
local activeGamepad = nil
local connectedPads = {}

local elapsed = 0
local isAnimating = true -- starts true for silky entrance spring
local miniDotAlpha = 0

-- Panel motion springs
local introT, introVel = 0, 0
local userScaleCur, userScaleVel = CONFIG.SCALES[currentScaleIndex], 0
local morphT, morphVel = 0, 0 -- 0 = full deck, 1 = minimized pill
local dockT, dockVel = 0, 0   -- 0 = hidden, 1 = open

-- Smooth position tracking (eliminates touch/mouse jitter)
local targetPosX, targetPosY = 20, 12
local curPosX, curPosY = 20, 12

local buttonWidgets = {}
local triggerWidgets = {}
local stickWidgets = {}
local faceWidgets = {}

-- === ROOT SCREENGUI & MAIN SMOKED-OBSIDIAN DECK (256x132) ===

local screenGui = Instance.new("ScreenGui")
screenGui.Name = CONFIG.GUI_NAME
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 999999
screenGui.IgnoreGuiInset = false

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.new(0, CONFIG.BASE_WIDTH, 0, CONFIG.BASE_HEIGHT)
mainFrame.Position = UDim2.new(0, 20, 0, 26)
mainFrame.BackgroundColor3 = THEME.Surface0
mainFrame.BackgroundTransparency = 1 -- fades in smoothly
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
mainFrame.Parent = screenGui

local mainScale = addScale(mainFrame, 0.92 * CONFIG.SCALES[currentScaleIndex])
local mainCorner = addCorner(mainFrame, 18, false)
local mainStroke = addHairline(mainFrame, 1, 1, THEME.Hairline)

local padBody = Instance.new("Frame")
padBody.Name = "PadBody"
padBody.Size = UDim2.new(1, 0, 1, 0)
padBody.BackgroundTransparency = 1
padBody.Parent = mainFrame

-- Quiet 3-dot Settings Trigger tucked cleanly in the top-center space (118, 13)
local settingsBtn = Instance.new("TextButton")
settingsBtn.Name = "SettingsBtn"
settingsBtn.AnchorPoint = Vector2.new(0.5, 0.5)
settingsBtn.Position = UDim2.new(0, 128, 0, 23)
settingsBtn.Size = UDim2.new(0, 22, 0, 20)
settingsBtn.AutoButtonColor = false
settingsBtn.BackgroundColor3 = THEME.Hairline
settingsBtn.BackgroundTransparency = 1
settingsBtn.BorderSizePixel = 0
settingsBtn.Text = ""
settingsBtn.ZIndex = 6
addCorner(settingsBtn, 7, false)
settingsBtn.Parent = padBody

local settingsDots = {}
for i = 1, 3 do
    local d = Instance.new("Frame")
    d.AnchorPoint = Vector2.new(0.5, 0.5)
    d.Position = UDim2.new(0.5, (i - 2) * 5, 0.5, 0)
    d.Size = UDim2.new(0, 2.8, 0, 2.8)
    d.BackgroundColor3 = THEME.FgMuted
    d.BorderSizePixel = 0
    d.ZIndex = 7
    addCorner(d, 0, true)
    d.Parent = settingsBtn
    settingsDots[i] = d
end

-- Minimized Compact Pill View (52x24)
local miniBar = Instance.new("Frame")
miniBar.Name = "MiniBar"
miniBar.Size = UDim2.new(1, 0, 1, 0)
miniBar.BackgroundTransparency = 1
miniBar.Visible = false
miniBar.Parent = mainFrame

local miniDot = Instance.new("Frame")
miniDot.Name = "MiniDot"
miniDot.AnchorPoint = Vector2.new(0, 0.5)
miniDot.Position = UDim2.new(0, 10, 0.5, 0)
miniDot.Size = UDim2.new(0, 8, 0, 8)
miniDot.BackgroundColor3 = THEME.DotIdle
miniDot.BorderSizePixel = 0
miniDot.ZIndex = 4
addCorner(miniDot, 0, true)
miniDot.Parent = miniBar

local expandBtn = Instance.new("TextButton")
expandBtn.Name = "ExpandBtn"
expandBtn.AnchorPoint = Vector2.new(1, 0.5)
expandBtn.Position = UDim2.new(1, -4, 0.5, 0)
expandBtn.Size = UDim2.new(0, 20, 0, 20)
expandBtn.AutoButtonColor = false
expandBtn.BackgroundTransparency = 1
expandBtn.Text = ""
expandBtn.ZIndex = 6
expandBtn.Parent = miniBar

makeBar(expandBtn, 8, 1.5, 0, 0, 0, THEME.FgSecondary, 7)
makeBar(expandBtn, 8, 1.5, 0, 0, 90, THEME.FgSecondary, 7)

-- === SYMBOL-ONLY FLOATING SETTINGS DOCK (144x32, 5 pure vector symbols) ===

local settingsDock = Instance.new("Frame")
settingsDock.Name = "SettingsDock"
settingsDock.Size = UDim2.new(0, CONFIG.DOCK_WIDTH, 0, CONFIG.DOCK_HEIGHT)
settingsDock.Position = UDim2.new(0, 20, 0, 12)
settingsDock.BackgroundColor3 = THEME.Surface0
settingsDock.BackgroundTransparency = 1
settingsDock.BorderSizePixel = 0
settingsDock.Visible = false
settingsDock.Active = true
settingsDock.ZIndex = 20
settingsDock.Parent = screenGui

local dockScale = addScale(settingsDock, CONFIG.SCALES[currentScaleIndex])
addCorner(settingsDock, 11, false)
local dockStroke = addHairline(settingsDock, 1, 1, THEME.Hairline)

local function makeDockBtn(name, index)
    local btn = Instance.new("TextButton")
    btn.Name = name
    btn.Position = UDim2.new(0, 4 + (index - 1) * 28, 0, 4)
    btn.Size = UDim2.new(0, 24, 0, 24)
    btn.AutoButtonColor = false
    btn.BackgroundColor3 = THEME.Hairline
    btn.BackgroundTransparency = 1
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.ZIndex = 21
    addCorner(btn, 7, false)
    btn.Parent = settingsDock
    return btn
end

-- 1. Layout Symbol (Xbox sphere-X <-> PlayStation triangle)
local layoutBtn = makeDockBtn("LayoutBtn", 1)

local xboxGlyph = Instance.new("Frame")
xboxGlyph.BackgroundTransparency = 1
xboxGlyph.Size = UDim2.new(1, 0, 1, 0)
xboxGlyph.ZIndex = 22
xboxGlyph.Parent = layoutBtn
do
    local ring = Instance.new("Frame")
    ring.AnchorPoint = Vector2.new(0.5, 0.5)
    ring.Position = UDim2.new(0.5, 0, 0.5, 0)
    ring.Size = UDim2.new(0, 12, 0, 12)
    ring.BackgroundTransparency = 1
    ring.ZIndex = 22
    addCorner(ring, 0, true)
    addHairline(ring, 0, 1.4, THEME.FgSecondary)
    ring.Parent = xboxGlyph
    makeBar(xboxGlyph, 8, 1.4, 0, 0, 45, THEME.FgSecondary, 23)
    makeBar(xboxGlyph, 8, 1.4, 0, 0, -45, THEME.FgSecondary, 23)
end

local psGlyph = Instance.new("Frame")
psGlyph.BackgroundTransparency = 1
psGlyph.Size = UDim2.new(1, 0, 1, 0)
psGlyph.Visible = false
psGlyph.ZIndex = 22
psGlyph.Parent = layoutBtn
makeBar(psGlyph, 10, 1.5, 0, 4, 0, THEME.FgSecondary, 23)
makeBar(psGlyph, 9.5, 1.5, -2, 0, -60, THEME.FgSecondary, 23)
makeBar(psGlyph, 9.5, 1.5, 2, 0, 60, THEME.FgSecondary, 23)

-- 2. Scale Symbol (diagonal resize + 3 step dots)
local scaleBtn = makeDockBtn("ScaleBtn", 2)
do
    makeBar(scaleBtn, 10, 1.4, 0, -2, -45, THEME.FgSecondary, 22)
    makeBar(scaleBtn, 5, 1.4, 2, -5, 0, THEME.FgSecondary, 22)
    makeBar(scaleBtn, 1.4, 5, 4, -3, 0, THEME.FgSecondary, 22)
    makeBar(scaleBtn, 5, 1.4, -2, 1, 0, THEME.FgSecondary, 22)
    makeBar(scaleBtn, 1.4, 5, -4, -1, 0, THEME.FgSecondary, 22)
end

local scaleStepDots = {}
for i = 1, 3 do
    local dot = Instance.new("Frame")
    dot.AnchorPoint = Vector2.new(0.5, 0.5)
    dot.Position = UDim2.new(0.5, (i - 2) * 4, 1, -3)
    dot.Size = UDim2.new(0, 2, 0, 2)
    dot.BackgroundColor3 = THEME.FgMuted
    dot.BorderSizePixel = 0
    dot.ZIndex = 23
    addCorner(dot, 0, true)
    dot.Parent = scaleBtn
    scaleStepDots[i] = dot
end

-- 3. Lock Drag Symbol (vector padlock)
local lockBtn = makeDockBtn("LockBtn", 3)
local lockShackle = Instance.new("Frame")
lockShackle.AnchorPoint = Vector2.new(0.5, 0.5)
lockShackle.Position = UDim2.new(0.5, 2, 0.5, -4)
lockShackle.Size = UDim2.new(0, 6, 0, 6)
lockShackle.BackgroundTransparency = 1
lockShackle.ZIndex = 22
addCorner(lockShackle, 0, true)
local lockShackleStroke = addHairline(lockShackle, 0, 1.5, THEME.FgSecondary)
lockShackle.Parent = lockBtn

local lockBody = Instance.new("Frame")
lockBody.AnchorPoint = Vector2.new(0.5, 0.5)
lockBody.Position = UDim2.new(0.5, 0, 0.5, 2)
lockBody.Size = UDim2.new(0, 10, 0, 7)
lockBody.BackgroundColor3 = THEME.FgSecondary
lockBody.BorderSizePixel = 0
lockBody.ZIndex = 23
addCorner(lockBody, 2, false)
lockBody.Parent = lockBtn

-- 4. Minimize Symbol (horizontal bar)
local minBtn = makeDockBtn("MinBtn", 4)
makeBar(minBtn, 10, 1.6, 0, 0, 0, THEME.FgSecondary, 22)

-- 5. Close Symbol (vector X)
local closeBtn = makeDockBtn("CloseBtn", 5)
makeBar(closeBtn, 10, 1.6, 0, 0, 45, THEME.CloseFg, 22)
makeBar(closeBtn, 10, 1.6, 0, 0, -45, THEME.CloseFg, 22)

-- === GAMEPAD ELEMENT FACTORIES ===

-- Digital Button / Bumper / D-Pad / Face Button (center-anchored for symmetrical spring squish)
local function createPadButton(keyCode, x, y, w, h, radius, isPill, opts)
    opts = opts or {}
    local frame = Instance.new("Frame")
    frame.Name = keyCode.Name
    frame.AnchorPoint = Vector2.new(0.5, 0.5)
    frame.Position = UDim2.new(0, x + w * 0.5, 0, y + h * 0.5)
    frame.Size = UDim2.new(0, w, 0, h)
    frame.BackgroundColor3 = THEME.Surface2
    frame.BorderSizePixel = 0
    frame.ZIndex = opts.zIndex or 2
    addCorner(frame, radius or 6, isPill)

    local idleStrokeTrans = opts.noIdleBorder and 1 or 0.92
    local stroke = addHairline(frame, idleStrokeTrans, 1, THEME.Hairline)
    local btnScale = addScale(frame, 1)
    frame.Parent = padBody

    local label = nil
    if not opts.noText then
        local txt = LABELS[currentLayout][keyCode] or ""
        label = createText(frame, txt, opts.textSize or 10, THEME.FgSecondary, 3)
    end

    local icon = opts.chevronDir and buildChevronIcon(frame, opts.chevronDir) or nil
    local psIcon = opts.psShape and buildPSIcon(frame, opts.psShape) or nil
    local phase = ((x + w * 0.5) / CONFIG.BASE_WIDTH) * 0.65

    local widget = {
        keyCode = keyCode,
        frame = frame,
        stroke = stroke,
        scaleObj = btnScale,
        idleStrokeTrans = idleStrokeTrans,
        pressScaleTarget = opts.pressScale or 0.88,
        label = label,
        icon = icon,
        psIcon = psIcon,
        phase = phase,
        pressed = false,
        alpha = 0,
        scaleVal = 1,
        scaleVel = 0,
    }

    buttonWidgets[keyCode] = widget
    if psIcon then
        table.insert(faceWidgets, widget)
    end
    return widget
end

-- Sculpted Analog Trigger (L2 / R2): tall vertical paddle + tactile top grip ridge + liquid pressure fill + physical travel
local function createTriggerButton(keyCode, x, y, w, h)
    local centerX = x + w * 0.5
    local centerY = y + h * 0.5

    local frame = Instance.new("Frame")
    frame.Name = keyCode.Name
    frame.AnchorPoint = Vector2.new(0.5, 0.5)
    frame.Position = UDim2.new(0, centerX, 0, centerY)
    frame.Size = UDim2.new(0, w, 0, h)
    frame.BackgroundColor3 = THEME.Surface1
    frame.BorderSizePixel = 0
    frame.ClipsDescendants = true
    frame.ZIndex = 2
    addCorner(frame, 8, false)
    local stroke = addHairline(frame, 0.90, 1, THEME.Hairline)
    local trigScale = addScale(frame, 1)
    frame.Parent = padBody

    -- Subtle vertical analog fill gauge (rises from bottom)
    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.AnchorPoint = Vector2.new(0, 1)
    fill.Position = UDim2.new(0, 0, 1, 0)
    fill.Size = UDim2.new(1, 0, 0, 0)
    fill.BackgroundColor3 = THEME.Surface2
    fill.BackgroundTransparency = 0.05
    fill.BorderSizePixel = 0
    fill.ZIndex = 2
    fill.Parent = frame

    -- Distinct trigger grip ridge bar along top edge (distinguishes trigger paddle from bumper bar)
    local ridge = Instance.new("Frame")
    ridge.Name = "GripRidge"
    ridge.AnchorPoint = Vector2.new(0.5, 0)
    ridge.Position = UDim2.new(0.5, 0, 0, 4)
    ridge.Size = UDim2.new(0, 14, 0, 2)
    ridge.BackgroundColor3 = THEME.RidgeIdle
    ridge.BorderSizePixel = 0
    ridge.ZIndex = 4
    addCorner(ridge, 0, true)
    ridge.Parent = frame

    local label = createText(frame, LABELS[currentLayout][keyCode] or "", 9, THEME.FgSecondary, 4, 4)
    local phase = (centerX / CONFIG.BASE_WIDTH) * 0.65

    local widget = {
        keyCode = keyCode,
        frame = frame,
        fill = fill,
        ridge = ridge,
        stroke = stroke,
        scaleObj = trigScale,
        label = label,
        baseX = centerX,
        baseY = centerY,
        phase = phase,
        digitalDown = false,
        isAnalogHardware = false,
        analogValue = 0,
        smoothFill = 0,
        fillVel = 0,
        alpha = 0,
    }

    triggerWidgets[keyCode] = widget
    return widget
end

-- Analog Thumbstick (sub-pixel smooth glide + spring L3/R3 click)
local function createThumbstick(stickKey, clickKey, x, y, size)
    local well = Instance.new("Frame")
    well.Name = stickKey.Name
    well.Position = UDim2.new(0, x, 0, y)
    well.Size = UDim2.new(0, size, 0, size)
    well.BackgroundColor3 = THEME.Surface1
    well.BorderSizePixel = 0
    well.ZIndex = 2
    addCorner(well, 0, true)
    local wellStroke = addHairline(well, 0.91, 1, THEME.Hairline)
    well.Parent = padBody

    local knob = Instance.new("Frame")
    knob.Name = "Knob"
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new(0.5, 0, 0.5, 0)
    knob.Size = UDim2.new(0, 20, 0, 20)
    knob.BackgroundColor3 = THEME.Surface3
    knob.BorderSizePixel = 0
    knob.ZIndex = 4
    addCorner(knob, 0, true)
    local knobStroke = addHairline(knob, 0.87, 1, THEME.Hairline)
    local knobScale = addScale(knob, 1)
    knob.Parent = well

    local baseText = LABELS[currentLayout][stickKey]
    local clickText = LABELS[currentLayout][clickKey]
    local label = createText(knob, baseText, 8, THEME.FgMuted, 5)

    local phase = ((x + size * 0.5) / CONFIG.BASE_WIDTH) * 0.65

    local widget = {
        stickKey = stickKey,
        clickKey = clickKey,
        well = well,
        wellStroke = wellStroke,
        knob = knob,
        knobStroke = knobStroke,
        knobScale = knobScale,
        label = label,
        baseText = baseText,
        clickText = clickText,
        maxRatio = 10 / size, -- sub-pixel Scale travel (zero integer staircase)
        phase = phase,
        rawX = 0,
        rawY = 0,
        curX = 0,
        curY = 0,
        active = false,
        clicked = false,
        alpha = 0,
        clickScaleVal = 1,
        clickScaleVel = 0,
    }

    stickWidgets[stickKey] = widget
    return widget
end

-- === BUILD ERGONOMIC MINIMAL PRO CONTROLLER DECK (256x132, 12px uniform margins) ===

-- 1. Top Row: Tall Sculpted Analog Triggers (38x22) with grip ridge & analog fill
createTriggerButton(Enum.KeyCode.ButtonL2, 20, 12, 38, 22)
createTriggerButton(Enum.KeyCode.ButtonR2, 198, 12, 38, 22)

-- 2. Second Row: Slim Wide Shoulder Bumpers (54x12) centered cleanly beneath triggers
createPadButton(Enum.KeyCode.ButtonL1, 12, 38, 54, 12, 6, false, { textSize = 8, pressScale = 0.93 })
createPadButton(Enum.KeyCode.ButtonR1, 190, 38, 54, 12, 6, false, { textSize = 8, pressScale = 0.93 })

-- 3. Center Micro-Pills: Select & Start (16x6, optically balanced between ••• and sticks)
createPadButton(Enum.KeyCode.ButtonSelect, 108, 52, 16, 6, 0, true, { noText = true, pressScale = 0.88 })
createPadButton(Enum.KeyCode.ButtonStart, 132, 52, 16, 6, 0, true, { noText = true, pressScale = 0.88 })

-- 4. Left Zone: Unified Sculpted D-Pad Cross (X: 12..72, Y: 60..120, seamless zero inner clutter)
local dpadHub = Instance.new("Frame")
dpadHub.Name = "DPadHub"
dpadHub.Position = UDim2.new(0, 32, 0, 80)
dpadHub.Size = UDim2.new(0, 20, 0, 20)
dpadHub.BackgroundColor3 = THEME.Surface2
dpadHub.BorderSizePixel = 0
dpadHub.ZIndex = 1
dpadHub.Parent = padBody

createPadButton(Enum.KeyCode.DPadUp,    32, 60,  20, 20, 5, false, { noText = true, noIdleBorder = true, chevronDir = "UP",    zIndex = 2 })
createPadButton(Enum.KeyCode.DPadDown,  32, 100, 20, 20, 5, false, { noText = true, noIdleBorder = true, chevronDir = "DOWN",  zIndex = 2 })
createPadButton(Enum.KeyCode.DPadLeft,  12, 80,  20, 20, 5, false, { noText = true, noIdleBorder = true, chevronDir = "LEFT",  zIndex = 2 })
createPadButton(Enum.KeyCode.DPadRight, 52, 80,  20, 20, 5, false, { noText = true, noIdleBorder = true, chevronDir = "RIGHT", zIndex = 2 })

-- 5. Center Zone: Symmetrical Analog Sticks (44x44 wells, bottom aligned at Y=120)
createThumbstick(Enum.KeyCode.Thumbstick1, Enum.KeyCode.ButtonL3, 80, 76, 44)
createThumbstick(Enum.KeyCode.Thumbstick2, Enum.KeyCode.ButtonR3, 132, 76, 44)

-- 6. Right Zone: Face Buttons Diamond (X: 184..244, Y: 60..120, exact mirror of D-Pad)
createPadButton(Enum.KeyCode.ButtonY, 204, 60,  20, 20, 0, true, { textSize = 10, psShape = "TRIANGLE" })
createPadButton(Enum.KeyCode.ButtonA, 204, 100, 20, 20, 0, true, { textSize = 10, psShape = "CROSS" })
createPadButton(Enum.KeyCode.ButtonX, 184, 80,  20, 20, 0, true, { textSize = 10, psShape = "SQUARE" })
createPadButton(Enum.KeyCode.ButtonB, 224, 80,  20, 20, 0, true, { textSize = 10, psShape = "CIRCLE" })

-- === VIEWPORT CLAMPING, DOCK SYNC & UI STATE ===

local function getUsableViewport()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local ok, topInset, bottomInset = pcall(function()
        return GuiService:GetGuiInset()
    end)
    if not ok or not topInset then
        topInset = Vector2.new(0, 36)
        bottomInset = Vector2.new(0, 0)
    end
    return math.max(100, vp.X - topInset.X - bottomInset.X),
        math.max(100, vp.Y - topInset.Y - bottomInset.Y)
end

local function getTargetRenderedSize()
    local scale = CONFIG.SCALES[currentScaleIndex]
    local w = isMinimized and CONFIG.MINI_WIDTH or CONFIG.BASE_WIDTH
    local h = isMinimized and CONFIG.MINI_HEIGHT or CONFIG.BASE_HEIGHT
    return w * scale, h * scale
end

local function clampTargetPosition(x, y)
    local usableW, usableH = getUsableViewport()
    local w, h = getTargetRenderedSize()
    local pad = CONFIG.EDGE_PADDING
    return math.clamp(x, pad, math.max(pad, usableW - w - pad)),
        math.clamp(y, pad, math.max(pad, usableH - h - pad))
end

local function syncDockTransform()
    if dockT <= 0.01 then
        settingsDock.Visible = false
        return
    end
    settingsDock.Visible = true

    local usableW, usableH = getUsableViewport()
    local scale = userScaleCur
    local curW = (CONFIG.BASE_WIDTH + (CONFIG.MINI_WIDTH - CONFIG.BASE_WIDTH) * morphT) * scale
    local curH = (CONFIG.BASE_HEIGHT + (CONFIG.MINI_HEIGHT - CONFIG.BASE_HEIGHT) * morphT) * scale
    local dockW = CONFIG.DOCK_WIDTH * scale
    local dockH = CONFIG.DOCK_HEIGHT * scale
    local gap = 6 * scale
    local pad = CONFIG.EDGE_PADDING

    local dx = curPosX + (curW - dockW) * 0.5
    dx = math.clamp(dx, pad, math.max(pad, usableW - dockW - pad))

    local flipBelow = (curPosY - dockH - gap) < pad
    local slideOffset = (1 - dockT) * 7 * scale
    local dy
    if flipBelow then
        dy = curPosY + curH + gap - slideOffset
    else
        dy = curPosY - dockH - gap + slideOffset
    end
    dy = math.clamp(dy, pad, math.max(pad, usableH - dockH - pad))

    local dAlpha = math.clamp(dockT, 0, 1)
    settingsDock.Position = UDim2.new(0, dx, 0, dy)
    dockScale.Scale = scale * (0.88 + 0.12 * dockT)
    settingsDock.BackgroundTransparency = 1 - (1 - CONFIG.DOCK_TRANSPARENCY) * dAlpha
    dockStroke.Transparency = 1 - (1 - 0.89) * dAlpha
end

local function setTargetPosition(x, y, instant)
    targetPosX, targetPosY = clampTargetPosition(x, y)
    if instant then
        curPosX, curPosY = targetPosX, targetPosY
        mainFrame.Position = UDim2.new(0, curPosX, 0, curPosY)
        syncDockTransform()
    else
        isAnimating = true
    end
end

local function placeDefaultPosition()
    local usableW = getUsableViewport()
    local w = getTargetRenderedSize()
    setTargetPosition((usableW - w) * 0.5, 14, true)
end

local function hasAnyConnectedGamepad()
    for _ in pairs(connectedPads) do
        return true
    end
    return false
end

local function updateMiniDotIdle()
    if miniDotAlpha <= 0.01 then
        miniDot.BackgroundColor3 = hasAnyConnectedGamepad() and THEME.DotReady or THEME.DotIdle
    end
end

local function setDockOpen(open)
    isDockOpen = open and (not isMinimized)
    settingsBtn.BackgroundTransparency = isDockOpen and 0.90 or 1
    local dotColor = isDockOpen and THEME.FgPrimary or THEME.FgMuted
    for i = 1, #settingsDots do
        settingsDots[i].BackgroundColor3 = dotColor
    end
    isAnimating = true
end

local function updateScaleDots()
    for i = 1, #scaleStepDots do
        scaleStepDots[i].BackgroundColor3 = (i <= currentScaleIndex) and THEME.FgPrimary or THEME.RidgeIdle
    end
end

local function applyLayoutLabels()
    local names = LABELS[currentLayout]
    local isPS = (currentLayout == "PS")

    xboxGlyph.Visible = not isPS
    psGlyph.Visible = isPS

    for keyCode, w in pairs(buttonWidgets) do
        if w.label and names[keyCode] ~= nil then
            w.label.Text = names[keyCode]
        end
    end
    for keyCode, w in pairs(triggerWidgets) do
        if names[keyCode] ~= nil then
            w.label.Text = names[keyCode]
        end
    end
    for i = 1, #faceWidgets do
        local fw = faceWidgets[i]
        if fw.label then
            fw.label.Visible = not isPS
        end
        if fw.psIcon then
            fw.psIcon.container.Visible = isPS
        end
    end
end

local function resetAllInputs()
    for _, bw in pairs(buttonWidgets) do
        bw.pressed = false
    end
    for _, tw in pairs(triggerWidgets) do
        tw.digitalDown = false
        tw.analogValue = 0
    end
    for _, sw in pairs(stickWidgets) do
        sw.rawX = 0
        sw.rawY = 0
        sw.active = false
        sw.clicked = false
        sw.label.Text = sw.baseText
    end
    isAnimating = true
end

-- === GAMEPAD INPUT HANDLERS ===

local function ensureActiveGamepad(userInputType)
    if not GAMEPAD_SLOTS[userInputType] then
        return false
    end
    connectedPads[userInputType] = true
    if activeGamepad ~= userInputType then
        if activeGamepad ~= nil then
            resetAllInputs()
        end
        activeGamepad = userInputType
        updateMiniDotIdle()
    end
    return true
end

local function handleGamepadInput(input, isEnd)
    if not ensureActiveGamepad(input.UserInputType) then
        return
    end

    local keyCode = input.KeyCode

    -- 1. Analog Triggers (L2 / R2)
    local tw = triggerWidgets[keyCode]
    if tw then
        if isEnd then
            tw.digitalDown = false
            tw.analogValue = 0
        else
            local z = math.clamp(input.Position.Z, 0, 1)
            if z > 0.01 and z < 0.99 then
                tw.isAnalogHardware = true
            end
            if input.UserInputState == Enum.UserInputState.Begin then
                tw.digitalDown = true
            elseif tw.isAnalogHardware and z <= 0.02 then
                tw.digitalDown = false
            end
            tw.analogValue = z
        end
        if tw.digitalDown or tw.analogValue > CONFIG.TRIGGER_THRESHOLD then
            tw.alpha = 1
        end
        isAnimating = true
        return
    end

    -- 2. Analog Thumbsticks
    local sw = stickWidgets[keyCode]
    if sw then
        if isEnd then
            sw.rawX = 0
            sw.rawY = 0
            sw.active = false
        else
            sw.rawX = math.clamp(input.Position.X, -1, 1)
            sw.rawY = math.clamp(input.Position.Y, -1, 1)
            local mag = math.sqrt(sw.rawX * sw.rawX + sw.rawY * sw.rawY)
            sw.active = (mag > CONFIG.STICK_DEADZONE)
        end
        if sw.active then
            sw.alpha = 1
        end
        isAnimating = true
        return
    end

    -- 3. Stick Clicks (L3 / R3)
    if keyCode == Enum.KeyCode.ButtonL3 or keyCode == Enum.KeyCode.ButtonR3 then
        local targetStick = (keyCode == Enum.KeyCode.ButtonL3)
            and stickWidgets[Enum.KeyCode.Thumbstick1]
            or stickWidgets[Enum.KeyCode.Thumbstick2]
        if targetStick then
            local nowClicked = not isEnd
            if targetStick.clicked ~= nowClicked then
                targetStick.clicked = nowClicked
                targetStick.label.Text = nowClicked and targetStick.clickText or targetStick.baseText
                if nowClicked then
                    targetStick.alpha = 1
                end
                isAnimating = true
            end
        end
        return
    end

    -- 4. Digital Buttons (Bumpers, Face, D-Pad, Select/Start)
    local bw = buttonWidgets[keyCode]
    if bw then
        local nowPressed = not isEnd
        if bw.pressed ~= nowPressed then
            bw.pressed = nowPressed
            if nowPressed then
                bw.alpha = 1
            end
            isAnimating = true
        end
    end
end

-- === DRAGGABLE LOGIC (Mouse + Multi-Touch Safe + Smooth Tracking) ===

local dragging = false
local dragInputObj = nil
local dragStartPos = Vector2.new(0, 0)
local frameStartPos = Vector2.new(0, 0)

local function endDrag()
    dragging = false
    dragInputObj = nil
end

local function connect(signal, fn)
    local conn = signal:Connect(fn)
    table.insert(connections, conn)
    return conn
end

local function isOverWidget(widget, pos)
    if not widget.Visible then
        return false
    end
    local ap = widget.AbsolutePosition
    local as = widget.AbsoluteSize
    return pos.X >= ap.X and pos.X <= (ap.X + as.X) and pos.Y >= ap.Y and pos.Y <= (ap.Y + as.Y)
end

connect(settingsBtn.InputBegan, function()
    endDrag()
end)

connect(expandBtn.InputBegan, function()
    endDrag()
end)

-- Subtle desktop hover feedback on symbol buttons
local function bindSubtleHover(btn, isActiveFn)
    connect(btn.MouseEnter, function()
        if not (isActiveFn and isActiveFn()) then
            btn.BackgroundTransparency = 0.93
        end
    end)
    connect(btn.MouseLeave, function()
        if not (isActiveFn and isActiveFn()) then
            btn.BackgroundTransparency = 1
        end
    end)
end

bindSubtleHover(settingsBtn, function() return isDockOpen end)
bindSubtleHover(layoutBtn)
bindSubtleHover(scaleBtn)
bindSubtleHover(lockBtn, function() return isLocked end)
bindSubtleHover(minBtn)
bindSubtleHover(closeBtn)

connect(mainFrame.InputBegan, function(input)
    if isLocked or closing then
        return
    end
    local ut = input.UserInputType
    if ut == Enum.UserInputType.MouseButton1 or ut == Enum.UserInputType.Touch then
        if (not isMinimized and isOverWidget(settingsBtn, input.Position))
            or (isMinimized and isOverWidget(expandBtn, input.Position)) then
            return
        end
        dragging = true
        dragInputObj = input
        dragStartPos = Vector2.new(input.Position.X, input.Position.Y)
        frameStartPos = Vector2.new(targetPosX, targetPosY)
    end
end)

connect(UserInputService.InputBegan, function(input, _gameProcessed)
    if GAMEPAD_SLOTS[input.UserInputType] then
        handleGamepadInput(input, false)
    end
end)

connect(UserInputService.InputChanged, function(input, _gameProcessed)
    if GAMEPAD_SLOTS[input.UserInputType] then
        handleGamepadInput(input, false)
        return
    end

    if dragging and dragInputObj then
        local isMouseMove = (input.UserInputType == Enum.UserInputType.MouseMovement)
            and (dragInputObj.UserInputType == Enum.UserInputType.MouseButton1)
        local isSameTouch = (input.UserInputType == Enum.UserInputType.Touch)
            and (input == dragInputObj)

        if isMouseMove or isSameTouch then
            local dx = input.Position.X - dragStartPos.X
            local dy = input.Position.Y - dragStartPos.Y
            setTargetPosition(frameStartPos.X + dx, frameStartPos.Y + dy, false)
        end
    end
end)

connect(UserInputService.InputEnded, function(input, _gameProcessed)
    if GAMEPAD_SLOTS[input.UserInputType] then
        handleGamepadInput(input, true)
        return
    end

    if dragging and dragInputObj then
        local endedMouse = (input.UserInputType == Enum.UserInputType.MouseButton1)
            and (dragInputObj.UserInputType == Enum.UserInputType.MouseButton1)
        local endedTouch = (input == dragInputObj)
        if endedMouse or endedTouch then
            endDrag()
        end
    end
end)

connect(UserInputService.GamepadConnected, function(gamepad)
    if GAMEPAD_SLOTS[gamepad] then
        connectedPads[gamepad] = true
        if not activeGamepad then
            activeGamepad = gamepad
        end
        updateMiniDotIdle()
    end
end)

connect(UserInputService.GamepadDisconnected, function(gamepad)
    if GAMEPAD_SLOTS[gamepad] then
        connectedPads[gamepad] = nil
        if activeGamepad == gamepad then
            resetAllInputs()
            activeGamepad = nil
            for pad in pairs(connectedPads) do
                activeGamepad = pad
                break
            end
        end
        updateMiniDotIdle()
    end
end)

connect(UserInputService.WindowFocusReleased, function()
    endDrag()
    resetAllInputs()
end)

local cameraConn = nil
local function bindCameraViewport()
    if cameraConn then
        cameraConn:Disconnect()
        cameraConn = nil
    end
    local cam = workspace.CurrentCamera
    if cam then
        cameraConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            setTargetPosition(targetPosX, targetPosY, false)
        end)
    end
end

bindCameraViewport()
connect(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
    bindCameraViewport()
    setTargetPosition(targetPosX, targetPosY, false)
end)

-- === SYMBOL CONTROLS & CLEAN DESTROY ===

local function destroyAll()
    if destroyed then
        return
    end
    destroyed = true
    endDrag()
    if cameraConn then
        cameraConn:Disconnect()
        cameraConn = nil
    end
    for i = 1, #connections do
        pcall(function()
            connections[i]:Disconnect()
        end)
    end
    connections = {}
    if type(ENV) == "table" and ENV._ControllerHUD_RGB_Cleanup == destroyAll then
        ENV._ControllerHUD_RGB_Cleanup = nil
    end
    if screenGui and screenGui.Parent then
        pcall(function()
            screenGui:Destroy()
        end)
    end
end

if type(ENV) == "table" then
    ENV._ControllerHUD_RGB_Cleanup = destroyAll
end

connect(settingsBtn.Activated, function()
    setDockOpen(not isDockOpen)
end)

connect(layoutBtn.Activated, function()
    currentLayout = (currentLayout == "XBOX") and "PS" or "XBOX"
    applyLayoutLabels()
    isAnimating = true
end)

connect(scaleBtn.Activated, function()
    currentScaleIndex = (currentScaleIndex % #CONFIG.SCALES) + 1
    updateScaleDots()
    setTargetPosition(targetPosX, targetPosY, false)
    isAnimating = true
end)

connect(lockBtn.Activated, function()
    isLocked = not isLocked
    if isLocked then
        endDrag()
        mainFrame.Active = false
        lockBtn.BackgroundColor3 = THEME.Surface3
        lockBtn.BackgroundTransparency = 0
        lockShackle.Position = UDim2.new(0.5, 0, 0.5, -2)
        lockShackleStroke.Color = THEME.FgPrimary
        lockBody.BackgroundColor3 = THEME.FgPrimary
    else
        mainFrame.Active = true
        lockBtn.BackgroundColor3 = THEME.Hairline
        lockBtn.BackgroundTransparency = 1
        lockShackle.Position = UDim2.new(0.5, 2, 0.5, -4)
        lockShackleStroke.Color = THEME.FgSecondary
        lockBody.BackgroundColor3 = THEME.FgSecondary
    end
end)

local function setMinimized(minimized)
    isMinimized = minimized
    setDockOpen(false)
    setTargetPosition(targetPosX, targetPosY, false)
    updateMiniDotIdle()
    isAnimating = true
end

connect(minBtn.Activated, function()
    setMinimized(true)
end)

connect(expandBtn.Activated, function()
    setMinimized(false)
end)

connect(closeBtn.Activated, function()
    if closing then
        return
    end
    closing = true
    setDockOpen(false)
    isAnimating = true
end)

connect(screenGui.AncestryChanged, function(_, parent)
    if not parent then
        destroyAll()
    end
end)

-- === SINGLE APPLE-SMOOTH SPRING & RGB RENDER LOOP (0% CPU WHEN IDLE) ===

connect(RunService.RenderStepped, function(dt)
    if not isAnimating or destroyed then
        return
    end

    local safeDt = math.min(dt, 0.05)
    elapsed = (elapsed + safeDt * CONFIG.RGB_SPEED) % 1

    local anyActive = false
    local anyMotion = false

    -- 1. Panel Entrance / Close Spring
    local introTarget = closing and 0 or 1
    local introDone
    introT, introVel, introDone = stepSpring(introT, introVel, introTarget, 240, 20, safeDt)
    if not introDone then
        anyMotion = true
    end
    if closing and introT <= 0.02 then
        destroyAll()
        return
    end

    -- 2. User Scale Spring (0.8x / 1.0x / 1.25x)
    local scaleTarget = CONFIG.SCALES[currentScaleIndex]
    local scaleDone
    userScaleCur, userScaleVel, scaleDone = stepSpring(userScaleCur, userScaleVel, scaleTarget, 260, 22, safeDt)
    if not scaleDone then
        anyMotion = true
    end

    -- 3. Minimize / Expand Morph Spring (256x132 <-> 52x24)
    local morphTarget = isMinimized and 1 or 0
    local morphDone
    morphT, morphVel, morphDone = stepSpring(morphT, morphVel, morphTarget, 280, 23, safeDt)
    if not morphDone then
        anyMotion = true
    end

    local curW = CONFIG.BASE_WIDTH + (CONFIG.MINI_WIDTH - CONFIG.BASE_WIDTH) * morphT
    local curH = CONFIG.BASE_HEIGHT + (CONFIG.MINI_HEIGHT - CONFIG.BASE_HEIGHT) * morphT
    mainFrame.Size = UDim2.new(0, curW, 0, curH)
    mainCorner.CornerRadius = UDim.new(0, math.floor(18 + (12 - 18) * morphT + 0.5))
    padBody.Visible = (morphT < 0.35)
    miniBar.Visible = (morphT > 0.65)

    -- 4. Smooth Drag Position Tracking (zero jitter)
    local pxDone, pyDone
    curPosX, pxDone = stepExp(curPosX, targetPosX, 30, safeDt)
    curPosY, pyDone = stepExp(curPosY, targetPosY, 30, safeDt)
    if not pxDone or not pyDone then
        anyMotion = true
    end

    local clampedIntro = math.clamp(introT, 0, 1)
    local riseY = (1 - clampedIntro) * 14
    mainFrame.Position = UDim2.new(0, curPosX, 0, curPosY + riseY)
    mainScale.Scale = userScaleCur * (0.90 + 0.10 * clampedIntro)
    mainFrame.BackgroundTransparency = 1 - (1 - CONFIG.PANEL_TRANSPARENCY) * clampedIntro
    mainStroke.Transparency = 1 - (1 - 0.89) * clampedIntro

    -- 5. Floating Settings Dock Spring
    local dockTarget = isDockOpen and 1 or 0
    local dockDone
    dockT, dockVel, dockDone = stepSpring(dockT, dockVel, dockTarget, 300, 24, safeDt)
    if not dockDone then
        anyMotion = true
    end
    syncDockTransform()

    -- 6. Digital Buttons (Bumpers, Face, D-Pad, Select/Start): Spring Squish + Smooth RGB
    for _, bw in pairs(buttonWidgets) do
        local targetAlpha = bw.pressed and 1 or 0
        local targetScale = bw.pressed and bw.pressScaleTarget or 1

        local aDone = true
        if bw.pressed then
            bw.alpha = 1
            anyActive = true
            anyMotion = true
        elseif bw.alpha > 0 then
            bw.alpha, aDone = stepExp(bw.alpha, 0, 11, safeDt)
            if not aDone then
                anyMotion = true
            end
        end

        local sDone = true
        if bw.pressed or math.abs(bw.scaleVal - targetScale) > 0.0008 or math.abs(bw.scaleVel) > 0.002 then
            bw.scaleVal, bw.scaleVel, sDone = stepSpring(bw.scaleVal, bw.scaleVel, targetScale, 520, 24, safeDt)
            bw.scaleObj.Scale = bw.scaleVal
            if not sDone then
                anyMotion = true
            end
        end

        if bw.pressed or not aDone or bw.alpha > 0 then
            local a = bw.alpha
            local hue = (elapsed + bw.phase) % 1
            local rgbFill = Color3.fromHSV(hue, 0.84, 0.96)
            local rgbStroke = Color3.fromHSV((hue + 0.05) % 1, 0.68, 1.0)

            bw.frame.BackgroundColor3 = THEME.Surface2:Lerp(rgbFill, a)
            bw.stroke.Color = THEME.Hairline:Lerp(rgbStroke, a)
            bw.stroke.Transparency = bw.idleStrokeTrans * (1 - a)
            bw.stroke.Thickness = 1 + 0.5 * a

            local fg = THEME.FgSecondary:Lerp(THEME.FgPrimary, a)
            if bw.label then
                bw.label.TextColor3 = fg
                bw.label.TextStrokeTransparency = 0.92 - 0.52 * a
            end
            if bw.icon then
                tintVectorIcon(bw.icon, fg)
            end
            if bw.psIcon then
                tintVectorIcon(bw.psIcon, fg)
            end
        end
    end

    -- 7. Sculpted Analog Triggers (L2 / R2): Spring Fill + Physical Pull Travel + RGB
    for _, tw in pairs(triggerWidgets) do
        local isDown = tw.digitalDown or (tw.analogValue > CONFIG.TRIGGER_THRESHOLD)
        local targetFill = 0
        if tw.analogValue > 0.01 then
            targetFill = tw.analogValue
        elseif tw.digitalDown then
            targetFill = 1
        end

        local fDone = true
        if isDown or math.abs(tw.smoothFill - targetFill) > 0.0008 or math.abs(tw.fillVel) > 0.002 then
            tw.smoothFill, tw.fillVel, fDone = stepSpring(tw.smoothFill, tw.fillVel, targetFill, 420, 26, safeDt)
            if not fDone then
                anyMotion = true
            end
        end

        local aDone = true
        if isDown then
            tw.alpha = 1
            anyActive = true
            anyMotion = true
        elseif tw.alpha > 0 then
            tw.alpha, aDone = stepExp(tw.alpha, 0, 11, safeDt)
            if not aDone then
                anyMotion = true
            end
        end

        if isDown or not aDone or not fDone or tw.alpha > 0 then
            local a = tw.alpha
            local fillAmt = math.clamp(tw.smoothFill, 0, 1)
            local hue = (elapsed + tw.phase) % 1
            local rgbFill = Color3.fromHSV(hue, 0.84, 0.96)
            local rgbStroke = Color3.fromHSV((hue + 0.05) % 1, 0.68, 1.0)

            -- Physical downward trigger travel + subtle depth squish
            tw.frame.Position = UDim2.new(0, tw.baseX, 0, tw.baseY + fillAmt * 1.5)
            tw.scaleObj.Scale = 1 - fillAmt * 0.04

            tw.fill.Size = UDim2.new(1, 0, fillAmt, 0)
            tw.fill.BackgroundColor3 = THEME.Surface2:Lerp(rgbFill, a)
            tw.ridge.BackgroundColor3 = THEME.RidgeIdle:Lerp(THEME.FgPrimary, a * 0.85)
            tw.stroke.Color = THEME.Hairline:Lerp(rgbStroke, a)
            tw.stroke.Transparency = 0.90 * (1 - a)
            tw.stroke.Thickness = 1 + 0.5 * a
            tw.label.TextColor3 = THEME.FgSecondary:Lerp(THEME.FgPrimary, a)
            tw.label.TextStrokeTransparency = 0.92 - 0.52 * a
        end
    end

    -- 8. Analog Thumbsticks: Sub-Pixel Glide + L3/R3 Spring Click + RGB
    for _, sw in pairs(stickWidgets) do
        local x, y = sw.rawX, sw.rawY
        local mag = math.sqrt(x * x + y * y)
        local tx, ty = 0, 0
        if mag >= CONFIG.STICK_VISUAL_DEADZONE then
            local inv = (mag > 1) and (1 / mag) or 1
            tx, ty = x * inv, y * inv
        end

        local xDone, yDone
        sw.curX, xDone = stepExp(sw.curX, tx, 34, safeDt)
        sw.curY, yDone = stepExp(sw.curY, ty, 34, safeDt)
        if not xDone or not yDone then
            anyMotion = true
        end
        sw.knob.Position = UDim2.new(0.5 + sw.curX * sw.maxRatio, 0, 0.5 - sw.curY * sw.maxRatio, 0)

        local clickTarget = sw.clicked and 1.14 or 1
        local cDone = true
        if sw.clicked or math.abs(sw.clickScaleVal - clickTarget) > 0.0008 or math.abs(sw.clickScaleVel) > 0.002 then
            sw.clickScaleVal, sw.clickScaleVel, cDone = stepSpring(sw.clickScaleVal, sw.clickScaleVel, clickTarget, 480, 22, safeDt)
            sw.knobScale.Scale = sw.clickScaleVal
            if not cDone then
                anyMotion = true
            end
        end

        local isDown = sw.active or sw.clicked
        local aDone = true
        if isDown then
            sw.alpha = 1
            anyActive = true
            anyMotion = true
        elseif sw.alpha > 0 then
            sw.alpha, aDone = stepExp(sw.alpha, 0, 11, safeDt)
            if not aDone then
                anyMotion = true
            end
        end

        if isDown or not aDone or sw.alpha > 0 then
            local a = sw.alpha
            local hue = (elapsed + sw.phase) % 1
            local rgbFill = Color3.fromHSV(hue, 0.84, 0.96)
            local rgbStroke = Color3.fromHSV((hue + 0.05) % 1, 0.68, 1.0)

            sw.knob.BackgroundColor3 = THEME.Surface3:Lerp(rgbFill, a)
            sw.knobStroke.Color = THEME.Hairline:Lerp(rgbStroke, a)
            sw.knobStroke.Transparency = 0.87 * (1 - a)
            sw.knobStroke.Thickness = 1 + 0.5 * a
            sw.wellStroke.Color = THEME.Hairline:Lerp(rgbStroke, a * 0.8)
            sw.wellStroke.Transparency = 0.91 - 0.65 * a
            sw.label.TextColor3 = THEME.FgMuted:Lerp(THEME.FgPrimary, a)
            sw.label.TextStrokeTransparency = 0.92 - 0.52 * a
        end
    end

    -- 9. Minimized Pill Live RGB Dot
    if anyActive then
        miniDotAlpha = 1
        anyMotion = true
    elseif miniDotAlpha > 0 then
        local dDone
        miniDotAlpha, dDone = stepExp(miniDotAlpha, 0, 11, safeDt)
        if not dDone then
            anyMotion = true
        end
    end

    local dotBase = hasAnyConnectedGamepad() and THEME.DotReady or THEME.DotIdle
    miniDot.BackgroundColor3 = dotBase:Lerp(Color3.fromHSV(elapsed, 0.85, 1.0), miniDotAlpha)

    if not anyMotion then
        isAnimating = false
    end
end)

-- === INITIALIZE CONNECTED GAMEPAD STATE ===

local okPads, initialPads = pcall(function()
    return UserInputService:GetConnectedGamepads()
end)
if okPads and type(initialPads) == "table" then
    for i = 1, #initialPads do
        local pad = initialPads[i]
        if GAMEPAD_SLOTS[pad] then
            connectedPads[pad] = true
            if not activeGamepad then
                activeGamepad = pad
            end
        end
    end
end

applyLayoutLabels()
updateScaleDots()
updateMiniDotIdle()
screenGui.Parent = guiParent
placeDefaultPosition()

if activeGamepad then
    local okState, states = pcall(function()
        return UserInputService:GetGamepadState(activeGamepad)
    end)
    if okState and type(states) == "table" then
        for i = 1, #states do
            local st = states[i]
            if st then
                local kc = st.KeyCode
                local isStick = (kc == Enum.KeyCode.Thumbstick1 or kc == Enum.KeyCode.Thumbstick2)
                local isTrig = (kc == Enum.KeyCode.ButtonL2 or kc == Enum.KeyCode.ButtonR2)
                if isStick then
                    if math.abs(st.Position.X) > CONFIG.STICK_VISUAL_DEADZONE or math.abs(st.Position.Y) > CONFIG.STICK_VISUAL_DEADZONE then
                        handleGamepadInput(st, false)
                    end
                elseif isTrig then
                    if st.Position.Z > CONFIG.TRIGGER_THRESHOLD then
                        handleGamepadInput(st, false)
                    end
                elseif st.UserInputState == Enum.UserInputState.Begin or st.Position.Z > 0.5 then
                    handleGamepadInput(st, false)
                end
            end
        end
    end
end
