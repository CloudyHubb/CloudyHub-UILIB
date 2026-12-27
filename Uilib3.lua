local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local Library = {}
Library.Flags = {}
Library.Windows = {}

local function normalizeOptions(input, aliases)
    local options = {}
    if type(input) == "string" then
        options.Name = input
    elseif type(input) == "table" then
        for key, value in pairs(input) do
            options[key] = value
        end
    end
    for alias, canonical in pairs(aliases or {}) do
        if options[canonical] == nil and options[alias] ~= nil then
            options[canonical] = options[alias]
        end
    end
    if options.Range then
        options.Min = options.Min or options.Range[1]
        options.Max = options.Max or options.Range[2]
    end
    return options
end

local attachElementMethods

local function registerElement(tab, options, api, frame, elementType, callbackKey)
    api._type = elementType
    api._frame = frame
    api._listeners = api._listeners or {}
    local window = tab and tab.Window
    if options.Flag then
        Library.Flags[options.Flag] = api
        if window then
            window.Flags[options.Flag] = api
            callbackKey = callbackKey or "Callback"
            local originalCallback = options[callbackKey]
            options[callbackKey] = function(...)
                if type(originalCallback) == "function" then
                    originalCallback(...)
                end
                window:_autoSave()
                if string.sub(options.Flag, 1, 6) == "Cloudy" then
                    window:_saveInterface()
                end
            end
        end
    end
    function api:Destroy()
        if api._destroyed then
            return
        end
        api._destroyed = true
        for _, disconnect in ipairs(api._listeners) do
            disconnect()
        end
        api._listeners = {}
        if options.Flag then
            if Library.Flags[options.Flag] == api then
                Library.Flags[options.Flag] = nil
            end
            if window and window.Flags[options.Flag] == api then
                window.Flags[options.Flag] = nil
            end
        end
        if window then
            window._controlsDirty = true
        end
        if frame then
            frame:Destroy()
        end
    end
    if frame then
        attachElementMethods(api, frame, options)
        if window then
            table.insert(window._searchIndex, {Tab = tab, Frame = frame, Api = api})
        end
        if window and options.Tooltip then
            window:_bindTooltip(frame, options.Tooltip)
        end
    end
    return api
end

local function rgb(red, green, blue)
    return Color3.fromRGB(red, green, blue)
end

local THEMES = {
    Frost = {
        Background = rgb(240, 241, 244),
        Card = rgb(255, 255, 254),
        CardShade = rgb(236, 238, 242),
        AccentSoft = rgb(128, 133, 146),
        Surface = rgb(230, 232, 237),
        Track = rgb(204, 207, 214),
        Stroke = rgb(211, 214, 221),
        StrokeHover = rgb(142, 147, 158),
        Accent = rgb(62, 66, 76),
        AccentText = rgb(38, 41, 49),
        OnAccent = rgb(254, 254, 255),
        Text = rgb(22, 24, 30),
        Muted = rgb(100, 105, 116),
        Glow = rgb(176, 181, 194),
        Shadow = rgb(28, 30, 38),
        SkyTop = rgb(221, 224, 230),
        SkyMiddle = rgb(242, 243, 246),
        SkyBottom = rgb(250, 250, 252),
        Edge = rgb(253, 254, 254),
        Knob = rgb(255, 254, 255),
        Warning = rgb(184, 120, 32),
        Success = rgb(40, 138, 96),
        Error = rgb(196, 58, 74)
    },
    Onyx = {
        Background = rgb(12, 12, 15),
        Card = rgb(38, 38, 45),
        CardShade = rgb(24, 24, 29),
        AccentSoft = rgb(240, 240, 246),
        Surface = rgb(47, 47, 55),
        Track = rgb(64, 64, 74),
        Stroke = rgb(66, 66, 77),
        StrokeHover = rgb(132, 132, 148),
        Accent = rgb(196, 198, 208),
        AccentText = rgb(226, 228, 236),
        OnAccent = rgb(14, 14, 18),
        Text = rgb(238, 238, 244),
        Muted = rgb(150, 150, 164),
        Glow = rgb(110, 112, 128),
        Shadow = rgb(2, 2, 4),
        SkyTop = rgb(30, 30, 37),
        SkyMiddle = rgb(17, 17, 22),
        SkyBottom = rgb(9, 9, 12),
        Edge = rgb(140, 140, 158),
        Knob = rgb(20, 20, 25),
        Warning = rgb(222, 160, 66),
        Success = rgb(70, 184, 132),
        Error = rgb(232, 84, 100)
    },
    Crimson = {
        Background = rgb(11, 8, 10),
        Card = rgb(36, 26, 31),
        CardShade = rgb(22, 15, 19),
        AccentSoft = rgb(222, 60, 88),
        Surface = rgb(46, 32, 38),
        Track = rgb(66, 46, 54),
        Stroke = rgb(70, 46, 56),
        StrokeHover = rgb(150, 62, 82),
        Accent = rgb(170, 24, 54),
        AccentText = rgb(240, 104, 128),
        OnAccent = rgb(255, 240, 242),
        Text = rgb(240, 232, 235),
        Muted = rgb(166, 142, 150),
        Glow = rgb(150, 30, 58),
        Shadow = rgb(4, 1, 2),
        SkyTop = rgb(38, 18, 26),
        SkyMiddle = rgb(17, 10, 14),
        SkyBottom = rgb(8, 5, 7),
        Edge = rgb(142, 74, 92),
        Knob = rgb(248, 226, 230),
        Warning = rgb(224, 156, 60),
        Success = rgb(90, 176, 128),
        Error = rgb(246, 70, 86)
    },
    Sakura = {
        Background = rgb(253, 238, 244),
        Card = rgb(255, 250, 252),
        CardShade = rgb(252, 232, 241),
        AccentSoft = rgb(255, 156, 190),
        Surface = rgb(250, 224, 235),
        Track = rgb(240, 200, 216),
        Stroke = rgb(244, 208, 224),
        StrokeHover = rgb(226, 130, 170),
        Accent = rgb(224, 78, 134),
        AccentText = rgb(182, 44, 100),
        OnAccent = rgb(255, 248, 251),
        Text = rgb(82, 34, 58),
        Muted = rgb(146, 96, 120),
        Glow = rgb(255, 178, 208),
        Shadow = rgb(130, 54, 90),
        SkyTop = rgb(252, 214, 230),
        SkyMiddle = rgb(254, 234, 242),
        SkyBottom = rgb(255, 246, 249),
        Edge = rgb(255, 253, 254),
        Knob = rgb(255, 251, 253),
        Warning = rgb(204, 124, 40),
        Success = rgb(54, 150, 110),
        Error = rgb(208, 50, 80)
    },
    Blossom = {
        Background = rgb(251, 242, 236),
        Card = rgb(255, 252, 249),
        CardShade = rgb(250, 238, 231),
        AccentSoft = rgb(244, 150, 160),
        Surface = rgb(247, 230, 222),
        Track = rgb(232, 208, 198),
        Stroke = rgb(238, 214, 204),
        StrokeHover = rgb(196, 126, 112),
        Accent = rgb(190, 82, 100),
        AccentText = rgb(148, 56, 74),
        OnAccent = rgb(255, 249, 247),
        Text = rgb(72, 42, 40),
        Muted = rgb(134, 104, 98),
        Glow = rgb(255, 196, 190),
        Shadow = rgb(112, 66, 56),
        SkyTop = rgb(250, 222, 214),
        SkyMiddle = rgb(253, 240, 232),
        SkyBottom = rgb(255, 249, 243),
        Edge = rgb(255, 253, 251),
        Knob = rgb(255, 252, 250),
        Warning = rgb(200, 128, 44),
        Success = rgb(92, 140, 82),
        Error = rgb(196, 56, 62)
    },
    Bubble = {
        Background = rgb(233, 245, 255),
        Card = rgb(248, 252, 255),
        CardShade = rgb(228, 242, 253),
        AccentSoft = rgb(96, 196, 244),
        Surface = rgb(218, 238, 252),
        Track = rgb(190, 220, 244),
        Stroke = rgb(198, 224, 246),
        StrokeHover = rgb(100, 164, 222),
        Accent = rgb(30, 126, 214),
        AccentText = rgb(16, 94, 170),
        OnAccent = rgb(246, 251, 255),
        Text = rgb(22, 48, 78),
        Muted = rgb(90, 116, 146),
        Glow = rgb(150, 214, 255),
        Shadow = rgb(34, 84, 136),
        SkyTop = rgb(204, 232, 255),
        SkyMiddle = rgb(226, 244, 255),
        SkyBottom = rgb(244, 251, 255),
        Edge = rgb(252, 254, 255),
        Knob = rgb(249, 253, 255),
        Warning = rgb(196, 130, 36),
        Success = rgb(24, 146, 124),
        Error = rgb(208, 58, 88)
    },
    Nature = {
        Background = rgb(236, 245, 232),
        Card = rgb(250, 253, 247),
        CardShade = rgb(232, 242, 226),
        AccentSoft = rgb(110, 180, 104),
        Surface = rgb(224, 238, 218),
        Track = rgb(198, 218, 190),
        Stroke = rgb(206, 224, 198),
        StrokeHover = rgb(112, 152, 100),
        Accent = rgb(58, 128, 70),
        AccentText = rgb(38, 98, 52),
        OnAccent = rgb(247, 253, 244),
        Text = rgb(30, 48, 30),
        Muted = rgb(96, 116, 92),
        Glow = rgb(176, 224, 150),
        Shadow = rgb(40, 70, 36),
        SkyTop = rgb(208, 234, 226),
        SkyMiddle = rgb(230, 243, 224),
        SkyBottom = rgb(245, 250, 236),
        Edge = rgb(253, 255, 250),
        Knob = rgb(250, 254, 247),
        Warning = rgb(188, 132, 30),
        Success = rgb(44, 142, 66),
        Error = rgb(190, 66, 52)
    },
    Chat = {
        Background = rgb(30, 31, 46),
        Card = rgb(44, 46, 66),
        CardShade = rgb(37, 39, 56),
        AccentSoft = rgb(150, 140, 250),
        Surface = rgb(53, 55, 78),
        Track = rgb(70, 73, 100),
        Stroke = rgb(74, 77, 106),
        StrokeHover = rgb(132, 136, 190),
        Accent = rgb(116, 104, 232),
        AccentText = rgb(184, 178, 255),
        OnAccent = rgb(252, 251, 255),
        Text = rgb(236, 237, 248),
        Muted = rgb(158, 162, 190),
        Glow = rgb(112, 100, 214),
        Shadow = rgb(6, 6, 14),
        SkyTop = rgb(40, 40, 66),
        SkyMiddle = rgb(28, 29, 45),
        SkyBottom = rgb(21, 22, 34),
        Edge = rgb(128, 128, 176),
        Knob = rgb(244, 243, 255),
        Warning = rgb(228, 168, 64),
        Success = rgb(62, 178, 128),
        Error = rgb(230, 80, 96)
    }
}

local THEME_NAMES = {"Frost", "Onyx", "Crimson", "Sakura", "Blossom", "Bubble", "Nature", "Chat"}

local Theme = table.clone(THEMES.Frost)
Theme.GlassAlpha = 0.22
Theme.GlassCard = 0.36

Library.Theme = Theme
Library.ThemeName = "Frost"
Library.Assets = {
    Shadow = "rbxassetid://6014261993",
    Glow = "rbxassetid://8992230677",
    Logo = "rbxassetid://105360479023346",
    Grip = "rbxassetid://120997033468887"
}

local Assets = Library.Assets
local iconLibrary
local ICON_SOURCE_URL = "https://raw.githubusercontent.com/Footagesus/Icons/refs/heads/main/lucide/dist/Icons.lua"

Library.CacheFolder = "CloudyHubCache"

local function canUseFiles()
    return type(isfile) == "function" and type(readfile) == "function" and type(writefile) == "function"
end

local function getIconCachePath()
    return Library.CacheFolder .. "/icons.lua"
end

local function loadIconTable(source)
    local success, result = pcall(function()
        return loadstring(source)()
    end)
    if success and type(result) == "table" then
        return result
    end
    return nil, result
end

local function getIconLibrary()
    if iconLibrary ~= nil then
        return iconLibrary
    end
    local result
    if canUseFiles() then
        local readable, cachedSource = pcall(function()
            if isfile(getIconCachePath()) then
                return readfile(getIconCachePath())
            end
            return nil
        end)
        if readable and type(cachedSource) == "string" and string.len(cachedSource) > 0 then
            result = loadIconTable(cachedSource)
        end
    end
    if not result then
        local fetched, source = pcall(function()
            return game:HttpGet(ICON_SOURCE_URL)
        end)
        local failure
        if fetched and type(source) == "string" then
            result, failure = loadIconTable(source)
            if result and canUseFiles() then
                pcall(function()
                    if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(Library.CacheFolder) then
                        makefolder(Library.CacheFolder)
                    end
                    writefile(getIconCachePath(), source)
                end)
            end
        else
            failure = source
        end
        if not result then
            warn("[CloudyHub] lucide icons unavailable: " .. tostring(failure))
        end
    end
    iconLibrary = result or false
    return iconLibrary
end

function Library:ClearIconCache()
    if type(isfile) == "function" and type(delfile) == "function" then
        pcall(function()
            if isfile(getIconCachePath()) then
                delfile(getIconCachePath())
            end
        end)
    end
    iconLibrary = nil
end

local FONT_SOURCES = {
    ValleySans = {
        Regular = "https://raw.githubusercontent.com/HelsinkiTypeStudio/valley-sans/main/fonts/ttf/ValleySans-Regular.ttf",
        Medium = "https://raw.githubusercontent.com/HelsinkiTypeStudio/valley-sans/main/fonts/ttf/ValleySans-Medium.ttf",
        SemiBold = "https://raw.githubusercontent.com/HelsinkiTypeStudio/valley-sans/main/fonts/ttf/ValleySans-SemiBold.ttf"
    }
}

local FONT_WEIGHTS = {
    Regular = {400, Enum.FontWeight.Regular},
    Medium = {500, Enum.FontWeight.Medium},
    SemiBold = {600, Enum.FontWeight.SemiBold},
    Bold = {700, Enum.FontWeight.Bold}
}

local FONT_FAMILY = "rbxasset://fonts/families/BuilderSans.json"

Library.Fonts = {
    Regular = Font.new(FONT_FAMILY, Enum.FontWeight.Regular),
    Medium = Font.new(FONT_FAMILY, Enum.FontWeight.Medium),
    Bold = Font.new(FONT_FAMILY, Enum.FontWeight.SemiBold)
}

local Fonts = Library.Fonts

function Library:LoadFont(options)
    options = normalizeOptions(options, {})
    if type(writefile) ~= "function" or type(isfile) ~= "function" or typeof(getcustomasset) ~= "function" then
        warn("[CloudyHub] custom fonts need writefile, isfile and getcustomasset")
        return false
    end
    local familyName = options.Name or "CustomFont"
    local weights = options.Weights or FONT_SOURCES[familyName]
    if type(weights) ~= "table" then
        warn("[CloudyHub] no font weights for " .. familyName)
        return false
    end
    local folder = options.Folder or "CloudyHubFonts"
    pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(folder) then
            makefolder(folder)
        end
    end)
    local faces = {}
    for weightName, url in pairs(weights) do
        local weightInfo = FONT_WEIGHTS[weightName]
        if weightInfo then
            local path = folder .. "/" .. familyName .. "-" .. weightName .. ".ttf"
            local available = true
            if not isfile(path) then
                available = pcall(function()
                    writefile(path, game:HttpGet(url))
                end)
            end
            if available then
                table.insert(faces, {
                    name = weightName,
                    weight = weightInfo[1],
                    style = "normal",
                    assetId = getcustomasset(path)
                })
            else
                warn("[CloudyHub] could not download " .. weightName .. " weight of " .. familyName)
            end
        end
    end
    if rawlen(faces) == 0 then
        return false
    end
    local manifestPath = folder .. "/" .. familyName .. ".json"
    local written = pcall(function()
        writefile(manifestPath, HttpService:JSONEncode({
            name = familyName,
            faces = faces
        }))
    end)
    if not written then
        return false
    end
    local manifestAsset = getcustomasset(manifestPath)
    local function pickFace(weightName, fallback)
        local weightInfo = FONT_WEIGHTS[weightName]
        if weightInfo and weights[weightName] then
            return Font.new(manifestAsset, weightInfo[2])
        end
        return fallback
    end
    Fonts.Regular = pickFace("Regular", Fonts.Regular)
    Fonts.Medium = pickFace("Medium", pickFace("Regular", Fonts.Medium))
    Fonts.Bold = pickFace("SemiBold", pickFace("Bold", Fonts.Bold))
    return true
end

function Library:PreloadIcons()
    return getIconLibrary() ~= false
end

local function resolveIcon(icon)
    if typeof(icon) == "table" then
        return icon.Image, icon.RectOffset, icon.RectSize
    end
    if type(icon) ~= "string" then
        return nil
    end
    if icon:find("^rbxassetid://") or icon:find("^rbxasset://") or icon:find("^http") then
        return icon
    end
    local iconName = icon:gsub("^lucide:", "")
    local icons = getIconLibrary()
    if not icons then
        return nil
    end
    local entry = icons.Icons and icons.Icons[iconName] or icons[iconName]
    if type(entry) == "table" then
        local image = entry.Image
        if type(image) == "number" then
            image = "rbxassetid://" .. tostring(image)
        end
        local sheet = icons.Spritesheets and icons.Spritesheets[tostring(image)] or image
        return sheet, entry.ImageRectPosition, entry.ImageRectSize
    elseif type(entry) == "string" then
        return entry
    end
    warn("[CloudyHub] unknown lucide icon: " .. iconName)
    return nil
end

local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
Library.Touch = isTouch

local ROW_HEIGHT = isTouch and 54 or 48
local ROW_HEIGHT_WITH_DESC = isTouch and 70 or 64
local OPTION_HEIGHT = isTouch and 40 or 34
local CHIP_HEIGHT = isTouch and 34 or 28
local CARD_RADIUS = 14
local CHIP_RADIUS = 10
local BODY_RADIUS = 22
local TASKBAR_HEIGHT = 52

local tweenInfoCache = {}

local springs = {}
local springConnection

local function packValue(value)
    local kind = typeof(value)
    if kind == "UDim2" then
        return {value.X.Scale, value.X.Offset, value.Y.Scale, value.Y.Offset}
    elseif kind == "Vector2" then
        return {value.X, value.Y}
    end
    return {value}
end

local function unpackValue(kind, parts)
    if kind == "UDim2" then
        return UDim2.new(parts[1], parts[2], parts[3], parts[4])
    elseif kind == "Vector2" then
        return Vector2.new(parts[1], parts[2])
    end
    return parts[1]
end

local function stepSprings(deltaTime)
    local span = math.min(deltaTime, 0.05)
    local steps = math.max(math.ceil(span * 240), 1)
    local slice = span / steps
    local active = {}
    for instance, owned in pairs(springs) do
        for property, state in pairs(owned) do
            table.insert(active, {instance, property, state})
        end
    end
    for _, item in ipairs(active) do
        local instance, property, state = item[1], item[2], item[3]
        local owned = springs[instance]
        if owned and owned[property] == state then
            local settled = true
            for index, goal in ipairs(state.Goal) do
                local value, velocity = state.Value[index], state.Velocity[index]
                for _ = 1, steps do
                    velocity += ((goal - value) * state.Speed * state.Speed - velocity * 2 * state.Damping * state.Speed) * slice
                    value += velocity * slice
                end
                state.Value[index], state.Velocity[index] = value, velocity
                local tolerance = state.Tolerance[index]
                if math.abs(goal - value) > tolerance or math.abs(velocity) > tolerance * 10 then
                    settled = false
                end
            end
            if settled or not instance.Parent then
                instance[property] = state.Target
                owned[property] = nil
                if not next(owned) then
                    springs[instance] = nil
                end
            else
                instance[property] = unpackValue(state.Kind, state.Value)
            end
        end
    end
    if not next(springs) and springConnection then
        springConnection:Disconnect()
        springConnection = nil
    end
end

local function stopSpring(instance, property)
    local owned = springs[instance]
    if owned then
        owned[property] = nil
        if not next(owned) then
            springs[instance] = nil
        end
    end
end

local function spring(instance, property, target, speed, damping)
    local owned = springs[instance] or {}
    springs[instance] = owned
    local state = owned[property]
    if not state then
        local kind = typeof(target)
        state = {Kind = kind, Value = packValue(instance[property]), Velocity = {}, Tolerance = {}}
        for index in ipairs(state.Value) do
            state.Velocity[index] = 0
            state.Tolerance[index] = (kind == "number" or (kind == "UDim2" and index % 2 == 1)) and 0.001 or 0.3
        end
        owned[property] = state
    end
    state.Target = target
    state.Goal = packValue(target)
    state.Speed = speed
    state.Damping = damping
    if not springConnection then
        springConnection = RunService.RenderStepped:Connect(stepSprings)
    end
end

local function springMomentum(instance, property)
    local owned = springs[instance]
    local state = owned and owned[property]
    if state and state.Kind == "UDim2" then
        return Vector2.new(state.Velocity[2], state.Velocity[4])
    end
    return Vector2.zero
end

local function tween(instance, properties, duration, easingStyle, easingDirection)
    if springs[instance] then
        for property in pairs(properties) do
            stopSpring(instance, property)
        end
    end
    duration = duration or 0.2
    if duration <= 0 then
        for property, value in pairs(properties) do
            instance[property] = value
        end
        return nil
    end
    easingStyle = easingStyle or Enum.EasingStyle.Quart
    easingDirection = easingDirection or Enum.EasingDirection.Out
    local byDuration = tweenInfoCache[duration]
    if not byDuration then
        byDuration = {}
        tweenInfoCache[duration] = byDuration
    end
    local byStyle = byDuration[easingStyle]
    if not byStyle then
        byStyle = {}
        byDuration[easingStyle] = byStyle
    end
    local tweenInfo = byStyle[easingDirection]
    if not tweenInfo then
        tweenInfo = TweenInfo.new(duration, easingStyle, easingDirection)
        byStyle[easingDirection] = tweenInfo
    end
    local activeTween = TweenService:Create(instance, tweenInfo, properties)
    activeTween:Play()
    return activeTween
end

local effectsEnabled = true
local loopEntries = {}

Library.Effects = true

local screenEffectsEnabled = true
Library.ScreenEffects = true

function Library:SetScreenEffects(enabled)
    screenEffectsEnabled = enabled ~= false
    Library.ScreenEffects = screenEffectsEnabled
    for _, window in ipairs(Library.Windows) do
        window:_updateBackdrop()
    end
end

function Library:SetCloudCursor(enabled)
    for _, window in ipairs(Library.Windows) do
        window:SetCloudCursor(enabled)
    end
end

function Library:SetCollapseEnabled(enabled)
    for _, window in ipairs(Library.Windows) do
        window:SetCollapseEnabled(enabled)
    end
end

function Library:SetCursorEverywhere(enabled)
    for _, window in ipairs(Library.Windows) do
        window:SetCursorEverywhere(enabled)
    end
end

function Library:SetCursorStyle(style)
    for _, window in ipairs(Library.Windows) do
        window:SetCursorStyle(style)
    end
end

function Library:SetEffects(enabled)
    enabled = enabled ~= false
    effectsEnabled = enabled
    Library.Effects = enabled
    for _, window in ipairs(Library.Windows) do
        window:_syncLoops()
    end
end

local function loopTween(instance, properties, duration, oneWay)
    local tweenInfo = TweenInfo.new(duration, oneWay and Enum.EasingStyle.Linear or Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, not oneWay)
    local activeTween = TweenService:Create(instance, tweenInfo, properties)
    table.insert(loopEntries, {
        Tween = activeTween,
        Instance = instance,
        Active = effectsEnabled
    })
    if effectsEnabled then
        activeTween:Play()
    end
    return activeTween
end

Library.Sounds = {}
Library.SoundsEnabled = true
Library.SoundVolume = 0.4

function Library:SetSounds(map)
    Library.Sounds = type(map) == "table" and map or {}
end

function Library:SetSoundEnabled(enabled)
    Library.SoundsEnabled = enabled ~= false
end

function Library:SetSoundVolume(volume)
    Library.SoundVolume = math.clamp(tonumber(volume) or 0.4, 0, 1)
end

local SOUND_RATE = isTouch and 22050 or 44100

local VOICES = {
    Frost = {Root = 660, Scale = {0, 2, 4, 7, 9}, Lead = "metal", Ratio = 1.4142, Index = 1.6, Decay = 1, Low = "tone", LowRoot = 130, Air = 1.2, Echo = 1.3},
    Onyx = {Root = 220, Scale = {0, 3, 5, 7, 10}, Lead = "metal", Ratio = 1.5, Index = 2.8, Decay = 1.5, Low = "sub", LowRoot = 55, Air = 0.55, Echo = 0.9},
    Crimson = {Root = 196, Scale = {0, 1, 5, 7, 8}, Lead = "saw", Decay = 1.2, Low = "sub", LowRoot = 49, Air = 0.7, Echo = 1.1},
    Sakura = {Root = 880, Scale = {0, 2, 4, 7, 9}, Lead = "pluck", Decay = 1.3, Low = "tone", LowRoot = 220, Air = 1.5, Echo = 0.8},
    Blossom = {Root = 523.25, Scale = {0, 2, 4, 7, 9}, Lead = "pluck", Decay = 0.65, Low = "tone", LowRoot = 130.8, Air = 0.9, Echo = 1.25},
    Bubble = {Root = 420, Scale = {0, 2, 4, 7, 9}, Lead = "bubble", Decay = 1, Low = "bubble", LowRoot = 150, Air = 0.45, Echo = 0.7},
    Nature = {Root = 392, Scale = {0, 2, 4, 7, 9}, Lead = "wood", Decay = 1, Low = "wood", LowRoot = 98, Air = 0.8, Echo = 0.9, Chirp = true},
    Chat = {Root = 587.33, Scale = {0, 2, 4, 7, 9}, Lead = "blip", Decay = 0.85, Low = "blip", LowRoot = 146.8, Air = 0.65, Echo = 0.45}
}

local SOUND_EVENTS = {
    Click = {Gain = 0.6, Notes = {{"lead", 0, 4, 0.08, 0.4}, {"low", 0, 0, 0.07, 0.4}, {"tick", 0, 0, 0.01, 0.2}}},
    ToggleOn = {Gain = 0.9, Echo = 0.16, Notes = {{"lead", 0, 0, 0.1, 0.35}, {"lead", 0.06, 4, 0.2, 0.42}, {"low", 0, 0, 0.08, 0.3}}},
    ToggleOff = {Gain = 0.9, Echo = 0.16, Notes = {{"lead", 0, 4, 0.1, 0.32}, {"lead", 0.06, 0, 0.2, 0.4}, {"low", 0, -2, 0.08, 0.3}}},
    Open = {Gain = 0.9, Echo = 0.3, Notes = {{"up", 0, 0, 0.4, 0.4}, {"low", 0, 0, 0.45, 0.35}, {"lead", 0.1, 0, 0.4, 0.2}, {"lead", 0.18, 2, 0.4, 0.2}, {"lead", 0.26, 4, 0.45, 0.22}}},
    Close = {Gain = 0.9, Echo = 0.28, Notes = {{"down", 0, 0, 0.36, 0.4}, {"lead", 0.05, 4, 0.3, 0.2}, {"lead", 0.13, 2, 0.3, 0.2}, {"low", 0.2, -3, 0.35, 0.45}}},
    Expand = {Gain = 0.9, Echo = 0.3, Notes = {{"up", 0, 0, 0.4, 0.45}, {"low", 0, 0, 0.3, 0.45}, {"lead", 0.2, 5, 0.4, 0.28}, {"tick", 0.24, 0, 0.012, 0.2}}},
    Collapse = {Gain = 0.9, Echo = 0.32, Notes = {{"down", 0, 0, 0.36, 0.45}, {"low", 0.24, -5, 0.4, 0.65}, {"tick", 0.25, 0, 0.016, 0.3}, {"lead", 0.27, 0, 0.3, 0.12}}},
    Notify = {Gain = 0.85, Echo = 0.36, Chirp = true, Notes = {{"lead", 0, 4, 0.55, 0.36}, {"lead", 0.11, 7, 0.65, 0.26}}},
    Success = {Gain = 0.95, Echo = 0.34, Chirp = true, Notes = {{"lead", 0, 0, 0.3, 0.3}, {"lead", 0.08, 2, 0.3, 0.3}, {"lead", 0.16, 5, 0.55, 0.34}}},
    Error = {Gain = 0.95, Echo = 0.18, Notes = {{"low", 0, 1, 0.2, 0.65}, {"low", 0.14, -1, 0.3, 0.65}, {"lead", 0, -4, 0.26, 0.18}}},
    Tab = {Gain = 0.45, Notes = {{"lead", 0, 6, 0.07, 0.3}, {"tick", 0, 0, 0.01, 0.2}}},
    Pop = {Gain = 0.45, Notes = {{"low", 0, 2, 0.09, 0.5}, {"tick", 0, 0, 0.008, 0.15}}},
    Tick = {Gain = 0.3, Notes = {{"tick", 0, 0, 0.008, 0.3}, {"lead", 0, 9, 0.025, 0.12}}},
    PopUp = {Gain = 0.5, Echo = 0.16, Notes = {{"up", 0, 0, 0.16, 0.25}, {"lead", 0.03, 4, 0.15, 0.3}}},
    PopDown = {Gain = 0.5, Echo = 0.16, Notes = {{"down", 0, 0, 0.16, 0.25}, {"lead", 0.03, 1, 0.15, 0.3}}}
}

local SOUND_STEADY = {
    Open = true,
    Close = true,
    Expand = true,
    Collapse = true,
    Notify = true,
    Success = true,
    Error = true
}

local function voiceNotes(themeName, kind)
    local voice = VOICES[themeName] or VOICES.Frost
    local event = SOUND_EVENTS[kind]
    local scaleSize = rawlen(voice.Scale)
    local function pitch(base, degree)
        local semitone = voice.Scale[degree % scaleSize + 1] + 12 * math.floor(degree / scaleSize)
        return base * 2 ^ (semitone / 12)
    end
    local notes = {}
    for _, note in ipairs(event.Notes) do
        local role, start, degree, length, amplitude = note[1], note[2], note[3], note[4], note[5]
        if role == "lead" then
            local frequency = pitch(voice.Root, degree)
            table.insert(notes, {start, length, frequency, frequency, amplitude, math.clamp(3.2 / length, 5, 80) * voice.Decay, voice.Lead, voice.Ratio, voice.Index})
        elseif role == "low" then
            local frequency = pitch(voice.LowRoot, degree)
            table.insert(notes, {start, length, frequency * 1.6, frequency, amplitude, math.clamp(3.5 / length, 6, 60), voice.Low, voice.Ratio, voice.Index})
        elseif role == "tick" then
            table.insert(notes, {start, length, 4000, 4000, amplitude, 300, "click"})
        else
            local low, high = 260 * voice.Air, 4800 * voice.Air
            table.insert(notes, {start, length, role == "up" and low or high, role == "up" and high or low, amplitude, 0, "air"})
        end
    end
    if event.Chirp and voice.Chirp then
        table.insert(notes, {0.3, 0.09, 2100, 3300, 0.14, 14, "tone"})
        table.insert(notes, {0.42, 0.11, 2500, 3800, 0.12, 12, "tone"})
    end
    return notes, event.Echo and event.Echo * voice.Echo or nil
end

local function synthesizeWav(notes, reverbAmount)
    local totalDuration = 0.05
    for _, note in ipairs(notes) do
        totalDuration = math.max(totalDuration, note[1] + note[2] + 0.06)
    end
    if reverbAmount then
        totalDuration += 0.3
    end
    local sampleCount = math.floor(totalDuration * SOUND_RATE)
    local samples = table.create(sampleCount, 0)
    for _, note in ipairs(notes) do
        local startTime, duration, startFrequency, endFrequency, amplitude, decay, kind = note[1], note[2], note[3], note[4], note[5], note[6], note[7]
        local ratio, depth = note[8] or 1.4142, note[9] or 2
        local first = math.floor(startTime * SOUND_RATE) + 1
        local last = math.min(sampleCount, first + math.floor(duration * SOUND_RATE))
        local low, band, rising = 0, 0, 0
        for index = first, last do
            local t = (index - first) / SOUND_RATE
            local progress = t / duration
            local phase = 2 * math.pi * (startFrequency * t + (endFrequency - startFrequency) * t * t / (2 * duration))
            local fade = math.min(1, t / 0.002) * math.min(1, (duration - t) / 0.012)
            local body = math.exp(-t * decay)
            local value
            if kind == "air" then
                local cutoff = math.min(startFrequency * (endFrequency / startFrequency) ^ progress, SOUND_RATE / 8)
                local coefficient = 2 * math.sin(math.pi * cutoff / SOUND_RATE)
                low += coefficient * band
                local high = math.random() * 2 - 1 - low - 0.5 * band
                band += coefficient * high
                local hump = math.sin(math.pi * progress)
                value = band * hump * hump * 0.9
            elseif kind == "click" then
                local noise = math.random() * 2 - 1
                value = (noise - low) * body * fade
                low = noise
            elseif kind == "metal" then
                value = math.sin(phase + depth * math.exp(-t * decay * 1.6) * math.sin(phase * ratio)) * body * fade
            elseif kind == "sub" then
                value = math.clamp(math.sin(phase) * 1.7, -1, 1) * body * fade
            elseif kind == "saw" then
                local sum = 0
                for harmonic = 1, 6 do
                    sum += math.sin(phase * harmonic) / harmonic
                end
                value = sum * 0.6 * body * fade
            elseif kind == "pluck" then
                value = (math.sin(phase) + 0.45 * math.sin(phase * 2) * body + 0.22 * math.sin(phase * 3) * body * body) * body * fade
            elseif kind == "blip" then
                local bend = phase + 0.9 * (1 - math.exp(-t * 60))
                local attack = math.min(1, t / 0.008)
                value = (math.sin(bend) + 0.18 * math.sin(bend * 2) * body) * attack * body * fade
            elseif kind == "wood" then
                value = (math.sin(phase) + 0.4 * math.sin(phase * 3.93) * math.exp(-t * decay * 4)) * body * fade
            elseif kind == "bubble" then
                rising += 2 * math.pi * endFrequency * 2.3 ^ progress / SOUND_RATE
                value = math.sin(rising) * math.sin(math.pi * math.min(progress * 1.6, 0.5)) * body * fade
            else
                value = math.sin(phase) * body * fade
            end
            samples[index] += value * amplitude
        end
    end
    if reverbAmount then
        local source = table.clone(samples)
        for _, tap in ipairs({{0.029, 0.6}, {0.053, 0.48}, {0.089, 0.36}, {0.137, 0.26}, {0.211, 0.16}}) do
            local delay = math.floor(tap[1] * SOUND_RATE)
            local gain = tap[2] * reverbAmount
            for index = delay + 1, sampleCount do
                samples[index] += source[index - delay] * gain
            end
        end
    end
    local peak = 0.0001
    for index = 1, sampleCount do
        samples[index] /= 1 + math.abs(samples[index]) * 0.3
        peak = math.max(peak, math.abs(samples[index]))
    end
    local scale = 0.8 / peak
    local fadeSamples = math.min(sampleCount, 220)
    for index = 1, fadeSamples do
        samples[sampleCount - index + 1] *= (index - 1) / fadeSamples
    end
    local chunks = table.create(sampleCount, "")
    for index = 1, sampleCount do
        chunks[index] = string.pack("<h", math.floor(math.clamp(samples[index] * scale, -1, 1) * 32767))
    end
    local data = table.concat(chunks)
    local header = string.pack("<c4I4c4c4I4I2I2I4I4I2I2c4I4", "RIFF", 36 + string.len(data), "WAVE", "fmt ", 16, 1, 1, SOUND_RATE, SOUND_RATE * 2, 2, 16, "data", string.len(data))
    return header .. data
end

Library.SynthesizeSound = function(_, kind, themeName)
    if not SOUND_EVENTS[kind] then
        return nil
    end
    return synthesizeWav(voiceNotes(themeName or Library.ThemeName, kind))
end

local soundAssets = {}

local function getSynthSound(kind)
    local themeName = Library.ThemeName
    local key = themeName .. "_" .. kind
    local cached = soundAssets[key]
    if cached ~= nil then
        return cached or nil
    end
    if not SOUND_EVENTS[kind] or type(writefile) ~= "function" or type(isfile) ~= "function" or typeof(getcustomasset) ~= "function" then
        soundAssets[key] = false
        return nil
    end
    local path = Library.CacheFolder .. "/sfx_" .. string.lower(key) .. "_" .. SOUND_RATE .. ".wav"
    local asset
    pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(Library.CacheFolder) then
            makefolder(Library.CacheFolder)
        end
        if not isfile(path) then
            writefile(path, synthesizeWav(voiceNotes(themeName, kind)))
        end
        asset = getcustomasset(path)
    end)
    soundAssets[key] = asset or false
    return asset
end

function Library:PreloadSounds()
    local themeName = Library.ThemeName
    task.spawn(function()
        for kind in pairs(SOUND_EVENTS) do
            if themeName ~= Library.ThemeName then
                return
            end
            getSynthSound(kind)
            task.wait()
        end
    end)
end

local function playSound(kind, speed)
    if not Library.SoundsEnabled then
        return
    end
    local soundId = Library.Sounds[kind]
    if soundId == nil and (kind == "ToggleOn" or kind == "ToggleOff") then
        soundId = Library.Sounds.Toggle
    end
    soundId = soundId or getSynthSound(kind)
    if type(soundId) ~= "string" or soundId == "" then
        return
    end
    pcall(function()
        local sound = Instance.new("Sound")
        sound.SoundId = soundId
        sound.Volume = Library.SoundVolume * (SOUND_EVENTS[kind] and SOUND_EVENTS[kind].Gain or 1)
        sound.PlaybackSpeed = (speed or 1) * (SOUND_STEADY[kind] and 1 or 1 + (math.random() - 0.5) * 0.06)
        sound.Parent = game:GetService("SoundService")
        sound:Play()
        task.delay(3, function()
            sound:Destroy()
        end)
    end)
end

local lastControlPress = -1

local function create(className, properties, children)
    local instance = Instance.new(className)
    for property, value in pairs(properties) do
        if property ~= "Parent" then
            instance[property] = value
        end
    end
    if children then
        for _, child in ipairs(children) do
            child.Parent = instance
        end
    end
    if properties.Parent then
        instance.Parent = properties.Parent
    end
    if className == "TextButton" or className == "ImageButton" or className == "TextBox" then
        instance.InputBegan:Connect(function(input)
            local inputType = input.UserInputType
            if inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.Touch then
                lastControlPress = os.clock()
            end
        end)
    end
    return instance
end

local function addCorner(parent, radius)
    return create("UICorner", {
        CornerRadius = radius or UDim.new(0, CARD_RADIUS),
        Parent = parent
    })
end

local function addStroke(parent, color, transparency, thickness)
    return create("UIStroke", {
        Color = color or Theme.Stroke,
        Transparency = transparency or 0,
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent
    })
end

local function addPadding(parent, left, right, top, bottom)
    return create("UIPadding", {
        PaddingLeft = UDim.new(0, left or 0),
        PaddingRight = UDim.new(0, right or 0),
        PaddingTop = UDim.new(0, top or 0),
        PaddingBottom = UDim.new(0, bottom or 0),
        Parent = parent
    })
end

local function addGradient(parent, topColor, bottomColor, rotation)
    return create("UIGradient", {
        Color = ColorSequence.new(topColor, bottomColor),
        Rotation = rotation or 90,
        Parent = parent
    })
end

local function addGlassEdge(stroke)
    local gradient = create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.3, 0.75),
            NumberSequenceKeypoint.new(0.55, 0.9),
            NumberSequenceKeypoint.new(0.8, 0.55),
            NumberSequenceKeypoint.new(1, 0.05)
        }),
        Rotation = 45,
        Parent = stroke
    })
    loopTween(gradient, {Rotation = 135}, 6)
    return gradient
end

local function addGlassSheen(parent, zIndex)
    local sheen = create("Frame", {
        Name = "Sheen",
        Size = UDim2.new(1, 0, 0.42, 0),
        BackgroundColor3 = Theme.Edge,
        BorderSizePixel = 0,
        ZIndex = zIndex or 0,
        Parent = parent
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.6),
            NumberSequenceKeypoint.new(0.4, 0.9),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Rotation = 90,
        Parent = sheen
    })
    return sheen
end

local function addGlassRim(parent)
    local rim = create("Frame", {
        Name = "Rim",
        Position = UDim2.fromOffset(3, 3),
        Size = UDim2.new(1, -6, 1, -6),
        BackgroundTransparency = 1,
        ZIndex = 55,
        Parent = parent
    })
    addCorner(rim, UDim.new(0, BODY_RADIUS - 3))
    local stroke = addStroke(rim, Theme.Edge, 0.35, 1)
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.35, 1),
            NumberSequenceKeypoint.new(0.65, 1),
            NumberSequenceKeypoint.new(1, 0.45)
        }),
        Rotation = 65,
        Parent = stroke
    })
    return rim
end

local function createLabel(properties)
    local merged = {
        BackgroundTransparency = 1,
        TextColor3 = Theme.Text,
        TextSize = 14,
        FontFace = Fonts.Medium,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd
    }
    for property, value in pairs(properties) do
        merged[property] = value
    end
    return create("TextLabel", merged)
end

local function createRollingText(parent, properties)
    local textSize = properties.TextSize or 14
    local holder = create("Frame", {
        Position = properties.Position or UDim2.new(),
        Size = properties.Size or UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Parent = parent
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = properties.Alignment or Enum.HorizontalAlignment.Left,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = holder
    })
    local function glyph(owner, text, offset, size)
        return createLabel({
            Position = UDim2.fromScale(0, offset),
            Size = size,
            Text = text,
            TextSize = textSize,
            TextColor3 = properties.TextColor3 or Theme.Text,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.None,
            Parent = owner
        })
    end
    local suffix = glyph(holder, "", 0, UDim2.new(0, 0, 1, 0))
    suffix.AutomaticSize = Enum.AutomaticSize.X
    suffix.LayoutOrder = 1
    local cells = {}
    local roller = {Frame = holder}
    local current, currentValue
    function roller:Width()
        local width = suffix.Text ~= "" and suffix.TextBounds.X or 0
        for _, cell in ipairs(cells) do
            width += cell.Frame.Size.X.Offset
        end
        return width
    end
    function roller:Set(text)
        text = tostring(text)
        if text == current then
            return
        end
        current = text
        local digits = string.match(text, "^[%d%.%-:/ ]*") or ""
        local value = tonumber(string.match(digits, "%-?[%d%.]+"))
        local direction = (value and currentValue and value < currentValue) and -1 or 1
        currentValue = value
        local length = string.len(digits)
        for index = 1, length do
            local character = string.sub(digits, length - index + 1, length - index + 1)
            local width = math.ceil(textSize * (string.match(character, "%d") and 0.58 or 0.32))
            local cell = cells[index]
            if not cell then
                cell = {
                    Frame = create("Frame", {
                        BackgroundTransparency = 1,
                        ClipsDescendants = true,
                        LayoutOrder = -index,
                        Parent = holder
                    })
                }
                cells[index] = cell
            end
            if cell.Character ~= character then
                cell.Character = character
                cell.Frame.Size = UDim2.fromOffset(width, textSize + 4)
                if cell.Old then
                    cell.Old:Destroy()
                    cell.Old = nil
                end
                local old = cell.Label
                cell.Label = glyph(cell.Frame, character, old and direction or 0, UDim2.fromScale(1, 1))
                if old then
                    cell.Old = old
                    tween(cell.Label, {Position = UDim2.new()}, 0.3, Enum.EasingStyle.Quint)
                    tween(old, {Position = UDim2.fromScale(0, -direction), TextTransparency = 1}, 0.3, Enum.EasingStyle.Quint)
                    task.delay(0.32, function()
                        if cell.Old == old then
                            old:Destroy()
                            cell.Old = nil
                        end
                    end)
                end
            end
        end
        for index = rawlen(cells), length + 1, -1 do
            cells[index].Frame:Destroy()
            cells[index] = nil
        end
        suffix.Text = string.sub(text, length + 1)
        if roller.Changed then
            roller.Changed()
        end
    end
    suffix:GetPropertyChangedSignal("TextBounds"):Connect(function()
        if roller.Changed then
            roller.Changed()
        end
    end)
    return roller
end

local function createShadow(parent, spread, transparency, zIndex)
    return create("ImageLabel", {
        Position = UDim2.fromOffset(-spread, -spread),
        Size = UDim2.new(1, spread * 2, 1, spread * 2),
        BackgroundTransparency = 1,
        Image = Assets.Shadow,
        ImageColor3 = Theme.Shadow,
        ImageTransparency = transparency,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(49, 49, 450, 450),
        ZIndex = zIndex or 0,
        Parent = parent
    })
end

local CHIP = {Fill = Theme.Surface, Mid = Theme.StrokeHover, Ink = Theme.Text}

local PIXEL_COLORS = {
    o = rgb(78, 80, 102),
    w = rgb(250, 251, 255),
    g = rgb(206, 213, 230),
    e = rgb(34, 30, 48),
    y = rgb(255, 196, 84),
    p = rgb(255, 156, 188),
    d = rgb(206, 66, 124),
    h = rgb(255, 240, 244),
    c = rgb(255, 214, 224),
    f = rgb(232, 86, 66),
    r = rgb(206, 40, 70),
    k = rgb(44, 36, 62),
    v = rgb(160, 126, 232),
    i = rgb(144, 160, 196),
    b = rgb(72, 160, 232),
    a = rgb(184, 226, 255),
    n = rgb(122, 196, 104),
    m = rgb(48, 122, 70),
    t = rgb(204, 146, 104)
}

local PIXEL_THEMES = {
    Frost = {Mascot = {".oo......oo.", ".owo....owo.", ".owwoooowwo.", "owwwwwwwwwwo", "owggwwwwggwo", "owgeewweegwo", "owgeewweegwo", "owwwwyywwwwo", "owpwwyywwpwo", ".owwggggwwo.", "..owwwwwwo..", "...yy..yy..."}, Charm = {"...i...", ".i.i.i.", "..iii..", "iiiwiii", "..iii..", ".i.i.i.", "...i..."}},
    Onyx = {Mascot = {"..v......v..", "..vv....vv..", "..vkv..vkv..", "..vkkvvkkv..", "v.vkkkkkkv.v", "vvvkykkykvvv", "vkvkykkykvkv", "vkkpkkkkpkkv", "vkkkkwwkkkkv", "v.vkkkkkkv.v", "...vkkkkv...", "....v..v...."}, Charm = {"..vvv..", ".vv....", "vv.....", "vv.....", "vv.....", ".vv....", "..vvv.."}},
    Crimson = {Mascot = {".o........o.", ".oo......oo.", ".ofo....ofo.", ".offoooooffo", "offffffffffo", "offeffffeffo", "offeffffeffo", "owwffffffwwo", "owwwwkkwwwwo", ".owwwwwwwwo.", "..owwwwwwo..", "...oooooo..."}, Charm = {"...r...", "..rr...", "..rrr..", ".rryrr.", ".ryyyr.", ".ryyyr.", "..rrr.."}},
    Sakura = {Mascot = {"...................", ".......dd.dd.......", "......dccdccd......", "......dcccccd......", "......dcccccd......", ".ddddddpppppdddddd.", ".dccccdpphppdccccd.", "..dccpphhhhhppccd..", "ddcccphhhhhhhpcccdd", "dcccppeehhheeppcccd", ".dccppeehhheeppccd.", "..dddpphdhdhppddd..", "...dcpphhdhhppcd...", "...dccpphhhppccd...", "..dccccpppppccccd..", "..dcdccccdccccdcd..", "..dd.dccd.dccd.dd..", ".....dcd...dcd.....", ".....dd.....dd....."}, Charm = {".dd.dd.", "dppdppd", "dpppppd", "dpppppd", ".dpppd.", "..dpd..", "...d..."}},
    Blossom = {Mascot = {".....oo.....", "....oddo....", "...oooooo...", "..oddddddo..", ".oddddddddo.", ".oddddddddo.", "oddeddddeddo", "odpddyyddpdo", "oddwwyywwddo", ".owwwwwwwwo.", "..oooooooo..", "...y....y..."}, Charm = {".......", "..ddd..", ".dccpd.", "dcccpd.", "dccpd..", ".dpd...", "..d...."}},
    Bubble = {Mascot = {"............", "...oooo.....", "..obbbbo...o", ".obbbbbbo.oo", "obaabbbbbobo", "obebbbbbbbbo", "obebbbbbbbbo", "opbbaaaabobo", ".oaaaaaao.oo", "..oaaaao...o", "...oooo.....", "............"}, Charm = {"..bbb..", ".bwaab.", "bwaaaab", "baaaaab", "baaaaab", ".baaab.", "..bbb.."}},
    Nature = {Mascot = {"..mm....mm..", ".mnnm..mnnm.", ".mnnnmmnnnm.", "..mmnmmnmm..", ".....mm.....", ".oooooooooo.", ".otttttttto.", ".otttttttto.", "..otetteto..", "..otpyypto..", "...otttto...", "...oooooo..."}, Charm = {".....mm", "...mnnm", "..mnnmm", ".mnnmnm", ".mnmnm.", ".mmmm..", "m......"}},
    Chat = {Mascot = {"............", ".vvvvvvvvvv.", "vwwwwwwwwwwv", "vwwwwwwwwwwv", "vwkkwkkwkkwv", "vwkkwkkwkkwv", "vwwwwwwwwwwv", "vwwwwwwwwwwv", ".vvvwwvvvvv.", "...vwv......", "...vv.......", "............"}, Charm = {".......", ".vvvvv.", "vwwwwwv", "vwvwvwv", "vwwwwwv", ".vwvvv.", ".vv...."}}
}

local function paintSprite(holder, art, span, transparency)
    local columns = string.len(art[1])
    local cell = math.floor(span / columns + 0.5)
    cell = math.max(cell, columns > 12 and 2 or 1)
    holder.Size = UDim2.fromOffset(columns * cell, rawlen(art) * cell)
    for _, child in ipairs(holder:GetChildren()) do
        child:Destroy()
    end
    for row, line in ipairs(art) do
        local column = 1
        while column <= string.len(line) do
            local key = string.sub(line, column, column)
            local last = column
            while string.sub(line, last + 1, last + 1) == key do
                last += 1
            end
            local color = PIXEL_COLORS[key]
            if color then
                local pixel = create("Frame", {
                    Position = UDim2.fromOffset((column - 1) * cell, (row - 1) * cell),
                    Size = UDim2.fromOffset((last - column + 1) * cell, cell),
                    BackgroundColor3 = color,
                    BackgroundTransparency = transparency,
                    BorderSizePixel = 0,
                    ZIndex = holder.ZIndex,
                    Parent = holder
                })
                pixel:SetAttribute("NoTheme", true)
            end
            column = last + 1
        end
    end
end

local function createSkyBackground(parent, zIndex)
    local layer = zIndex or -1
    local sky = create("Frame", {
        Name = "Glass",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = Theme.GlassAlpha,
        BorderSizePixel = 0,
        ZIndex = layer,
        Parent = parent
    })
    sky:SetAttribute("GlassLayer", true)
    create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.SkyTop),
            ColorSequenceKeypoint.new(0.5, Theme.SkyMiddle),
            ColorSequenceKeypoint.new(1, Theme.SkyBottom)
        }),
        Rotation = 60,
        Parent = sky
    })
    for _, spec in ipairs({{0.18, 0.15, 360, 0.78, 13, 44}, {0.86, 0.86, 420, 0.82, 17, -50}}) do
        local blob = create("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(spec[1], spec[2]),
            Size = UDim2.fromOffset(spec[3], spec[3]),
            BackgroundTransparency = 1,
            Image = Assets.Glow,
            ImageColor3 = Theme.Glow,
            ImageTransparency = spec[4],
            ZIndex = layer,
            Parent = sky
        })
        loopTween(blob, {
            Position = UDim2.new(spec[1], spec[6], spec[2], -spec[6] * 0.6)
        }, spec[5])
    end
    local streak = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.1, 0.5),
        Size = UDim2.new(0, 96, 2.4, 0),
        Rotation = 24,
        BackgroundColor3 = Theme.Edge,
        BorderSizePixel = 0,
        ZIndex = layer,
        Parent = sky
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.48, 0.84),
            NumberSequenceKeypoint.new(0.52, 0.94),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = streak
    })
    loopTween(streak, {Position = UDim2.fromScale(0.95, 0.5)}, 9)
    return sky
end

local function burstSparks(parent, color)
    local ring = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(10, 10),
        BackgroundTransparency = 1,
        ZIndex = 6,
        Parent = parent
    })
    addCorner(ring, UDim.new(1, 0))
    local stroke = addStroke(ring, color, 0.25, 1.5)
    tween(ring, {Size = UDim2.fromOffset(48, 48)}, 0.45, Enum.EasingStyle.Quint)
    tween(stroke, {Transparency = 1}, 0.45, Enum.EasingStyle.Quint)
    task.delay(0.5, function()
        ring:Destroy()
    end)
end

local function applyIcon(imageLabel, icon)
    local image, rectOffset, rectSize = resolveIcon(icon)
    if not image then
        return
    end
    imageLabel.Image = image
    imageLabel.ImageRectOffset = rectOffset or Vector2.zero
    imageLabel.ImageRectSize = rectSize or Vector2.zero
end

local function getGuiParent()
    local hiddenUi
    pcall(function()
        if typeof(gethui) == "function" then
            hiddenUi = gethui()
        end
    end)
    if typeof(hiddenUi) == "Instance" then
        return hiddenUi
    end
    local coreGui
    pcall(function()
        coreGui = game:GetService("CoreGui")
        local probe = Instance.new("Folder")
        probe.Parent = coreGui
        probe:Destroy()
    end)
    if coreGui then
        return coreGui
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local pointerOffset = Vector2.zero
local calibratedOffset
local calibrating = false
local lastInsetTime, cachedInset = nil, Vector2.zero

Library.PointerCalibration = nil

function Library:SetPointerOffset(x, y)
    pointerOffset = Vector2.new(x or 0, y or 0)
end

local function getPointerPosition()
    local raw = UserInputService:GetMouseLocation()
    if calibratedOffset then
        return raw + calibratedOffset + pointerOffset
    end
    local now = time()
    if lastInsetTime ~= now then
        lastInsetTime = now
        cachedInset = GuiService:GetGuiInset()
    end
    return raw - cachedInset + pointerOffset
end

local function startPointerCalibration(gui)
    if calibratedOffset ~= nil or calibrating or isTouch then
        return
    end
    local inset = GuiService:GetGuiInset()
    if math.abs(inset.X) + math.abs(inset.Y) < 2 then
        calibratedOffset = Vector2.zero
        Library.PointerCalibration = calibratedOffset
        return
    end
    calibrating = true
    local candidates = {Vector2.zero, Vector2.new(-inset.X, -inset.Y), Vector2.new(inset.X, inset.Y)}
    local probeSize = math.max(math.floor(math.max(math.abs(inset.X), math.abs(inset.Y)) * 0.6), 8)
    local votes, probes = {}, {}
    for index = 1, rawlen(candidates) do
        votes[index] = 0
        local probe = create("Frame", {
            Name = "PointerProbe",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(probeSize, probeSize),
            BackgroundTransparency = 1,
            ZIndex = 500,
            Parent = gui
        })
        local function vote()
            votes[index] += 1
        end
        probe.MouseMoved:Connect(vote)
        probe.MouseEnter:Connect(vote)
        probes[index] = probe
    end
    local startTime = os.clock()
    local connection
    local function finish(result)
        connection:Disconnect()
        for _, probe in ipairs(probes) do
            probe:Destroy()
        end
        calibrating = false
        if result then
            calibratedOffset = candidates[result]
            Library.PointerCalibration = calibratedOffset
        end
    end
    connection = RunService.RenderStepped:Connect(function()
        if not gui.Parent then
            finish(nil)
            return
        end
        local raw = UserInputService:GetMouseLocation()
        local origin = gui.AbsolutePosition
        for index, candidate in ipairs(candidates) do
            probes[index].Position = UDim2.fromOffset(raw.X + candidate.X - origin.X, raw.Y + candidate.Y - origin.Y)
        end
        local best, bestVotes, secondVotes = nil, 0, 0
        for index, count in ipairs(votes) do
            if count > bestVotes then
                secondVotes = bestVotes
                best, bestVotes = index, count
            elseif count > secondVotes then
                secondVotes = count
            end
        end
        if best and bestVotes >= 6 and bestVotes >= secondVotes * 2 + 2 then
            finish(best)
        elseif os.clock() - startTime > 120 then
            finish(nil)
        end
    end)
end

function Library:RecalibratePointer()
    calibratedOffset = nil
    Library.PointerCalibration = nil
    local window = Library.Windows[rawlen(Library.Windows)]
    if window then
        startPointerCalibration(window.Gui)
    end
end

local function isPointerPress(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isPointerMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

local function bindPressable(button, hoverScale, pressScale, target)
    local scale = create("UIScale", {Parent = target or button})
    local hovering = false
    button.MouseEnter:Connect(function()
        hovering = true
        spring(scale, "Scale", hoverScale, 26, 0.55)
    end)
    button.MouseLeave:Connect(function()
        hovering = false
        spring(scale, "Scale", 1, 22, 0.7)
    end)
    button.InputBegan:Connect(function(input)
        if isPointerPress(input) then
            spring(scale, "Scale", pressScale, 34, 0.7)
        end
    end)
    button.InputEnded:Connect(function(input)
        if isPointerPress(input) then
            spring(scale, "Scale", hovering and hoverScale or 1, 24, 0.45)
        end
    end)
end

local function createIcon(parent, icon, color, position)
    local holder = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = position,
        Size = UDim2.fromOffset(16, 16),
        BackgroundTransparency = 1,
        Parent = parent
    })
    local image = create("ImageLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ImageColor3 = color,
        ScaleType = Enum.ScaleType.Fit,
        Parent = holder
    })
    applyIcon(image, icon)
    return holder, image
end

local function createSymbol(parent, icon, fallback, color, size, zIndex)
    local image = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(size, size),
        BackgroundTransparency = 1,
        ImageColor3 = color,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = zIndex or 1,
        Parent = parent
    })
    applyIcon(image, icon)
    if image.Image ~= "" then
        return image, "ImageColor3", "ImageTransparency"
    end
    image:Destroy()
    local label = createLabel({
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(size + 6, size + 6),
        Text = fallback,
        TextSize = size + 4,
        TextColor3 = color,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        ZIndex = zIndex or 1,
        Parent = parent
    })
    return label, "TextColor3", "TextTransparency"
end

local function createCaret(parent, color, size, zIndex, pointDown)
    local symbol, property = createSymbol(parent, pointDown and "chevron-down" or "chevron-up", pointDown and "v" or "^", color, size, zIndex)
    local caret = {Holder = symbol}
    function caret:SetColor(newColor, duration)
        tween(symbol, {[property] = newColor}, duration or 0.15)
    end
    return caret
end

local function createChevron(parent, anchorX, offsetX)
    local holder = create("Frame", {
        AnchorPoint = Vector2.new(anchorX, 0.5),
        Position = UDim2.new(anchorX, offsetX, 0.5, 0),
        Size = UDim2.fromOffset(18, 18),
        BackgroundTransparency = 1,
        Parent = parent
    })
    local chevron = {}
    local image = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(16, 16),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Muted,
        ScaleType = Enum.ScaleType.Fit,
        Parent = holder
    })
    applyIcon(image, "chevron-down")
    if image.Image ~= "" then
        function chevron:Set(open)
            tween(image, {
                Rotation = open and 180 or 0,
                ImageColor3 = open and Theme.Accent or Theme.Muted
            }, 0.3, Enum.EasingStyle.Quint)
        end
        return chevron
    end
    image:Destroy()
    local function createGlyph(rotation, transparency)
        return createLabel({
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(18, 18),
            Text = "›",
            TextSize = 22,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextColor3 = Theme.Muted,
            TextTransparency = transparency,
            Rotation = rotation,
            Parent = holder
        })
    end
    local closedGlyph = createGlyph(90, 0)
    local openGlyph = createGlyph(270, 1)
    function chevron:Set(open)
        tween(closedGlyph, {TextTransparency = open and 1 or 0}, 0.2)
        tween(openGlyph, {
            TextTransparency = open and 0 or 1,
            TextColor3 = open and Theme.Accent or Theme.Muted
        }, 0.2)
    end
    return chevron
end

local ripplePool = {}

local function spawnRipple(target, color)
    local pointer = getPointerPosition()
    local diameter = math.max(target.AbsoluteSize.X, target.AbsoluteSize.Y) * 2.2
    local ripple = table.remove(ripplePool)
    if not ripple then
        ripple = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            BorderSizePixel = 0
        })
        addCorner(ripple, UDim.new(1, 0))
    end
    ripple.BackgroundColor3 = color or Theme.Accent
    ripple.Position = UDim2.fromOffset(pointer.X - target.AbsolutePosition.X, pointer.Y - target.AbsolutePosition.Y)
    ripple.Size = UDim2.fromOffset(0, 0)
    ripple.BackgroundTransparency = 0.78
    ripple.ZIndex = target.ZIndex + 1
    ripple.Parent = target
    tween(ripple, {
        Size = UDim2.fromOffset(diameter, diameter),
        BackgroundTransparency = 1
    }, 0.55)
    task.delay(0.55, function()
        if ripple.Parent ~= target then
            return
        end
        ripple.Parent = nil
        if rawlen(ripplePool) < 4 then
            table.insert(ripplePool, ripple)
        else
            ripple:Destroy()
        end
    end)
end

local function flashStroke(stroke)
    if not stroke then
        return
    end
    tween(stroke, {
        Color = Theme.Accent,
        Transparency = 0.2
    }, 0.08)
    task.delay(0.12, function()
        tween(stroke, {
            Color = Theme.Stroke,
            Transparency = 0
        }, 0.35)
    end)
end

local function bindHoverStroke(target, stroke)
    target.MouseEnter:Connect(function()
        tween(stroke, {Color = Theme.StrokeHover}, 0.12)
    end)
    target.MouseLeave:Connect(function()
        tween(stroke, {Color = Theme.Stroke}, 0.25)
    end)
end

local KEY_DISPLAY_NAMES = {
    [Enum.KeyCode.LeftControl] = "LCtrl",
    [Enum.KeyCode.RightControl] = "RCtrl",
    [Enum.KeyCode.LeftShift] = "LShift",
    [Enum.KeyCode.RightShift] = "RShift",
    [Enum.KeyCode.LeftAlt] = "LAlt",
    [Enum.KeyCode.RightAlt] = "RAlt",
    [Enum.KeyCode.Return] = "Enter",
    [Enum.KeyCode.Escape] = "Esc",
    [Enum.KeyCode.Backspace] = "Backspace"
}

local function getKeyName(keyCode)
    if keyCode == nil then
        return "None"
    end
    return KEY_DISPLAY_NAMES[keyCode] or keyCode.Name
end

local function parseKeyCode(value)
    if typeof(value) == "EnumItem" then
        return value
    end
    if type(value) ~= "string" or value == "" or value == "None" then
        return nil
    end
    local success, keyCode = pcall(function()
        return Enum.KeyCode[value]
    end)
    if success then
        return keyCode
    end
    warn("[CloudyHub] unknown key name: " .. value)
    return nil
end

local function safeCall(callback, ...)
    if type(callback) ~= "function" then
        return
    end
    local success, errorMessage = pcall(callback, ...)
    if not success then
        warn("[CloudyHub] callback error: " .. tostring(errorMessage))
    end
end

local function createValueSnapper(minimum, maximum, step)
    if maximum < minimum then
        minimum, maximum = maximum, minimum
    end
    if not step or step <= 0 then
        step = 1
    end
    local decimals = 0
    while decimals < 6 do
        local scaled = step * 10 ^ decimals
        if math.abs(scaled - math.floor(scaled + 0.5)) < 0.000000001 then
            break
        end
        decimals += 1
    end
    local formatString = "%." .. decimals .. "f"
    return {
        snap = function(value)
            value = math.floor(value / step + 0.5) * step
            value = tonumber(string.format(formatString, value)) or value
            return math.clamp(value, minimum, maximum)
        end,
        format = function(value)
            return string.format(formatString, value)
        end
    }
end

local function createElementFrame(tab, className, height, plain)
    local properties = {
        Size = UDim2.new(1, 0, 0, height),
        BackgroundColor3 = plain and Theme.Card or Color3.new(1, 1, 1),
        BackgroundTransparency = Theme.GlassCard,
        BorderSizePixel = 0,
        LayoutOrder = tab:_nextOrder(),
        Parent = tab.List
    }
    if className == "TextButton" then
        properties.AutoButtonColor = false
        properties.Text = ""
    end
    local frame = create(className, properties)
    frame:SetAttribute("NoDrag", true)
    addCorner(frame)
    if not plain then
        addGradient(frame, Theme.Card, Theme.CardShade, 90)
    end
    local stroke = addStroke(frame, Theme.Stroke)
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.5, 0.55),
            NumberSequenceKeypoint.new(1, 0.2)
        }),
        Rotation = 90,
        Parent = stroke
    })
    return frame, stroke
end

local function createTitleLabels(parent, title, description, reservedWidth)
    local titleLabel, descLabel
    if description then
        local topOffset = (ROW_HEIGHT_WITH_DESC - 38) / 2
        titleLabel = createLabel({
            Name = "Title",
            Position = UDim2.fromOffset(14, topOffset),
            Size = UDim2.new(1, -(14 + reservedWidth), 0, 18),
            Text = title,
            Parent = parent
        })
        descLabel = createLabel({
            Name = "Desc",
            Position = UDim2.fromOffset(14, topOffset + 20),
            Size = UDim2.new(1, -(14 + reservedWidth), 0, 17),
            Text = description,
            TextSize = 13,
            FontFace = Fonts.Regular,
            TextColor3 = Theme.Muted,
            Parent = parent
        })
    else
        titleLabel = createLabel({
            Name = "Title",
            Position = UDim2.fromOffset(14, 0),
            Size = UDim2.new(1, -(14 + reservedWidth), 1, 0),
            Text = title,
            Parent = parent
        })
    end
    return titleLabel, descLabel
end

local function beginElement(tab, options, aliases, className, reservedWidth, defaultTitle)
    options = normalizeOptions(options, aliases)
    local height = options.Desc and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT
    local frame, stroke = createElementFrame(tab, className or "Frame", height)
    bindHoverStroke(frame, stroke)
    local titleLabel, descLabel
    if reservedWidth then
        titleLabel, descLabel = createTitleLabels(frame, options.Name or defaultTitle, options.Desc, reservedWidth)
    end
    return options, frame, stroke, height, titleLabel, descLabel
end

local function resizeTitleLabels(titleLabel, descLabel, reservedWidth)
    if titleLabel then
        titleLabel.Size = UDim2.new(1, -(14 + reservedWidth), titleLabel.Size.Y.Scale, titleLabel.Size.Y.Offset)
    end
    if descLabel then
        descLabel.Size = UDim2.new(1, -(14 + reservedWidth), 0, descLabel.Size.Y.Offset)
    end
end

attachElementMethods = function(api, frame, options)
    local function findChild(name)
        return frame:FindFirstChild(name, true)
    end
    if api.SetTitle == nil then
        function api:SetTitle(text)
            local label = findChild("Title")
            if label then
                label.Text = tostring(text)
            end
        end
    end
    if api.SetDesc == nil then
        function api:SetDesc(text)
            local label = findChild("Desc")
            if label then
                label.Text = tostring(text)
            else
                warn("[CloudyHub] SetDesc needs the element to be created with a Desc")
            end
        end
    end
    api.Visible = true
    function api:SetVisible(visible)
        api.Visible = visible ~= false
        frame.Visible = api.Visible
    end
    api.Locked = false
    local lockOverlay, lockLabel
    function api:SetLocked(locked, reason)
        api.Locked = locked == true
        if api.Locked and type(api.SetOpen) == "function" then
            api:SetOpen(false)
        end
        if not lockOverlay then
            if not api.Locked then
                return
            end
            lockOverlay = create("TextButton", {
                Name = "Lock",
                Size = UDim2.fromScale(1, 1),
                BackgroundColor3 = Theme.Background,
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false,
                ZIndex = 20,
                Parent = frame
            })
            addCorner(lockOverlay)
            local chip = create("Frame", {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -10, 0.5, 0),
                Size = UDim2.fromOffset(0, CHIP_HEIGHT),
                AutomaticSize = Enum.AutomaticSize.X,
                BackgroundColor3 = Theme.Card,
                BorderSizePixel = 0,
                ZIndex = 21,
                Parent = lockOverlay
            })
            addCorner(chip, UDim.new(0, CHIP_RADIUS))
            addStroke(chip)
            addPadding(chip, 8, 10)
            create("UIListLayout", {
                FillDirection = Enum.FillDirection.Horizontal,
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 6),
                Parent = chip
            })
            local lockIcon = create("ImageLabel", {
                Size = UDim2.fromOffset(14, 14),
                BackgroundTransparency = 1,
                ImageColor3 = Theme.Muted,
                ScaleType = Enum.ScaleType.Fit,
                LayoutOrder = 1,
                ZIndex = 22,
                Parent = chip
            })
            applyIcon(lockIcon, "lock")
            lockLabel = createLabel({
                Size = UDim2.new(0, 0, 1, 0),
                AutomaticSize = Enum.AutomaticSize.X,
                TextSize = 12,
                TextColor3 = Theme.Muted,
                TextTruncate = Enum.TextTruncate.None,
                LayoutOrder = 2,
                ZIndex = 22,
                Parent = chip
            })
        end
        lockLabel.Text = reason or "Locked"
        lockOverlay.Visible = api.Locked
        lockOverlay.BackgroundTransparency = api.Locked and 0.35 or 1
    end
    if options.Locked then
        api:SetLocked(true, options.LockedReason)
    end
    if options.Visible == false then
        api:SetVisible(false)
    end
end

local Tab = {}
Tab.__index = Tab

function Tab:_nextOrder()
    self._order += 1
    return self._order
end

local function createSectionChip(holder, title, window)
    local pastel = CHIP
    local chip = create("Frame", {
        Position = UDim2.fromOffset(2, 3),
        Size = UDim2.fromOffset(0, 22),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = pastel.Fill,
        BorderSizePixel = 0,
        Parent = holder
    })
    addCorner(chip, UDim.new(1, 0))
    addPadding(chip, 11, 11)
    local label = createLabel({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = string.upper(title),
        TextSize = 11,
        TextColor3 = pastel.Ink,
        TextTruncate = Enum.TextTruncate.None,
        Parent = chip
    })
    local line = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0, 14),
        Size = UDim2.new(1, -60, 0, 1),
        BackgroundColor3 = pastel.Mid,
        BackgroundTransparency = 0.5,
        BorderSizePixel = 0,
        Parent = holder
    })
    local function updateLine()
        line.Size = UDim2.new(1, -(chip.AbsoluteSize.X / window.Scale.Scale + 12), 0, 1)
    end
    chip:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateLine)
    task.defer(updateLine)
    return label
end

function Tab:Section(title)
    if type(title) == "table" then
        title = title.Name or title.Title or ""
    end
    local holder = create("Frame", {
        Size = UDim2.new(1, 0, 0, 28),
        BackgroundTransparency = 1,
        LayoutOrder = self:_nextOrder(),
        Parent = self.List
    })
    local label = createSectionChip(holder, tostring(title), self.Window)
    return registerElement(self, {}, {
        Set = function(_, text)
            label.Text = string.upper(text)
        end
    }, holder, "Section")
end

function Tab:Divider()
    local line = create("Frame", {
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = Theme.Stroke,
        BorderSizePixel = 0,
        LayoutOrder = self:_nextOrder(),
        Parent = self.List
    })
    return registerElement(self, {}, {}, line, "Divider")
end

function Tab:Label(options)
    options = normalizeOptions(options, {
        Name = "Text",
        Title = "Text"
    })
    local label = createLabel({
        Size = UDim2.new(1, 0, 0, 18),
        Text = options.Text or "",
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextColor3 = options.Color or Theme.Muted,
        LayoutOrder = self:_nextOrder(),
        Parent = self.List
    })
    addPadding(label, 2)
    local api = {
        Set = function(_, text)
            label.Text = tostring(text)
        end,
        Get = function()
            return label.Text
        end
    }
    if type(options.Update) == "function" then
        local rate, running = math.max(tonumber(options.UpdateRate) or 1, 0.05), true
        api._listeners = api._listeners or {}
        table.insert(api._listeners, function()
            running = false
        end)
        task.spawn(function()
            while running and label.Parent do
                local success, value = pcall(options.Update)
                if success and value ~= nil then
                    label.Text = tostring(value)
                elseif not success then
                    warn("[CloudyHub] label update error: " .. tostring(value))
                end
                task.wait(rate)
            end
        end)
        function api:SetUpdateRate(newRate)
            rate = math.max(tonumber(newRate) or rate, 0.05)
        end
    end
    return registerElement(self, options, api, label, "Label")
end

function Tab:Paragraph(options)
    options = normalizeOptions(options, {Title = "Name"})
    local frame = createElementFrame(self, "Frame", 0)
    frame.AutomaticSize = Enum.AutomaticSize.Y
    addPadding(frame, 14, 14, 11, 12)
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 4),
        Parent = frame
    })
    createLabel({
        Name = "Title",
        Size = UDim2.new(1, 0, 0, 14),
        Text = options.Name or "",
        LayoutOrder = 1,
        Parent = frame
    })
    local content = createLabel({
        Name = "Content",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Text = options.Content or "",
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        TextWrapped = true,
        TextTruncate = Enum.TextTruncate.None,
        TextYAlignment = Enum.TextYAlignment.Top,
        LayoutOrder = 2,
        Parent = frame
    })
    return registerElement(self, options, {
        Set = function(_, text)
            content.Text = tostring(text)
        end,
        Get = function()
            return content.Text
        end
    }, frame, "Paragraph")
end

local BUTTON_STYLE_COLORS = {
    Primary = Theme.Accent,
    Danger = Theme.Error
}

function Tab:Button(options)
    options = normalizeOptions(options, {
        Title = "Name",
        Description = "Desc"
    })
    local styleColor = BUTTON_STYLE_COLORS[options.Style]
    local isStyled = styleColor ~= nil
    local height = options.Desc and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT
    local button, stroke = createElementFrame(self, "TextButton", height, isStyled)
    button.ClipsDescendants = true
    local shine = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(-0.25, 0, 0.5, 0),
        Size = UDim2.new(0, 34, 2.4, 0),
        Rotation = 18,
        BackgroundColor3 = isStyled and Color3.new(1, 1, 1) or Theme.Accent,
        BackgroundTransparency = isStyled and 0.72 or 0.9,
        BorderSizePixel = 0,
        ZIndex = 0,
        Parent = button
    })
    button.MouseEnter:Connect(function()
        if not effectsEnabled then
            return
        end
        shine.Position = UDim2.new(-0.25, 0, 0.5, 0)
        tween(shine, {Position = UDim2.new(1.25, 0, 0.5, 0)}, 0.65, Enum.EasingStyle.Quad)
    end)
    if isStyled then
        button.BackgroundColor3 = Color3.new(1, 1, 1)
        button.BackgroundTransparency = 0.06
        addGradient(button, options.Style == "Primary" and Theme.AccentSoft or styleColor, styleColor, 90)
        stroke.Color = styleColor
        stroke.Transparency = 0.4
        button.MouseEnter:Connect(function()
            tween(button, {BackgroundTransparency = 0}, 0.12)
            tween(stroke, {Transparency = 0}, 0.12)
        end)
        button.MouseLeave:Connect(function()
            tween(button, {BackgroundTransparency = 0.06}, 0.25)
            tween(stroke, {Transparency = 0.4}, 0.25)
        end)
    else
        bindHoverStroke(button, stroke)
    end
    local textColor = isStyled and Theme.OnAccent or Theme.Text
    local iconShift = 0
    if options.Icon then
        createIcon(button, options.Icon, isStyled and Theme.OnAccent or Theme.Accent, UDim2.new(0, 14, 0.5, 0))
        iconShift = 26
    end
    local titleLabel = createTitleLabels(button, options.Name or "Button", options.Desc, 30)
    if iconShift > 0 then
        for _, child in ipairs(button:GetChildren()) do
            if child:IsA("TextLabel") then
                child.Position += UDim2.fromOffset(iconShift, 0)
                child.Size -= UDim2.fromOffset(iconShift, 0)
            end
        end
    end
    if isStyled then
        for _, child in ipairs(button:GetChildren()) do
            if child:IsA("TextLabel") then
                child.TextColor3 = textColor
            end
        end
    end
    createIcon(button, "chevron-right", isStyled and Theme.OnAccent or Theme.Muted, UDim2.new(1, -30, 0.5, 0))
    button.MouseButton1Click:Connect(function()
        playSound("Click")
        spawnRipple(button, isStyled and Theme.OnAccent or Theme.Accent)
        safeCall(options.Callback)
    end)
    local api = {}
    function api:SetText(text)
        titleLabel.Text = tostring(text)
    end
    api.SetTitle = api.SetText
    function api:Run()
        safeCall(options.Callback)
    end
    return registerElement(self, options, api, button, "Button")
end

function Tab:Toggle(options)
    local frame, stroke
    options, frame, stroke = beginElement(self, options, {
        Title = "Name",
        Description = "Desc",
        CurrentValue = "Default",
        Value = "Default"
    }, "TextButton", 56, "Toggle")
    local trackWidth = isTouch and 44 or 36
    local knobSize = isTouch and 18 or 14
    local track = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(trackWidth, isTouch and 24 or 20),
        BackgroundColor3 = Theme.Track,
        BorderSizePixel = 0,
        Parent = frame
    })
    addCorner(track, UDim.new(1, 0))
    addStroke(track, Theme.Stroke)
    local knob = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 3, 0.5, 0),
        Size = UDim2.fromOffset(knobSize, knobSize),
        BackgroundColor3 = Theme.Knob,
        BorderSizePixel = 0,
        Parent = track
    })
    addCorner(knob, UDim.new(1, 0))
    local glow = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, 24, 1, 24),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = Theme.Accent,
        ImageTransparency = 1,
        ZIndex = 0,
        Parent = track
    })
    local api = {
        Value = options.Default == true
    }
    local function refresh(animate)
        local isOn = api.Value
        local duration = animate and 0.25 or 0
        tween(track, {
            BackgroundColor3 = isOn and Theme.Accent or Theme.Track
        }, duration)
        tween(glow, {
            ImageTransparency = isOn and 0.7 or 1
        }, duration)
        local knobTarget = isOn and UDim2.new(0, trackWidth - 3 - knobSize, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
        if animate then
            spring(knob, "Position", knobTarget, 24, 0.6)
        else
            knob.Position = knobTarget
        end
        if animate then
            tween(knob, {
                Size = UDim2.fromOffset(knobSize + 4, knobSize - 2)
            }, 0.08)
            task.delay(0.08, function()
                tween(knob, {
                    Size = UDim2.fromOffset(knobSize, knobSize)
                }, 0.2, Enum.EasingStyle.Quint)
            end)
        end
    end
    local clicking = false
    function api:Set(value, silent)
        value = value == true
        if value == api.Value then
            return
        end
        api.Value = value
        refresh(true)
        if value then
            burstSparks(track, Theme.Accent)
        end
        if not clicking then
            flashStroke(stroke)
        end
        if not silent then
            safeCall(options.Callback, value)
        end
    end
    function api:Get()
        return api.Value
    end
    refresh(false)
    frame.MouseButton1Click:Connect(function()
        playSound(api.Value and "ToggleOff" or "ToggleOn")
        clicking = true
        api:Set(not api.Value)
        clicking = false
    end)
    local registered = registerElement(self, options, api, frame, "Toggle")
    if api.Value then
        safeCall(options.Callback, true)
    end
    return registered
end

function Tab:Slider(options)
    options = normalizeOptions(options, {
        Title = "Name",
        Description = "Desc",
        CurrentValue = "Default",
        Value = "Default",
        Increment = "Step"
    })
    local minValue = math.min(options.Min or 0, options.Max or 100)
    local maxValue = math.max(options.Min or 0, options.Max or 100)
    local step = options.Step or 1
    local suffix = options.Suffix or ""
    local snapper = createValueSnapper(minValue, maxValue, step)
    local height = ROW_HEIGHT_WITH_DESC + (options.Desc and 18 or 0)
    local frame, stroke = createElementFrame(self, "Frame", height)
    bindHoverStroke(frame, stroke)
    createLabel({
        Name = "Title",
        Position = UDim2.fromOffset(14, 12),
        Size = UDim2.new(1, -120, 0, 18),
        Text = options.Name or "Slider",
        Parent = frame
    })
    if options.Desc then
        createLabel({
            Name = "Desc",
            Position = UDim2.fromOffset(14, 31),
            Size = UDim2.new(1, -28, 0, 17),
            Text = options.Desc,
            TextSize = 13,
            FontFace = Fonts.Regular,
            TextColor3 = Theme.Muted,
            Parent = frame
        })
    end
    local valueChip = create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -10, 0, 9),
        Size = UDim2.fromOffset(40, 24),
        BackgroundColor3 = Theme.Surface,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = frame
    })
    addCorner(valueChip, UDim.new(0, CHIP_RADIUS))
    local chipStroke = addStroke(valueChip)
    local roller = createRollingText(valueChip, {
        TextSize = 13,
        TextColor3 = Theme.AccentText,
        Alignment = Enum.HorizontalAlignment.Center
    })
    local valueInput = create("TextBox", {
        Position = UDim2.fromOffset(9, 0),
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = Theme.Text,
        TextSize = 13,
        FontFace = Fonts.Medium,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        Visible = false,
        Parent = valueChip
    })
    create("UISizeConstraint", {
        MinSize = Vector2.new(14, 0),
        Parent = valueInput
    })
    local suffixLabel = createLabel({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = suffix,
        TextSize = 13,
        TextColor3 = Theme.AccentText,
        TextTruncate = Enum.TextTruncate.None,
        Visible = false,
        Parent = valueChip
    })
    local chipButton = create("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 2,
        Parent = valueChip
    })
    local editing = false
    local function updateChipSize(instant)
        local width
        if editing then
            width = 9 + valueInput.AbsoluteSize.X / self.Window.Scale.Scale + suffixLabel.TextBounds.X + 9
            suffixLabel.Position = UDim2.fromOffset(9 + valueInput.AbsoluteSize.X / self.Window.Scale.Scale, 0)
        else
            width = roller:Width() + 18
        end
        width = math.max(width, 36)
        if instant then
            valueChip.Size = UDim2.fromOffset(width, 24)
        else
            tween(valueChip, {Size = UDim2.fromOffset(width, 24)}, 0.2)
        end
    end
    roller.Changed = function()
        if not editing then
            updateChipSize(false)
        end
    end
    valueInput:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if editing then
            updateChipSize(false)
        end
    end)
    local track = create("Frame", {
        Position = UDim2.new(0, 14, 0, height - 19),
        Size = UDim2.new(1, -28, 0, 6),
        BackgroundColor3 = Theme.Track,
        BorderSizePixel = 0,
        Parent = frame
    })
    addCorner(track, UDim.new(1, 0))
    local fill = create("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = track
    })
    addCorner(fill, UDim.new(1, 0))
    addGradient(fill, Theme.AccentSoft, Theme.Accent, 0)
    local thumbGlow = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(28, 28),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = Theme.Accent,
        ImageTransparency = 0.85,
        ZIndex = 2,
        Parent = track
    })
    local thumb = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(12, 12),
        BackgroundColor3 = Theme.Knob,
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = track
    })
    addCorner(thumb, UDim.new(1, 0))
    addStroke(thumb, Theme.Accent, 0, 2.5)
    local dragZone = create("TextButton", {
        Position = UDim2.new(0, 8, 0, height - (isTouch and 37 or 31)),
        Size = UDim2.new(1, -16, 0, isTouch and 40 or 28),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 4,
        Parent = frame
    })
    local api = {
        Value = math.clamp(options.Default or minValue, minValue, maxValue)
    }
    local dragging = false
    local lastTick = 0
    chipButton.MouseEnter:Connect(function()
        tween(chipStroke, {Color = Theme.StrokeHover}, 0.12)
    end)
    chipButton.MouseLeave:Connect(function()
        if not valueInput:IsFocused() then
            tween(chipStroke, {Color = Theme.Stroke}, 0.2)
        end
    end)
    chipButton.MouseButton1Click:Connect(function()
        editing = true
        valueInput.Text = snapper.format(api.Value)
        roller.Frame.Visible = false
        valueInput.Visible = true
        suffixLabel.Visible = suffix ~= ""
        chipButton.Visible = false
        tween(chipStroke, {Color = Theme.StrokeHover}, 0.12)
        valueInput:CaptureFocus()
        task.defer(updateChipSize, false)
    end)
    valueInput.FocusLost:Connect(function()
        local typedValue = tonumber(valueInput.Text)
        editing = false
        valueInput.Visible = false
        suffixLabel.Visible = false
        roller.Frame.Visible = true
        chipButton.Visible = true
        tween(chipStroke, {Color = Theme.Stroke}, 0.2)
        if typedValue then
            api:Set(typedValue)
        end
        updateChipSize(false)
    end)
    dragZone.MouseEnter:Connect(function()
        if not dragging then
            tween(thumbGlow, {
                ImageTransparency = 0.78,
                Size = UDim2.fromOffset(34, 34)
            }, 0.15)
        end
    end)
    dragZone.MouseLeave:Connect(function()
        if not dragging then
            tween(thumbGlow, {
                ImageTransparency = 0.85,
                Size = UDim2.fromOffset(28, 28)
            }, 0.2)
        end
    end)
    local snap = snapper.snap
    local function getFraction()
        return maxValue - minValue == 0 and 0 or (api.Value - minValue) / (maxValue - minValue)
    end
    local function moveVisuals(fraction, duration, easingStyle)
        easingStyle = easingStyle or Enum.EasingStyle.Linear
        tween(fill, {Size = UDim2.new(fraction, 0, 1, 0)}, duration, easingStyle)
        tween(thumb, {Position = UDim2.new(fraction, 0, 0.5, 0)}, duration, easingStyle)
        tween(thumbGlow, {Position = UDim2.new(fraction, 0, 0.5, 0)}, duration, easingStyle)
    end
    local function syncVisuals(duration, easingStyle)
        moveVisuals(getFraction(), duration, easingStyle)
        roller:Set(snapper.format(api.Value) .. suffix)
    end
    local function animateJump(previousFraction)
        local fraction = getFraction()
        local trackWidthPixels = math.max(track.AbsoluteSize.X, 1)
        local overshoot = (fraction >= previousFraction and 1 or -1) * (5 / trackWidthPixels)
        moveVisuals(math.clamp(fraction + overshoot, 0, 1), 0.22, Enum.EasingStyle.Quint)
        task.delay(0.22, function()
            if not dragging then
                moveVisuals(getFraction(), 0.18, Enum.EasingStyle.Quint)
            end
        end)
        roller:Set(snapper.format(api.Value) .. suffix)
    end
    local function pulseThumb()
        tween(thumb, {Size = UDim2.fromOffset(14, 12)}, 0.08)
        tween(thumbGlow, {
            Size = UDim2.fromOffset(32, 32),
            ImageTransparency = 0.78
        }, 0.12)
        task.delay(0.1, function()
            tween(thumb, {Size = UDim2.fromOffset(12, 12)}, 0.25, Enum.EasingStyle.Quint)
            tween(thumbGlow, {
                Size = UDim2.fromOffset(28, 28),
                ImageTransparency = 0.85
            }, 0.25)
        end)
    end
    function api:Set(value, silent)
        value = snap(tonumber(value) or minValue)
        if value == api.Value then
            return
        end
        local previousFraction = getFraction()
        api.Value = value
        if dragging then
            syncVisuals(0.05)
            local now = os.clock()
            if now - lastTick > 0.045 then
                lastTick = now
                playSound("Tick", 0.85 + getFraction() * 0.5)
            end
        else
            animateJump(previousFraction)
            pulseThumb()
            flashStroke(stroke)
        end
        if not silent then
            safeCall(options.Callback, value)
        end
    end
    function api:Get()
        return api.Value
    end
    local function setFromPointerX(pointerX)
        local width = track.AbsoluteSize.X
        if width <= 0 then
            return
        end
        local fraction = math.clamp((pointerX - track.AbsolutePosition.X) / width, 0, 1)
        api:Set(minValue + (maxValue - minValue) * fraction)
    end
    dragZone.InputBegan:Connect(function(input)
        if isPointerPress(input) then
            dragging = true
            self.List.ScrollingEnabled = false
            tween(thumb, {Size = UDim2.fromOffset(16, 16)}, 0.15, Enum.EasingStyle.Quint)
            tween(thumbGlow, {
                Size = UDim2.fromOffset(44, 44),
                ImageTransparency = 0.7
            }, 0.15)
            setFromPointerX(getPointerPosition().X)
        end
    end)
    self.Window:_listen("Changed", function(input)
        if dragging and isPointerMove(input) then
            setFromPointerX(getPointerPosition().X)
        end
    end, api)
    self.Window:_listen("Ended", function(input)
        if dragging and isPointerPress(input) then
            dragging = false
            self.List.ScrollingEnabled = true
            tween(thumb, {Size = UDim2.fromOffset(12, 12)}, 0.2)
            tween(thumbGlow, {
                Size = UDim2.fromOffset(28, 28),
                ImageTransparency = 0.85
            }, 0.2)
            safeCall(options.OnRelease, api.Value)
            burstSparks(thumb, Theme.Accent)
        end
    end, api)
    api.Value = snap(api.Value)
    syncVisuals(0)
    task.defer(updateChipSize, true)
    return registerElement(self, options, api, frame, "Slider")
end

function Tab:Dropdown(options)
    options = normalizeOptions(options, {
        Title = "Name",
        Description = "Desc",
        CurrentOption = "Default",
        Value = "Default",
        MultipleOptions = "Multi",
        Values = "Options"
    })
    if options.Multi and type(options.Default) ~= "table" and options.Default ~= nil then
        options.Default = {options.Default}
    elseif not options.Multi and type(options.Default) == "table" then
        options.Default = options.Default[1]
    end
    local isMulti = options.Multi == true
    local optionList = options.Options or {}
    local frame, stroke, baseHeight
    options, frame, stroke, baseHeight = beginElement(self, options, {}, "Frame")
    frame.ClipsDescendants = true
    local headerButton = create("TextButton", {
        Size = UDim2.new(1, 0, 0, baseHeight),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        Parent = frame
    })
    local titleLabel, descLabel = createTitleLabels(headerButton, options.Name or "Dropdown", options.Desc, 180)
    local valueChip = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(60, CHIP_HEIGHT),
        BackgroundColor3 = Theme.Surface,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = headerButton
    })
    addCorner(valueChip, UDim.new(0, CHIP_RADIUS))
    local chipStroke = addStroke(valueChip)
    local valueLabel = createLabel({
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -34, 1, 0),
        TextColor3 = Theme.Muted,
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.None,
        ClipsDescendants = true,
        Parent = valueChip
    })
    local chevron = createChevron(valueChip, 1, -6)
    local measureLabel = createLabel({
        Size = UDim2.fromOffset(0, CHIP_HEIGHT),
        AutomaticSize = Enum.AutomaticSize.X,
        TextSize = 13,
        Visible = false,
        Parent = valueChip
    })
    local displayText = ""
    local function truncateDisplay()
        measureLabel.Text = displayText
        if measureLabel.TextBounds.X <= 146 then
            return displayText
        end
        local characterCount = utf8.len(displayText)
        local function prefix(count)
            if not characterCount then
                return displayText:sub(1, count)
            end
            return displayText:sub(1, (utf8.offset(displayText, count + 1) or string.len(displayText) + 1) - 1)
        end
        local low, high = 0, (characterCount or string.len(displayText)) - 1
        while low < high do
            local middle = math.ceil((low + high) / 2)
            measureLabel.Text = prefix(middle) .. ".."
            if measureLabel.TextBounds.X <= 146 then
                low = middle
            else
                high = middle - 1
            end
        end
        return prefix(low) .. ".."
    end
    local function updateChipSize(instant)
        local width = math.clamp(valueLabel.TextBounds.X + 10 + 34, 60, 190)
        resizeTitleLabels(titleLabel, descLabel, width + 20)
        if instant then
            valueChip.Size = UDim2.fromOffset(width, CHIP_HEIGHT)
        else
            tween(valueChip, {Size = UDim2.fromOffset(width, CHIP_HEIGHT)}, 0.2)
        end
    end
    valueLabel:GetPropertyChangedSignal("TextBounds"):Connect(function()
        updateChipSize(false)
    end)
    local optionsHolder = create("Frame", {
        Position = UDim2.new(0, 10, 0, baseHeight),
        Size = UDim2.new(1, -20, 0, 0),
        BackgroundTransparency = 1,
        Parent = frame
    })
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 4),
        Parent = optionsHolder
    })
    local api = {
        Open = false
    }
    local selected = {}
    local optionEntries, searchQuery = {}, ""
    local searchAfter = options.SearchAfter or 6
    local placeholder = options.Placeholder or "None"
    local searchBox = create("Frame", {
        Size = UDim2.new(1, 0, 0, OPTION_HEIGHT),
        BackgroundColor3 = Theme.Surface,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        LayoutOrder = 0,
        Visible = false,
        Parent = optionsHolder
    })
    addCorner(searchBox, UDim.new(0, CHIP_RADIUS))
    local searchStroke = addStroke(searchBox, Theme.Stroke, 1)
    local searchInput = create("TextBox", {
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -20, 1, 0),
        BackgroundTransparency = 1,
        Text = "",
        PlaceholderText = "Search",
        PlaceholderColor3 = Theme.Muted,
        TextColor3 = Theme.Text,
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        TextTransparency = 1,
        Parent = searchBox
    })
    local function matchesSearch(option)
        return searchQuery == "" or string.find(string.lower(tostring(option)), searchQuery, 1, true) ~= nil
    end
    if isMulti then
        for _, value in ipairs(options.Default or {}) do
            selected[value] = true
        end
    elseif options.Default ~= nil then
        selected[options.Default] = true
    end
    local function getSelection()
        if isMulti then
            local result = {}
            for _, option in ipairs(optionList) do
                if selected[option] then
                    table.insert(result, option)
                end
            end
            return result
        end
        for _, option in ipairs(optionList) do
            if selected[option] then
                return option
            end
        end
        return nil
    end
    local function refreshSelection()
        local selection = getSelection()
        if isMulti then
            local names = {}
            for index, value in ipairs(selection) do
                names[index] = tostring(value)
            end
            displayText = rawlen(names) > 0 and table.concat(names, ", ") or placeholder
        else
            displayText = selection ~= nil and tostring(selection) or placeholder
        end
        valueLabel.Text = truncateDisplay()
        for option, entry in pairs(optionEntries) do
            local isSelected = selected[option] == true
            if entry.On ~= isSelected then
                entry.On = isSelected
                tween(entry.Label, {
                    TextColor3 = isSelected and Theme.AccentText or Theme.Muted
                }, 0.15)
                if api.Open then
                    tween(entry.Check, {
                        ImageTransparency = isSelected and 0 or 1
                    }, 0.15)
                    tween(entry.CheckScale, {
                        Scale = isSelected and 1 or 0.6
                    }, isSelected and 0.3 or 0.15, isSelected and Enum.EasingStyle.Quint or Enum.EasingStyle.Quint)
                end
            end
        end
    end
    local function countVisibleOptions()
        local count = 0
        for _, option in ipairs(optionList) do
            if matchesSearch(option) then
                count += 1
            end
        end
        return count
    end
    local function applyFilter()
        for option, entry in pairs(optionEntries) do
            entry.Frame.Visible = matchesSearch(option)
        end
    end
    local function computeOpenHeight()
        local rows = countVisibleOptions() + (searchBox.Visible and 1 or 0)
        return baseHeight + rows * (OPTION_HEIGHT + 4) + 8
    end
    local function setOpen(open)
        if open ~= api.Open then
            playSound(open and "PopUp" or "PopDown")
        end
        api.Open = open
        searchBox.Visible = rawlen(optionList) > searchAfter
        if not open then
            searchQuery = ""
            searchInput.Text = ""
            applyFilter()
        end
        tween(frame, {
            Size = UDim2.new(1, 0, 0, open and computeOpenHeight() or baseHeight)
        }, 0.3, Enum.EasingStyle.Quint)
        tween(searchBox, {BackgroundTransparency = open and 0 or 1}, 0.2)
        tween(searchStroke, {Transparency = open and 0 or 1}, 0.2)
        tween(searchInput, {TextTransparency = open and 0 or 1}, 0.2)
        chevron:Set(open)
        tween(chipStroke, {
            Color = open and Theme.StrokeHover or Theme.Stroke
        }, 0.2)
        local function animateEntry(entry)
            if not entry.Stroke then
                entry.Stroke = addStroke(entry.Frame, Theme.Stroke, 1)
            end
            local showCheck = open and entry.On
            tween(entry.Check, {ImageTransparency = showCheck and 0 or 1}, 0.18)
            entry.CheckScale.Scale = showCheck and 1 or 0.6
            tween(entry.Label, {TextTransparency = open and 0 or 1}, 0.18)
            tween(entry.Stroke, {Transparency = open and 0 or 1}, 0.18)
            tween(entry.Frame, {BackgroundTransparency = open and 0 or 1}, 0.18)
        end
        if open then
            local generation = (api._openGeneration or 0) + 1
            api._openGeneration = generation
            task.spawn(function()
                local isFirst = true
                for _, option in ipairs(optionList) do
                    local entry = optionEntries[option]
                    if entry and entry.Frame.Visible then
                        if not isFirst then
                            task.wait(0.025)
                            if api._openGeneration ~= generation or not api.Open then
                                return
                            end
                        end
                        isFirst = false
                        animateEntry(entry)
                    end
                end
            end)
        else
            local generation = (api._openGeneration or 0) + 1
            api._openGeneration = generation
            local visibleEntries = {}
            for _, option in ipairs(optionList) do
                local entry = optionEntries[option]
                if entry and entry.Frame.Visible then
                    table.insert(visibleEntries, entry)
                end
            end
            task.spawn(function()
                for index = rawlen(visibleEntries), 1, -1 do
                    animateEntry(visibleEntries[index])
                    if index > 1 then
                        task.wait(0.015)
                        if api._openGeneration ~= generation or api.Open then
                            return
                        end
                    end
                end
            end)
        end
    end
    local function rebuildOptions()
        local indexByOption = {}
        for index, option in ipairs(optionList) do
            indexByOption[option] = index
        end
        for option, entry in pairs(optionEntries) do
            if not indexByOption[option] then
                entry.Frame:Destroy()
                optionEntries[option] = nil
            end
        end
        for index, option in ipairs(optionList) do
            local existing = optionEntries[option]
            if existing then
                existing.Frame.LayoutOrder = index
                continue
            end
            local entryFrame = create("TextButton", {
                Size = UDim2.new(1, 0, 0, OPTION_HEIGHT),
                BackgroundColor3 = Theme.Surface,
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = index,
                Parent = optionsHolder
            })
            addCorner(entryFrame, UDim.new(0, CHIP_RADIUS))
            local check = create("ImageLabel", {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -10, 0.5, 0),
                Size = UDim2.fromOffset(14, 14),
                BackgroundTransparency = 1,
                ImageColor3 = Theme.Accent,
                ImageTransparency = 1,
                ScaleType = Enum.ScaleType.Fit,
                Parent = entryFrame
            })
            applyIcon(check, "check")
            local checkScale = create("UIScale", {
                Scale = 0.6,
                Parent = check
            })
            local entryLabel = createLabel({
                Position = UDim2.fromOffset(12, -1),
                Size = UDim2.new(1, -36, 1, 0),
                Text = tostring(option),
                TextSize = 13,
                TextColor3 = Theme.Muted,
                TextTransparency = 1,
                Parent = entryFrame
            })
            entryFrame.MouseEnter:Connect(function()
                tween(entryLabel, {TextColor3 = Theme.Text}, 0.15)
                local entry = optionEntries[option]
                if entry and entry.Stroke then
                    tween(entry.Stroke, {Color = Theme.StrokeHover}, 0.12)
                end
            end)
            entryFrame.MouseLeave:Connect(function()
                tween(entryLabel, {
                    TextColor3 = selected[option] and Theme.AccentText or Theme.Muted
                }, 0.2)
                local entry = optionEntries[option]
                if entry and entry.Stroke then
                    tween(entry.Stroke, {Color = Theme.Stroke}, 0.2)
                end
            end)
            entryFrame.MouseButton1Click:Connect(function()
                if selected[option] then
                    selected[option] = nil
                else
                    if not isMulti then
                        selected = {}
                    end
                    selected[option] = true
                end
                refreshSelection()
                safeCall(options.Callback, getSelection())
                if not isMulti and selected[option] then
                    setOpen(false)
                end
            end)
            optionEntries[option] = {
                Frame = entryFrame,
                Label = entryLabel,
                Check = check,
                CheckScale = checkScale,
                Stroke = nil,
                On = nil
            }
        end
        applyFilter()
        if api.Open then
            frame.Size = UDim2.new(1, 0, 0, computeOpenHeight())
        end
    end
    function api:Set(value, silent)
        selected = {}
        if isMulti then
            for _, entry in ipairs(type(value) == "table" and value or {value}) do
                selected[entry] = true
            end
        elseif value ~= nil then
            selected[value] = true
        end
        refreshSelection()
        flashStroke(stroke)
        if not silent then
            safeCall(options.Callback, getSelection())
        end
    end
    function api:Get()
        return getSelection()
    end
    function api:Refresh(newOptions, keepSelection)
        optionList = newOptions or {}
        if not keepSelection then
            selected = {}
        end
        rebuildOptions()
        refreshSelection()
        if api.Open then
            setOpen(true)
        end
    end
    function api:SetOpen(open)
        setOpen(open == true)
    end
    headerButton.MouseButton1Click:Connect(function()
        setOpen(not api.Open)
    end)
    searchInput:GetPropertyChangedSignal("Text"):Connect(function()
        searchQuery = string.lower(searchInput.Text)
        applyFilter()
        if api.Open then
            tween(frame, {
                Size = UDim2.new(1, 0, 0, computeOpenHeight())
            }, 0.2, Enum.EasingStyle.Quint)
        end
    end)
    rebuildOptions()
    refreshSelection()
    task.defer(updateChipSize, true)
    return registerElement(self, options, api, frame, "Dropdown")
end

function Tab:Input(options)
    local frame, stroke, _, titleLabel, descLabel
    options, frame, stroke, _, titleLabel, descLabel = beginElement(self, options, {
        Title = "Name",
        Description = "Desc",
        PlaceholderText = "Placeholder",
        CurrentValue = "Default",
        Value = "Default"
    }, "Frame", 160, "Input")
    local field = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(170, 30),
        BackgroundColor3 = Theme.Surface,
        BorderSizePixel = 0,
        Parent = frame
    })
    addCorner(field, UDim.new(0, CHIP_RADIUS))
    local fieldStroke = addStroke(field)
    local icon = options.Icon
    if icon then
        createIcon(field, icon, Theme.Muted, UDim2.new(0, 8, 0.5, 0))
    end
    local maxLength = tonumber(options.MaxLength)
    local function limitText(text)
        text = tostring(text or "")
        if maxLength and string.len(text) > maxLength then
            return text:sub(1, maxLength)
        end
        return text
    end
    local textBox = create("TextBox", {
        Position = UDim2.fromOffset(icon and 30 or 8, 0),
        Size = UDim2.new(1, icon and -38 or -16, 1, 0),
        BackgroundTransparency = 1,
        Text = limitText(options.Default),
        PlaceholderText = options.Placeholder or "",
        PlaceholderColor3 = Theme.Muted,
        TextColor3 = Theme.Text,
        TextSize = 14,
        FontFace = Fonts.Regular,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = options.ClearOnFocus == true,
        TextTruncate = Enum.TextTruncate.None,
        ClipsDescendants = true,
        Parent = field
    })
    field.ClipsDescendants = true
    local focused = false
    local textOffset = (icon and 30 or 8) + 8
    local function updateFieldSize(instant)
        local frameWidth = frame.AbsoluteSize.X / self.Window.Scale.Scale
        local maxWidth = math.clamp(frameWidth - 14 - 110 - 20, 100, 200)
        local text = textBox.Text
        local textWidth = textBox.TextBounds.X
        if string.len(text) == 0 then
            textWidth = math.min(textBox.TextBounds.X, 90)
        end
        local width = math.clamp(textWidth + textOffset + 12, 90, maxWidth) + (focused and 8 or 0)
        width = math.min(width, maxWidth + 8)
        resizeTitleLabels(titleLabel, descLabel, width + 20)
        if instant then
            field.Size = UDim2.fromOffset(width, 30)
        else
            tween(field, {Size = UDim2.fromOffset(width, 30)}, 0.18)
        end
    end
    frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        updateFieldSize(true)
    end)
    textBox:GetPropertyChangedSignal("Text"):Connect(function()
        local limited = limitText(textBox.Text)
        if limited ~= textBox.Text then
            textBox.Text = limited
            return
        end
        updateFieldSize(false)
        if textBox:IsFocused() then
            safeCall(options.OnChanged, textBox.Text)
        end
    end)
    textBox:GetPropertyChangedSignal("TextBounds"):Connect(function()
        updateFieldSize(false)
    end)
    task.defer(updateFieldSize, true)
    textBox.Focused:Connect(function()
        focused = true
        tween(fieldStroke, {Color = Theme.Accent}, 0.15)
        updateFieldSize(false)
    end)
    textBox.FocusLost:Connect(function(enterPressed)
        focused = false
        tween(fieldStroke, {Color = Theme.Stroke}, 0.15)
        updateFieldSize(false)
        if options.Numeric and not tonumber(textBox.Text) then
            textBox.Text = ""
            return
        end
        safeCall(options.Callback, textBox.Text, enterPressed)
    end)
    local api = {}
    function api:Set(value, silent)
        textBox.Text = limitText(value)
        flashStroke(stroke)
        if not silent then
            safeCall(options.Callback, textBox.Text, false)
        end
    end
    function api:Get()
        return textBox.Text
    end
    function api:SetPlaceholder(text)
        textBox.PlaceholderText = tostring(text)
    end
    return registerElement(self, options, api, frame, "Input")
end

function Tab:Keybind(options)
    local frame, stroke, _, titleLabel, descLabel
    options, frame, stroke, _, titleLabel, descLabel = beginElement(self, options, {
        Title = "Name",
        Description = "Desc",
        CurrentKeybind = "Default",
        Value = "Default"
    }, "Frame", 110, "Keybind")
    options.Default = parseKeyCode(options.Default)
    local isHoldMode = options.Mode == "Hold"
    local chipButton = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(44, CHIP_HEIGHT),
        BackgroundColor3 = Theme.Surface,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ClipsDescendants = true,
        Parent = frame
    })
    addCorner(chipButton, UDim.new(0, CHIP_RADIUS))
    local chipStroke = addStroke(chipButton)
    local keyLabel = createLabel({
        Size = UDim2.new(1, 0, 1, 0),
        TextSize = 13,
        TextColor3 = Theme.Muted,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        Parent = chipButton
    })
    local api = {
        Value = options.Default,
        Listening = false,
        Held = false
    }
    local function updateChipSize(instant)
        local width = math.max(keyLabel.TextBounds.X + 20, isTouch and 44 or 36)
        resizeTitleLabels(titleLabel, descLabel, width + 20)
        if instant then
            chipButton.Size = UDim2.fromOffset(width, CHIP_HEIGHT)
        else
            tween(chipButton, {Size = UDim2.fromOffset(width, CHIP_HEIGHT)}, 0.2)
        end
    end
    keyLabel:GetPropertyChangedSignal("TextBounds"):Connect(function()
        updateChipSize(false)
    end)
    local function refreshDisplay()
        keyLabel.Text = api.Listening and "..." or getKeyName(api.Value)
        tween(chipStroke, {
            Color = api.Listening and Theme.Accent or Theme.Stroke
        }, 0.15)
        tween(keyLabel, {
            TextColor3 = api.Listening and Theme.AccentText or Theme.Muted
        }, 0.15)
    end
    local function releaseHeld()
        if api.Held then
            api.Held = false
            safeCall(options.Callback, false)
        end
    end
    function api:Set(keyCode, silent)
        local wasListening = api.Listening
        releaseHeld()
        keyCode = parseKeyCode(keyCode)
        api.Value = keyCode
        api.Listening = false
        refreshDisplay()
        if not wasListening then
            flashStroke(stroke)
        end
        if not silent then
            safeCall(options.OnChanged, keyCode)
        end
    end
    chipButton.MouseButton1Click:Connect(function()
        api.Listening = not api.Listening
        refreshDisplay()
    end)
    self.Window:_listen("Began", function(input, processed)
        if input.UserInputType ~= Enum.UserInputType.Keyboard then
            return
        end
        if api.Listening and UserInputService:GetFocusedTextBox() then
            api.Listening = false
            refreshDisplay()
            return
        end
        if api.Listening then
            self.Window._consumedKey = input.KeyCode
            self.Window._consumedAt = os.clock()
            if input.KeyCode == Enum.KeyCode.Escape then
                api.Listening = false
                refreshDisplay()
            elseif input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.Delete then
                api:Set(nil)
            else
                api:Set(input.KeyCode)
            end
            return
        end
        if processed or api.Locked or api.Value == nil or input.KeyCode ~= api.Value then
            return
        end
        if isHoldMode then
            api.Held = true
            safeCall(options.Callback, true)
        else
            safeCall(options.Callback, input.KeyCode)
        end
    end, api)
    if isHoldMode then
        self.Window:_listen("Ended", function(input)
            if input.KeyCode == api.Value then
                releaseHeld()
            end
        end, api)
    end
    refreshDisplay()
    task.defer(updateChipSize, true)
    function api:Get()
        return api.Value
    end
    return registerElement(self, options, api, frame, "Keybind", "OnChanged")
end

local HASH = string.char(35)
local HEX_PATTERN = "^%s*" .. HASH .. "?(%x%x)(%x%x)(%x%x)%s*$"

function Tab:ColorPicker(options)
    local frame, stroke, rowHeight
    options, frame, stroke, rowHeight = beginElement(self, options, {
        Title = "Name",
        Description = "Desc",
        Color = "Default",
        CurrentValue = "Default",
        Value = "Default"
    }, "Frame")
    frame.ClipsDescendants = true
    local headerButton = create("TextButton", {
        Size = UDim2.new(1, 0, 0, rowHeight),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        Parent = frame
    })
    createTitleLabels(headerButton, options.Name or "Color", options.Desc, 90)
    local swatch = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -34, 0.5, 0),
        Size = UDim2.fromOffset(36, 20),
        BorderSizePixel = 0,
        Parent = headerButton
    })
    addCorner(swatch, UDim.new(0, 6))
    swatch:SetAttribute("NoTheme", true)
    addStroke(swatch, Theme.Stroke)
    local chevron = createChevron(headerButton, 1, -12)
    local pickerHolder = create("Frame", {
        Position = UDim2.fromOffset(14, rowHeight + 2),
        Size = UDim2.new(1, -28, 0, 156),
        BackgroundTransparency = 1,
        Visible = false,
        Parent = frame
    })
    local saturationArea = create("TextButton", {
        Size = UDim2.new(1, -30, 0, 110),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ClipsDescendants = true,
        Parent = pickerHolder
    })
    addCorner(saturationArea, UDim.new(0, 6))
    local saturationGradient = create("UIGradient", {
        Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 0, 0)),
        Parent = saturationArea
    })
    saturationGradient:SetAttribute("NoTheme", true)
    local valueOverlay = create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        Parent = saturationArea
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(1, 0)
        }),
        Rotation = 90,
        Parent = valueOverlay
    })
    local areaCursor = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(10, 10),
        BackgroundTransparency = 1,
        ZIndex = 3,
        Parent = saturationArea
    })
    addCorner(areaCursor, UDim.new(1, 0))
    addStroke(areaCursor, Color3.new(1, 1, 1), 0, 2)
    local hueBar = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 0, 0, 0),
        Size = UDim2.fromOffset(14, 110),
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        Parent = pickerHolder
    })
    addCorner(hueBar, UDim.new(0, 6))
    create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
            ColorSequenceKeypoint.new(0.166666666666667, Color3.fromRGB(255, 255, 0)),
            ColorSequenceKeypoint.new(0.333333333333333, Color3.fromRGB(0, 255, 0)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 255, 255)),
            ColorSequenceKeypoint.new(0.666666666666667, Color3.fromRGB(0, 0, 255)),
            ColorSequenceKeypoint.new(0.833333333333333, Color3.fromRGB(255, 0, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0))
        }),
        Rotation = 90,
        Parent = hueBar
    })
    local hueCursor = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.fromOffset(18, 5),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = hueBar
    })
    addCorner(hueCursor, UDim.new(1, 0))
    addStroke(hueCursor, Theme.Text, 0.5)
    local hexField = create("Frame", {
        Position = UDim2.fromOffset(6, 122),
        Size = UDim2.fromOffset(118, 28),
        BackgroundColor3 = Theme.Surface,
        BorderSizePixel = 0,
        Parent = pickerHolder
    })
    addCorner(hexField, UDim.new(0, CHIP_RADIUS))
    local hexStroke = addStroke(hexField)
    local hexInput = create("TextBox", {
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -24, 1, 0),
        BackgroundTransparency = 1,
        Text = "",
        TextTruncate = Enum.TextTruncate.None,
        ClipsDescendants = false,
        TextColor3 = Theme.Text,
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        Parent = hexField
    })
    local rgbLabel = createLabel({
        Position = UDim2.fromOffset(134, 122),
        Size = UDim2.new(1, -134, 0, 28),
        TextXAlignment = Enum.TextXAlignment.Right,
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        Parent = pickerHolder
    })
    local api = {
        Open = false
    }
    local initialColor = options.Default
    if type(initialColor) == "string" then
        local success, parsed = pcall(Color3.fromHex, initialColor)
        initialColor = success and parsed or nil
    end
    if typeof(initialColor) ~= "Color3" then
        initialColor = Theme.Accent
    end
    local hue, saturation, brightness = Color3.toHSV(initialColor)
    local activeDrag
    local function toHexString(color)
        return HASH .. string.format("%02X%02X%02X", math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5))
    end
    local function updateVisuals(duration)
        local color = Color3.fromHSV(hue, saturation, brightness)
        api.Value = color
        swatch.BackgroundColor3 = color
        saturationGradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHSV(hue, 1, 1))
        tween(areaCursor, {
            Position = UDim2.fromScale(saturation, 1 - brightness)
        }, duration, Enum.EasingStyle.Linear)
        tween(hueCursor, {
            Position = UDim2.new(0.5, 0, hue, 0)
        }, duration, Enum.EasingStyle.Linear)
        if not hexInput:IsFocused() then
            hexInput.Text = toHexString(color)
        end
        rgbLabel.Text = string.format("RGB %d, %d, %d", math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5))
    end
    local function applyColor(duration, silent)
        updateVisuals(duration)
        if not silent then
            safeCall(options.Callback, api.Value)
        end
    end
    function api:Set(color, silent)
        if type(color) == "string" then
            local success, parsed = pcall(Color3.fromHex, color)
            color = success and parsed or nil
        end
        if typeof(color) ~= "Color3" then
            warn("[CloudyHub] ColorPicker:Set expects a Color3 or hex string")
            return
        end
        hue, saturation, brightness = Color3.toHSV(color)
        applyColor(0.25, silent)
        flashStroke(stroke)
    end
    function api:Get()
        return api.Value
    end
    local function setOpen(open)
        api.Open = open
        tween(frame, {
            Size = UDim2.new(1, 0, 0, open and rowHeight + 168 or rowHeight)
        }, 0.35, Enum.EasingStyle.Quint)
        chevron:Set(open)
        if open then
            pickerHolder.Visible = true
        else
            task.delay(0.35, function()
                if not api.Open then
                    pickerHolder.Visible = false
                end
            end)
        end
    end
    function api:SetOpen(open)
        setOpen(open == true)
    end
    headerButton.MouseButton1Click:Connect(function()
        setOpen(not api.Open)
    end)
    local function pickSaturation(position)
        saturation = math.clamp((position.X - saturationArea.AbsolutePosition.X) / saturationArea.AbsoluteSize.X, 0, 1)
        brightness = 1 - math.clamp((position.Y - saturationArea.AbsolutePosition.Y) / saturationArea.AbsoluteSize.Y, 0, 1)
        applyColor(0.04)
    end
    local function pickHue(position)
        hue = math.clamp((position.Y - hueBar.AbsolutePosition.Y) / hueBar.AbsoluteSize.Y, 0, 0.999)
        applyColor(0.04)
    end
    saturationArea.InputBegan:Connect(function(input)
        if isPointerPress(input) then
            activeDrag = "sv"
            self.List.ScrollingEnabled = false
            tween(areaCursor, {Size = UDim2.fromOffset(14, 14)}, 0.15, Enum.EasingStyle.Quint)
            pickSaturation(getPointerPosition())
        end
    end)
    hueBar.InputBegan:Connect(function(input)
        if isPointerPress(input) then
            activeDrag = "hue"
            self.List.ScrollingEnabled = false
            tween(hueCursor, {Size = UDim2.fromOffset(20, 7)}, 0.15, Enum.EasingStyle.Quint)
            pickHue(getPointerPosition())
        end
    end)
    self.Window:_listen("Changed", function(input)
        if not activeDrag or not isPointerMove(input) then
            return
        end
        local position = getPointerPosition()
        if activeDrag == "sv" then
            pickSaturation(position)
        else
            pickHue(position)
        end
    end, api)
    self.Window:_listen("Ended", function(input)
        if activeDrag and isPointerPress(input) then
            activeDrag = nil
            self.List.ScrollingEnabled = true
            tween(areaCursor, {Size = UDim2.fromOffset(10, 10)}, 0.2)
            tween(hueCursor, {Size = UDim2.fromOffset(18, 5)}, 0.2)
        end
    end, api)
    hexInput.Focused:Connect(function()
        tween(hexStroke, {Color = Theme.Accent}, 0.15)
    end)
    hexInput.FocusLost:Connect(function()
        tween(hexStroke, {Color = Theme.Stroke}, 0.15)
        local red, green, blue = hexInput.Text:match(HEX_PATTERN)
        if red then
            api:Set(Color3.fromRGB(tonumber(red, 16), tonumber(green, 16), tonumber(blue, 16)))
        else
            hexInput.Text = toHexString(api.Value)
        end
    end)
    updateVisuals(0)
    return registerElement(self, options, api, frame, "ColorPicker")
end

function Tab:Stepper(options)
    local frame, stroke, _, titleLabel, descLabel
    options, frame, stroke, _, titleLabel, descLabel = beginElement(self, options, {
        Title = "Name",
        Description = "Desc",
        CurrentValue = "Default",
        Value = "Default",
        Increment = "Step"
    }, "Frame", 150, "Stepper")
    local minValue = math.min(options.Min or 0, options.Max or 100)
    local maxValue = math.max(options.Min or 0, options.Max or 100)
    local step = options.Step or 1
    local suffix = options.Suffix or ""
    local snapper = createValueSnapper(minValue, maxValue, step)
    local box = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(0, CHIP_HEIGHT),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = Theme.Surface,
        BorderSizePixel = 0,
        Parent = frame
    })
    addCorner(box, UDim.new(0, CHIP_RADIUS))
    local boxStroke = addStroke(box)
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Parent = box
    })
    local symbols = {}
    local function createStepButton(icon, fallback, order)
        local button = create("TextButton", {
            Size = UDim2.fromOffset(CHIP_HEIGHT, CHIP_HEIGHT),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = order,
            Parent = box
        })
        local symbol, colorProperty, fadeProperty = createSymbol(button, icon, fallback, Theme.Muted, 13)
        symbols[button] = {Object = symbol, Fade = fadeProperty}
        button.MouseEnter:Connect(function()
            tween(symbol, {[colorProperty] = Theme.AccentText}, 0.12)
        end)
        button.MouseLeave:Connect(function()
            tween(symbol, {[colorProperty] = Theme.Muted}, 0.2)
        end)
        return button
    end
    local decrementButton = createStepButton("minus", "−", 1)
    local valueLabel = createLabel({
        Size = UDim2.new(0, 30, 1, 0),
        TextSize = 13,
        TextColor3 = Theme.AccentText,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        LayoutOrder = 2,
        Parent = box
    })
    local incrementButton = createStepButton("plus", "+", 3)
    local function updateValueWidth(instant)
        local width = math.max(valueLabel.TextBounds.X + 12, 30)
        if instant then
            valueLabel.Size = UDim2.new(0, width, 1, 0)
        else
            tween(valueLabel, {Size = UDim2.new(0, width, 1, 0)}, 0.2)
        end
    end
    valueLabel:GetPropertyChangedSignal("TextBounds"):Connect(function()
        updateValueWidth(false)
    end)
    box:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        resizeTitleLabels(titleLabel, descLabel, box.AbsoluteSize.X / self.Window.Scale.Scale + 20)
    end)
    local api = {
        Value = math.clamp(options.Default or minValue, minValue, maxValue)
    }
    local snap = snapper.snap
    local nudging = false
    local function refresh()
        valueLabel.Text = snapper.format(api.Value) .. suffix
        local lower, upper = symbols[decrementButton], symbols[incrementButton]
        tween(lower.Object, {[lower.Fade] = api.Value <= minValue and 0.6 or 0}, 0.15)
        tween(upper.Object, {[upper.Fade] = api.Value >= maxValue and 0.6 or 0}, 0.15)
    end
    function api:Set(value, silent)
        value = snap(tonumber(value) or minValue)
        if value == api.Value then
            return
        end
        api.Value = value
        refresh()
        if not nudging then
            flashStroke(stroke)
        end
        if not silent then
            safeCall(options.Callback, value)
        end
    end
    function api:Get()
        return api.Value
    end
    local function nudge(direction)
        nudging = true
        api:Set(api.Value + direction * step)
        nudging = false
        tween(boxStroke, {Color = Theme.StrokeHover}, 0.08)
        task.delay(0.12, function()
            tween(boxStroke, {Color = Theme.Stroke}, 0.2)
        end)
    end
    local REPEAT_DELAY, REPEAT_INTERVAL = 0.4, 0.07
    local function bindRepeat(button, direction)
        local pressCount, holding = 0, false
        button.InputBegan:Connect(function(input)
            if not isPointerPress(input) then
                return
            end
            pressCount += 1
            local currentPress = pressCount
            holding = true
            nudge(direction)
            task.delay(REPEAT_DELAY, function()
                while holding and pressCount == currentPress and not api.Locked and not api._destroyed and button.Parent do
                    nudge(direction)
                    task.wait(REPEAT_INTERVAL)
                end
            end)
        end)
        button.InputEnded:Connect(function(input)
            if isPointerPress(input) then
                holding = false
            end
        end)
        button.MouseLeave:Connect(function()
            holding = false
        end)
    end
    bindRepeat(decrementButton, -1)
    bindRepeat(incrementButton, 1)
    refresh()
    task.defer(updateValueWidth, true)
    return registerElement(self, options, api, frame, "Stepper")
end

function Tab:Progress(options)
    options = normalizeOptions(options, {
        Title = "Name",
        Description = "Desc",
        CurrentValue = "Default",
        Value = "Default"
    })
    local frame, stroke = createElementFrame(self, "Frame", options.Desc and ROW_HEIGHT_WITH_DESC + 10 or ROW_HEIGHT + 10)
    bindHoverStroke(frame, stroke)
    local topOffset = options.Desc and (ROW_HEIGHT_WITH_DESC - 38) / 2 - 2 or 12
    createLabel({
        Name = "Title",
        Position = UDim2.fromOffset(14, topOffset),
        Size = UDim2.new(1, -110, 0, 18),
        Text = options.Name or "Progress",
        Parent = frame
    })
    if options.Desc then
        createLabel({
            Name = "Desc",
            Position = UDim2.fromOffset(14, topOffset + 20),
            Size = UDim2.new(1, -110, 0, 17),
            Text = options.Desc,
            TextSize = 13,
            FontFace = Fonts.Regular,
            TextColor3 = Theme.Muted,
            Parent = frame
        })
    end
    local valueLabel = createLabel({
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, topOffset),
        Size = UDim2.fromOffset(90, 18),
        TextXAlignment = Enum.TextXAlignment.Right,
        TextSize = 13,
        TextColor3 = Theme.AccentText,
        Parent = frame
    })
    local track = create("Frame", {
        Position = UDim2.new(0, 14, 1, -17),
        Size = UDim2.new(1, -28, 0, 6),
        BackgroundColor3 = Theme.Track,
        BorderSizePixel = 0,
        Parent = frame
    })
    addCorner(track, UDim.new(1, 0))
    local fill = create("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = track
    })
    addCorner(fill, UDim.new(1, 0))
    local fillColor = options.Color or Theme.Accent
    local fillGradient = addGradient(fill, options.Color and fillColor:Lerp(Color3.new(1, 1, 1), 0.3) or Theme.AccentSoft, fillColor, 0)
    local api = {
        Value = math.clamp(options.Default or 0, 0, 1)
    }
    local formatter = options.Format
    local function refresh(duration)
        local value = api.Value
        tween(fill, {
            Size = UDim2.new(value, 0, 1, 0)
        }, duration, Enum.EasingStyle.Quint)
        if type(formatter) == "function" then
            valueLabel.Text = tostring(formatter(value))
        else
            valueLabel.Text = string.format("%d%%", math.floor(value * 100 + 0.5))
        end
    end
    function api:Set(value, silent)
        value = math.clamp(tonumber(value) or 0, 0, 1)
        if value == api.Value then
            return
        end
        api.Value = value
        refresh(0.35)
        if not silent then
            safeCall(options.Callback, value)
        end
    end
    function api:Get()
        return api.Value
    end
    function api:SetColor(color)
        fillGradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.3), color)
    end
    refresh(0)
    return registerElement(self, options, api, frame, "Progress")
end

function Tab:ConfigManager(options)
    options = normalizeOptions(options, {})
    local window = self.Window
    local manager = {}
    self:Section(options.Name or "Configs")
    local nameInput = self:Input({
        Name = "Config name",
        Placeholder = window.ConfigName,
        Callback = function(text, enterPressed)
            if enterPressed and string.len(text) > 0 then
                manager:Save(text)
            end
        end
    })
    local configDropdown = self:Dropdown({
        Name = "Saved configs",
        Options = window:ListConfigs(),
        Default = window.ConfigName,
        Callback = function(selection)
            if selection then
                nameInput:Set(selection, true)
            end
        end
    })
    function manager:Refresh()
        configDropdown:Refresh(window:ListConfigs(), true)
    end
    function manager:Save(configName)
        configName = configName or configDropdown:Get() or window.ConfigName
        local success, errorMessage = window:SaveConfig(configName)
        manager:Refresh()
        if success then
            configDropdown:Set(window.ConfigName, true)
        end
        window:Notify({
            Title = success and "Config saved" or "Save failed",
            Content = success and window.ConfigName or tostring(errorMessage),
            Type = success and "Success" or "Error",
            Duration = 3
        })
    end
    function manager:Load(configName)
        configName = configName or configDropdown:Get()
        if not configName then
            return
        end
        local success, errorMessage = window:LoadConfig(configName)
        window:Notify({
            Title = success and "Config loaded" or "Load failed",
            Content = success and configName or tostring(errorMessage),
            Type = success and "Success" or "Error",
            Duration = 3
        })
    end
    function manager:Delete(configName)
        configName = configName or configDropdown:Get()
        if not configName then
            return
        end
        local success, errorMessage = window:DeleteConfig(configName)
        manager:Refresh()
        window:Notify({
            Title = success and "Config deleted" or "Delete failed",
            Content = success and configName or tostring(errorMessage),
            Type = success and "Info" or "Error",
            Duration = 3
        })
    end
    self:Button({
        Name = "Save",
        Desc = "Writes every flagged element to the selected name",
        Icon = "save",
        Style = "Primary",
        Callback = function()
            local typedName = nameInput:Get()
            manager:Save(string.len(typedName) > 0 and typedName or nil)
        end
    })
    self:Button({
        Name = "Load",
        Icon = "folder-open",
        Callback = function()
            manager:Load()
        end
    })
    self:Button({
        Name = "Delete",
        Icon = "trash-2",
        Callback = function()
            local selection = configDropdown:Get()
            if not selection then
                return
            end
            window:Confirm({
                Title = "Delete config",
                Content = "Remove " .. selection .. "? This cannot be undone.",
                Icon = "trash-2",
                ConfirmText = "Delete",
                Callback = function()
                    manager:Delete(selection)
                end
            })
        end
    })
    self:Toggle({
        Name = "Auto save",
        Desc = "Save whenever a flagged element changes",
        Default = window._autoSaveEnabled,
        Callback = function(enabled)
            window:SetAutoSave(enabled)
        end
    })
    return manager
end

function Tab:BackgroundImage(options)
    options = normalizeOptions(options, {
        Title = "Name",
        Description = "Desc"
    })
    local window = self.Window
    local input = self:Input({
        Name = options.Name or "Background image",
        Desc = options.Desc or "Paste an image or GIF link, leave empty to clear",
        Placeholder = "https://",
        Icon = "image",
        Flag = options.Flag,
        Default = options.Default,
        Callback = function(text)
            window:SetBackgroundImage(text, function(success, message)
                if not success then
                    window:Notify({
                        Title = "Background failed",
                        Content = tostring(message),
                        Type = "Error",
                        Duration = 4
                    })
                elseif string.len(text) > 0 then
                    window:Notify({
                        Title = "Background applied",
                        Type = "Success",
                        Duration = 2.5
                    })
                end
                safeCall(options.Callback, text, success)
            end)
        end
    })
    if type(options.Default) == "string" and options.Default ~= "" then
        task.defer(function()
            window:SetBackgroundImage(options.Default)
        end)
    end
    return input
end

function Tab:InterfaceSettings()
    local window = self.Window
    self:Section("Appearance")
    local accentPicker
    self:Dropdown({
        Name = "Theme",
        Options = THEME_NAMES,
        SearchAfter = 10,
        Default = Library.ThemeName,
        Flag = "CloudyTheme",
        Callback = function(themeName)
            if themeName then
                Library:SetTheme(themeName)
                task.delay(0.15, playSound, "Success")
                if not Library.CustomAccent then
                    accentPicker:Set(Theme.Accent, true)
                end
            end
        end
    })
    accentPicker = self:ColorPicker({
        Name = "Accent color",
        Default = Theme.Accent,
        Flag = "CloudyAccent",
        Callback = function(color)
            window:_queueAccent(color)
        end
    })
    self:Button({
        Name = "Reset accent color",
        Icon = "rotate-ccw",
        Callback = function()
            window._pendingAccent = nil
            Library:ResetAccent()
            accentPicker:Set(Theme.Accent, true)
        end
    })
    self:Slider({
        Name = "Glass transparency",
        Min = 0,
        Max = 60,
        Default = math.floor(Theme.GlassAlpha * 100 + 0.5),
        Suffix = "%",
        Flag = "CloudyGlass",
        Callback = function(value)
            window:SetGlassTransparency(value / 100)
        end
    })
    self:Slider({
        Name = "Blur strength",
        Min = 0,
        Max = 40,
        Default = window.BlurSize,
        Flag = "CloudyBlur",
        Callback = function(value)
            window:SetBlurSize(value)
        end
    })
    local blurToggle = self:Toggle({
        Name = "Screen blur",
        Default = window.ScreenEffects,
        Flag = "CloudyScreenBlur",
        Callback = function(enabled)
            window:SetScreenEffects(enabled)
        end
    })
    local sceneryToggle = self:Toggle({
        Name = "Theme scenery",
        Default = not window._sceneryOff,
        Flag = "CloudyScenery",
        Callback = function(enabled)
            window:SetScenery(enabled)
        end
    })
    window._collapseToggle = self:Toggle({
        Name = "Taskbar collapse",
        Default = window.CollapseEnabled,
        Flag = "CloudyCollapse",
        Callback = function(enabled)
            window:SetCollapseEnabled(enabled)
        end
    })
    local mascotToggle = self:Toggle({
        Name = "Pixel mascots",
        Default = not window._mascotsOff,
        Flag = "CloudyMascots",
        Callback = function(enabled)
            window:SetMascots(enabled)
        end
    })
    local effectsToggle = self:Toggle({
        Name = "Visual effects",
        Default = Library.Effects,
        Flag = "CloudyEffects",
        Callback = function(enabled)
            Library:SetEffects(enabled)
        end
    })
    window._liteToggles = {blurToggle, sceneryToggle, mascotToggle, effectsToggle}
    self:Toggle({
        Name = "Lite mode",
        Desc = "Turns off blur, scenery, mascots and effects",
        Default = false,
        Flag = "CloudyLite",
        Callback = function(enabled)
            window:SetLiteMode(enabled)
        end
    })
    self:Section("Background")
    local backgroundInput = self:BackgroundImage({Flag = "CloudyBackground"})
    self:Button({
        Name = "Remove background",
        Icon = "trash-2",
        Callback = function()
            backgroundInput:Set("", true)
            window:SetBackgroundImage("")
            window:_autoSave()
        end
    })
    self:Dropdown({
        Name = "Image fit",
        Options = {"Stretch", "Fit", "Crop"},
        Default = window.BackgroundFit,
        Flag = "CloudyFit",
        Callback = function(mode)
            if mode then
                window:SetBackgroundFit(mode)
            end
        end
    })
    self:Toggle({
        Name = "Auto dim",
        Desc = "Match the overlay to the image",
        Default = window.AutoDim,
        Flag = "CloudyAutoDim",
        Callback = function(enabled)
            window:SetAutoDim(enabled)
        end
    })
    self:Slider({
        Name = "Manual dim",
        Min = 0,
        Max = 90,
        Default = 40,
        Suffix = "%",
        Flag = "CloudyDim",
        Callback = function(value)
            window:SetBackgroundDim(value / 100)
        end
    })
    if not isTouch then
        self:Section("Cursor")
        window._cursorToggle = self:Toggle({
            Name = "Custom cursor",
            Default = window.CloudCursorEnabled,
            Flag = "CloudyCursor",
            Callback = function(enabled)
                window:SetCloudCursor(enabled)
            end
        })
    end
    self:Section("Sound and controls")
    self:Toggle({
        Name = "Sound effects",
        Default = Library.SoundsEnabled,
        Flag = "CloudySound",
        Callback = function(enabled)
            Library:SetSoundEnabled(enabled)
        end
    })
    self:Slider({
        Name = "Volume",
        Min = 0,
        Max = 100,
        Default = math.floor(Library.SoundVolume * 100 + 0.5),
        Suffix = "%",
        Flag = "CloudyVolume",
        Callback = function(value)
            Library:SetSoundVolume(value / 100)
        end
    })
    self:Keybind({
        Name = "Show or hide key",
        Default = window.Keybind,
        Flag = "CloudyKey",
        OnChanged = function(keyCode)
            window:SetKeybind(keyCode)
        end
    })
end

local NON_ALIASED_METHODS = {
    Select = true
}

function Tab:Select()
    self.Window:SelectTab(self)
end

for name, method in pairs(table.clone(Tab)) do
    if type(method) == "function" and name:sub(1, 1) ~= "_" and name:sub(1, 6) ~= "Create" and not NON_ALIASED_METHODS[name] then
        Tab["Create" .. name] = method
    end
end

local function getExecutorName()
    local name
    pcall(function()
        if typeof(identifyexecutor) == "function" then
            name = (identifyexecutor())
        elseif typeof(getexecutorname) == "function" then
            name = getexecutorname()
        end
    end)
    if type(name) == "string" and string.len(name) > 0 then
        return name
    end
    return RunService:IsStudio() and "Studio" or "Unknown"
end

local function getGameName()
    local success, info = pcall(function()
        return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
    end)
    if success and type(info) == "table" and info.Name then
        return info.Name
    end
    return "Unknown game"
end

local COUNTRY_NAMES = {
    US = "United States",
    GB = "United Kingdom",
    DE = "Germany",
    FR = "France",
    NL = "Netherlands",
    SG = "Singapore",
    JP = "Japan",
    AU = "Australia",
    BR = "Brazil",
    IN = "India",
    HK = "Hong Kong",
    CA = "Canada"
}

local function fetchServerRegion(onResult)
    task.spawn(function()
        local requestFunction = request or http_request or syn and syn.request or http and http.request
        local region
        if type(requestFunction) == "function" then
            pcall(function()
                local response = requestFunction({
                    Url = "https://ipinfo.io/json",
                    Method = "GET"
                })
                local body = type(response) == "table" and (response.Body or response.body) or nil
                if type(body) == "string" then
                    local data = HttpService:JSONDecode(body)
                    if type(data) == "table" and data.country then
                        local countryName = COUNTRY_NAMES[data.country] or data.country
                        region = data.city and data.city .. ", " .. countryName or countryName
                    end
                end
            end)
        end
        onResult(region or "Unavailable")
    end)
end

local NOTIFICATION_COLORS = {
    Info = Theme.Accent,
    Success = Theme.Success,
    Warning = Theme.Warning,
    Error = Theme.Error
}

local function swapColor(instance, property, map)
    local replacement = map[instance[property]:ToHex()]
    if replacement then
        instance[property] = replacement
    end
end

local function recolor(instance, map)
    if instance:GetAttribute("NoTheme") then
        return
    end
    if instance:IsA("GuiObject") then
        swapColor(instance, "BackgroundColor3", map)
    end
    if instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox") then
        swapColor(instance, "TextColor3", map)
    end
    if instance:IsA("TextBox") then
        swapColor(instance, "PlaceholderColor3", map)
    elseif instance:IsA("ImageLabel") or instance:IsA("ImageButton") then
        swapColor(instance, "ImageColor3", map)
    elseif instance:IsA("ScrollingFrame") then
        swapColor(instance, "ScrollBarImageColor3", map)
    elseif instance:IsA("UIStroke") then
        swapColor(instance, "Color", map)
    elseif instance:IsA("UIGradient") then
        local points, changed = {}, false
        for index, keypoint in ipairs(instance.Color.Keypoints) do
            local replacement = map[keypoint.Value:ToHex()]
            changed = changed or replacement ~= nil
            points[index] = ColorSequenceKeypoint.new(keypoint.Time, replacement or keypoint.Value)
        end
        if changed then
            instance.Color = ColorSequence.new(points)
        end
    end
end

local themeGeneration = 0

local function applyPalette(palette)
    local map = {}
    for _, other in pairs(THEMES) do
        for key, color in pairs(other) do
            if palette[key] and color ~= palette[key] then
                map[color:ToHex()] = palette[key]
            end
        end
    end
    for key, color in pairs(palette) do
        if Theme[key] ~= color then
            map[Theme[key]:ToHex()] = color
            Theme[key] = color
        end
    end
    CHIP.Fill = Theme.Surface
    CHIP.Mid = Theme.StrokeHover
    CHIP.Ink = Theme.Text
    BUTTON_STYLE_COLORS.Primary = Theme.Accent
    BUTTON_STYLE_COLORS.Danger = Theme.Error
    NOTIFICATION_COLORS.Info = Theme.Accent
    NOTIFICATION_COLORS.Success = Theme.Success
    NOTIFICATION_COLORS.Warning = Theme.Warning
    NOTIFICATION_COLORS.Error = Theme.Error
    themeGeneration += 1
    local generation = themeGeneration
    local function repaint()
        if generation ~= themeGeneration then
            return
        end
        for _, window in ipairs(Library.Windows) do
            for _, descendant in ipairs(window.Gui:GetDescendants()) do
                recolor(descendant, map)
            end
        end
    end
    repaint()
    task.delay(0.45, repaint)
    for _, window in ipairs(Library.Windows) do
        window:_refreshSprites()
        window:_applyThemeIcon()
        if window._sceneryTheme ~= Library.ThemeName then
            window:_buildScenery()
        end
        window:_applyDim(0.4)
    end
end

local function uniqueColor(color, key, palette)
    local taken = {ffffff = true, ["000000"] = true}
    for _, other in pairs(THEMES) do
        for _, value in pairs(other) do
            taken[value:ToHex()] = true
        end
    end
    for _, source in ipairs({Theme, palette}) do
        for name, value in pairs(source) do
            if name ~= key and typeof(value) == "Color3" then
                taken[value:ToHex()] = true
            end
        end
    end
    local red = math.floor(color.R * 255 + 0.5)
    local green = math.floor(color.G * 255 + 0.5)
    local blue = math.floor(color.B * 255 + 0.5)
    while taken[Color3.fromRGB(red, green, blue):ToHex()] do
        blue = (blue + 1) % 256
    end
    return Color3.fromRGB(red, green, blue)
end

local function accentPalette(color)
    local palette = table.clone(THEMES[Library.ThemeName])
    local hue, saturation, brightness = Color3.toHSV(color)
    local base = THEMES[Library.ThemeName].Background
    local lightTheme = base.R * 0.299 + base.G * 0.587 + base.B * 0.114 > 0.5
    local textBrightness = lightTheme and brightness * 0.6 or math.max(brightness, 0.85)
    local isLight = color.R * 0.299 + color.G * 0.587 + color.B * 0.114 > 0.6
    local derived = {
        Accent = color,
        AccentSoft = color:Lerp(Color3.new(1, 1, 1), 0.3),
        AccentText = Color3.fromHSV(hue, saturation * 0.8, textBrightness),
        OnAccent = isLight and rgb(16, 17, 20) or rgb(251, 252, 253)
    }
    for key, value in pairs(derived) do
        palette[key] = uniqueColor(value, key, palette)
    end
    return palette
end

function Library:SetTheme(themeName)
    local palette = THEMES[themeName]
    if not palette then
        warn("[CloudyHub] unknown theme: " .. tostring(themeName))
        return
    end
    Library.ThemeName = themeName
    applyPalette(Library.CustomAccent and accentPalette(Library.CustomAccent) or palette)
    if Library._soundsPreloaded then
        Library:PreloadSounds()
    end
end

function Library:ResetAccent()
    Library.CustomAccent = nil
    applyPalette(THEMES[Library.ThemeName])
end

function Library:SetAccent(color)
    if typeof(color) ~= "Color3" then
        warn("[CloudyHub] SetAccent expects a Color3")
        return
    end
    for _, palette in pairs(THEMES) do
        if palette.Accent:ToHex() == color:ToHex() then
            Library:ResetAccent()
            return
        end
    end
    Library.CustomAccent = color
    applyPalette(accentPalette(color))
end

local NOTIFICATION_ICONS = {
    Info = "info",
    Success = "circle-check",
    Warning = "triangle-alert",
    Error = "circle-x"
}

local Window = {}
Window.__index = Window

local NullWindow = setmetatable({}, {
    __index = function(self, key)
        if type(key) == "number" then
            return nil
        end
        return self
    end,
    __call = function(self)
        return self
    end
})

local fallbackRegistry = {}

local function getWindowRegistry()
    local registry
    pcall(function()
        local environment
        if type(getgenv) == "function" then
            environment = getgenv()
        end
        environment = environment or shared or _G
        environment.CloudyHubWindows = environment.CloudyHubWindows or {}
        registry = environment.CloudyHubWindows
    end)
    return registry or fallbackRegistry
end

local function removeStrayGuis(name)
    pcall(function()
        for _, child in ipairs(getGuiParent():GetChildren()) do
            if child.Name == name and child:IsA("ScreenGui") then
                child:Destroy()
            end
        end
    end)
end

local function isPointInside(point, object)
    local position, size = object.AbsolutePosition, object.AbsoluteSize
    return point.X >= position.X and point.X <= position.X + size.X and point.Y >= position.Y and point.Y <= position.Y + size.Y
end

Library.Window = function(_, options)
    local DEFAULT_NAME = "CloudyHub"
    options = normalizeOptions(options, {
        Name = "Title",
        LoadingSubtitle = "Subtitle",
        ToggleUIKeybind = "Keybind"
    })
    if THEMES[options.Theme] then
        Library:SetTheme(options.Theme)
    end
    if options.Effects ~= nil then
        Library:SetEffects(options.Effects ~= false)
    end
    if typeof(options.Accent) == "Color3" then
        Library:SetAccent(options.Accent)
    end
    local instanceKey = tostring(options.Id or options.Name or DEFAULT_NAME)
    local instanceMode = options.SingleInstance
    if instanceMode == nil or instanceMode == true then
        instanceMode = "Replace"
    end
    local registry = getWindowRegistry()
    if instanceMode ~= false then
        local previous = registry[instanceKey]
        if previous and not previous._destroyed and previous.Gui and previous.Gui.Parent then
            if instanceMode == "Reuse" then
                previous:Restore()
                return NullWindow, true
            end
            local destroyed = pcall(function()
                previous:Destroy()
            end)
            if not destroyed then
                pcall(function()
                    previous.Gui:Destroy()
                end)
            end
        end
        registry[instanceKey] = nil
        if instanceMode == "Replace" then
            removeStrayGuis(options.Name or DEFAULT_NAME)
        end
    end
    local windowSize = options.Size or UDim2.fromOffset(640, 480)
    local toggleKey = parseKeyCode(options.Keybind) or Enum.KeyCode.RightControl
    local window = setmetatable({
        Tabs = {},
        Flags = {},
        CurrentTab = nil,
        Open = true,
        State = "Open",
        Keybind = toggleKey,
        _connections = {},
        _controls = {},
        _inputListeners = {
            Began = {},
            Changed = {},
            Ended = {},
            Render = {}
        },
        _frameSteps = {},
        _stateGeneration = 0,
        _toastGroups = {},
        _searchIndex = {},
        _sprites = {},
        _unread = 0,
        _destroyed = false
    }, Window)
    local function dispatch(eventName)
        return function(...)
            for _, listener in ipairs(window._inputListeners[eventName]) do
                listener(...)
            end
        end
    end
    local dispatchRender = dispatch("Render")
    table.insert(window._connections, RunService.RenderStepped:Connect(function(deltaTime)
        dispatchRender(deltaTime)
        for _, step in ipairs(window._frameSteps) do
            step(deltaTime)
        end
    end))
    table.insert(window._connections, UserInputService.InputBegan:Connect(dispatch("Began")))
    table.insert(window._connections, UserInputService.InputChanged:Connect(dispatch("Changed")))
    table.insert(window._connections, UserInputService.InputEnded:Connect(dispatch("Ended")))
    local gui = create("ScreenGui", {
        Name = options.Name or DEFAULT_NAME,
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
        DisplayOrder = 999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    })
    window.Gui = gui
    window:_createTooltip()
    local root = create("Frame", {
        Name = "Window",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = windowSize,
        BackgroundTransparency = 1,
        Parent = gui
    })
    window.Root = root
    window._basePosition = root.Position
    local rootScale = create("UIScale", {
        Parent = root
    })
    window.Scale = rootScale
    local shadow = createShadow(root, 28, 0.6)
    window.Shadow = shadow
    local shell = create("CanvasGroup", {
        Name = "Shell",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Parent = root
    })
    window.Shell = shell
    addCorner(shell, UDim.new(0, BODY_RADIUS))
    window.BodyStroke = addStroke(shell, Theme.Edge, 0, 1.5)
    addGlassEdge(window.BodyStroke)
    local body = create("Frame", {
        Name = "Body",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Parent = shell
    })
    window.Body = body
    local function syncStage()
        local size = root.Size
        if size.X.Scale == 0 and size.Y.Scale == 0 then
            body.Size = UDim2.fromOffset(size.X.Offset, size.Y.Offset)
        end
    end
    syncStage()
    table.insert(window._connections, root:GetPropertyChangedSignal("Size"):Connect(syncStage))
    createSkyBackground(body, -4)
    addGlassRim(body)
    window._bgDim = 0.4
    window.AutoDim = true
    window.BackgroundFit = "Stretch"
    window._bgImage = create("ImageLabel", {
        Name = "BackgroundImage",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ImageTransparency = 1,
        ScaleType = Enum.ScaleType.Stretch,
        Visible = false,
        ZIndex = -3,
        Parent = body
    })
    window._bgImage:SetAttribute("NoTheme", true)
    window._bgScrim = create("Frame", {
        Name = "BackgroundScrim",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.Background,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = -2,
        Parent = body
    })
    window._bgLayers = {{Image = window._bgImage, Scrim = window._bgScrim}}
    addGlassSheen(body, -1)
    local lightGlow = create("ImageLabel", {
        Name = "LightGlow",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.3, 0.2),
        Size = UDim2.fromOffset(460, 460),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = Theme.Glow,
        ImageTransparency = 0.74,
        ZIndex = -1,
        Parent = body
    })
    local aurora = create("Frame", {
        Name = "Aurora",
        Size = UDim2.new(1, 0, 0, 2),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 56,
        Parent = body
    })
    local auroraGradient = create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.Accent),
            ColorSequenceKeypoint.new(0.5, Theme.Glow),
            ColorSequenceKeypoint.new(1, Theme.Accent)
        }),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0.05),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Offset = Vector2.new(-1, 0),
        Parent = aurora
    })
    loopTween(auroraGradient, {Offset = Vector2.new(1, 0)}, 3.6, true)
    local sidebar = create("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, 176, 1, 0),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.55,
        BorderSizePixel = 0,
        Parent = body
    })
    local divider = create("Frame", {
        Position = UDim2.new(0, 176, 0, 0),
        Size = UDim2.new(0, 1, 1, 0),
        BackgroundColor3 = Theme.Stroke,
        BorderSizePixel = 0,
        Parent = body
    })
    local header = create("Frame", {
        Name = "Header",
        Size = UDim2.new(1, 0, 0, 76),
        BackgroundTransparency = 1,
        Parent = sidebar
    })
    local logoBadge = create("Frame", {
        Position = UDim2.fromOffset(16, 15),
        Size = UDim2.fromOffset(46, 46),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = header
    })
    addCorner(logoBadge, UDim.new(1, 0))
    addStroke(logoBadge, Theme.Stroke)
    addGradient(logoBadge, Theme.Card, Theme.SkyMiddle, 90)
    local logoHolder = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(30, 26),
        BackgroundTransparency = 1,
        Parent = logoBadge
    })
    local logo = create("ImageLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = "",
        ImageColor3 = Theme.Accent,
        ScaleType = Enum.ScaleType.Fit,
        Parent = logoHolder
    })
    applyIcon(logo, options.Icon or Assets.Logo)
    window._logo = logo
    window._titleLabel = createLabel({
        Position = UDim2.fromOffset(72, 22),
        Size = UDim2.new(1, -80, 0, 20),
        Text = options.Title or "Cloudy Hub",
        TextSize = 20,
        Parent = header
    })
    window._subtitleLabel = createLabel({
        Position = UDim2.fromOffset(72, 43),
        Size = UDim2.new(1, -80, 0, 14),
        Text = options.Subtitle or "",
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        Parent = header
    })
    local tabList = create("ScrollingFrame", {
        Name = "Tabs",
        Position = UDim2.fromOffset(0, 118),
        Size = UDim2.new(1, 0, 1, -156),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 0,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(),
        Parent = sidebar
    })
    window.TabList = tabList
    window:_createSearch(sidebar)
    if isTouch then
        tabList:SetAttribute("NoDrag", true)
    end
    addPadding(tabList, 14, 14, 4, 4)
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 4),
        Parent = tabList
    })
    local indicator = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.fromOffset(148, 38),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 0,
        Parent = sidebar
    })
    addCorner(indicator, UDim.new(0, 14))
    addGradient(indicator, Theme.AccentSoft, Theme.Accent, 0)
    addStroke(indicator, Theme.Edge, 0.45, 1.5)
    window.Indicator = indicator
    local lastCanvasY = tabList.CanvasPosition.Y
    table.insert(window._frameSteps, function()
        local canvasY = tabList.CanvasPosition.Y
        if canvasY == lastCanvasY or not window.CurrentTab or not window._introDone then
            return
        end
        lastCanvasY = canvasY
        local indicatorY = window:_indicatorY(window.CurrentTab)
        local listTop = tabList.Position.Y.Offset
        local listBottom = listTop + tabList.AbsoluteSize.Y / window.Scale.Scale
        indicator.Visible = indicatorY > listTop and indicatorY < listBottom
        stopSpring(indicator, "Position")
        indicator.Position = UDim2.fromOffset(window._indicatorX or 14, indicatorY)
    end)
    local footer = create("Frame", {
        Position = UDim2.new(0, 20, 1, -38),
        Size = UDim2.new(1, -40, 0, 22),
        BackgroundTransparency = 1,
        Parent = sidebar
    })
    local keyChip = create("Frame", {
        Size = UDim2.fromOffset(0, 22),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = Theme.Card,
        BorderSizePixel = 0,
        Parent = footer
    })
    addCorner(keyChip, UDim.new(0, 7))
    addStroke(keyChip)
    addPadding(keyChip, 8, 8)
    window._keyChipLabel = createLabel({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = getKeyName(toggleKey),
        TextSize = 11,
        TextColor3 = Theme.AccentText,
        TextTruncate = Enum.TextTruncate.None,
        Parent = keyChip
    })
    local hintLabel = createLabel({
        Size = UDim2.new(1, 0, 1, 0),
        Text = isTouch and "or tap the pill" or "to hide",
        TextSize = 12,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        Parent = footer
    })
    local function positionHint()
        hintLabel.Position = UDim2.fromOffset(keyChip.AbsoluteSize.X / window.Scale.Scale + 8, 0)
    end
    keyChip:GetPropertyChangedSignal("AbsoluteSize"):Connect(positionHint)
    task.defer(positionHint)
    local content = create("Frame", {
        Name = "Content",
        Position = UDim2.fromOffset(177, 0),
        Size = UDim2.new(1, -177, 1, 0),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Parent = body
    })
    window.Content = content
    window._outLayer = create("CanvasGroup", {
        Name = "TransitionOut",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 2,
        Parent = content
    })
    window._inLayer = create("CanvasGroup", {
        Name = "TransitionIn",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 3,
        Parent = content
    })
    local toolbar = create("Frame", {
        Name = "Toolbar",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0, 31),
        Size = UDim2.fromOffset(222, 44),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.45,
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = content
    })
    addCorner(toolbar, UDim.new(1, 0))
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.5, 0.7),
            NumberSequenceKeypoint.new(1, 0.1)
        }),
        Rotation = 90,
        Parent = addStroke(toolbar, Theme.Stroke)
    })
    local function createHeaderButton(offsetX)
        local button = create("TextButton", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(1, offsetX - 17, 0, 31),
            Size = UDim2.fromOffset(34, 34),
            BackgroundColor3 = Theme.Card,
            BackgroundTransparency = 0.35,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 5,
            Parent = content
        })
        addCorner(button, UDim.new(1, 0))
        local buttonStroke = addStroke(button, Theme.Stroke)
        bindPressable(button, 1.1, 0.86)
        return button, buttonStroke
    end
    local closeButton, closeStroke = createHeaderButton(-14)
    local closeLabel, closeProperty = createSymbol(closeButton, "x", "×", Theme.Muted, 16, 6)
    closeButton.MouseEnter:Connect(function()
        tween(closeButton, {BackgroundTransparency = 0}, 0.15)
        tween(closeStroke, {Color = Theme.StrokeHover}, 0.15)
        tween(closeLabel, {[closeProperty] = Theme.Error}, 0.15)
    end)
    closeButton.MouseLeave:Connect(function()
        tween(closeButton, {BackgroundTransparency = 0.35}, 0.2)
        tween(closeStroke, {Color = Theme.Stroke}, 0.2)
        tween(closeLabel, {[closeProperty] = Theme.Muted}, 0.2)
    end)
    closeButton.MouseButton1Click:Connect(function()
        window:Toggle(false)
        window:_hintReopen()
    end)
    window:_bindTooltip(closeButton, function()
        return "Hide  -  press " .. getKeyName(window.Keybind) .. " to show"
    end)
    local minimizeButton, minimizeStroke = createHeaderButton(-54)
    local minimizeCaret = createCaret(minimizeButton, Theme.Muted, 16, 6)
    minimizeButton.MouseEnter:Connect(function()
        tween(minimizeButton, {BackgroundTransparency = 0}, 0.15)
        tween(minimizeStroke, {Color = Theme.StrokeHover}, 0.15)
        minimizeCaret:SetColor(Theme.Accent, 0.15)
        tween(minimizeCaret.Holder, {Position = UDim2.new(0.5, 0, 0.5, -2)}, 0.15)
    end)
    minimizeButton.MouseLeave:Connect(function()
        tween(minimizeButton, {BackgroundTransparency = 0.35}, 0.2)
        tween(minimizeStroke, {Color = Theme.Stroke}, 0.2)
        minimizeCaret:SetColor(Theme.Muted, 0.2)
        tween(minimizeCaret.Holder, {Position = UDim2.fromScale(0.5, 0.5)}, 0.2)
    end)
    minimizeButton.MouseButton1Click:Connect(function()
        window:Collapse(true)
    end)
    window:_bindTooltip(minimizeButton, "Minimize to taskbar")
    window.MinimizeButton = minimizeButton
    local settingsButton = createHeaderButton(-54)
    local _, settingsIcon = createIcon(settingsButton, "settings", Theme.Muted, UDim2.new(0.5, -8, 0.5, 0))
    settingsIcon.ZIndex = 6
    settingsIcon.Parent.ZIndex = 6
    settingsButton.MouseEnter:Connect(function()
        spring(settingsIcon, "Rotation", 90, 16, 0.6)
    end)
    settingsButton.MouseLeave:Connect(function()
        spring(settingsIcon, "Rotation", 0, 16, 0.6)
    end)
    settingsButton.MouseButton1Click:Connect(function()
        playSound("Click")
        window:ToggleSettings()
    end)
    window:_bindTooltip(settingsButton, "Settings")
    local cursorButton, cursorStroke = createHeaderButton(-94)
    local _, cursorIcon = createIcon(cursorButton, "mouse-pointer-2", Theme.Muted, UDim2.new(0.5, -8, 0.5, 0))
    cursorIcon.ZIndex = 6
    cursorIcon.Parent.ZIndex = 6
    window.CloudCursorEnabled = false
    window._cursorIconSet = function(active)
        tween(cursorIcon, {ImageColor3 = active and Theme.Accent or Theme.Muted}, 0.2)
        tween(cursorStroke, {Color = active and Theme.Accent or Theme.Stroke}, 0.2)
    end
    cursorButton.MouseEnter:Connect(function()
        tween(cursorButton, {BackgroundTransparency = 0}, 0.15)
        tween(cursorStroke, {Color = Theme.StrokeHover}, 0.15)
    end)
    cursorButton.MouseLeave:Connect(function()
        tween(cursorButton, {BackgroundTransparency = 0.35}, 0.2)
        tween(cursorStroke, {Color = window.CloudCursorEnabled and Theme.Accent or Theme.Stroke}, 0.2)
    end)
    cursorButton.MouseButton1Click:Connect(function()
        playSound("Click")
        window:SetCloudCursor(not window.CloudCursorEnabled)
    end)
    window:_bindTooltip(cursorButton, function()
        return (window.CloudCursorEnabled and "Custom cursor: on" or "Custom cursor: off")
    end)
    if isTouch then
        cursorButton.Visible = false
    end
    local dockTrack = create("TextButton", {
        Name = "DockToggle",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1, -199, 0, 31),
        Size = UDim2.fromOffset(46, 26),
        BackgroundColor3 = Theme.Accent,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 5,
        Parent = content
    })
    addCorner(dockTrack, UDim.new(1, 0))
    addStroke(dockTrack, Theme.Edge, 0.35, 1.5)
    local dockKnob = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 23, 0.5, 0),
        Size = UDim2.fromOffset(20, 20),
        BackgroundColor3 = Theme.Knob,
        BorderSizePixel = 0,
        ZIndex = 6,
        Parent = dockTrack
    })
    addCorner(dockKnob, UDim.new(1, 0))
    local dockDot = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(6, 6),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        ZIndex = 7,
        Parent = dockKnob
    })
    addCorner(dockDot, UDim.new(1, 0))
    local headerItems = {
        {closeButton, 34, 6},
        {minimizeButton, 34, 6},
        {settingsButton, 34, 6},
        {cursorButton, 34, 8},
        {dockTrack, 46, 0}
    }
    local function layoutHeader(instant)
        local offset = -14
        for _, item in ipairs(headerItems) do
            local object = item[1]
            if object.Visible then
                tween(object, {
                    Position = UDim2.new(1, offset - item[2] / 2, 0, 31)
                }, instant and 0 or 0.3, Enum.EasingStyle.Quint)
                offset -= item[2] + item[3]
            end
        end
        tween(toolbar, {Size = UDim2.fromOffset(-offset - 2, 44)}, instant and 0 or 0.3, Enum.EasingStyle.Quint)
    end
    window._collapseUiSet = function(enabled, instant)
        local duration = instant and 0 or 0.25
        tween(dockTrack, {BackgroundColor3 = enabled and Theme.Accent or Theme.Track}, duration)
        tween(dockKnob, {
            Position = enabled and UDim2.new(0, 23, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
        }, duration, Enum.EasingStyle.Quint)
        tween(dockDot, {BackgroundColor3 = enabled and Theme.Accent or Theme.Muted}, duration)
        minimizeButton.Visible = enabled
        settingsButton.Visible = options.SettingsTab ~= false
        layoutHeader(instant)
    end
    dockTrack.MouseButton1Click:Connect(function()
        local enable = not window.CollapseEnabled
        playSound(enable and "ToggleOn" or "ToggleOff")
        window:SetCollapseEnabled(enable)
        if enable then
            burstSparks(dockTrack, Theme.Accent)
        end
    end)
    window:_bindTooltip(dockTrack, function()
        if window.CollapseEnabled then
            return "Taskbar collapse: on  -  the arrow docks the UI to a taskbar"
        end
        return "Taskbar collapse: off  -  the UI hides, reopen with " .. getKeyName(window.Keybind)
    end)
    local notifyHolder = create("Frame", {
        Name = "Notifications",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -20, 1, -20),
        Size = UDim2.new(0, 280, 1, -40),
        BackgroundTransparency = 1,
        Parent = gui
    })
    local function resizeNotifyHolder()
        notifyHolder.Size = UDim2.new(0, math.min(280, gui.AbsoluteSize.X - 40), 1, -40)
    end
    table.insert(window._connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resizeNotifyHolder))
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Bottom,
        Padding = UDim.new(0, 4),
        Parent = notifyHolder
    })
    window.NotifyHolder = notifyHolder
    window._notifyOrder = 0
    window._toasts = {}
    window.MaxNotifications = options.MaxNotifications or 4
    window._effectLayer = create("Frame", {
        Name = "Effects",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ZIndex = 60,
        Parent = body
    })
    window.ClickEffect = options.ClickEffect ~= false
    window._controlsDirty = true
    table.insert(window._connections, body.DescendantAdded:Connect(function(descendant)
        if descendant.Parent ~= window._effectLayer then
            window._controlsDirty = true
        end
    end))
    table.insert(window._connections, body.DescendantRemoving:Connect(function(descendant)
        if descendant.Parent ~= window._effectLayer then
            window._controlsDirty = true
        end
    end))
    local glowPosition = Vector2.new(0.3, 0.2)
    table.insert(window._frameSteps, function(deltaTime)
        if isTouch or not effectsEnabled or not window.Open or not window._introDone then
            return
        end
        local size = body.AbsoluteSize
        if size.X <= 0 or size.Y <= 0 then
            return
        end
        local origin = body.AbsolutePosition - gui.AbsolutePosition
        local pointer = getPointerPosition()
        local target = Vector2.new(
            math.clamp((pointer.X - origin.X) / size.X, -0.15, 1.15),
            math.clamp((pointer.Y - origin.Y) / size.Y, -0.15, 1.15)
        )
        if (target - glowPosition).Magnitude < 0.001 then
            return
        end
        glowPosition = glowPosition:Lerp(target, 1 - math.exp(-deltaTime * 6))
        lightGlow.Position = UDim2.fromScale(glowPosition.X, glowPosition.Y)
    end)
    sidebar.ZIndex = 8
    window._layoutParts = {Sidebar = sidebar, Divider = divider, Content = content, LogoBadge = logoBadge, Footer = footer}
    window._layoutHeader = layoutHeader
    window._cursorButton = cursorButton
    window._dockTrack = dockTrack
    window._requestedSize = Vector2.new(windowSize.X.Offset, windowSize.Y.Offset)
    window:_applyLayout()
    table.insert(window._connections, root:GetPropertyChangedSignal("Size"):Connect(function()
        window:_applyLayout()
    end))
    window:_createTaskbar(options)
    window:_createBackdrop(options)
    window:_updateBackdrop()
    window:_enableDrag()
    window:_enableClickEffects()
    window:_enableSpotlight()
    window:_buildScenery()
    local pet = create("TextButton", {
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -10, 1, -8),
        Size = UDim2.fromOffset(36, 36),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 3,
        Parent = sidebar
    })
    local petSprite = window:_addSprite(pet, "Mascot", 3, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 3})
    loopTween(petSprite, {Position = UDim2.new(0.5, 0, 0.5, -3)}, 1.3)
    pet.MouseButton1Click:Connect(function()
        playSound("Pop")
        burstSparks(pet, Theme.Accent)
        stopSpring(pet, "Position")
        pet.Position = UDim2.new(1, -10, 1, -22)
        spring(pet, "Position", UDim2.new(1, -10, 1, -8), 20, 0.3)
    end)
    for index, spot in ipairs({{0.34, 0.08}, {0.62, 0.94}, {0.95, 0.42}, {0.3, 0.72}, {0.78, 0.16}, {0.5, 0.5}}) do
        local charm = window:_addSprite(body, "Charm", 2, {Position = UDim2.fromScale(spot[1], spot[2]), ZIndex = -1}, 0.45)
        loopTween(charm, {Position = UDim2.new(spot[1], index % 2 == 0 and 8 or -8, spot[2], -16)}, 3 + index * 0.6)
    end
    window.MaxSize = options.MaxSize
    window.KeepOnScreen = options.KeepOnScreen ~= false
    window:_enableResize(options.MinSize or (isTouch and Vector2.new(320, 260) or Vector2.new(480, 360)))
    local savingOptions = options.ConfigurationSaving
    if type(savingOptions) == "table" and savingOptions.Enabled ~= false then
        window.ConfigFolder = savingOptions.FolderName or DEFAULT_NAME
        window.ConfigName = savingOptions.FileName or "default"
        window._autoSaveEnabled = savingOptions.AutoSave == true
    else
        window.ConfigFolder = DEFAULT_NAME
        window.ConfigName = "default"
        window._autoSaveEnabled = false
    end
    if window.ConfigFolder == DEFAULT_NAME and type(isfolder) == "function" then
        pcall(function()
            if not isfolder(DEFAULT_NAME) and isfolder("AirflowUI") then
                window.ConfigFolder = "AirflowUI"
            end
        end)
    end
    table.insert(window._connections, UserInputService.InputBegan:Connect(function(input, processed)
        if processed then
            return
        end
        if input.KeyCode == Enum.KeyCode.Escape and window._dialog and window._dialog.Dismissable then
            window._dialog.Cancel()
            return
        end
        if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == window.Keybind then
            task.defer(function()
                local wasConsumed = window._consumedKey == input.KeyCode and os.clock() - (window._consumedAt or 0) < 0.2
                window._consumedKey = nil
                if not wasConsumed and not window._destroyed then
                    window:_toggleVisibility()
                end
            end)
        end
    end))
    pcall(function()
        if typeof(syn) == "table" and typeof(syn.protect_gui) == "function" then
            syn.protect_gui(gui)
        end
    end)
    gui.Parent = options.Parent or getGuiParent()
    startPointerCalibration(gui)
    rootScale.Scale = 0.9
    shell.GroupTransparency = 1
    shadow.ImageTransparency = 1
    window.BodyStroke.Transparency = 1
    root.Visible = false
    window:_fitToScreen(true)
    table.insert(window._connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        window:_fitToScreen()
        window:_clampToScreen()
    end))
    if options.OpenButton ~= nil and options.OpenButton ~= false then
        window:_createOpenButton(type(options.OpenButton) == "table" and options.OpenButton or {})
    end
    window:_createReopenButton(options)
    window._customIcon = options.Icon ~= nil
    window:_applyThemeIcon()
    window._introDone = false
    window._instanceKey = instanceKey
    window._registry = registry
    if instanceMode ~= false then
        registry[instanceKey] = window
    end
    table.insert(Library.Windows, window)
    if options.Home then
        window:_buildHome(type(options.Home) == "table" and options.Home or {})
    end
    local loading = options.Loading
    if type(loading) == "table" then
        options.LoadingDuration = loading.Duration or options.LoadingDuration
        options.LoadingText = loading.Text or loading.Subtitle or options.LoadingText
        options.LoadingSteps = loading.Steps or options.LoadingSteps
        options.LoadingTitle = loading.Title or options.LoadingTitle
        loading = loading.Enabled ~= false
    end
    if loading == false then
        task.defer(function()
            window:_playIntro()
        end)
    else
        window:_showLoader(options)
    end
    window.CursorEverywhere = options.CursorEverywhere ~= false
    window.CollapseEnabled = options.CollapseEnabled ~= false
    window._onCollapseEnabled = options.OnCollapseEnabled
    window._collapseUiSet(window.CollapseEnabled, true)
    window._onCloudCursor = options.OnCloudCursor
    if options.CloudCursor == true then
        window:SetCloudCursor(true)
    end
    window._rememberSettings = options.RememberSettings ~= false
    if options.SettingsTab ~= false then
        window:_buildSettings()
        window:_loadInterface()
    end
    window:_syncLoops()
    return window, false
end

Library.CreateWindow = Library.Window

function Library:Notify(options)
    local window = Library.Windows[rawlen(Library.Windows)]
    if window then
        return window:Notify(options)
    end
end

function Library:Confirm(options)
    local window = Library.Windows[rawlen(Library.Windows)]
    if window then
        return window:Confirm(options)
    end
end

function Library:Dialog(options)
    local window = Library.Windows[rawlen(Library.Windows)]
    if window then
        return window:Dialog(options)
    end
end

local function isRegionVisible(object, boundary, point)
    local current = object
    while current and current ~= boundary and current:IsA("GuiObject") do
        if not current.Visible then
            return false
        end
        local parent = current.Parent
        if parent and parent ~= boundary and parent:IsA("GuiObject") and (parent.ClipsDescendants or parent:IsA("ScrollingFrame")) and not isPointInside(point, parent) then
            return false
        end
        current = parent
    end
    return true
end

function Window:_refreshControls()
    local controls = {}
    for _, descendant in ipairs(self.Body:GetDescendants()) do
        if descendant:IsA("GuiButton") or descendant:IsA("TextBox") or descendant:GetAttribute("NoDrag") then
            table.insert(controls, descendant)
        end
    end
    self._controls = controls
    self._controlsDirty = false
end

function Window:_overControl(point)
    if self._dialog then
        return true
    end
    if self._controlsDirty then
        self:_refreshControls()
    end
    for _, control in ipairs(self._controls) do
        if control.Parent and isPointInside(point, control) and isRegionVisible(control, self.Body, point) then
            return true
        end
    end
    return false
end

function Window:_overOverlay(point)
    if self._grip and isPointInside(point, self._grip) then
        return true
    end
    if self.OpenButton and self.OpenButton.Visible and isPointInside(point, self.OpenButton) then
        return true
    end
    if self._settingsOpen and isPointInside(point, self._settingsPanel) then
        return true
    end
    for _, child in ipairs(self.NotifyHolder:GetChildren()) do
        if child:IsA("GuiObject") and isPointInside(point, child) then
            return true
        end
    end
    return false
end

function Window:_enableDrag()
    local dragging = false
    local pointerDown = false
    local grabOffset = Vector2.zero
    local targetPosition
    local function getCenter()
        local root = self.Root
        return root.AbsolutePosition + root.AbsoluteSize * root.AnchorPoint - self.Gui.AbsolutePosition
    end
    table.insert(self._connections, UserInputService.InputBegan:Connect(function(input)
        if not isPointerPress(input) then
            return
        end
        if not self.Open or not self.Root.Visible then
            return
        end
        pointerDown = true
        local pointer = getPointerPosition()
        if not isPointInside(pointer, self.Body) or self:_overControl(pointer) or self:_overOverlay(pointer) then
            return
        end
        local pressedAt = os.clock()
        local pressOffset = pointer - getCenter()
        task.defer(function()
            if not pointerDown or dragging or not self.Open or self._destroyed then
                return
            end
            if lastControlPress >= pressedAt - 0.002 then
                return
            end
            dragging = true
            grabOffset = pressOffset
            local center = getCenter()
            stopSpring(self.Root, "Position")
            self.Root.Position = UDim2.fromOffset(center.X, center.Y)
            tween(self.Scale, {Scale = (self._fitScale or 1) * 1.012}, 0.16)
            tween(self.Shadow, {ImageTransparency = 0.4}, 0.16)
        end)
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if isPointerPress(input) then
            pointerDown = false
        end
        if not dragging then
            return
        end
        if isPointerPress(input) then
            dragging, targetPosition = false, nil
            tween(self.Scale, {Scale = self._fitScale or 1}, 0.4, Enum.EasingStyle.Quint)
            tween(self.Shadow, {ImageTransparency = 0.6}, 0.3)
            local momentum = springMomentum(self.Root, "Position")
            local position = self.Root.Position
            local landing = Vector2.new(position.X.Offset, position.Y.Offset) + momentum * 0.12
            if self.KeepOnScreen then
                local guiSize, half = self.Gui.AbsoluteSize, self.Root.AbsoluteSize / 2
                landing = Vector2.new(
                    math.clamp(landing.X, math.min(half.X, guiSize.X / 2), math.max(guiSize.X - half.X, guiSize.X / 2)),
                    math.clamp(landing.Y, math.min(half.Y, guiSize.Y / 2), math.max(guiSize.Y - half.Y, guiSize.Y / 2))
                )
            end
            self._basePosition = UDim2.fromOffset(landing.X, landing.Y)
            spring(self.Root, "Position", self._basePosition, 15, 0.76)
        end
    end))
    table.insert(self._frameSteps, function(deltaTime)
        if not dragging then
            return
        end
        targetPosition = getPointerPosition() - grabOffset
        self._basePosition = UDim2.fromOffset(targetPosition.X, targetPosition.Y)
        spring(self.Root, "Position", self._basePosition, 30, 0.82)
    end)
end

local TASKBAR_TOP_MARGIN = 14
local TASKBAR_HIDDEN_OFFSET = 90

function Window:_createTaskbar(options)
    local taskbar = create("Frame", {
        Name = "Taskbar",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, -TASKBAR_HIDDEN_OFFSET),
        Size = UDim2.fromOffset(240, TASKBAR_HEIGHT),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 30,
        Parent = self.Gui
    })
    local taskbarShadow = createShadow(taskbar, 22, 1)
    local bar = create("CanvasGroup", {
        Name = "Bar",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        Parent = taskbar
    })
    addCorner(bar, UDim.new(0, TASKBAR_HEIGHT / 2))
    local barStroke = addStroke(bar, Theme.Edge, 1, 1.5)
    addGlassEdge(barStroke)
    createSkyBackground(bar, -2)
    addGlassSheen(bar, -1)
    local row = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(0, TASKBAR_HEIGHT),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
        Parent = bar
    })
    addPadding(row, 14, 9)
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 6),
        Parent = row
    })
    local logo = create("ImageLabel", {
        Size = UDim2.fromOffset(26, 24),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Accent,
        ScaleType = Enum.ScaleType.Fit,
        LayoutOrder = 1,
        Parent = row
    })
    applyIcon(logo, options.Icon or Assets.Logo)
    local badge = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1, -3, 0, 3),
        Size = UDim2.fromOffset(16, 16),
        BackgroundColor3 = Theme.Error,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 5,
        Parent = logo
    })
    addCorner(badge, UDim.new(1, 0))
    addStroke(badge, Color3.new(1, 1, 1), 0, 2)
    local badgeLabel = createLabel({
        Size = UDim2.fromScale(1, 1),
        Text = "1",
        TextSize = 10,
        FontFace = Fonts.Bold,
        TextColor3 = Color3.new(1, 1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        ZIndex = 6,
        Parent = badge
    })
    local badgeScale = create("UIScale", {
        Parent = badge
    })
    loopTween(badgeScale, {Scale = 1.18}, 0.7)
    local title = createLabel({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = options.Title or "Cloudy Hub",
        TextSize = 14,
        TextTruncate = Enum.TextTruncate.None,
        LayoutOrder = 2,
        Parent = row
    })
    create("Frame", {
        Size = UDim2.fromOffset(1, 22),
        BackgroundColor3 = Theme.Stroke,
        BorderSizePixel = 0,
        LayoutOrder = 3,
        Parent = row
    })
    local expandButton = create("TextButton", {
        Name = "Expand",
        Size = UDim2.fromOffset(34, 34),
        BackgroundColor3 = Color3.new(1, 1, 1),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = 100,
        Parent = row
    })
    addCorner(expandButton, UDim.new(1, 0))
    addGradient(expandButton, Theme.AccentSoft, Theme.Accent, 90)
    local expandCaret = createCaret(expandButton, Theme.OnAccent, 16, 2, true)
    local pulseRing = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ZIndex = 1,
        Parent = expandButton
    })
    addCorner(pulseRing, UDim.new(1, 0))
    local pulseStroke = addStroke(pulseRing, Theme.Accent, 0.3, 2)
    local pulseScale = create("UIScale", {
        Parent = pulseRing
    })
    loopTween(pulseScale, {Scale = 1.32}, 1.1)
    loopTween(pulseStroke, {Transparency = 1}, 1.1)
    expandButton.MouseEnter:Connect(function()
        tween(expandCaret.Holder, {Position = UDim2.new(0.5, 0, 0.5, 2)}, 0.15)
    end)
    expandButton.MouseLeave:Connect(function()
        tween(expandCaret.Holder, {Position = UDim2.fromScale(0.5, 0.5)}, 0.2)
    end)
    expandButton.MouseButton1Click:Connect(function()
        spawnRipple(expandButton, Theme.OnAccent)
        self:Collapse(false)
    end)
    self:_bindTooltip(expandButton, "Expand window")
    local taskbarScale = create("UIScale", {Parent = taskbar})
    title.Visible = not isTouch
    local function syncWidth()
        local width = row.AbsoluteSize.X / math.max(taskbarScale.Scale, 0.01)
        taskbar.Size = UDim2.fromOffset(width, TASKBAR_HEIGHT)
        local room = self.Gui.AbsoluteSize.X - 12
        taskbarScale.Scale = (width > 0 and room > 0) and math.min(1, room / width) or 1
    end
    row:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncWidth)
    task.defer(syncWidth)
    self._syncTaskbarWidth = syncWidth
    self._taskbarBase = UDim2.new(0.5, 0, 0, TASKBAR_TOP_MARGIN)
    local dragging = false
    local pointerDown = false
    local grabOffset = Vector2.zero
    local function getAnchor()
        return taskbar.AbsolutePosition + Vector2.new(taskbar.AbsoluteSize.X / 2, 0) - self.Gui.AbsolutePosition
    end
    local function isOverButton(point)
        for _, child in ipairs(row:GetChildren()) do
            if child:IsA("GuiButton") and isPointInside(point, child) then
                return true
            end
        end
        return false
    end
    table.insert(self._connections, UserInputService.InputBegan:Connect(function(input)
        if not isPointerPress(input) or self.State ~= "Taskbar" or not taskbar.Visible then
            return
        end
        pointerDown = true
        local pointer = getPointerPosition()
        if isPointInside(pointer, taskbar) and not isOverButton(pointer) then
            local pressedAt = os.clock()
            local pressOffset = pointer - getAnchor()
            task.defer(function()
                if not pointerDown or dragging or self.State ~= "Taskbar" or self._destroyed then
                    return
                end
                if lastControlPress >= pressedAt - 0.002 then
                    return
                end
                dragging = true
                grabOffset = pressOffset
            end)
        end
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if isPointerPress(input) then
            pointerDown = false
        end
        if dragging and isPointerPress(input) then
            dragging = false
            local position = taskbar.Position
            local momentum = springMomentum(taskbar, "Position")
            local guiSize, half = self.Gui.AbsoluteSize, taskbar.AbsoluteSize.X / 2
            local x = position.X.Scale * guiSize.X + position.X.Offset + momentum.X * 0.12
            local y = position.Y.Scale * guiSize.Y + position.Y.Offset + momentum.Y * 0.12
            self._taskbarBase = UDim2.fromOffset(
                math.clamp(x, math.min(half, guiSize.X / 2), math.max(guiSize.X - half, guiSize.X / 2)),
                math.clamp(y, 0, math.max(guiSize.Y - TASKBAR_HEIGHT, 0))
            )
            spring(taskbar, "Position", self._taskbarBase, 15, 0.76)
        end
    end))
    table.insert(self._frameSteps, function(deltaTime)
        if not dragging then
            return
        end
        local guiSize = self.Gui.AbsoluteSize
        local halfWidth = taskbar.AbsoluteSize.X / 2
        local target = getPointerPosition() - grabOffset
        local clampedTarget = Vector2.new(
            math.clamp(target.X, math.min(halfWidth, guiSize.X / 2), math.max(guiSize.X - halfWidth, guiSize.X / 2)),
            math.clamp(target.Y, 0, math.max(guiSize.Y - TASKBAR_HEIGHT, 0))
        )
        if taskbar.Position.X.Scale ~= 0 then
            local anchor = getAnchor()
            taskbar.Position = UDim2.fromOffset(anchor.X, anchor.Y)
        end
        self._taskbarBase = UDim2.fromOffset(clampedTarget.X, clampedTarget.Y)
        spring(taskbar, "Position", self._taskbarBase, 30, 0.82)
    end)
    self.Taskbar = taskbar
    self._taskbarBar = bar
    self._taskbarStroke = barStroke
    self._taskbarShadow = taskbarShadow
    self._taskbarRow = row
    self._taskbarTitle = title
    self._taskbarLogo = logo
    self._badge = badge
    self._badgeLabel = badgeLabel
end

function Window:_addTaskbarTab(tab, icon)
    local button = create("TextButton", {
        Size = UDim2.fromOffset(32, 32),
        BackgroundColor3 = CHIP.Fill,
        BackgroundTransparency = 0,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = 10 + rawlen(self.Tabs),
        Parent = self._taskbarRow
    })
    addCorner(button, UDim.new(1, 0))
    self:_bindTooltip(button, tab.Name)
    local image
    if icon ~= nil then
        image = create("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(16, 16),
            BackgroundTransparency = 1,
            ImageColor3 = CHIP.Ink,
            ScaleType = Enum.ScaleType.Fit,
            Parent = button
        })
        applyIcon(image, icon)
        if image.Image == "" then
            image:Destroy()
            image = nil
        end
    end
    local letter
    if not image then
        letter = createLabel({
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromScale(1, 1),
            Text = string.upper(string.sub(tab.Name, 1, 1)),
            TextSize = 13,
            TextColor3 = CHIP.Ink,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.None,
            Parent = button
        })
    end
    bindPressable(button, 1, 0.82, image or letter)
    tab._taskbarActive = false
    function tab._setTaskbarActive(active)
        tab._taskbarActive = active
        local pastel = CHIP
        tween(button, {
            BackgroundTransparency = 0,
            BackgroundColor3 = active and Theme.Accent or pastel.Fill
        }, 0.2)
        if image then
            tween(image, {ImageColor3 = active and Theme.OnAccent or pastel.Ink}, 0.2)
        else
            tween(letter, {TextColor3 = active and Theme.OnAccent or pastel.Ink}, 0.2)
        end
    end
    button.MouseEnter:Connect(function()
        if not tab._taskbarActive then
            tween(button, {BackgroundTransparency = 0.35}, 0.12)
        end
    end)
    button.MouseLeave:Connect(function()
        if not tab._taskbarActive then
            tween(button, {BackgroundTransparency = 0}, 0.2)
        end
    end)
    button.MouseButton1Click:Connect(function()
        self:SelectTab(tab)
        self:Collapse(false)
    end)
end

local SHUTTER_LINE = 4
local SHUTTER_DOT = 46
local REOPEN_SIZE = 58

function Window:_dockPosition()
    local base = self._taskbarBase
    return UDim2.new(base.X.Scale, base.X.Offset, base.Y.Scale, base.Y.Offset + TASKBAR_HEIGHT / 2)
end

function Window:_iconPosition()
    local holder = self._reopenHolder
    if not holder then
        return nil
    end
    local guiSize = self.Gui.AbsoluteSize
    local position, anchor = holder.Position, holder.AnchorPoint
    return UDim2.fromOffset(
        position.X.Scale * guiSize.X + position.X.Offset + (0.5 - anchor.X) * REOPEN_SIZE,
        position.Y.Scale * guiSize.Y + position.Y.Offset + (0.5 - anchor.Y) * REOPEN_SIZE
    )
end

function Window:_guard()
    local generation = self._stateGeneration
    return function()
        return self._stateGeneration == generation and not self._destroyed
    end
end

function Window:_beam(position, delayTime)
    if not effectsEnabled then
        return
    end
    task.delay(delayTime, function()
        if self._destroyed then
            return
        end
        local width = self.Root.Size.X.Offset * (self._fitScale or 1) * 1.15
        local beam = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = position,
            Size = UDim2.fromOffset(40, 2),
            BackgroundColor3 = Theme.Edge,
            BorderSizePixel = 0,
            ZIndex = 45,
            Parent = self.Gui
        })
        local glow = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.new(1, 0, 0, 16),
            BackgroundColor3 = Theme.Glow,
            BackgroundTransparency = 0.45,
            BorderSizePixel = 0,
            ZIndex = 44,
            Parent = beam
        })
        for _, target in ipairs({beam, glow}) do
            addCorner(target, UDim.new(1, 0))
            create("UIGradient", {
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.5, 0),
                    NumberSequenceKeypoint.new(1, 1)
                }),
                Parent = target
            })
        end
        tween(beam, {Size = UDim2.fromOffset(width, 2)}, 0.22, Enum.EasingStyle.Quint)
        task.delay(0.2, function()
            tween(beam, {Size = UDim2.fromOffset(12, 1), BackgroundTransparency = 1}, 0.3, Enum.EasingStyle.Quint)
            tween(glow, {BackgroundTransparency = 1}, 0.25)
        end)
        task.delay(0.55, function()
            beam:Destroy()
        end)
    end)
end

function Window:_animateWindowIn(origin)
    local root, shell = self.Root, self.Shell
    local current = self:_guard()
    local function openVertically()
        tween(shell, {Size = UDim2.fromScale(1, 1)}, 0.34, Enum.EasingStyle.Quint)
        tween(self.Shadow, {ImageTransparency = 0.6}, 0.4)
        task.delay(0.3, function()
            if current() then
                self._grip.Visible = true
                self:_sweepShine()
            end
        end)
    end
    self.Scale.Scale = self._fitScale or 1
    if root.Visible then
        tween(root, {Position = self._basePosition}, 0.3, Enum.EasingStyle.Quint)
        tween(shell, {GroupTransparency = 0}, 0.2)
        tween(self.BodyStroke, {Transparency = 0}, 0.2)
        openVertically()
        return
    end
    shell.Size = UDim2.fromOffset(SHUTTER_DOT, SHUTTER_LINE)
    shell.GroupTransparency = 1
    self.BodyStroke.Transparency = 1
    self.Shadow.ImageTransparency = 1
    self._grip.Visible = false
    root.Position = origin or self._basePosition
    root.Visible = true
    self:_beam(self._basePosition, origin and 0.22 or 0.06)
    tween(shell, {GroupTransparency = 0}, 0.14)
    tween(self.BodyStroke, {Transparency = 0}, 0.14)
    tween(root, {Position = self._basePosition}, 0.28, Enum.EasingStyle.Quint)
    task.delay(origin and 0.2 or 0.04, function()
        if not current() then
            return
        end
        tween(shell, {Size = UDim2.new(1, 0, 0, SHUTTER_LINE)}, 0.22, Enum.EasingStyle.Quart)
        task.delay(0.2, function()
            if current() then
                openVertically()
            end
        end)
    end)
end

function Window:_animateWindowOut(target)
    local root, shell = self.Root, self.Shell
    local current = self:_guard()
    self._grip.Visible = false
    self:_beam(self._basePosition, 0.2)
    tween(self.Shadow, {ImageTransparency = 1}, 0.18)
    tween(shell, {Size = UDim2.new(1, 0, 0, SHUTTER_LINE)}, 0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut)
    task.delay(0.28, function()
        if not current() then
            return
        end
        tween(shell, {Size = UDim2.fromOffset(SHUTTER_DOT, SHUTTER_LINE)}, 0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut)
        task.delay(0.16, function()
            if not current() then
                return
            end
            if target then
                tween(root, {Position = target}, 0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
            end
            tween(shell, {GroupTransparency = 1}, 0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            tween(self.BodyStroke, {Transparency = 1}, 0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
        end)
    end)
end

function Window:_animateTaskbarIn()
    local taskbar, bar = self.Taskbar, self._taskbarBar
    local current = self:_guard()
    if not taskbar.Visible then
        bar.Size = UDim2.fromOffset(SHUTTER_DOT, SHUTTER_LINE)
        bar.GroupTransparency = 1
        self._taskbarStroke.Transparency = 1
        self._taskbarShadow.ImageTransparency = 1
        taskbar.Visible = true
    end
    taskbar.Position = self._taskbarBase
    self._syncTaskbarWidth()
    task.defer(self._syncTaskbarWidth)
    tween(bar, {GroupTransparency = 0}, 0.12)
    tween(self._taskbarStroke, {Transparency = 0}, 0.12)
    tween(bar, {Size = UDim2.new(1, 0, 0, SHUTTER_LINE)}, 0.2, Enum.EasingStyle.Quart)
    task.delay(0.18, function()
        if current() then
            tween(bar, {Size = UDim2.fromScale(1, 1)}, 0.3, Enum.EasingStyle.Quint)
            tween(self._taskbarShadow, {ImageTransparency = 0.6}, 0.3)
        end
    end)
end

function Window:_animateTaskbarOut()
    local bar = self._taskbarBar
    local current = self:_guard()
    tween(self._taskbarShadow, {ImageTransparency = 1}, 0.14)
    tween(bar, {Size = UDim2.new(1, 0, 0, SHUTTER_LINE)}, 0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut)
    task.delay(0.16, function()
        if current() then
            tween(bar, {Size = UDim2.fromOffset(SHUTTER_DOT, SHUTTER_LINE), GroupTransparency = 1}, 0.16, Enum.EasingStyle.Quart)
            tween(self._taskbarStroke, {Transparency = 1}, 0.16)
        end
    end)
end

function Window:_setState(state)
    if state == self.State or not self._introDone or self._destroyed then
        return
    end
    local previous = self.State
    self.State = state
    self.Open = state == "Open"
    self._stateGeneration += 1
    local current = self:_guard()
    if self.OpenButton then
        self.OpenButton.Visible = state ~= "Taskbar"
    end
    self:_updateReopenButton()
    if state == "Hidden" then
        self:ToggleSettings(false)
    end
    self:_hideTooltip()
    self:_setUnread(0)
    self:_syncLoops()
    self:_updateBackdrop()
    playSound(state == "Open" and "Expand" or "Collapse")
    if previous ~= "Hidden" then
        self._lastVisibleState = previous
    end
    if state == "Open" then
        if previous == "Taskbar" then
            self:_animateTaskbarOut()
            task.delay(0.3, function()
                if current() then
                    self:_animateWindowIn(self:_dockPosition())
                end
            end)
        else
            self:_animateWindowIn(self:_iconPosition())
        end
        task.delay(1.2, function()
            if current() then
                self:_clampToScreen()
            end
        end)
    elseif state == "Taskbar" then
        if previous == "Open" then
            self:_animateWindowOut(self:_dockPosition())
            task.delay(0.62, function()
                if current() then
                    self:_animateTaskbarIn()
                end
            end)
        else
            self:_animateTaskbarIn()
        end
    elseif previous == "Open" then
        self:_animateWindowOut(self:_iconPosition())
    else
        self:_animateTaskbarOut()
    end
    task.delay(0.76, function()
        if not current() then
            return
        end
        if self.State ~= "Open" then
            self.Root.Visible = false
        end
        if self.State ~= "Taskbar" then
            self.Taskbar.Visible = false
        end
    end)
end

function Window:Toggle(value)
    if not self._introDone then
        return
    end
    if value == nil then
        value = self.State ~= "Open"
    end
    self:_setState(value and "Open" or "Hidden")
end

function Window:Collapse(value)
    if not self._introDone then
        return
    end
    if value == nil then
        value = self.State == "Open"
    end
    if value and not self.CollapseEnabled then
        self:_setState("Hidden")
        self:_hintReopen()
        return
    end
    self:_setState(value and "Taskbar" or "Open")
end

function Window:SetCollapseEnabled(enabled)
    enabled = enabled ~= false
    if self.CollapseEnabled == enabled then
        return
    end
    self.CollapseEnabled = enabled
    self:_saveInterface()
    local toggle = self._collapseToggle
    if toggle and toggle:Get() ~= enabled then
        toggle:Set(enabled, true)
    end
    if self._collapseUiSet then
        self._collapseUiSet(enabled)
    end
    if not enabled and self.State == "Taskbar" then
        self:_setState("Open")
    end
    safeCall(self._onCollapseEnabled, enabled)
end

function Window:SetCursorEverywhere(enabled)
    self.CursorEverywhere = enabled ~= false
end

function Window:_hintReopen()
    if isTouch or self._destroyed then
        return
    end
    local now = os.clock()
    if now - (self._lastReopenHint or -100) < 20 then
        return
    end
    self._lastReopenHint = now
    self:Notify({
        Title = "UI hidden",
        Content = "Press " .. getKeyName(self.Keybind) .. " to open it again",
        Type = "Info",
        Duration = 3.5
    })
end

function Window:_toggleVisibility()
    if not self._introDone then
        return
    end
    if self.State == "Hidden" then
        local restore = self._lastVisibleState or "Open"
        if restore == "Taskbar" and not self.CollapseEnabled then
            restore = "Open"
        end
        self:_setState(restore)
    else
        self:_setState("Hidden")
    end
end

local function popIn(object, delay, force)
    if not object.Visible and not force then
        return
    end
    object.Visible = false
    task.delay(delay, function()
        if not object.Parent then
            return
        end
        local popScale = create("UIScale", {
            Scale = 0.94,
            Parent = object
        })
        object.Visible = true
        tween(popScale, {Scale = 1}, 0.4, Enum.EasingStyle.Quint)
        task.delay(0.4, function()
            popScale:Destroy()
        end)
    end)
end

local function popScale(object, delay)
    local popper = create("UIScale", {
        Scale = 0.9,
        Parent = object
    })
    task.delay(delay, function()
        if popper.Parent then
            tween(popper, {Scale = 1}, 0.45, Enum.EasingStyle.Quint)
            task.delay(0.47, function()
                popper:Destroy()
            end)
        end
    end)
end

function Window:_revealCards(tab, delay)
    if tab._revealed then
        return
    end
    tab._revealed = true
    local index = 0
    for _, child in ipairs(tab.List:GetChildren()) do
        if child:IsA("GuiObject") then
            popScale(child, (delay or 0) + index * 0.035)
            index += 1
        end
    end
end

function Window:_playIntro(fromLoader)
    if self._introDone then
        return
    end
    self._introDone = true
    if not Library._soundsPreloaded then
        Library._soundsPreloaded = true
        Library:PreloadSounds()
    end
    task.delay(1, function()
        self._autoSaveReady = true
    end)
    local root, shell, shadow = self.Root, self.Shell, self.Shadow
    local home = UDim2.fromScale(0.5, 0.5)
    if self.CurrentTab then
        self:_revealCards(self.CurrentTab, fromLoader and 0.15 or 0.4)
    end
    self._basePosition = home
    if fromLoader then
        root.Visible = true
        self.Scale.Scale = self._fitScale or 1
        root.Position = home
        tween(shell, {GroupTransparency = 0}, 0.3)
        tween(self.BodyStroke, {Transparency = 0}, 0.3)
        tween(shadow, {ImageTransparency = 0.6}, 0.3)
    else
        playSound("Open")
        self:_animateWindowIn(nil)
    end
    task.delay(0.4, function()
        if not self._destroyed then
            self:_sweepShine()
        end
    end)
    for index, section in ipairs(self.Sections or {}) do
        popIn(section.Header, 0.08 + index * 0.05, true)
    end
    for index, tab in ipairs(self.Tabs) do
        popIn(tab._button, 0.1 + index * 0.05, true)
    end
    self.Indicator.Visible = false
    local currentIndex = table.find(self.Tabs, self.CurrentTab) or rawlen(self.Tabs)
    task.delay(0.14 + currentIndex * 0.05, function()
        if self.CurrentTab then
            self:_placeIndicator(self.CurrentTab)
        end
    end)
    task.delay(0.7, function()
        if not self._destroyed then
            self:_clampToScreen()
        end
    end)
end

function Window:_showLoader(options)
    local duration = options.LoadingDuration or 1.6
    local loader = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 16),
        Size = UDim2.fromOffset(320, 136),
        BackgroundTransparency = 1,
        ZIndex = 10,
        Parent = self.Gui
    })
    local loaderScale = create("UIScale", {
        Scale = 0.92,
        Parent = loader
    })
    local loaderShadow = createShadow(loader, 26, 1)
    local card = create("CanvasGroup", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        Parent = loader
    })
    local cardCorner = addCorner(card, UDim.new(0, 16))
    local cardStroke = addStroke(card, Theme.Edge, 1, 1.5)
    addGlassEdge(cardStroke)
    createSkyBackground(card, -2)
    addGlassSheen(card, -1)
    local iconHolder = create("Frame", {
        Position = UDim2.fromOffset(24, 26),
        Size = UDim2.fromOffset(44, 40),
        BackgroundTransparency = 1,
        Parent = card
    })
    local iconImage = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(0.5, 0.5),
        Rotation = -14,
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Accent,
        ImageTransparency = 1,
        ScaleType = Enum.ScaleType.Fit,
        Parent = iconHolder
    })
    applyIcon(iconImage, options.Icon or Assets.Logo)
    local orbit = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(46, 46),
        Size = UDim2.fromOffset(56, 56),
        BackgroundTransparency = 1,
        Parent = card
    })
    addCorner(orbit, UDim.new(1, 0))
    local orbitStroke = addStroke(orbit, Theme.Accent, 0, 2)
    local orbitGradient = create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.6, 1),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = orbitStroke
    })
    loopTween(orbitGradient, {Rotation = 360}, 1.1, true)
    task.delay(0.15, function()
        tween(iconImage, {
            Size = UDim2.fromScale(0.9, 0.9),
            Rotation = 0
        }, 0.6, Enum.EasingStyle.Quint)
        tween(iconImage, {ImageTransparency = 0}, 0.4)
    end)
    createLabel({
        Position = UDim2.fromOffset(82, 28),
        Size = UDim2.new(1, -104, 0, 22),
        Text = options.LoadingTitle or options.Title or "Cloudy Hub",
        TextSize = 20,
        Parent = card
    })
    local statusLabel = createLabel({
        Position = UDim2.fromOffset(82, 51),
        Size = UDim2.new(1, -104, 0, 16),
        Text = options.LoadingText or options.Subtitle or "Loading",
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        Parent = card
    })
    local progressTrack = create("Frame", {
        Position = UDim2.new(0, 24, 1, -32),
        Size = UDim2.new(1, -48, 0, 6),
        BackgroundColor3 = Theme.Track,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = card
    })
    addCorner(progressTrack, UDim.new(1, 0))
    local progressFill = create("Frame", {
        Size = UDim2.fromScale(0, 1),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Parent = progressTrack
    })
    addCorner(progressFill, UDim.new(1, 0))
    local shine = create("Frame", {
        Position = UDim2.fromScale(-0.4, 0),
        Size = UDim2.fromScale(0.4, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.5,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = progressTrack
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = shine
    })
    tween(card, {GroupTransparency = 0}, 0.4, Enum.EasingStyle.Quint)
    tween(loader, {Position = UDim2.fromScale(0.5, 0.5)}, 0.4, Enum.EasingStyle.Quint)
    tween(loaderScale, {Scale = 1}, 0.5, Enum.EasingStyle.Quint)
    tween(loaderShadow, {ImageTransparency = 0.6}, 0.4)
    local shineTween = TweenService:Create(shine, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1), {
        Position = UDim2.fromScale(1, 0)
    })
    shineTween:Play()
    tween(progressFill, {Size = UDim2.fromScale(0.85, 1)}, duration * 0.8, Enum.EasingStyle.Quart)
    task.spawn(getIconLibrary)
    local steps = options.LoadingSteps or {
        "Preparing interface",
        "Loading icons",
        "Almost there"
    }
    local stepCount = rawlen(steps)
    for index, stepText in ipairs(steps) do
        task.delay(duration * (index - 1) / stepCount, function()
            if card.Parent then
                statusLabel.Text = stepText
            end
        end)
    end
    task.delay(duration, function()
        tween(progressFill, {Size = UDim2.fromScale(1, 1)}, 0.25, Enum.EasingStyle.Quint)
        task.delay(0.25, function()
            shineTween:Cancel()
            for _, child in ipairs(card:GetChildren()) do
                if child:IsA("TextLabel") then
                    tween(child, {TextTransparency = 1}, 0.15)
                end
            end
            for _, child in ipairs(iconHolder:GetChildren()) do
                tween(child, {ImageTransparency = 1}, 0.15)
            end
            tween(orbitStroke, {Transparency = 1}, 0.15)
            tween(progressTrack, {BackgroundTransparency = 1}, 0.15)
            tween(progressFill, {BackgroundTransparency = 1}, 0.15)
            tween(shine, {BackgroundTransparency = 1}, 0.1)
            local fitScale = self._fitScale or 1
            local windowSize = self.Root.Size
            tween(loader, {
                Size = UDim2.fromOffset(windowSize.X.Offset * fitScale, windowSize.Y.Offset * fitScale),
                Position = UDim2.fromScale(0.5, 0.5)
            }, 0.5, Enum.EasingStyle.Quint)
            tween(cardCorner, {CornerRadius = UDim.new(0, BODY_RADIUS)}, 0.5, Enum.EasingStyle.Quint)
            tween(loaderScale, {Scale = 1}, 0.5, Enum.EasingStyle.Quint)
            task.delay(0.28, function()
                self:_playIntro(true)
                tween(card, {GroupTransparency = 1}, 0.25)
                tween(cardStroke, {Transparency = 1}, 0.2)
                tween(loaderShadow, {ImageTransparency = 1}, 0.2)
            end)
            task.delay(0.6, function()
                loader:Destroy()
            end)
        end)
    end)
end

function Window:_fitToScreen(instant)
    local guiSize = self.Gui.AbsoluteSize
    if guiSize.X == 0 or guiSize.Y == 0 then
        return
    end
    local wanted = self._requestedSize
    if isTouch and wanted and wanted.X > 0 then
        local width = math.max(320, math.min(guiSize.X - 16, wanted.X))
        local height = math.max(260, math.min(guiSize.Y - 16, wanted.Y))
        if self.Root.Size.X.Offset ~= width or self.Root.Size.Y.Offset ~= height then
            self.Root.Size = UDim2.fromOffset(width, height)
        end
    end
    if self._syncTaskbarWidth then
        self._syncTaskbarWidth()
    end
    local rootSize = self.Root.Size
    local fit = math.min(1, (guiSize.X - 24) / math.max(rootSize.X.Offset, 1), (guiSize.Y - 24) / math.max(rootSize.Y.Offset, 1))
    self._fitScale = math.max(fit, 0.45)
    if self._introDone and self.Open then
        if instant then
            self.Scale.Scale = self._fitScale
        else
            tween(self.Scale, {Scale = self._fitScale}, 0.2)
        end
    end
end

function Window:_clampToScreen()
    if not self.KeepOnScreen or not self.Open then
        return
    end
    local guiSize = self.Gui.AbsoluteSize
    local root = self.Root
    local halfSize = root.AbsoluteSize / 2
    local center = root.AbsolutePosition + halfSize - self.Gui.AbsolutePosition
    local clamped = Vector2.new(
        math.clamp(center.X, math.min(halfSize.X, guiSize.X / 2), math.max(guiSize.X - halfSize.X, guiSize.X / 2)),
        math.clamp(center.Y, math.min(halfSize.Y, guiSize.Y / 2), math.max(guiSize.Y - halfSize.Y, guiSize.Y / 2))
    )
    if (clamped - center).Magnitude > 0.5 then
        self._basePosition = UDim2.fromOffset(clamped.X, clamped.Y)
        tween(root, {Position = self._basePosition}, 0.25, Enum.EasingStyle.Quint)
    end
end

function Window:_createReopenButton(options)
    local shape = options.ReopenButton
    if shape == nil or shape == true then
        shape = "Circle"
    end
    if shape ~= "Circle" and shape ~= "Square" then
        return
    end
    local gui = self.Gui
    local radius = shape == "Circle" and UDim.new(1, 0) or UDim.new(0, 18)
    local holder = create("Frame", {
        Name = "ReopenButton",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 45, 0.5, 0),
        Size = UDim2.fromOffset(58, 58),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 40,
        Parent = gui
    })
    local holderScale = create("UIScale", {
        Scale = 0.01,
        Parent = holder
    })
    for layer, transparency in ipairs({0.86, 0.9, 0.93, 0.955, 0.975}) do
        local shade = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 3),
            Size = UDim2.new(1, layer * 4, 1, layer * 4),
            BackgroundColor3 = Theme.Shadow,
            BackgroundTransparency = transparency,
            BorderSizePixel = 0,
            ZIndex = 39,
            Parent = holder
        })
        addCorner(shade, shape == "Circle" and UDim.new(1, 0) or UDim.new(0, 18 + layer * 2))
    end
    for index = 1, 2 do
        local ring = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            ZIndex = 40,
            Parent = holder
        })
        addCorner(ring, radius)
        local ringStroke = addStroke(ring, Theme.Accent, 1, 1.5)
        local ringScale = create("UIScale", {
            Parent = ring
        })
        task.delay((index - 1) * 1.1, function()
            if ring.Parent then
                ringStroke.Transparency = 0.3
                loopTween(ringScale, {Scale = 1.6}, 2.2, true)
                loopTween(ringStroke, {Transparency = 1}, 2.2, true)
            end
        end)
    end
    local button = create("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        Text = "",
        AutoButtonColor = false,
        ZIndex = 41,
        Parent = holder
    })
    addCorner(button, radius)
    addGradient(button, Theme.Card, Theme.SkyMiddle, 90)
    local rimStroke = addStroke(button, Color3.new(1, 1, 1), 0, 2)
    local rimGradient = create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.Accent),
            ColorSequenceKeypoint.new(0.5, Theme.Edge),
            ColorSequenceKeypoint.new(1, Theme.Accent)
        }),
        Parent = rimStroke
    })
    loopTween(rimGradient, {Rotation = 360}, 3, true)
    button.MouseEnter:Connect(function()
        if self.State == "Hidden" then
            tween(holderScale, {Scale = 1.08}, 0.18)
        end
    end)
    button.MouseLeave:Connect(function()
        if self.State == "Hidden" then
            tween(holderScale, {Scale = 1}, 0.22)
        end
    end)
    local logo = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(34, 30),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Accent,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 42,
        Parent = button
    })
    applyIcon(logo, options.Icon or Assets.Logo)
    self._reopenLogo = logo
    local pressing, moved = false, false
    local grabOffset, pressOrigin = Vector2.zero, Vector2.zero
    button.InputBegan:Connect(function(input)
        if isPointerPress(input) then
            pressing, moved = true, false
            pressOrigin = getPointerPosition()
            grabOffset = pressOrigin - (holder.AbsolutePosition + holder.AbsoluteSize / 2)
            tween(holderScale, {Scale = 0.92}, 0.08)
        end
    end)
    table.insert(self._connections, UserInputService.InputChanged:Connect(function(input)
        if not pressing or not isPointerMove(input) then
            return
        end
        local pointer = getPointerPosition()
        if (pointer - pressOrigin).Magnitude > 6 then
            moved = true
        end
        if not moved then
            return
        end
        local target = pointer - grabOffset - gui.AbsolutePosition
        if holder.Position.X.Scale ~= 0 or holder.Position.Y.Scale ~= 0 then
            local center = holder.AbsolutePosition + holder.AbsoluteSize / 2 - gui.AbsolutePosition
            holder.Position = UDim2.fromOffset(center.X, center.Y)
        end
        spring(holder, "Position", UDim2.fromOffset(math.clamp(target.X, 29, math.max(gui.AbsoluteSize.X - 29, 29)), math.clamp(target.Y, 29, math.max(gui.AbsoluteSize.Y - 29, 29))), 30, 0.72)
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if pressing and isPointerPress(input) then
            pressing = false
            tween(holderScale, {Scale = 1}, 0.3, Enum.EasingStyle.Quint)
            if not moved then
                playSound("Open")
                self:Toggle(true)
            end
        end
    end))
    self._reopenHolder = holder
    self._reopenScale = holderScale
end

function Window:_updateReopenButton()
    local holder = self._reopenHolder
    if not holder then
        return
    end
    self._reopenToken = (self._reopenToken or 0) + 1
    local token = self._reopenToken
    if self.State == "Hidden" and not self._destroyed then
        task.delay(0.56, function()
            if self._reopenToken == token and not self._destroyed then
                holder.Visible = true
                tween(self._reopenScale, {Scale = 1}, 0.32, Enum.EasingStyle.Quint)
            end
        end)
    else
        tween(self._reopenScale, {Scale = 0.01}, 0.22, Enum.EasingStyle.Quint)
        task.delay(0.24, function()
            if self._reopenToken == token then
                holder.Visible = false
            end
        end)
    end
end

function Window:_createOpenButton(options)
    local gui = self.Gui
    local button = create("TextButton", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 14),
        Size = UDim2.fromOffset(0, 40),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = Theme.Card,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 30,
        Parent = gui
    })
    addCorner(button, UDim.new(1, 0))
    addStroke(button, Theme.StrokeHover)
    addGradient(button, Theme.SkyMiddle, Theme.Card, 90)
    addPadding(button, 12, 16)
    local buttonIcon = create("ImageLabel", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(22, 20),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Accent,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 31,
        Parent = button
    })
    applyIcon(buttonIcon, options.Icon or Assets.Logo)
    createLabel({
        Position = UDim2.fromOffset(30, 0),
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = options.Title or "Cloudy Hub",
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.None,
        ZIndex = 31,
        Parent = button
    })
    self.OpenButton = button
    local pressing, moved = false, false
    local grabOffset, pressOrigin = Vector2.zero, Vector2.zero
    button.InputBegan:Connect(function(input)
        if isPointerPress(input) then
            pressing, moved = true, false
            pressOrigin = getPointerPosition()
            grabOffset = pressOrigin - button.AbsolutePosition
        end
    end)
    table.insert(self._connections, UserInputService.InputChanged:Connect(function(input)
        if not pressing then
            return
        end
        if isPointerMove(input) then
            local pointer = getPointerPosition()
            if (pointer - pressOrigin).Magnitude > 4 then
                moved = true
            end
            if not moved then
                return
            end
            local target = pointer - grabOffset - gui.AbsolutePosition
            button.AnchorPoint = Vector2.new(0, 0)
            button.Position = UDim2.fromOffset(math.clamp(target.X, 0, math.max(gui.AbsoluteSize.X - button.AbsoluteSize.X, 0)), math.clamp(target.Y, 0, math.max(gui.AbsoluteSize.Y - button.AbsoluteSize.Y, 0)))
        end
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if pressing and isPointerPress(input) then
            pressing = false
            if not moved then
                self:Toggle()
            end
        end
    end))
end

function Window:_enableResize(minimumSize)
    local maximumSize = self.MaxSize or Vector2.new(math.huge, math.huge)
    local grip = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1, 4, 1, 4),
        Size = UDim2.fromOffset(32, 32),
        BackgroundTransparency = 1,
        Active = true,
        ZIndex = 20,
        Parent = self.Root
    })
    self._grip = grip
    local gripImage = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, -16, 0.5, -16),
        Size = UDim2.fromOffset(96, 96),
        BackgroundTransparency = 1,
        Image = Assets.Grip,
        ImageColor3 = Theme.Accent,
        ImageTransparency = 0.8,
        ZIndex = 20,
        Parent = grip
    })
    local resizing = false
    local startSize = self.Root.Size
    local startPointer = Vector2.zero
    local targetSize
    grip.InputBegan:Connect(function(input)
        if isPointerPress(input) then
            resizing = true
            startSize = self.Root.Size
            startPointer = getPointerPosition()
            tween(gripImage, {ImageTransparency = 0.35}, 0.1)
        end
    end)
    grip.MouseEnter:Connect(function()
        if not resizing then
            tween(gripImage, {ImageTransparency = 0.35}, 0.1)
        end
    end)
    grip.MouseLeave:Connect(function()
        if not resizing then
            tween(gripImage, {ImageTransparency = 0.8}, 0.17)
        end
    end)
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if resizing and isPointerPress(input) then
            resizing = false
            tween(gripImage, {ImageTransparency = 0.8}, 0.17)
            if targetSize then
                self.Root.Size = UDim2.fromOffset(targetSize.X, targetSize.Y)
                targetSize = nil
            end
            self._requestedSize = Vector2.new(self.Root.Size.X.Offset, self.Root.Size.Y.Offset)
            self:_fitToScreen()
            self:_clampToScreen()
        end
    end))
    table.insert(self._frameSteps, function(deltaTime)
        if not resizing then
            return
        end
        local delta = (getPointerPosition() - startPointer) / self.Scale.Scale
        targetSize = Vector2.new(
            math.clamp(startSize.X.Offset + delta.X * 2, minimumSize.X, maximumSize.X),
            math.clamp(startSize.Y.Offset + delta.Y * 2, minimumSize.Y, maximumSize.Y)
        )
        local currentSize = Vector2.new(self.Root.Size.X.Offset, self.Root.Size.Y.Offset)
        local alpha = 1 - math.exp(-deltaTime * 35)
        local blended = currentSize:Lerp(targetSize, alpha)
        blended = Vector2.new(math.floor(blended.X + 0.5), math.floor(blended.Y + 0.5))
        if blended ~= currentSize then
            self.Root.Size = UDim2.fromOffset(blended.X, blended.Y)
        end
    end)
end

local function sanitizeConfigName(name)
    name = tostring(name or ""):gsub("[%c/\\:%*%?\"<>|]", ""):gsub("%.%.+", "."):gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "")
    if name == "" then
        return nil
    end
    return name
end

local function getConfigPath(window, name)
    local cleanName = sanitizeConfigName(name)
    if not cleanName then
        return nil, "invalid config name"
    end
    return window.ConfigFolder .. "/" .. cleanName .. ".json", cleanName
end

local function fileApiAvailable()
    return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
end

local function ensureFolder(folder)
    if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(folder) then
        makefolder(folder)
    end
end

local function serializeFlag(flag)
    local flagType = flag._type
    local value = flag:Get()
    if flagType == "Keybind" then
        return {
            Type = flagType,
            Value = value and value.Name or nil
        }
    elseif flagType == "ColorPicker" then
        return {
            Type = flagType,
            Value = {value.R, value.G, value.B}
        }
    end
    return {
        Type = flagType,
        Value = value
    }
end

local function applyFlag(flag, saved, silent)
    local flagType = flag._type
    local value = saved.Value
    if flagType == "Keybind" then
        flag:Set(parseKeyCode(value), silent)
    elseif flagType == "ColorPicker" then
        if type(value) == "table" then
            flag:Set(Color3.new(value[1], value[2], value[3]), silent)
        end
    elseif value ~= nil then
        flag:Set(value, silent)
    end
end

function Window:SaveConfig(configName)
    if not fileApiAvailable() then
        return false, "file API unavailable"
    end
    local path, cleanName = getConfigPath(self, configName or self.ConfigName)
    if not path then
        return false, cleanName
    end
    local data = {}
    for flagName, flag in pairs(self.Flags) do
        if flag._type and type(flag.Get) == "function" then
            data[flagName] = serializeFlag(flag)
        end
    end
    local success, errorMessage = pcall(function()
        ensureFolder(self.ConfigFolder)
        writefile(path, HttpService:JSONEncode(data))
    end)
    if success then
        self.ConfigName = cleanName
    end
    return success, errorMessage
end

function Window:LoadConfig(configName, silent)
    if not fileApiAvailable() then
        return false, "file API unavailable"
    end
    local path, cleanName = getConfigPath(self, configName or self.ConfigName)
    if not path then
        return false, cleanName
    end
    configName = cleanName
    if not isfile(path) then
        return false, "no config named " .. configName
    end
    local success, data = pcall(function()
        return HttpService:JSONDecode(readfile(path))
    end)
    if not success or type(data) ~= "table" then
        return false, "config is not valid JSON"
    end
    local autoSaveWasEnabled = self._autoSaveEnabled
    self._autoSaveEnabled = false
    for flagName, saved in pairs(data) do
        local flag = self.Flags[flagName]
        if flag and type(flag.Set) == "function" and type(saved) == "table" and saved.Type == flag._type then
            local applied, errorMessage = pcall(applyFlag, flag, saved, silent == true)
            if not applied then
                warn("[CloudyHub] could not load flag " .. tostring(flagName) .. ": " .. tostring(errorMessage))
            end
        end
    end
    self._autoSaveEnabled = autoSaveWasEnabled
    self._autoSaveReady = true
    self.ConfigName = configName
    return true
end

function Window:DeleteConfig(configName)
    if not fileApiAvailable() or type(delfile) ~= "function" then
        return false, "file API unavailable"
    end
    local path, cleanName = getConfigPath(self, configName)
    if not path then
        return false, cleanName
    end
    if not isfile(path) then
        return false, "no config named " .. cleanName
    end
    local success, errorMessage = pcall(delfile, path)
    return success, errorMessage
end

function Window:ListConfigs()
    local names = {}
    if type(listfiles) ~= "function" or type(isfolder) ~= "function" or not isfolder(self.ConfigFolder) then
        return names
    end
    for _, path in ipairs(listfiles(self.ConfigFolder)) do
        local name = path:match("([^/\\]+)%.json$")
        if name then
            table.insert(names, name)
        end
    end
    table.sort(names)
    return names
end

function Window:_saveInterface()
    if not self._rememberSettings or not self._interfaceReady or self._interfacePending or not fileApiAvailable() then
        return
    end
    self._interfacePending = true
    task.delay(0.6, function()
        self._interfacePending = false
        if self._destroyed then
            return
        end
        local data = {}
        for flagName, flag in pairs(self.Flags) do
            if string.sub(flagName, 1, 6) == "Cloudy" then
                data[flagName] = serializeFlag(flag)
            end
        end
        pcall(function()
            ensureFolder(self.ConfigFolder)
            writefile(self.ConfigFolder .. "/interface.dat", HttpService:JSONEncode(data))
        end)
    end)
end

function Window:_loadInterface()
    if self._rememberSettings and fileApiAvailable() then
        pcall(function()
            local path = self.ConfigFolder .. "/interface.dat"
            if not isfile(path) then
                return
            end
            local data = HttpService:JSONDecode(readfile(path))
            local function restore(flagName)
                local flag, saved = self.Flags[flagName], data[flagName]
                if flag and type(saved) == "table" and saved.Type == flag._type then
                    pcall(applyFlag, flag, saved, false)
                end
            end
            restore("CloudyTheme")
            for flagName in pairs(data) do
                if flagName ~= "CloudyTheme" then
                    restore(flagName)
                end
            end
        end)
    end
    self._interfaceReady = true
end

function Window:SetLiteMode(enabled)
    for _, toggle in ipairs(self._liteToggles or {}) do
        toggle:Set(not enabled)
    end
end

function Window:SetAutoSave(enabled)
    self._autoSaveEnabled = enabled == true
end

function Window:_autoSave()
    if not self._autoSaveEnabled or self._destroyed or not self._autoSaveReady then
        return
    end
    if self._autoSavePending then
        return
    end
    self._autoSavePending = true
    task.delay(0.5, function()
        self._autoSavePending = false
        if not self._destroyed then
            self:SaveConfig(self.ConfigName)
        end
    end)
end

function Window:_createTooltip()
    local tip = create("CanvasGroup", {
        Name = "Tooltip",
        AnchorPoint = Vector2.new(0.5, 0),
        Size = UDim2.fromOffset(0, 26),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = Theme.Text,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        Visible = false,
        ZIndex = 60,
        Parent = self.Gui
    })
    addCorner(tip, UDim.new(0, 9))
    addPadding(tip, 10, 10)
    self._tooltipLabel = createLabel({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        TextSize = 12,
        TextColor3 = Theme.Background,
        TextTruncate = Enum.TextTruncate.None,
        ZIndex = 61,
        Parent = tip
    })
    self._tooltip = tip
    self._tooltipToken = 0
end

function Window:_showTooltip(object, message)
    local tip = self._tooltip
    local gui = self.Gui
    self._tooltipLabel.Text = message
    local objectPosition = object.AbsolutePosition - gui.AbsolutePosition
    local centerX = objectPosition.X + object.AbsoluteSize.X / 2
    local belowY = objectPosition.Y + object.AbsoluteSize.Y + 8
    local y = belowY
    if belowY + 26 > gui.AbsoluteSize.Y - 6 then
        y = objectPosition.Y - 34
    end
    tip.Position = UDim2.fromOffset(centerX, y)
    tip.Visible = true
    tween(tip, {GroupTransparency = 0}, 0.15)
    task.defer(function()
        local halfWidth = tip.AbsoluteSize.X / 2
        local clampedX = math.clamp(centerX, halfWidth + 6, math.max(gui.AbsoluteSize.X - halfWidth - 6, halfWidth + 6))
        tip.Position = UDim2.fromOffset(clampedX, y)
    end)
end

function Window:_hideTooltip()
    self._tooltipToken += 1
    local token = self._tooltipToken
    tween(self._tooltip, {GroupTransparency = 1}, 0.12)
    task.delay(0.14, function()
        if token == self._tooltipToken then
            self._tooltip.Visible = false
        end
    end)
end

function Window:_bindTooltip(object, text)
    if isTouch then
        return
    end
    object.MouseEnter:Connect(function()
        self._tooltipToken += 1
        local token = self._tooltipToken
        task.delay(0.45, function()
            if token ~= self._tooltipToken or self._destroyed then
                return
            end
            local message = type(text) == "function" and text() or text
            self:_showTooltip(object, tostring(message))
        end)
    end)
    object.MouseLeave:Connect(function()
        self:_hideTooltip()
    end)
end

function Window:_setUnread(count)
    self._unread = count
    local badge = self._badge
    if count <= 0 then
        badge.Visible = false
        return
    end
    badge.Visible = true
    self._badgeLabel.Text = count > 9 and "9+" or tostring(count)
end

function Window:_wiggleLogo()
    if not effectsEnabled then
        return
    end
    local logo = self._taskbarLogo
    for index, angle in ipairs({14, -10, 6, -3, 0}) do
        task.delay((index - 1) * 0.09, function()
            if logo.Parent then
                tween(logo, {Rotation = angle}, 0.09, Enum.EasingStyle.Sine)
            end
        end)
    end
end

function Window:_onNotify(notificationType)
    if notificationType == "Success" then
        playSound("Success")
    elseif notificationType == "Error" or notificationType == "Warning" then
        playSound("Error")
    else
        playSound("Notify")
    end
    if self.State == "Taskbar" then
        self:_setUnread(self._unread + 1)
        self:_wiggleLogo()
    end
end

function Window:_sweepShine()
    if not effectsEnabled or not self._effectLayer.Parent then
        return
    end
    local band = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(-0.2, 0, 0.5, 0),
        Size = UDim2.new(0, 130, 1.8, 0),
        Rotation = 16,
        BackgroundColor3 = Theme.Edge,
        BorderSizePixel = 0,
        ZIndex = 50,
        Parent = self._effectLayer
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0.78),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = band
    })
    tween(band, {Position = UDim2.new(1.2, 0, 0.5, 0)}, 0.95, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
    task.delay(1, function()
        band:Destroy()
    end)
end

function Window:Pulse()
    if not self._introDone or not self.Open then
        return
    end
    local fitScale = self._fitScale or 1
    tween(self.Scale, {Scale = fitScale * 1.05}, 0.14, Enum.EasingStyle.Quad)
    task.delay(0.14, function()
        if not self._destroyed and self.Open then
            tween(self.Scale, {Scale = fitScale}, 0.45, Enum.EasingStyle.Quint)
        end
    end)
    self:_sweepShine()
end

function Window:Restore()
    if self._destroyed then
        return
    end
    local wasOpen = self.Open
    self:Toggle(true)
    task.delay(wasOpen and 0 or 0.6, function()
        if not self._destroyed then
            self:Pulse()
        end
    end)
    self:Notify({
        Title = self._titleLabel.Text,
        Content = "Already running, so the existing window was brought back.",
        Type = "Info",
        Duration = 3
    })
end

function Window:_syncLoops()
    local bodyActive = self.Open and effectsEnabled
    local taskbarActive = self.State == "Taskbar" and effectsEnabled
    for index = rawlen(loopEntries), 1, -1 do
        if not loopEntries[index].Instance.Parent then
            loopEntries[index].Tween:Cancel()
            table.remove(loopEntries, index)
        end
    end
    for _, entry in ipairs(loopEntries) do
        local instance = entry.Instance
        local active
        if instance:IsDescendantOf(self.Body) then
            active = bodyActive
        elseif instance:IsDescendantOf(self.Taskbar) then
            active = taskbarActive
        elseif self._backdrop and instance:IsDescendantOf(self._backdrop) then
            active = bodyActive and self.ScreenEffects and screenEffectsEnabled
        elseif self._reopenHolder and instance:IsDescendantOf(self._reopenHolder) then
            active = self.State == "Hidden" and effectsEnabled
        elseif instance:IsDescendantOf(self.Gui) then
            active = effectsEnabled
        end
        if active ~= nil and entry.Active ~= active then
            entry.Active = active
            pcall(function()
                if active then
                    entry.Tween:Play()
                else
                    entry.Tween:Pause()
                end
            end)
        end
    end
end

function Window:_pruneLoops()
    for index = rawlen(loopEntries), 1, -1 do
        local entry = loopEntries[index]
        if entry.Instance:IsDescendantOf(self.Gui) then
            pcall(function()
                entry.Tween:Cancel()
            end)
            table.remove(loopEntries, index)
        end
    end
end

local CLICK_POOL_LIMIT = 16

function Window:_acquirePuff()
    local pool = self._clickPool
    for _, puff in ipairs(pool) do
        if not puff.Busy then
            return puff
        end
    end
    if rawlen(pool) >= CLICK_POOL_LIMIT then
        return nil
    end
    local frame = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(10, 10),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 1,
        Parent = self._effectLayer
    })
    addCorner(frame, UDim.new(1, 0))
    local puff = {
        Frame = frame,
        Stroke = addStroke(frame, Theme.Accent, 1, 1.5),
        Busy = false
    }
    table.insert(pool, puff)
    return puff
end

function Window:_clickBurst(position)
    local now = os.clock()
    if now - (self._lastBurst or 0) < 0.05 then
        return false
    end
    self._lastBurst = now
    for index, size in ipairs({64, 34}) do
        local puff = self:_acquirePuff()
        if not puff then
            return false
        end
        puff.Busy = true
        local frame, stroke = puff.Frame, puff.Stroke
        frame.BackgroundTransparency = 1
        frame.Position = UDim2.fromOffset(position.X, position.Y)
        frame.Size = UDim2.fromOffset(4, 4)
        stroke.Color = index == 1 and Theme.Accent or Theme.StrokeHover
        stroke.Thickness = 1.5
        stroke.Transparency = 0.2
        frame.Visible = true
        tween(frame, {Size = UDim2.fromOffset(size, size)}, 0.5, Enum.EasingStyle.Quint)
        tween(stroke, {Transparency = 1, Thickness = 0.5}, 0.5, Enum.EasingStyle.Quint)
        task.delay(0.52, function()
            puff.Busy = false
            frame.Visible = false
        end)
    end
    return true
end

function Window:_enableClickEffects()
    self._clickPool = {}
    self:_listen("Began", function(input)
        if not self.ClickEffect or not effectsEnabled or not self.Open or not self._introDone then
            return
        end
        if not isPointerPress(input) then
            return
        end
        local pointer = getPointerPosition()
        if not isPointInside(pointer, self.Body) then
            return
        end
        local origin = self._effectLayer.AbsolutePosition
        local pressedAt = os.clock()
        if self:_clickBurst((pointer - origin) / math.max(self.Scale.Scale, 0.01)) then
            task.defer(function()
                if lastControlPress < pressedAt - 0.002 then
                    playSound("Pop")
                end
            end)
        end
    end)
end

function Window:_createBackdrop(options)
    self.ScreenEffects = options.ScreenEffects ~= false
    self.BlurSize = options.BlurSize or (isTouch and 12 or 20)
    local wash = create("Frame", {
        Name = "Backdrop",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 0,
        Parent = self.Gui
    })
    create("UIGradient", {
        Color = ColorSequence.new(Theme.SkyMiddle, Theme.Shadow),
        Rotation = 40,
        Parent = wash
    })
    local blur
    pcall(function()
        blur = Instance.new("BlurEffect")
        blur.Name = "CloudyHubBlur"
        blur.Size = 0
        blur.Enabled = false
        blur.Parent = game:GetService("Lighting")
    end)
    self._backdrop = wash
    self._blur = blur
end

function Window:_updateBackdrop()
    local backdrop = self._backdrop
    if not backdrop then
        return
    end
    local on = self.Open and self.ScreenEffects and screenEffectsEnabled and not self._destroyed
    self._backdropGeneration = (self._backdropGeneration or 0) + 1
    local generation = self._backdropGeneration
    if on then
        backdrop.Visible = true
        if self._blur then
            self._blur.Enabled = true
            tween(self._blur, {Size = self.BlurSize}, 0.7, Enum.EasingStyle.Quint)
        end
        tween(backdrop, {BackgroundTransparency = 0.8}, 0.7)
    else
        if self._blur then
            tween(self._blur, {Size = 0}, 0.35)
        end
        tween(backdrop, {BackgroundTransparency = 1}, 0.35)
        task.delay(0.45, function()
            if self._backdropGeneration == generation then
                backdrop.Visible = false
                if self._blur then
                    self._blur.Enabled = false
                end
            end
        end)
    end
    self:_syncLoops()
end

function Window:SetScreenEffects(enabled)
    self.ScreenEffects = enabled ~= false
    self:_updateBackdrop()
end

local ARROW_POINTS = {{0, 0}, {0, 17}, {4, 13}, {7, 20}, {10, 19}, {7, 12}, {12, 12}}
local ARROW_HEIGHT = 21

local function polygonSpans(points, height)
    local rows = {}
    local count = rawlen(points)
    for y = 0, height - 1 do
        local scanY = y + 0.5
        local crossings = {}
        for index = 1, count do
            local first = points[index]
            local second = points[index % count + 1]
            if (first[2] <= scanY and second[2] > scanY) or (second[2] <= scanY and first[2] > scanY) then
                table.insert(crossings, first[1] + (scanY - first[2]) * (second[1] - first[1]) / (second[2] - first[2]))
            end
        end
        table.sort(crossings)
        local spans = {}
        for index = 1, rawlen(crossings) - 1, 2 do
            table.insert(spans, {crossings[index], crossings[index + 1]})
        end
        rows[y] = spans
    end
    return rows
end

local function dilateSpans(rows, height)
    local outline = {}
    for y = -1, height do
        local list = {}
        for neighbor = y - 1, y + 1 do
            for _, span in ipairs(rows[neighbor] or {}) do
                table.insert(list, {span[1] - 1, span[2] + 1})
            end
        end
        table.sort(list, function(left, right)
            return left[1] < right[1]
        end)
        local merged = {}
        for _, span in ipairs(list) do
            local last = merged[rawlen(merged)]
            if last and span[1] <= last[2] then
                last[2] = math.max(last[2], span[2])
            else
                table.insert(merged, {span[1], span[2]})
            end
        end
        outline[y] = merged
    end
    return outline
end

local function buildArrow(root, topColor, bottomColor, edgeColor)
    local rows = polygonSpans(ARROW_POINTS, ARROW_HEIGHT)
    local outline = dilateSpans(rows, ARROW_HEIGHT)
    local function paint(spanRows, firstRow, lastRow, colorFor, zIndex, offset, transparency, rowHeight)
        for y = firstRow, lastRow do
            for _, span in ipairs(spanRows[y] or {}) do
                local row = create("Frame", {
                    Position = UDim2.fromOffset(offset + span[1], offset + y),
                    Size = UDim2.fromOffset(span[2] - span[1], rowHeight),
                    BackgroundColor3 = colorFor(y),
                    BackgroundTransparency = transparency,
                    BorderSizePixel = 0,
                    ZIndex = zIndex,
                    Parent = root
                })
                row:SetAttribute("NoTheme", true)
            end
        end
    end
    paint(outline, -1, ARROW_HEIGHT, function()
        return rgb(8, 10, 16)
    end, 103, 1.5, 0.75, 1)
    paint(outline, -1, ARROW_HEIGHT, function()
        return edgeColor
    end, 105, 0, 0, 1.4)
    paint(rows, 0, ARROW_HEIGHT - 1, function(y)
        return topColor:Lerp(bottomColor, y / (ARROW_HEIGHT - 1))
    end, 106, 0, 0, 1.4)
end

function Window:_buildCursor()
    local root = create("Frame", {
        Name = "CloudCursor",
        Size = UDim2.fromOffset(16, 24),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 100,
        Parent = self.Gui
    })
    buildArrow(root, rgb(248, 249, 252), rgb(150, 157, 172), rgb(32, 35, 43))
    return {Root = root}
end

function Window:SetCursorStyle()
end

function Window:NextCursorStyle()
end

function Window:_cursorShouldShow(point)
    if isTouch or self._destroyed or GuiService.MenuIsOpen then
        return false
    end
    if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
        return false
    end
    if not self._cursorShown and UserInputService.MouseIconEnabled == false then
        return false
    end
    if self.CursorEverywhere then
        return true
    end
    if self.Open and self.Root.Visible and isPointInside(point, self.Body) then
        return true
    end
    if self.State == "Taskbar" and self.Taskbar.Visible and isPointInside(point, self.Taskbar) then
        return true
    end
    if self._settingsOpen and isPointInside(point, self._settingsPanel) then
        return true
    end
    return false
end

function Window:_setCursorShown(show)
    self._cursorShown = show
    self._cursor.Root.Visible = show
    if show then
        if self._savedMouseIcon == nil then
            self._savedMouseIcon = UserInputService.MouseIconEnabled
        end
        UserInputService.MouseIconEnabled = false
    elseif self._savedMouseIcon ~= nil then
        UserInputService.MouseIconEnabled = self._savedMouseIcon
        self._savedMouseIcon = nil
    end
end

function Window:_cursorStep()
    local pointer = getPointerPosition()
    local show = self:_cursorShouldShow(pointer)
    if show ~= self._cursorShown then
        self:_setCursorShown(show)
    end
    if not show then
        return
    end
    if UserInputService.MouseIconEnabled then
        UserInputService.MouseIconEnabled = false
    end
    local position = pointer - self.Gui.AbsolutePosition
    self._cursor.Root.Position = UDim2.fromOffset(position.X, position.Y)
end

function Window:SetCloudCursor(enabled)
    enabled = enabled == true
    self.CloudCursorEnabled = enabled
    self:_saveInterface()
    if self._cursorIconSet then
        self._cursorIconSet(enabled)
    end
    local toggle = self._cursorToggle
    if toggle and toggle:Get() ~= enabled then
        toggle:Set(enabled, true)
    end
    safeCall(self._onCloudCursor, enabled)
    if enabled then
        if not self._cursor then
            self._cursor = self:_buildCursor()
        end
        if not self._cursorGuard then
            self._cursorGuard = UserInputService:GetPropertyChangedSignal("MouseIconEnabled"):Connect(function()
                if self._cursorShown and UserInputService.MouseIconEnabled then
                    UserInputService.MouseIconEnabled = false
                end
            end)
            table.insert(self._connections, self._cursorGuard)
        end
        if not self._cursorStepFn then
            self._cursorStepFn = function()
                self:_cursorStep()
            end
            table.insert(self._frameSteps, self._cursorStepFn)
        end
    else
        if self._cursorStepFn then
            local index = table.find(self._frameSteps, self._cursorStepFn)
            if index then
                table.remove(self._frameSteps, index)
            end
            self._cursorStepFn = nil
        end
        if self._cursorShown then
            self:_setCursorShown(false)
        end
    end
end

local function createEmptyState(parent, icon, text, _)
    local holder = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 6),
        Size = UDim2.fromOffset(220, 110),
        BackgroundTransparency = 1,
        Parent = parent
    })
    local disc = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 4),
        Size = UDim2.fromOffset(56, 56),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.35,
        BorderSizePixel = 0,
        Parent = holder
    })
    addCorner(disc, UDim.new(1, 0))
    addStroke(disc, Theme.Stroke, 0.2)
    createIcon(disc, icon, Theme.Muted, UDim2.new(0.5, -8, 0.5, 0))
    loopTween(disc, {
        Position = UDim2.new(0.5, 0, 0, -2)
    }, 2.4)
    local label = createLabel({
        Position = UDim2.fromOffset(0, 78),
        Size = UDim2.new(1, 0, 0, 16),
        Text = text,
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        TextXAlignment = Enum.TextXAlignment.Center,
        Parent = holder
    })
    return holder, label
end

local BENTO_SPANS = {
    FPS = {2, 2},
    Ping = {2, 2},
    Game = {4, 1}
}
local BENTO_ROW = 62
local BENTO_GAP = 8

local function createBentoCard(parent, title, icon)
    local card = create("Frame", {
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = Theme.GlassCard,
        BorderSizePixel = 0,
        Parent = parent
    })
    addCorner(card)
    addGradient(card, Theme.Card, Theme.CardShade, 90)
    addStroke(card)
    card:SetAttribute("NoDrag", true)
    local textX = 12
    if icon then
        local chip = create("Frame", {
            Position = UDim2.fromOffset(10, 17),
            Size = UDim2.fromOffset(28, 28),
            BackgroundColor3 = Theme.Surface,
            BorderSizePixel = 0,
            Parent = card
        })
        addCorner(chip, UDim.new(0, 10))
        createIcon(chip, icon, Theme.Accent, UDim2.new(0.5, -8, 0.5, 0))
        textX = 46
    end
    createLabel({
        Position = UDim2.fromOffset(textX, icon and 11 or 9),
        Size = UDim2.new(1, -(textX + 8), 0, 16),
        Text = title,
        TextSize = 12,
        TextColor3 = Theme.Muted,
        Parent = card
    })
    return card, textX
end

local function createSparkline(card, floorValue)
    local area = create("Frame", {
        Position = UDim2.fromOffset(12, 56),
        Size = UDim2.new(1, -24, 1, -66),
        BackgroundTransparency = 1,
        Parent = card
    })
    local peakLabel = createLabel({
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -10, 0, 32),
        Size = UDim2.fromOffset(70, 14),
        Text = "",
        TextSize = 10,
        TextColor3 = Theme.Muted,
        TextXAlignment = Enum.TextXAlignment.Right,
        Parent = card
    })
    local dot = create("Frame", {
        Position = UDim2.new(1, -86, 0, 36),
        Size = UDim2.fromOffset(6, 6),
        BackgroundColor3 = Theme.Success,
        BorderSizePixel = 0,
        Parent = card
    })
    addCorner(dot, UDim.new(1, 0))
    loopTween(dot, {BackgroundTransparency = 0.8}, 0.8)
    local count = 28
    local history, bars = {}, {}
    for index = 1, count do
        local bar = create("Frame", {
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.fromScale((index - 1) / count, 1),
            Size = UDim2.new(1 / count, -2, 0, 2),
            BackgroundColor3 = Theme.Accent,
            BackgroundTransparency = 0.78 - index / count * 0.7,
            BorderSizePixel = 0,
            Parent = area
        })
        addCorner(bar, UDim.new(0, 2))
        bars[index] = bar
    end
    return function(value)
        table.insert(history, value)
        if rawlen(history) > count then
            table.remove(history, 1)
        end
        local peak = floorValue
        for _, sample in ipairs(history) do
            peak = math.max(peak, sample)
        end
        peakLabel.Text = "peak " .. math.floor(peak)
        local offset = count - rawlen(history)
        for index = offset + 1, count do
            local ratio = math.clamp(history[index - offset] / peak, 0.04, 1)
            tween(bars[index], {Size = UDim2.new(1 / count, -2, ratio, 0)}, 0.35, Enum.EasingStyle.Quint)
        end
    end
end

local function packBento(cards)
    local used = {}
    local rows = 0
    for _, item in ipairs(cards) do
        local width, height = item.Width, item.Height
        local placed = false
        local row = 0
        while not placed do
            for column = 0, 4 - width do
                local free = true
                for y = row, row + height - 1 do
                    for x = column, column + width - 1 do
                        if used[y * 4 + x] then
                            free = false
                        end
                    end
                end
                if free then
                    for y = row, row + height - 1 do
                        for x = column, column + width - 1 do
                            used[y * 4 + x] = true
                        end
                    end
                    local right = column + width < 4
                    item.Card.Position = UDim2.new(column / 4, column > 0 and BENTO_GAP / 2 or 0, 0, row * (BENTO_ROW + BENTO_GAP))
                    item.Card.Size = UDim2.new(width / 4, -((column > 0 and BENTO_GAP / 2 or 0) + (right and BENTO_GAP / 2 or 0)), 0, height * BENTO_ROW + (height - 1) * BENTO_GAP)
                    rows = math.max(rows, row + height)
                    placed = true
                    break
                end
            end
            row += 1
        end
    end
    return math.max(rows * (BENTO_ROW + BENTO_GAP) - BENTO_GAP, 0)
end

local originalTransparencies = setmetatable({}, {
    __mode = "k"
})

local function fadeInTree(root)
    local entries = {}
    local function record(object, property)
        local original = originalTransparencies[object]
        if original == nil then
            original = object[property]
            originalTransparencies[object] = original
        end
        table.insert(entries, {object, property, original})
    end
    local function visit(parent)
        for _, child in ipairs(parent:GetChildren()) do
            if child:IsA("TextLabel") or child:IsA("TextButton") or child:IsA("TextBox") then
                record(child, "TextTransparency")
            elseif child:IsA("ImageLabel") or child:IsA("ImageButton") then
                record(child, "ImageTransparency")
            elseif child:IsA("UIStroke") then
                record(child, "Transparency")
            elseif child:IsA("Frame") then
                record(child, "BackgroundTransparency")
            end
            visit(child)
        end
    end
    if root:IsA("Frame") then
        record(root, "BackgroundTransparency")
    end
    visit(root)
    for _, entry in ipairs(entries) do
        entry[1][entry[2]] = 1
        tween(entry[1], {[entry[2]] = entry[3]}, 0.28)
    end
end

local function slideIn(layer, baseY)
    baseY = baseY or 0
    layer.GroupTransparency = 1
    layer.Position = UDim2.fromOffset(0, baseY + 14)
    layer.Visible = true
    tween(layer, {GroupTransparency = 0}, 0.24, Enum.EasingStyle.Quint)
    spring(layer, "Position", UDim2.fromOffset(0, baseY), 22, 0.74)
end

function Window:_buildHome(options)
    local homeTab = self:Tab({
        Name = options.Name or "Home",
        Desc = options.Desc,
        Icon = options.Icon or "house"
    })
    local list = homeTab.List
    local customPages = options.Pages or options.Tabs
    local pageEntries = {}
    local pillBar
    if type(customPages) == "table" and rawlen(customPages) > 0 then
        pillBar = create("Frame", {
            Size = UDim2.new(1, 0, 0, 32),
            BackgroundTransparency = 1,
            LayoutOrder = 1,
            Parent = list
        })
        create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 6),
            Parent = pillBar
        })
    end
    local greeting = options.Greeting
    if greeting == nil then
        local hour = tonumber(os.date("%H")) or 12
        local period = hour < 12 and "morning" or (hour < 18 and "afternoon" or "evening")
        greeting = "Good " .. period .. "."
    end
    local greetingCard = create("Frame", {
        Size = UDim2.new(1, 0, 0, 62),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = Theme.GlassCard,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        LayoutOrder = 2,
        Parent = list
    })
    greetingCard:SetAttribute("NoDrag", true)
    addCorner(greetingCard)
    addGradient(greetingCard, Theme.Card, Theme.SkyMiddle, 0)
    addStroke(greetingCard)
    local greetingPet = self:_addSprite(greetingCard, "Mascot", 4, {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 2), ZIndex = 2})
    loopTween(greetingPet, {Position = UDim2.new(1, -16, 0.5, -2)}, 1.5)
    self:_addSprite(greetingCard, "Charm", 2, {Position = UDim2.new(1, -86, 0, 8), ZIndex = 2})
    self:_addSprite(greetingCard, "Charm", 1, {Position = UDim2.new(1, -96, 1, -16), ZIndex = 2})
    local avatar = create("ImageLabel", {
        Position = UDim2.fromOffset(12, 13),
        Size = UDim2.fromOffset(36, 36),
        BackgroundColor3 = Theme.Surface,
        BorderSizePixel = 0,
        Parent = greetingCard
    })
    addCorner(avatar, UDim.new(1, 0))
    addStroke(avatar)
    task.spawn(function()
        local success, thumbnail = pcall(function()
            return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
        end)
        if success and thumbnail then
            avatar.Image = thumbnail
        end
    end)
    createLabel({
        Position = UDim2.fromOffset(58, 13),
        Size = UDim2.new(1, -170, 0, 18),
        Text = (options.Welcome or "Hello, ") .. LocalPlayer.DisplayName,
        TextSize = 15,
        Parent = greetingCard
    })
    createLabel({
        Position = UDim2.fromOffset(58, 32),
        Size = UDim2.new(1, -170, 0, 16),
        Text = greeting,
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        Parent = greetingCard
    })
    local detailsFrame = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = 3,
        Parent = list
    })
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 8),
        Parent = detailsFrame
    })
    if options.Sections ~= false then
        local sectionHeader = create("Frame", {
            Size = UDim2.new(1, 0, 0, 28),
            BackgroundTransparency = 1,
            LayoutOrder = 1,
            Parent = detailsFrame
        })
        createSectionChip(sectionHeader, options.SectionName or "System info", self)
    end
    local statsGrid = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        BackgroundTransparency = 1,
        LayoutOrder = 2,
        Parent = detailsFrame
    })
    local statNames = options.Stats or {"FPS", "Ping", "Game", "Executor", "Time", "Region", "Server"}
    local enabledStats = {}
    for _, statName in ipairs(statNames) do
        enabledStats[statName] = true
    end
    local cards, values, graphs = {}, {}, {}
    local function addStat(statName, icon, title, numeric)
        if not enabledStats[statName] then
            return
        end
        local span = BENTO_SPANS[statName] or {2, 1}
        local isGraph = statName == "FPS" or statName == "Ping"
        local card, textX = createBentoCard(statsGrid, title, not isGraph and icon or nil)
        table.insert(cards, {Card = card, Width = span[1], Height = span[2]})
        local position = isGraph and UDim2.fromOffset(12, 27) or UDim2.fromOffset(textX, 31)
        local size = UDim2.new(1, -(textX + 10), 0, isGraph and 24 or 20)
        if numeric then
            values[statName] = createRollingText(card, {
                Position = position,
                Size = size,
                TextSize = isGraph and 20 or 15
            })
        else
            local label = createLabel({
                Position = position,
                Size = size,
                Text = "Loading",
                TextSize = 15,
                Parent = card
            })
            values[statName] = {
                Set = function(_, text)
                    label.Text = tostring(text)
                end
            }
        end
        if isGraph then
            graphs[statName] = createSparkline(card, statName == "FPS" and 60 or 60)
        end
    end
    addStat("FPS", "activity", "FPS", true)
    addStat("Ping", "wifi", "Ping", true)
    addStat("Game", "gamepad-2", "Game", false)
    addStat("Executor", "terminal", "Executor", false)
    addStat("Time", "clock", "Time of day", true)
    addStat("Region", "globe", "Our Region", false)
    addStat("Server", "server", "Server Region", false)
    addStat("Players", "users", "Players", true)
    addStat("Uptime", "timer", "Session", true)
    statsGrid.Size = UDim2.new(1, 0, 0, packBento(cards))
    if values.Executor then
        values.Executor:Set(getExecutorName())
    end
    if values.Game then
        task.spawn(function()
            values.Game:Set(getGameName())
        end)
    end
    if values.Region then
        fetchServerRegion(function(region)
            values.Region:Set(region)
        end)
    end
    if values.Server then
        local function showServerRegion()
            local region = options.ServerRegion or workspace:GetAttribute("ServerRegion")
            values.Server:Set(type(region) == "string" and region ~= "" and region or "Unavailable")
        end
        showServerRegion()
        table.insert(self._connections, workspace:GetAttributeChangedSignal("ServerRegion"):Connect(showServerRegion))
    end
    local frameCount = 0
    local startClock = os.clock()
    local lastSample = os.clock()
    self:_listen("Render", function()
        frameCount += 1
    end)
    task.spawn(function()
        while not self._destroyed and homeTab.List.Parent and homeTab._page.Parent do
            if not self.Open or self.CurrentTab ~= homeTab then
                frameCount = 0
                lastSample = os.clock()
                task.wait(1)
                continue
            end
            local elapsed = os.clock() - lastSample
            if values.FPS and elapsed > 0.5 then
                local fps = math.floor(frameCount / elapsed + 0.5)
                values.FPS:Set(fps)
                graphs.FPS(fps)
            end
            frameCount = 0
            lastSample = os.clock()
            if values.Ping then
                local success, ping = pcall(function()
                    return math.floor(LocalPlayer:GetNetworkPing() * 1000)
                end)
                ping = success and ping or 0
                values.Ping:Set(ping .. " ms")
                graphs.Ping(ping)
            end
            if values.Time then
                values.Time:Set(os.date(options.TimeFormat or "%H:%M"))
            end
            if values.Players then
                values.Players:Set(rawlen(Players:GetPlayers()) .. " / " .. Players.MaxPlayers)
            end
            if values.Uptime then
                local seconds = math.floor(os.clock() - startClock)
                values.Uptime:Set(string.format("%d:%02d", math.floor(seconds / 60), seconds % 60))
            end
            task.wait(1)
        end
    end)
    table.insert(pageEntries, {
        Title = options.SectionName or "Details",
        Icon = options.TabIcon or "layout-grid",
        Frame = detailsFrame
    })
    if pillBar then
        for _, pageInfo in ipairs(customPages) do
            local pageFrame = create("Frame", {
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                Visible = false,
                LayoutOrder = 3,
                Parent = list
            })
            create("UIListLayout", {
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 8),
                Parent = pageFrame
            })
            if type(pageInfo.Content) == "string" then
                local contentCard = create("Frame", {
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundColor3 = Theme.Card,
                    BackgroundTransparency = Theme.GlassCard,
                    BorderSizePixel = 0,
                    LayoutOrder = 1,
                    Parent = pageFrame
                })
                contentCard:SetAttribute("NoDrag", true)
                addCorner(contentCard)
                addStroke(contentCard)
                addPadding(contentCard, 14, 14, 12, 14)
                createLabel({
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    Text = pageInfo.Content,
                    TextSize = 13,
                    FontFace = Fonts.Regular,
                    TextColor3 = Theme.Muted,
                    TextWrapped = true,
                    TextTruncate = Enum.TextTruncate.None,
                    TextYAlignment = Enum.TextYAlignment.Top,
                    Parent = contentCard
                })
            end
            if type(pageInfo.Entries) == "table" then
                for entryIndex, entry in ipairs(pageInfo.Entries) do
                    local entryCard = create("Frame", {
                        Size = UDim2.new(1, 0, 0, 0),
                        AutomaticSize = Enum.AutomaticSize.Y,
                        BackgroundColor3 = Theme.Card,
                        BackgroundTransparency = Theme.GlassCard,
                        BorderSizePixel = 0,
                        LayoutOrder = entryIndex,
                        Parent = pageFrame
                    })
                    entryCard:SetAttribute("NoDrag", true)
                    addCorner(entryCard)
                    addStroke(entryCard)
                    addPadding(entryCard, 14, 14, 12, 14)
                    create("UIListLayout", {
                        SortOrder = Enum.SortOrder.LayoutOrder,
                        Padding = UDim.new(0, 4),
                        Parent = entryCard
                    })
                    local entryHeader = create("Frame", {
                        Size = UDim2.new(1, 0, 0, 18),
                        BackgroundTransparency = 1,
                        LayoutOrder = 1,
                        Parent = entryCard
                    })
                    createLabel({
                        Size = UDim2.new(1, -70, 1, 0),
                        Text = entry.Title or entry.Version or "Update",
                        TextSize = 14,
                        Parent = entryHeader
                    })
                    if entry.Date or entry.Tag then
                        local tagChip = create("Frame", {
                            AnchorPoint = Vector2.new(1, 0.5),
                            Position = UDim2.new(1, 0, 0.5, 0),
                            Size = UDim2.fromOffset(0, 20),
                            AutomaticSize = Enum.AutomaticSize.X,
                            BackgroundColor3 = Theme.Surface,
                            BorderSizePixel = 0,
                            Parent = entryHeader
                        })
                        addCorner(tagChip, UDim.new(0, 6))
                        addStroke(tagChip)
                        addPadding(tagChip, 8, 8)
                        createLabel({
                            Size = UDim2.new(0, 0, 1, 0),
                            AutomaticSize = Enum.AutomaticSize.X,
                            Text = entry.Tag or entry.Date,
                            TextSize = 11,
                            TextColor3 = Theme.AccentText,
                            TextTruncate = Enum.TextTruncate.None,
                            Parent = tagChip
                        })
                    end
                    local body = entry.Content or entry.Body
                    if type(entry.Changes) == "table" then
                        body = "• " .. table.concat(entry.Changes, "\n• ")
                    end
                    if body then
                        createLabel({
                            Size = UDim2.new(1, 0, 0, 0),
                            AutomaticSize = Enum.AutomaticSize.Y,
                            Text = body,
                            TextSize = 13,
                            FontFace = Fonts.Regular,
                            TextColor3 = Theme.Muted,
                            TextWrapped = true,
                            TextTruncate = Enum.TextTruncate.None,
                            TextYAlignment = Enum.TextYAlignment.Top,
                            LayoutOrder = 2,
                            Parent = entryCard
                        })
                    end
                end
            end
            if type(pageInfo.Build) == "function" then
                safeCall(pageInfo.Build, pageFrame)
                for _, child in ipairs(pageFrame:GetChildren()) do
                    if child:IsA("GuiObject") then
                        child:SetAttribute("NoDrag", true)
                    end
                end
            end
            table.insert(pageEntries, {
                Title = pageInfo.Name or pageInfo.Title or "Page",
                Icon = pageInfo.Icon,
                Frame = pageFrame
            })
        end
        local pillEntries = {}
        local function selectHomePage(index, instant)
            local changed = self._homeIndex ~= index
            self._homeIndex = index
            greetingCard.Visible = index == 1
            if index == 1 and changed and not instant then
                fadeInTree(greetingCard)
            end
            for pageIndex, entry in ipairs(pageEntries) do
                local isSelected = pageIndex == index
                local pageFrame = entry.Frame
                pageFrame.Visible = isSelected
                if isSelected and changed and not instant then
                    for _, child in ipairs(pageFrame:GetChildren()) do
                        if child:IsA("GuiObject") then
                            fadeInTree(child)
                        end
                    end
                end
                local pill = pillEntries[pageIndex]
                if pill then
                    tween(pill.Frame, {BackgroundTransparency = isSelected and 0 or 1}, 0.15)
                    tween(pill.Stroke, {Transparency = isSelected and 0 or 1}, 0.15)
                    tween(pill.Label, {TextColor3 = isSelected and Theme.AccentText or Theme.Muted}, 0.15)
                    if pill.Icon then
                        tween(pill.Icon, {ImageColor3 = isSelected and Theme.Accent or Theme.Muted}, 0.15)
                    end
                end
            end
        end
        for pageIndex, entry in ipairs(pageEntries) do
            local pillButton = create("TextButton", {
                Size = UDim2.fromOffset(0, 32),
                AutomaticSize = Enum.AutomaticSize.X,
                BackgroundColor3 = Theme.Card,
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = pageIndex,
                Parent = pillBar
            })
            addCorner(pillButton, UDim.new(1, 0))
            local pillStroke = addStroke(pillButton, Theme.Stroke, 1)
            addPadding(pillButton, 12, 12)
            local pillIcon
            if entry.Icon then
                pillIcon = create("ImageLabel", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 0, 0.5, 0),
                    Size = UDim2.fromOffset(14, 14),
                    BackgroundTransparency = 1,
                    ImageColor3 = Theme.Muted,
                    ScaleType = Enum.ScaleType.Fit,
                    Parent = pillButton
                })
                applyIcon(pillIcon, entry.Icon)
            end
            local pillLabel = createLabel({
                Position = UDim2.fromOffset(pillIcon and 20 or 0, 0),
                Size = UDim2.new(0, 0, 1, 0),
                AutomaticSize = Enum.AutomaticSize.X,
                Text = entry.Title,
                TextSize = 13,
                TextColor3 = Theme.Muted,
                TextTruncate = Enum.TextTruncate.None,
                Parent = pillButton
            })
            pillEntries[pageIndex] = {
                Frame = pillButton,
                Stroke = pillStroke,
                Label = pillLabel,
                Icon = pillIcon
            }
            pillButton.MouseEnter:Connect(function()
                if self._homeIndex ~= pageIndex then
                    tween(pillButton, {BackgroundTransparency = 0.4}, 0.12)
                    tween(pillStroke, {Transparency = 0.5}, 0.12)
                end
            end)
            pillButton.MouseLeave:Connect(function()
                if self._homeIndex ~= pageIndex then
                    tween(pillButton, {BackgroundTransparency = 1}, 0.2)
                    tween(pillStroke, {Transparency = 1}, 0.2)
                end
            end)
            pillButton.MouseButton1Click:Connect(function()
                selectHomePage(pageIndex)
            end)
        end
        selectHomePage(1)
    end
    homeTab._order = 10
    self.Home = homeTab
    return homeTab
end

local GIF_MAX_SIDE = 320
local GIF_MAX_FRAMES = 120
local GIF_MAX_PIXELS = 2500000
local GIF_MAX_BYTES = 12000000

local function downloadBytes(url)
    if not string.match(url, "^https?://") then
        return nil, "link must start with http or https"
    end
    local requestFunction = request or http_request or syn and syn.request or http and http.request
    if type(requestFunction) == "function" then
        local success, response = pcall(requestFunction, {
            Url = url,
            Method = "GET"
        })
        if success and type(response) == "table" then
            local code = response.StatusCode
            local body = response.Body or response.body
            if type(body) == "string" and (type(code) ~= "number" or (code >= 200 and code < 300)) then
                return body
            end
            return nil, "server returned " .. tostring(code)
        end
    end
    local success, body = pcall(function()
        return game:HttpGet(url)
    end)
    if success and type(body) == "string" then
        return body
    end
    return nil, "download failed"
end

local function detectImageKind(data)
    if string.sub(data, 1, 3) == "GIF" then
        return "gif"
    end
    if string.sub(data, 1, 4) == "\137PNG" then
        return "png"
    end
    if string.sub(data, 1, 2) == "\255\216" then
        return "jpg"
    end
    if string.sub(data, 1, 2) == "BM" then
        return "bmp"
    end
    if string.sub(data, 1, 4) == "RIFF" and string.sub(data, 9, 12) == "WEBP" then
        return "webp"
    end
    return nil
end

local function readPalette(data, at, count)
    local palette = table.create(count, 0)
    for index = 0, count - 1 do
        local base = at + index * 3
        palette[index] = string.byte(data, base) + string.byte(data, base + 1) * 256 + string.byte(data, base + 2) * 65536 + 4278190080
    end
    return palette
end

local function interlaceRows(height)
    local map, index = {}, 0
    for _, pass in ipairs({{0, 8}, {4, 8}, {2, 4}, {1, 2}}) do
        for row = pass[1], height - 1, pass[2] do
            map[index] = row
            index += 1
        end
    end
    return map
end

local function lzwDecode(data, minCodeSize, pixelCount)
    local clearCode = bit32.lshift(1, minCodeSize)
    local endCode = clearCode + 1
    local prefix = table.create(4096, 0)
    local suffix = table.create(4096, 0)
    for index = 0, clearCode - 1 do
        suffix[index] = index
    end
    local output = table.create(pixelCount, 0)
    local stack = table.create(4096, 0)
    local outputCount = 0
    local codeSize = minCodeSize + 1
    local nextCode = clearCode + 2
    local previous
    local bitBuffer, bitCount, position = 0, 0, 1
    local dataLength = string.len(data)
    while outputCount < pixelCount do
        while bitCount < codeSize do
            if position > dataLength then
                return output
            end
            bitBuffer = bit32.bor(bitBuffer, bit32.lshift(string.byte(data, position), bitCount))
            position += 1
            bitCount += 8
        end
        local code = bit32.band(bitBuffer, bit32.lshift(1, codeSize) - 1)
        bitBuffer = bit32.rshift(bitBuffer, codeSize)
        bitCount -= codeSize
        if code == clearCode then
            codeSize = minCodeSize + 1
            nextCode = clearCode + 2
            previous = nil
        elseif code == endCode then
            return output
        elseif previous == nil then
            outputCount += 1
            output[outputCount] = code
            previous = code
        else
            local special = code >= nextCode
            local walk = special and previous or code
            local stackSize = 0
            while walk >= clearCode do
                stackSize += 1
                stack[stackSize] = suffix[walk]
                walk = prefix[walk]
            end
            local firstChar = walk
            stackSize += 1
            stack[stackSize] = firstChar
            for index = stackSize, 1, -1 do
                if outputCount >= pixelCount then
                    break
                end
                outputCount += 1
                output[outputCount] = stack[index]
            end
            if special and outputCount < pixelCount then
                outputCount += 1
                output[outputCount] = firstChar
            end
            if nextCode < 4096 then
                prefix[nextCode] = previous
                suffix[nextCode] = firstChar
                nextCode += 1
                if nextCode >= bit32.lshift(1, codeSize) and codeSize < 12 then
                    codeSize += 1
                end
            end
            previous = code
        end
    end
    return output
end

local function clearRegion(canvas, canvasWidth, canvasHeight, region)
    for y = region.Top, math.min(region.Top + region.Height, canvasHeight) - 1 do
        for x = region.Left, math.min(region.Left + region.Width, canvasWidth) - 1 do
            buffer.writeu32(canvas, (y * canvasWidth + x) * 4, 0)
        end
    end
end

local function sampleLuminance(pixels, width, height)
    local samples = {}
    for row = 0, 15 do
        for column = 0, 15 do
            local x = math.floor((column + 0.5) * width / 16)
            local y = math.floor((row + 0.5) * height / 16)
            local offset = (y * width + x) * 4
            local alpha = buffer.readu8(pixels, offset + 3) / 255
            local luminance = (buffer.readu8(pixels, offset) * 0.299 + buffer.readu8(pixels, offset + 1) * 0.587 + buffer.readu8(pixels, offset + 2) * 0.114) / 255
            table.insert(samples, luminance * alpha + 0.5 * (1 - alpha))
        end
    end
    table.sort(samples)
    return {Dark = samples[64], Bright = samples[192]}
end

local function dimForSample(sample)
    local base = Theme.Background
    local baseLuminance = base.R * 0.299 + base.G * 0.587 + base.B * 0.114
    local amount
    if baseLuminance > 0.5 then
        amount = (0.74 - sample.Dark) / (baseLuminance - sample.Dark)
    else
        amount = (sample.Bright - 0.22) / (sample.Bright - baseLuminance)
    end
    if amount ~= amount then
        amount = 0.4
    end
    return math.clamp(amount, 0.12, 0.86)
end

local function decodeGif(data, shouldStop, onProgress)
    if string.sub(data, 1, 3) ~= "GIF" then
        return nil, "not a gif file"
    end
    local length = string.len(data)
    local function readU16(at)
        return string.byte(data, at) + string.byte(data, at + 1) * 256
    end
    local screenWidth = readU16(7)
    local screenHeight = readU16(9)
    if screenWidth * screenHeight == 0 or screenWidth * screenHeight > GIF_MAX_PIXELS then
        return nil, "gif dimensions are not supported"
    end
    local flags = string.byte(data, 11)
    local position = 14
    local globalPalette
    if bit32.band(flags, 0x80) ~= 0 then
        local colorCount = bit32.lshift(1, bit32.band(flags, 7) + 1)
        globalPalette = readPalette(data, position, colorCount)
        position += colorCount * 3
    end
    local scale = math.min(1, GIF_MAX_SIDE / math.max(screenWidth, screenHeight))
    local outputWidth = math.max(1, math.floor(screenWidth * scale))
    local outputHeight = math.max(1, math.floor(screenHeight * scale))
    local canvas = buffer.create(screenWidth * screenHeight * 4)
    local frames = {}
    local control = {
        Disposal = 0,
        Delay = 10
    }
    local pending
    local lastYield = os.clock()
    local function breathe()
        if os.clock() - lastYield > 0.01 then
            task.wait()
            lastYield = os.clock()
            if shouldStop() then
                return true
            end
            onProgress(math.max((position - 1) / length, rawlen(frames) / GIF_MAX_FRAMES), rawlen(frames))
            return false
        end
        return false
    end
    while position <= length and rawlen(frames) < GIF_MAX_FRAMES do
        local marker = string.byte(data, position)
        if marker == 0x21 then
            local label = string.byte(data, position + 1)
            if label == 0xF9 then
                local packed = string.byte(data, position + 3)
                local transparentIndex
                if bit32.band(packed, 1) == 1 then
                    transparentIndex = string.byte(data, position + 6)
                end
                control = {
                    Disposal = bit32.band(bit32.rshift(packed, 2), 7),
                    Transparent = transparentIndex,
                    Delay = readU16(position + 4)
                }
            end
            position += 2
            while true do
                local size = string.byte(data, position)
                position += 1
                if not size or size == 0 then
                    break
                end
                position += size
            end
        elseif marker == 0x2C then
            local left, top = readU16(position + 1), readU16(position + 3)
            local frameWidth, frameHeight = readU16(position + 5), readU16(position + 7)
            local packed = string.byte(data, position + 9)
            position += 10
            local palette = globalPalette
            if bit32.band(packed, 0x80) ~= 0 then
                local colorCount = bit32.lshift(1, bit32.band(packed, 7) + 1)
                palette = readPalette(data, position, colorCount)
                position += colorCount * 3
            end
            local interlaced = bit32.band(packed, 0x40) ~= 0
            local minCodeSize = string.byte(data, position)
            position += 1
            local chunks = {}
            while true do
                local size = string.byte(data, position)
                position += 1
                if not size or size == 0 then
                    break
                end
                table.insert(chunks, string.sub(data, position, position + size - 1))
                position += size
            end
            if not palette or not minCodeSize or minCodeSize < 1 or minCodeSize > 11 then
                error("unsupported gif")
            end
            local disposal, delay, transparent = control.Disposal, control.Delay, control.Transparent
            control = {
                Disposal = 0,
                Delay = 10
            }
            local indices = lzwDecode(table.concat(chunks), minCodeSize, frameWidth * frameHeight)
            if pending then
                if pending.Disposal == 2 then
                    clearRegion(canvas, screenWidth, screenHeight, pending)
                elseif pending.Disposal == 3 and pending.Saved then
                    buffer.copy(canvas, 0, pending.Saved)
                end
            end
            local saved
            if disposal == 3 then
                saved = buffer.create(buffer.len(canvas))
                buffer.copy(saved, 0, canvas)
            end
            local rowMap = interlaced and interlaceRows(frameHeight) or nil
            for row = 0, frameHeight - 1 do
                local destRow = top + (rowMap and rowMap[row] or row)
                if destRow < screenHeight then
                    local rowBase = row * frameWidth
                    local destBase = destRow * screenWidth + left
                    for column = 0, frameWidth - 1 do
                        if left + column < screenWidth then
                            local colorIndex = indices[rowBase + column + 1]
                            if colorIndex ~= transparent then
                                local packedColor = palette[colorIndex]
                                if packedColor then
                                    buffer.writeu32(canvas, (destBase + column) * 4, packedColor)
                                end
                            end
                        end
                    end
                end
                if breathe() then
                    return nil, "cancelled"
                end
            end
            local output = buffer.create(outputWidth * outputHeight * 4)
            for y = 0, outputHeight - 1 do
                local sourceRow = math.min(screenHeight - 1, math.floor(y / scale)) * screenWidth
                for x = 0, outputWidth - 1 do
                    local sourceColumn = math.min(screenWidth - 1, math.floor(x / scale))
                    buffer.writeu32(output, (y * outputWidth + x) * 4, buffer.readu32(canvas, (sourceRow + sourceColumn) * 4))
                end
                if breathe() then
                    return nil, "cancelled"
                end
            end
            if delay < 2 then
                delay = 10
            end
            table.insert(frames, {
                Buffer = output,
                Delay = delay / 100,
                Light = sampleLuminance(output, outputWidth, outputHeight)
            })
            pending = {
                Disposal = disposal,
                Left = left,
                Top = top,
                Width = frameWidth,
                Height = frameHeight,
                Saved = saved
            }
        else
            break
        end
    end
    if rawlen(frames) == 0 then
        return nil, "gif has no frames"
    end
    return {
        Width = outputWidth,
        Height = outputHeight,
        Frames = frames
    }
end

function Window:_clearBackgroundImage()
    if self._bgEditable then
        local editable = self._bgEditable
        self._bgEditable = nil
        pcall(function()
            editable:Destroy()
        end)
    end
    self._bgActive = false
    self._bgSample = nil
    for _, layer in ipairs(self._bgLayers) do
        layer.Image.Visible = false
        layer.Image.ImageTransparency = 1
        pcall(function()
            layer.Image.ImageContent = Content.none
        end)
        layer.Image.Image = ""
        layer.Scrim.BackgroundTransparency = 1
    end
end

function Window:_applyDim(duration)
    if not self._bgActive then
        return
    end
    local amount = self._bgDim
    if self.AutoDim and self._bgSample then
        amount = dimForSample(self._bgSample)
    end
    for _, layer in ipairs(self._bgLayers) do
        tween(layer.Scrim, {BackgroundTransparency = 1 - amount}, duration)
    end
end

function Window:SetBackgroundDim(amount)
    self._bgDim = math.clamp(tonumber(amount) or 0.4, 0, 0.9)
    self:_applyDim(0.15)
end

function Window:SetAutoDim(enabled)
    self.AutoDim = enabled ~= false
    self:_applyDim(0.35)
end

function Window:SetBackgroundFit(mode)
    if mode ~= "Stretch" and mode ~= "Fit" and mode ~= "Crop" then
        return
    end
    self.BackgroundFit = mode
    for _, layer in ipairs(self._bgLayers) do
        layer.Image.ScaleType = Enum.ScaleType[mode]
    end
end

function Window:SetGlassTransparency(amount)
    Theme.GlassAlpha = math.clamp(tonumber(amount) or 0.22, 0, 0.6)
    for _, descendant in ipairs(self.Gui:GetDescendants()) do
        if descendant:GetAttribute("GlassLayer") then
            descendant.BackgroundTransparency = Theme.GlassAlpha
        end
    end
end

function Window:SetBlurSize(size)
    self.BlurSize = math.clamp(tonumber(size) or 20, 0, 56)
    if self._blur and self._blur.Enabled and self.Open then
        tween(self._blur, {Size = self.BlurSize}, 0.15)
    end
end

function Window:_showBackgroundImage()
    self._bgActive = true
    for _, layer in ipairs(self._bgLayers) do
        layer.Image.Visible = true
        layer.Image.ImageTransparency = 1
        tween(layer.Image, {ImageTransparency = 0}, 0.5)
    end
    self:_applyDim(0.5)
end

function Window:_sampleAsset(asset, token)
    pcall(function()
        local editable = game:GetService("AssetService"):CreateEditableImageAsync(Content.fromUri(asset))
        local size = editable.Size
        local sample = sampleLuminance(editable:ReadPixelsBuffer(Vector2.zero, size), size.X, size.Y)
        editable:Destroy()
        if token == self._bgToken then
            self._bgSample = sample
            self:_applyDim(0.4)
        end
    end)
end

function Window:_showAsset(asset)
    for _, layer in ipairs(self._bgLayers) do
        layer.Image.Image = asset
    end
    self:_showBackgroundImage()
    local token = self._bgToken
    task.spawn(function()
        self:_sampleAsset(asset, token)
    end)
end

function Window:_showStaticImage(body, kind)
    if type(writefile) ~= "function" or type(isfile) ~= "function" or typeof(getcustomasset) ~= "function" then
        return false, "this executor needs writefile and getcustomasset"
    end
    local checksum = 0
    for index = 1, string.len(body), 97 do
        checksum = (checksum * 31 + string.byte(body, index)) % 1000000007
    end
    local path = Library.CacheFolder .. "/bg_" .. string.len(body) .. "_" .. checksum .. "." .. kind
    local asset
    local written, failure = pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(Library.CacheFolder) then
            makefolder(Library.CacheFolder)
        end
        if not isfile(path) then
            writefile(path, body)
        end
        asset = getcustomasset(path)
    end)
    if not written or not asset then
        return false, tostring(failure or "could not load the image")
    end
    if self._destroyed then
        return false, "window closed"
    end
    self:_showAsset(asset)
    return true
end

function Window:_playGif(body, token)
    local function stale()
        return token ~= self._bgToken or self._destroyed
    end
    self:_setBgProgress("Decoding GIF 0%", 0)
    local decodedOk, decoded, failure = pcall(decodeGif, body, stale, function(fraction, frameCount)
        fraction = math.min(fraction, 1)
        self:_setBgProgress(string.format("Decoding GIF %d%%  (%d frames)", math.floor(fraction * 100), frameCount), fraction)
    end)
    if stale() then
        return false, "cancelled"
    end
    if not decodedOk then
        return false, "gif could not be decoded"
    end
    if not decoded then
        return false, failure
    end
    local size = Vector2.new(decoded.Width, decoded.Height)
    local editable
    local created = pcall(function()
        editable = game:GetService("AssetService"):CreateEditableImage({Size = size})
    end)
    if not created or not editable then
        return false, "EditableImage is not available in this executor"
    end
    local applied = pcall(function()
        for _, layer in ipairs(self._bgLayers) do
            layer.Image.ImageContent = Content.fromObject(editable)
        end
    end)
    if not applied then
        editable:Destroy()
        return false, "could not bind the EditableImage"
    end
    self._bgEditable = editable
    local frames = decoded.Frames
    local function draw(index)
        return pcall(function()
            editable:WritePixelsBuffer(Vector2.zero, size, frames[index].Buffer)
        end)
    end
    if not draw(1) then
        self:_clearBackgroundImage()
        return false, "EditableImage:WritePixelsBuffer is not available"
    end
    self._bgSample = frames[1].Light
    self:_showBackgroundImage()
    if rawlen(frames) > 1 then
        task.spawn(function()
            local index = 1
            local lastDim = 0
            while not stale() do
                if self.Open or self._settingsOpen then
                    draw(index)
                    if self.AutoDim and os.clock() - lastDim > 0.45 then
                        lastDim = os.clock()
                        self._bgSample = frames[index].Light
                        self:_applyDim(0.45)
                    end
                    task.wait(frames[index].Delay)
                    index = index % rawlen(frames) + 1
                else
                    task.wait(0.25)
                end
            end
        end)
    end
    return true
end

function Window:SetBackgroundImage(source, onDone)
    self._bgToken = (self._bgToken or 0) + 1
    local token = self._bgToken
    self:_clearBackgroundImage()
    self:_setBgProgress(nil)
    local function finish(success, message)
        if token == self._bgToken and not self._destroyed then
            self:_setBgProgress(nil)
            safeCall(onDone, success, message)
        end
    end
    source = string.match(tostring(source or ""), "^%s*(.-)%s*$")
    if source == "" then
        finish(true)
        return
    end
    local assetId = string.match(source, "^%d+$")
    if assetId then
        source = "rbxassetid://" .. assetId
    end
    if string.find(source, "^rbxassetid://") or string.find(source, "^rbxasset://") then
        self:_showAsset(source)
        finish(true)
        return
    end
    task.spawn(function()
        self:_setBgProgress("Downloading file...")
        local body, failure = downloadBytes(source)
        if token ~= self._bgToken or self._destroyed then
            return
        end
        if not body then
            finish(false, failure)
            return
        end
        if string.len(body) > GIF_MAX_BYTES then
            finish(false, "file is larger than 12 MB")
            return
        end
        local kind = detectImageKind(body)
        if kind == "gif" then
            finish(self:_playGif(body, token))
        elseif kind == "png" or kind == "jpg" or kind == "bmp" then
            finish(self:_showStaticImage(body, kind))
        elseif kind == "webp" then
            finish(false, "webp is not supported, use png, jpg or gif")
        else
            finish(false, "the link is not a supported image")
        end
    end)
end

function Window:_setBgProgress(text, fraction)
    local pill = self._bgProgress
    if not text then
        if pill then
            pill.Frame.Visible = false
        end
        return
    end
    if not pill then
        local frame = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 88, 1, -14),
            Size = UDim2.fromOffset(250, 46),
            BackgroundColor3 = Theme.Card,
            BackgroundTransparency = 0.06,
            BorderSizePixel = 0,
            ZIndex = 58,
            Parent = self.Body
        })
        addCorner(frame, UDim.new(0, 12))
        addStroke(frame, Theme.Stroke)
        local label = createLabel({
            Position = UDim2.fromOffset(12, 8),
            Size = UDim2.new(1, -24, 0, 16),
            TextSize = 12,
            ZIndex = 59,
            Parent = frame
        })
        local track = create("Frame", {
            Position = UDim2.new(0, 12, 1, -15),
            Size = UDim2.new(1, -24, 0, 5),
            BackgroundColor3 = Theme.Track,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            ZIndex = 59,
            Parent = frame
        })
        addCorner(track, UDim.new(1, 0))
        local fill = create("Frame", {
            Size = UDim2.fromScale(0, 1),
            BackgroundColor3 = Theme.Accent,
            BorderSizePixel = 0,
            ZIndex = 60,
            Parent = track
        })
        addCorner(fill, UDim.new(1, 0))
        pill = {Frame = frame, Label = label, Fill = fill, Waiting = false}
        self._bgProgress = pill
        self:_listen("Render", function()
            if pill.Frame.Visible and pill.Waiting then
                pill.Fill.Position = UDim2.fromScale(os.clock() * 0.9 % 1.4 - 0.4, 0)
            end
        end)
    end
    pill.Frame.Visible = true
    pill.Label.Text = text
    pill.Waiting = fraction == nil
    if fraction then
        pill.Fill.Position = UDim2.fromScale(0, 0)
        pill.Fill.Size = UDim2.fromScale(fraction, 1)
    else
        pill.Fill.Size = UDim2.fromScale(0.4, 1)
    end
end

function Window:_queueAccent(color)
    local waiting = self._pendingAccent ~= nil
    self._pendingAccent = color
    if waiting then
        return
    end
    task.delay(0.1, function()
        local latest = self._pendingAccent
        self._pendingAccent = nil
        if latest and not self._destroyed then
            Library:SetAccent(latest)
        end
    end)
end

function Window:_buildSettings()
    local panel = create("Frame", {
        Name = "SettingsPanel",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(370, 460),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 35,
        Parent = self.Gui
    })
    local panelScale = create("UIScale", {Parent = panel})
    createShadow(panel, 26, 0.55)
    create("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        Parent = panel
    })
    local card = create("CanvasGroup", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        ZIndex = 2,
        Parent = panel
    })
    addCorner(card, UDim.new(0, BODY_RADIUS))
    addGlassEdge(addStroke(card, Theme.Edge, 0, 1.5))
    createSkyBackground(card, -4)
    local image = create("ImageLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ImageTransparency = 1,
        ScaleType = Enum.ScaleType.Stretch,
        Visible = false,
        ZIndex = -3,
        Parent = card
    })
    image:SetAttribute("NoTheme", true)
    local scrim = create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.Background,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = -2,
        Parent = card
    })
    table.insert(self._bgLayers, {Image = image, Scrim = scrim})
    local header = create("TextButton", {
        Size = UDim2.new(1, -52, 0, 50),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        Parent = card
    })
    createLabel({
        Position = UDim2.fromOffset(20, 14),
        Size = UDim2.new(1, -20, 0, 24),
        Text = "Settings",
        TextSize = 20,
        Parent = header
    })
    self:_addSprite(header, "Mascot", 2, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 110, 0.5, 0), ZIndex = 2})
    local close = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -12, 0, 10),
        Size = UDim2.fromOffset(32, 32),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.35,
        Text = "",
        AutoButtonColor = false,
        Parent = card
    })
    createSymbol(close, "x", "×", Theme.Muted, 15)
    addCorner(close, UDim.new(1, 0))
    addStroke(close)
    close.MouseButton1Click:Connect(function()
        self:ToggleSettings(false)
    end)
    local scroller = create("ScrollingFrame", {
        Position = UDim2.fromOffset(0, 52),
        Size = UDim2.new(1, 0, 1, -60),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Accent,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(),
        Parent = card
    })
    addPadding(scroller, 16, 16, 2, 16)
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 8),
        Parent = scroller
    })
    self._settingsPanel = panel
    self._settingsCard = card
    self._settingsScale = panelScale
    self._settingsOpen = false
    local tab = setmetatable({
        Name = "Settings",
        Window = self,
        List = scroller,
        IsPanel = true,
        _order = 0
    }, Tab)
    tab:InterfaceSettings()
    self.SettingsTab = tab
    self:_addSprite(self._taskbarRow, "Mascot", 2, {LayoutOrder = 0})
    local dragging, grabOffset = false, Vector2.zero
    local function getCenter()
        return panel.AbsolutePosition + panel.AbsoluteSize / 2 - self.Gui.AbsolutePosition
    end
    header.InputBegan:Connect(function(input)
        if isPointerPress(input) then
            local center = getCenter()
            dragging = true
            grabOffset = getPointerPosition() - center
            stopSpring(panel, "Position")
            panel.Position = UDim2.fromOffset(center.X, center.Y)
        end
    end)
    self:_listen("Changed", function(input)
        if dragging and isPointerMove(input) then
            local target = getPointerPosition() - grabOffset
            spring(panel, "Position", UDim2.fromOffset(target.X, target.Y), 30, 0.82)
        end
    end)
    self:_listen("Ended", function(input)
        if dragging and isPointerPress(input) then
            dragging = false
            local momentum = springMomentum(panel, "Position")
            local position = panel.Position
            local guiSize, half = self.Gui.AbsoluteSize, panel.AbsoluteSize / 2
            local x = position.X.Offset + momentum.X * 0.12
            local y = position.Y.Offset + momentum.Y * 0.12
            spring(panel, "Position", UDim2.fromOffset(
                math.clamp(x, math.min(half.X, guiSize.X / 2), math.max(guiSize.X - half.X, guiSize.X / 2)),
                math.clamp(y, math.min(half.Y, guiSize.Y / 2), math.max(guiSize.Y - half.Y, guiSize.Y / 2))
            ), 15, 0.76)
        end
    end)
    local gear = create("TextButton", {
        Size = UDim2.fromOffset(32, 32),
        BackgroundColor3 = Theme.Surface,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = 90,
        Parent = self._taskbarRow
    })
    addCorner(gear, UDim.new(1, 0))
    createIcon(gear, "settings", Theme.Text, UDim2.new(0.5, -8, 0.5, 0))
    self:_bindTooltip(gear, "Settings")
    gear.MouseButton1Click:Connect(function()
        playSound("Click")
        self:ToggleSettings()
    end)
end

function Window:ToggleSettings(value)
    local panel = self._settingsPanel
    if not panel then
        return
    end
    if value == nil then
        value = not self._settingsOpen
    end
    if self._settingsOpen == value then
        return
    end
    self._settingsOpen = value
    self._settingsToken = (self._settingsToken or 0) + 1
    local token = self._settingsToken
    local fit = self._fitScale or 1
    local scale, card = self._settingsScale, self._settingsCard
    if value then
        local height = math.clamp(self.Gui.AbsoluteSize.Y / fit - 90, 240, 460)
        panel.Size = UDim2.fromOffset(math.min(370, self.Gui.AbsoluteSize.X / fit - 16), height)
        panel.Visible = true
        scale.Scale = fit * 0.9
        spring(scale, "Scale", fit, 22, 0.66)
        tween(card, {GroupTransparency = 0}, 0.22)
        playSound("Open")
    else
        tween(scale, {Scale = fit * 0.92}, 0.18, Enum.EasingStyle.Quint)
        tween(card, {GroupTransparency = 1}, 0.18)
        playSound("Close")
        task.delay(0.2, function()
            if self._settingsToken == token then
                panel.Visible = false
            end
        end)
    end
end

function Window:_searchElements(query)
    local found = {}
    query = string.lower(query)
    if query == "" then
        return found
    end
    for _, entry in ipairs(self._searchIndex) do
        local frame = entry.Frame
        local title = frame.Parent and frame.Visible and frame:FindFirstChild("Title", true)
        if title then
            local description = frame:FindFirstChild("Desc", true)
            local haystack = string.lower(title.Text .. " " .. (description and description.Text or ""))
            if string.find(haystack, query, 1, true) then
                table.insert(found, {Tab = entry.Tab, Frame = frame, Api = entry.Api, Title = title.Text})
            end
        end
    end
    return found
end

function Window:_flashElement(frame)
    local stroke = frame:FindFirstChildOfClass("UIStroke")
    self._flashing = self._flashing or {}
    if not stroke or self._flashing[stroke] then
        return
    end
    self._flashing[stroke] = true
    local color, thickness, transparency = stroke.Color, stroke.Thickness, stroke.Transparency
    tween(stroke, {Color = Theme.Accent, Thickness = 3, Transparency = 0}, 0.2)
    task.delay(1.4, function()
        tween(stroke, {Color = color, Thickness = thickness, Transparency = transparency}, 0.4)
        self._flashing[stroke] = nil
    end)
end

function Window:_jumpTo(entry)
    local tab, frame = entry.Tab, entry.Frame
    if tab.IsPanel then
        self:ToggleSettings(true)
    else
        self:SelectTab(tab)
    end
    task.delay(0.36, function()
        if self._destroyed or not frame.Parent then
            return
        end
        local scroller = tab.List
        local offset = (frame.AbsolutePosition.Y - scroller.AbsolutePosition.Y) / self.Scale.Scale + scroller.CanvasPosition.Y
        tween(scroller, {CanvasPosition = Vector2.new(0, math.max(offset - 8, 0))}, 0.3)
        self:_flashElement(frame)
    end)
end

function Window:_createSearch(sidebar)
    local field = create("Frame", {
        Position = UDim2.fromOffset(14, 80),
        Size = UDim2.new(1, -28, 0, 30),
        BackgroundColor3 = Theme.Surface,
        BackgroundTransparency = 0.2,
        BorderSizePixel = 0,
        Parent = sidebar
    })
    addCorner(field, UDim.new(0, CHIP_RADIUS))
    local fieldStroke = addStroke(field)
    createIcon(field, "search", Theme.Muted, UDim2.new(0, 8, 0.5, 0))
    local box = create("TextBox", {
        Position = UDim2.fromOffset(30, 0),
        Size = UDim2.new(1, -36, 1, 0),
        BackgroundTransparency = 1,
        Text = "",
        PlaceholderText = "Search",
        PlaceholderColor3 = Theme.Muted,
        TextColor3 = Theme.Text,
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        ClipsDescendants = true,
        Parent = field
    })
    local panel = create("TextButton", {
        Position = UDim2.fromOffset(8, 116),
        Size = UDim2.new(1, -16, 0, 46),
        BackgroundColor3 = Theme.Card,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        Visible = false,
        ZIndex = 20,
        Parent = sidebar
    })
    addCorner(panel, UDim.new(0, CHIP_RADIUS))
    addStroke(panel, Theme.StrokeHover)
    local results = create("ScrollingFrame", {
        Position = UDim2.fromOffset(4, 4),
        Size = UDim2.new(1, -8, 1, -8),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollBarImageColor3 = Theme.Accent,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(),
        ZIndex = 21,
        Parent = panel
    })
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 2),
        Parent = results
    })
    self._searchField = field
    local matches = {}
    local function choose(entry)
        box.Text = ""
        playSound("Click")
        self:_jumpTo(entry)
    end
    local function refresh()
        for _, child in ipairs(results:GetChildren()) do
            if child:IsA("GuiObject") then
                child:Destroy()
            end
        end
        matches = self:_searchElements(box.Text)
        panel.Visible = box.Text ~= ""
        results.CanvasPosition = Vector2.zero
        local count = rawlen(matches)
        local height = math.clamp(count, 1, 5) * 40 + 8
        panel.Size = UDim2.fromOffset(220, height)
        if count == 0 then
            createLabel({
                Size = UDim2.new(1, 0, 0, 38),
                Text = "No results",
                TextSize = 12,
                TextColor3 = Theme.Muted,
                TextXAlignment = Enum.TextXAlignment.Center,
                ZIndex = 22,
                Parent = results
            })
        end
        for index, entry in ipairs(matches) do
            local row = create("TextButton", {
                Size = UDim2.new(1, 0, 0, 38),
                BackgroundColor3 = Theme.Surface,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = index,
                ZIndex = 22,
                Parent = results
            })
            addCorner(row, UDim.new(0, 8))
            local element = entry.Api
            local isToggle = element._type == "Toggle"
            local reserved = (isToggle or element._type == "Button") and 58 or 14
            if reserved > 14 then
                local action = create("TextButton", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -6, 0.5, 0),
                    Size = UDim2.fromOffset(42, 24),
                    BorderSizePixel = 0,
                    TextSize = 11,
                    FontFace = Fonts.Medium,
                    AutoButtonColor = false,
                    ZIndex = 24,
                    Parent = row
                })
                addCorner(action, UDim.new(1, 0))
                local function paint()
                    local on = not isToggle or element:Get()
                    action.Text = isToggle and (on and "On" or "Off") or "Run"
                    action.BackgroundColor3 = on and Theme.Accent or Theme.Track
                    action.TextColor3 = on and Theme.OnAccent or Theme.Text
                end
                paint()
                action.MouseButton1Click:Connect(function()
                    if element.Locked then
                        return
                    end
                    if isToggle then
                        playSound(element:Get() and "ToggleOff" or "ToggleOn")
                        element:Set(not element:Get())
                        paint()
                    else
                        playSound("Click")
                        element:Run()
                    end
                end)
            end
            createLabel({
                Position = UDim2.fromOffset(8, 4),
                Size = UDim2.new(1, -reserved, 0, 16),
                Text = entry.Title,
                TextSize = 13,
                ZIndex = 23,
                Parent = row
            })
            createLabel({
                Position = UDim2.fromOffset(8, 21),
                Size = UDim2.new(1, -reserved, 0, 13),
                Text = entry.Tab.Name,
                TextSize = 11,
                TextColor3 = Theme.Muted,
                ZIndex = 23,
                Parent = row
            })
            row.MouseEnter:Connect(function()
                row.BackgroundTransparency = 0
            end)
            row.MouseLeave:Connect(function()
                row.BackgroundTransparency = 1
            end)
            row.MouseButton1Click:Connect(function()
                choose(entry)
            end)
        end
    end
    box:GetPropertyChangedSignal("Text"):Connect(refresh)
    if not isTouch then
        box.PlaceholderText = "Search  Ctrl+K"
        self:_listen("Began", function(input)
            if input.KeyCode == Enum.KeyCode.K and self.Open and UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
                task.defer(function()
                    box:CaptureFocus()
                    box.Text = ""
                end)
            end
        end)
    end
    box.Focused:Connect(function()
        if self.Compact then
            field.BackgroundTransparency = 0
            field.Size = UDim2.fromOffset(220, 30)
        end
        tween(fieldStroke, {Color = Theme.Accent}, 0.15)
    end)
    box.FocusLost:Connect(function(enterPressed, cause)
        tween(fieldStroke, {Color = Theme.Stroke}, 0.2)
        if enterPressed and matches[1] then
            choose(matches[1])
        elseif cause and cause.KeyCode == Enum.KeyCode.Escape then
            box.Text = ""
        end
        if self.Compact and box.Text == "" then
            field.BackgroundTransparency = 0.2
            field.Size = UDim2.fromOffset(42, 30)
        end
    end)
    self:_listen("Began", function(input)
        if not panel.Visible or not isPointerPress(input) then
            return
        end
        local pointer = getPointerPosition()
        if not isPointInside(pointer, panel) and not isPointInside(pointer, field) then
            box.Text = ""
        end
    end)
end

function Window:_addSprite(parent, kind, cell, properties, transparency)
    local span = (kind == "Mascot" and 12 or 7) * cell
    local holder = create("Frame", {
        AnchorPoint = properties.AnchorPoint or Vector2.zero,
        Position = properties.Position or UDim2.new(),
        BackgroundTransparency = 1,
        ZIndex = properties.ZIndex or 1,
        LayoutOrder = properties.LayoutOrder or 0,
        Visible = not self._mascotsOff,
        Parent = parent
    })
    paintSprite(holder, PIXEL_THEMES[Library.ThemeName][kind], span, transparency or 0)
    table.insert(self._sprites, {Holder = holder, Kind = kind, Span = span, Transparency = transparency or 0})
    return holder
end

function Window:_refreshSprites()
    for index = rawlen(self._sprites), 1, -1 do
        local sprite = self._sprites[index]
        if sprite.Holder.Parent then
            paintSprite(sprite.Holder, PIXEL_THEMES[Library.ThemeName][sprite.Kind], sprite.Span, sprite.Transparency)
        else
            table.remove(self._sprites, index)
        end
    end
end

function Window:SetMascots(enabled)
    self._mascotsOff = enabled == false
    for _, sprite in ipairs(self._sprites) do
        sprite.Holder.Visible = not self._mascotsOff
    end
end

local function scenePart(parent, properties, round)
    properties.BorderSizePixel = 0
    properties.ZIndex = properties.ZIndex or -1
    properties.Parent = parent
    local part = create("Frame", properties)
    part:SetAttribute("NoTheme", true)
    if round then
        addCorner(part, UDim.new(1, 0))
    end
    return part
end

local function travel(part, x, duration, delayTime, drift, spin, rising)
    part.Position = UDim2.fromScale(x, rising and 1.1 or -0.1)
    part.Visible = false
    task.delay(delayTime, function()
        if not part.Parent then
            return
        end
        part.Visible = true
        local goal = {Position = UDim2.new(x, drift, rising and -0.1 or 1.1, 0)}
        if spin then
            goal.Rotation = part.Rotation + spin
        end
        loopTween(part, goal, duration, true)
    end)
end

local function shower(layer, count, rising, build)
    for index = 1, count do
        local part, duration = build(index)
        local x = (index * 0.618) % 1
        travel(part, x, duration, (index - 1) / count * duration, math.random(-40, 40), part:GetAttribute("Spin"), rising)
    end
end

local function petalShower(layer, count, color, soft)
    shower(layer, count, false, function(index)
        local petal = scenePart(layer, {
            Size = UDim2.fromOffset(8 + index % 4, 5 + index % 3),
            Rotation = index * 47,
            BackgroundColor3 = index % 3 == 0 and soft or color,
            BackgroundTransparency = 0.2
        }, true)
        petal:SetAttribute("Spin", index % 2 == 0 and 360 or -300)
        return petal, 8 + index % 5
    end)
end

local function blossomFlower(layer, position, size)
    for index = 0, 4 do
        local angle = math.rad(index * 72 - 90)
        scenePart(layer, {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = position + UDim2.fromOffset(math.cos(angle) * size * 0.42, math.sin(angle) * size * 0.42),
            Size = UDim2.fromOffset(size * 0.6, size * 0.6),
            BackgroundColor3 = rgb(255, 178, 196),
            BackgroundTransparency = 0.12
        }, true)
    end
    scenePart(layer, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = position,
        Size = UDim2.fromOffset(size * 0.32, size * 0.32),
        BackgroundColor3 = rgb(255, 222, 130)
    }, true)
end

local SCENERY = {
    Chat = function(layer, density)
        shower(layer, math.floor(11 * density), true, function(index)
            local width = 34 + (index * 17) % 30
            local height = 22 + index % 3 * 3
            local mine = index % 3 == 0
            local message = scenePart(layer, {
                Size = UDim2.fromOffset(width, height),
                BackgroundColor3 = mine and rgb(124, 112, 240) or rgb(86, 90, 128),
                BackgroundTransparency = 0.5
            })
            addCorner(message, UDim.new(0, 9))
            scenePart(message, {
                Position = UDim2.new(mine and 1 or 0, mine and -10 or 3, 1, -5),
                Size = UDim2.fromOffset(7, 7),
                Rotation = 45,
                BackgroundColor3 = message.BackgroundColor3,
                BackgroundTransparency = 0.5
            })
            for dot = 0, 2 do
                local mark = scenePart(message, {
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(0.5, (dot - 1) * 8, 0.5, 0),
                    Size = UDim2.fromOffset(4, 4),
                    BackgroundColor3 = rgb(226, 226, 248),
                    BackgroundTransparency = 0.25
                }, true)
                task.delay(dot * 0.18, function()
                    if mark.Parent then
                        loopTween(mark, {BackgroundTransparency = 0.85}, 0.5)
                    end
                end)
            end
            return message, 12 + index % 6
        end)
    end,
    Frost = function(layer, density)
        shower(layer, math.floor(20 * density), false, function(index)
            local size = 3 + index % 5
            return scenePart(layer, {Size = UDim2.fromOffset(size, size), BackgroundColor3 = rgb(170, 186, 214), BackgroundTransparency = 0.25}, true), 8 + index % 6
        end)
    end,
    Onyx = function(layer, density)
        for index = 1, math.floor(26 * density) do
            local size = 1 + index % 4
            local star = scenePart(layer, {Position = UDim2.fromScale((index * 0.618) % 1, (index * 0.377) % 1), Size = UDim2.fromOffset(size, size), BackgroundColor3 = rgb(216, 220, 255), BackgroundTransparency = 0.15}, true)
            loopTween(star, {BackgroundTransparency = 0.95}, 0.8 + index % 5 * 0.4)
        end
        local moon = scenePart(layer, {Position = UDim2.new(1, -96, 0, 74), Size = UDim2.fromOffset(46, 46), BackgroundColor3 = rgb(232, 234, 250), BackgroundTransparency = 0.25}, true)
        scenePart(moon, {Position = UDim2.fromOffset(13, -7), Size = UDim2.fromOffset(42, 42), BackgroundColor3 = rgb(20, 20, 26)}, true)
    end,
    Crimson = function(layer, density)
        shower(layer, math.floor(24 * density), true, function(index)
            local size = 2 + index % 5
            local ember = scenePart(layer, {Size = UDim2.fromOffset(size, size), Rotation = 45, BackgroundColor3 = index % 3 == 0 and rgb(255, 160, 80) or rgb(236, 52, 66), BackgroundTransparency = 0.15})
            return ember, 5 + index % 5
        end)
    end,
    Sakura = function(layer, density)
        petalShower(layer, math.floor(18 * density), rgb(255, 142, 184), rgb(255, 196, 216))
    end,
    Blossom = function(layer, density)
        local wood = rgb(128, 90, 72)
        for _, branch in ipairs({{-70, 26, 200, 11, -18}, {-140, 66, 100, 7, 34}, {-44, 76, 110, 6, 62}, {-186, 40, 74, 4, -48}, {-20, 150, 90, 4, 100}}) do
            scenePart(layer, {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, branch[1], 0, branch[2]), Size = UDim2.fromOffset(branch[3], branch[4]), Rotation = branch[5], BackgroundColor3 = wood, BackgroundTransparency = 0.2}, true)
        end
        for index, spot in ipairs({{-170, 56, 30}, {-206, 18, 22}, {-112, 96, 26}, {-66, 118, 32}, {-26, 58, 28}, {-112, 28, 24}, {-22, 192, 26}, {-44, 12, 20}, {-192, 82, 18}}) do
            blossomFlower(layer, UDim2.new(1, spot[1], 0, spot[2]), spot[3] + index % 2 * 2)
        end
        petalShower(layer, math.floor(16 * density), rgb(248, 140, 164), rgb(255, 204, 212))
    end,
    Bubble = function(layer, density)
        shower(layer, math.floor(18 * density), true, function(index)
            local size = 10 + (index * 13) % 36
            local bubble = scenePart(layer, {Size = UDim2.fromOffset(size, size), BackgroundColor3 = rgb(150, 212, 255), BackgroundTransparency = 0.82}, true)
            addStroke(bubble, rgb(64, 156, 236), 0.35, 1.5):SetAttribute("NoTheme", true)
            scenePart(bubble, {Position = UDim2.fromScale(0.2, 0.16), Size = UDim2.fromScale(0.26, 0.22), BackgroundColor3 = rgb(255, 255, 254), BackgroundTransparency = 0.1}, true)
            return bubble, 9 + index % 7
        end)
    end,
    Nature = function(layer, density)
        for _, hill in ipairs({{0.16, 520, 170, rgb(166, 214, 140), 0.45}, {0.82, 560, 210, rgb(122, 188, 112), 0.5}, {0.5, 680, 110, rgb(84, 154, 92), 0.55}}) do
            scenePart(layer, {AnchorPoint = Vector2.new(0.5, 0.45), Position = UDim2.fromScale(hill[1], 1), Size = UDim2.fromOffset(hill[2], hill[3]), BackgroundColor3 = hill[4], BackgroundTransparency = hill[5]}, true)
        end
        for index = 1, math.floor(36 * density) do
            local blade = scenePart(layer, {AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new((index * 0.618) % 1, 0, 1, 4), Size = UDim2.fromOffset(3, 12 + (index * 7) % 22), Rotation = -9, BackgroundColor3 = index % 2 == 0 and rgb(70, 142, 78) or rgb(106, 172, 92), BackgroundTransparency = 0.2}, true)
            loopTween(blade, {Rotation = 9}, 1.6 + index % 5 * 0.3)
        end
        petalShower(layer, math.floor(12 * density), rgb(104, 170, 80), rgb(196, 186, 82))
        for index = 1, math.floor(9 * density) do
            local x, y = (index * 0.618) % 1, 0.45 + (index * 0.377) % 0.5
            local firefly = scenePart(layer, {Position = UDim2.fromScale(x, y), Size = UDim2.fromOffset(5, 5), BackgroundColor3 = rgb(250, 214, 70), BackgroundTransparency = 0.1}, true)
            loopTween(firefly, {Position = UDim2.new(x, index % 2 == 0 and 26 or -26, y, -20), BackgroundTransparency = 0.9}, 1.8 + index % 4 * 0.5)
        end
    end
}

function Window:_applyTabLayout(tab)
    local compact = self.Compact
    local reserve = compact and 140 or 236
    local iconShift = (tab._icon and not compact) and 30 or 0
    local titleX = compact and 14 or 24
    tab._label.Visible = not compact
    if tab._chip then
        tab._chip.Position = UDim2.fromOffset(compact and 8 or 7, 6)
    end
    tab._titleLabel.Position = UDim2.fromOffset(titleX + iconShift, 20)
    tab._titleLabel.Size = UDim2.new(1, -(reserve + iconShift), 0, 24)
    if tab._descLabel then
        tab._descLabel.Position = UDim2.fromOffset(titleX, 44)
        tab._descLabel.Size = UDim2.new(1, -reserve, 0, 16)
    end
    if tab._headerIcon then
        tab._headerIcon.Visible = not compact
    end
    if tab._accentBar then
        tab._accentBar.Position = UDim2.fromOffset(compact and 5 or 11, 32)
    end
    local padding = tab.List:FindFirstChildOfClass("UIPadding")
    if padding then
        padding.PaddingLeft = UDim.new(0, compact and 10 or 24)
        padding.PaddingRight = UDim.new(0, compact and 10 or 24)
    end
end

function Window:_applyLayout()
    local size = self.Root.Size
    local compact = size.X.Scale == 0 and size.X.Offset < 580
    local parts = self._layoutParts
    self.Compact = compact
    local rail = compact and 60 or 176
    self._indicatorX = compact and 9 or 14
    self._indicatorWidth = rail - self._indicatorX * 2 - (compact and 0 or 0)
    parts.Sidebar.Size = UDim2.new(0, rail, 1, 0)
    parts.Divider.Position = UDim2.new(0, rail, 0, 0)
    parts.Content.Position = UDim2.fromOffset(rail + 1, 0)
    parts.Content.Size = UDim2.new(1, -(rail + 1), 1, 0)
    parts.LogoBadge.Position = UDim2.fromOffset(compact and 7 or 16, 15)
    parts.Footer.Visible = not compact
    self._titleLabel.Visible = not compact
    self._subtitleLabel.Visible = not compact
    local tabPadding = self.TabList:FindFirstChildOfClass("UIPadding")
    if tabPadding then
        tabPadding.PaddingLeft = UDim.new(0, self._indicatorX)
        tabPadding.PaddingRight = UDim.new(0, self._indicatorX)
    end
    if self._searchField then
        self._searchField.Position = UDim2.fromOffset(compact and 9 or 14, 80)
        self._searchField.Size = compact and UDim2.fromOffset(42, 30) or UDim2.new(1, -28, 0, 30)
    end
    for _, section in ipairs(self.Sections or {}) do
        self:_applySectionLayout(section)
    end
    for _, tab in ipairs(self.Tabs) do
        self:_applyTabLayout(tab)
    end
    self._cursorButton.Visible = not compact and not isTouch
    self._dockTrack.Visible = not compact
    self._layoutHeader(true)
    self.Indicator.Size = UDim2.fromOffset(self._indicatorWidth, 38)
    if self.CurrentTab and self.Indicator.Visible then
        stopSpring(self.Indicator, "Position")
        self.Indicator.Position = UDim2.fromOffset(self._indicatorX, self:_indicatorY(self.CurrentTab))
    end
end

function Window:_applySectionLayout(section)
    for _, child in ipairs(section.Header:GetChildren()) do
        if child:IsA("TextLabel") or (child:IsA("Frame") and child.Size.Y.Offset == 1) then
            child.Visible = not self.Compact
        end
    end
end

function Window:_applyThemeIcon()
    if self._customIcon then
        return
    end
    local icon = Library.ThemeName == "Chat" and "message-circle" or Assets.Logo
    for _, image in ipairs({self._logo, self._taskbarLogo, self._reopenLogo}) do
        applyIcon(image, icon)
    end
end

function Window:_buildScenery()
    if self._scenery then
        self._scenery:Destroy()
    end
    self._sceneryTheme = Library.ThemeName
    local layer = create("Frame", {
        Name = "Scenery",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ZIndex = -1,
        Visible = not self._sceneryOff,
        Parent = self.Body
    })
    self._scenery = layer
    SCENERY[Library.ThemeName](layer, isTouch and 0.5 or 1)
    self:_syncLoops()
end

function Window:SetScenery(enabled)
    self._sceneryOff = enabled == false
    if self._scenery then
        self._scenery.Visible = not self._sceneryOff
    end
end

function Window:_enableSpotlight()
    if isTouch then
        return
    end
    local clip = create("Frame", {
        Name = "Spotlight",
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Visible = false,
        ZIndex = 54,
        Parent = self.Body
    })
    addCorner(clip)
    local glow = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(240, 240),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = Theme.Accent,
        ImageTransparency = 0.9,
        Parent = clip
    })
    local edge = create("Frame", {
        Name = "SpotlightEdge",
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 54,
        Parent = self.Body
    })
    addCorner(edge)
    local edgeGradient = create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.3, 1),
            NumberSequenceKeypoint.new(0.5, 0),
            NumberSequenceKeypoint.new(0.7, 1),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = addStroke(edge, Theme.Accent, 0, 1.5)
    })
    table.insert(self._frameSteps, function()
        local tab = self.CurrentTab
        local found
        local pointer = getPointerPosition()
        if effectsEnabled and self.Open and self._introDone and tab and not self._dialog
            and not (self._settingsOpen and isPointInside(pointer, self._settingsPanel))
            and isPointInside(pointer, tab.List) then
            for _, child in ipairs(tab.List:GetChildren()) do
                if child:IsA("GuiObject") and child.Visible and child.BackgroundTransparency < 1 and isPointInside(pointer, child) then
                    found = child
                    break
                end
            end
        end
        if not found then
            clip.Visible = false
            edge.Visible = false
            return
        end
        local scale = math.max(self.Scale.Scale, 0.01)
        local position, size = found.AbsolutePosition, found.AbsoluteSize
        local top = math.max(position.Y, tab.List.AbsolutePosition.Y)
        local bottom = math.min(position.Y + size.Y, tab.List.AbsolutePosition.Y + tab.List.AbsoluteSize.Y)
        local corner = Vector2.new(position.X, top)
        local offset = (corner - self.Body.AbsolutePosition) / scale
        clip.Position = UDim2.fromOffset(offset.X, offset.Y)
        clip.Size = UDim2.fromOffset(size.X / scale, math.max(bottom - top, 0) / scale)
        local inside = (pointer - corner) / scale
        glow.Position = UDim2.fromOffset(inside.X, inside.Y)
        clip.Visible = true
        local whole = top <= position.Y + 0.5 and bottom >= position.Y + size.Y - 0.5
        edge.Visible = whole
        if whole then
            edge.Position = clip.Position
            edge.Size = clip.Size
            edgeGradient.Offset = Vector2.new((pointer.X - position.X) / math.max(size.X, 1) - 0.5, 0)
        end
    end)
end

local SectionClass = {}
SectionClass.__index = SectionClass

function SectionClass:Tab(options, icon)
    options = normalizeOptions(options, {})
    options.Section = self
    return self.Window:Tab(options, icon)
end

function Window:Section(name)
    if type(name) == "table" then
        name = name.Name or name.Title
    end
    name = tostring(name or "")
    self.Sections = self.Sections or {}
    local section = setmetatable({
        Name = name,
        Window = self,
        Order = (rawlen(self.Sections) + 1) * 1000,
        Count = 0
    }, SectionClass)
    local header = create("Frame", {
        Name = "Section",
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundTransparency = 1,
        LayoutOrder = section.Order,
        Visible = self._introDone == true,
        Parent = self.TabList
    })
    local pastel = CHIP
    local marker = create("Frame", {
        Position = UDim2.fromOffset(20, 14),
        Size = UDim2.fromOffset(8, 8),
        BackgroundColor3 = pastel.Mid,
        BorderSizePixel = 0,
        Parent = header
    })
    addCorner(marker, UDim.new(1, 0))
    local label = createLabel({
        Position = UDim2.fromOffset(40, 10),
        Size = UDim2.new(0, 0, 0, 16),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = string.upper(name),
        TextSize = 11,
        TextColor3 = pastel.Ink,
        TextTruncate = Enum.TextTruncate.None,
        Parent = header
    })
    local line = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -4, 0, 18),
        Size = UDim2.new(1, -60, 0, 1),
        BackgroundColor3 = Theme.Stroke,
        BorderSizePixel = 0,
        Parent = header
    })
    local function updateLine()
        line.Size = UDim2.new(1, -(40 + label.AbsoluteSize.X / self.Scale.Scale + 12), 0, 1)
    end
    label:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateLine)
    task.defer(updateLine)
    section.Header = header
    table.insert(self.Sections, section)
    self._currentSection = section
    self:_applySectionLayout(section)
    return section
end

Window.TabSection = Window.Section

function Window:_resolveSection(value)
    if type(value) == "table" and value.Window == self then
        return value
    end
    if type(value) == "string" then
        for _, section in ipairs(self.Sections or {}) do
            if section.Name == value then
                return section
            end
        end
        return self:Section(value)
    end
    return self._currentSection
end

function Window:Tab(options, icon)
    options = normalizeOptions(options, {
        Title = "Name",
        Description = "Desc"
    })
    if icon ~= nil and options.Icon == nil then
        options.Icon = icon
    end
    local section = self:_resolveSection(options.Section)
    local sidebarOrder
    if section then
        section.Count += 1
        sidebarOrder = section.Order + section.Count
    else
        self._rootCount = (self._rootCount or 0) + 1
        sidebarOrder = self._rootCount
    end
    local tab = setmetatable({
        Name = options.Name or "Tab",
        SidebarSection = section,
        Window = self,
        _order = 0
    }, Tab)
    local button = create("TextButton", {
        Size = UDim2.new(1, 0, 0, 38),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = sidebarOrder,
        Parent = self.TabList
    })
    addCorner(button, UDim.new(0, 14))
    local buttonStroke = addStroke(button, Theme.Stroke, 1)
    tab._button = button
    local pastel = CHIP
    tab._pastel = pastel
    local hasIcon = options.Icon ~= nil
    if hasIcon then
        local chip = create("Frame", {
            Position = UDim2.fromOffset(7, 6),
            Size = UDim2.fromOffset(26, 26),
            BackgroundColor3 = pastel.Fill,
            BorderSizePixel = 0,
            Parent = button
        })
        addCorner(chip, UDim.new(0, 9))
        tab._chip = chip
        local tabIcon = create("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(15, 15),
            BackgroundTransparency = 1,
            ImageColor3 = pastel.Ink,
            ScaleType = Enum.ScaleType.Fit,
            Parent = chip
        })
        applyIcon(tabIcon, options.Icon)
        if tabIcon.Image == "" then
            tabIcon:Destroy()
            tab._chipLabel = createLabel({
                Size = UDim2.fromScale(1, 1),
                Text = string.upper(string.sub(tab.Name, 1, 1)),
                TextSize = 13,
                TextColor3 = pastel.Ink,
                TextXAlignment = Enum.TextXAlignment.Center,
                TextTruncate = Enum.TextTruncate.None,
                Parent = chip
            })
        else
            tab._icon = tabIcon
        end
    end
    tab._label = createLabel({
        Position = UDim2.fromOffset(hasIcon and 42 or 14, 0),
        Size = UDim2.new(1, -(hasIcon and 50 or 22), 1, 0),
        Text = tab.Name,
        TextColor3 = Theme.Muted,
        Parent = button
    })
    local page = create("Frame", {
        Name = tab.Name,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Visible = false,
        Parent = self.Content
    })
    tab._page = page
    local reserve = 236
    tab._titleLabel = createLabel({
        Position = UDim2.fromOffset(24, 20),
        Size = UDim2.new(1, -reserve, 0, 24),
        Text = tab.Name,
        TextSize = 22,
        Parent = page
    })
    if options.Desc then
        tab._descLabel = createLabel({
            Position = UDim2.fromOffset(24, 44),
            Size = UDim2.new(1, -reserve, 0, 16),
            Text = options.Desc,
            TextSize = 13,
            FontFace = Fonts.Regular,
            TextColor3 = Theme.Muted,
            Parent = page
        })
    end
    if tab._icon then
        tab._titleLabel.Position = UDim2.fromOffset(54, 20)
        tab._titleLabel.Size = UDim2.new(1, -(reserve + 30), 0, 24)
        tab._headerIcon = create("ImageLabel", {
            Position = UDim2.fromOffset(24, 22),
            Size = UDim2.fromOffset(20, 20),
            BackgroundTransparency = 1,
            ImageColor3 = Theme.Accent,
            ScaleType = Enum.ScaleType.Fit,
            Parent = page
        })
        applyIcon(tab._headerIcon, options.Icon)
    end
    tab._accentBar = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromOffset(11, 32),
        Size = UDim2.fromOffset(3, 0),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Parent = page
    })
    addCorner(tab._accentBar, UDim.new(1, 0))
    local labelX = hasIcon and 42 or 14
    button.MouseEnter:Connect(function()
        spring(tab._label, "Position", UDim2.fromOffset(labelX + 4, 0), 24, 0.55)
    end)
    button.MouseLeave:Connect(function()
        spring(tab._label, "Position", UDim2.fromOffset(labelX, 0), 20, 0.7)
    end)
    local listTop = options.Desc and 70 or 58
    local scroller = create("ScrollingFrame", {
        Position = UDim2.fromOffset(0, listTop),
        Size = UDim2.new(1, 0, 1, -listTop),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Accent,
        ScrollBarImageTransparency = 0.4,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(),
        Parent = page
    })
    addPadding(scroller, 24, 24, 2, 24)
    if isTouch then
        scroller:SetAttribute("NoDrag", true)
    end
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 8),
        Parent = scroller
    })
    tab.List = scroller
    local emptyState = createEmptyState(page, options.Icon or "layout-grid", options.EmptyText or "Nothing here yet", self)
    local elementCount = 0
    scroller.ChildAdded:Connect(function(child)
        if child:IsA("GuiObject") then
            elementCount += 1
            emptyState.Visible = false
        end
    end)
    scroller.ChildRemoved:Connect(function(child)
        if child:IsA("GuiObject") then
            elementCount = math.max(elementCount - 1, 0)
            emptyState.Visible = elementCount <= 0
        end
    end)
    emptyState.Visible = true
    button.MouseEnter:Connect(function()
        if self.CurrentTab ~= tab then
            tween(button, {BackgroundTransparency = 0.5}, 0.12)
            tween(buttonStroke, {Transparency = 0.5}, 0.12)
        end
    end)
    button.MouseLeave:Connect(function()
        if self.CurrentTab ~= tab then
            tween(button, {BackgroundTransparency = 1}, 0.2)
            tween(buttonStroke, {Transparency = 1}, 0.2)
        end
    end)
    button.MouseButton1Click:Connect(function()
        self:SelectTab(tab)
    end)
    tab._stroke = buttonStroke
    if not self._introDone then
        button.Visible = false
    end
    self:_addTaskbarTab(tab, options.Icon)
    table.insert(self.Tabs, tab)
    self:_applyTabLayout(tab)
    if rawlen(self.Tabs) == 1 then
        task.defer(function()
            if not self.CurrentTab then
                self:SelectTab(tab)
            end
        end)
    end
    return tab
end

Window.CreateTab = Window.Tab
Window.CreateSection = Window.Section

function Window:Dialog(options)
    options = normalizeOptions(options, {
        Text = "Content",
        Message = "Content"
    })
    if self._dialog then
        self._dialog.Close()
    end
    local padding = 18
    local headerHeight = options.Icon and 42 or 24
    local backdrop = create("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.Shadow,
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 40,
        Parent = self.Body
    })
    local card = create("TextButton", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 10),
        Size = UDim2.fromOffset(300, 120),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 41,
        Parent = backdrop
    })
    addCorner(card, UDim.new(0, 20))
    local cardStroke = addStroke(card, Theme.Stroke, 1)
    local cardScale = create("UIScale", {
        Scale = 0.94,
        Parent = card
    })
    local fadeTargets = {}
    local iconShift = 0
    if options.Icon then
        local bubble = create("Frame", {
            Position = UDim2.fromOffset(padding, padding),
            Size = UDim2.fromOffset(32, 32),
            BackgroundColor3 = Theme.Accent,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 42,
            Parent = card
        })
        addCorner(bubble, UDim.new(1, 0))
        table.insert(fadeTargets, {bubble, "BackgroundTransparency", 0.84})
        local iconHolder, iconImage = createIcon(bubble, options.Icon, Theme.Accent, UDim2.new(0.5, -8, 0.5, 0))
        iconImage.ImageTransparency = 1
        iconHolder.ZIndex = 43
        iconImage.ZIndex = 43
        table.insert(fadeTargets, {iconImage, "ImageTransparency", 0})
        iconShift = 44
    end
    local titleLabel = createLabel({
        Position = UDim2.fromOffset(padding + iconShift, padding + (options.Icon and 7 or 0)),
        Size = UDim2.new(1, -(padding * 2 + iconShift), 0, 18),
        Text = options.Title or "Are you sure?",
        TextSize = 15,
        TextTransparency = 1,
        ZIndex = 42,
        Parent = card
    })
    table.insert(fadeTargets, {titleLabel, "TextTransparency", 0})
    local contentHeight = 0
    if options.Content then
        local contentLabel = createLabel({
            Position = UDim2.fromOffset(padding, padding + headerHeight),
            Size = UDim2.new(1, -padding * 2, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Text = options.Content,
            TextSize = 13,
            FontFace = Fonts.Regular,
            TextColor3 = Theme.Muted,
            TextWrapped = true,
            TextTransparency = 1,
            TextTruncate = Enum.TextTruncate.None,
            TextYAlignment = Enum.TextYAlignment.Top,
            ZIndex = 42,
            Parent = card
        })
        table.insert(fadeTargets, {contentLabel, "TextTransparency", 0})
        contentHeight = math.max(contentLabel.TextBounds.Y, 16) + 6
        contentLabel:GetPropertyChangedSignal("TextBounds"):Connect(function()
            local newHeight = math.max(contentLabel.TextBounds.Y, 16) + 6
            if newHeight ~= contentHeight then
                contentHeight = newHeight
                card.Size = UDim2.fromOffset(300, padding + headerHeight + contentHeight + 12 + 34 + padding)
                local row = card:FindFirstChild("ButtonRow")
                if row then
                    row.Position = UDim2.fromOffset(padding, padding + headerHeight + contentHeight + 12)
                end
            end
        end)
    end
    local buttonRow = create("Frame", {
        Name = "ButtonRow",
        Position = UDim2.fromOffset(padding, padding + headerHeight + contentHeight + 12),
        Size = UDim2.new(1, -padding * 2, 0, 34),
        BackgroundTransparency = 1,
        ZIndex = 42,
        Parent = card
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 8),
        Parent = buttonRow
    })
    card.Size = UDim2.fromOffset(300, padding + headerHeight + contentHeight + 12 + 34 + padding)
    local dialog, closed = {}, false
    dialog.Close = function()
        if closed then
            return
        end
        closed = true
        if self._dialog == dialog then
            self._dialog = nil
        end
        tween(backdrop, {BackgroundTransparency = 1}, 0.18)
        tween(card, {
            BackgroundTransparency = 1,
            Position = UDim2.new(0.5, 0, 0.5, 8)
        }, 0.18, Enum.EasingStyle.Quint)
        tween(cardScale, {Scale = 0.96}, 0.18, Enum.EasingStyle.Quint)
        tween(cardStroke, {Transparency = 1}, 0.12)
        for _, target in ipairs(fadeTargets) do
            tween(target[1], {[target[2]] = 1}, 0.12)
        end
        task.delay(0.2, function()
            backdrop:Destroy()
        end)
    end
    for buttonIndex, buttonInfo in ipairs(options.Buttons or {}) do
        local isPrimary = buttonInfo.Variant == "Primary"
        local button = create("TextButton", {
            Size = UDim2.fromOffset(0, 34),
            AutomaticSize = Enum.AutomaticSize.X,
            BackgroundColor3 = isPrimary and Theme.Accent or Theme.Surface,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            ClipsDescendants = true,
            LayoutOrder = buttonIndex,
            ZIndex = 43,
            Parent = buttonRow
        })
        addCorner(button, UDim.new(0, 12))
        local buttonStroke = addStroke(button, isPrimary and Theme.Accent or Theme.Stroke, 1)
        addPadding(button, 14, 14)
        local buttonLabel = createLabel({
            Size = UDim2.new(0, 0, 1, 0),
            AutomaticSize = Enum.AutomaticSize.X,
            Text = buttonInfo.Title or buttonInfo.Name or "OK",
            TextSize = 13,
            TextColor3 = isPrimary and Theme.OnAccent or Theme.Text,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTransparency = 1,
            ZIndex = 44,
            Parent = button
        })
        local restingBackground = isPrimary and 0.04 or 0
        local restingStroke = isPrimary and 0.4 or 0
        table.insert(fadeTargets, {button, "BackgroundTransparency", restingBackground})
        table.insert(fadeTargets, {buttonStroke, "Transparency", restingStroke})
        table.insert(fadeTargets, {buttonLabel, "TextTransparency", 0})
        button.MouseEnter:Connect(function()
            if closed then
                return
            end
            if isPrimary then
                tween(button, {BackgroundTransparency = 0}, 0.12)
                tween(buttonStroke, {Transparency = 0}, 0.12)
            else
                tween(buttonStroke, {Color = Theme.StrokeHover}, 0.12)
            end
        end)
        button.MouseLeave:Connect(function()
            if closed then
                return
            end
            if isPrimary then
                tween(button, {BackgroundTransparency = restingBackground}, 0.2)
                tween(buttonStroke, {Transparency = restingStroke}, 0.2)
            else
                tween(buttonStroke, {Color = Theme.Stroke}, 0.2)
            end
        end)
        button.MouseButton1Click:Connect(function()
            playSound("Click")
            dialog.Close()
            safeCall(buttonInfo.Callback)
        end)
    end
    dialog.Cancel = function()
        if closed then
            return
        end
        dialog.Close()
        safeCall(options.OnCancel)
    end
    dialog.Dismissable = options.CloseOnBackdrop ~= false
    if dialog.Dismissable then
        backdrop.MouseButton1Click:Connect(dialog.Cancel)
    end
    self._dialog = dialog
    tween(backdrop, {BackgroundTransparency = 0.55}, 0.25)
    tween(card, {
        BackgroundTransparency = 0.1,
        Position = UDim2.fromScale(0.5, 0.5)
    }, 0.3, Enum.EasingStyle.Quint)
    tween(cardStroke, {Transparency = 0}, 0.25)
    tween(cardScale, {Scale = 1}, 0.4, Enum.EasingStyle.Quint)
    for _, target in ipairs(fadeTargets) do
        tween(target[1], {[target[2]] = target[3]}, 0.25)
    end
    return dialog
end

function Window:Confirm(options)
    options = normalizeOptions(options, {
        Text = "Content",
        Message = "Content"
    })
    return self:Dialog({
        Title = options.Title or "Are you sure?",
        Content = options.Content,
        Icon = options.Icon,
        OnCancel = options.OnCancel,
        Buttons = {
            {
                Title = options.CancelText or "Cancel",
                Callback = options.OnCancel
            },
            {
                Title = options.ConfirmText or "Confirm",
                Variant = "Primary",
                Callback = options.Callback
            }
        }
    })
end

function Window:_listen(eventName, callback, owner)
    local listeners = self._inputListeners[eventName]
    table.insert(listeners, callback)
    local function disconnect()
        for index, listener in ipairs(listeners) do
            if listener == callback then
                table.remove(listeners, index)
                break
            end
        end
    end
    if owner then
        owner._listeners = owner._listeners or {}
        table.insert(owner._listeners, disconnect)
    end
    return disconnect
end

function Window:_indicatorY(tab)
    local list = self.TabList
    local scale = self.Scale.Scale
    return (tab._button.AbsolutePosition.Y - list.AbsolutePosition.Y + tab._button.AbsoluteSize.Y / 2) / scale + list.Position.Y.Offset
end

function Window:_placeIndicator(tab)
    local indicator = self.Indicator
    local indicatorY = self:_indicatorY(tab)
    local x, width = self._indicatorX or 14, self._indicatorWidth or 148
    if not indicator.Visible then
        indicator.Visible = true
        indicator.Position = UDim2.fromOffset(x, indicatorY)
        indicator.Size = UDim2.fromOffset(width, 0)
        tween(indicator, {Size = UDim2.fromOffset(width, 38)}, 0.4, Enum.EasingStyle.Quint)
        return
    end
    indicator.Size = UDim2.fromOffset(width, 38)
    spring(indicator, "Position", UDim2.fromOffset(x, indicatorY), 20, 0.68)
end

local function setTabChipState(tab, active)
    if tab._chip then
        tween(tab._chip, {
            BackgroundColor3 = active and Color3.new(1, 1, 1) or tab._pastel.Fill,
            BackgroundTransparency = active and 0.78 or 0
        }, 0.3)
    end
    local ink = active and Theme.OnAccent or tab._pastel.Ink
    if tab._icon then
        tween(tab._icon, {ImageColor3 = ink}, 0.3)
    end
    if tab._chipLabel then
        tween(tab._chipLabel, {TextColor3 = ink}, 0.3)
    end
end

function Window:SelectTab(target)
    if type(target) == "string" then
        for _, tab in ipairs(self.Tabs) do
            if tab.Name == target then
                target = tab
                break
            end
        end
    end
    if type(target) ~= "table" or self.CurrentTab == target then
        return
    end
    local previous = self.CurrentTab
    self.CurrentTab = target
    playSound("Tab")
    self:_settleTransition()
    local generation = (self._transitionGeneration or 0) + 1
    self._transitionGeneration = generation
    if previous then
        tween(previous._button, {BackgroundTransparency = 1}, 0.2)
        tween(previous._stroke, {Transparency = 1}, 0.2)
        tween(previous._label, {TextColor3 = Theme.Muted}, 0.2)
        setTabChipState(previous, false)
        if previous._setTaskbarActive then
            previous._setTaskbarActive(false)
        end
        local outLayer = self._outLayer
        previous._page.Parent = outLayer
        self._outPage = previous._page
        outLayer.GroupTransparency = 0
        outLayer.Position = UDim2.fromOffset(0, 0)
        outLayer.Visible = true
        tween(outLayer, {
            GroupTransparency = 1,
            Position = UDim2.fromOffset(0, -10)
        }, 0.18)
        task.delay(0.18, function()
            if self._transitionGeneration == generation then
                self:_settleOut()
            end
        end)
    end
    tween(target._button, {BackgroundTransparency = 1}, 0.2)
    tween(target._stroke, {Transparency = 1}, 0.2)
    tween(target._label, {TextColor3 = Theme.OnAccent}, 0.3)
    setTabChipState(target, true)
    if target._setTaskbarActive then
        target._setTaskbarActive(true)
    end
    self:_placeIndicator(target)
    local page = target._page
    page.Position = UDim2.fromOffset(0, 0)
    page.Visible = true
    page.Parent = self._inLayer
    self._inPage = page
    slideIn(self._inLayer)
    self:_glideIcon(target)
    target._accentBar.Size = UDim2.fromOffset(3, 0)
    spring(target._accentBar, "Size", UDim2.fromOffset(3, 22), 18, 0.55)
    if self._introDone and self.Open then
        local order = 0
        for _, child in ipairs(target.List:GetChildren()) do
            if child:IsA("GuiObject") and child.Visible then
                popScale(child, order * 0.03)
                order += 1
                if order >= 8 then
                    break
                end
            end
        end
    end
    task.delay(0.32, function()
        if self._transitionGeneration == generation then
            self:_settleIn()
        end
    end)
end

function Window:_glideIcon(tab)
    local header, source = tab._headerIcon, tab._icon
    if not header or not header.Visible or not source or not self._introDone or not self.Open then
        return
    end
    local gui = self.Gui
    local scale = self.Scale.Scale
    local start = source.AbsolutePosition - gui.AbsolutePosition
    local finish = self.Content.AbsolutePosition - gui.AbsolutePosition + Vector2.new(24, 22) * scale
    local ghost = create("ImageLabel", {
        Position = UDim2.fromOffset(start.X, start.Y),
        Size = UDim2.fromOffset(source.AbsoluteSize.X, source.AbsoluteSize.Y),
        BackgroundTransparency = 1,
        Image = source.Image,
        ImageRectOffset = source.ImageRectOffset,
        ImageRectSize = source.ImageRectSize,
        ImageColor3 = Theme.OnAccent,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 50,
        Parent = gui
    })
    header.ImageTransparency = 1
    tween(ghost, {
        Position = UDim2.fromOffset(finish.X, finish.Y),
        Size = UDim2.fromOffset(20 * scale, 20 * scale),
        ImageColor3 = Theme.Accent
    }, 0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
    task.delay(0.43, function()
        header.ImageTransparency = 0
        ghost:Destroy()
    end)
end

function Window:_settleOut()
    local page = self._outPage
    if page then
        page.Parent = self.Content
        page.Visible = false
        self._outPage = nil
    end
    self._outLayer.Visible = false
end

function Window:_settleIn()
    local page = self._inPage
    if page then
        page.Parent = self.Content
        page.Position = UDim2.fromOffset(0, 0)
        self._inPage = nil
    end
    self._inLayer.Visible = false
end

function Window:_settleTransition()
    self:_settleOut()
    self:_settleIn()
end

function Window:SetKeepOnScreen(enabled)
    self.KeepOnScreen = enabled ~= false
    if self.KeepOnScreen then
        self:_clampToScreen()
    end
end

function Window:SetKeybind(keyCode)
    keyCode = parseKeyCode(keyCode)
    if not keyCode then
        return
    end
    self.Keybind = keyCode
    self._keyChipLabel.Text = getKeyName(keyCode)
end

function Window:SetTitle(text)
    self._titleLabel.Text = tostring(text)
    self._taskbarTitle.Text = tostring(text)
end

function Window:SetSubtitle(text)
    self._subtitleLabel.Text = tostring(text)
end

function Window:SetIcon(icon)
    self._customIcon = true
    applyIcon(self._logo, icon)
    applyIcon(self._taskbarLogo, icon)
end

function Window:Notify(options)
    options = normalizeOptions(options, {
        Text = "Content",
        Message = "Content",
        Image = "Icon"
    })
    local duration = options.Duration or 4
    local typeColor = NOTIFICATION_COLORS[options.Type]
    local accentColor = typeColor or Theme.Accent
    local titleColor = typeColor and options.Type ~= "Info" and accentColor or Theme.Text
    local baseTitle = options.Title or "Notification"
    local groupKey = tostring(options.Type) .. "|" .. baseTitle .. "|" .. tostring(options.Content)
    self:_onNotify(options.Type)
    local existing = self._toastGroups[groupKey]
    if existing and not existing.Dismissed then
        existing.Count += 1
        existing.TitleLabel.Text = baseTitle .. "  x" .. existing.Count
        existing.Restart()
        return existing.Handle
    end
    self._notifyOrder += 1
    local slot = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        BackgroundTransparency = 1,
        LayoutOrder = self._notifyOrder,
        Parent = self.NotifyHolder
    })
    local slider = create("Frame", {
        Position = UDim2.fromOffset(320, 0),
        Size = UDim2.new(1, 0, 0, 0),
        BackgroundTransparency = 1,
        Parent = slot
    })
    local toastShadow = createShadow(slider, 20, 1)
    local card = create("CanvasGroup", {
        Size = UDim2.new(1, 0, 0, 0),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.1,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        Parent = slider
    })
    addCorner(card, UDim.new(0, 16))
    local cardStroke = addStroke(card, Theme.Stroke)
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.5, 0.65),
            NumberSequenceKeypoint.new(1, 0.1)
        }),
        Rotation = 60,
        Parent = cardStroke
    })
    local wash = create("Frame", {
        Size = UDim2.new(0, 120, 1, 0),
        BackgroundColor3 = accentColor,
        BorderSizePixel = 0,
        Parent = card
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.84),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = wash
    })
    local shimmer = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(-0.2, 0, 0.5, 0),
        Size = UDim2.new(0, 70, 2, 0),
        Rotation = 18,
        BackgroundColor3 = Theme.Edge,
        BorderSizePixel = 0,
        ZIndex = 8,
        Parent = card
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0.72),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = shimmer
    })
    task.delay(0.3, function()
        if shimmer.Parent then
            tween(shimmer, {Position = UDim2.new(1.2, 0, 0.5, 0)}, 0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
        end
    end)
    task.delay(1.4, function()
        shimmer:Destroy()
    end)
    local contentFrame = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        Parent = card
    })
    addPadding(contentFrame, 18, 16, 14, 24)
    local accentBar = create("Frame", {
        Position = UDim2.fromOffset(0, 14),
        Size = UDim2.new(0, 3, 1, -28),
        BackgroundColor3 = accentColor,
        BorderSizePixel = 0,
        Parent = card
    })
    addCorner(accentBar, UDim.new(1, 0))
    local bubble = create("Frame", {
        Size = UDim2.fromOffset(30, 30),
        BackgroundColor3 = accentColor,
        BackgroundTransparency = 0.84,
        BorderSizePixel = 0,
        Parent = contentFrame
    })
    addCorner(bubble, UDim.new(1, 0))
    createIcon(bubble, options.Icon or NOTIFICATION_ICONS[options.Type] or "bell", accentColor, UDim2.new(0.5, -8, 0.5, 0))
    if options.Type == "Success" then
        task.delay(0.35, function()
            if bubble.Parent then
                burstSparks(bubble, accentColor)
            end
        end)
    end
    local iconShift = 40
    local titleLabel = createLabel({
        Position = UDim2.fromOffset(iconShift, 0),
        Size = UDim2.new(1, -28 - iconShift, 0, 16),
        Text = baseTitle,
        TextSize = 14,
        TextColor3 = titleColor,
        Parent = contentFrame
    })
    local closeButton = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 6, 0, -5),
        Size = UDim2.fromOffset(24, 24),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        Parent = contentFrame
    })
    local toastSymbol, toastProperty = createSymbol(closeButton, "x", "×", Theme.Muted, 13)
    closeButton.MouseEnter:Connect(function()
        tween(toastSymbol, {[toastProperty] = Theme.Text}, 0.15)
    end)
    closeButton.MouseLeave:Connect(function()
        tween(toastSymbol, {[toastProperty] = Theme.Muted}, 0.2)
    end)
    if options.Content then
        createLabel({
            Position = UDim2.fromOffset(iconShift, 21),
            Size = UDim2.new(1, -iconShift, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Text = options.Content,
            TextSize = 13,
            FontFace = Fonts.Regular,
            TextColor3 = Theme.Muted,
            TextWrapped = true,
            TextTruncate = Enum.TextTruncate.None,
            TextYAlignment = Enum.TextYAlignment.Top,
            Parent = contentFrame
        })
    end
    local progressTrack = create("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 18, 1, -8),
        Size = UDim2.new(1, -34, 0, 4),
        BackgroundColor3 = Theme.Track,
        BorderSizePixel = 0,
        Parent = card
    })
    addCorner(progressTrack, UDim.new(1, 0))
    local progressFill = create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = accentColor,
        BorderSizePixel = 0,
        Parent = progressTrack
    })
    addCorner(progressFill, UDim.new(1, 0))
    local progressHead = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(1, 0.5),
        Size = UDim2.fromOffset(8, 8),
        BackgroundColor3 = accentColor,
        BorderSizePixel = 0,
        Parent = progressFill
    })
    addCorner(progressHead, UDim.new(1, 0))
    addStroke(progressHead, accentColor, 0.65, 3)
    tween(slider, {Position = UDim2.fromOffset(0, 0)}, 0.5, Enum.EasingStyle.Quint)
    tween(card, {GroupTransparency = 0}, 0.3)
    tween(toastShadow, {ImageTransparency = 0.65}, 0.4)
    local dismissed = false
    local function fitHeight()
        local height = contentFrame.AbsoluteSize.Y
        if dismissed or height <= 0 or not slot.Parent then
            return
        end
        card.Size = UDim2.new(1, 0, 0, height)
        slider.Size = UDim2.new(1, 0, 0, height)
        tween(slot, {Size = UDim2.new(1, 0, 0, height)}, 0.25, Enum.EasingStyle.Quint)
    end
    contentFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitHeight)
    task.defer(fitHeight)
    local hovering = false
    local remaining = duration
    local progressTween
    local group = {
        Count = 1,
        TitleLabel = titleLabel,
        Dismissed = false
    }
    local function restartProgress()
        remaining = duration
        progressFill.Size = UDim2.fromScale(1, 1)
        progressTween = tween(progressFill, {Size = UDim2.fromScale(0, 1)}, duration, Enum.EasingStyle.Linear)
        if hovering and progressTween then
            progressTween:Pause()
        end
    end
    local function dismiss()
        if dismissed then
            return
        end
        dismissed = true
        group.Dismissed = true
        if self._toastGroups[groupKey] == group then
            self._toastGroups[groupKey] = nil
        end
        for index, toast in ipairs(self._toasts) do
            if toast == dismiss then
                table.remove(self._toasts, index)
                break
            end
        end
        tween(slider, {Position = UDim2.fromOffset(320, 0)}, 0.3, Enum.EasingStyle.Quint)
        tween(card, {GroupTransparency = 1}, 0.2)
        tween(cardStroke, {Transparency = 1}, 0.15)
        tween(toastShadow, {ImageTransparency = 1}, 0.2)
        task.delay(0.22, function()
            slot.ClipsDescendants = true
            tween(slot, {Size = UDim2.new(1, 0, 0, -4)}, 0.22, Enum.EasingStyle.Quint)
            task.delay(0.24, function()
                slot:Destroy()
            end)
        end)
    end
    group.Restart = restartProgress
    group.Handle = {
        Dismiss = dismiss
    }
    self._toastGroups[groupKey] = group
    restartProgress()
    card.MouseEnter:Connect(function()
        hovering = true
        if progressTween then
            progressTween:Pause()
        end
    end)
    card.MouseLeave:Connect(function()
        hovering = false
        if progressTween then
            progressTween:Play()
        end
    end)
    task.spawn(function()
        while not dismissed do
            local elapsed = task.wait(0.1)
            if not hovering then
                remaining -= type(elapsed) == "number" and elapsed or 0.1
            end
            if remaining <= 0 then
                dismiss()
            end
        end
    end)
    closeButton.MouseButton1Click:Connect(dismiss)
    table.insert(self._toasts, dismiss)
    while rawlen(self._toasts) > self.MaxNotifications do
        local oldest = table.remove(self._toasts, 1)
        oldest()
    end
    return group.Handle
end

function Window:Destroy()
    if self._destroyed then
        return
    end
    self._destroyed = true
    if self._registry and self._registry[self._instanceKey] == self then
        self._registry[self._instanceKey] = nil
    end
    self:_pruneLoops()
    self._bgToken = (self._bgToken or 0) + 1
    self:_clearBackgroundImage()
    self:SetCloudCursor(false)
    if self._blur then
        local blur = self._blur
        tween(blur, {Size = 0}, 0.25)
        task.delay(0.3, function()
            blur:Destroy()
        end)
    end
    if self._backdrop then
        tween(self._backdrop, {BackgroundTransparency = 1}, 0.2)
    end
    for index, window in ipairs(Library.Windows) do
        if window == self then
            table.remove(Library.Windows, index)
            break
        end
    end
    for _, connection in ipairs(self._connections) do
        connection:Disconnect()
    end
    self._connections = {}
    for flagName, flag in pairs(self.Flags) do
        if Library.Flags[flagName] == flag then
            Library.Flags[flagName] = nil
        end
    end
    self.Flags = {}
    tween(self.Scale, {Scale = 0.9}, 0.2)
    tween(self.Shell, {Size = UDim2.new(1, 0, 0, SHUTTER_LINE), GroupTransparency = 1}, 0.2)
    tween(self.BodyStroke, {Transparency = 1}, 0.12)
    tween(self.Shadow, {ImageTransparency = 1}, 0.2)
    tween(self._taskbarBar, {GroupTransparency = 1}, 0.2)
    task.delay(0.22, function()
        self.Gui:Destroy()
    end)
end

return Library
