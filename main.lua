--[[
    Roblox Controller Input HUD (RGB Edition)
    - Lightweight matte-black draggable UI (Mouse + Multi-Touch safe)
    - Displays all Gamepad1..Gamepad8 inputs in real time (Buttons, D-Pad, Triggers L2/R2 analog pressure, Sticks LS/RS + L3/R3, Select/Start)
    - Smooth flowing RGB lighting on pressed inputs (0 CPU usage when idle)
    - Instant Xbox / PlayStation layout switch, Scale (0.8x / 1.0x / 1.25x), Lock Drag, Minimize, Clean Close
    - Works via loadstring(game:HttpGet(...))() and as a standard LocalScript in StarterPlayerScripts / StarterGui
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

-- Configuration
local CONFIG = {
    GUI_NAME = "ControllerHUD_RGB",
    DEFAULT_LAYOUT = "XBOX", -- "XBOX" or "PS"
    SCALES = { 0.8, 1.0, 1.25 },
    SCALE_LABELS = { "0.8x", "1.0x", "1.25x" },
    DEFAULT_SCALE_INDEX = 2,
    RGB_SPEED = 0.65,
    FADE_SPEED = 8.0,
    STICK_DEADZONE = 0.14,
    STICK_VISUAL_DEADZONE = 0.04,
    TRIGGER_THRESHOLD = 0.08,
    PANEL_TRANSPARENCY = 0.12,
    EDGE_PADDING = 8,
    BASE_WIDTH = 308,
    BASE_HEIGHT = 176,
    MINIMIZED_HEIGHT = 28,
}

-- Matte Obsidian Black Theme + Vivid RGB on Active
local THEME = {
    PanelBg         = Color3.fromRGB(10, 10, 14),
    PanelStroke     = Color3.fromRGB(36, 36, 48),
    HeaderBtnBg     = Color3.fromRGB(20, 20, 28),
    HeaderBtnStroke = Color3.fromRGB(44, 44, 58),
    HeaderBtnText   = Color3.fromRGB(178, 178, 198),
    HeaderBtnLockBg = Color3.fromRGB(38, 30, 16),
    HeaderBtnLock   = Color3.fromRGB(240, 185, 75),
    TitleText       = Color3.fromRGB(214, 214, 228),
    Divider         = Color3.fromRGB(30, 30, 42),
    BtnIdleBg       = Color3.fromRGB(20, 20, 27),
    BtnIdleStroke   = Color3.fromRGB(48, 48, 64),
    BtnIdleText     = Color3.fromRGB(192, 192, 212),
    BtnActiveText   = Color3.fromRGB(255, 255, 255),
    DpadCenterBg    = Color3.fromRGB(15, 15, 21),
    StickWellBg     = Color3.fromRGB(13, 13, 19),
    StickWellStroke = Color3.fromRGB(42, 42, 56),
    StickWellLine   = Color3.fromRGB(28, 28, 40),
    StickKnobBg     = Color3.fromRGB(28, 28, 38),
    StickKnobStroke = Color3.fromRGB(60, 60, 78),
    ReadoutBg       = Color3.fromRGB(7, 7, 11),
    ReadoutStroke   = Color3.fromRGB(30, 30, 42),
    ReadoutIdle     = Color3.fromRGB(104, 104, 128),
    DotDisconnected = Color3.fromRGB(92, 92, 112),
    DotConnected    = Color3.fromRGB(46, 229, 157),
    CloseBg         = Color3.fromRGB(36, 18, 22),
    CloseStroke     = Color3.fromRGB(82, 34, 42),
    CloseText       = Color3.fromRGB(240, 110, 120),
}

-- Safe Fonts (compatible across all Roblox versions)
local FONT_BOLD = Enum.Font.SourceSansBold
local FONT_MEDIUM = Enum.Font.SourceSansSemibold
pcall(function()
    if Enum.Font.GothamBold then
        FONT_BOLD = Enum.Font.GothamBold
    end
    if Enum.Font.GothamMedium then
        FONT_MEDIUM = Enum.Font.GothamMedium
    end
end)

-- Cleanup any previous instance so re-executing loadstring never duplicates UI or leaks events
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

-- Gamepad UserInputType lookup (supports Gamepad1..Gamepad8)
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

-- Display names per layout
local DISPLAY_NAMES = {
    XBOX = {
        [Enum.KeyCode.ButtonA]      = { btn = "A",  read = "A" },
        [Enum.KeyCode.ButtonB]      = { btn = "B",  read = "B" },
        [Enum.KeyCode.ButtonX]      = { btn = "X",  read = "X" },
        [Enum.KeyCode.ButtonY]      = { btn = "Y",  read = "Y" },
        [Enum.KeyCode.ButtonL1]     = { btn = "LB", read = "LB" },
        [Enum.KeyCode.ButtonR1]     = { btn = "RB", read = "RB" },
        [Enum.KeyCode.ButtonL2]     = { btn = "LT", read = "LT" },
        [Enum.KeyCode.ButtonR2]     = { btn = "RT", read = "RT" },
        [Enum.KeyCode.ButtonL3]     = { btn = "L3", read = "L3" },
        [Enum.KeyCode.ButtonR3]     = { btn = "R3", read = "R3" },
        [Enum.KeyCode.ButtonSelect] = { btn = "VW", read = "VIEW" },
        [Enum.KeyCode.ButtonStart]  = { btn = "MN", read = "MENU" },
        [Enum.KeyCode.DPadUp]       = { btn = "",   read = "UP" },
        [Enum.KeyCode.DPadDown]     = { btn = "",   read = "DOWN" },
        [Enum.KeyCode.DPadLeft]     = { btn = "",   read = "LEFT" },
        [Enum.KeyCode.DPadRight]    = { btn = "",   read = "RIGHT" },
        [Enum.KeyCode.Thumbstick1]  = { btn = "L",  read = "LS" },
        [Enum.KeyCode.Thumbstick2]  = { btn = "R",  read = "RS" },
    },
    PS = {
        [Enum.KeyCode.ButtonA]      = { btn = "",   read = "CROSS" },
        [Enum.KeyCode.ButtonB]      = { btn = "",   read = "CIRCLE" },
        [Enum.KeyCode.ButtonX]      = { btn = "",   read = "SQUARE" },
        [Enum.KeyCode.ButtonY]      = { btn = "",   read = "TRIANGLE" },
        [Enum.KeyCode.ButtonL1]     = { btn = "L1", read = "L1" },
        [Enum.KeyCode.ButtonR1]     = { btn = "R1", read = "R1" },
        [Enum.KeyCode.ButtonL2]     = { btn = "L2", read = "L2" },
        [Enum.KeyCode.ButtonR2]     = { btn = "R2", read = "R2" },
        [Enum.KeyCode.ButtonL3]     = { btn = "L3", read = "L3" },
        [Enum.KeyCode.ButtonR3]     = { btn = "R3", read = "R3" },
        [Enum.KeyCode.ButtonSelect] = { btn = "SH", read = "SHARE" },
        [Enum.KeyCode.ButtonStart]  = { btn = "OP", read = "OPTIONS" },
        [Enum.KeyCode.DPadUp]       = { btn = "",   read = "UP" },
        [Enum.KeyCode.DPadDown]     = { btn = "",   read = "DOWN" },
        [Enum.KeyCode.DPadLeft]     = { btn = "",   read = "LEFT" },
        [Enum.KeyCode.DPadRight]    = { btn = "",   read = "RIGHT" },
        [Enum.KeyCode.Thumbstick1]  = { btn = "L",  read = "L-STICK" },
        [Enum.KeyCode.Thumbstick2]  = { btn = "R",  read = "R-STICK" },
    },
}

-- Stable readout ordering
local READOUT_ORDER = {
    Enum.KeyCode.ButtonL2,
    Enum.KeyCode.ButtonL1,
    Enum.KeyCode.ButtonR1,
    Enum.KeyCode.ButtonR2,
    Enum.KeyCode.DPadUp,
    Enum.KeyCode.DPadDown,
    Enum.KeyCode.DPadLeft,
    Enum.KeyCode.DPadRight,
    Enum.KeyCode.ButtonSelect,
    Enum.KeyCode.ButtonStart,
    Enum.KeyCode.Thumbstick1,
    Enum.KeyCode.ButtonL3,
    Enum.KeyCode.Thumbstick2,
    Enum.KeyCode.ButtonR3,
    Enum.KeyCode.ButtonY,
    Enum.KeyCode.ButtonX,
    Enum.KeyCode.ButtonB,
    Enum.KeyCode.ButtonA,
}

-- Helper constructors
local function addCorner(parent, radiusPx, isPill)
    local c = Instance.new("UICorner")
    if isPill then
        c.CornerRadius = UDim.new(1, 0)
    else
        c.CornerRadius = UDim.new(0, radiusPx)
    end
    c.Parent = parent
    return c
end

local function addStroke(parent, color, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Thickness = thickness or 1.2
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = parent
    return s
end

local function createText(parent, text, textSize, font, color, zIndex)
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Size = UDim2.new(1, 0, 1, 0)
    lbl.Text = text
    lbl.TextSize = textSize
    lbl.Font = font or FONT_BOLD
    lbl.TextColor3 = color or THEME.BtnIdleText
    lbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
    lbl.TextStrokeTransparency = 0.85
    lbl.ZIndex = zIndex or 3
    lbl.Parent = parent
    return lbl
end

local function createVectorBar(parent, w, h, offsetX, offsetY, rotation, color)
    local bar = Instance.new("Frame")
    bar.AnchorPoint = Vector2.new(0.5, 0.5)
    bar.Position = UDim2.new(0.5, offsetX, 0.5, offsetY)
    bar.Size = UDim2.new(0, w, 0, h)
    bar.Rotation = rotation or 0
    bar.BackgroundColor3 = color or THEME.BtnIdleText
    bar.BorderSizePixel = 0
    bar.ZIndex = 4
    addCorner(bar, 0, true)
    bar.Parent = parent
    return bar
end

-- Build crisp vector chevron for D-Pad (zero font dependency across all devices)
local function buildChevronIcon(parent, dir)
    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.Size = UDim2.new(1, 0, 1, 0)
    holder.ZIndex = 4
    holder.Parent = parent

    local bars = {}
    if dir == "UP" then
        bars[1] = createVectorBar(holder, 6, 2, -2, 0, -45)
        bars[2] = createVectorBar(holder, 6, 2, 2, 0, 45)
    elseif dir == "DOWN" then
        bars[1] = createVectorBar(holder, 6, 2, -2, 0, 45)
        bars[2] = createVectorBar(holder, 6, 2, 2, 0, -45)
    elseif dir == "LEFT" then
        bars[1] = createVectorBar(holder, 6, 2, 0, -2, -45)
        bars[2] = createVectorBar(holder, 6, 2, 0, 2, 45)
    elseif dir == "RIGHT" then
        bars[1] = createVectorBar(holder, 6, 2, 0, -2, 45)
        bars[2] = createVectorBar(holder, 6, 2, 0, 2, -45)
    end

    return {
        container = holder,
        bars = bars,
        strokes = {},
    }
end

-- Build crisp vector PlayStation face symbols (zero Unicode glyph issues on Android/iOS)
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
        bars[1] = createVectorBar(holder, 11, 2, 0, 0, 45)
        bars[2] = createVectorBar(holder, 11, 2, 0, 0, -45)
    elseif shape == "CIRCLE" then
        local ring = Instance.new("Frame")
        ring.AnchorPoint = Vector2.new(0.5, 0.5)
        ring.Position = UDim2.new(0.5, 0, 0.5, 0)
        ring.Size = UDim2.new(0, 10, 0, 10)
        ring.BackgroundTransparency = 1
        ring.ZIndex = 4
        addCorner(ring, 0, true)
        strokes[1] = addStroke(ring, THEME.BtnIdleText, 1.8)
        ring.Parent = holder
    elseif shape == "SQUARE" then
        local box = Instance.new("Frame")
        box.AnchorPoint = Vector2.new(0.5, 0.5)
        box.Position = UDim2.new(0.5, 0, 0.5, 0)
        box.Size = UDim2.new(0, 9, 0, 9)
        box.BackgroundTransparency = 1
        box.ZIndex = 4
        addCorner(box, 1, false)
        strokes[1] = addStroke(box, THEME.BtnIdleText, 1.8)
        box.Parent = holder
    elseif shape == "TRIANGLE" then
        bars[1] = createVectorBar(holder, 10, 2, 0, 3, 0)
        bars[2] = createVectorBar(holder, 9, 2, -2, -1, -60)
        bars[3] = createVectorBar(holder, 9, 2, 2, -1, 60)
    end

    return {
        container = holder,
        bars = bars,
        strokes = strokes,
    }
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

-- State
local connections = {}
local destroyed = false
local currentLayout = CONFIG.DEFAULT_LAYOUT
local currentScaleIndex = CONFIG.DEFAULT_SCALE_INDEX
local isLocked = false
local isMinimized = false
local activeGamepad = nil
local connectedPads = {}

local elapsed = 0
local isAnimating = false
local readoutDirty = true
local panelGlowAlpha = 0

-- Widget registries
local buttonWidgets = {} -- [Enum.KeyCode] = widget table
local triggerWidgets = {} -- [Enum.KeyCode] = trigger widget table
local stickWidgets = {} -- [Enum.KeyCode] = stick widget table
local faceWidgets = {} -- list of face widgets with PS icons

-- Build Root ScreenGui
local screenGui = Instance.new("ScreenGui")
screenGui.Name = CONFIG.GUI_NAME
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 999999
screenGui.IgnoreGuiInset = false

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.new(0, CONFIG.BASE_WIDTH, 0, CONFIG.BASE_HEIGHT)
mainFrame.Position = UDim2.new(0, 20, 0, 14)
mainFrame.BackgroundColor3 = THEME.PanelBg
mainFrame.BackgroundTransparency = CONFIG.PANEL_TRANSPARENCY
mainFrame.BorderSizePixel = 0
mainFrame.Active = true
mainFrame.Parent = screenGui

local uiScale = Instance.new("UIScale")
uiScale.Scale = CONFIG.SCALES[currentScaleIndex]
uiScale.Parent = mainFrame

addCorner(mainFrame, 13, false)
local mainStroke = addStroke(mainFrame, THEME.PanelStroke, 1.3)

-- Header Bar
local headerBar = Instance.new("Frame")
headerBar.Name = "HeaderBar"
headerBar.Size = UDim2.new(1, 0, 0, 28)
headerBar.BackgroundTransparency = 1
headerBar.Parent = mainFrame

local statusDot = Instance.new("Frame")
statusDot.Name = "StatusDot"
statusDot.AnchorPoint = Vector2.new(0, 0.5)
statusDot.Position = UDim2.new(0, 11, 0.5, 0)
statusDot.Size = UDim2.new(0, 7, 0, 7)
statusDot.BackgroundColor3 = THEME.DotDisconnected
statusDot.BorderSizePixel = 0
addCorner(statusDot, 0, true)
statusDot.Parent = headerBar

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "TitleLabel"
titleLabel.BackgroundTransparency = 1
titleLabel.Position = UDim2.new(0, 23, 0, 0)
titleLabel.Size = UDim2.new(0, 126, 1, 0)
titleLabel.Font = FONT_BOLD
titleLabel.TextSize = 10
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
titleLabel.TextColor3 = THEME.TitleText
titleLabel.Text = "CONTROLLER"
titleLabel.Parent = headerBar

local function makeHeaderBtn(name, text, width, rightOffset, isClose)
    local btn = Instance.new("TextButton")
    btn.Name = name
    btn.AnchorPoint = Vector2.new(1, 0.5)
    btn.Position = UDim2.new(1, rightOffset, 0.5, 0)
    btn.Size = UDim2.new(0, width, 0, 18)
    btn.AutoButtonColor = false
    btn.BackgroundColor3 = isClose and THEME.CloseBg or THEME.HeaderBtnBg
    btn.BorderSizePixel = 0
    btn.Font = FONT_BOLD
    btn.TextSize = 9
    btn.TextColor3 = isClose and THEME.CloseText or THEME.HeaderBtnText
    btn.Text = text
    btn.ZIndex = 5
    addCorner(btn, 5, false)
    local stroke = addStroke(btn, isClose and THEME.CloseStroke or THEME.HeaderBtnStroke, 1)
    btn.Parent = headerBar
    return btn, stroke
end

local closeBtn = makeHeaderBtn("CloseBtn", "X", 18, -8, true)
local minBtn = makeHeaderBtn("MinBtn", "-", 18, -30, false)
local lockBtn, lockStroke = makeHeaderBtn("LockBtn", "DRAG", 32, -52, false)
local scaleBtn = makeHeaderBtn("ScaleBtn", CONFIG.SCALE_LABELS[currentScaleIndex], 30, -88, false)
local layoutBtn = makeHeaderBtn("LayoutBtn", currentLayout, 34, -122, false)

local divider = Instance.new("Frame")
divider.Name = "Divider"
divider.Position = UDim2.new(0, 10, 0, 28)
divider.Size = UDim2.new(1, -20, 0, 1)
divider.BackgroundColor3 = THEME.Divider
divider.BorderSizePixel = 0
divider.Parent = mainFrame

-- Body Container
local body = Instance.new("Frame")
body.Name = "Body"
body.Position = UDim2.new(0, 0, 0, 29)
body.Size = UDim2.new(1, 0, 1, -29)
body.BackgroundTransparency = 1
body.Parent = mainFrame

-- Button factory (digital buttons, bumpers, menu, D-Pad, face buttons)
local function createPadButton(keyCode, x, y, w, h, radius, isPill, opts)
    opts = opts or {}
    local frame = Instance.new("Frame")
    frame.Name = keyCode.Name
    frame.Position = UDim2.new(0, x, 0, y)
    frame.Size = UDim2.new(0, w, 0, h)
    frame.BackgroundColor3 = THEME.BtnIdleBg
    frame.BorderSizePixel = 0
    frame.ZIndex = 2
    addCorner(frame, radius or 6, isPill)
    local stroke = addStroke(frame, THEME.BtnIdleStroke, 1.2)
    frame.Parent = body

    local label = nil
    if not opts.noText then
        local txt = DISPLAY_NAMES[currentLayout][keyCode].btn
        label = createText(frame, txt, opts.textSize or 10, FONT_BOLD, THEME.BtnIdleText, 3)
    end

    local icon = nil
    if opts.chevronDir then
        icon = buildChevronIcon(frame, opts.chevronDir)
    end

    local psIcon = nil
    if opts.psShape then
        psIcon = buildPSIcon(frame, opts.psShape)
    end

    -- Spatial phase across controller width for smooth horizontal rainbow wave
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

-- Analog Trigger factory (L2 / R2 with pressure gauge fill)
local function createTriggerButton(keyCode, x, y, w, h)
    local frame = Instance.new("Frame")
    frame.Name = keyCode.Name
    frame.Position = UDim2.new(0, x, 0, y)
    frame.Size = UDim2.new(0, w, 0, h)
    frame.BackgroundColor3 = THEME.BtnIdleBg
    frame.BorderSizePixel = 0
    frame.ClipsDescendants = true
    frame.ZIndex = 2
    addCorner(frame, 6, false)
    local stroke = addStroke(frame, THEME.BtnIdleStroke, 1.2)
    frame.Parent = body

    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.AnchorPoint = Vector2.new(0, 1)
    fill.Position = UDim2.new(0, 0, 1, 0)
    fill.Size = UDim2.new(1, 0, 0, 0)
    fill.BackgroundColor3 = THEME.BtnIdleBg
    fill.BackgroundTransparency = 0.08
    fill.BorderSizePixel = 0
    fill.ZIndex = 2
    fill.Parent = frame

    local txt = DISPLAY_NAMES[currentLayout][keyCode].btn
    local label = createText(frame, txt, 10, FONT_BOLD, THEME.BtnIdleText, 3)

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
        lastPct = 0,
        alpha = 0,
    }

    triggerWidgets[keyCode] = widget
    return widget
end

-- Analog Thumbstick factory (Thumbstick1/2 + L3/R3 click)
local function createThumbstick(stickKey, clickKey, x, y, size)
    local well = Instance.new("Frame")
    well.Name = stickKey.Name
    well.Position = UDim2.new(0, x, 0, y)
    well.Size = UDim2.new(0, size, 0, size)
    well.BackgroundColor3 = THEME.StickWellBg
    well.BorderSizePixel = 0
    well.ZIndex = 2
    addCorner(well, 0, true)
    local wellStroke = addStroke(well, THEME.StickWellStroke, 1.3)
    well.Parent = body

    -- Subtle inner crosshair
    local hLine = Instance.new("Frame")
    hLine.AnchorPoint = Vector2.new(0.5, 0.5)
    hLine.Position = UDim2.new(0.5, 0, 0.5, 0)
    hLine.Size = UDim2.new(0, size - 14, 0, 1)
    hLine.BackgroundColor3 = THEME.StickWellLine
    hLine.BorderSizePixel = 0
    hLine.ZIndex = 2
    hLine.Parent = well

    local vLine = Instance.new("Frame")
    vLine.AnchorPoint = Vector2.new(0.5, 0.5)
    vLine.Position = UDim2.new(0.5, 0, 0.5, 0)
    vLine.Size = UDim2.new(0, 1, 0, size - 14)
    vLine.BackgroundColor3 = THEME.StickWellLine
    vLine.BorderSizePixel = 0
    vLine.ZIndex = 2
    vLine.Parent = well

    local knob = Instance.new("Frame")
    knob.Name = "Knob"
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new(0.5, 0, 0.5, 0)
    knob.Size = UDim2.new(0, 24, 0, 24)
    knob.BackgroundColor3 = THEME.StickKnobBg
    knob.BorderSizePixel = 0
    knob.ZIndex = 4
    addCorner(knob, 0, true)
    local knobStroke = addStroke(knob, THEME.StickKnobStroke, 1.3)
    knob.Parent = well

    local baseText = DISPLAY_NAMES[currentLayout][stickKey].btn
    local clickText = DISPLAY_NAMES[currentLayout][clickKey].btn
    local label = createText(knob, baseText, 9, FONT_BOLD, THEME.BtnIdleText, 5)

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
        maxRadius = 11,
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

-- === BUILD CONTROLLER LAYOUT ===

-- 1. Shoulders (L2, L1, R1, R2)
createTriggerButton(Enum.KeyCode.ButtonL2, 14, 6, 58, 21)
createPadButton(Enum.KeyCode.ButtonL1, 77, 7, 48, 19, 6, false, { textSize = 10 })
createPadButton(Enum.KeyCode.ButtonR1, 183, 7, 48, 19, 6, false, { textSize = 10 })
createTriggerButton(Enum.KeyCode.ButtonR2, 236, 6, 58, 21)

-- 2. Center Menu Buttons (Select / Start)
createPadButton(Enum.KeyCode.ButtonSelect, 127, 35, 24, 14, 0, true, { textSize = 8 })
createPadButton(Enum.KeyCode.ButtonStart, 157, 35, 24, 14, 0, true, { textSize = 8 })

-- 3. D-Pad Cross (center hub + 4 directional keys)
local dpadHub = Instance.new("Frame")
dpadHub.Name = "DPadHub"
dpadHub.Position = UDim2.new(0, 37, 0, 60)
dpadHub.Size = UDim2.new(0, 20, 0, 20)
dpadHub.BackgroundColor3 = THEME.DpadCenterBg
dpadHub.BorderSizePixel = 0
dpadHub.ZIndex = 1
dpadHub.Parent = body

createPadButton(Enum.KeyCode.DPadUp,    37, 40, 20, 20, 5, false, { noText = true, chevronDir = "UP" })
createPadButton(Enum.KeyCode.DPadDown,  37, 80, 20, 20, 5, false, { noText = true, chevronDir = "DOWN" })
createPadButton(Enum.KeyCode.DPadLeft,  17, 60, 20, 20, 5, false, { noText = true, chevronDir = "LEFT" })
createPadButton(Enum.KeyCode.DPadRight, 57, 60, 20, 20, 5, false, { noText = true, chevronDir = "RIGHT" })

-- 4. Analog Sticks (Left & Right, symmetrical)
createThumbstick(Enum.KeyCode.Thumbstick1, Enum.KeyCode.ButtonL3, 92, 55, 50)
createThumbstick(Enum.KeyCode.Thumbstick2, Enum.KeyCode.ButtonR3, 166, 55, 50)

-- 5. Face Buttons Diamond (Y / X / B / A or PS Shapes)
createPadButton(Enum.KeyCode.ButtonY, 250, 38, 22, 22, 0, true, { textSize = 10, psShape = "TRIANGLE" })
createPadButton(Enum.KeyCode.ButtonA, 250, 80, 22, 22, 0, true, { textSize = 10, psShape = "CROSS" })
createPadButton(Enum.KeyCode.ButtonX, 229, 59, 22, 22, 0, true, { textSize = 10, psShape = "SQUARE" })
createPadButton(Enum.KeyCode.ButtonB, 271, 59, 22, 22, 0, true, { textSize = 10, psShape = "CIRCLE" })

-- 6. Bottom Live Input Readout Pill
local readoutFrame = Instance.new("Frame")
readoutFrame.Name = "ReadoutFrame"
readoutFrame.Position = UDim2.new(0, 12, 0, 116)
readoutFrame.Size = UDim2.new(1, -24, 0, 23)
readoutFrame.BackgroundColor3 = THEME.ReadoutBg
readoutFrame.BorderSizePixel = 0
readoutFrame.ZIndex = 2
addCorner(readoutFrame, 7, false)
local readoutStroke = addStroke(readoutFrame, THEME.ReadoutStroke, 1.1)
readoutFrame.Parent = body

local readoutLabel = Instance.new("TextLabel")
readoutLabel.Name = "ReadoutLabel"
readoutLabel.BackgroundTransparency = 1
readoutLabel.Position = UDim2.new(0, 8, 0, 0)
readoutLabel.Size = UDim2.new(1, -16, 1, 0)
readoutLabel.Font = FONT_BOLD
readoutLabel.TextSize = 10
readoutLabel.TextColor3 = THEME.ReadoutIdle
readoutLabel.TextTruncate = Enum.TextTruncate.AtEnd
readoutLabel.Text = "READY  |  PRESS CONTROLLER"
readoutLabel.ZIndex = 3
readoutLabel.Parent = readoutFrame

-- === LAYOUT, VIEWPORT CLAMP & HEADER UPDATES ===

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
    local usableW = math.max(100, vp.X - topInset.X - bottomInset.X)
    local usableH = math.max(100, vp.Y - topInset.Y - bottomInset.Y)
    return usableW, usableH
end

local function getRenderedSize()
    local scale = CONFIG.SCALES[currentScaleIndex]
    local h = isMinimized and CONFIG.MINIMIZED_HEIGHT or CONFIG.BASE_HEIGHT
    return CONFIG.BASE_WIDTH * scale, h * scale
end

local function clampPosition(x, y)
    local usableW, usableH = getUsableViewport()
    local w, h = getRenderedSize()
    local pad = CONFIG.EDGE_PADDING
    local maxX = math.max(pad, usableW - w - pad)
    local maxY = math.max(pad, usableH - h - pad)
    return math.clamp(math.floor(x + 0.5), pad, maxX), math.clamp(math.floor(y + 0.5), pad, maxY)
end

local function setClampedPosition(x, y)
    local cx, cy = clampPosition(x, y)
    mainFrame.Position = UDim2.new(0, cx, 0, cy)
end

local function placeDefaultPosition()
    local usableW = getUsableViewport()
    local w = getRenderedSize()
    setClampedPosition((usableW - w) * 0.5, 12)
end

local function applyLayoutLabels()
    local names = DISPLAY_NAMES[currentLayout]
    layoutBtn.Text = currentLayout

    for keyCode, w in pairs(buttonWidgets) do
        if w.label then
            w.label.Text = names[keyCode].btn
        end
    end
    for keyCode, w in pairs(triggerWidgets) do
        w.label.Text = names[keyCode].btn
    end
    for i = 1, #faceWidgets do
        local fw = faceWidgets[i]
        local isPS = (currentLayout == "PS")
        if fw.label then
            fw.label.Visible = not isPS
        end
        if fw.psIcon then
            fw.psIcon.container.Visible = isPS
        end
    end
    readoutDirty = true
end

local function hasAnyConnectedGamepad()
    for _ in pairs(connectedPads) do
        return true
    end
    return false
end

local cachedActiveText = nil

local function updateConnectionHeader()
    local showLiveInHeader = isMinimized and (cachedActiveText ~= nil)
    if activeGamepad and GAMEPAD_SLOTS[activeGamepad] then
        if not showLiveInHeader then
            titleLabel.Text = "CONTROLLER  P" .. tostring(GAMEPAD_SLOTS[activeGamepad])
            titleLabel.TextColor3 = THEME.TitleText
        end
        if panelGlowAlpha <= 0.01 then
            statusDot.BackgroundColor3 = THEME.DotConnected
        end
    else
        if not showLiveInHeader then
            titleLabel.Text = "CONTROLLER"
            titleLabel.TextColor3 = THEME.TitleText
        end
        if panelGlowAlpha <= 0.01 then
            statusDot.BackgroundColor3 = THEME.DotDisconnected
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
    local knobSize = sw.clicked and 26 or 24
    sw.knob.Size = UDim2.new(0, knobSize, 0, knobSize)
    sw.label.Text = sw.clicked and sw.clickText or sw.baseText
end

local function buildActiveReadoutText()
    local names = DISPLAY_NAMES[currentLayout]
    local parts = {}
    local count = 0

    for i = 1, #READOUT_ORDER do
        local key = READOUT_ORDER[i]
        local tw = triggerWidgets[key]
        if tw then
            local active = tw.digitalDown or (tw.analogValue > CONFIG.TRIGGER_THRESHOLD)
            if active then
                count = count + 1
                local pct = math.floor(math.clamp(tw.analogValue, 0, 1) * 100 + 0.5)
                if pct > 0 and pct < 100 then
                    parts[count] = names[key].read .. " " .. tostring(pct) .. "%"
                else
                    parts[count] = names[key].read
                end
            end
        else
            local bw = buttonWidgets[key]
            if bw and bw.pressed then
                count = count + 1
                parts[count] = names[key].read
            else
                local sw = stickWidgets[key]
                if sw and sw.active then
                    count = count + 1
                    parts[count] = names[key].read
                elseif key == Enum.KeyCode.ButtonL3 then
                    local ls = stickWidgets[Enum.KeyCode.Thumbstick1]
                    if ls and ls.clicked then
                        count = count + 1
                        parts[count] = names[key].read
                    end
                elseif key == Enum.KeyCode.ButtonR3 then
                    local rs = stickWidgets[Enum.KeyCode.Thumbstick2]
                    if rs and rs.clicked then
                        count = count + 1
                        parts[count] = names[key].read
                    end
                end
            end
        end
    end

    if count == 0 then
        return nil
    end
    return table.concat(parts, " + ")
end

local function resetAllInputs()
    for _, bw in pairs(buttonWidgets) do
        bw.pressed = false
    end
    for _, tw in pairs(triggerWidgets) do
        tw.digitalDown = false
        tw.analogValue = 0
        tw.lastPct = 0
    end
    for _, sw in pairs(stickWidgets) do
        sw.rawX = 0
        sw.rawY = 0
        sw.active = false
        sw.clicked = false
        updateStickKnobTransform(sw)
    end
    readoutDirty = true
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
        updateConnectionHeader()
    end
    return true
end

local function handleGamepadInput(input, isEnd)
    if not ensureActiveGamepad(input.UserInputType) then
        return
    end

    local keyCode = input.KeyCode

    -- 1. Triggers (L2 / R2 - supports both analog Position.Z and digital press)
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
        local pct = math.floor(tw.analogValue * 100 + 0.5)
        if pct ~= tw.lastPct or isEnd or input.UserInputState == Enum.UserInputState.Begin then
            tw.lastPct = pct
            readoutDirty = true
        end
        if tw.digitalDown or tw.analogValue > CONFIG.TRIGGER_THRESHOLD then
            tw.alpha = 1
        end
        isAnimating = true
        return
    end

    -- 2. Analog Thumbsticks (Thumbstick1 / Thumbstick2)
    local sw = stickWidgets[keyCode]
    if sw then
        local wasActive = sw.active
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
        if wasActive ~= sw.active then
            readoutDirty = true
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
                readoutDirty = true
                isAnimating = true
            end
        end
        return
    end

    -- 4. Standard Digital Buttons (A/B/X/Y, LB/RB, D-Pad, Select/Start)
    local bw = buttonWidgets[keyCode]
    if bw then
        local nowPressed = not isEnd
        if bw.pressed ~= nowPressed then
            bw.pressed = nowPressed
            if nowPressed then
                bw.alpha = 1
            end
            readoutDirty = true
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

local headerButtons = { closeBtn, minBtn, lockBtn, scaleBtn, layoutBtn }

local function isOverHeaderButton(pos)
    for i = 1, #headerButtons do
        local b = headerButtons[i]
        local ap = b.AbsolutePosition
        local as = b.AbsoluteSize
        if pos.X >= ap.X and pos.X <= (ap.X + as.X) and pos.Y >= ap.Y and pos.Y <= (ap.Y + as.Y) then
            return true
        end
    end
    return false
end

for i = 1, #headerButtons do
    connect(headerButtons[i].InputBegan, function()
        endDrag()
    end)
end

connect(mainFrame.InputBegan, function(input)
    if isLocked then
        return
    end
    local ut = input.UserInputType
    if ut == Enum.UserInputType.MouseButton1 or ut == Enum.UserInputType.Touch then
        if isOverHeaderButton(input.Position) then
            return
        end
        dragging = true
        dragInputObj = input
        dragStartPos = Vector2.new(input.Position.X, input.Position.Y)
        frameStartPos = Vector2.new(mainFrame.Position.X.Offset, mainFrame.Position.Y.Offset)
    end
end)

connect(UserInputService.InputBegan, function(input, _gameProcessed)
    -- Intentionally ignore gameProcessed for gamepad inputs so every physical press displays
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
        updateConnectionHeader()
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
        updateConnectionHeader()
    end
end)

connect(UserInputService.WindowFocusReleased, function()
    endDrag()
    resetAllInputs()
end)

-- Keep clamped when screen resizes or mobile rotates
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

-- === HEADER BUTTON INTERACTIONS ===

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

connect(layoutBtn.Activated, function()
    currentLayout = (currentLayout == "XBOX") and "PS" or "XBOX"
    applyLayoutLabels()
    isAnimating = true
end)

connect(scaleBtn.Activated, function()
    currentScaleIndex = (currentScaleIndex % #CONFIG.SCALES) + 1
    local newScale = CONFIG.SCALES[currentScaleIndex]
    uiScale.Scale = newScale
    scaleBtn.Text = CONFIG.SCALE_LABELS[currentScaleIndex]
    setClampedPosition(mainFrame.Position.X.Offset, mainFrame.Position.Y.Offset)
end)

connect(lockBtn.Activated, function()
    isLocked = not isLocked
    if isLocked then
        endDrag()
        mainFrame.Active = false
        lockBtn.Text = "LOCK"
        lockBtn.BackgroundColor3 = THEME.HeaderBtnLockBg
        lockBtn.TextColor3 = THEME.HeaderBtnLock
        lockStroke.Color = THEME.HeaderBtnLock
    else
        mainFrame.Active = true
        lockBtn.Text = "DRAG"
        lockBtn.BackgroundColor3 = THEME.HeaderBtnBg
        lockBtn.TextColor3 = THEME.HeaderBtnText
        lockStroke.Color = THEME.HeaderBtnStroke
    end
end)

connect(minBtn.Activated, function()
    isMinimized = not isMinimized
    body.Visible = not isMinimized
    divider.Visible = not isMinimized
    minBtn.Text = isMinimized and "+" or "-"
    mainFrame.Size = UDim2.new(
        0,
        CONFIG.BASE_WIDTH,
        0,
        isMinimized and CONFIG.MINIMIZED_HEIGHT or CONFIG.BASE_HEIGHT
    )
    setClampedPosition(mainFrame.Position.X.Offset, mainFrame.Position.Y.Offset)
    updateConnectionHeader()
    readoutDirty = true
    isAnimating = true
end)

connect(closeBtn.Activated, function()
    destroyAll()
end)

connect(screenGui.AncestryChanged, function(_, parent)
    if not parent then
        destroyAll()
    end
end)

-- === SINGLE LIGHTWEIGHT RGB RENDER LOOP (0 CPU WHEN IDLE) ===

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
            local rgbFill = Color3.fromHSV(hue, 0.88, 0.96)
            local rgbStroke = Color3.fromHSV((hue + 0.06) % 1, 0.72, 1.0)

            bw.frame.BackgroundColor3 = THEME.BtnIdleBg:Lerp(rgbFill, a)
            bw.stroke.Color = THEME.BtnIdleStroke:Lerp(rgbStroke, a)
            bw.stroke.Thickness = 1.2 + 0.7 * a

            local fg = THEME.BtnIdleText:Lerp(THEME.BtnActiveText, a)
            if bw.label then
                bw.label.TextColor3 = fg
                bw.label.TextStrokeTransparency = 0.85 - 0.55 * a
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
            local rgbFill = Color3.fromHSV(hue, 0.88, 0.96)
            local rgbStroke = Color3.fromHSV((hue + 0.06) % 1, 0.72, 1.0)

            tw.fill.Size = UDim2.new(1, 0, math.clamp(tw.displayFill, 0, 1), 0)
            tw.fill.BackgroundColor3 = THEME.BtnIdleBg:Lerp(rgbFill, a)
            tw.stroke.Color = THEME.BtnIdleStroke:Lerp(rgbStroke, a)
            tw.stroke.Thickness = 1.2 + 0.7 * a
            tw.label.TextColor3 = THEME.BtnIdleText:Lerp(THEME.BtnActiveText, a)
            tw.label.TextStrokeTransparency = 0.85 - 0.55 * a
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
            local rgbFill = Color3.fromHSV(hue, 0.88, 0.96)
            local rgbStroke = Color3.fromHSV((hue + 0.06) % 1, 0.72, 1.0)

            sw.knob.BackgroundColor3 = THEME.StickKnobBg:Lerp(rgbFill, a)
            sw.knobStroke.Color = THEME.StickKnobStroke:Lerp(rgbStroke, a)
            sw.knobStroke.Thickness = 1.3 + 0.7 * a
            sw.wellStroke.Color = THEME.StickWellStroke:Lerp(rgbStroke, a * 0.85)
            sw.wellStroke.Thickness = 1.3 + 0.5 * a
            sw.label.TextColor3 = THEME.BtnIdleText:Lerp(THEME.BtnActiveText, a)
            sw.label.TextStrokeTransparency = 0.85 - 0.55 * a
        end
    end

    -- 4. Subtle Synchronized RGB Rim Glow on Main Panel, Status Dot & Live Readout
    if anyActive then
        panelGlowAlpha = math.min(1, panelGlowAlpha + safeDt * 12)
        anyAnimating = true
    elseif panelGlowAlpha > 0 then
        panelGlowAlpha = math.max(0, panelGlowAlpha - fadeStep)
        if panelGlowAlpha > 0 then
            anyAnimating = true
        end
    end

    local masterRgb = Color3.fromHSV(elapsed, 0.85, 1.0)
    local softRgb = Color3.fromHSV((elapsed + 0.1) % 1, 0.78, 1.0)

    mainStroke.Color = THEME.PanelStroke:Lerp(masterRgb, panelGlowAlpha * 0.75)
    readoutStroke.Color = THEME.ReadoutStroke:Lerp(softRgb, panelGlowAlpha * 0.85)

    local idleDot = hasAnyConnectedGamepad() and THEME.DotConnected or THEME.DotDisconnected
    statusDot.BackgroundColor3 = idleDot:Lerp(masterRgb, panelGlowAlpha)

    if readoutDirty then
        readoutDirty = false
        cachedActiveText = buildActiveReadoutText()
        if cachedActiveText then
            readoutLabel.Text = cachedActiveText
            if isMinimized then
                titleLabel.Text = cachedActiveText
            end
        else
            readoutLabel.Text = "READY  |  PRESS CONTROLLER"
            if isMinimized then
                updateConnectionHeader()
            end
        end
    end

    if cachedActiveText then
        local textRgb = Color3.fromHSV(elapsed, 0.65, 1.0)
        readoutLabel.TextColor3 = THEME.ReadoutIdle:Lerp(textRgb, math.max(0.25, panelGlowAlpha))
        if isMinimized then
            titleLabel.TextColor3 = textRgb
        end
    else
        readoutLabel.TextColor3 = THEME.ReadoutIdle
        if isMinimized then
            titleLabel.TextColor3 = THEME.TitleText
        end
    end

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
updateConnectionHeader()
screenGui.Parent = guiParent
placeDefaultPosition()

-- Sync initial state in case a button/stick is already held on load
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
