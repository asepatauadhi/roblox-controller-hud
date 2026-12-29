--[[
    Roblox Controller HUD (Minimal Matte Black + RGB on Press)
    - Quiet matte-black draggable gamepad overlay (Mouse + Multi-Touch safe)
    - Supports Gamepad1..Gamepad8: Face buttons, D-Pad, Bumpers, Analog Triggers (L2/R2), Sticks + L3/R3, Select/Start
    - Vivid flowing RGB lighting ONLY on pressed inputs (0% CPU usage when idle)
    - Symbol-only settings dock: Layout (Xbox/PS), Scale (0.8x/1.0x/1.25x), Lock, Minimize, Close
    - Works via loadstring(game:HttpGet(...))() and as a LocalScript in StarterPlayerScripts / StarterGui
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

-- Configuration (all layout values strictly on a 4px grid)
local CONFIG = {
    GUI_NAME = "ControllerHUD_RGB",
    DEFAULT_LAYOUT = "XBOX", -- "XBOX" or "PS"
    SCALES = { 0.8, 1.0, 1.25 },
    DEFAULT_SCALE_INDEX = 2,
    RGB_SPEED = 0.65,
    FADE_SPEED = 8.0,
    STICK_DEADZONE = 0.14,
    STICK_VISUAL_DEADZONE = 0.04,
    TRIGGER_THRESHOLD = 0.08,
    PANEL_TRANSPARENCY = 0.14,
    EDGE_PADDING = 8,
    BASE_WIDTH = 264,
    BASE_HEIGHT = 120,
    MINI_WIDTH = 52,
    MINI_HEIGHT = 24,
    DOCK_WIDTH = 144,
    DOCK_HEIGHT = 32,
}

-- Pure Graphite / Matte Obsidian Neutral Ramp (no neon/purple chrome)
local THEME = {
    Surface0    = Color3.fromRGB(9, 9, 11),     -- Main panel & dock
    Surface1    = Color3.fromRGB(17, 17, 19),   -- Recessed stick wells
    Surface2    = Color3.fromRGB(24, 24, 27),   -- Idle buttons & pills
    Surface3    = Color3.fromRGB(34, 34, 38),   -- Stick caps & active dock button
    Hairline    = Color3.fromRGB(39, 39, 42),   -- Quiet 1px borders
    Rim         = Color3.fromRGB(52, 52, 58),   -- Subtle button/cap borders
    FgPrimary   = Color3.fromRGB(250, 250, 250),-- Pressed text/icon & locked icon
    FgSecondary = Color3.fromRGB(161, 161, 170),-- Idle button labels & dock icons
    FgMuted     = Color3.fromRGB(113, 113, 122),-- Quiet settings trigger
    CloseFg     = Color3.fromRGB(212, 120, 128),-- Toned-down rose close symbol
    DotIdle     = Color3.fromRGB(82, 82, 91),   -- Mini pill idle dot
    DotReady    = Color3.fromRGB(161, 161, 170),-- Mini pill connected dot
}

-- Safe Fonts
local FONT_BOLD = Enum.Font.SourceSansBold
pcall(function()
    if Enum.Font.GothamBold then
        FONT_BOLD = Enum.Font.GothamBold
    end
end)

-- Singleton cleanup so re-executing loadstring never stacks UIs or leaks listeners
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

-- Button text labels per layout (empty string when vector icon or pure pill)
local LABELS = {
    XBOX = {
        [Enum.KeyCode.ButtonA]      = "A",
        [Enum.KeyCode.ButtonB]      = "B",
        [Enum.KeyCode.ButtonX]      = "X",
        [Enum.KeyCode.ButtonY]      = "Y",
        [Enum.KeyCode.ButtonL1]     = "LB",
        [Enum.KeyCode.ButtonR1]     = "RB",
        [Enum.KeyCode.ButtonL2]     = "LT",
        [Enum.KeyCode.ButtonR2]     = "RT",
        [Enum.KeyCode.ButtonL3]     = "L3",
        [Enum.KeyCode.ButtonR3]     = "R3",
        [Enum.KeyCode.Thumbstick1]  = "L",
        [Enum.KeyCode.Thumbstick2]  = "R",
    },
    PS = {
        [Enum.KeyCode.ButtonA]      = "",
        [Enum.KeyCode.ButtonB]      = "",
        [Enum.KeyCode.ButtonX]      = "",
        [Enum.KeyCode.ButtonY]      = "",
        [Enum.KeyCode.ButtonL1]     = "L1",
        [Enum.KeyCode.ButtonR1]     = "R1",
        [Enum.KeyCode.ButtonL2]     = "L2",
        [Enum.KeyCode.ButtonR2]     = "R2",
        [Enum.KeyCode.ButtonL3]     = "L3",
        [Enum.KeyCode.ButtonR3]     = "R3",
        [Enum.KeyCode.Thumbstick1]  = "L",
        [Enum.KeyCode.Thumbstick2]  = "R",
    },
}

-- UI Helper Builders
local function addCorner(parent, radiusPx, isPill)
    local c = Instance.new("UICorner")
    c.CornerRadius = isPill and UDim.new(1, 0) or UDim.new(0, radiusPx)
    c.Parent = parent
    return c
end

local function addStroke(parent, color, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Thickness = thickness or 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = parent
    return s
end

local function createText(parent, text, textSize, color, zIndex)
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Size = UDim2.new(1, 0, 1, 0)
    lbl.Text = text
    lbl.TextSize = textSize
    lbl.Font = FONT_BOLD
    lbl.TextColor3 = color or THEME.FgSecondary
    lbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    lbl.TextStrokeTransparency = 0.9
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

-- Crisp vector D-Pad chevrons (zero Unicode font issues)
local function buildChevronIcon(parent, dir)
    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.Size = UDim2.new(1, 0, 1, 0)
    holder.ZIndex = 4
    holder.Parent = parent

    local bars = {}
    if dir == "UP" then
        bars[1] = makeBar(holder, 6, 1.8, -2, 0, -45)
        bars[2] = makeBar(holder, 6, 1.8, 2, 0, 45)
    elseif dir == "DOWN" then
        bars[1] = makeBar(holder, 6, 1.8, -2, 0, 45)
        bars[2] = makeBar(holder, 6, 1.8, 2, 0, -45)
    elseif dir == "LEFT" then
        bars[1] = makeBar(holder, 6, 1.8, 0, -2, -45)
        bars[2] = makeBar(holder, 6, 1.8, 0, 2, 45)
    elseif dir == "RIGHT" then
        bars[1] = makeBar(holder, 6, 1.8, 0, -2, 45)
        bars[2] = makeBar(holder, 6, 1.8, 0, 2, -45)
    end

    return { container = holder, bars = bars, strokes = {} }
end

-- Crisp vector PlayStation face symbols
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
        bars[1] = makeBar(holder, 10, 1.8, 0, 0, 45)
        bars[2] = makeBar(holder, 10, 1.8, 0, 0, -45)
    elseif shape == "CIRCLE" then
        local ring = Instance.new("Frame")
        ring.AnchorPoint = Vector2.new(0.5, 0.5)
        ring.Position = UDim2.new(0.5, 0, 0.5, 0)
        ring.Size = UDim2.new(0, 9, 0, 9)
        ring.BackgroundTransparency = 1
        ring.ZIndex = 4
        addCorner(ring, 0, true)
        strokes[1] = addStroke(ring, THEME.FgSecondary, 1.6)
        ring.Parent = holder
    elseif shape == "SQUARE" then
        local box = Instance.new("Frame")
        box.AnchorPoint = Vector2.new(0.5, 0.5)
        box.Position = UDim2.new(0.5, 0, 0.5, 0)
        box.Size = UDim2.new(0, 8, 0, 8)
        box.BackgroundTransparency = 1
        box.ZIndex = 4
        addCorner(box, 1, false)
        strokes[1] = addStroke(box, THEME.FgSecondary, 1.6)
        box.Parent = holder
    elseif shape == "TRIANGLE" then
        bars[1] = makeBar(holder, 9, 1.6, 0, 3, 0)
        bars[2] = makeBar(holder, 8.5, 1.6, -2, -1, -60)
        bars[3] = makeBar(holder, 8.5, 1.6, 2, -1, 60)
    end

    return { container = holder, bars = bars, strokes = strokes }
end

-- State
local connections = {}
local destroyed = false
local currentLayout = CONFIG.DEFAULT_LAYOUT
local currentScaleIndex = CONFIG.DEFAULT_SCALE_INDEX
local isLocked = false
local isMinimized = false
local isDockOpen = false
local activeGamepad = nil
local connectedPads = {}

local elapsed = 0
local isAnimating = false
local miniDotAlpha = 0

local buttonWidgets = {}
local triggerWidgets = {}
local stickWidgets = {}
local faceWidgets = {}

-- === ROOT SCREENGUI & MAIN MATTE PANEL (264x120) ===

local screenGui = Instance.new("ScreenGui")
screenGui.Name = CONFIG.GUI_NAME
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 999999
screenGui.IgnoreGuiInset = false

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.new(0, CONFIG.BASE_WIDTH, 0, CONFIG.BASE_HEIGHT)
mainFrame.Position = UDim2.new(0, 20, 0, 12)
mainFrame.BackgroundColor3 = THEME.Surface0
mainFrame.BackgroundTransparency = CONFIG.PANEL_TRANSPARENCY
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
mainFrame.Parent = screenGui

local mainScale = Instance.new("UIScale")
mainScale.Scale = CONFIG.SCALES[currentScaleIndex]
mainScale.Parent = mainFrame

local mainCorner = addCorner(mainFrame, 16, false)
addStroke(mainFrame, THEME.Hairline, 1)

-- Full Controller Container
local padBody = Instance.new("Frame")
padBody.Name = "PadBody"
padBody.Size = UDim2.new(1, 0, 1, 0)
padBody.BackgroundTransparency = 1
padBody.Parent = mainFrame

-- Quiet 3-dot Settings Trigger tucked cleanly in the top-center notch (122, 12)
local settingsBtn = Instance.new("TextButton")
settingsBtn.Name = "SettingsBtn"
settingsBtn.Position = UDim2.new(0, 122, 0, 12)
settingsBtn.Size = UDim2.new(0, 20, 0, 20)
settingsBtn.AutoButtonColor = false
settingsBtn.BackgroundColor3 = THEME.Surface2
settingsBtn.BackgroundTransparency = 1
settingsBtn.BorderSizePixel = 0
settingsBtn.Text = ""
settingsBtn.ZIndex = 6
addCorner(settingsBtn, 6, false)
settingsBtn.Parent = padBody

local settingsDots = {}
for i = 1, 3 do
    local d = Instance.new("Frame")
    d.AnchorPoint = Vector2.new(0.5, 0.5)
    d.Position = UDim2.new(0.5, (i - 2) * 5, 0.5, 0)
    d.Size = UDim2.new(0, 3, 0, 3)
    d.BackgroundColor3 = THEME.FgMuted
    d.BorderSizePixel = 0
    d.ZIndex = 7
    addCorner(d, 0, true)
    d.Parent = settingsBtn
    settingsDots[i] = d
end

-- Minimized Compact Pill View (52x24: live RGB activity dot + crisp '+' expand symbol)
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

makeBar(expandBtn, 8, 1.6, 0, 0, 0, THEME.FgSecondary, 7)
makeBar(expandBtn, 8, 1.6, 0, 0, 90, THEME.FgSecondary, 7)

-- === SYMBOL-ONLY FLOATING SETTINGS DOCK (144x32, 5 pure vector icons) ===

local settingsDock = Instance.new("Frame")
settingsDock.Name = "SettingsDock"
settingsDock.Size = UDim2.new(0, CONFIG.DOCK_WIDTH, 0, CONFIG.DOCK_HEIGHT)
settingsDock.Position = UDim2.new(0, 20, 0, 12)
settingsDock.BackgroundColor3 = THEME.Surface0
settingsDock.BackgroundTransparency = 0.08
settingsDock.BorderSizePixel = 0
settingsDock.Visible = false
settingsDock.Active = true
settingsDock.ZIndex = 20
settingsDock.Parent = screenGui

local dockScale = Instance.new("UIScale")
dockScale.Scale = CONFIG.SCALES[currentScaleIndex]
dockScale.Parent = settingsDock

addCorner(settingsDock, 10, false)
addStroke(settingsDock, THEME.Hairline, 1)

local function makeDockBtn(name, index)
    local btn = Instance.new("TextButton")
    btn.Name = name
    btn.Position = UDim2.new(0, 4 + (index - 1) * 28, 0, 4)
    btn.Size = UDim2.new(0, 24, 0, 24)
    btn.AutoButtonColor = false
    btn.BackgroundColor3 = THEME.Surface3
    btn.BackgroundTransparency = 1
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.ZIndex = 21
    addCorner(btn, 6, false)
    btn.Parent = settingsDock
    return btn
end

-- 1. Layout Symbol Button (Xbox sphere-X <-> PlayStation triangle)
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
    addStroke(ring, THEME.FgSecondary, 1.4)
    ring.Parent = xboxGlyph
    makeBar(xboxGlyph, 8, 1.5, 0, 0, 45, THEME.FgSecondary, 23)
    makeBar(xboxGlyph, 8, 1.5, 0, 0, -45, THEME.FgSecondary, 23)
end

local psGlyph = Instance.new("Frame")
psGlyph.BackgroundTransparency = 1
psGlyph.Size = UDim2.new(1, 0, 1, 0)
psGlyph.Visible = false
psGlyph.ZIndex = 22
psGlyph.Parent = layoutBtn
makeBar(psGlyph, 10, 1.6, 0, 4, 0, THEME.FgSecondary, 23)
makeBar(psGlyph, 9.5, 1.6, -2, 0, -60, THEME.FgSecondary, 23)
makeBar(psGlyph, 9.5, 1.6, 2, 0, 60, THEME.FgSecondary, 23)

-- 2. Scale Symbol Button (diagonal resize icon + 3 micro step dots)
local scaleBtn = makeDockBtn("ScaleBtn", 2)
do
    -- Diagonal shaft & two subtle corner arrowheads
    makeBar(scaleBtn, 10, 1.5, 0, -2, -45, THEME.FgSecondary, 22)
    makeBar(scaleBtn, 5, 1.5, 2, -5, 0, THEME.FgSecondary, 22)
    makeBar(scaleBtn, 1.5, 5, 4, -3, 0, THEME.FgSecondary, 22)
    makeBar(scaleBtn, 5, 1.5, -2, 1, 0, THEME.FgSecondary, 22)
    makeBar(scaleBtn, 1.5, 5, -4, -1, 0, THEME.FgSecondary, 22)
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

-- 3. Lock Drag Symbol Button (vector padlock: open shackle <-> closed shackle)
local lockBtn = makeDockBtn("LockBtn", 3)
local lockShackle = Instance.new("Frame")
lockShackle.AnchorPoint = Vector2.new(0.5, 0.5)
lockShackle.Position = UDim2.new(0.5, 2, 0.5, -4)
lockShackle.Size = UDim2.new(0, 6, 0, 6)
lockShackle.BackgroundTransparency = 1
lockShackle.ZIndex = 22
addCorner(lockShackle, 0, true)
local lockShackleStroke = addStroke(lockShackle, THEME.FgSecondary, 1.5)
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

-- 4. Minimize Symbol Button (crisp horizontal bar)
local minBtn = makeDockBtn("MinBtn", 4)
makeBar(minBtn, 10, 1.8, 0, 0, 0, THEME.FgSecondary, 22)

-- 5. Close Symbol Button (crisp vector X)
local closeBtn = makeDockBtn("CloseBtn", 5)
makeBar(closeBtn, 10, 1.7, 0, 0, 45, THEME.CloseFg, 22)
makeBar(closeBtn, 10, 1.7, 0, 0, -45, THEME.CloseFg, 22)

-- === GAMEPAD ELEMENT FACTORIES ===

local function createPadButton(keyCode, x, y, w, h, radius, isPill, opts)
    opts = opts or {}
    local frame = Instance.new("Frame")
    frame.Name = keyCode.Name
    frame.Position = UDim2.new(0, x, 0, y)
    frame.Size = UDim2.new(0, w, 0, h)
    frame.BackgroundColor3 = THEME.Surface2
    frame.BorderSizePixel = 0
    frame.ZIndex = 2
    addCorner(frame, radius or 6, isPill)
    local stroke = addStroke(frame, THEME.Rim, 1)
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
        label = label,
        icon = icon,
        psIcon = psIcon,
        phase = phase,
        pressed = false,
        alpha = 0,
    }

    buttonWidgets[keyCode] = widget
    if psIcon then
        table.insert(faceWidgets, widget)
    end
    return widget
end

local function createTriggerButton(keyCode, x, y, w, h)
    local frame = Instance.new("Frame")
    frame.Name = keyCode.Name
    frame.Position = UDim2.new(0, x, 0, y)
    frame.Size = UDim2.new(0, w, 0, h)
    frame.BackgroundColor3 = THEME.Surface2
    frame.BorderSizePixel = 0
    frame.ClipsDescendants = true
    frame.ZIndex = 2
    addCorner(frame, 6, false)
    local stroke = addStroke(frame, THEME.Rim, 1)
    frame.Parent = padBody

    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.AnchorPoint = Vector2.new(0, 1)
    fill.Position = UDim2.new(0, 0, 1, 0)
    fill.Size = UDim2.new(1, 0, 0, 0)
    fill.BackgroundColor3 = THEME.Surface2
    fill.BackgroundTransparency = 0.06
    fill.BorderSizePixel = 0
    fill.ZIndex = 2
    fill.Parent = frame

    local label = createText(frame, LABELS[currentLayout][keyCode] or "", 10, THEME.FgSecondary, 3)
    local phase = ((x + w * 0.5) / CONFIG.BASE_WIDTH) * 0.65

    local widget = {
        keyCode = keyCode,
        frame = frame,
        fill = fill,
        stroke = stroke,
        label = label,
        phase = phase,
        digitalDown = false,
        isAnalogHardware = false,
        analogValue = 0,
        displayFill = 0,
        alpha = 0,
    }

    triggerWidgets[keyCode] = widget
    return widget
end

local function createThumbstick(stickKey, clickKey, x, y, size)
    local well = Instance.new("Frame")
    well.Name = stickKey.Name
    well.Position = UDim2.new(0, x, 0, y)
    well.Size = UDim2.new(0, size, 0, size)
    well.BackgroundColor3 = THEME.Surface1
    well.BorderSizePixel = 0
    well.ZIndex = 2
    addCorner(well, 0, true)
    local wellStroke = addStroke(well, THEME.Hairline, 1)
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
    local knobStroke = addStroke(knob, THEME.Rim, 1)
    knob.Parent = well

    local baseText = LABELS[currentLayout][stickKey]
    local clickText = LABELS[currentLayout][clickKey]
    local label = createText(knob, baseText, 9, THEME.FgSecondary, 5)

    local phase = ((x + size * 0.5) / CONFIG.BASE_WIDTH) * 0.65

    local widget = {
        stickKey = stickKey,
        clickKey = clickKey,
        well = well,
        wellStroke = wellStroke,
        knob = knob,
        knobStroke = knobStroke,
        label = label,
        baseText = baseText,
        clickText = clickText,
        maxRadius = 10,
        phase = phase,
        rawX = 0,
        rawY = 0,
        active = false,
        clicked = false,
        alpha = 0,
    }

    stickWidgets[stickKey] = widget
    return widget
end

-- === BUILD CLEAN 4PX-GRID CONTROLLER DECK (264x120, 12px uniform margin) ===

-- 1. Shoulders (aligned on Y=12, uniform 20px height)
createTriggerButton(Enum.KeyCode.ButtonL2, 12, 12, 48, 20)
createPadButton(Enum.KeyCode.ButtonL1, 64, 12, 40, 20, 6, false, { textSize = 10 })
createPadButton(Enum.KeyCode.ButtonR1, 160, 12, 40, 20, 6, false, { textSize = 10 })
createTriggerButton(Enum.KeyCode.ButtonR2, 204, 12, 48, 20)

-- 2. Center Select & Start (clean minimal hardware pills, no cramped text)
createPadButton(Enum.KeyCode.ButtonSelect, 112, 44, 16, 8, 0, true, { noText = true })
createPadButton(Enum.KeyCode.ButtonStart, 136, 44, 16, 8, 0, true, { noText = true })

-- 3. D-Pad Cross (X: 12..72, Y: 48..108)
local dpadHub = Instance.new("Frame")
dpadHub.Name = "DPadHub"
dpadHub.Position = UDim2.new(0, 32, 0, 68)
dpadHub.Size = UDim2.new(0, 20, 0, 20)
dpadHub.BackgroundColor3 = THEME.Surface2
dpadHub.BorderSizePixel = 0
dpadHub.ZIndex = 1
dpadHub.Parent = padBody

createPadButton(Enum.KeyCode.DPadUp,    32, 48, 20, 20, 4, false, { noText = true, chevronDir = "UP" })
createPadButton(Enum.KeyCode.DPadDown,  32, 88, 20, 20, 4, false, { noText = true, chevronDir = "DOWN" })
createPadButton(Enum.KeyCode.DPadLeft,  12, 68, 20, 20, 4, false, { noText = true, chevronDir = "LEFT" })
createPadButton(Enum.KeyCode.DPadRight, 52, 68, 20, 20, 4, false, { noText = true, chevronDir = "RIGHT" })

-- 4. Analog Sticks (symmetrical 44x44 wells, bottom aligned at Y=108)
createThumbstick(Enum.KeyCode.Thumbstick1, Enum.KeyCode.ButtonL3, 84, 64, 44)
createThumbstick(Enum.KeyCode.Thumbstick2, Enum.KeyCode.ButtonR3, 136, 64, 44)

-- 5. Face Buttons Diamond (X: 192..252, Y: 48..108, exact mirror of D-Pad)
createPadButton(Enum.KeyCode.ButtonY, 212, 48, 20, 20, 0, true, { textSize = 10, psShape = "TRIANGLE" })
createPadButton(Enum.KeyCode.ButtonA, 212, 88, 20, 20, 0, true, { textSize = 10, psShape = "CROSS" })
createPadButton(Enum.KeyCode.ButtonX, 192, 68, 20, 20, 0, true, { textSize = 10, psShape = "SQUARE" })
createPadButton(Enum.KeyCode.ButtonB, 232, 68, 20, 20, 0, true, { textSize = 10, psShape = "CIRCLE" })

-- === VIEWPORT CLAMPING, DOCK POSITIONING & UI SYNC ===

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

local function getRenderedSize()
    local scale = CONFIG.SCALES[currentScaleIndex]
    local w = isMinimized and CONFIG.MINI_WIDTH or CONFIG.BASE_WIDTH
    local h = isMinimized and CONFIG.MINI_HEIGHT or CONFIG.BASE_HEIGHT
    return w * scale, h * scale
end

local function syncDockPosition()
    if not isDockOpen then
        return
    end
    local usableW, usableH = getUsableViewport()
    local scale = CONFIG.SCALES[currentScaleIndex]
    local mainW, mainH = getRenderedSize()
    local dockW = CONFIG.DOCK_WIDTH * scale
    local dockH = CONFIG.DOCK_HEIGHT * scale
    local gap = 6 * scale
    local pad = CONFIG.EDGE_PADDING

    local mx = mainFrame.Position.X.Offset
    local my = mainFrame.Position.Y.Offset

    -- Center horizontally over main card, clamped safely inside viewport
    local dx = mx + (mainW - dockW) * 0.5
    dx = math.clamp(math.floor(dx + 0.5), pad, math.max(pad, usableW - dockW - pad))

    -- Prefer above the card; auto-flip below if near top edge
    local dy = my - dockH - gap
    if dy < pad then
        dy = my + mainH + gap
    end
    dy = math.clamp(math.floor(dy + 0.5), pad, math.max(pad, usableH - dockH - pad))

    settingsDock.Position = UDim2.new(0, dx, 0, dy)
end

local function setClampedPosition(x, y)
    local usableW, usableH = getUsableViewport()
    local w, h = getRenderedSize()
    local pad = CONFIG.EDGE_PADDING
    local cx = math.clamp(math.floor(x + 0.5), pad, math.max(pad, usableW - w - pad))
    local cy = math.clamp(math.floor(y + 0.5), pad, math.max(pad, usableH - h - pad))
    mainFrame.Position = UDim2.new(0, cx, 0, cy)
    syncDockPosition()
end

local function placeDefaultPosition()
    local usableW = getUsableViewport()
    local w = getRenderedSize()
    setClampedPosition((usableW - w) * 0.5, 12)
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
    settingsDock.Visible = isDockOpen
    settingsBtn.BackgroundTransparency = isDockOpen and 0 or 1
    local dotColor = isDockOpen and THEME.FgPrimary or THEME.FgMuted
    for i = 1, #settingsDots do
        settingsDots[i].BackgroundColor3 = dotColor
    end
    if isDockOpen then
        syncDockPosition()
    end
end

local function updateScaleDots()
    for i = 1, #scaleStepDots do
        scaleStepDots[i].BackgroundColor3 = (i <= currentScaleIndex) and THEME.FgPrimary or THEME.Hairline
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

local function updateStickKnobTransform(sw)
    local x, y = sw.rawX, sw.rawY
    local mag = math.sqrt(x * x + y * y)
    local vx, vy = 0, 0
    if mag >= CONFIG.STICK_VISUAL_DEADZONE then
        local inv = (mag > 1) and (1 / mag) or 1
        vx = x * inv
        vy = y * inv
    end
    sw.knob.Position = UDim2.new(
        0.5,
        math.floor(vx * sw.maxRadius + 0.5),
        0.5,
        math.floor(-vy * sw.maxRadius + 0.5)
    )
    local knobSize = sw.clicked and 22 or 20
    sw.knob.Size = UDim2.new(0, knobSize, 0, knobSize)
    sw.label.Text = sw.clicked and sw.clickText or sw.baseText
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
        updateStickKnobTransform(sw)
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

    -- 1. Triggers (L2 / R2 - supports both analog Position.Z and digital presses)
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
        updateStickKnobTransform(sw)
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
                updateStickKnobTransform(targetStick)
                if nowClicked then
                    targetStick.alpha = 1
                end
                isAnimating = true
            end
        end
        return
    end

    -- 4. Standard Digital Buttons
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

-- === DRAGGABLE LOGIC (Mouse + Multi-Touch Safe + Viewport Clamped) ===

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

connect(mainFrame.InputBegan, function(input)
    if isLocked then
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
        frameStartPos = Vector2.new(mainFrame.Position.X.Offset, mainFrame.Position.Y.Offset)
    end
end)

connect(UserInputService.InputBegan, function(input, _gameProcessed)
    -- Intentionally bypass gameProcessed for gamepads so every physical press displays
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
            setClampedPosition(frameStartPos.X + dx, frameStartPos.Y + dy)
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

-- Keep clamped on screen resize / mobile rotation
local cameraConn = nil
local function bindCameraViewport()
    if cameraConn then
        cameraConn:Disconnect()
        cameraConn = nil
    end
    local cam = workspace.CurrentCamera
    if cam then
        cameraConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            setClampedPosition(mainFrame.Position.X.Offset, mainFrame.Position.Y.Offset)
        end)
    end
end

bindCameraViewport()
connect(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
    bindCameraViewport()
    setClampedPosition(mainFrame.Position.X.Offset, mainFrame.Position.Y.Offset)
end)

-- === SYMBOL CONTROLS & CLEANUP ===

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
    local newScale = CONFIG.SCALES[currentScaleIndex]
    mainScale.Scale = newScale
    dockScale.Scale = newScale
    updateScaleDots()
    setClampedPosition(mainFrame.Position.X.Offset, mainFrame.Position.Y.Offset)
end)

connect(lockBtn.Activated, function()
    isLocked = not isLocked
    if isLocked then
        endDrag()
        mainFrame.Active = false
        lockBtn.BackgroundTransparency = 0
        lockShackle.Position = UDim2.new(0.5, 0, 0.5, -2)
        lockShackleStroke.Color = THEME.FgPrimary
        lockBody.BackgroundColor3 = THEME.FgPrimary
    else
        mainFrame.Active = true
        lockBtn.BackgroundTransparency = 1
        lockShackle.Position = UDim2.new(0.5, 2, 0.5, -4)
        lockShackleStroke.Color = THEME.FgSecondary
        lockBody.BackgroundColor3 = THEME.FgSecondary
    end
end)

local function setMinimized(minimized)
    isMinimized = minimized
    setDockOpen(false)
    padBody.Visible = not isMinimized
    miniBar.Visible = isMinimized
    mainCorner.CornerRadius = isMinimized and UDim.new(1, 0) or UDim.new(0, 16)
    mainFrame.Size = UDim2.new(
        0,
        isMinimized and CONFIG.MINI_WIDTH or CONFIG.BASE_WIDTH,
        0,
        isMinimized and CONFIG.MINI_HEIGHT or CONFIG.BASE_HEIGHT
    )
    setClampedPosition(mainFrame.Position.X.Offset, mainFrame.Position.Y.Offset)
    updateMiniDotIdle()
end

connect(minBtn.Activated, function()
    setMinimized(true)
end)

connect(expandBtn.Activated, function()
    setMinimized(false)
end)

connect(closeBtn.Activated, function()
    destroyAll()
end)

connect(screenGui.AncestryChanged, function(_, parent)
    if not parent then
        destroyAll()
    end
end)

-- === LIGHTWEIGHT RGB RENDER LOOP (0% CPU WHEN IDLE, RGB ONLY ON INPUTS) ===

connect(RunService.RenderStepped, function(dt)
    if not isAnimating then
        return
    end

    local safeDt = math.min(dt, 0.1)
    elapsed = (elapsed + safeDt * CONFIG.RGB_SPEED) % 1
    local fadeStep = safeDt * CONFIG.FADE_SPEED

    local anyActive = false
    local anyAnimating = false

    -- 1. Digital Buttons
    for _, bw in pairs(buttonWidgets) do
        local needsPaint = false
        if bw.pressed then
            bw.alpha = 1
            anyActive = true
            anyAnimating = true
            needsPaint = true
        elseif bw.alpha > 0 then
            bw.alpha = math.max(0, bw.alpha - fadeStep)
            needsPaint = true
            if bw.alpha > 0 then
                anyAnimating = true
            end
        end

        if needsPaint then
            local a = bw.alpha
            local hue = (elapsed + bw.phase) % 1
            local rgbFill = Color3.fromHSV(hue, 0.86, 0.96)
            local rgbStroke = Color3.fromHSV((hue + 0.05) % 1, 0.70, 1.0)

            bw.frame.BackgroundColor3 = THEME.Surface2:Lerp(rgbFill, a)
            bw.stroke.Color = THEME.Rim:Lerp(rgbStroke, a)
            bw.stroke.Thickness = 1 + 0.6 * a

            local fg = THEME.FgSecondary:Lerp(THEME.FgPrimary, a)
            if bw.label then
                bw.label.TextColor3 = fg
                bw.label.TextStrokeTransparency = 0.9 - 0.55 * a
            end
            if bw.icon then
                tintVectorIcon(bw.icon, fg)
            end
            if bw.psIcon then
                tintVectorIcon(bw.psIcon, fg)
            end
        end
    end

    -- 2. Analog Triggers (L2 / R2)
    for _, tw in pairs(triggerWidgets) do
        local isDown = tw.digitalDown or (tw.analogValue > CONFIG.TRIGGER_THRESHOLD)
        local targetFill = 0
        if tw.analogValue > 0.01 then
            targetFill = tw.analogValue
        elseif tw.digitalDown then
            targetFill = 1
        end

        local needsPaint = false
        if isDown then
            tw.alpha = 1
            tw.displayFill = targetFill
            anyActive = true
            anyAnimating = true
            needsPaint = true
        elseif tw.alpha > 0 or tw.displayFill > 0 then
            tw.alpha = math.max(0, tw.alpha - fadeStep)
            tw.displayFill = math.max(0, tw.displayFill - fadeStep)
            needsPaint = true
            if tw.alpha > 0 or tw.displayFill > 0 then
                anyAnimating = true
            end
        end

        if needsPaint then
            local a = tw.alpha
            local hue = (elapsed + tw.phase) % 1
            local rgbFill = Color3.fromHSV(hue, 0.86, 0.96)
            local rgbStroke = Color3.fromHSV((hue + 0.05) % 1, 0.70, 1.0)

            tw.fill.Size = UDim2.new(1, 0, math.clamp(tw.displayFill, 0, 1), 0)
            tw.fill.BackgroundColor3 = THEME.Surface2:Lerp(rgbFill, a)
            tw.stroke.Color = THEME.Rim:Lerp(rgbStroke, a)
            tw.stroke.Thickness = 1 + 0.6 * a
            tw.label.TextColor3 = THEME.FgSecondary:Lerp(THEME.FgPrimary, a)
            tw.label.TextStrokeTransparency = 0.9 - 0.55 * a
        end
    end

    -- 3. Analog Thumbsticks (LS / RS + L3 / R3)
    for _, sw in pairs(stickWidgets) do
        local isDown = sw.active or sw.clicked
        local needsPaint = false
        if isDown then
            sw.alpha = 1
            anyActive = true
            anyAnimating = true
            needsPaint = true
        elseif sw.alpha > 0 then
            sw.alpha = math.max(0, sw.alpha - fadeStep)
            needsPaint = true
            if sw.alpha > 0 then
                anyAnimating = true
            end
        end

        if needsPaint then
            local a = sw.alpha
            local hue = (elapsed + sw.phase) % 1
            local rgbFill = Color3.fromHSV(hue, 0.86, 0.96)
            local rgbStroke = Color3.fromHSV((hue + 0.05) % 1, 0.70, 1.0)

            sw.knob.BackgroundColor3 = THEME.Surface3:Lerp(rgbFill, a)
            sw.knobStroke.Color = THEME.Rim:Lerp(rgbStroke, a)
            sw.knobStroke.Thickness = 1 + 0.6 * a
            sw.wellStroke.Color = THEME.Hairline:Lerp(rgbStroke, a * 0.75)
            sw.label.TextColor3 = THEME.FgSecondary:Lerp(THEME.FgPrimary, a)
            sw.label.TextStrokeTransparency = 0.9 - 0.55 * a
        end
    end

    -- 4. Minimized pill live RGB activity dot
    if anyActive then
        miniDotAlpha = 1
        anyAnimating = true
    elseif miniDotAlpha > 0 then
        miniDotAlpha = math.max(0, miniDotAlpha - fadeStep)
        if miniDotAlpha > 0 then
            anyAnimating = true
        end
    end

    local dotBase = hasAnyConnectedGamepad() and THEME.DotReady or THEME.DotIdle
    miniDot.BackgroundColor3 = dotBase:Lerp(Color3.fromHSV(elapsed, 0.86, 1.0), miniDotAlpha)

    if not anyAnimating then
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

-- Sync initial state if a button/stick is already held on load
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
