local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local Library = {}
Library.Flags = {}
Library.Windows = {}

local buttonClicks = setmetatable({}, {__mode = "k"})
local buttonRightClicks = setmetatable({}, {__mode = "k"})
local buttonPresses = setmetatable({}, {__mode = "k"})
local buttonHovers = setmetatable({}, {__mode = "k"})
local nativeClickTimes = setmetatable({}, {__mode = "k"})
local lastNativeHoverAt = 0

local function bindClick(button, fn)
    buttonClicks[button] = fn
    button.MouseButton1Click:Connect(function()
        nativeClickTimes[button] = os.clock()
        fn()
    end)
end

local function bindRightClick(button, fn)
    buttonRightClicks[button] = fn
    button.MouseButton2Click:Connect(fn)
end

local function bindPress(button, fn)
    buttonPresses[button] = fn
    button.InputBegan:Connect(fn)
end

local function bindHover(button, onEnter, onLeave)
    buttonHovers[button] = {Enter = onEnter, Leave = onLeave}
    if onEnter then
        button.MouseEnter:Connect(function()
            lastNativeHoverAt = os.clock()
            onEnter()
        end)
    end
    if onLeave then
        button.MouseLeave:Connect(function()
            lastNativeHoverAt = os.clock()
            onLeave()
        end)
    end
end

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

local function safeRefreshHUD(targetWindow)
    if type(targetWindow) == "table" and not targetWindow._destroyed and type(targetWindow.RefreshFeatureHUD) == "function" then
        targetWindow:RefreshFeatureHUD()
    end
end

local attachElementMethods

local function registerElement(tab, options, api, frame, elementType, callbackKey)
    api._type = elementType
    api._frame = frame
    api._listeners = api._listeners or {}
    local window = tab and tab.Window
    if window and api._window == nil then
        api._window = window
    end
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
            if api._hudEntry and window._hudEntries then
                local hIdx = table.find(window._hudEntries, api._hudEntry)
                if hIdx then
                    table.remove(window._hudEntries, hIdx)
                    safeRefreshHUD(window)
                end
            end
            if api._glassEntry and window._glassCards then
                local idx = table.find(window._glassCards, api._glassEntry)
                if idx then
                    table.remove(window._glassCards, idx)
                end
            end
        end
        if frame then
            frame:Destroy()
        end
    end
    if frame then
        attachElementMethods(api, frame, options)
        if window and options.Tooltip then
            window:_bindTooltip(frame, options.Tooltip)
        end
    end
    return api
end

local function rgb(red, green, blue)
    return Color3.fromRGB(red, green, blue)
end

local Theme = {
    Background = rgb(242, 244, 248),
    Card = rgb(252, 253, 255),
    CardShade = rgb(236, 239, 245),
    AccentSoft = rgb(198, 202, 212),
    Blush = rgb(222, 206, 212),
    Surface = rgb(232, 235, 242),
    Track = rgb(202, 206, 214),
    Stroke = rgb(212, 216, 224),
    StrokeHover = rgb(86, 90, 102),
    Accent = rgb(36, 36, 42),
    AccentText = rgb(20, 22, 28),
    OnAccent = rgb(252, 253, 255),
    Text = rgb(18, 20, 26),
    Muted = rgb(100, 104, 116),
    Glow = rgb(220, 224, 234),
    Cloud = rgb(255, 255, 255),
    Shadow = rgb(12, 14, 20),
    SkyTop = rgb(252, 253, 255),
    SkyMiddle = rgb(238, 241, 247),
    SkyBottom = rgb(222, 227, 236),
    GlassTint = rgb(248, 250, 254),
    GlassEdgeTop = rgb(255, 255, 255),
    GlassEdgeBottom = rgb(196, 202, 214),
    Warning = rgb(146, 112, 62),
    Success = rgb(52, 122, 86),
    Error = rgb(172, 54, 68)
}

local ACCENT_PRESETS = {
    ["Obsidian"] = rgb(36, 36, 42),
    ["Ash Frost"] = rgb(86, 88, 98),
    ["Chrome Silver"] = rgb(126, 130, 142),
    ["Crimson Ink"] = rgb(154, 48, 60),
    ["Bone Ivory"] = rgb(108, 102, 94),
    ["Void Noir"] = rgb(18, 18, 22)
}

Library.Theme = Theme
Library.ThemeName = "FrostNoir"
Library.Assets = {
    Shadow = "rbxassetid://6014261993",
    Glow = "rbxassetid://8992230677",
    Logo = "rbxassetid://105360479023346",
    Grip = "rbxassetid://120997033468887"
}

local Assets = Library.Assets
local iconLibrary
local ICON_SOURCE_URL = "https://raw.githubusercontent.com/Footagesus/Icons/refs/heads/main/lucide/dist/Icons.lua"

local ICON_ALIASES = {
    ["x-circle"] = "circle-x",
    ["check-circle"] = "circle-check",
    ["alert-triangle"] = "triangle-alert",
    ["alert-circle"] = "circle-alert",
    ["home"] = "house"
}

Library.CacheFolder = "FrostGlassCache"

local function canUseFiles()
    return type(isfile) == "function" and type(readfile) == "function" and type(writefile) == "function"
end

local function canMakeCustomAssets()
    return type(writefile) == "function" and type(isfile) == "function" and typeof(getcustomasset) == "function"
end

local function ensureCacheFolder()
    pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(Library.CacheFolder) then
            makefolder(Library.CacheFolder)
        end
    end)
end

local function formatBytes(bytes)
    if bytes < 1024 then
        return string.format("%d B", bytes)
    elseif bytes < 1048576 then
        return string.format("%.1f KB", bytes / 1024)
    end
    return string.format("%.2f MB", bytes / 1048576)
end

local function isMediaCacheFile(fileName)
    return string.sub(fileName, 1, 3) == "bg_" or string.sub(fileName, 1, 4) == "gif_"
end

local function getMediaCacheStats()
    local fileCount = 0
    local totalBytes = 0
    if type(listfiles) ~= "function" or type(isfolder) ~= "function" or not isfolder(Library.CacheFolder) then
        return 0, 0
    end
    pcall(function()
        for _, path in ipairs(listfiles(Library.CacheFolder)) do
            local name = path:match("([^/\\]+)$") or ""
            if isMediaCacheFile(name) then
                fileCount += 1
                if type(readfile) == "function" then
                    local ok, content = pcall(readfile, path)
                    if ok and type(content) == "string" then
                        totalBytes += string.len(content)
                    end
                end
            end
        end
    end)
    return fileCount, totalBytes
end

local function clearMediaCache()
    if type(listfiles) ~= "function" or type(delfile) ~= "function" then
        return false, "file delete API unavailable"
    end
    if type(isfolder) ~= "function" or not isfolder(Library.CacheFolder) then
        return true, 0, 0
    end
    local deleted = 0
    local freed = 0
    pcall(function()
        for _, path in ipairs(listfiles(Library.CacheFolder)) do
            local name = path:match("([^/\\]+)$") or ""
            if isMediaCacheFile(name) then
                if type(readfile) == "function" then
                    local ok, content = pcall(readfile, path)
                    if ok and type(content) == "string" then
                        freed += string.len(content)
                    end
                end
                if pcall(delfile, path) then
                    deleted += 1
                end
            end
        end
    end)
    return true, deleted, freed
end

function Library:GetMediaCacheStats()
    return getMediaCacheStats()
end

function Library:ClearMediaCache()
    return clearMediaCache()
end

local function simpleHash(str)
    local h = 5381
    for i = 1, string.len(str) do
        h = (h * 33 + string.byte(str, i)) % 2147483647
    end
    return string.format("%08x", h)
end

local crcTable
local function getCrcTable()
    if crcTable then
        return crcTable
    end
    crcTable = {}
    for index = 0, 255 do
        local c = index
        for _ = 1, 8 do
            if bit32.band(c, 1) == 1 then
                c = bit32.bxor(0xEDB88320, bit32.rshift(c, 1))
            else
                c = bit32.rshift(c, 1)
            end
        end
        crcTable[index] = c
    end
    return crcTable
end

local function crc32(data)
    local tbl = getCrcTable()
    local crc = 0xFFFFFFFF
    local len = string.len(data)
    for index = 1, len do
        crc = bit32.bxor(tbl[bit32.band(bit32.bxor(crc, string.byte(data, index)), 0xFF)], bit32.rshift(crc, 8))
    end
    return bit32.bxor(crc, 0xFFFFFFFF)
end

local function adler32(data)
    local s1 = 1
    local s2 = 0
    local len = string.len(data)
    for index = 1, len do
        s1 = (s1 + string.byte(data, index)) % 65521
        s2 = (s2 + s1) % 65521
    end
    return s2 * 65536 + s1
end

local function encodePng(width, height, rawPixels)
    local signature = string.char(137, 80, 78, 71, 13, 10, 26, 10)
    local function makeChunk(chunkType, data)
        local body = chunkType .. data
        return string.pack(">I4", string.len(data)) .. body .. string.pack(">I4", crc32(body))
    end
    local ihdr = string.pack(">I4I4BBBBB", width, height, 8, 6, 0, 0, 0)
    local blocks = {string.char(0x78, 0x01)}
    local totalLen = string.len(rawPixels)
    local offset = 1
    while offset <= totalLen do
        local chunkEnd = math.min(offset + 65534, totalLen)
        local slice = string.sub(rawPixels, offset, chunkEnd)
        local len = string.len(slice)
        local isFinal = chunkEnd >= totalLen and 1 or 0
        table.insert(blocks, string.pack("<BI2I2", isFinal, len, bit32.bxor(len, 0xFFFF)))
        table.insert(blocks, slice)
        offset = chunkEnd + 1
    end
    table.insert(blocks, string.pack(">I4", adler32(rawPixels)))
    return signature .. makeChunk("IHDR", ihdr) .. makeChunk("IDAT", table.concat(blocks)) .. makeChunk("IEND", "")
end

local function hash2D(ix, iy, seed)
    local v = math.sin(ix * 12.9898 + iy * 78.233 + seed * 37.719) * 43758.5453
    return v - math.floor(v)
end

local glassGrainAsset
local function getGlassNoiseTexture()
    if glassGrainAsset ~= nil then
        return glassGrainAsset or nil
    end
    if not canMakeCustomAssets() then
        glassGrainAsset = false
        return nil
    end
    local path = Library.CacheFolder .. "/frost_grain_v3.png"
    local asset = nil
    pcall(function()
        ensureCacheFolder()
        if not isfile(path) then
            local size = 64
            local rows = table.create(64, "")
            local zeroByte = string.char(0)
            for y = 0, size - 1 do
                local line = table.create(size + 1, "")
                line[1] = zeroByte
                for x = 0, size - 1 do
                    local n = hash2D(x, y, 251)
                    local tone = math.floor(214 + n * 41 + 0.5)
                    line[x + 2] = string.char(tone, tone, tone, math.floor((0.2 + n * 0.8) * 32 + 0.5))
                end
                rows[y + 1] = table.concat(line)
            end
            writefile(path, encodePng(size, size, table.concat(rows)))
        end
        asset = getcustomasset(path)
    end)
    glassGrainAsset = asset or false
    return asset
end

local function readU16LE(data, pos)
    local a, b = string.byte(data, pos, pos + 1)
    if not a or not b then
        return 0
    end
    return a + b * 256
end

local function decodeGifLzw(minCodeSize, compressed)
    local clearCode = bit32.lshift(1, minCodeSize)
    local eoiCode = clearCode + 1
    local codeSize = minCodeSize + 1
    local maxCode = bit32.lshift(1, codeSize)
    local nextCode = eoiCode + 1
    local dataLen = string.len(compressed)
    local bytePos = 1
    local bitBuf = 0
    local bitCount = 0
    local prefix = table.create(4096, 0)
    local suffix = table.create(4096, 0)
    local firstByte = table.create(4096, 0)
    local stack = table.create(4096, 0)
    local output = {}
    local outIdx = 0
    for i = 0, clearCode - 1 do
        prefix[i] = -1
        suffix[i] = i
        firstByte[i] = i
    end
    local function readCode()
        while bitCount < codeSize do
            if bytePos > dataLen then
                return nil
            end
            bitBuf = bit32.bor(bitBuf, bit32.lshift(string.byte(compressed, bytePos), bitCount))
            bitCount += 8
            bytePos += 1
        end
        local code = bit32.band(bitBuf, bit32.lshift(1, codeSize) - 1)
        bitBuf = bit32.rshift(bitBuf, codeSize)
        bitCount -= codeSize
        return code
    end
    local prevCode = -1
    while true do
        local code = readCode()
        if not code or code == eoiCode then
            break
        end
        if code == clearCode then
            codeSize = minCodeSize + 1
            maxCode = bit32.lshift(1, codeSize)
            nextCode = eoiCode + 1
            prevCode = -1
            continue
        end
        if prevCode == -1 then
            outIdx += 1
            output[outIdx] = suffix[code] or 0
            prevCode = code
            continue
        end
        local top = 0
        local cur = code
        if code == nextCode then
            if nextCode >= 4096 then
                break
            end
            top += 1
            stack[top] = firstByte[prevCode] or 0
            cur = prevCode
        elseif code > nextCode then
            break
        end
        while cur >= 0 and top < 4096 do
            top += 1
            stack[top] = suffix[cur] or 0
            cur = prefix[cur]
            if not cur then
                break
            end
        end
        local first = stack[top] or 0
        for i = top, 1, -1 do
            outIdx += 1
            output[outIdx] = stack[i]
        end
        if nextCode < 4096 then
            prefix[nextCode] = prevCode
            suffix[nextCode] = first
            firstByte[nextCode] = firstByte[prevCode] or first
            nextCode += 1
            if nextCode >= maxCode and codeSize < 12 then
                codeSize += 1
                maxCode = bit32.lshift(1, codeSize)
            end
        end
        prevCode = code
    end
    return output
end

local function decodeGifToFrames(rawData, cacheKey, isCancelled)
    local totalLen = string.len(rawData)
    if totalLen < 14 then
        return nil, "GIF data too short"
    end
    local sig = string.sub(rawData, 1, 6)
    if sig ~= "GIF87a" and sig ~= "GIF89a" then
        return nil, "Invalid GIF header"
    end
    local canvasW = readU16LE(rawData, 7)
    local canvasH = readU16LE(rawData, 9)
    if canvasW <= 0 or canvasH <= 0 or canvasW > 4096 or canvasH > 4096 then
        return nil, "Invalid GIF dimensions"
    end
    local packed = string.byte(rawData, 11)
    local gctFlag = bit32.band(packed, 0x80) ~= 0
    local gctCount = bit32.lshift(1, bit32.band(packed, 0x07) + 1)
    local pos = 14
    local gct = {}
    if gctFlag then
        for i = 0, gctCount - 1 do
            local r, g, b = string.byte(rawData, pos, pos + 2)
            gct[i] = {r or 0, g or 0, b or 0}
            pos += 3
        end
    end
    local scale = math.min(1, 360 / canvasW, 260 / canvasH)
    local outW = math.max(1, math.floor(canvasW * scale + 0.5))
    local outH = math.max(1, math.floor(canvasH * scale + 0.5))
    local xMap = table.create(outW, 0)
    local yMap = table.create(outH, 0)
    for ox = 0, outW - 1 do
        xMap[ox + 1] = math.min(canvasW - 1, math.floor((ox + 0.5) / scale))
    end
    for oy = 0, outH - 1 do
        yMap[oy + 1] = math.min(canvasH - 1, math.floor((oy + 0.5) / scale)) * canvasW
    end
    local pixelCount = canvasW * canvasH
    local canvasR = table.create(pixelCount, 0)
    local canvasG = table.create(pixelCount, 0)
    local canvasB = table.create(pixelCount, 0)
    local canvasA = table.create(pixelCount, 0)
    local frames = {}
    local disposal = 0
    local delaySec = 0.08
    local transFlag = false
    local transIdx = -1
    local zeroByte = string.char(0)
    local frameIndex = 0
    local interlaceStarts = {0, 4, 2, 1}
    local interlaceSteps = {8, 8, 4, 2}
    local function readSubBlocks()
        local chunks = {}
        while pos <= totalLen do
            local blockSize = string.byte(rawData, pos)
            pos += 1
            if not blockSize or blockSize == 0 then
                break
            end
            table.insert(chunks, string.sub(rawData, pos, pos + blockSize - 1))
            pos += blockSize
        end
        return table.concat(chunks)
    end
    while pos <= totalLen and frameIndex < 60 do
        if isCancelled and isCancelled() then
            return nil, "Cancelled"
        end
        local intro = string.byte(rawData, pos)
        pos += 1
        if not intro or intro == 0x3B then
            break
        elseif intro == 0x21 then
            local extLabel = string.byte(rawData, pos)
            pos += 1
            if extLabel == 0xF9 then
                local blkSize = string.byte(rawData, pos) or 0
                pos += 1
                if blkSize >= 4 then
                    local gcePacked = string.byte(rawData, pos) or 0
                    disposal = bit32.band(bit32.rshift(gcePacked, 2), 0x07)
                    transFlag = bit32.band(gcePacked, 0x01) ~= 0
                    local dCs = readU16LE(rawData, pos + 1)
                    delaySec = dCs > 1 and (dCs / 100) or 0.08
                    transIdx = string.byte(rawData, pos + 3) or -1
                end
                pos += blkSize
                readSubBlocks()
            else
                readSubBlocks()
            end
        elseif intro == 0x2C then
            if pos + 8 > totalLen then
                break
            end
            local imgX = readU16LE(rawData, pos)
            local imgY = readU16LE(rawData, pos + 2)
            local imgW = readU16LE(rawData, pos + 4)
            local imgH = readU16LE(rawData, pos + 6)
            local imgPacked = string.byte(rawData, pos + 8) or 0
            pos += 9
            local palette = gct
            if bit32.band(imgPacked, 0x80) ~= 0 then
                palette = {}
                local lctCount = bit32.lshift(1, bit32.band(imgPacked, 0x07) + 1)
                for i = 0, lctCount - 1 do
                    local r, g, b = string.byte(rawData, pos, pos + 2)
                    palette[i] = {r or 0, g or 0, b or 0}
                    pos += 3
                end
            end
            local interlaced = bit32.band(imgPacked, 0x40) ~= 0
            local minCodeSize = string.byte(rawData, pos) or 8
            pos += 1
            local compressed = readSubBlocks()
            if imgW > 0 and imgH > 0 and minCodeSize >= 1 and minCodeSize <= 11 then
                local prevR
                local prevG
                local prevB
                local prevA
                if disposal == 3 then
                    prevR = table.clone(canvasR)
                    prevG = table.clone(canvasG)
                    prevB = table.clone(canvasB)
                    prevA = table.clone(canvasA)
                end
                local indices = decodeGifLzw(minCodeSize, compressed)
                local srcIdx = 1
                local function writeRow(dy)
                    local cy = imgY + dy
                    if cy < 0 or cy >= canvasH then
                        srcIdx += imgW
                        return
                    end
                    local rowBase = cy * canvasW
                    for dx = 0, imgW - 1 do
                        local ci = indices[srcIdx]
                        srcIdx += 1
                        if ci ~= nil and not (transFlag and ci == transIdx) then
                            local cx = imgX + dx
                            if cx >= 0 and cx < canvasW then
                                local c = palette[ci]
                                if c then
                                    local p = rowBase + cx + 1
                                    canvasR[p] = c[1]
                                    canvasG[p] = c[2]
                                    canvasB[p] = c[3]
                                    canvasA[p] = 255
                                end
                            end
                        end
                    end
                end
                if interlaced then
                    for pass = 1, 4 do
                        local y = interlaceStarts[pass]
                        while y < imgH do
                            writeRow(y)
                            y += interlaceSteps[pass]
                        end
                    end
                else
                    for y = 0, imgH - 1 do
                        writeRow(y)
                    end
                end
                frameIndex += 1
                local framePath = Library.CacheFolder .. "/gif_" .. cacheKey .. "_" .. frameIndex .. ".png"
                if not isfile(framePath) then
                    local rows = table.create(outH, "")
                    for oy = 1, outH do
                        local yBase = yMap[oy]
                        local line = table.create(outW + 1, "")
                        line[1] = zeroByte
                        for ox = 1, outW do
                            local p = yBase + xMap[ox] + 1
                            line[ox + 1] = string.char(canvasR[p], canvasG[p], canvasB[p], canvasA[p])
                        end
                        rows[oy] = table.concat(line)
                    end
                    writefile(framePath, encodePng(outW, outH, table.concat(rows)))
                end
                local okAsset, asset = pcall(getcustomasset, framePath)
                if okAsset and asset then
                    table.insert(frames, {Asset = asset, Delay = delaySec})
                end
                if disposal == 2 then
                    for dy = 0, imgH - 1 do
                        local cy = imgY + dy
                        if cy >= 0 and cy < canvasH then
                            local rowBase = cy * canvasW
                            for dx = 0, imgW - 1 do
                                local cx = imgX + dx
                                if cx >= 0 and cx < canvasW then
                                    local p = rowBase + cx + 1
                                    canvasR[p] = 0
                                    canvasG[p] = 0
                                    canvasB[p] = 0
                                    canvasA[p] = 0
                                end
                            end
                        end
                    end
                elseif disposal == 3 and prevR then
                    canvasR = prevR
                    canvasG = prevG
                    canvasB = prevB
                    canvasA = prevA
                end
                disposal = 0
                delaySec = 0.08
                transFlag = false
                transIdx = -1
                if frameIndex % 2 == 0 then
                    task.wait()
                end
            end
        end
    end
    if rawlen(frames) == 0 then
        return nil, "No GIF frames decoded"
    end
    return frames
end

local function fetchUrlBytes(url)
    local ok, data = pcall(function()
        return game:HttpGet(url)
    end)
    if ok and type(data) == "string" and string.len(data) > 16 then
        return data
    end
    local reqFn = request or http_request or (syn and syn.request) or (http and http.request)
    if type(reqFn) == "function" then
        local okReq, res = pcall(reqFn, {
            Url = url,
            Method = "GET",
            Headers = {["User-Agent"] = "Mozilla/5.0"}
        })
        if okReq and type(res) == "table" then
            local body = res.Body or res.body
            if type(body) == "string" and string.len(body) > 16 then
                return body
            end
        end
    end
    return nil, "Download failed"
end

local function detectImageFormat(bytes)
    if string.sub(bytes, 1, 6) == "GIF87a" or string.sub(bytes, 1, 6) == "GIF89a" then
        return "gif"
    end
    if string.sub(bytes, 1, 4) == string.char(137, 80, 78, 71) then
        return "png"
    end
    if string.sub(bytes, 1, 3) == string.char(255, 216, 255) then
        return "jpg"
    end
    if string.sub(bytes, 1, 4) == "RIFF" and string.sub(bytes, 9, 12) == "WEBP" then
        return "webp"
    end
    return nil
end

local function resolveBackgroundMedia(source, isCancelled)
    source = tostring(source or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if source == "" then
        return nil, "Empty URL or Asset ID"
    end
    if string.match(source, "^%d+$") then
        return {Kind = "Image", Asset = "rbxassetid://" .. source}
    end
    if source:find("^rbxassetid://") or source:find("^rbxasset://") then
        return {Kind = "Image", Asset = source}
    end
    if not canMakeCustomAssets() then
        return nil, "URL/GIF decoding needs writefile & getcustomasset"
    end
    if not source:find("^https?://") then
        if isfile(source) then
            local okRead, data = pcall(readfile, source)
            if okRead and type(data) == "string" then
                local fmt = detectImageFormat(data)
                ensureCacheFolder()
                if fmt == "gif" then
                    local frames, err = decodeGifToFrames(data, simpleHash(source), isCancelled)
                    if frames then
                        return {Kind = "Gif", Frames = frames}
                    end
                    return nil, err
                end
                local okAsset, asset = pcall(getcustomasset, source)
                if okAsset and asset then
                    return {Kind = "Image", Asset = asset}
                end
            end
        end
        return nil, "Enter a valid URL, GIF link, or Roblox asset ID"
    end
    local bytes, err = fetchUrlBytes(source)
    if not bytes then
        return nil, err
    end
    local fmt = detectImageFormat(bytes)
    if not fmt then
        return nil, "URL did not return a PNG, JPG, WebP, or GIF"
    end
    ensureCacheFolder()
    local key = simpleHash(source)
    if fmt == "gif" then
        local frames, decErr = decodeGifToFrames(bytes, key, isCancelled)
        if not frames then
            return nil, decErr
        end
        return {Kind = "Gif", Frames = frames}
    end
    local filePath = Library.CacheFolder .. "/bg_" .. key .. "." .. fmt
    if not pcall(writefile, filePath, bytes) then
        return nil, "Could not cache background image"
    end
    local okAsset, asset = pcall(getcustomasset, filePath)
    if not okAsset or not asset then
        return nil, "getcustomasset failed for image"
    end
    return {Kind = "Image", Asset = asset}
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
                    ensureCacheFolder()
                    writefile(getIconCachePath(), source)
                end)
            end
        else
            failure = source
        end
        if not result then
            warn("[FrostGlass] lucide icons unavailable: " .. tostring(failure))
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
    if not canMakeCustomAssets() then
        return false
    end
    local familyName = options.Name or "CustomFont"
    local weights = options.Weights or FONT_SOURCES[familyName]
    if type(weights) ~= "table" then
        return false
    end
    local folder = options.Folder or "FrostGlassFonts"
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
            end
        end
    end
    if rawlen(faces) == 0 then
        return false
    end
    local manifestPath = folder .. "/" .. familyName .. ".json"
    if not pcall(function()
        writefile(manifestPath, HttpService:JSONEncode({name = familyName, faces = faces}))
    end) then
        return false
    end
    local manifestAsset = getcustomasset(manifestPath)
    local function pickFace(wn, fb)
        local wi = FONT_WEIGHTS[wn]
        if wi and weights[wn] then
            return Font.new(manifestAsset, wi[2])
        end
        return fb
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
    iconName = ICON_ALIASES[iconName] or iconName
    local icons = getIconLibrary()
    if not icons then
        return nil
    end
    local entry = icons.Icons and icons.Icons[iconName] or icons[iconName]
    if type(entry) == "table" then
        local image = type(entry.Image) == "number" and ("rbxassetid://" .. tostring(entry.Image)) or entry.Image
        return icons.Spritesheets and icons.Spritesheets[tostring(image)] or image, entry.ImageRectPosition, entry.ImageRectSize
    elseif type(entry) == "string" then
        return entry
    end
    warn("[FrostGlass] unknown lucide icon: " .. iconName)
    return nil
end

local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
Library.Touch = isTouch

local ROW_HEIGHT = isTouch and 54 or 48
local ROW_HEIGHT_WITH_DESC = isTouch and 70 or 64
local OPTION_HEIGHT = isTouch and 40 or 34
local CHIP_HEIGHT = isTouch and 34 or 28
local CARD_RADIUS = 15
local CHIP_RADIUS = 10
local BODY_RADIUS = 24
local TASKBAR_HEIGHT = 50

local tweenInfoCache = {}
local function tween(instance, properties, duration, easingStyle, easingDirection)
    duration = duration or 0.26
    if duration <= 0 then
        for property, value in pairs(properties) do
            instance[property] = value
        end
        return nil
    end
    easingStyle = easingStyle or Enum.EasingStyle.Quint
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
    local info = byStyle[easingDirection]
    if not info then
        info = TweenInfo.new(duration, easingStyle, easingDirection)
        byStyle[easingDirection] = info
    end
    local activeTween = TweenService:Create(instance, info, properties)
    activeTween:Play()
    return activeTween
end

local function lerpNum(a, b, t)
    return a + (b - a) * t
end

local function segT(elapsed, startTime, duration)
    return math.clamp((elapsed - startTime) / duration, 0, 1)
end

local function easeOutQuad(t)
    local f = 1 - t
    return 1 - f * f
end

local function easeOutCubic(t)
    local f = 1 - t
    return 1 - f * f * f
end

local function easeInOutCubic(t)
    if t < 0.5 then
        return 4 * t * t * t
    end
    local f = -2 * t + 2
    return 1 - (f * f * f) / 2
end

local function easeInOutQuart(t)
    if t < 0.5 then
        return 8 * t * t * t * t
    end
    local f = -2 * t + 2
    return 1 - (f * f * f * f) / 2
end

local function easeInOutQuint(t)
    if t < 0.5 then
        return 16 * t * t * t * t * t
    end
    local f = -2 * t + 2
    return 1 - (f * f * f * f * f) / 2
end

local effectsEnabled = true
local loopEntries = {}
local sparkleHolders = {}
local screenEffectsEnabled = true
Library.Effects = true
Library.ScreenEffects = true

function Library:SetScreenEffects(enabled)
    screenEffectsEnabled = enabled ~= false
    Library.ScreenEffects = screenEffectsEnabled
    for _, w in ipairs(Library.Windows) do
        w:_updateBackdrop()
    end
end

function Library:SetCloudCursor(enabled)
    for _, w in ipairs(Library.Windows) do
        w:SetCloudCursor(enabled)
    end
end

function Library:SetCollapseEnabled(enabled)
    for _, w in ipairs(Library.Windows) do
        w:SetCollapseEnabled(enabled)
    end
end

function Library:SetCursorEverywhere(enabled)
    for _, w in ipairs(Library.Windows) do
        w:SetCursorEverywhere(enabled)
    end
end

function Library:SetCursorStyle(style)
    for _, w in ipairs(Library.Windows) do
        w:SetCursorStyle(style)
    end
end

function Library:SetEffects(enabled)
    enabled = enabled ~= false
    effectsEnabled = enabled
    Library.Effects = enabled
    for _, sp in ipairs(sparkleHolders) do
        if sp.Parent then
            sp.Visible = enabled
        end
    end
    for _, w in ipairs(Library.Windows) do
        w:_syncLoops()
        if w._syncEffectSettings then
            w:_syncEffectSettings(enabled)
        end
    end
end

local function loopTween(instance, properties, duration)
    local activeTween = TweenService:Create(instance, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), properties)
    table.insert(loopEntries, {Tween = activeTween, Instance = instance, Active = effectsEnabled})
    if effectsEnabled then
        activeTween:Play()
    end
    return activeTween
end

Library.Sounds = {}
Library.SoundsEnabled = true
Library.SoundVolume = 0.44

function Library:SetSounds(map)
    Library.Sounds = type(map) == "table" and map or {}
end

function Library:SetSoundEnabled(enabled)
    Library.SoundsEnabled = enabled ~= false
end

function Library:SetSoundVolume(volume)
    Library.SoundVolume = math.clamp(tonumber(volume) or 0.44, 0, 1)
end

local SOUND_RATE = 44100
local SOUND_SPECS = {
    Click = {
        {0, 0.018, 190, 108, 0.42, 165, "thump"},
        {0, 0.011, 2100, 1250, 0.24, 240, "click"},
        {0, 0.032, 640, 620, 0.14, 92, "glass"}
    },
    ToggleOn = {
        {0, 0.045, 138, 86, 0.36, 62, "thump"},
        {0, 0.012, 1750, 1180, 0.16, 220, "click"},
        {0.008, 0.09, 392, 394, 0.24, 24, "tone"},
        {0.042, 0.14, 587, 589, 0.26, 17, "glass"}
    },
    ToggleOff = {
        {0, 0.04, 124, 78, 0.34, 68, "thump"},
        {0, 0.011, 1380, 920, 0.14, 230, "click"},
        {0.004, 0.075, 440, 428, 0.2, 28, "tone"},
        {0.036, 0.11, 294, 286, 0.22, 22, "tone"}
    },
    Open = {
        {0, 0.26, 0, 0, 0.2, 7.5, "silk"},
        {0, 0.14, 102, 64, 0.36, 22, "thump"},
        {0.018, 0.28, 220, 221, 0.2, 9.5, "tone"},
        {0.045, 0.28, 330, 331, 0.18, 9.8, "tone"},
        {0.078, 0.3, 494, 495, 0.14, 9.2, "glass"}
    },
    Close = {
        {0, 0.2, 0, 0, 0.18, 10, "silk"},
        {0, 0.14, 330, 322, 0.16, 16, "tone"},
        {0.032, 0.18, 220, 212, 0.2, 14, "tone"},
        {0.05, 0.13, 108, 68, 0.28, 24, "thump"}
    },
    SettingsOpen = {
        {0, 0.24, 0, 0, 0.22, 8, "silk"},
        {0, 0.1, 118, 76, 0.24, 26, "thump"},
        {0.02, 0.24, 294, 295, 0.18, 11, "tone"},
        {0.056, 0.26, 440, 442, 0.18, 10.5, "glass"},
        {0.092, 0.26, 659, 661, 0.12, 10.2, "glass"}
    },
    SettingsClose = {
        {0, 0.18, 0, 0, 0.18, 11, "silk"},
        {0, 0.14, 440, 430, 0.14, 16, "glass"},
        {0.036, 0.16, 294, 286, 0.16, 15, "tone"},
        {0.064, 0.15, 196, 188, 0.18, 16, "tone"}
    },
    Notify = {
        {0, 0.05, 114, 82, 0.26, 54, "thump"},
        {0, 0.22, 784, 785, 0.24, 13, "glass"},
        {0.058, 0.26, 587, 588, 0.2, 11, "glass"},
        {0.058, 0.18, 294, 294, 0.1, 15, "tone"}
    },
    Success = {
        {0, 0.055, 126, 84, 0.3, 52, "thump"},
        {0, 0.16, 523, 524, 0.24, 15, "glass"},
        {0.068, 0.28, 784, 785, 0.26, 10.5, "glass"},
        {0.068, 0.2, 392, 392, 0.1, 14, "tone"}
    },
    Error = {
        {0, 0.09, 142, 92, 0.38, 32, "thump"},
        {0, 0.1, 185, 178, 0.2, 24, "tone"},
        {0.088, 0.13, 114, 74, 0.42, 24, "thump"},
        {0.088, 0.14, 146, 138, 0.22, 18, "tone"}
    },
    Tab = {
        {0, 0.024, 162, 102, 0.34, 125, "thump"},
        {0, 0.011, 1480, 960, 0.18, 235, "click"},
        {0, 0.052, 490, 480, 0.14, 58, "glass"}
    },
    Whoosh = {
        {0, 0.34, 0, 0, 0.28, 6.2, "silk"},
        {0.02, 0.15, 112, 70, 0.18, 18, "thump"}
    },
    Pop = {
        {0, 0.028, 240, 122, 0.34, 112, "thump"},
        {0, 0.01, 1620, 1100, 0.14, 245, "click"},
        {0, 0.036, 520, 505, 0.12, 74, "glass"}
    },
    Tick = {
        {0, 0.012, 1680, 1020, 0.32, 290, "tick"},
        {0, 0.014, 215, 135, 0.2, 185, "thump"}
    },
    Poof = {
        {0, 0.18, 0, 0, 0.24, 12, "silk"},
        {0, 0.06, 148, 82, 0.26, 42, "thump"}
    },
    PopUp = {
        {0, 0.08, 0, 0, 0.18, 24, "silk"},
        {0, 0.038, 146, 94, 0.28, 72, "thump"},
        {0.008, 0.075, 520, 524, 0.16, 34, "glass"}
    },
    PopDown = {
        {0, 0.07, 0, 0, 0.16, 26, "silk"},
        {0, 0.036, 122, 78, 0.26, 78, "thump"},
        {0.006, 0.06, 392, 380, 0.12, 42, "tone"}
    }
}
local SOUND_ECHO = {
    Open = 0.12,
    Close = 0.08,
    SettingsOpen = 0.14,
    SettingsClose = 0.09,
    Notify = 0.14,
    Success = 0.12,
    Error = 0.06
}
local SOUND_GAIN = {
    Click = 0.62,
    Tab = 0.54,
    Whoosh = 0.6,
    SettingsOpen = 0.66,
    SettingsClose = 0.6,
    Notify = 0.72,
    Success = 0.7,
    Error = 0.72,
    ToggleOn = 0.68,
    ToggleOff = 0.6,
    Open = 0.7,
    Close = 0.62,
    Pop = 0.44,
    Tick = 0.36,
    Poof = 0.54,
    PopUp = 0.56,
    PopDown = 0.52
}
local SOUND_STEADY = {
    Open = true,
    Close = true,
    SettingsOpen = true,
    SettingsClose = true,
    Notify = true,
    Success = true,
    Error = true,
    ToggleOn = true,
    ToggleOff = true
}

local function synthesizeWav(notes, echoAmount)
    local totalDuration = 0.04
    for _, note in ipairs(notes) do
        totalDuration = math.max(totalDuration, note[1] + note[2] + 0.025)
    end
    if echoAmount then
        totalDuration += 0.1
    end
    local sampleCount = math.floor(totalDuration * SOUND_RATE)
    local samples = table.create(sampleCount, 0)
    for _, note in ipairs(notes) do
        local st = note[1]
        local dur = math.max(note[2], 0.004)
        local sf = note[3]
        local ef = note[4]
        local amp = note[5]
        local dec = note[6]
        local kind = note[7] or "tone"
        local first = math.floor(st * SOUND_RATE) + 1
        local last = math.min(sampleCount, math.floor((st + dur) * SOUND_RATE) + 1)
        local lp = 0
        local bp = 0
        local lpN = 0
        for index = first, last do
            local t = (index - first) / SOUND_RATE
            local attTime = (kind == "silk" or kind == "tone") and math.min(0.018, dur * 0.25) or math.min(0.0022, dur * 0.18)
            local att = math.min(1, t / math.max(attTime, 0.0005))
            local rel = math.min(1, (dur - t) / math.min(0.022, dur * 0.35))
            local env = att * math.max(0, rel) * math.exp(-t * dec)
            local val = 0
            if kind == "silk" then
                local noise = math.random() * 2 - 1
                local sweep = 0.022 + 0.095 * math.sin(math.min(1, t / dur) * math.pi)
                lp += (noise - lp) * sweep
                bp += (lp - bp) * (sweep * 0.55)
                val = (lp - bp) * 2.6
            elseif kind == "click" then
                local noise = math.random() * 2 - 1
                lpN += (noise - lpN) * 0.32
                local ph = 2 * math.pi * (sf * t + (ef - sf) * t * t / (2 * dur))
                val = 0.58 * (noise - lpN) + 0.48 * math.sin(ph)
            elseif kind == "tick" then
                local noise = math.random() * 2 - 1
                lpN += (noise - lpN) * 0.28
                local ph = 2 * math.pi * (sf * t + (ef - sf) * t * t / (2 * dur))
                val = 0.68 * math.sin(ph) + 0.36 * (noise - lpN)
            else
                local ph = 2 * math.pi * (sf * t + (ef - sf) * t * t / (2 * dur))
                if kind == "thump" then
                    val = 0.85 * math.sin(ph) + 0.15 * math.sin(ph * 2)
                elseif kind == "glass" then
                    val = 0.78 * math.sin(ph) + 0.16 * math.sin(ph * 2) * math.exp(-t * dec * 1.8) + 0.06 * math.sin(ph * 3) * math.exp(-t * dec * 2.8)
                else
                    val = 0.76 * math.sin(ph) + 0.18 * math.sin(ph * 1.0015) + 0.06 * math.sin(ph * 2) * math.exp(-t * dec * 1.4)
                end
            end
            samples[index] += val * env * amp
        end
    end
    local smooth = 0
    for index = 1, sampleCount do
        smooth += (samples[index] - smooth) * 0.68
        samples[index] = smooth
    end
    if echoAmount then
        local taps = {
            {math.floor(0.032 * SOUND_RATE), echoAmount},
            {math.floor(0.068 * SOUND_RATE), echoAmount * 0.45}
        }
        for _, tap in ipairs(taps) do
            local d = tap[1]
            local g = tap[2]
            for index = d + 1, sampleCount do
                samples[index] += samples[index - d] * g
            end
        end
    end
    local fadeSamples = math.min(sampleCount, math.floor(0.004 * SOUND_RATE))
    for i = 0, fadeSamples - 1 do
        samples[sampleCount - i] *= (i / math.max(fadeSamples, 1))
    end
    local peak = 0.0001
    for index = 1, sampleCount do
        peak = math.max(peak, math.abs(samples[index]))
    end
    local scale = 0.88 / peak
    local chunks = table.create(sampleCount, "")
    for index = 1, sampleCount do
        local s = samples[index] * scale
        chunks[index] = string.pack("<h", math.floor(math.clamp(s / (1 + math.abs(s) * 0.2), -1, 1) * 32767))
    end
    local data = table.concat(chunks)
    return string.pack("<c4I4c4c4I4I2I2I4I4I2I2c4I4", "RIFF", 36 + string.len(data), "WAVE", "fmt ", 16, 1, 1, SOUND_RATE, SOUND_RATE * 2, 2, 16, "data", string.len(data)) .. data
end

Library.SynthesizeSound = function(_, kind)
    return SOUND_SPECS[kind] and synthesizeWav(SOUND_SPECS[kind], SOUND_ECHO[kind]) or nil
end

local soundAssets = {}
local function getSynthSound(kind)
    local cached = soundAssets[kind]
    if cached ~= nil then
        return cached or nil
    end
    local spec = SOUND_SPECS[kind]
    if not spec or not canMakeCustomAssets() then
        soundAssets[kind] = false
        return nil
    end
    local path = Library.CacheFolder .. "/sfx_" .. string.lower(kind) .. "_v5.wav"
    local asset = nil
    pcall(function()
        ensureCacheFolder()
        if not isfile(path) then
            writefile(path, synthesizeWav(spec, SOUND_ECHO[kind]))
        end
        asset = getcustomasset(path)
    end)
    soundAssets[kind] = asset or false
    return asset
end

function Library:PreloadSounds()
    task.spawn(function()
        for kind in pairs(SOUND_SPECS) do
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
        sound.Volume = Library.SoundVolume * (SOUND_GAIN[kind] or 1)
        sound.PlaybackSpeed = (speed or 1) * (SOUND_STEADY[kind] and 1 or 1 + (math.random() - 0.5) * 0.04)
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
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                lastControlPress = os.clock()
            end
        end)
    end
    return instance
end

local function attachPressFeedback(button)
    local ps = button:FindFirstChild("PressScale") or create("UIScale", {Name = "PressScale", Scale = 1, Parent = button})
    button.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            tween(ps, {Scale = 0.978}, 0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        end
    end)
    button.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            tween(ps, {Scale = 1}, 0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        end
    end)
    button.MouseLeave:Connect(function()
        tween(ps, {Scale = 1}, 0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
    end)
end

local function addCorner(parent, radius)
    return create("UICorner", {CornerRadius = radius or UDim.new(0, CARD_RADIUS), Parent = parent})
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

local function addFresnelGradient(stroke, rotation, topAlpha, bottomAlpha)
    local hi = topAlpha or 0.02
    local lo = bottomAlpha or 0.58
    return create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(0.24, rgb(218, 232, 248)),
            ColorSequenceKeypoint.new(0.52, Theme.GlassTint),
            ColorSequenceKeypoint.new(0.78, rgb(244, 234, 242)),
            ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1))
        }),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, hi),
            NumberSequenceKeypoint.new(0.26, math.clamp(hi + 0.22, 0, 1)),
            NumberSequenceKeypoint.new(0.52, lo),
            NumberSequenceKeypoint.new(0.78, math.clamp(hi + 0.28, 0, 1)),
            NumberSequenceKeypoint.new(1, math.clamp(hi + 0.05, 0, 1))
        }),
        Rotation = rotation or 42,
        Parent = stroke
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

local function createShadow(parent, spread, transparency, zIndex, offsetY)
    return create("ImageLabel", {
        Position = UDim2.fromOffset(-spread, -spread + (offsetY or 0)),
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

local function createGlassGrain(parent, transparency, zIndex)
    local ga = getGlassNoiseTexture()
    if not ga then
        return nil
    end
    return create("ImageLabel", {
        Name = "GlassGrain",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = ga,
        ImageTransparency = transparency or 0.94,
        ScaleType = Enum.ScaleType.Tile,
        TileSize = UDim2.fromOffset(64, 64),
        ZIndex = zIndex or 0,
        Parent = parent
    })
end

local function createGlassTopEdge(parent, zIndex, alpha)
    local edge = create("Frame", {
        Name = "GlassTopEdge",
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -24, 0, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = alpha or 0.08,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = zIndex or 2,
        Parent = parent
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.18, 0),
            NumberSequenceKeypoint.new(0.5, 0.06),
            NumberSequenceKeypoint.new(0.82, 0.08),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = edge
    })
    return edge
end

local function createGlassBottomEdge(parent, zIndex, alpha)
    local edge = create("Frame", {
        Name = "GlassBottomEdge",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 16, 1, 0),
        Size = UDim2.new(1, -32, 0, 1),
        BackgroundColor3 = rgb(236, 242, 252),
        BackgroundTransparency = alpha or 0.42,
        BorderSizePixel = 0,
        ZIndex = zIndex or 2,
        Parent = parent
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.28, 0.14),
            NumberSequenceKeypoint.new(0.72, 0.1),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = edge
    })
    return edge
end

local function createGlassSheenBand(parent, zIndex)
    local band = create("Frame", {
        Name = "TopSheen",
        Size = UDim2.new(1, 0, 0.34, 0),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.62,
        BorderSizePixel = 0,
        ZIndex = zIndex or 0,
        Parent = parent
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.38, 0.58),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Rotation = 90,
        Parent = band
    })
    return band
end

local PASTELS = {
    {Fill = rgb(240, 242, 248), Mid = rgb(166, 172, 184), Ink = rgb(24, 26, 32)},
    {Fill = rgb(232, 234, 240), Mid = rgb(146, 152, 164), Ink = rgb(20, 22, 28)},
    {Fill = rgb(246, 247, 250), Mid = rgb(180, 184, 194), Ink = rgb(34, 36, 44)},
    {Fill = rgb(240, 235, 238), Mid = rgb(172, 156, 162), Ink = rgb(48, 28, 36)},
    {Fill = rgb(235, 237, 244), Mid = rgb(156, 162, 174), Ink = rgb(26, 28, 36)}
}

local function pastelAt(index)
    return PASTELS[(index - 1) % rawlen(PASTELS) + 1]
end

local function createGlassBackdropBase(parent, zIndex, opacityScale)
    opacityScale = opacityScale or 1
    local layer = create("Frame", {
        Name = "GlassBase",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = zIndex or -1,
        Parent = parent
    })
    local gradient = create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.SkyTop),
            ColorSequenceKeypoint.new(0.46, Theme.SkyMiddle),
            ColorSequenceKeypoint.new(1, Theme.SkyBottom)
        }),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, math.clamp(0.48 * opacityScale, 0, 0.96)),
            NumberSequenceKeypoint.new(0.5, math.clamp(0.68 * opacityScale, 0, 0.96)),
            NumberSequenceKeypoint.new(1, math.clamp(0.56 * opacityScale, 0, 0.96))
        }),
        Rotation = 132,
        Parent = layer
    })
    return layer, gradient
end

local function createLightMote(parent, position, size, color, startDelay)
    local holder = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = position,
        Size = UDim2.fromOffset(size * 2.6, size * 2.6),
        BackgroundTransparency = 1,
        ZIndex = 0,
        Visible = effectsEnabled,
        Parent = parent
    })
    table.insert(sparkleHolders, holder)
    create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = color,
        ImageTransparency = 0.64,
        ZIndex = 0,
        Parent = holder
    })
    local pulse = create("UIScale", {Scale = 0.72, Parent = holder})
    task.delay(startDelay or 0, function()
        if holder:IsDescendantOf(game) then
            loopTween(pulse, {Scale = 1.24}, 3.6 + (startDelay or 0) % 1.4)
        end
    end)
    return holder
end

local function burstSparks(parent, color)
    if not effectsEnabled then
        return
    end
    for index = 1, 6 do
        local angle = index / 6 * math.pi * 2
        local glint = create("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(9, 9),
            BackgroundTransparency = 1,
            Image = Assets.Glow,
            ImageColor3 = color,
            ImageTransparency = 0.2,
            ZIndex = 6,
            Parent = parent
        })
        tween(glint, {
            Position = UDim2.new(0.5, math.cos(angle) * 22, 0.5, math.sin(angle) * 16),
            Size = UDim2.fromOffset(2, 2),
            ImageTransparency = 1
        }, 0.52, Enum.EasingStyle.Exponential)
        task.delay(0.56, function()
            glint:Destroy()
        end)
    end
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
        local p = Instance.new("Folder")
        p.Parent = coreGui
        p:Destroy()
    end)
    if coreGui then
        return coreGui
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local pointerOffset = Vector2.zero
local calibratedOffset = nil
local calibrating = false
local lastInsetTime = nil
local cachedInset = Vector2.zero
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
        Library.PointerCalibration = Vector2.zero
        return
    end
    calibrating = true
    local candidates = {Vector2.zero, Vector2.new(-inset.X, -inset.Y), Vector2.new(inset.X, inset.Y)}
    local probeSize = math.max(math.floor(math.max(math.abs(inset.X), math.abs(inset.Y)) * 0.6), 8)
    local votes = {}
    local probes = {}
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
    local connection = nil
    local function finish(result)
        connection:Disconnect()
        for _, p in ipairs(probes) do
            p:Destroy()
        end
        calibrating = false
        if result then
            calibratedOffset = candidates[result]
            Library.PointerCalibration = candidates[result]
        end
    end
    connection = RunService.RenderStepped:Connect(function()
        if not gui.Parent then
            finish(nil)
            return
        end
        local raw = UserInputService:GetMouseLocation()
        local origin = gui.AbsolutePosition
        for index, c in ipairs(candidates) do
            probes[index].Position = UDim2.fromOffset(raw.X + c.X - origin.X, raw.Y + c.Y - origin.Y)
        end
        local best = nil
        local bestV = 0
        local secV = 0
        for index, count in ipairs(votes) do
            if count > bestV then
                secV = bestV
                best = index
                bestV = count
            elseif count > secV then
                secV = count
            end
        end
        if best and bestV >= 6 and bestV >= secV * 2 + 2 then
            finish(best)
        elseif os.clock() - startTime > 120 then
            finish(nil)
        end
    end)
end

function Library:RecalibratePointer()
    calibratedOffset = nil
    Library.PointerCalibration = nil
    local w = Library.Windows[rawlen(Library.Windows)]
    if w then
        startPointerCalibration(w.Gui)
    end
end

local function isPointerPress(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isPointerMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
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

local function createCaret(parent, color, size, zIndex, pointDown)
    local holder = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(size, size),
        Rotation = pointDown and 180 or 0,
        BackgroundTransparency = 1,
        ZIndex = zIndex or 1,
        Parent = parent
    })
    local armLength = size * 0.62
    local armThickness = math.max(size * 0.17, 2)
    local arms = {}
    local reach = armLength * 0.3535
    local apexY = size * 0.3
    for _, side in ipairs({-1, 1}) do
        local arm = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(size / 2 + side * reach, apexY + reach + armThickness * 0.2),
            Size = UDim2.fromOffset(armLength, armThickness),
            Rotation = side * 45,
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            ZIndex = zIndex or 1,
            Parent = holder
        })
        addCorner(arm, UDim.new(1, 0))
        table.insert(arms, arm)
    end
    local caret = {Holder = holder}
    function caret:SetColor(newColor, duration)
        for _, arm in ipairs(arms) do
            tween(arm, {BackgroundColor3 = newColor}, duration or 0.16)
        end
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
            }, 0.34, Enum.EasingStyle.Quint)
        end
        return chevron
    end
    image:Destroy()
    local cG = createLabel({
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(18, 18),
        Text = "›",
        TextSize = 22,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = Theme.Muted,
        Rotation = 90,
        Parent = holder
    })
    local oG = createLabel({
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(18, 18),
        Text = "›",
        TextSize = 22,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = Theme.Muted,
        TextTransparency = 1,
        Rotation = 270,
        Parent = holder
    })
    function chevron:Set(open)
        tween(cG, {TextTransparency = open and 1 or 0}, 0.2)
        tween(oG, {
            TextTransparency = open and 0 or 1,
            TextColor3 = open and Theme.Accent or Theme.Muted
        }, 0.2)
    end
    return chevron
end

local ripplePool = {}
local function spawnRipple(target, color, window)
    local pointer = window and window:GetFacePointer() or getPointerPosition()
    local diameter = math.max(target.AbsoluteSize.X, target.AbsoluteSize.Y) * 2.2
    local ripple = table.remove(ripplePool)
    if not ripple then
        ripple = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0})
        addCorner(ripple, UDim.new(1, 0))
    end
    ripple.BackgroundColor3 = color or Theme.Accent
    ripple.Position = UDim2.fromOffset(pointer.X - target.AbsolutePosition.X, pointer.Y - target.AbsolutePosition.Y)
    ripple.Size = UDim2.fromOffset(0, 0)
    ripple.BackgroundTransparency = 0.78
    ripple.ZIndex = target.ZIndex + 1
    ripple.Parent = target
    tween(ripple, {Size = UDim2.fromOffset(diameter, diameter), BackgroundTransparency = 1}, 0.58, Enum.EasingStyle.Exponential)
    task.delay(0.6, function()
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
    tween(stroke, {Color = Theme.Accent, Transparency = 0.14}, 0.09)
    task.delay(0.13, function()
        tween(stroke, {Color = Theme.Stroke, Transparency = 0.2}, 0.36)
    end)
end

local function bindHoverStroke(target, stroke)
    bindHover(target, function()
        tween(stroke, {Color = Color3.new(1, 1, 1), Transparency = 0.04}, 0.16)
    end, function()
        tween(stroke, {Color = Theme.Stroke, Transparency = 0.2}, 0.28)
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
    local ok, kc = pcall(function()
        return Enum.KeyCode[value]
    end)
    if ok then
        return kc
    end
    return nil
end

local function safeCall(callback, ...)
    if type(callback) ~= "function" then
        return
    end
    local ok, err = pcall(callback, ...)
    if not ok then
        warn("[FrostGlass] callback error: " .. tostring(err))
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
    local fmt = "%." .. decimals .. "f"
    return {
        snap = function(v)
            v = math.floor(v / step + 0.5) * step
            return math.clamp(tonumber(string.format(fmt, v)) or v, minimum, maximum)
        end,
        format = function(v)
            return string.format(fmt, v)
        end
    }
end

local function createElementFrame(tab, className, height, plain)
    local window = tab.Window
    local useGlass = window and window.LiquidGlass ~= false
    local baseAlpha = useGlass and math.clamp((window.GlassOpacity or 0.42) + 0.08, 0.14, 0.72) or (window and window.HasCustomBg and 0.28 or 0)
    local properties = {
        Size = UDim2.new(1, 0, 0, height),
        BackgroundColor3 = plain and Theme.Card or Color3.new(1, 1, 1),
        BackgroundTransparency = plain and 0 or baseAlpha,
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
    local stroke = addStroke(frame, Theme.Stroke, plain and 0 or 0.2)
    local edge
    if not plain then
        edge = createGlassTopEdge(frame, 1, useGlass and 0.1 or 1)
        if window and window._glassCards then
            table.insert(window._glassCards, {Frame = frame, Stroke = stroke, Edge = edge})
        end
    end
    return frame, stroke
end

local function createTitleLabels(parent, title, description, reservedWidth)
    if description then
        local top = (ROW_HEIGHT_WITH_DESC - 38) / 2
        local titleLabel = createLabel({
            Name = "Title",
            Position = UDim2.fromOffset(14, top),
            Size = UDim2.new(1, -(14 + reservedWidth), 0, 18),
            Text = title,
            Parent = parent
        })
        local descLabel = createLabel({
            Name = "Desc",
            Position = UDim2.fromOffset(14, top + 20),
            Size = UDim2.new(1, -(14 + reservedWidth), 0, 17),
            Text = description,
            TextSize = 13,
            FontFace = Fonts.Regular,
            TextColor3 = Theme.Muted,
            Parent = parent
        })
        return titleLabel, descLabel
    end
    local titleLabel = createLabel({
        Name = "Title",
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -(14 + reservedWidth), 1, 0),
        Text = title,
        Parent = parent
    })
    return titleLabel, nil
end

local function beginElement(tab, options, aliases, className, reservedWidth, defaultTitle)
    options = normalizeOptions(options, aliases)
    local height = options.Desc and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT
    local frame, stroke = createElementFrame(tab, className or "Frame", height)
    bindHoverStroke(frame, stroke)
    local tl
    local dl
    if reservedWidth then
        tl, dl = createTitleLabels(frame, options.Name or defaultTitle, options.Desc, reservedWidth)
    end
    return options, frame, stroke, height, tl, dl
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
            if api._hudEntry then
                api._hudEntry.Name = tostring(text)
                safeRefreshHUD(api._window)
            end
        end
    end
    if api.SetDesc == nil then
        function api:SetDesc(text)
            local label = findChild("Desc")
            if label then
                label.Text = tostring(text)
            end
        end
    end
    api.Visible = true
    function api:SetVisible(visible)
        api.Visible = visible ~= false
        frame.Visible = api.Visible
    end
    api.Locked = false
    local lockOverlay
    local lockLabel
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
                BackgroundTransparency = 0.2,
                BorderSizePixel = 0,
                ZIndex = 21,
                Parent = lockOverlay
            })
            addCorner(chip, UDim.new(0, CHIP_RADIUS))
            addStroke(chip, Color3.new(1, 1, 1), 0.3)
            addPadding(chip, 8, 10)
            create("UIListLayout", {
                FillDirection = Enum.FillDirection.Horizontal,
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 6),
                Parent = chip
            })
            local li = create("ImageLabel", {
                Size = UDim2.fromOffset(14, 14),
                BackgroundTransparency = 1,
                ImageColor3 = Theme.Muted,
                ScaleType = Enum.ScaleType.Fit,
                LayoutOrder = 1,
                ZIndex = 22,
                Parent = chip
            })
            applyIcon(li, "lock")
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

local function createSectionChip(holder, title, index, window)
    local pastel = pastelAt(index)
    local chip = create("Frame", {
        Position = UDim2.fromOffset(2, 4),
        Size = UDim2.fromOffset(0, 20),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = pastel.Fill,
        BackgroundTransparency = 0.22,
        BorderSizePixel = 0,
        Parent = holder
    })
    addCorner(chip, UDim.new(0, 7))
    addStroke(chip, Color3.new(1, 1, 1), 0.28, 1)
    addPadding(chip, 9, 9)
    local label = createLabel({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = string.upper(title),
        TextSize = 10,
        FontFace = Fonts.Bold,
        TextColor3 = pastel.Ink,
        TextTruncate = Enum.TextTruncate.None,
        Parent = chip
    })
    local line = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0, 14),
        Size = UDim2.new(1, -60, 0, 1),
        BackgroundColor3 = pastel.Mid,
        BackgroundTransparency = 0.62,
        BorderSizePixel = 0,
        Parent = holder
    })
    local function updateLine()
        local scale = window._in3D and 1 or math.max(window.Scale.Scale, 0.01)
        line.Size = UDim2.new(1, -(chip.AbsoluteSize.X / scale + 12), 0, 1)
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
    self._sectionCount = (self._sectionCount or 0) + 1
    local label = createSectionChip(holder, tostring(title), self._sectionCount, self.Window)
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
        BackgroundTransparency = 0.34,
        BorderSizePixel = 0,
        LayoutOrder = self:_nextOrder(),
        Parent = self.List
    })
    return registerElement(self, {}, {}, line, "Divider")
end

function Tab:Label(options)
    options = normalizeOptions(options, {Name = "Text", Title = "Text"})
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
        local rate = math.max(tonumber(options.UpdateRate) or 1, 0.05)
        local running = true
        api._listeners = api._listeners or {}
        table.insert(api._listeners, function()
            running = false
        end)
        task.spawn(function()
            while running and label.Parent do
                local ok, val = pcall(options.Update)
                if ok and val ~= nil then
                    label.Text = tostring(val)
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
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = frame})
    createLabel({Name = "Title", Size = UDim2.new(1, 0, 0, 14), Text = options.Name or "", LayoutOrder = 1, Parent = frame})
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
    options = normalizeOptions(options, {Title = "Name", Description = "Desc"})
    local styleColor = BUTTON_STYLE_COLORS[options.Style]
    local isStyled = styleColor ~= nil
    local button, stroke = createElementFrame(self, "TextButton", options.Desc and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT, isStyled)
    button.ClipsDescendants = true
    attachPressFeedback(button)
    local shine = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(-0.25, 0, 0.5, 0),
        Size = UDim2.new(0, 56, 2.5, 0),
        Rotation = 18,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = isStyled and 0.72 or 0.78,
        BorderSizePixel = 0,
        ZIndex = 0,
        Parent = button
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = shine
    })
    if isStyled then
        button.BackgroundColor3 = Color3.new(1, 1, 1)
        button.BackgroundTransparency = 0.06
        addGradient(button, styleColor:Lerp(Color3.new(1, 1, 1), 0.2), styleColor, 90)
        stroke.Color = Color3.new(1, 1, 1)
        stroke.Transparency = 0.42
        createGlassTopEdge(button, 1, 0.22)
        createGlassBottomEdge(button, 1, 0.58)
    end
    bindHover(button, function()
        if isStyled then
            tween(button, {BackgroundTransparency = 0}, 0.16)
            tween(stroke, {Transparency = 0.14}, 0.16)
        else
            tween(stroke, {Color = Color3.new(1, 1, 1), Transparency = 0.04}, 0.16)
        end
        if effectsEnabled then
            shine.Position = UDim2.new(-0.25, 0, 0.5, 0)
            tween(shine, {Position = UDim2.new(1.25, 0, 0.5, 0)}, 0.72, Enum.EasingStyle.Quint)
        end
    end, function()
        if isStyled then
            tween(button, {BackgroundTransparency = 0.06}, 0.28)
            tween(stroke, {Transparency = 0.42}, 0.28)
        else
            tween(stroke, {Color = Theme.Stroke, Transparency = 0.2}, 0.28)
        end
    end)
    local iconShift = 0
    if options.Icon then
        createIcon(button, options.Icon, isStyled and Theme.OnAccent or Theme.Accent, UDim2.new(0, 14, 0.5, 0))
        iconShift = 26
    end
    local titleLabel = createTitleLabels(button, options.Name or "Button", options.Desc, 30)
    for _, child in ipairs(button:GetChildren()) do
        if child:IsA("TextLabel") then
            if iconShift > 0 then
                child.Position += UDim2.fromOffset(iconShift, 0)
                child.Size -= UDim2.fromOffset(iconShift, 0)
            end
            if isStyled then
                child.TextColor3 = Theme.OnAccent
            end
        end
    end
    createIcon(button, "chevron-right", isStyled and Theme.OnAccent or Theme.Muted, UDim2.new(1, -30, 0.5, 0))
    bindClick(button, function()
        playSound("Click")
        spawnRipple(button, isStyled and Theme.OnAccent or Theme.Accent, self.Window)
        safeCall(options.Callback)
    end)
    local api = {}
    function api:SetText(text)
        titleLabel.Text = tostring(text)
    end
    api.SetTitle = api.SetText
    return registerElement(self, options, api, button, "Button")
end

function Tab:Toggle(options)
    local frame
    local stroke
    options, frame, stroke = beginElement(self, options, {
        Title = "Name",
        Description = "Desc",
        CurrentValue = "Default",
        Value = "Default"
    }, "TextButton", 58, "Toggle")
    attachPressFeedback(frame)
    local win = self and self.Window
    local trackWidth = isTouch and 48 or 42
    local trackHeight = isTouch and 26 or 22
    local knobSize = isTouch and 20 or 16
    local track = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(trackWidth, trackHeight),
        BackgroundColor3 = Theme.Track,
        BackgroundTransparency = 0.22,
        BorderSizePixel = 0,
        Active = false,
        Parent = frame
    })
    addCorner(track, UDim.new(1, 0))
    local trackStroke = addStroke(track, Color3.new(1, 1, 1), 0.28, 1.1)
    local knob = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 3, 0.5, 0),
        Size = UDim2.fromOffset(knobSize, knobSize),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Active = false,
        Parent = track
    })
    addCorner(knob, UDim.new(1, 0))
    addStroke(knob, Color3.new(1, 1, 1), 0.15, 0.8)
    local glow = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, 22, 1, 22),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = Theme.Accent,
        ImageTransparency = 1,
        ZIndex = 0,
        Parent = track
    })
    local api = {Value = options.Default == true, _window = win}
    if options.ShowInHUD ~= false and win and win._hudEntries then
        api._hudEntry = {Kind = "Toggle", Name = options.Name or "Toggle", API = api}
        table.insert(win._hudEntries, api._hudEntry)
    end
    local function refresh(animate)
        local isOn = api.Value
        local duration = animate and 0.32 or 0
        tween(track, {
            BackgroundColor3 = isOn and Theme.Accent or Theme.Track,
            BackgroundTransparency = isOn and 0.04 or 0.22
        }, duration, Enum.EasingStyle.Quint)
        tween(trackStroke, {Transparency = isOn and 0.38 or 0.28}, duration)
        tween(glow, {ImageTransparency = isOn and 0.74 or 1}, duration)
        local endX = isOn and (trackWidth - 3 - knobSize) or 3
        if animate then
            local stretchW = knobSize + 6
            local midX = isOn and math.max(3, endX - 4) or 3
            tween(knob, {Size = UDim2.fromOffset(stretchW, knobSize - 2), Position = UDim2.new(0, midX, 0.5, 0)}, 0.11, Enum.EasingStyle.Quad)
            task.delay(0.11, function()
                if knob.Parent then
                    local finalX = api.Value and (trackWidth - 3 - knobSize) or 3
                    tween(knob, {Size = UDim2.fromOffset(knobSize, knobSize), Position = UDim2.new(0, finalX, 0.5, 0)}, 0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
                end
            end)
        else
            knob.Size = UDim2.fromOffset(knobSize, knobSize)
            knob.Position = UDim2.new(0, endX, 0.5, 0)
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
        safeRefreshHUD(win or api._window)
        if not silent then
            safeCall(options.Callback, value)
        end
    end
    function api:Get()
        return api.Value
    end
    refresh(false)
    bindClick(frame, function()
        playSound(api.Value and "ToggleOff" or "ToggleOn")
        clicking = true
        api:Set(not api.Value)
        clicking = false
    end)
    local registered = registerElement(self, options, api, frame, "Toggle")
    if api.Value then
        safeRefreshHUD(win or api._window)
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
    createLabel({Name = "Title", Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -120, 0, 18), Text = options.Name or "Slider", Parent = frame})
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
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = frame
    })
    addCorner(valueChip, UDim.new(0, CHIP_RADIUS))
    local chipStroke = addStroke(valueChip, Color3.new(1, 1, 1), 0.28)
    local valueLabel = createLabel({
        Size = UDim2.new(1, 0, 1, 0),
        TextSize = 13,
        TextColor3 = Theme.AccentText,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        Parent = valueChip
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
    create("UISizeConstraint", {MinSize = Vector2.new(14, 0), Parent = valueInput})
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
    local win = self.Window
    local function updateChipSize(instant)
        local scale = win._in3D and 1 or math.max(win.Scale.Scale, 0.01)
        local width = editing and (9 + valueInput.AbsoluteSize.X / scale + suffixLabel.TextBounds.X + 9) or (valueLabel.TextBounds.X + 18)
        if editing then
            suffixLabel.Position = UDim2.fromOffset(9 + valueInput.AbsoluteSize.X / scale, 0)
        end
        width = math.max(width, 36)
        if instant then
            valueChip.Size = UDim2.fromOffset(width, 24)
        else
            tween(valueChip, {Size = UDim2.fromOffset(width, 24)}, 0.22)
        end
    end
    valueLabel:GetPropertyChangedSignal("TextBounds"):Connect(function()
        if not editing then
            updateChipSize(false)
        end
    end)
    valueInput:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if editing then
            updateChipSize(false)
        end
    end)
    local track = create("Frame", {
        Position = UDim2.new(0, 14, 0, height - 19),
        Size = UDim2.new(1, -28, 0, 6),
        BackgroundColor3 = Theme.Track,
        BackgroundTransparency = 0.24,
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
    addGradient(fill, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.26), Theme.Accent, 0)
    local thumbGlow = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(26, 26),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = Theme.Accent,
        ImageTransparency = 0.86,
        ZIndex = 2,
        Parent = track
    })
    local thumb = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(14, 14),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = track
    })
    addCorner(thumb, UDim.new(1, 0))
    addStroke(thumb, Theme.Accent, 0.1, 2.2)
    local dragZone = create("TextButton", {
        Position = UDim2.new(0, 8, 0, height - (isTouch and 37 or 31)),
        Size = UDim2.new(1, -16, 0, isTouch and 40 or 28),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 4,
        Parent = frame
    })
    local api = {Value = math.clamp(options.Default or minValue, minValue, maxValue)}
    local dragging = false
    local lastTick = 0
    bindHover(chipButton, function()
        tween(chipStroke, {Color = Theme.StrokeHover, Transparency = 0.08}, 0.12)
    end, function()
        if not valueInput:IsFocused() then
            tween(chipStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.28}, 0.2)
        end
    end)
    bindClick(chipButton, function()
        editing = true
        valueInput.Text = snapper.format(api.Value)
        valueLabel.Visible = false
        valueInput.Visible = true
        suffixLabel.Visible = suffix ~= ""
        chipButton.Visible = false
        tween(chipStroke, {Color = Theme.StrokeHover, Transparency = 0.08}, 0.12)
        valueInput:CaptureFocus()
        task.defer(updateChipSize, false)
    end)
    valueInput.FocusLost:Connect(function()
        local typed = tonumber(valueInput.Text)
        editing = false
        valueInput.Visible = false
        suffixLabel.Visible = false
        valueLabel.Visible = true
        chipButton.Visible = true
        tween(chipStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.28}, 0.2)
        if typed then
            api:Set(typed)
        end
        updateChipSize(false)
    end)
    bindHover(dragZone, function()
        if not dragging then
            tween(thumbGlow, {ImageTransparency = 0.78, Size = UDim2.fromOffset(32, 32)}, 0.16)
        end
    end, function()
        if not dragging then
            tween(thumbGlow, {ImageTransparency = 0.86, Size = UDim2.fromOffset(26, 26)}, 0.22)
        end
    end)
    local snap = snapper.snap
    local function getFraction()
        return maxValue - minValue == 0 and 0 or (api.Value - minValue) / (maxValue - minValue)
    end
    local function syncVisuals(duration, style)
        style = style or Enum.EasingStyle.Linear
        local f = getFraction()
        tween(fill, {Size = UDim2.new(f, 0, 1, 0)}, duration, style)
        tween(thumb, {Position = UDim2.new(f, 0, 0.5, 0)}, duration, style)
        tween(thumbGlow, {Position = UDim2.new(f, 0, 0.5, 0)}, duration, style)
        valueLabel.Text = snapper.format(api.Value) .. suffix
    end
    function api:Set(value, silent)
        value = snap(tonumber(value) or minValue)
        if value == api.Value then
            return
        end
        api.Value = value
        if dragging then
            syncVisuals(0.04)
            local now = os.clock()
            if now - lastTick > 0.045 then
                lastTick = now
                playSound("Tick", 0.9 + getFraction() * 0.34)
            end
        else
            syncVisuals(0.32, Enum.EasingStyle.Quint)
            flashStroke(stroke)
        end
        if not silent then
            safeCall(options.Callback, value)
        end
    end
    function api:Get()
        return api.Value
    end
    local function setFromPointerX(px)
        local w = track.AbsoluteSize.X
        if w > 0 then
            api:Set(minValue + (maxValue - minValue) * math.clamp((px - track.AbsolutePosition.X) / w, 0, 1))
        end
    end
    bindPress(dragZone, function(input)
        if isPointerPress(input) and not win._showingSettings and not win._transitioning then
            dragging = true
            win._draggingControl = true
            tween(thumb, {Size = UDim2.fromOffset(18, 18)}, 0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
            tween(thumbGlow, {Size = UDim2.fromOffset(40, 40), ImageTransparency = 0.68}, 0.16)
            setFromPointerX(win:GetFacePointer().X)
        end
    end)
    win:_listen("Changed", function(input)
        if dragging and isPointerMove(input) then
            setFromPointerX(win:GetFacePointer().X)
        end
    end, api)
    win:_listen("Ended", function(input)
        if dragging and isPointerPress(input) then
            dragging = false
            win._draggingControl = false
            tween(thumb, {Size = UDim2.fromOffset(14, 14)}, 0.24, Enum.EasingStyle.Quint)
            tween(thumbGlow, {Size = UDim2.fromOffset(26, 26), ImageTransparency = 0.86}, 0.24)
            safeCall(options.OnRelease, api.Value)
            burstSparks(thumb, Theme.Accent)
        end
    end, api)
    api.Value = snap(api.Value)
    syncVisuals(0)
    task.defer(updateChipSize, true)
    return registerElement(self, options, api, frame, "Slider")
end

function Tab:RangeSlider(options)
    options = normalizeOptions(options, {
        Title = "Name",
        Description = "Desc",
        CurrentValue = "Default",
        Value = "Default",
        Increment = "Step"
    })
    local minBound = math.min(options.Min or 0, options.Max or 100)
    local maxBound = math.max(options.Min or 0, options.Max or 100)
    local step = options.Step or 1
    local suffix = options.Suffix or ""
    local win = self.Window
    local snapper = createValueSnapper(minBound, maxBound, step)
    local snap = snapper.snap
    local defaultPair = type(options.Default) == "table" and options.Default or {minBound, maxBound}
    local curMin = snap(tonumber(defaultPair[1]) or minBound)
    local curMax = snap(tonumber(defaultPair[2]) or maxBound)
    if curMin > curMax then
        curMin, curMax = curMax, curMin
    end

    local height = ROW_HEIGHT_WITH_DESC + (options.Desc and 18 or 0)
    local frame, stroke = createElementFrame(self, "Frame", height)
    bindHoverStroke(frame, stroke)
    createLabel({Name = "Title", Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -140, 0, 18), Text = options.Name or "Range Slider", Parent = frame})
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
        Size = UDim2.fromOffset(64, 24),
        BackgroundColor3 = Theme.Surface,
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = frame
    })
    addCorner(valueChip, UDim.new(0, CHIP_RADIUS))
    addStroke(valueChip, Color3.new(1, 1, 1), 0.28)
    local valueLabel = createLabel({
        Size = UDim2.fromScale(1, 1),
        TextSize = 12,
        FontFace = Fonts.Bold,
        TextColor3 = Theme.AccentText,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        Parent = valueChip
    })
    valueLabel:GetPropertyChangedSignal("TextBounds"):Connect(function()
        tween(valueChip, {Size = UDim2.fromOffset(math.max(valueLabel.TextBounds.X + 18, 52), 24)}, 0.18)
    end)

    local track = create("Frame", {
        Position = UDim2.new(0, 14, 0, height - 19),
        Size = UDim2.new(1, -28, 0, 6),
        BackgroundColor3 = Theme.Track,
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        Parent = frame
    })
    addCorner(track, UDim.new(1, 0))
    local fill = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromScale(0, 0.5),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = track
    })
    addCorner(fill, UDim.new(1, 0))
    addGradient(fill, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.24), Theme.Accent, 0)

    local function makeThumb()
        local glow = create("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0, 0.5),
            Size = UDim2.fromOffset(24, 24),
            BackgroundTransparency = 1,
            Image = Assets.Glow,
            ImageColor3 = Theme.Accent,
            ImageTransparency = 0.86,
            ZIndex = 2,
            Parent = track
        })
        local thumb = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0, 0.5),
            Size = UDim2.fromOffset(14, 14),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 3,
            Parent = track
        })
        addCorner(thumb, UDim.new(1, 0))
        addStroke(thumb, Theme.Accent, 0.1, 2.2)
        return thumb, glow
    end
    local thumbMin, glowMin = makeThumb()
    local thumbMax, glowMax = makeThumb()
    local dragZone = create("TextButton", {
        Position = UDim2.new(0, 8, 0, height - (isTouch and 37 or 31)),
        Size = UDim2.new(1, -16, 0, isTouch and 40 or 28),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 4,
        Parent = frame
    })

    local api = {Value = {curMin, curMax}}
    local activeHandle = nil
    local lastTick = 0

    local function getFrac(v)
        return maxBound - minBound == 0 and 0 or (v - minBound) / (maxBound - minBound)
    end
    local function syncVisuals(duration, style)
        style = style or Enum.EasingStyle.Linear
        local fMin = getFrac(api.Value[1])
        local fMax = getFrac(api.Value[2])
        tween(fill, {Position = UDim2.fromScale(fMin, 0.5), Size = UDim2.new(math.max(fMax - fMin, 0), 0, 1, 0)}, duration, style)
        tween(thumbMin, {Position = UDim2.fromScale(fMin, 0.5)}, duration, style)
        tween(glowMin, {Position = UDim2.fromScale(fMin, 0.5)}, duration, style)
        tween(thumbMax, {Position = UDim2.fromScale(fMax, 0.5)}, duration, style)
        tween(glowMax, {Position = UDim2.fromScale(fMax, 0.5)}, duration, style)
        valueLabel.Text = snapper.format(api.Value[1]) .. suffix .. " - " .. snapper.format(api.Value[2]) .. suffix
    end
    local function applyPair(newMin, newMax, silent)
        newMin = snap(tonumber(newMin) or minBound)
        newMax = snap(tonumber(newMax) or maxBound)
        if newMin > newMax then
            newMin, newMax = newMax, newMin
        end
        if newMin == api.Value[1] and newMax == api.Value[2] then
            return
        end
        api.Value = {newMin, newMax}
        if activeHandle then
            syncVisuals(0.04)
            local now = os.clock()
            if now - lastTick > 0.045 then
                lastTick = now
                playSound("Tick", 0.9 + getFrac(activeHandle == "min" and newMin or newMax) * 0.32)
            end
        else
            syncVisuals(0.32, Enum.EasingStyle.Quint)
            flashStroke(stroke)
        end
        if not silent then
            safeCall(options.Callback, newMin, newMax)
        end
    end
    function api:Set(a, b, silent)
        if type(a) == "table" then
            applyPair(a[1], a[2], b == true)
        else
            applyPair(a, b, silent == true)
        end
    end
    function api:Get()
        return {api.Value[1], api.Value[2]}
    end

    local function valueFromX(px)
        local w = track.AbsoluteSize.X
        if w <= 0 then
            return nil
        end
        return minBound + (maxBound - minBound) * math.clamp((px - track.AbsolutePosition.X) / w, 0, 1)
    end
    bindPress(dragZone, function(input)
        if not isPointerPress(input) or win._showingSettings or win._transitioning then
            return
        end
        local v = valueFromX(win:GetFacePointer().X)
        if not v then
            return
        end
        local dMin = math.abs(v - api.Value[1])
        local dMax = math.abs(v - api.Value[2])
        if dMin < dMax then
            activeHandle = "min"
        elseif dMax < dMin then
            activeHandle = "max"
        else
            activeHandle = v >= api.Value[2] and "max" or "min"
        end
        win._draggingControl = true
        local t = activeHandle == "min" and thumbMin or thumbMax
        local g = activeHandle == "min" and glowMin or glowMax
        tween(t, {Size = UDim2.fromOffset(18, 18)}, 0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        tween(g, {Size = UDim2.fromOffset(38, 38), ImageTransparency = 0.68}, 0.16)
        if activeHandle == "min" then
            applyPair(math.min(v, api.Value[2]), api.Value[2])
        else
            applyPair(api.Value[1], math.max(v, api.Value[1]))
        end
    end)
    win:_listen("Changed", function(input)
        if not activeHandle or not isPointerMove(input) then
            return
        end
        local v = valueFromX(win:GetFacePointer().X)
        if not v then
            return
        end
        if activeHandle == "min" then
            applyPair(math.min(v, api.Value[2]), api.Value[2])
        else
            applyPair(api.Value[1], math.max(v, api.Value[1]))
        end
    end, api)
    win:_listen("Ended", function(input)
        if not activeHandle or not isPointerPress(input) then
            return
        end
        local t = activeHandle == "min" and thumbMin or thumbMax
        local g = activeHandle == "min" and glowMin or glowMax
        activeHandle = nil
        win._draggingControl = false
        tween(t, {Size = UDim2.fromOffset(14, 14)}, 0.24, Enum.EasingStyle.Quint)
        tween(g, {Size = UDim2.fromOffset(24, 24), ImageTransparency = 0.86}, 0.24)
        safeCall(options.OnRelease, api.Value[1], api.Value[2])
        burstSparks(t, Theme.Accent)
    end, api)

    syncVisuals(0)
    task.defer(function()
        valueChip.Size = UDim2.fromOffset(math.max(valueLabel.TextBounds.X + 18, 52), 24)
    end)
    return registerElement(self, options, api, frame, "RangeSlider")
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
    local frame
    local stroke
    local baseHeight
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
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = headerButton
    })
    addCorner(valueChip, UDim.new(0, CHIP_RADIUS))
    local chipStroke = addStroke(valueChip, Color3.new(1, 1, 1), 0.28)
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
        local cc = utf8.len(displayText)
        local function prefix(c)
            if not cc then
                return displayText:sub(1, c)
            end
            return displayText:sub(1, (utf8.offset(displayText, c + 1) or string.len(displayText) + 1) - 1)
        end
        local low = 0
        local high = (cc or string.len(displayText)) - 1
        while low < high do
            local mid = math.ceil((low + high) / 2)
            measureLabel.Text = prefix(mid) .. ".."
            if measureLabel.TextBounds.X <= 146 then
                low = mid
            else
                high = mid - 1
            end
        end
        return prefix(low) .. ".."
    end
    local function updateChipSize(instant)
        local width = math.clamp(valueLabel.TextBounds.X + 44, 60, 190)
        resizeTitleLabels(titleLabel, descLabel, width + 20)
        if instant then
            valueChip.Size = UDim2.fromOffset(width, CHIP_HEIGHT)
        else
            tween(valueChip, {Size = UDim2.fromOffset(width, CHIP_HEIGHT)}, 0.22)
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
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = optionsHolder})
    local api = {Open = false}
    local selected = {}
    local optionEntries = {}
    local searchQuery = ""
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
    local function matchesSearch(opt)
        return searchQuery == "" or string.find(string.lower(tostring(opt)), searchQuery, 1, true) ~= nil
    end
    if isMulti then
        for _, v in ipairs(options.Default or {}) do
            selected[v] = true
        end
    elseif options.Default ~= nil then
        selected[options.Default] = true
    end
    local function getSelection()
        if isMulti then
            local r = {}
            for _, o in ipairs(optionList) do
                if selected[o] then
                    table.insert(r, o)
                end
            end
            return r
        end
        for _, o in ipairs(optionList) do
            if selected[o] then
                return o
            end
        end
        return nil
    end
    local function refreshSelection()
        local sel = getSelection()
        if isMulti then
            local n = {}
            for i, v in ipairs(sel) do
                n[i] = tostring(v)
            end
            displayText = rawlen(n) > 0 and table.concat(n, ", ") or placeholder
        else
            displayText = sel ~= nil and tostring(sel) or placeholder
        end
        valueLabel.Text = truncateDisplay()
        for opt, entry in pairs(optionEntries) do
            local isOn = selected[opt] == true
            if entry.On ~= isOn then
                entry.On = isOn
                tween(entry.Label, {TextColor3 = isOn and Theme.AccentText or Theme.Muted}, 0.16)
                if api.Open then
                    tween(entry.Check, {ImageTransparency = isOn and 0 or 1}, 0.16)
                    tween(entry.CheckScale, {Scale = isOn and 1 or 0.6}, isOn and 0.3 or 0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
                end
            end
        end
    end
    local function countVisible()
        local c = 0
        for _, o in ipairs(optionList) do
            if matchesSearch(o) then
                c += 1
            end
        end
        return c
    end
    local function applyFilter()
        for o, e in pairs(optionEntries) do
            e.Frame.Visible = matchesSearch(o)
        end
    end
    local function computeOpenHeight()
        return baseHeight + (countVisible() + (searchBox.Visible and 1 or 0)) * (OPTION_HEIGHT + 4) + 8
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
        tween(frame, {Size = UDim2.new(1, 0, 0, open and computeOpenHeight() or baseHeight)}, 0.38, Enum.EasingStyle.Quint)
        tween(searchBox, {BackgroundTransparency = open and 0.24 or 1}, 0.2)
        tween(searchStroke, {Transparency = open and 0.24 or 1}, 0.2)
        tween(searchInput, {TextTransparency = open and 0 or 1}, 0.2)
        chevron:Set(open)
        tween(chipStroke, {
            Color = open and Theme.StrokeHover or Color3.new(1, 1, 1),
            Transparency = open and 0.08 or 0.28
        }, 0.22)
        local function anim(entry)
            if not entry.Stroke then
                entry.Stroke = addStroke(entry.Frame, Theme.Stroke, 1)
            end
            local showCheck = open and entry.On
            tween(entry.Check, {ImageTransparency = showCheck and 0 or 1}, 0.18)
            entry.CheckScale.Scale = showCheck and 1 or 0.6
            tween(entry.Label, {TextTransparency = open and 0 or 1}, 0.18)
            tween(entry.Stroke, {Transparency = open and 0.26 or 1}, 0.18)
            tween(entry.Frame, {BackgroundTransparency = open and 0.28 or 1}, 0.18)
        end
        local gen = (api._openGeneration or 0) + 1
        api._openGeneration = gen
        if open then
            task.spawn(function()
                local first = true
                for _, o in ipairs(optionList) do
                    local e = optionEntries[o]
                    if e and e.Frame.Visible then
                        if not first then
                            task.wait(0.018)
                            if api._openGeneration ~= gen or not api.Open then
                                return
                            end
                        end
                        first = false
                        anim(e)
                    end
                end
            end)
        else
            local vis = {}
            for _, o in ipairs(optionList) do
                local e = optionEntries[o]
                if e and e.Frame.Visible then
                    table.insert(vis, e)
                end
            end
            task.spawn(function()
                for i = rawlen(vis), 1, -1 do
                    anim(vis[i])
                    if i > 1 then
                        task.wait(0.01)
                        if api._openGeneration ~= gen or api.Open then
                            return
                        end
                    end
                end
            end)
        end
    end
    local function rebuildOptions()
        local idxMap = {}
        for i, o in ipairs(optionList) do
            idxMap[o] = i
        end
        for o, e in pairs(optionEntries) do
            if not idxMap[o] then
                e.Frame:Destroy()
                optionEntries[o] = nil
            end
        end
        for i, o in ipairs(optionList) do
            local ex = optionEntries[o]
            if ex then
                ex.Frame.LayoutOrder = i
                continue
            end
            local ef = create("TextButton", {
                Size = UDim2.new(1, 0, 0, OPTION_HEIGHT),
                BackgroundColor3 = Theme.Surface,
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = i,
                Parent = optionsHolder
            })
            addCorner(ef, UDim.new(0, CHIP_RADIUS))
            local check = create("ImageLabel", {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -10, 0.5, 0),
                Size = UDim2.fromOffset(14, 14),
                BackgroundTransparency = 1,
                ImageColor3 = Theme.Accent,
                ImageTransparency = 1,
                ScaleType = Enum.ScaleType.Fit,
                Parent = ef
            })
            applyIcon(check, "check")
            local cs = create("UIScale", {Scale = 0.6, Parent = check})
            local el = createLabel({
                Position = UDim2.fromOffset(12, -1),
                Size = UDim2.new(1, -36, 1, 0),
                Text = tostring(o),
                TextSize = 13,
                TextColor3 = Theme.Muted,
                TextTransparency = 1,
                Parent = ef
            })
            bindHover(ef, function()
                tween(el, {TextColor3 = Theme.Text}, 0.14)
                local e = optionEntries[o]
                if e and e.Stroke then
                    tween(e.Stroke, {Color = Color3.new(1, 1, 1), Transparency = 0.08}, 0.14)
                end
            end, function()
                tween(el, {TextColor3 = selected[o] and Theme.AccentText or Theme.Muted}, 0.2)
                local e = optionEntries[o]
                if e and e.Stroke then
                    tween(e.Stroke, {Color = Theme.Stroke, Transparency = 0.26}, 0.22)
                end
            end)
            bindClick(ef, function()
                if selected[o] then
                    selected[o] = nil
                else
                    if not isMulti then
                        selected = {}
                    end
                    selected[o] = true
                end
                refreshSelection()
                safeCall(options.Callback, getSelection())
                if not isMulti and selected[o] then
                    setOpen(false)
                end
            end)
            optionEntries[o] = {
                Frame = ef,
                Label = el,
                Check = check,
                CheckScale = cs,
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
            for _, e in ipairs(type(value) == "table" and value or {value}) do
                selected[e] = true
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
        else
            local valid = {}
            for _, o in ipairs(optionList) do
                valid[o] = true
            end
            for k in pairs(selected) do
                if not valid[k] then
                    selected[k] = nil
                end
            end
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
    bindClick(headerButton, function()
        setOpen(not api.Open)
    end)
    searchInput:GetPropertyChangedSignal("Text"):Connect(function()
        searchQuery = string.lower(searchInput.Text)
        applyFilter()
        if api.Open then
            tween(frame, {Size = UDim2.new(1, 0, 0, computeOpenHeight())}, 0.24, Enum.EasingStyle.Quint)
        end
    end)
    rebuildOptions()
    refreshSelection()
    task.defer(updateChipSize, true)
    return registerElement(self, options, api, frame, "Dropdown")
end

function Tab:PlayerDropdown(options)
    options = normalizeOptions(options, {
        Title = "Name",
        Description = "Desc",
        CurrentOption = "Default",
        Value = "Default",
        MultipleOptions = "Multi"
    })
    local excludeLocal = options.ExcludeLocal == true
    local showDisplay = options.ShowDisplayName == true
    local playerMap = {}
    local function buildList(excluding)
        local names = {}
        playerMap = {}
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= excluding and not (excludeLocal and player == LocalPlayer) then
                local label = showDisplay and (player.DisplayName .. " (@" .. player.Name .. ")") or player.Name
                table.insert(names, label)
                playerMap[label] = player
            end
        end
        table.sort(names)
        return names
    end
    options.Options = buildList(nil)
    options.Name = options.Name or "Player"
    options.Placeholder = options.Placeholder or "Select player"
    local dropdown = self:Dropdown(options)
    function dropdown:RefreshPlayers(excluding)
        local prev = dropdown:Get()
        local newList = buildList(excluding)
        dropdown:Refresh(newList, true)
        local after = dropdown:Get()
        if type(prev) ~= type(after) or (type(prev) == "table" and rawlen(prev) ~= rawlen(after)) or (type(prev) ~= "table" and prev ~= after) then
            safeCall(options.Callback, after)
        end
    end
    function dropdown:GetPlayer()
        local sel = dropdown:Get()
        if type(sel) == "table" then
            local list = {}
            for _, l in ipairs(sel) do
                local p = playerMap[l]
                if p and p.Parent then
                    table.insert(list, p)
                end
            end
            return list
        end
        local plr = sel and playerMap[sel] or nil
        return (plr and plr.Parent) and plr or nil
    end
    local ac = Players.PlayerAdded:Connect(function()
        dropdown:RefreshPlayers(nil)
    end)
    local rc = Players.PlayerRemoving:Connect(function(l)
        dropdown:RefreshPlayers(l)
    end)
    dropdown._listeners = dropdown._listeners or {}
    table.insert(dropdown._listeners, function()
        ac:Disconnect()
    end)
    table.insert(dropdown._listeners, function()
        rc:Disconnect()
    end)
    return dropdown
end

function Tab:Input(options)
    local frame
    local stroke
    local rowHeight
    local titleLabel
    local descLabel
    options, frame, stroke, rowHeight, titleLabel, descLabel = beginElement(self, options, {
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
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = frame
    })
    addCorner(field, UDim.new(0, CHIP_RADIUS))
    local fieldStroke = addStroke(field, Color3.new(1, 1, 1), 0.28)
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
    local focused = false
    local textOffset = (icon and 30 or 8) + 8
    local win = self.Window
    local function updateFieldSize(instant)
        local scale = win._in3D and 1 or math.max(win.Scale.Scale, 0.01)
        local maxWidth = math.clamp(frame.AbsoluteSize.X / scale - 144, 100, 200)
        local textWidth = string.len(textBox.Text) == 0 and math.min(textBox.TextBounds.X, 90) or textBox.TextBounds.X
        local width = math.min(math.clamp(textWidth + textOffset + 12, 90, maxWidth) + (focused and 8 or 0), maxWidth + 8)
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
        local lim = limitText(textBox.Text)
        if lim ~= textBox.Text then
            textBox.Text = lim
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
        tween(fieldStroke, {Color = Theme.Accent, Transparency = 0}, 0.15)
        updateFieldSize(false)
    end)
    textBox.FocusLost:Connect(function(enterPressed)
        focused = false
        tween(fieldStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.28}, 0.15)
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
    local frame
    local stroke
    local rowHeight
    local titleLabel
    local descLabel
    options, frame, stroke, rowHeight, titleLabel, descLabel = beginElement(self, options, {
        Title = "Name",
        Description = "Desc",
        CurrentKeybind = "Default",
        Value = "Default"
    }, "Frame", 110, "Keybind")
    options.Default = parseKeyCode(options.Default)
    local isHoldMode = options.Mode == "Hold"
    local win = self and self.Window
    local chipButton = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(44, CHIP_HEIGHT),
        BackgroundColor3 = Theme.Surface,
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ClipsDescendants = true,
        Parent = frame
    })
    addCorner(chipButton, UDim.new(0, CHIP_RADIUS))
    local chipStroke = addStroke(chipButton, Color3.new(1, 1, 1), 0.28)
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
        Held = false,
        HoldMode = isHoldMode,
        _window = win
    }
    if options.ShowInHUD ~= false and win and win._hudEntries then
        api._hudEntry = {Kind = "Keybind", Name = options.Name or "Keybind", API = api}
        table.insert(win._hudEntries, api._hudEntry)
    end
    local function updateChipSize(instant)
        local width = math.max(keyLabel.TextBounds.X + 20, isTouch and 44 or 36)
        resizeTitleLabels(titleLabel, descLabel, width + 20)
        if instant then
            chipButton.Size = UDim2.fromOffset(width, CHIP_HEIGHT)
        else
            tween(chipButton, {Size = UDim2.fromOffset(width, CHIP_HEIGHT)}, 0.22)
        end
    end
    keyLabel:GetPropertyChangedSignal("TextBounds"):Connect(function()
        updateChipSize(false)
    end)
    local function refreshDisplay()
        keyLabel.Text = api.Listening and "..." or getKeyName(api.Value)
        tween(chipStroke, {
            Color = api.Listening and Theme.Accent or Color3.new(1, 1, 1),
            Transparency = api.Listening and 0 or 0.28
        }, 0.15)
        tween(keyLabel, {TextColor3 = api.Listening and Theme.AccentText or Theme.Muted}, 0.15)
    end
    local function releaseHeld()
        if api.Held then
            api.Held = false
            safeRefreshHUD(win or api._window)
            safeCall(options.Callback, false)
        end
    end
    function api:Set(keyCode, silent)
        local wasListening = api.Listening
        releaseHeld()
        api.Value = parseKeyCode(keyCode)
        api.Listening = false
        refreshDisplay()
        if not wasListening then
            flashStroke(stroke)
        end
        safeRefreshHUD(win or api._window)
        if not silent then
            safeCall(options.Callback, api.Value)
        end
    end
    bindClick(chipButton, function()
        api.Listening = not api.Listening
        refreshDisplay()
    end)
    if win then
        win:_listen("Began", function(input, processed)
            if input.UserInputType ~= Enum.UserInputType.Keyboard then
                return
            end
            if api.Listening and UserInputService:GetFocusedTextBox() then
                api.Listening = false
                refreshDisplay()
                return
            end
            if api.Listening then
                win._consumedKey = input.KeyCode
                win._consumedAt = os.clock()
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
                safeRefreshHUD(win or api._window)
                safeCall(options.Callback, true)
            else
                safeCall(options.Callback, input.KeyCode)
            end
        end, api)
        if isHoldMode then
            win:_listen("Ended", function(input)
                if input.KeyCode == api.Value then
                    releaseHeld()
                end
            end, api)
        end
    end
    refreshDisplay()
    task.defer(updateChipSize, true)
    function api:Get()
        return api.Value
    end
    local registered = registerElement(self, options, api, frame, "Keybind", "OnChanged")
    if api.Value ~= nil then
        safeRefreshHUD(win or api._window)
    end
    return registered
end

local HASH = string.char(35)
local HEX_PATTERN = "^%s*" .. HASH .. "?(%x%x)(%x%x)(%x%x)%s*$"

function Tab:ColorPicker(options)
    local frame
    local stroke
    local rowHeight
    options, frame, stroke, rowHeight = beginElement(self, options, {
        Title = "Name",
        Description = "Desc",
        Color = "Default",
        CurrentValue = "Default",
        Value = "Default"
    }, "Frame")
    frame.ClipsDescendants = true
    local win = self.Window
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
    addCorner(swatch, UDim.new(0, 7))
    addStroke(swatch, Color3.new(1, 1, 1), 0.22)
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
    addCorner(saturationArea, UDim.new(0, 8))
    local saturationGradient = create("UIGradient", {
        Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 0, 0)),
        Parent = saturationArea
    })
    local valueOverlay = create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        Parent = saturationArea
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0)}),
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
    addCorner(hueBar, UDim.new(0, 7))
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
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        Parent = pickerHolder
    })
    addCorner(hexField, UDim.new(0, CHIP_RADIUS))
    local hexStroke = addStroke(hexField, Color3.new(1, 1, 1), 0.28)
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
    local api = {Open = false}
    local initialColor = options.Default
    if type(initialColor) == "string" then
        local ok, p = pcall(Color3.fromHex, initialColor)
        initialColor = ok and p or nil
    end
    if typeof(initialColor) ~= "Color3" then
        initialColor = Theme.Accent
    end
    local hue, sat, bri = Color3.toHSV(initialColor)
    local activeDrag
    local function toHex(c)
        return HASH .. string.format("%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
    end
    local function updateVisuals(d)
        local c = Color3.fromHSV(hue, sat, bri)
        api.Value = c
        swatch.BackgroundColor3 = c
        saturationGradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHSV(hue, 1, 1))
        tween(areaCursor, {Position = UDim2.fromScale(sat, 1 - bri)}, d, Enum.EasingStyle.Linear)
        tween(hueCursor, {Position = UDim2.new(0.5, 0, hue, 0)}, d, Enum.EasingStyle.Linear)
        if not hexInput:IsFocused() then
            hexInput.Text = toHex(c)
        end
        rgbLabel.Text = string.format("RGB %d, %d, %d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
    end
    local function applyColor(d, silent)
        updateVisuals(d)
        if not silent then
            safeCall(options.Callback, api.Value)
        end
    end
    function api:Set(c, silent)
        if type(c) == "string" then
            local ok, p = pcall(Color3.fromHex, c)
            c = ok and p or nil
        end
        if typeof(c) ~= "Color3" then
            return
        end
        hue, sat, bri = Color3.toHSV(c)
        applyColor(0.25, silent)
        flashStroke(stroke)
    end
    function api:Get()
        return api.Value
    end
    local function setOpen(open)
        api.Open = open
        tween(frame, {Size = UDim2.new(1, 0, 0, open and rowHeight + 168 or rowHeight)}, 0.38, Enum.EasingStyle.Quint)
        chevron:Set(open)
        if open then
            pickerHolder.Visible = true
        else
            task.delay(0.38, function()
                if not api.Open then
                    pickerHolder.Visible = false
                end
            end)
        end
    end
    function api:SetOpen(open)
        setOpen(open == true)
    end
    bindClick(headerButton, function()
        setOpen(not api.Open)
    end)
    local function pickSV(pos)
        sat = math.clamp((pos.X - saturationArea.AbsolutePosition.X) / math.max(saturationArea.AbsoluteSize.X, 1), 0, 1)
        bri = 1 - math.clamp((pos.Y - saturationArea.AbsolutePosition.Y) / math.max(saturationArea.AbsoluteSize.Y, 1), 0, 1)
        applyColor(0.04)
    end
    local function pickH(pos)
        hue = math.clamp((pos.Y - hueBar.AbsolutePosition.Y) / math.max(hueBar.AbsoluteSize.Y, 1), 0, 0.999)
        applyColor(0.04)
    end
    bindPress(saturationArea, function(input)
        if isPointerPress(input) and not win._showingSettings and not win._transitioning then
            activeDrag = "sv"
            win._draggingControl = true
            tween(areaCursor, {Size = UDim2.fromOffset(14, 14)}, 0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
            pickSV(win:GetFacePointer())
        end
    end)
    bindPress(hueBar, function(input)
        if isPointerPress(input) and not win._showingSettings and not win._transitioning then
            activeDrag = "hue"
            win._draggingControl = true
            tween(hueCursor, {Size = UDim2.fromOffset(20, 7)}, 0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
            pickH(win:GetFacePointer())
        end
    end)
    win:_listen("Changed", function(input)
        if not activeDrag or not isPointerMove(input) then
            return
        end
        local p = win:GetFacePointer()
        if activeDrag == "sv" then
            pickSV(p)
        else
            pickH(p)
        end
    end, api)
    win:_listen("Ended", function(input)
        if activeDrag and isPointerPress(input) then
            activeDrag = nil
            win._draggingControl = false
            tween(areaCursor, {Size = UDim2.fromOffset(10, 10)}, 0.22)
            tween(hueCursor, {Size = UDim2.fromOffset(18, 5)}, 0.22)
        end
    end, api)
    hexInput.Focused:Connect(function()
        tween(hexStroke, {Color = Theme.Accent, Transparency = 0}, 0.15)
    end)
    hexInput.FocusLost:Connect(function()
        tween(hexStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.28}, 0.15)
        local r, g, b = hexInput.Text:match(HEX_PATTERN)
        if r then
            api:Set(Color3.fromRGB(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)))
        else
            hexInput.Text = toHex(api.Value)
        end
    end)
    updateVisuals(0)
    return registerElement(self, options, api, frame, "ColorPicker")
end

function Tab:Stepper(options)
    local frame
    local stroke
    local rowHeight
    local titleLabel
    local descLabel
    options, frame, stroke, rowHeight, titleLabel, descLabel = beginElement(self, options, {
        Title = "Name",
        Description = "Desc",
        CurrentValue = "Default",
        Value = "Default",
        Increment = "Step"
    }, "Frame", 150, "Stepper")
    local minV = math.min(options.Min or 0, options.Max or 100)
    local maxV = math.max(options.Min or 0, options.Max or 100)
    local step = options.Step or 1
    local suffix = options.Suffix or ""
    local win = self.Window
    local snapper = createValueSnapper(minV, maxV, step)
    local box = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(0, CHIP_HEIGHT),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = Theme.Surface,
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        Parent = frame
    })
    addCorner(box, UDim.new(0, CHIP_RADIUS))
    local boxStroke = addStroke(box, Color3.new(1, 1, 1), 0.28)
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Parent = box
    })
    local function mkBtn(txt, ord)
        local b = create("TextButton", {
            Size = UDim2.fromOffset(CHIP_HEIGHT, CHIP_HEIGHT),
            BackgroundTransparency = 1,
            Text = txt,
            TextColor3 = Theme.Muted,
            TextSize = 18,
            FontFace = Fonts.Medium,
            AutoButtonColor = false,
            LayoutOrder = ord,
            Parent = box
        })
        bindHover(b, function()
            tween(b, {TextColor3 = Theme.AccentText}, 0.12)
        end, function()
            tween(b, {TextColor3 = Theme.Muted}, 0.2)
        end)
        return b
    end
    local decB = mkBtn("−", 1)
    local valL = createLabel({
        Size = UDim2.new(0, 30, 1, 0),
        TextSize = 13,
        TextColor3 = Theme.AccentText,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        LayoutOrder = 2,
        Parent = box
    })
    local incB = mkBtn("+", 3)
    valL:GetPropertyChangedSignal("TextBounds"):Connect(function()
        tween(valL, {Size = UDim2.new(0, math.max(valL.TextBounds.X + 12, 30), 1, 0)}, 0.2)
    end)
    box:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        local s = win._in3D and 1 or math.max(win.Scale.Scale, 0.01)
        resizeTitleLabels(titleLabel, descLabel, box.AbsoluteSize.X / s + 20)
    end)
    local api = {Value = math.clamp(options.Default or minV, minV, maxV)}
    local nudging = false
    local function refresh()
        valL.Text = snapper.format(api.Value) .. suffix
        tween(decB, {TextTransparency = api.Value <= minV and 0.6 or 0}, 0.15)
        tween(incB, {TextTransparency = api.Value >= maxV and 0.6 or 0}, 0.15)
    end
    function api:Set(v, silent)
        v = snapper.snap(tonumber(v) or minV)
        if v == api.Value then
            return
        end
        api.Value = v
        refresh()
        if not nudging then
            flashStroke(stroke)
        end
        if not silent then
            safeCall(options.Callback, v)
        end
    end
    function api:Get()
        return api.Value
    end
    local function nudge(d)
        nudging = true
        api:Set(api.Value + d * step)
        nudging = false
        tween(boxStroke, {Color = Theme.StrokeHover, Transparency = 0.08}, 0.08)
        task.delay(0.12, function()
            tween(boxStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.28}, 0.2)
        end)
    end
    local function bindRep(b, d)
        local pc = 0
        local h = false
        bindPress(b, function(i)
            if not isPointerPress(i) then
                return
            end
            pc += 1
            local cp = pc
            h = true
            nudge(d)
            task.delay(0.4, function()
                while h and pc == cp and not api.Locked and not api._destroyed and b.Parent do
                    nudge(d)
                    task.wait(0.07)
                end
            end)
        end)
        b.InputEnded:Connect(function(i)
            if isPointerPress(i) then
                h = false
            end
        end)
        win:_listen("Ended", function(i)
            if isPointerPress(i) then
                h = false
            end
        end, api)
        b.MouseLeave:Connect(function()
            h = false
        end)
    end
    bindRep(decB, -1)
    bindRep(incB, 1)
    refresh()
    task.defer(function()
        valL.Size = UDim2.new(0, math.max(valL.TextBounds.X + 12, 30), 1, 0)
    end)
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
    local top = options.Desc and (ROW_HEIGHT_WITH_DESC - 38) / 2 - 2 or 12
    createLabel({Name = "Title", Position = UDim2.fromOffset(14, top), Size = UDim2.new(1, -110, 0, 18), Text = options.Name or "Progress", Parent = frame})
    if options.Desc then
        createLabel({
            Name = "Desc",
            Position = UDim2.fromOffset(14, top + 20),
            Size = UDim2.new(1, -110, 0, 17),
            Text = options.Desc,
            TextSize = 13,
            FontFace = Fonts.Regular,
            TextColor3 = Theme.Muted,
            Parent = frame
        })
    end
    local valL = createLabel({
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, top),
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
        BackgroundTransparency = 0.24,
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
    local fg = addGradient(fill, (options.Color or Theme.Accent):Lerp(Color3.new(1, 1, 1), 0.24), options.Color or Theme.Accent, 0)
    local api = {Value = math.clamp(options.Default or 0, 0, 1)}
    local formatter = options.Format
    local function refresh(d)
        tween(fill, {Size = UDim2.new(api.Value, 0, 1, 0)}, d, Enum.EasingStyle.Quint)
        valL.Text = type(formatter) == "function" and tostring(formatter(api.Value)) or string.format("%d%%", math.floor(api.Value * 100 + 0.5))
    end
    function api:Set(v, silent)
        v = math.clamp(tonumber(v) or 0, 0, 1)
        if v == api.Value then
            return
        end
        api.Value = v
        refresh(0.38)
        if not silent then
            safeCall(options.Callback, v)
        end
    end
    function api:Get()
        return api.Value
    end
    function api:SetColor(c)
        fg.Color = ColorSequence.new(c:Lerp(Color3.new(1, 1, 1), 0.24), c)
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
        Callback = function(text, ep)
            if ep and string.len(text) > 0 then
                manager:Save(text)
            end
        end
    })
    local configDropdown = self:Dropdown({
        Name = "Saved configs",
        Options = window:ListConfigs(),
        Default = window.ConfigName,
        Callback = function(sel)
            if sel then
                nameInput:Set(sel, true)
            end
        end
    })
    function manager:Refresh()
        configDropdown:Refresh(window:ListConfigs(), true)
    end
    function manager:Save(cn)
        cn = cn or configDropdown:Get() or window.ConfigName
        local ok, err = window:SaveConfig(cn)
        manager:Refresh()
        if ok then
            configDropdown:Set(window.ConfigName, true)
        end
        window:Notify({
            Title = ok and "Config saved" or "Save failed",
            Content = ok and window.ConfigName or tostring(err),
            Type = ok and "Success" or "Error",
            Duration = 3
        })
    end
    function manager:Load(cn)
        cn = cn or configDropdown:Get()
        if not cn then
            return
        end
        local ok, err = window:LoadConfig(cn)
        window:Notify({
            Title = ok and "Config loaded" or "Load failed",
            Content = ok and cn or tostring(err),
            Type = ok and "Success" or "Error",
            Duration = 3
        })
    end
    function manager:Delete(cn)
        cn = cn or configDropdown:Get()
        if not cn then
            return
        end
        local ok, err = window:DeleteConfig(cn)
        manager:Refresh()
        window:Notify({
            Title = ok and "Config deleted" or "Delete failed",
            Content = ok and cn or tostring(err),
            Type = ok and "Info" or "Error",
            Duration = 3
        })
    end
    self:Button({
        Name = "Save",
        Desc = "Writes every flagged element to the selected name",
        Icon = "save",
        Style = "Primary",
        Callback = function()
            local t = nameInput:Get()
            manager:Save(string.len(t) > 0 and t or nil)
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
            local s = configDropdown:Get()
            if not s then
                return
            end
            window:Confirm({
                Title = "Delete config",
                Content = "Remove " .. s .. "? This cannot be undone.",
                Icon = "trash-2",
                ConfirmText = "Delete",
                Callback = function()
                    manager:Delete(s)
                end
            })
        end
    })
    self:Toggle({
        Name = "Auto save",
        Desc = "Save whenever a flagged element changes",
        Default = window._autoSaveEnabled,
        Callback = function(e)
            window:SetAutoSave(e)
        end
    })
    return manager
end

function Tab:Select()
    self.Window:SelectTab(self)
end

for name, method in pairs(table.clone(Tab)) do
    if type(method) == "function" and name:sub(1, 1) ~= "_" and name:sub(1, 6) ~= "Create" and name ~= "Select" then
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
    local ok, info = pcall(function()
        return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
    end)
    return (ok and type(info) == "table" and info.Name) and info.Name or "Unknown game"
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
    CA = "Canada",
    VN = "Vietnam"
}

local function fetchServerRegion(onResult)
    task.spawn(function()
        local reqFn = request or http_request or (syn and syn.request) or (http and http.request)
        local region = nil
        if type(reqFn) == "function" then
            pcall(function()
                local res = reqFn({Url = "https://ipinfo.io/json", Method = "GET"})
                local body = type(res) == "table" and (res.Body or res.body) or nil
                if type(body) == "string" then
                    local d = HttpService:JSONDecode(body)
                    if type(d) == "table" and d.country then
                        local cn = COUNTRY_NAMES[d.country] or d.country
                        region = d.city and (d.city .. ", " .. cn) or cn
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

local NOTIFICATION_ICONS = {
    Info = "info",
    Success = "circle-check",
    Warning = "triangle-alert",
    Error = "circle-x"
}

local Window = {}
Window.__index = Window

function Library:SetAccent(color)
    if typeof(color) ~= "Color3" then
        return
    end
    local hue, sat, bri = Color3.toHSV(color)
    Theme.Accent = color
    Theme.AccentText = Color3.fromHSV(hue, math.min(sat, 1), math.min(bri * 0.78, 0.28))
    Theme.AccentSoft = color:Lerp(Color3.new(1, 1, 1), 0.72)
    Theme.Glow = color:Lerp(Color3.new(1, 1, 1), 0.72)
    Theme.GlassEdgeBottom = color:Lerp(Color3.new(1, 1, 1), 0.76)
    Theme.StrokeHover = color:Lerp(Color3.new(1, 1, 1), 0.25)
    BUTTON_STYLE_COLORS.Primary = color
    NOTIFICATION_COLORS.Info = color
    for _, w in ipairs(Library.Windows) do
        if w._applyAccentTheme then
            w:_applyAccentTheme()
        end
    end
end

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
    local reg
    pcall(function()
        local env = (type(getgenv) == "function" and getgenv()) or shared or _G
        env.FrostGlassWindows = env.FrostGlassWindows or {}
        reg = env.FrostGlassWindows
    end)
    return reg or fallbackRegistry
end

local function removeStrayGuis(name)
    pcall(function()
        for _, c in ipairs(getGuiParent():GetChildren()) do
            if (c.Name == name and c:IsA("ScreenGui")) or (c.Name == name .. "_3DRig" and c:IsA("Folder")) then
                c:Destroy()
            end
        end
    end)
end

local function buildGlassAtmosphere(parent, window)
    local bgImage = create("ImageLabel", {
        Name = "CustomBackground",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = "",
        ImageTransparency = 1 - (window.BgOpacity or 0.85),
        ScaleType = window.BgScaleType or Enum.ScaleType.Stretch,
        Visible = false,
        ZIndex = -2,
        Parent = parent
    })
    local base, baseGradient = createGlassBackdropBase(parent, -1, window.LiquidGlass and 1 or 0)
    local nebulaA = create("ImageLabel", {
        Name = "NebulaAuroraA",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.16, 0.18),
        Size = UDim2.fromOffset(520, 420),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = rgb(255, 255, 255),
        ImageTransparency = 0.78,
        ZIndex = 0,
        Parent = parent
    })
    local nebulaB = create("ImageLabel", {
        Name = "NebulaAuroraB",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.86, 0.8),
        Size = UDim2.fromOffset(480, 380),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = rgb(208, 218, 234),
        ImageTransparency = 0.84,
        ZIndex = 0,
        Parent = parent
    })
    local causticC = create("ImageLabel", {
        Name = "CausticBloom",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.72, 0.24),
        Size = UDim2.fromOffset(380, 320),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = rgb(238, 232, 238),
        ImageTransparency = 0.88,
        ZIndex = 0,
        Parent = parent
    })
    loopTween(nebulaA, {Position = UDim2.fromScale(0.3, 0.28), ImageTransparency = 0.86}, 9.5)
    loopTween(nebulaB, {Position = UDim2.fromScale(0.72, 0.68), ImageTransparency = 0.9}, 11.5)
    loopTween(causticC, {Position = UDim2.fromScale(0.58, 0.36), ImageTransparency = 0.93}, 13.0)
    local sheenBand = createGlassSheenBand(parent, 0)
    local grain = createGlassGrain(parent, 0.94, 0)
    local motes = create("Frame", {Name = "Motes", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0, Parent = parent})
    createLightMote(motes, UDim2.new(0.18, 0, 0.14, 0), 34, Color3.new(1, 1, 1), 0)
    createLightMote(motes, UDim2.new(0.84, 0, 0.82, 0), 42, rgb(220, 228, 242), 1.4)
    local glarePrimary = create("ImageLabel", {
        Name = "GlassGlarePrimary",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.24, 0.16),
        Size = UDim2.fromOffset(480, 390),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = Color3.new(1, 1, 1),
        ImageTransparency = 0.62,
        ZIndex = 0,
        Parent = parent
    })
    local glareSecondary = create("ImageLabel", {
        Name = "GlassGlareSecondary",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.8, 0.84),
        Size = UDim2.fromOffset(390, 310),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = rgb(224, 232, 246),
        ImageTransparency = 0.78,
        ZIndex = 0,
        Parent = parent
    })
    local innerRim = create("Frame", {
        Name = "InnerMeniscus",
        Position = UDim2.fromOffset(1, 1),
        Size = UDim2.new(1, -2, 1, -2),
        BackgroundTransparency = 1,
        ZIndex = 3,
        Parent = parent
    })
    local innerCorner = addCorner(innerRim, UDim.new(0, BODY_RADIUS - 1))
    local innerStroke = addStroke(innerRim, Color3.new(1, 1, 1), 0.24, 1)
    local innerGrad = create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(0.32, rgb(216, 228, 244)),
            ColorSequenceKeypoint.new(0.6, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(1, rgb(236, 228, 236))
        }),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.04),
            NumberSequenceKeypoint.new(0.45, 0.62),
            NumberSequenceKeypoint.new(0.75, 0.28),
            NumberSequenceKeypoint.new(1, 0.1)
        }),
        Rotation = 128,
        Parent = innerStroke
    })
    local topBevel = createGlassTopEdge(parent, 4, 0.06)
    local bottomBevel = createGlassBottomEdge(parent, 4, 0.38)
    local bevelGlint = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.fromScale(-0.1, 0),
        Size = UDim2.new(0, 124, 1, 0),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 5,
        Parent = topBevel
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = bevelGlint
    })
    loopTween(bevelGlint, {Position = UDim2.fromScale(1.1, 0)}, 4.4)
    local portalLayer = create("Frame", {Name = "PortalFX", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 90, Parent = parent})
    return {
        BgImage = bgImage,
        Base = base,
        BaseGradient = baseGradient,
        NebulaA = nebulaA,
        NebulaB = nebulaB,
        CausticC = causticC,
        SheenBand = sheenBand,
        Grain = grain,
        Motes = motes,
        Glare = glarePrimary,
        GlareSecondary = glareSecondary,
        InnerGrad = innerGrad,
        InnerStroke = innerStroke,
        InnerCorner = innerCorner,
        TopBevel = topBevel,
        BottomBevel = bottomBevel,
        BevelGlint = bevelGlint,
        PortalLayer = portalLayer
    }
end

local function normalizeMode3D(mode)
    if mode == "Mouse Tilt (from 3D)" then
        return "Mouse Tilt (from 3D)"
    end
    return "Flat 2D"
end

local function getPrefsPath()
    return Library.CacheFolder .. "/ui_prefs.json"
end

Library.Window = function(_, options)
    local DEFAULT_NAME = "FrostGlassUI"
    options = normalizeOptions(options, {Name = "Title", LoadingSubtitle = "Subtitle", ToggleUIKeybind = "Keybind"})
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
        local prev = registry[instanceKey]
        if prev and not prev._destroyed and prev.Gui and prev.Gui.Parent then
            if instanceMode == "Reuse" then
                prev:Restore()
                return NullWindow, true
            end
            if not pcall(function()
                prev:Destroy()
            end) then
                pcall(function()
                    prev.Gui:Destroy()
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
    local guiParent = options.Parent or getGuiParent()
    local window = setmetatable({
        Tabs = {},
        Flags = {},
        CurrentTab = nil,
        Open = true,
        State = "Open",
        Keybind = toggleKey,
        LiquidGlass = options.LiquidGlass ~= false,
        GlassOpacity = math.clamp(tonumber(options.GlassOpacity) or 0.42, 0, 0.72),
        BgOpacity = math.clamp(tonumber(options.BackgroundOpacity) or 0.85, 0, 1),
        BgScaleType = Enum.ScaleType.Stretch,
        BgScaleName = "Stretch",
        BgSource = "",
        HasCustomBg = false,
        AccentName = "Obsidian",
        Mode3D = normalizeMode3D(options.Mode3D or "Flat 2D"),
        TiltStrength = math.clamp(tonumber(options.TiltStrength) or 1, 0, 2),
        UserScale = math.clamp(tonumber(options.UserScale) or 1, 0.7, 1.25),
        FeatureHUDEnabled = options.FeatureHUD == true,
        HUDShowKeybinds = options.HUDShowKeybinds ~= false,
        _hudEntries = {},
        _hudRows = {},
        _in3D = false,
        _showingSettings = false,
        _transitioning = false,
        _draggingControl = false,
        _animatingHide = false,
        _tiltPitch = 0,
        _tiltYaw = 0,
        _hoverLift = 0,
        _bgToken = 0,
        _indY = nil,
        _indVel = 0,
        _indTargetY = nil,
        _glassCards = {},
        _settingsSync = {},
        _connections = {},
        _controls = {},
        _inputListeners = {Began = {}, Changed = {}, Ended = {}, Render = {}},
        _frameSteps = {},
        _stateGeneration = 0,
        _toastGroups = {},
        _unread = 0,
        _guiParent = guiParent,
        _windowName = options.Name or DEFAULT_NAME,
        _destroyed = false
    }, Window)

    local function dispatch(eventName)
        return function(...)
            for _, l in ipairs(window._inputListeners[eventName]) do
                l(...)
            end
        end
    end
    local dispatchRender = dispatch("Render")
    table.insert(window._connections, RunService.RenderStepped:Connect(function(rawDt)
        local dt = math.min(rawDt, 0.05)
        dispatchRender(dt)
        for _, step in ipairs(window._frameSteps) do
            step(dt)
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
    window._defaultSize = windowSize
    local rootScale = create("UIScale", {Parent = root})
    window.Scale = rootScale
    local shadow = createShadow(root, 30, 0.85, 0, 6)
    shadow.Visible = false
    window.Shadow = shadow

    local body = create("CanvasGroup", {
        Name = "Body",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.GlassTint,
        BackgroundTransparency = window.LiquidGlass and window.GlassOpacity or 0,
        BorderSizePixel = 0,
        Parent = root
    })
    window.Body = body
    window._frontScale = create("UIScale", {Name = "PortalScale", Scale = 1, Parent = body})
    window._bodyCorner = addCorner(body, UDim.new(0, BODY_RADIUS))
    window.BodyStroke = addStroke(body, Color3.new(1, 1, 1), 0.06, 1.6)
    window.BodyStrokeGradient = addFresnelGradient(window.BodyStroke, 42, 0.02, 0.56)
    window._frontAtmo = buildGlassAtmosphere(body, window)

    local sidebar = create("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, 178, 1, 0),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = window.LiquidGlass and 0.68 or 0.3,
        BorderSizePixel = 0,
        ZIndex = 1,
        Parent = body
    })
    window._sidebar = sidebar
    create("Frame", {
        Position = UDim2.new(0, 178, 0, 0),
        Size = UDim2.new(0, 1, 1, 0),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.52,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = body
    })
    local header = create("Frame", {Name = "Header", Size = UDim2.new(1, 0, 0, 76), BackgroundTransparency = 1, Parent = sidebar})
    local logoBadge = create("Frame", {
        Position = UDim2.fromOffset(16, 16),
        Size = UDim2.fromOffset(44, 44),
        BackgroundColor3 = Theme.Accent,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        Parent = header
    })
    window._logoBadge = logoBadge
    addCorner(logoBadge, UDim.new(0, 14))
    addStroke(logoBadge, Color3.new(1, 1, 1), 0.45, 1.2)
    local logoHolder = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(26, 22),
        BackgroundTransparency = 1,
        Parent = logoBadge
    })
    local logo = create("ImageLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = "",
        ImageColor3 = Theme.OnAccent,
        ScaleType = Enum.ScaleType.Fit,
        Parent = logoHolder
    })
    applyIcon(logo, options.Icon or Assets.Logo)
    window._logo = logo
    window._titleLabel = createLabel({
        Position = UDim2.fromOffset(70, 21),
        Size = UDim2.new(1, -78, 0, 20),
        Text = options.Title or "Frost Glass",
        TextSize = 19,
        FontFace = Fonts.Bold,
        Parent = header
    })
    window._subtitleLabel = createLabel({
        Position = UDim2.fromOffset(70, 42),
        Size = UDim2.new(1, -78, 0, 14),
        Text = options.Subtitle or "liquid glass interface",
        TextSize = 12,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        Parent = header
    })
    local tabList = create("ScrollingFrame", {
        Name = "Tabs",
        Position = UDim2.fromOffset(0, 84),
        Size = UDim2.new(1, 0, 1, -124),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 0,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(),
        Parent = sidebar
    })
    window.TabList = tabList
    if isTouch then
        tabList:SetAttribute("NoDrag", true)
    end
    addPadding(tabList, 14, 14, 4, 4)
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = tabList})

    local indicator = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.fromOffset(150, 38),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 0,
        Parent = sidebar
    })
    addCorner(indicator, UDim.new(0, 13))
    window._indicatorGradient = addGradient(indicator, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.16), Theme.Accent, 90)
    addStroke(indicator, Color3.new(1, 1, 1), 0.5, 1.2)
    createGlassTopEdge(indicator, 1, 0.28)
    local activeRail = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(3, 18),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.1,
        BorderSizePixel = 0,
        ZIndex = 1,
        Parent = indicator
    })
    addCorner(activeRail, UDim.new(1, 0))
    window.Indicator = indicator
    local lastCanvasY = tabList.CanvasPosition.Y
    table.insert(window._frameSteps, function(dt)
        local cy = tabList.CanvasPosition.Y
        if cy ~= lastCanvasY and window.CurrentTab and window._introDone then
            lastCanvasY = cy
            local iy = window:_indicatorY(window.CurrentTab)
            local sc = window._in3D and 1 or math.max(window.Scale.Scale, 0.01)
            indicator.Visible = iy > tabList.Position.Y.Offset and iy < tabList.Position.Y.Offset + tabList.AbsoluteSize.Y / sc
            window._indY = iy
            window._indTargetY = nil
            window._indVel = 0
            indicator.Position = UDim2.fromOffset(14, iy)
            indicator.Size = UDim2.fromOffset(150, 38)
            return
        end
        if window._indTargetY ~= nil and indicator.Visible and not window._destroyed then
            if window._indY == nil then
                window._indY = window._indTargetY
                window._indVel = 0
            end
            local diff = window._indTargetY - window._indY
            window._indVel = (window._indVel + diff * 340 * dt) * math.exp(-24 * dt)
            window._indY += window._indVel * dt
            local stretch = math.clamp(math.abs(window._indVel) * 0.02, 0, 12)
            indicator.Position = UDim2.fromOffset(14 + stretch * 0.18, window._indY)
            indicator.Size = UDim2.fromOffset(150 - stretch * 0.36, 38 + stretch)
            if math.abs(diff) < 0.08 and math.abs(window._indVel) < 0.5 then
                window._indY = window._indTargetY
                window._indTargetY = nil
                window._indVel = 0
                indicator.Position = UDim2.fromOffset(14, window._indY)
                indicator.Size = UDim2.fromOffset(150, 38)
            end
        end
    end)

    local footer = create("Frame", {Position = UDim2.new(0, 18, 1, -38), Size = UDim2.new(1, -36, 0, 22), BackgroundTransparency = 1, Parent = sidebar})
    local keyChip = create("Frame", {
        Size = UDim2.fromOffset(0, 22),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.22,
        BorderSizePixel = 0,
        Parent = footer
    })
    addCorner(keyChip, UDim.new(0, 7))
    addStroke(keyChip, Color3.new(1, 1, 1), 0.25)
    addPadding(keyChip, 8, 8)
    window._keyChipLabel = createLabel({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = getKeyName(toggleKey),
        TextSize = 11,
        FontFace = Fonts.Bold,
        TextColor3 = Theme.AccentText,
        TextTruncate = Enum.TextTruncate.None,
        Parent = keyChip
    })
    local hintLabel = createLabel({
        Size = UDim2.new(1, -18, 1, 0),
        Text = isTouch and "tap icon" or "to hide",
        TextSize = 12,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        Parent = footer
    })
    local statusDot = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(6, 6),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Parent = footer
    })
    addCorner(statusDot, UDim.new(1, 0))
    window._statusDot = statusDot
    loopTween(statusDot, {BackgroundTransparency = 0.65}, 1.8)
    local function posHint()
        local scale = window._in3D and 1 or math.max(window.Scale.Scale, 0.01)
        hintLabel.Position = UDim2.fromOffset(keyChip.AbsoluteSize.X / scale + 8, 0)
    end
    keyChip:GetPropertyChangedSignal("AbsoluteSize"):Connect(posHint)
    task.defer(posHint)

    local content = create("Frame", {
        Name = "Content",
        Position = UDim2.fromOffset(179, 0),
        Size = UDim2.new(1, -179, 1, 0),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        ZIndex = 1,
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

    local function createHeaderButton(ox)
        local b = create("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, ox, 0, 31),
            Size = UDim2.fromOffset(34, 34),
            BackgroundColor3 = Theme.Card,
            BackgroundTransparency = 0.28,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 10,
            Parent = content
        })
        addCorner(b, UDim.new(1, 0))
        local s = addStroke(b, Color3.new(1, 1, 1), 0.24, 1.2)
        attachPressFeedback(b)
        return b, s
    end

    local closeButton, closeStroke = createHeaderButton(-14)
    local closeLabel = createLabel({
        Size = UDim2.fromScale(1, 1),
        Position = UDim2.fromOffset(0, -1),
        Text = "×",
        TextSize = 24,
        FontFace = Fonts.Bold,
        TextColor3 = Theme.Muted,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        ZIndex = 11,
        Parent = closeButton
    })
    bindHover(closeButton, function()
        tween(closeButton, {BackgroundTransparency = 0.08}, 0.14)
        tween(closeStroke, {Color = Color3.new(1, 1, 1), Transparency = 0}, 0.14)
        tween(closeLabel, {TextColor3 = Theme.Error}, 0.14)
    end, function()
        tween(closeButton, {BackgroundTransparency = 0.28}, 0.24)
        tween(closeStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.24}, 0.24)
        tween(closeLabel, {TextColor3 = Theme.Muted}, 0.24)
    end)
    bindClick(closeButton, function()
        window:Toggle(false)
        window:_hintReopen()
    end)
    window:_bindTooltip(closeButton, function()
        return "Hide  -  press " .. getKeyName(window.Keybind) .. " to show"
    end)

    local minimizeButton, minimizeStroke = createHeaderButton(-54)
    local minimizeCaret = createCaret(minimizeButton, Theme.Muted, 16, 11)
    bindHover(minimizeButton, function()
        tween(minimizeButton, {BackgroundTransparency = 0.08}, 0.14)
        tween(minimizeStroke, {Color = Color3.new(1, 1, 1), Transparency = 0}, 0.14)
        minimizeCaret:SetColor(Theme.Accent, 0.14)
        tween(minimizeCaret.Holder, {Position = UDim2.new(0.5, 0, 0.5, -2)}, 0.14)
    end, function()
        tween(minimizeButton, {BackgroundTransparency = 0.28}, 0.24)
        tween(minimizeStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.24}, 0.24)
        minimizeCaret:SetColor(Theme.Muted, 0.24)
        tween(minimizeCaret.Holder, {Position = UDim2.fromScale(0.5, 0.5)}, 0.24)
    end)
    bindClick(minimizeButton, function()
        window:Collapse(true)
    end)
    window:_bindTooltip(minimizeButton, "Collapse to top bar")
    window.MinimizeButton = minimizeButton

    local cursorButton, cursorStroke = createHeaderButton(-94)
    local cursorIcon = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(16, 16),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Muted,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 11,
        Parent = cursorButton
    })
    applyIcon(cursorIcon, "mouse-pointer-2")
    window.CloudCursorEnabled = false
    window._cursorIconSet = function(active)
        tween(cursorIcon, {ImageColor3 = active and Theme.Accent or Theme.Muted}, 0.2)
        tween(cursorStroke, {
            Color = active and Theme.Accent or Color3.new(1, 1, 1),
            Transparency = active and 0.06 or 0.24
        }, 0.2)
        if window._settingsSync.CloudCursor then
            window._settingsSync.CloudCursor(active)
        end
    end
    bindHover(cursorButton, function()
        tween(cursorButton, {BackgroundTransparency = 0.08}, 0.14)
        tween(cursorStroke, {Color = Color3.new(1, 1, 1), Transparency = 0}, 0.14)
    end, function()
        tween(cursorButton, {BackgroundTransparency = 0.28}, 0.24)
        tween(cursorStroke, {
            Color = window.CloudCursorEnabled and Theme.Accent or Color3.new(1, 1, 1),
            Transparency = window.CloudCursorEnabled and 0.06 or 0.24
        }, 0.24)
    end)
    bindClick(cursorButton, function()
        playSound("Click")
        window:SetCloudCursor(not window.CloudCursorEnabled)
    end)
    bindRightClick(cursorButton, function()
        playSound("Click")
        window:NextCursorStyle()
    end)
    window:_bindTooltip(cursorButton, function()
        return (window.CloudCursorEnabled and "Frost cursor: on" or "Frost cursor: off") .. "  -  right-click style"
    end)
    if isTouch then
        cursorButton.Visible = false
    end

    local settingsButton, settingsStroke = createHeaderButton(-134)
    local settingsIcon = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(17, 17),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Muted,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 11,
        Parent = settingsButton
    })
    applyIcon(settingsIcon, "settings")
    if settingsIcon.Image == "" then
        settingsIcon:Destroy()
        settingsIcon = nil
        createLabel({
            Size = UDim2.fromScale(1, 1),
            Text = "⚙",
            TextSize = 17,
            TextColor3 = Theme.Muted,
            TextXAlignment = Enum.TextXAlignment.Center,
            ZIndex = 11,
            Parent = settingsButton
        })
    end
    window._settingsIcon = settingsIcon
    bindHover(settingsButton, function()
        tween(settingsButton, {BackgroundTransparency = 0.08}, 0.14)
        tween(settingsStroke, {Color = Color3.new(1, 1, 1), Transparency = 0}, 0.14)
        if settingsIcon then
            tween(settingsIcon, {ImageColor3 = Theme.Accent, Rotation = 90}, 0.4, Enum.EasingStyle.Quint)
        end
    end, function()
        tween(settingsButton, {BackgroundTransparency = 0.28}, 0.24)
        tween(settingsStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.24}, 0.24)
        if settingsIcon then
            tween(settingsIcon, {ImageColor3 = Theme.Muted, Rotation = 0}, 0.4, Enum.EasingStyle.Quint)
        end
    end)
    bindClick(settingsButton, function()
        window:OpenSettings(true, settingsButton)
    end)
    window:_bindTooltip(settingsButton, "Open Settings")
    window.SettingsButton = settingsButton

    local dockTrack = create("TextButton", {
        Name = "DockToggle",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -176, 0, 31),
        Size = UDim2.fromOffset(50, 28),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        Active = true,
        Selectable = false,
        ZIndex = 10,
        Parent = content
    })
    window._dockTrack = dockTrack
    addCorner(dockTrack, UDim.new(1, 0))
    addStroke(dockTrack, Color3.new(1, 1, 1), 0.3, 1.3)
    local dockKnob = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 26, 0.5, 0),
        Size = UDim2.fromOffset(20, 20),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 11,
        Parent = dockTrack
    })
    addCorner(dockKnob, UDim.new(1, 0))
    local dockDot = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(7, 7),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Active = false,
        ZIndex = 12,
        Parent = dockKnob
    })
    addCorner(dockDot, UDim.new(1, 0))
    window._dockDot = dockDot

    local lastDockToggleAt = 0
    local function toggleDock()
        local now = os.clock()
        if now - lastDockToggleAt < 0.08 then
            return
        end
        lastDockToggleAt = now
        local en = not window.CollapseEnabled
        playSound(en and "ToggleOn" or "ToggleOff")
        window:SetCollapseEnabled(en)
        if en then
            burstSparks(dockTrack, Theme.Accent)
        end
    end
    buttonClicks[dockTrack] = toggleDock
    dockTrack.Activated:Connect(function()
        nativeClickTimes[dockTrack] = os.clock()
        toggleDock()
    end)
    dockTrack.MouseButton1Click:Connect(function()
        nativeClickTimes[dockTrack] = os.clock()
        toggleDock()
    end)

    local function layoutHeaderButtons(instant)
        local dur = instant and 0 or 0.34
        local x = -14
        local gap = 6
        local function place(btn, w, extra)
            local pos = UDim2.new(1, x, 0, 31)
            if dur <= 0 then
                btn.Position = pos
            else
                tween(btn, {Position = pos}, dur, Enum.EasingStyle.Quint)
            end
            x -= (w + gap + (extra or 0))
        end
        place(closeButton, 34)
        if minimizeButton.Visible then
            place(minimizeButton, 34)
        end
        if cursorButton.Visible then
            place(cursorButton, 34)
        end
        place(settingsButton, 34, 2)
        place(dockTrack, 50)
        local reserve = math.abs(x) + 12
        for _, tab in ipairs(window.Tabs) do
            if tab._titleLabel then
                tab._titleLabel.Size = UDim2.new(1, -reserve, 0, 24)
            end
            if tab._descLabel then
                tab._descLabel.Size = UDim2.new(1, -reserve, 0, 16)
            end
        end
    end
    window._layoutHeaderButtons = layoutHeaderButtons
    window._collapseUiSet = function(enabled, instant)
        local d = instant and 0 or 0.3
        tween(dockTrack, {BackgroundColor3 = enabled and Theme.Accent or Theme.Track}, d)
        tween(dockKnob, {Position = enabled and UDim2.new(0, 26, 0.5, 0) or UDim2.new(0, 4, 0.5, 0)}, d, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        tween(dockDot, {BackgroundColor3 = enabled and Theme.Accent or Theme.Muted}, d)
        minimizeButton.Visible = enabled
        layoutHeaderButtons(instant)
        if window._settingsSync.CollapseEnabled then
            window._settingsSync.CollapseEnabled(enabled)
        end
    end
    window:_bindTooltip(dockTrack, function()
        return window.CollapseEnabled and "Taskbar collapse: on  -  click to turn off" or "Taskbar collapse: off  -  click to turn on"
    end)

    window:_buildSettingsBody(options)

    local notifyHolder = create("Frame", {
        Name = "Notifications",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -20, 1, -20),
        Size = UDim2.new(0, 298, 1, -40),
        BackgroundTransparency = 1,
        Parent = gui
    })
    table.insert(window._connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        notifyHolder.Size = UDim2.new(0, math.min(298, gui.AbsoluteSize.X - 40), 1, -40)
    end))
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Bottom,
        Padding = UDim.new(0, 8),
        Parent = notifyHolder
    })
    window.NotifyHolder = notifyHolder
    window._notifyOrder = 0
    window._toasts = {}
    window.MaxNotifications = options.MaxNotifications or 4
    window._effectLayer = create("Frame", {Name = "Effects", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 60, Parent = body})
    window.ClickEffect = options.ClickEffect ~= false
    window._controlsDirty = true
    table.insert(window._connections, body.DescendantAdded:Connect(function(d)
        if d.Parent ~= window._effectLayer then
            window._controlsDirty = true
        end
    end))
    table.insert(window._connections, body.DescendantRemoving:Connect(function(d)
        if d.Parent ~= window._effectLayer then
            window._controlsDirty = true
        end
    end))
    table.insert(window._connections, window.SettingsBody.DescendantAdded:Connect(function(d)
        if d.Parent ~= window._settingsEffectLayer then
            window._controlsDirty = true
        end
    end))
    table.insert(window._connections, window.SettingsBody.DescendantRemoving:Connect(function(d)
        if d.Parent ~= window._settingsEffectLayer then
            window._controlsDirty = true
        end
    end))

    window:_createFeatureHUD(options)
    window:_enableLive3DStep()
    window:_bind3DInputFallback()
    window:_createTaskbar(options)
    window:_createBackdrop(options)
    window:_updateGlassAppearance()
    window:_updateBackdrop()
    window:_enableDrag()
    window:_enableClickEffects()
    window.MaxSize = options.MaxSize
    window.KeepOnScreen = options.KeepOnScreen ~= false
    window:_enableResize(options.MinSize or Vector2.new(480, 360))
    local sav = options.ConfigurationSaving
    if type(sav) == "table" and sav.Enabled ~= false then
        window.ConfigFolder = sav.FolderName or DEFAULT_NAME
        window.ConfigName = sav.FileName or "default"
        window._autoSaveEnabled = sav.AutoSave == true
    else
        window.ConfigFolder = DEFAULT_NAME
        window.ConfigName = "default"
        window._autoSaveEnabled = false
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
                local wc = window._consumedKey == input.KeyCode and os.clock() - (window._consumedAt or 0) < 0.2
                window._consumedKey = nil
                if not wc and not window._destroyed then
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
    gui.Parent = guiParent
    startPointerCalibration(gui)
    rootScale.Scale = 0.9
    body.GroupTransparency = 1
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
    window.CursorStyle = options.CursorStyle or "Random"
    if options.CloudCursor == true then
        window:SetCloudCursor(true)
    end
    if options.Background then
        window:SetBackground(options.Background)
    end
    window:_syncLoops()
    return window, false
end

Library.CreateWindow = Library.Window

function Window:_createFeatureHUD(options)
    local hud = create("CanvasGroup", {
        Name = "ActiveFeatureHUD",
        Position = options.HUDPosition or UDim2.new(0, 18, 0, isTouch and 68 or 18),
        Size = UDim2.fromOffset(isTouch and 172 or 188, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = Theme.GlassTint,
        BackgroundTransparency = 0.28,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        Visible = false,
        ZIndex = 36,
        Parent = self.Gui
    })
    addCorner(hud, UDim.new(0, 14))
    local hudStroke = addStroke(hud, Color3.new(1, 1, 1), 0.1, 1.4)
    addFresnelGradient(hudStroke, 42, 0.04, 0.56)
    createGlassBackdropBase(hud, -1, 1)
    createGlassSheenBand(hud, 0)
    createGlassGrain(hud, 0.94, 0)
    createGlassTopEdge(hud, 3, 0.08)
    createGlassBottomEdge(hud, 3, 0.44)

    local inner = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        ZIndex = 2,
        Parent = hud
    })
    addPadding(inner, 10, 10, 8, 9)
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = inner})

    local hdr = create("Frame", {Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, LayoutOrder = 0, Parent = inner})
    local dot = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(6, 6),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Parent = hdr
    })
    addCorner(dot, UDim.new(1, 0))
    loopTween(dot, {BackgroundTransparency = 0.55}, 1.6)
    createLabel({
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -44, 1, 0),
        Text = "ACTIVE",
        TextSize = 10,
        FontFace = Fonts.Bold,
        TextColor3 = Theme.Text,
        Parent = hdr
    })
    local countChip = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(20, 16),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Parent = hdr
    })
    addCorner(countChip, UDim.new(1, 0))
    local countLabel = createLabel({
        Size = UDim2.fromScale(1, 1),
        Text = "0",
        TextSize = 9,
        FontFace = Fonts.Bold,
        TextColor3 = Theme.OnAccent,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        Parent = countChip
    })

    local listFrame = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = 1,
        Parent = inner
    })
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3), Parent = listFrame})
    local emptyLbl = createLabel({
        Size = UDim2.new(1, 0, 0, 16),
        Text = "Idle",
        TextSize = 11,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        LayoutOrder = 2,
        Parent = inner
    })

    local dragging = false
    local grabOffset = Vector2.zero
    hud.InputBegan:Connect(function(input)
        if isPointerPress(input) and hud.Visible then
            dragging = true
            grabOffset = getPointerPosition() - hud.AbsolutePosition
        end
    end)
    table.insert(self._connections, UserInputService.InputChanged:Connect(function(input)
        if not dragging or not isPointerMove(input) then
            return
        end
        local p = getPointerPosition() - grabOffset - self.Gui.AbsolutePosition
        hud.Position = UDim2.fromOffset(
            math.clamp(p.X, 4, math.max(self.Gui.AbsoluteSize.X - hud.AbsoluteSize.X - 4, 4)),
            math.clamp(p.Y, 4, math.max(self.Gui.AbsoluteSize.Y - hud.AbsoluteSize.Y - 4, 4))
        )
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if isPointerPress(input) then
            dragging = false
        end
    end))

    self._hud = hud
    self._hudList = listFrame
    self._hudCount = countLabel
    self._hudCountChip = countChip
    self._hudDot = dot
    self._hudEmpty = emptyLbl
    if self.FeatureHUDEnabled then
        hud.Visible = true
        tween(hud, {GroupTransparency = 0}, 0.3)
    end
end

function Window:RefreshFeatureHUD()
    if not self or self._destroyed or not self._hudList or not self._hudList.Parent then
        return
    end
    if not self._hudEntries then
        return
    end
    for _, row in ipairs(self._hudRows or {}) do
        row:Destroy()
    end
    self._hudRows = {}
    local activeItems = {}
    for _, entry in ipairs(self._hudEntries) do
        local api = entry.API
        if api and not api._destroyed then
            if entry.Kind == "Toggle" and api.Value == true then
                table.insert(activeItems, {Name = entry.Name, Badge = "ON", Active = true})
            elseif entry.Kind == "Keybind" and api.Value ~= nil then
                if api.Held == true or self.HUDShowKeybinds then
                    table.insert(activeItems, {Name = entry.Name, Badge = getKeyName(api.Value), Active = api.Held == true})
                end
            end
        end
    end
    local count = rawlen(activeItems)
    if self._hudCount and self._hudCount.Parent then
        self._hudCount.Text = tostring(count)
    end
    if self._hudEmpty and self._hudEmpty.Parent then
        self._hudEmpty.Visible = count == 0
    end
    for idx, item in ipairs(activeItems) do
        local row = create("Frame", {
            Size = UDim2.new(1, 0, 0, 22),
            BackgroundColor3 = Theme.Card,
            BackgroundTransparency = item.Active and 0.18 or 0.44,
            BorderSizePixel = 0,
            LayoutOrder = idx,
            Parent = self._hudList
        })
        addCorner(row, UDim.new(0, 7))
        addStroke(row, Color3.new(1, 1, 1), item.Active and 0.24 or 0.5)
        createLabel({
            Position = UDim2.fromOffset(7, 0),
            Size = UDim2.new(1, -48, 1, 0),
            Text = item.Name,
            TextSize = 11,
            FontFace = item.Active and Fonts.Bold or Fonts.Regular,
            TextColor3 = item.Active and Theme.Text or Theme.Muted,
            Parent = row
        })
        local chip = create("Frame", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -4, 0.5, 0),
            Size = UDim2.fromOffset(0, 15),
            AutomaticSize = Enum.AutomaticSize.X,
            BackgroundColor3 = item.Active and Theme.Accent or Theme.Surface,
            BorderSizePixel = 0,
            Parent = row
        })
        addCorner(chip, UDim.new(0, 4))
        addPadding(chip, 5, 5)
        createLabel({
            Size = UDim2.new(0, 0, 1, 0),
            AutomaticSize = Enum.AutomaticSize.X,
            Text = item.Badge,
            TextSize = 9,
            FontFace = Fonts.Bold,
            TextColor3 = item.Active and Theme.OnAccent or Theme.Muted,
            TextTruncate = Enum.TextTruncate.None,
            Parent = chip
        })
        table.insert(self._hudRows, row)
    end
    if self._reopenStatusDot and self._reopenStatusDot.Parent then
        self._reopenStatusDot.Visible = count > 0 or (self._unread or 0) > 0
    end
end

function Window:SetFeatureHUD(enabled)
    if not self then
        return
    end
    self.FeatureHUDEnabled = enabled == true
    if not self._hud then
        return
    end
    if self.FeatureHUDEnabled then
        safeRefreshHUD(self)
        self._hud.Visible = true
        tween(self._hud, {GroupTransparency = 0}, 0.3, Enum.EasingStyle.Quint)
    else
        tween(self._hud, {GroupTransparency = 1}, 0.22)
        task.delay(0.24, function()
            if not self.FeatureHUDEnabled and self._hud then
                self._hud.Visible = false
            end
        end)
    end
    if self._settingsSync.FeatureHUD then
        self._settingsSync.FeatureHUD(self.FeatureHUDEnabled)
    end
end

function Window:SetHUDShowKeybinds(enabled)
    if not self then
        return
    end
    self.HUDShowKeybinds = enabled == true
    safeRefreshHUD(self)
end

function Window:_activeFace()
    return self._showingSettings and self.SettingsBody or self.Body
end

function Window:_syncShadowVisibility()
    if not self.Shadow then
        return
    end
    local show = (not self._in3D) and (not (not self.LiquidGlass and self.HasCustomBg)) and self.Open and (not self._animatingHide)
    self.Shadow.Visible = show
    if show then
        if self.LiquidGlass then
            self.Shadow.Position = UDim2.fromOffset(-30, -24)
            self.Shadow.Size = UDim2.new(1, 60, 1, 60)
            self.Shadow.ImageTransparency = 0.85
        else
            self.Shadow.Position = UDim2.fromOffset(-28, -22)
            self.Shadow.Size = UDim2.new(1, 56, 1, 56)
            self.Shadow.ImageTransparency = 0.72
        end
    end
end

function Window:_get3DGeometry()
    local camera = workspace.CurrentCamera
    if not camera then
        return nil
    end
    local vp = camera.ViewportSize
    local fov = math.rad(camera.FieldOfView)
    local dist = 2.05
    local studsPerPx = (2 * dist * math.tan(fov * 0.5)) / math.max(vp.Y, 1)
    local baseW = math.max(self.Root.Size.X.Offset, 100)
    local baseH = math.max(self.Root.Size.Y.Offset, 100)
    local fitScale = self._fitScale or 1
    local partW = baseW * fitScale * studsPerPx
    local partH = baseH * fitScale * studsPerPx
    local centerPx = self._centerPx or (vp * 0.5)
    local thickness = math.max(partH * 0.03, 0.022)
    local offX = (centerPx.X - vp.X * 0.5) * studsPerPx
    local offY = -(centerPx.Y - vp.Y * 0.5) * studsPerPx
    return camera, vp, dist, studsPerPx, baseW, baseH, partW, partH, thickness, offX, offY, centerPx
end

function Window:GetFacePointer()
    if self._in3D and self._rig3D and self._rig3D.Part and self._rig3D.Part.Parent then
        local camera = workspace.CurrentCamera
        if camera then
            local raw = UserInputService:GetMouseLocation()
            local part = self._rig3D.Part
            local faceCF = part.CFrame
            local faceNormal = -faceCF.LookVector
            local ray = camera:ViewportPointToRay(raw.X, raw.Y)
            local denom = ray.Direction:Dot(faceNormal)
            if math.abs(denom) > 0.0001 then
                local t = ((faceCF.Position + faceNormal * (part.Size.Z * 0.5)) - ray.Origin):Dot(faceNormal) / denom
                if t > 0 then
                    local lh = faceCF:PointToObjectSpace(ray.Origin + ray.Direction * t)
                    local canvas = self._rig3D.FrontGui.CanvasSize
                    return Vector2.new(
                        (lh.X / math.max(part.Size.X, 0.001) + 0.5) * canvas.X,
                        (0.5 - lh.Y / math.max(part.Size.Y, 0.001)) * canvas.Y
                    )
                end
            end
        end
    end
    return getPointerPosition()
end

function Window:_ensure3DRig()
    if self._rig3D then
        return self._rig3D
    end
    local folder = create("Folder", {Name = self._windowName .. "_3DRig", Parent = self._guiParent})
    local part = Instance.new("Part")
    part.Name = "FrostGlassSlab"
    part.Anchored = true
    part.CanCollide = false
    part.CanQuery = true
    part.CanTouch = false
    part.CastShadow = false
    part.Transparency = 1
    part.Size = Vector3.new(2, 1.5, 0.04)
    local frontGui = create("SurfaceGui", {
        Name = "FrontFace",
        Adornee = part,
        Face = Enum.NormalId.Back,
        AlwaysOnTop = true,
        Active = true,
        LightInfluence = 0,
        ResetOnSpawn = false,
        SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
        CanvasSize = Vector2.new(640, 480),
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        Enabled = false,
        Parent = folder
    })
    local function mkEdge(n, f, h)
        local eg = create("SurfaceGui", {
            Name = n,
            Adornee = part,
            Face = f,
            AlwaysOnTop = true,
            LightInfluence = 0,
            ResetOnSpawn = false,
            SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
            CanvasSize = h and Vector2.new(480, 18) or Vector2.new(18, 480),
            Enabled = false,
            Parent = folder
        })
        local rim = create("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BackgroundTransparency = 0.2,
            BorderSizePixel = 0,
            Parent = eg
        })
        create("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, rgb(252, 253, 255)),
                ColorSequenceKeypoint.new(0.45, rgb(210, 218, 232)),
                ColorSequenceKeypoint.new(1, rgb(252, 253, 255))
            }),
            Rotation = h and 0 or 90,
            Parent = rim
        })
        return eg
    end
    self._rig3D = {
        Folder = folder,
        Part = part,
        FrontGui = frontGui,
        LeftEdge = mkEdge("LeftEdge", Enum.NormalId.Left, false),
        RightEdge = mkEdge("RightEdge", Enum.NormalId.Right, false),
        TopEdge = mkEdge("TopEdge", Enum.NormalId.Top, true),
        BottomEdge = mkEdge("BottomEdge", Enum.NormalId.Bottom, true)
    }
    return self._rig3D
end

function Window:_enterLive3D()
    if self._in3D or self._destroyed or self._animatingHide then
        return false
    end
    local camera = workspace.CurrentCamera
    if not camera then
        return false
    end
    local rig = self:_ensure3DRig()
    local _, _, _, _, baseW, baseH = self:_get3DGeometry()
    rig.FrontGui.CanvasSize = Vector2.new(baseW, baseH)
    self.Body.Parent = rig.FrontGui
    self.SettingsBody.Parent = rig.FrontGui
    self.Body.Size = UDim2.fromScale(1, 1)
    self.SettingsBody.Size = UDim2.fromScale(1, 1)
    self.Body.Visible = not self._showingSettings
    self.SettingsBody.Visible = self._showingSettings
    rig.FrontGui.Enabled = true
    rig.Part.Parent = camera
    self._in3D = true
    self._controlsDirty = true
    self:_syncShadowVisibility()
    self:_updateBackdrop()
    return true
end

function Window:_exitLive3D()
    if not self._in3D then
        return
    end
    self._in3D = false
    if self._hovered3D then
        local h = buttonHovers[self._hovered3D]
        if h and h.Leave then
            safeCall(h.Leave)
        end
        self._hovered3D = nil
    end
    self.Body.Parent = self.Root
    self.SettingsBody.Parent = self.Root
    self.Body.Size = UDim2.fromScale(1, 1)
    self.SettingsBody.Size = UDim2.fromScale(1, 1)
    self.Body.Visible = not self._showingSettings
    self.SettingsBody.Visible = self._showingSettings
    if self._rig3D then
        self._rig3D.FrontGui.Enabled = false
        self._rig3D.LeftEdge.Enabled = false
        self._rig3D.RightEdge.Enabled = false
        self._rig3D.TopEdge.Enabled = false
        self._rig3D.BottomEdge.Enabled = false
        self._rig3D.Part.Parent = nil
    end
    self._tiltPitch = 0
    self._tiltYaw = 0
    self._hoverLift = 0
    if self.BodyStrokeGradient then
        self.BodyStrokeGradient.Rotation = 42
    end
    if self.SettingsStrokeGradient then
        self.SettingsStrokeGradient.Rotation = 138
    end
    self._controlsDirty = true
    self:_syncShadowVisibility()
    self:_updateBackdrop()
end

function Window:_enableLive3DStep()
    local glareParallax = Vector2.zero
    table.insert(self._frameSteps, function(dt)
        if not self.Open or not self._introDone or self._destroyed or self._animatingHide then
            return
        end
        local camera = workspace.CurrentCamera
        local want = self.Mode3D == "Mouse Tilt (from 3D)" and camera ~= nil
        if want and not self._in3D then
            self:_enterLive3D()
        elseif not want and self._in3D then
            self:_exitLive3D()
        end
        local activeAtmo = self._showingSettings and self._backAtmo or self._frontAtmo
        local activeGrad = self._showingSettings and self.SettingsStrokeGradient or self.BodyStrokeGradient
        if not self._in3D then
            if self.LiquidGlass and effectsEnabled then
                local pointer = getPointerPosition()
                local vp = camera and camera.ViewportSize or self.Gui.AbsoluteSize
                local centerPx = self._centerPx or (vp * 0.5)
                local halfW = math.max((self.Root.Size.X.Offset * (self._fitScale or 1)) * 0.5, 100)
                local halfH = math.max((self.Root.Size.Y.Offset * (self._fitScale or 1)) * 0.5, 100)
                local normX = math.clamp((pointer.X - centerPx.X) / math.max(halfW * 1.45, 220), -1, 1)
                local normY = math.clamp((pointer.Y - centerPx.Y) / math.max(halfH * 1.45, 180), -1, 1)
                glareParallax = glareParallax:Lerp(Vector2.new(normX, normY), 1 - math.exp(-dt * 8))
                if activeAtmo then
                    activeAtmo.Glare.Position = UDim2.fromScale(math.clamp(0.5 + glareParallax.X * 0.34, 0.08, 0.92), math.clamp(0.5 + glareParallax.Y * 0.34, 0.08, 0.92))
                    activeAtmo.GlareSecondary.Position = UDim2.fromScale(math.clamp(0.5 - glareParallax.X * 0.3, 0.08, 0.92), math.clamp(0.5 - glareParallax.Y * 0.3, 0.08, 0.92))
                    if activeAtmo.InnerGrad then
                        activeAtmo.InnerGrad.Rotation = math.deg(math.atan2(glareParallax.Y, glareParallax.X)) + 210
                    end
                end
                if activeGrad then
                    activeGrad.Rotation = math.deg(math.atan2(glareParallax.Y, glareParallax.X)) + 135
                end
            end
            return
        end
        local pointer = getPointerPosition()
        local vp = camera.ViewportSize
        local centerPx = self._centerPx or (vp * 0.5)
        local halfW = math.max((self.Root.Size.X.Offset * (self._fitScale or 1)) * 0.5, 100)
        local halfH = math.max((self.Root.Size.Y.Offset * (self._fitScale or 1)) * 0.5, 100)
        local normX = math.clamp((pointer.X - centerPx.X) / math.max(halfW * 1.4, 220), -1, 1)
        local normY = math.clamp((pointer.Y - centerPx.Y) / math.max(halfH * 1.4, 180), -1, 1)
        glareParallax = glareParallax:Lerp(Vector2.new(normX, normY), 1 - math.exp(-dt * 10))
        if activeAtmo and self.LiquidGlass then
            local gs = math.min(self.TiltStrength, 1.4)
            activeAtmo.Glare.Position = UDim2.fromScale(math.clamp(0.5 + glareParallax.X * 0.42 * gs, 0.05, 0.95), math.clamp(0.5 + glareParallax.Y * 0.42 * gs, 0.05, 0.95))
            activeAtmo.GlareSecondary.Position = UDim2.fromScale(math.clamp(0.5 - glareParallax.X * 0.36 * gs, 0.05, 0.95), math.clamp(0.5 - glareParallax.Y * 0.36 * gs, 0.05, 0.95))
            if activeAtmo.InnerGrad then
                activeAtmo.InnerGrad.Rotation = math.deg(math.atan2(glareParallax.Y, glareParallax.X)) + 205
            end
        end
        if activeGrad then
            activeGrad.Rotation = math.deg(math.atan2(glareParallax.Y, glareParallax.X)) + 135
        end
        if self._rig3D and self._rig3D.Part.Parent then
            local _, _, dist, _, baseW, baseH, partW, partH, partT, offX, offY = self:_get3DGeometry()
            local rig = self._rig3D
            if rig.FrontGui.CanvasSize.X ~= baseW or rig.FrontGui.CanvasSize.Y ~= baseH then
                rig.FrontGui.CanvasSize = Vector2.new(baseW, baseH)
            end
            rig.Part.Size = Vector3.new(partW, partH, partT)
            local ty = -normX * math.rad(11.5) * self.TiltStrength
            local tp = normY * math.rad(8.5) * self.TiltStrength
            if self._draggingControl or isTouch then
                ty *= 0.2
                tp *= 0.2
            end
            local ta = 1 - math.exp(-dt * 11)
            self._tiltYaw += (ty - self._tiltYaw) * ta
            self._tiltPitch += (tp - self._tiltPitch) * ta
            local inside = math.abs(pointer.X - centerPx.X) <= halfW and math.abs(pointer.Y - centerPx.Y) <= halfH
            self._hoverLift += ((inside and 0.04 or 0) - self._hoverLift) * ta
            local tiltLocal = CFrame.fromEulerAnglesYXZ(self._tiltPitch, self._tiltYaw, 0)
            rig.Part.CFrame = camera.CFrame * CFrame.new(offX, offY, -(dist - self._hoverLift)) * tiltLocal
            local ln = tiltLocal.LookVector
            rig.LeftEdge.Enabled = ln.X > 0.025
            rig.RightEdge.Enabled = ln.X < -0.025
            rig.TopEdge.Enabled = ln.Y > 0.025
            rig.BottomEdge.Enabled = ln.Y < -0.025
            if not isTouch and not self._transitioning and (os.clock() - lastNativeHoverAt) > 0.22 then
                local tb = self:_findTopControl(self:GetFacePointer(), true)
                if tb ~= self._hovered3D then
                    if self._hovered3D then
                        local p = buttonHovers[self._hovered3D]
                        if p and p.Leave then
                            safeCall(p.Leave)
                        end
                    end
                    self._hovered3D = tb
                    if tb then
                        local c = buttonHovers[tb]
                        if c and c.Enter then
                            safeCall(c.Enter)
                        end
                    end
                end
            end
        end
    end)
end

local function isPointInside(point, object)
    local p = object.AbsolutePosition
    local s = object.AbsoluteSize
    return point.X >= p.X and point.X <= p.X + s.X and point.Y >= p.Y and point.Y <= p.Y + s.Y
end

local function isRegionVisible(object, boundary, point)
    local cur = object
    while cur and cur ~= boundary and cur:IsA("GuiObject") do
        if not cur.Visible then
            return false
        end
        local par = cur.Parent
        if par and par ~= boundary and par:IsA("GuiObject") and (par.ClipsDescendants or par:IsA("ScrollingFrame")) and not isPointInside(point, par) then
            return false
        end
        cur = par
    end
    return true
end

function Window:_findTopControl(point, buttonsOnly)
    local face = self:_activeFace()
    if not face then
        return nil
    end
    local bestObj = nil
    local bestScore = -1
    local function walk(parent, depth)
        for _, child in ipairs(parent:GetChildren()) do
            if child:IsA("GuiObject") and child.Visible then
                local match = buttonsOnly and (child:IsA("GuiButton") or child:IsA("TextBox")) or child:IsA("ScrollingFrame")
                if match and isPointInside(point, child) and isRegionVisible(child, face, point) then
                    local score = child.ZIndex * 1000 + depth
                    if score >= bestScore then
                        bestScore = score
                        bestObj = child
                    end
                end
                walk(child, depth + 1)
            end
        end
    end
    walk(face, 1)
    return bestObj
end

function Window:_bind3DInputFallback()
    local pressed3DBtn = nil
    local lastScrollTime = 0
    table.insert(self._connections, UserInputService.InputBegan:Connect(function(input)
        if not self._in3D or self._transitioning or not self.Open or self._destroyed or self._animatingHide then
            return
        end
        local isL = isPointerPress(input)
        local isR = input.UserInputType == Enum.UserInputType.MouseButton2
        if not isL and not isR then
            return
        end
        local facePt = self:GetFacePointer()
        if not isPointInside(facePt, self:_activeFace()) then
            return
        end
        local hit = self:_findTopControl(facePt, true)
        if not hit then
            return
        end
        local pressedAt = os.clock()
        if isR then
            task.defer(function()
                if self._destroyed or not self._in3D then
                    return
                end
                local r = buttonRightClicks[hit]
                if r then
                    safeCall(r)
                elseif type(firesignal) == "function" then
                    pcall(firesignal, hit.MouseButton2Click)
                end
            end)
            return
        end
        if hit:IsA("TextBox") then
            task.defer(function()
                if hit.Parent and not hit:IsFocused() then
                    hit:CaptureFocus()
                end
            end)
            return
        end
        pressed3DBtn = hit
        task.defer(function()
            if self._destroyed or not self._in3D then
                return
            end
            if lastControlPress < pressedAt - 0.004 then
                lastControlPress = os.clock()
                local p = buttonPresses[hit]
                if p then
                    safeCall(p, input)
                end
            end
        end)
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if not isPointerPress(input) or not pressed3DBtn then
            return
        end
        local btn = pressed3DBtn
        local releaseAt = os.clock()
        local inside = pressed3DBtn.Parent and isPointInside(self:GetFacePointer(), pressed3DBtn)
        pressed3DBtn = nil
        task.defer(function()
            if self._destroyed or not self._in3D or not inside then
                return
            end
            local ln = nativeClickTimes[btn] or 0
            if releaseAt - ln > 0.08 and (os.clock() - ln) > 0.08 then
                local c = buttonClicks[btn]
                if c then
                    safeCall(c)
                elseif type(firesignal) == "function" then
                    pcall(firesignal, btn.MouseButton1Click)
                end
            end
        end)
    end))
    table.insert(self._connections, UserInputService.InputChanged:Connect(function(input)
        if not self._in3D or self._transitioning or not self.Open or self._destroyed or input.UserInputType ~= Enum.UserInputType.MouseWheel then
            return
        end
        local now = os.clock()
        if now - lastScrollTime < 0.008 then
            return
        end
        lastScrollTime = now
        local scroller = self:_findTopControl(self:GetFacePointer(), false)
        if scroller and scroller:IsA("ScrollingFrame") then
            scroller.CanvasPosition = Vector2.new(0, math.clamp(scroller.CanvasPosition.Y - input.Position.Z * 52, 0, math.max(scroller.AbsoluteCanvasSize.Y - scroller.AbsoluteSize.Y, 0)))
        end
    end))
end

function Window:_updateGlassAppearance()
    local glassOn = self.LiquidGlass
    local pureBgMode = (not glassOn) and self.HasCustomBg
    local bodyAlpha = pureBgMode and 1 or (glassOn and self.GlassOpacity or 0)
    local cardAlpha = glassOn and math.clamp(self.GlassOpacity + 0.08, 0.14, 0.72) or (self.HasCustomBg and 0.24 or 0)
    if self.Body then
        self.Body.BackgroundTransparency = bodyAlpha
    end
    if self.SettingsBody then
        self.SettingsBody.BackgroundTransparency = bodyAlpha
    end
    if self._sidebar then
        self._sidebar.BackgroundTransparency = pureBgMode and 0.72 or (glassOn and math.clamp(0.48 + self.GlassOpacity * 0.48, 0.46, 0.88) or 0.26)
    end
    local function upd(atmo)
        if not atmo then
            return
        end
        if pureBgMode then
            atmo.Base.Visible = false
            atmo.NebulaA.Visible = false
            atmo.NebulaB.Visible = false
            if atmo.CausticC then
                atmo.CausticC.Visible = false
            end
            atmo.SheenBand.Visible = false
            atmo.Glare.Visible = false
            atmo.GlareSecondary.Visible = false
            if atmo.Grain then
                atmo.Grain.Visible = false
            end
            atmo.InnerStroke.Transparency = 0.82
            atmo.TopBevel.BackgroundTransparency = 1
            if atmo.BottomBevel then
                atmo.BottomBevel.BackgroundTransparency = 1
            end
            atmo.BgImage.ImageTransparency = 1 - self.BgOpacity
            atmo.BgImage.ScaleType = self.BgScaleType
            atmo.BgImage.Visible = true
            return
        end
        atmo.Base.Visible = true
        local ss = glassOn and (self.HasCustomBg and 1.38 or math.clamp(0.84 + self.GlassOpacity * 0.8, 0.5, 1.48)) or 0
        atmo.BaseGradient.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, math.clamp(0.48 * ss, 0, 0.96)),
            NumberSequenceKeypoint.new(0.5, math.clamp(0.68 * ss, 0, 0.96)),
            NumberSequenceKeypoint.new(1, math.clamp(0.56 * ss, 0, 0.96))
        })
        atmo.NebulaA.Visible = glassOn and effectsEnabled
        atmo.NebulaB.Visible = glassOn and effectsEnabled
        if atmo.CausticC then
            atmo.CausticC.Visible = glassOn and effectsEnabled
        end
        atmo.Glare.Visible = glassOn and effectsEnabled
        atmo.GlareSecondary.Visible = glassOn and effectsEnabled
        atmo.SheenBand.Visible = glassOn
        if atmo.Grain then
            atmo.Grain.Visible = glassOn
        end
        atmo.InnerStroke.Transparency = glassOn and 0.24 or 0.85
        atmo.TopBevel.BackgroundTransparency = glassOn and 0.06 or 1
        if atmo.BottomBevel then
            atmo.BottomBevel.BackgroundTransparency = glassOn and 0.38 or 1
        end
        atmo.BgImage.ImageTransparency = 1 - self.BgOpacity
        atmo.BgImage.ScaleType = self.BgScaleType
        atmo.BgImage.Visible = self.HasCustomBg
    end
    upd(self._frontAtmo)
    upd(self._backAtmo)
    for idx = rawlen(self._glassCards), 1, -1 do
        local e = self._glassCards[idx]
        if e.Frame and e.Frame.Parent then
            e.Frame.BackgroundTransparency = cardAlpha
            if e.Edge then
                e.Edge.BackgroundTransparency = glassOn and 0.1 or 1
            end
        else
            table.remove(self._glassCards, idx)
        end
    end
    self:_syncShadowVisibility()
end

function Window:_applyAccentTheme()
    if self._indicatorGradient then
        self._indicatorGradient.Color = ColorSequence.new(Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.16), Theme.Accent)
    end
    if self._logoBadge then
        self._logoBadge.BackgroundColor3 = Theme.Accent
    end
    if self._logo then
        self._logo.ImageColor3 = Theme.OnAccent
    end
    if self._statusDot then
        self._statusDot.BackgroundColor3 = Theme.Accent
    end
    if self._taskbarLogo then
        self._taskbarLogo.ImageColor3 = Theme.Accent
    end
    if self._dockTrack and self.CollapseEnabled then
        self._dockTrack.BackgroundColor3 = Theme.Accent
    end
    if self._dockDot and self.CollapseEnabled then
        self._dockDot.BackgroundColor3 = Theme.Accent
    end
    if self._keyChipLabel then
        self._keyChipLabel.TextColor3 = Theme.AccentText
    end
    if self._settingsBadgeIcon then
        self._settingsBadgeIcon.ImageColor3 = Theme.Accent
    end
    if self._settingsScroll then
        self._settingsScroll.ScrollBarImageColor3 = Theme.Accent
    end
    if self._hudCountChip then
        self._hudCountChip.BackgroundColor3 = Theme.Accent
    end
    if self._hudCount then
        self._hudCount.TextColor3 = Theme.OnAccent
    end
    if self._hudDot then
        self._hudDot.BackgroundColor3 = Theme.Accent
    end
    if self._reopenLogo then
        self._reopenLogo.ImageColor3 = Theme.Accent
    end
    if self._reopenStatusDot then
        self._reopenStatusDot.BackgroundColor3 = Theme.Accent
    end
    for _, tab in ipairs(self.Tabs) do
        if tab.List then
            tab.List.ScrollBarImageColor3 = Theme.Accent
        end
        if self.CurrentTab == tab and tab._setTaskbarActive then
            tab._setTaskbarActive(true)
        end
    end
    if self._accentPaintCallbacks then
        for _, fn in ipairs(self._accentPaintCallbacks) do
            fn()
        end
    end
    safeRefreshHUD(self)
end

function Window:SetLiquidGlass(e)
    self.LiquidGlass = e ~= false
    self:_updateGlassAppearance()
    self:_updateBackdrop()
end

function Window:SetBlurSize(s)
    self.BlurSize = math.clamp(tonumber(s) or 22, 0, 32)
    if self._blur and self._blur.Enabled then
        tween(self._blur, {Size = self.BlurSize}, 0.24)
    end
end

function Window:SetGlassOpacity(v)
    self.GlassOpacity = math.clamp(tonumber(v) or 0.42, 0, 0.72)
    self:_updateGlassAppearance()
end

function Window:SetBackgroundOpacity(v)
    self.BgOpacity = math.clamp(tonumber(v) or 0.85, 0, 1)
    self:_updateGlassAppearance()
end

function Window:SetBackgroundScaleType(m)
    local map = {
        Stretch = Enum.ScaleType.Stretch,
        Fit = Enum.ScaleType.Fit,
        Crop = Enum.ScaleType.Crop,
        Tile = Enum.ScaleType.Tile
    }
    if type(m) == "string" and map[m] then
        self.BgScaleName = m
        self.BgScaleType = map[m]
    elseif typeof(m) == "EnumItem" then
        self.BgScaleType = m
    else
        self.BgScaleName = "Stretch"
        self.BgScaleType = Enum.ScaleType.Stretch
    end
    self:_updateGlassAppearance()
end

function Window:_refreshCacheLabel()
    if not self._cacheDescLabel then
        return
    end
    local count, bytes = getMediaCacheStats()
    self._cacheDescLabel.Text = string.format("%d %s · %s cached  ·  tap to clear", count, count == 1 and "file" or "files", formatBytes(bytes))
end

function Window:ClearMediaCache()
    local ok, deleted, freed = clearMediaCache()
    if ok then
        if self.HasCustomBg and not (self.BgSource:find("^rbxassetid://") or self.BgSource:find("^%d+$")) then
            self:ClearBackground()
        end
        self:_refreshCacheLabel()
        self:Notify({
            Title = "Media cache cleared",
            Content = string.format("Removed %d %s (%s)", deleted, deleted == 1 and "file" or "files", formatBytes(freed)),
            Type = "Success",
            Duration = 2.8
        })
    else
        self:Notify({Title = "Cache clear failed", Content = tostring(deleted), Type = "Error", Duration = 3})
    end
end

function Window:ClearBackground()
    self._bgToken += 1
    self.BgSource = ""
    self.HasCustomBg = false
    if self._frontAtmo then
        self._frontAtmo.BgImage.Image = ""
        self._frontAtmo.BgImage.Visible = false
    end
    if self._backAtmo then
        self._backAtmo.BgImage.Image = ""
        self._backAtmo.BgImage.Visible = false
    end
    self:_updateGlassAppearance()
end

function Window:SetBackground(source)
    self._bgToken += 1
    local token = self._bgToken
    source = tostring(source or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if source == "" then
        self:ClearBackground()
        return
    end
    self.BgSource = source
    self:Notify({Title = "Loading background", Content = "Fetching & decoding media...", Type = "Info", Duration = 2.4})
    local function isCancelled()
        return self._destroyed or self._bgToken ~= token
    end
    task.spawn(function()
        local result, err = resolveBackgroundMedia(source, isCancelled)
        if isCancelled() then
            return
        end
        if not result then
            self:Notify({Title = "Background failed", Content = tostring(err), Type = "Error", Duration = 4})
            return
        end
        self.HasCustomBg = true
        self:_updateGlassAppearance()
        self:_refreshCacheLabel()
        if result.Kind == "Image" then
            self._frontAtmo.BgImage.Image = result.Asset
            self._backAtmo.BgImage.Image = result.Asset
            self._frontAtmo.BgImage.Visible = true
            self._backAtmo.BgImage.Visible = true
            task.spawn(function()
                pcall(ContentProvider.PreloadAsync, ContentProvider, {self._frontAtmo.BgImage})
            end)
            self:Notify({Title = "Background applied", Content = "Media stretched across frame", Type = "Success", Duration = 2.6})
        else
            local frames = result.Frames
            local pl = {}
            for i, f in ipairs(frames) do
                pl[i] = f.Asset
            end
            task.spawn(function()
                pcall(ContentProvider.PreloadAsync, ContentProvider, pl)
            end)
            self:Notify({Title = "GIF background active", Content = "Decoded " .. tostring(rawlen(frames)) .. " frames", Type = "Success", Duration = 2.8})
            local idx = 1
            local count = rawlen(frames)
            while not isCancelled() and count > 0 do
                if self.Open then
                    local fr = frames[idx]
                    self._frontAtmo.BgImage.Image = fr.Asset
                    self._backAtmo.BgImage.Image = fr.Asset
                    idx = idx % count + 1
                    task.wait(math.max(fr.Delay or 0.08, 0.03))
                else
                    task.wait(0.2)
                end
            end
        end
    end)
end

function Window:Set3DMode(mode)
    mode = normalizeMode3D(mode)
    self.Mode3D = mode
    if self._settingsModeBadge then
        self._settingsModeBadge.Text = mode == "Flat 2D" and "FLAT 2D" or "3D TILT"
    end
    if mode == "Flat 2D" and self._in3D then
        self:_exitLive3D()
    elseif mode == "Mouse Tilt (from 3D)" and not self._in3D and self.Open and self._introDone and not self._animatingHide then
        self:_enterLive3D()
    end
    self:_syncShadowVisibility()
    self:_updateBackdrop()
end

function Window:SetTiltStrength(v)
    self.TiltStrength = math.clamp(tonumber(v) or 1, 0, 2)
end

function Window:SetUserScale(s)
    self.UserScale = math.clamp(tonumber(s) or 1, 0.7, 1.25)
    self:_fitToScreen()
    self:_clampToScreen()
end

function Window:ApplyAccentTheme(nc)
    if typeof(nc) == "Color3" then
        Library:SetAccent(nc)
    elseif ACCENT_PRESETS[nc] then
        self.AccentName = nc
        Library:SetAccent(ACCENT_PRESETS[nc])
    end
end

function Window:SaveUIPrefs()
    if not canUseFiles() then
        return false, "file API unavailable"
    end
    return pcall(function()
        ensureCacheFolder()
        writefile(getPrefsPath(), HttpService:JSONEncode({
            LiquidGlass = self.LiquidGlass,
            GlassOpacity = self.GlassOpacity,
            BlurSize = self.BlurSize,
            ScreenEffects = self.ScreenEffects,
            Effects = effectsEnabled,
            Mode3D = self.Mode3D,
            TiltStrength = self.TiltStrength,
            AccentName = self.AccentName,
            UserScale = self.UserScale,
            BgSource = self.BgSource,
            BgOpacity = self.BgOpacity,
            BgScaleName = self.BgScaleName,
            FeatureHUDEnabled = self.FeatureHUDEnabled,
            HUDShowKeybinds = self.HUDShowKeybinds,
            SoundsEnabled = Library.SoundsEnabled,
            SoundVolume = Library.SoundVolume,
            CollapseEnabled = self.CollapseEnabled,
            KeepOnScreen = self.KeepOnScreen
        }))
    end)
end

function Window:LoadUIPrefs()
    if not canUseFiles() or not isfile(getPrefsPath()) then
        return false, "No saved UI prefs found"
    end
    local ok, d = pcall(function()
        return HttpService:JSONDecode(readfile(getPrefsPath()))
    end)
    if not ok or type(d) ~= "table" then
        return false, "Invalid UI prefs file"
    end
    if d.AccentName then
        self:ApplyAccentTheme(d.AccentName)
    end
    if d.LiquidGlass ~= nil then
        self:SetLiquidGlass(d.LiquidGlass)
    end
    if d.GlassOpacity ~= nil then
        self:SetGlassOpacity(d.GlassOpacity)
    end
    if d.BlurSize ~= nil then
        self:SetBlurSize(d.BlurSize)
    end
    if d.ScreenEffects ~= nil then
        self:SetScreenEffects(d.ScreenEffects)
    end
    if d.Effects ~= nil then
        Library:SetEffects(d.Effects)
    end
    if d.Mode3D then
        self:Set3DMode(d.Mode3D)
    end
    if d.TiltStrength ~= nil then
        self:SetTiltStrength(d.TiltStrength)
    end
    if d.UserScale ~= nil then
        self:SetUserScale(d.UserScale)
    end
    if d.BgOpacity ~= nil then
        self:SetBackgroundOpacity(d.BgOpacity)
    end
    if d.BgScaleName then
        self:SetBackgroundScaleType(d.BgScaleName)
    end
    if type(d.BgSource) == "string" and string.len(d.BgSource) > 0 then
        self:SetBackground(d.BgSource)
    end
    if d.HUDShowKeybinds ~= nil then
        self:SetHUDShowKeybinds(d.HUDShowKeybinds)
    end
    if d.FeatureHUDEnabled ~= nil then
        self:SetFeatureHUD(d.FeatureHUDEnabled)
    end
    if d.SoundsEnabled ~= nil then
        Library:SetSoundEnabled(d.SoundsEnabled)
    end
    if d.SoundVolume ~= nil then
        Library:SetSoundVolume(d.SoundVolume)
    end
    if d.CollapseEnabled ~= nil then
        self:SetCollapseEnabled(d.CollapseEnabled)
    end
    if d.KeepOnScreen ~= nil then
        self:SetKeepOnScreen(d.KeepOnScreen)
    end
    return true
end

function Window:_spawnPortalFX(layer, originButton, incoming)
    if not effectsEnabled or not layer or not layer.Parent then
        return
    end
    local origin = Vector2.new(layer.AbsoluteSize.X * (incoming and 0.72 or 0.14), 31)
    if originButton and originButton.Parent then
        local sc = self._in3D and 1 or math.max(self.Scale.Scale, 0.01)
        origin = ((originButton.AbsolutePosition + originButton.AbsoluteSize * 0.5) - layer.AbsolutePosition) / sc
    end
    local maxDiag = math.max(layer.AbsoluteSize.X, layer.AbsoluteSize.Y) * 2.1
    local iris = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(origin.X, origin.Y),
        Size = UDim2.fromOffset(18, 18),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.62,
        BorderSizePixel = 0,
        ZIndex = 92,
        Parent = layer
    })
    addCorner(iris, UDim.new(1, 0))
    local irisStroke = addStroke(iris, Color3.new(1, 1, 1), 0.08, 2.5)
    tween(iris, {Size = UDim2.fromOffset(maxDiag, maxDiag), BackgroundTransparency = 1}, 0.6, Enum.EasingStyle.Exponential)
    tween(irisStroke, {Transparency = 1, Thickness = 0.5}, 0.6, Enum.EasingStyle.Exponential)
    local curtain = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(incoming and -0.25 or 1.25, 0.5),
        Size = UDim2.new(0, 210, 1.9, 0),
        Rotation = 18,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.38,
        BorderSizePixel = 0,
        ZIndex = 93,
        Parent = layer
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0.14),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = curtain
    })
    tween(curtain, {Position = UDim2.fromScale(incoming and 1.25 or -0.25, 0.5)}, 0.54, Enum.EasingStyle.Exponential)
    task.delay(0.64, function()
        iris:Destroy()
        curtain:Destroy()
    end)
end

function Window:_cascadeSettingsCards()
    local scroll = self._settingsScroll
    if not scroll then
        return
    end
    local idx = 0
    for _, child in ipairs(scroll:GetChildren()) do
        if child:IsA("GuiObject") and child.Visible then
            local s = child:FindFirstChild("CascadeScale") or create("UIScale", {Name = "CascadeScale", Parent = child})
            s.Scale = 0.96
            task.delay(math.min(idx * 0.015, 0.2), function()
                if s.Parent then
                    tween(s, {Scale = 1}, 0.36, Enum.EasingStyle.Quint)
                end
            end)
            idx += 1
        end
    end
end

function Window:OpenSettings(toSettings, originButton)
    if self._destroyed or not self._introDone or not self.Open or self._transitioning or self._animatingHide then
        return
    end
    if toSettings == nil then
        toSettings = not self._showingSettings
    else
        toSettings = toSettings == true
    end
    if toSettings == self._showingSettings then
        return
    end
    self._transitioning = true
    self:_hideTooltip()
    playSound(toSettings and "SettingsOpen" or "SettingsClose")
    local outFace = self._showingSettings and self.SettingsBody or self.Body
    local inFace = toSettings and self.SettingsBody or self.Body
    local outScale = self._showingSettings and self._backScale or self._frontScale
    local inScale = toSettings and self._backScale or self._frontScale
    local outStroke = self._showingSettings and self.SettingsStroke or self.BodyStroke
    local inStroke = toSettings and self.SettingsStroke or self.BodyStroke
    local inAtmo = toSettings and self._backAtmo or self._frontAtmo
    inFace.GroupTransparency = 1
    inStroke.Transparency = 1
    inScale.Scale = 1.04
    inFace.ZIndex = 2
    outFace.ZIndex = 1
    inFace.Visible = true
    self:_spawnPortalFX(inAtmo.PortalLayer, originButton, toSettings)
    if toSettings then
        self:_refreshCacheLabel()
        self:_cascadeSettingsCards()
    end
    tween(outScale, {Scale = 0.94}, 0.34, Enum.EasingStyle.Quint)
    tween(outFace, {GroupTransparency = 1}, 0.26, Enum.EasingStyle.Quad)
    tween(outStroke, {Transparency = 1}, 0.22)
    task.delay(0.05, function()
        if self._destroyed then
            return
        end
        tween(inScale, {Scale = 1}, 0.44, Enum.EasingStyle.Quint)
        tween(inFace, {GroupTransparency = 0}, 0.34, Enum.EasingStyle.Quint)
        tween(inStroke, {Transparency = 0.06}, 0.32)
    end)
    task.delay(0.46, function()
        if self._destroyed then
            return
        end
        outFace.Visible = false
        outFace.GroupTransparency = 0
        outScale.Scale = 1
        outStroke.Transparency = 0.06
        inFace.ZIndex = 1
        self._showingSettings = toSettings
        self._transitioning = false
        self._controlsDirty = true
        self:_syncLoops()
    end)
end

Window.Flip = Window.OpenSettings

function Window:ToggleSettings()
    self:OpenSettings(not self._showingSettings)
end

function Window:_buildSettingsBody(options)
    local settingsBody = create("CanvasGroup", {
        Name = "SettingsBody",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.GlassTint,
        BackgroundTransparency = self.LiquidGlass and self.GlassOpacity or 0,
        BorderSizePixel = 0,
        Visible = false,
        Parent = self.Root
    })
    self.SettingsBody = settingsBody
    self._backScale = create("UIScale", {Name = "PortalScale", Scale = 1, Parent = settingsBody})
    self._settingsCorner = addCorner(settingsBody, UDim.new(0, BODY_RADIUS))
    self.SettingsStroke = addStroke(settingsBody, Color3.new(1, 1, 1), 0.06, 1.6)
    self.SettingsStrokeGradient = addFresnelGradient(self.SettingsStroke, 138, 0.02, 0.56)
    self._backAtmo = buildGlassAtmosphere(settingsBody, self)
    self._settingsEffectLayer = create("Frame", {Name = "SettingsEffects", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 60, Parent = settingsBody})
    self._accentPaintCallbacks = {}

    local headerBar = create("Frame", {
        Name = "SettingsHeader",
        Size = UDim2.new(1, 0, 0, 66),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.7,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = settingsBody
    })
    create("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 0, 1, 0),
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.52,
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = headerBar
    })
    local backButton = create("TextButton", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 16, 0.5, 0),
        Size = UDim2.fromOffset(78, 34),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.26,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 10,
        Parent = headerBar
    })
    attachPressFeedback(backButton)
    addCorner(backButton, UDim.new(1, 0))
    local backStroke = addStroke(backButton, Color3.new(1, 1, 1), 0.24, 1.2)
    createIcon(backButton, "arrow-left", Theme.Text, UDim2.new(0, 12, 0.5, 0))
    createLabel({Position = UDim2.fromOffset(33, 0), Size = UDim2.new(1, -40, 1, 0), Text = "Back", TextSize = 13, ZIndex = 11, Parent = backButton})
    bindHover(backButton, function()
        tween(backButton, {BackgroundTransparency = 0.08}, 0.14)
        tween(backStroke, {Color = Color3.new(1, 1, 1), Transparency = 0}, 0.14)
    end, function()
        tween(backButton, {BackgroundTransparency = 0.26}, 0.24)
        tween(backStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.24}, 0.24)
    end)
    bindClick(backButton, function()
        self:OpenSettings(false, backButton)
    end)
    self:_bindTooltip(backButton, "Return to main panel")

    local badge = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 108, 0.5, 0),
        Size = UDim2.fromOffset(34, 34),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.2,
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = headerBar
    })
    addCorner(badge, UDim.new(0, 11))
    addStroke(badge, Color3.new(1, 1, 1), 0.2)
    local _, badgeIcon = createIcon(badge, "sliders-horizontal", Theme.Accent, UDim2.new(0.5, -8, 0.5, 0))
    self._settingsBadgeIcon = badgeIcon
    createLabel({Position = UDim2.fromOffset(152, 14), Size = UDim2.new(1, -240, 0, 20), Text = "Settings", TextSize = 18, FontFace = Fonts.Bold, ZIndex = 4, Parent = headerBar})
    createLabel({Position = UDim2.fromOffset(152, 35), Size = UDim2.new(1, -240, 0, 15), Text = "Liquid Glass  ·  Media  ·  View", TextSize = 12, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, ZIndex = 4, Parent = headerBar})
    local modeTag = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -56, 0.5, 0),
        Size = UDim2.fromOffset(64, 22),
        BackgroundColor3 = Theme.Surface,
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = headerBar
    })
    addCorner(modeTag, UDim.new(0, 7))
    addStroke(modeTag, Color3.new(1, 1, 1), 0.28)
    local modeTagLabel = createLabel({
        Size = UDim2.fromScale(1, 1),
        Text = self.Mode3D == "Flat 2D" and "FLAT 2D" or "3D TILT",
        TextSize = 10,
        FontFace = Fonts.Bold,
        TextColor3 = Theme.AccentText,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        ZIndex = 5,
        Parent = modeTag
    })
    self._settingsModeBadge = modeTagLabel
    table.insert(self._accentPaintCallbacks, function()
        modeTagLabel.TextColor3 = Theme.AccentText
    end)

    local closeBtn = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(34, 34),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.28,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 10,
        Parent = headerBar
    })
    attachPressFeedback(closeBtn)
    addCorner(closeBtn, UDim.new(1, 0))
    local closeBtnStroke = addStroke(closeBtn, Color3.new(1, 1, 1), 0.24, 1.2)
    local closeLbl = createLabel({
        Size = UDim2.fromScale(1, 1),
        Position = UDim2.fromOffset(0, -1),
        Text = "×",
        TextSize = 24,
        FontFace = Fonts.Bold,
        TextColor3 = Theme.Muted,
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 11,
        Parent = closeBtn
    })
    bindHover(closeBtn, function()
        tween(closeBtn, {BackgroundTransparency = 0.08}, 0.14)
        tween(closeBtnStroke, {Color = Color3.new(1, 1, 1), Transparency = 0}, 0.14)
        tween(closeLbl, {TextColor3 = Theme.Error}, 0.14)
    end, function()
        tween(closeBtn, {BackgroundTransparency = 0.28}, 0.24)
        tween(closeBtnStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.24}, 0.24)
        tween(closeLbl, {TextColor3 = Theme.Muted}, 0.24)
    end)
    bindClick(closeBtn, function()
        self:Toggle(false)
        self:_hintReopen()
    end)

    local catBar = create("Frame", {
        Name = "CategoryBar",
        Position = UDim2.fromOffset(24, 76),
        Size = UDim2.new(1, -48, 0, 32),
        BackgroundColor3 = Theme.Surface,
        BackgroundTransparency = 0.36,
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = settingsBody
    })
    addCorner(catBar, UDim.new(1, 0))
    addStroke(catBar, Color3.new(1, 1, 1), 0.26)
    addPadding(catBar, 4, 4, 3, 3)
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 4),
        Parent = catBar
    })

    local scroll = create("ScrollingFrame", {
        Name = "SettingsScroll",
        Position = UDim2.fromOffset(0, 118),
        Size = UDim2.new(1, 0, 1, -118),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Accent,
        ScrollBarImageTransparency = 0.45,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(),
        ZIndex = 2,
        Parent = settingsBody
    })
    self._settingsScroll = scroll
    addPadding(scroll, 24, 24, 6, 26)
    if isTouch then
        scroll:SetAttribute("NoDrag", true)
    end
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = scroll})

    local categorizedItems = {}
    local activeCat = "All"
    local catButtons = {}
    local function regCat(cat, obj)
        table.insert(categorizedItems, {Category = cat, Object = obj})
        obj.Visible = activeCat == "All" or activeCat == cat
    end
    local function selectCat(cn)
        activeCat = cn
        for _, item in ipairs(categorizedItems) do
            item.Object.Visible = cn == "All" or item.Category == cn
        end
        for name, info in pairs(catButtons) do
            local s = name == cn
            tween(info.Btn, {
                BackgroundColor3 = s and Theme.Accent or Color3.new(1, 1, 1),
                BackgroundTransparency = s and 0.08 or 1
            }, 0.24, Enum.EasingStyle.Quint)
            tween(info.Lbl, {TextColor3 = s and Theme.OnAccent or Theme.Muted}, 0.24)
        end
        scroll.CanvasPosition = Vector2.zero
        self:_cascadeSettingsCards()
    end
    table.insert(self._accentPaintCallbacks, function()
        for n, i in pairs(catButtons) do
            if n == activeCat then
                i.Btn.BackgroundColor3 = Theme.Accent
                i.Lbl.TextColor3 = Theme.OnAccent
            end
        end
    end)
    for idx, cn in ipairs({"All", "Glass", "Media", "3D", "System"}) do
        local btn = create("TextButton", {
            Size = UDim2.new(0.2, -3, 1, 0),
            BackgroundColor3 = cn == "All" and Theme.Accent or Color3.new(1, 1, 1),
            BackgroundTransparency = cn == "All" and 0.08 or 1,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = idx,
            ZIndex = 4,
            Parent = catBar
        })
        addCorner(btn, UDim.new(1, 0))
        local lbl = createLabel({
            Size = UDim2.fromScale(1, 1),
            Text = cn,
            TextSize = 11,
            FontFace = Fonts.Bold,
            TextColor3 = cn == "All" and Theme.OnAccent or Theme.Muted,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.None,
            ZIndex = 5,
            Parent = btn
        })
        catButtons[cn] = {Btn = btn, Lbl = lbl}
        bindClick(btn, function()
            playSound("Tab")
            selectCat(cn)
        end)
    end

    local order = 0
    local sectionIdx = 0
    local function nextOrder()
        order += 1
        return order
    end
    local function makeCard(cat, className, height)
        local props = {
            Size = UDim2.new(1, 0, 0, height),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BackgroundTransparency = self.LiquidGlass and math.clamp(self.GlassOpacity + 0.08, 0.14, 0.72) or 0,
            BorderSizePixel = 0,
            LayoutOrder = nextOrder(),
            Parent = scroll
        }
        if className == "TextButton" then
            props.AutoButtonColor = false
            props.Text = ""
        end
        local card = create(className, props)
        card:SetAttribute("NoDrag", true)
        addCorner(card)
        addGradient(card, Theme.Card, Theme.CardShade, 90)
        local st = addStroke(card, Theme.Stroke, 0.2)
        local edge = createGlassTopEdge(card, 1, self.LiquidGlass and 0.1 or 1)
        table.insert(self._glassCards, {Frame = card, Stroke = st, Edge = edge})
        bindHoverStroke(card, st)
        regCat(cat, card)
        return card, st
    end
    local function addSection(cat, title)
        sectionIdx += 1
        local h = create("Frame", {
            Size = UDim2.new(1, 0, 0, 28),
            BackgroundTransparency = 1,
            LayoutOrder = nextOrder(),
            Parent = scroll
        })
        createSectionChip(h, title, sectionIdx, self)
        regCat(cat, h)
    end
    local function addToggle(cat, title, desc, initial, cb)
        local card = makeCard(cat, "TextButton", desc and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT)
        attachPressFeedback(card)
        createTitleLabels(card, title, desc, 62)
        local tw = isTouch and 48 or 42
        local th = isTouch and 26 or 22
        local ks = isTouch and 20 or 16
        local tr = create("Frame", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -14, 0.5, 0),
            Size = UDim2.fromOffset(tw, th),
            BackgroundColor3 = Theme.Track,
            BackgroundTransparency = 0.22,
            BorderSizePixel = 0,
            Active = false,
            Parent = card
        })
        addCorner(tr, UDim.new(1, 0))
        addStroke(tr, Color3.new(1, 1, 1), 0.28, 1.1)
        local kn = create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 3, 0.5, 0),
            Size = UDim2.fromOffset(ks, ks),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            Active = false,
            Parent = tr
        })
        addCorner(kn, UDim.new(1, 0))
        local state = initial == true
        local function paint(a)
            local d = a and 0.3 or 0
            tween(tr, {
                BackgroundColor3 = state and Theme.Accent or Theme.Track,
                BackgroundTransparency = state and 0.04 or 0.22
            }, d)
            if a then
                local endX = state and (tw - 3 - ks) or 3
                local midX = state and math.max(3, endX - 4) or 3
                tween(kn, {Size = UDim2.fromOffset(ks + 6, ks - 2), Position = UDim2.new(0, midX, 0.5, 0)}, 0.1, Enum.EasingStyle.Quad)
                task.delay(0.1, function()
                    if kn.Parent then
                        tween(kn, {Size = UDim2.fromOffset(ks, ks), Position = UDim2.new(0, state and (tw - 3 - ks) or 3, 0.5, 0)}, 0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
                    end
                end)
            else
                kn.Size = UDim2.fromOffset(ks, ks)
                kn.Position = state and UDim2.new(0, tw - 3 - ks, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
            end
        end
        paint(false)
        table.insert(self._accentPaintCallbacks, function()
            if state then
                tr.BackgroundColor3 = Theme.Accent
            end
        end)
        bindClick(card, function()
            state = not state
            playSound(state and "ToggleOn" or "ToggleOff")
            paint(true)
            if state then
                burstSparks(tr, Theme.Accent)
            end
            safeCall(cb, state)
        end)
        return function(v)
            v = v == true
            if v ~= state then
                state = v
                paint(true)
            end
        end
    end
    local function addSlider(cat, title, desc, minV, maxV, step, initial, suffix, cb)
        local snapper = createValueSnapper(minV, maxV, step)
        local height = ROW_HEIGHT_WITH_DESC + (desc and 18 or 0)
        local card = makeCard(cat, "Frame", height)
        createLabel({Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -110, 0, 18), Text = title, Parent = card})
        if desc then
            createLabel({
                Position = UDim2.fromOffset(14, 31),
                Size = UDim2.new(1, -28, 0, 17),
                Text = desc,
                TextSize = 13,
                FontFace = Fonts.Regular,
                TextColor3 = Theme.Muted,
                Parent = card
            })
        end
        local chip = create("Frame", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -12, 0, 10),
            Size = UDim2.fromOffset(48, 22),
            BackgroundColor3 = Theme.Surface,
            BackgroundTransparency = 0.24,
            BorderSizePixel = 0,
            Parent = card
        })
        addCorner(chip, UDim.new(0, CHIP_RADIUS))
        addStroke(chip, Color3.new(1, 1, 1), 0.28)
        local valLbl = createLabel({
            Size = UDim2.fromScale(1, 1),
            TextSize = 12,
            FontFace = Fonts.Bold,
            TextColor3 = Theme.AccentText,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.None,
            Parent = chip
        })
        local tr = create("Frame", {
            Position = UDim2.new(0, 14, 0, height - 19),
            Size = UDim2.new(1, -28, 0, 6),
            BackgroundColor3 = Theme.Track,
            BackgroundTransparency = 0.24,
            BorderSizePixel = 0,
            Parent = card
        })
        addCorner(tr, UDim.new(1, 0))
        local fl = create("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = tr})
        addCorner(fl, UDim.new(1, 0))
        local fg = addGradient(fl, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.24), Theme.Accent, 0)
        local th = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0, 0.5),
            Size = UDim2.fromOffset(14, 14),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 3,
            Parent = tr
        })
        addCorner(th, UDim.new(1, 0))
        local ts = addStroke(th, Theme.Accent, 0.1, 2.2)
        table.insert(self._accentPaintCallbacks, function()
            fg.Color = ColorSequence.new(Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.24), Theme.Accent)
            ts.Color = Theme.Accent
            valLbl.TextColor3 = Theme.AccentText
        end)
        local zone = create("TextButton", {
            Position = UDim2.new(0, 8, 0, height - (isTouch and 37 or 31)),
            Size = UDim2.new(1, -16, 0, isTouch and 40 or 28),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 4,
            Parent = card
        })
        local cur = snapper.snap(initial)
        local dragging = false
        local lastTick = 0
        local function paint(d)
            local f = (maxV - minV) == 0 and 0 or (cur - minV) / (maxV - minV)
            tween(fl, {Size = UDim2.new(f, 0, 1, 0)}, d, Enum.EasingStyle.Linear)
            tween(th, {Position = UDim2.new(f, 0, 0.5, 0)}, d, Enum.EasingStyle.Linear)
            valLbl.Text = snapper.format(cur) .. (suffix or "")
            chip.Size = UDim2.fromOffset(math.max(valLbl.TextBounds.X + 16, 40), 22)
        end
        local function setVal(v)
            local sn = snapper.snap(v)
            if sn == cur then
                return
            end
            cur = sn
            paint(0.04)
            local n = os.clock()
            if n - lastTick > 0.05 then
                lastTick = n
                playSound("Tick", 0.9 + ((cur - minV) / math.max(maxV - minV, 1)) * 0.34)
            end
            safeCall(cb, cur)
        end
        local function fx(px)
            local w = tr.AbsoluteSize.X
            if w > 0 then
                setVal(minV + (maxV - minV) * math.clamp((px - tr.AbsolutePosition.X) / w, 0, 1))
            end
        end
        bindPress(zone, function(i)
            if isPointerPress(i) and self._showingSettings and not self._transitioning then
                dragging = true
                self._draggingControl = true
                tween(th, {Size = UDim2.fromOffset(18, 18)}, 0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
                fx(self:GetFacePointer().X)
            end
        end)
        self:_listen("Changed", function(i)
            if dragging and isPointerMove(i) then
                fx(self:GetFacePointer().X)
            end
        end)
        self:_listen("Ended", function(i)
            if dragging and isPointerPress(i) then
                dragging = false
                self._draggingControl = false
                tween(th, {Size = UDim2.fromOffset(14, 14)}, 0.22, Enum.EasingStyle.Quint)
            end
        end)
        task.defer(paint, 0)
        paint(0)
    end
    local function addDropdown(cat, title, desc, items, initial, cb)
        local baseH = desc and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT
        local card = makeCard(cat, "Frame", baseH)
        card.ClipsDescendants = true
        local hb = create("TextButton", {Size = UDim2.new(1, 0, 0, baseH), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = card})
        createTitleLabels(hb, title, desc, 185)
        local chip = create("Frame", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.fromOffset(152, CHIP_HEIGHT),
            BackgroundColor3 = Theme.Surface,
            BackgroundTransparency = 0.24,
            BorderSizePixel = 0,
            Parent = hb
        })
        addCorner(chip, UDim.new(0, CHIP_RADIUS))
        addStroke(chip, Color3.new(1, 1, 1), 0.28)
        local valLbl = createLabel({
            Position = UDim2.fromOffset(10, 0),
            Size = UDim2.new(1, -30, 1, 0),
            Text = tostring(initial),
            TextSize = 12,
            FontFace = Fonts.Bold,
            TextColor3 = Theme.AccentText,
            Parent = chip
        })
        local chev = createChevron(chip, 1, -6)
        local lh = create("Frame", {Position = UDim2.fromOffset(10, baseH), Size = UDim2.new(1, -20, 0, 0), BackgroundTransparency = 1, Parent = card})
        create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = lh})
        local open = false
        local cur = initial
        local optL = {}
        local function paint()
            for _, info in ipairs(optL) do
                info.Label.TextColor3 = info.Name == cur and Theme.AccentText or Theme.Muted
            end
            valLbl.Text = tostring(cur)
            valLbl.TextColor3 = Theme.AccentText
        end
        table.insert(self._accentPaintCallbacks, paint)
        local function setO(v)
            if v ~= open then
                playSound(v and "PopUp" or "PopDown")
            end
            open = v
            chev:Set(open)
            tween(card, {Size = UDim2.new(1, 0, 0, open and (baseH + rawlen(items) * (OPTION_HEIGHT + 4) + 8) or baseH)}, 0.36, Enum.EasingStyle.Quint)
        end
        for idx, item in ipairs(items) do
            local btn = create("TextButton", {
                Size = UDim2.new(1, 0, 0, OPTION_HEIGHT),
                BackgroundColor3 = Theme.Surface,
                BackgroundTransparency = 0.24,
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = idx,
                Parent = lh
            })
            addCorner(btn, UDim.new(0, CHIP_RADIUS))
            addStroke(btn, Color3.new(1, 1, 1), 0.28)
            local lbl = createLabel({
                Position = UDim2.fromOffset(12, 0),
                Size = UDim2.new(1, -24, 1, 0),
                Text = tostring(item),
                TextSize = 13,
                TextColor3 = item == cur and Theme.AccentText or Theme.Muted,
                Parent = btn
            })
            table.insert(optL, {Name = item, Label = lbl})
            bindClick(btn, function()
                cur = item
                paint()
                setO(false)
                safeCall(cb, item)
            end)
        end
        bindClick(hb, function()
            setO(not open)
        end)
    end
    local function addInput(cat, title, placeholder, onSubmit)
        local card = makeCard(cat, "Frame", ROW_HEIGHT_WITH_DESC)
        createLabel({Position = UDim2.fromOffset(14, 11), Size = UDim2.new(1, -28, 0, 17), Text = title, Parent = card})
        local field = create("Frame", {
            Position = UDim2.fromOffset(14, 32),
            Size = UDim2.new(1, -28, 0, 26),
            BackgroundColor3 = Theme.Surface,
            BackgroundTransparency = 0.22,
            BorderSizePixel = 0,
            Parent = card
        })
        addCorner(field, UDim.new(0, 9))
        local fS = addStroke(field, Color3.new(1, 1, 1), 0.28)
        local box = create("TextBox", {
            Position = UDim2.fromOffset(10, 0),
            Size = UDim2.new(1, -20, 1, 0),
            BackgroundTransparency = 1,
            Text = "",
            PlaceholderText = placeholder or "",
            PlaceholderColor3 = Theme.Muted,
            TextColor3 = Theme.Text,
            TextSize = 12,
            FontFace = Fonts.Regular,
            TextXAlignment = Enum.TextXAlignment.Left,
            ClearTextOnFocus = false,
            ClipsDescendants = true,
            Parent = field
        })
        box.Focused:Connect(function()
            tween(fS, {Color = Theme.Accent, Transparency = 0}, 0.15)
        end)
        box.FocusLost:Connect(function(ep)
            tween(fS, {Color = Color3.new(1, 1, 1), Transparency = 0.28}, 0.15)
            if ep and onSubmit then
                safeCall(onSubmit, box.Text)
            end
        end)
        return box
    end
    local function addKeybind(cat, title, desc, initial, cb)
        local card = makeCard(cat, "Frame", desc and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT)
        createTitleLabels(card, title, desc, 110)
        local cbBtn = create("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.fromOffset(66, CHIP_HEIGHT),
            BackgroundColor3 = Theme.Surface,
            BackgroundTransparency = 0.24,
            Text = "",
            AutoButtonColor = false,
            Parent = card
        })
        addCorner(cbBtn, UDim.new(0, CHIP_RADIUS))
        local st = addStroke(cbBtn, Color3.new(1, 1, 1), 0.28)
        local lbl = createLabel({
            Size = UDim2.fromScale(1, 1),
            Text = getKeyName(initial),
            TextSize = 12,
            FontFace = Fonts.Bold,
            TextColor3 = Theme.Muted,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.None,
            Parent = cbBtn
        })
        local listening = false
        local val = initial
        local function ref()
            lbl.Text = listening and "..." or getKeyName(val)
            tween(st, {
                Color = listening and Theme.Accent or Color3.new(1, 1, 1),
                Transparency = listening and 0 or 0.28
            }, 0.15)
            tween(lbl, {TextColor3 = listening and Theme.AccentText or Theme.Muted}, 0.15)
        end
        bindClick(cbBtn, function()
            listening = not listening
            ref()
        end)
        self:_listen("Began", function(i)
            if not listening or not self._showingSettings or i.UserInputType ~= Enum.UserInputType.Keyboard then
                return
            end
            self._consumedKey = i.KeyCode
            self._consumedAt = os.clock()
            listening = false
            if i.KeyCode ~= Enum.KeyCode.Escape then
                val = i.KeyCode
                safeCall(cb, val)
            end
            ref()
        end)
    end
    local function addButton(cat, title, desc, icon, isPrimary, cb)
        local card = makeCard(cat, "TextButton", desc and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT)
        card.ClipsDescendants = true
        attachPressFeedback(card)
        if isPrimary then
            card.BackgroundTransparency = 0.06
            local grad = card:FindFirstChildOfClass("UIGradient")
            if grad then
                grad.Color = ColorSequence.new(Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.2), Theme.Accent)
                table.insert(self._accentPaintCallbacks, function()
                    grad.Color = ColorSequence.new(Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.2), Theme.Accent)
                end)
            end
        end
        if icon then
            createIcon(card, icon, isPrimary and Theme.OnAccent or Theme.Accent, UDim2.new(0, 14, 0.5, 0))
        end
        local tl, dl = createTitleLabels(card, title, desc, 34)
        if icon then
            tl.Position += UDim2.fromOffset(26, 0)
            tl.Size -= UDim2.fromOffset(26, 0)
            if dl then
                dl.Position += UDim2.fromOffset(26, 0)
                dl.Size -= UDim2.fromOffset(26, 0)
            end
        end
        if isPrimary then
            tl.TextColor3 = Theme.OnAccent
            if dl then
                dl.TextColor3 = rgb(232, 234, 240)
            end
        end
        createIcon(card, "chevron-right", isPrimary and Theme.OnAccent or Theme.Muted, UDim2.new(1, -30, 0.5, 0))
        bindClick(card, function()
            playSound("Click")
            spawnRipple(card, isPrimary and Theme.OnAccent or Theme.Accent, self)
            safeCall(cb)
        end)
        return tl, dl
    end

    addSection("Glass", "Liquid Glass Surface")
    addToggle("Glass", "Liquid Glass", "Frosted optical overlay (off shows pure background media)", self.LiquidGlass, function(v)
        self:SetLiquidGlass(v)
    end)
    addSlider("Glass", "Blur Strength", "Depth blur applied behind the glass panel", 0, 32, 1, options.BlurSize or 22, "", function(v)
        self:SetBlurSize(v)
    end)
    addSlider("Glass", "Glass Transparency", "Adjust translucency of the liquid glass pane", 0, 0.72, 0.01, self.GlassOpacity, "", function(v)
        self:SetGlassOpacity(v)
    end)
    addToggle("Glass", "Screen Backdrop", "Subtle neutral wash in Flat 2D mode", options.ScreenEffects ~= false, function(v)
        self:SetScreenEffects(v)
    end)
    self._settingsSync.Effects = addToggle("Glass", "Glass GFX", "Caustic blooms, glares, specular glint & ripples", effectsEnabled, function(v)
        Library:SetEffects(v)
    end)
    addDropdown("Glass", "Accent Theme", "Monochrome frost accent presets", {"Obsidian", "Ash Frost", "Chrome Silver", "Crimson Ink", "Bone Ivory", "Void Noir"}, self.AccentName, function(v)
        self:ApplyAccentTheme(v)
    end)

    addSection("Media", "Background Image / GIF")
    local bgBox = addInput("Media", "Paste Image URL, GIF URL, or Asset ID", "https://...gif  or  rbxassetid://...  or  ID", function(t)
        self:SetBackground(t)
    end)
    addButton("Media", "Apply Background", "Decodes & stretches PNG, JPG, WebP, GIF, or ID", "image", true, function()
        self:SetBackground(bgBox.Text)
    end)
    addButton("Media", "Clear Background", "Remove media and restore pure liquid glass", "circle-x", false, function()
        bgBox.Text = ""
        self:ClearBackground()
    end)
    addSlider("Media", "Background Opacity", "Visibility of the stretched image or GIF", 0, 1, 0.05, self.BgOpacity, "", function(v)
        self:SetBackgroundOpacity(v)
    end)
    addDropdown("Media", "Scale Mode", "Stretch fills the entire UI frame edge-to-edge", {"Stretch", "Fit", "Crop", "Tile"}, self.BgScaleName, function(v)
        self:SetBackgroundScaleType(v)
    end)

    addSection("3D", "Perspective Mode")
    addDropdown("3D", "View Mode", "Flat 2D default or live 3D mouse tilt slab", {"Flat 2D", "Mouse Tilt (from 3D)"}, self.Mode3D, function(v)
        self:Set3DMode(v)
    end)
    addSlider("3D", "Tilt Intensity", "Strength of 3D mouse tilt & specular shift", 0, 2, 0.1, self.TiltStrength, "x", function(v)
        self:SetTiltStrength(v)
    end)
    addButton("3D", "Return to Main Panel", "Play portal bloom transition back to front", "arrow-left", true, function()
        self:OpenSettings(false, backButton)
    end)

    addSection("System", "HUD & Interface")
    self._settingsSync.FeatureHUD = addToggle("System", "Active Feature HUD", "Floating pill listing active toggles & keybinds", self.FeatureHUDEnabled, function(v)
        self:SetFeatureHUD(v)
    end)
    addToggle("System", "HUD Shows Bound Keys", "Include bound keybinds even when not held", self.HUDShowKeybinds, function(v)
        self:SetHUDShowKeybinds(v)
    end)
    addSlider("System", "Window Scale", "Resize the overall interface scale", 0.7, 1.25, 0.05, self.UserScale, "x", function(v)
        self:SetUserScale(v)
    end)
    if not isTouch then
        self._settingsSync.CloudCursor = addToggle("System", "Frost Cursor", "Minimal monochrome glass cursor with trail", options.CloudCursor == true, function(v)
            self:SetCloudCursor(v)
        end)
        addDropdown("System", "Cursor Style", "Choose the monochrome cursor finish", {"Frost", "Obsidian", "Chrome", "Ivory", "Crimson", "Cycle", "Random"}, options.CursorStyle or "Random", function(v)
            self:SetCursorStyle(v)
        end)
    end
    addKeybind("System", "Toggle UI Keybind", "Press this key to hide or show the window", self.Keybind, function(k)
        self:SetKeybind(k)
    end)
    self._settingsSync.CollapseEnabled = addToggle("System", "Taskbar Collapse", "Whole-UI shutter collapse vs morph into icon", options.CollapseEnabled ~= false, function(v)
        self:SetCollapseEnabled(v)
    end)
    addToggle("System", "Keep On Screen", "Prevent dragging the window outside the viewport", options.KeepOnScreen ~= false, function(v)
        self:SetKeepOnScreen(v)
    end)
    addToggle("System", "Click Ripple Effects", "Expanding frosted ring on click", options.ClickEffect ~= false, function(v)
        self.ClickEffect = v
    end)
    addToggle("System", "Sound Effects", "Sleek tactile glass & studio haptic SFX", Library.SoundsEnabled, function(v)
        Library:SetSoundEnabled(v)
    end)
    addSlider("System", "Sound Volume", "Master output level for UI sound effects", 0, 100, 5, math.floor(Library.SoundVolume * 100 + 0.5), "%", function(v)
        Library:SetSoundVolume(v / 100)
    end)

    addSection("System", "Cache & Preferences")
    local _, cacheDesc = addButton("System", "Clear Media Cache", "0 files · 0 B cached  ·  tap to clear", "trash-2", false, function()
        self:ClearMediaCache()
    end)
    self._cacheDescLabel = cacheDesc
    addButton("System", "Save UI Preferences", "Persist glass, view, HUD, theme & background", "save", true, function()
        local ok, err = self:SaveUIPrefs()
        self:Notify({
            Title = ok and "Preferences saved" or "Save failed",
            Content = ok and "Stored in " .. getPrefsPath() or tostring(err),
            Type = ok and "Success" or "Error",
            Duration = 2.6
        })
    end)
    addButton("System", "Load UI Preferences", "Restore your saved UI & background settings", "folder-open", false, function()
        local ok, err = self:LoadUIPrefs()
        self:Notify({
            Title = ok and "Preferences loaded" or "Load failed",
            Content = ok and "Applied saved UI settings" or tostring(err),
            Type = ok and "Success" or "Error",
            Duration = 2.6
        })
    end)
    addButton("System", "Reset Window Position", "Smoothly re-center the panel on your screen", "locate-fixed", false, function()
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or self.Gui.AbsoluteSize
        self._centerPx = vp * 0.5
        self._basePosition = UDim2.fromScale(0.5, 0.5)
        tween(self.Root, {Position = self._basePosition}, 0.4, Enum.EasingStyle.Quint)
    end)
    addButton("System", "Reset UI Defaults", "Restore default liquid glass, theme & 2D mode", "rotate-ccw", false, function()
        self:ApplyAccentTheme("Obsidian")
        self:SetLiquidGlass(true)
        self:SetGlassOpacity(0.42)
        self:SetBlurSize(22)
        self:SetBackgroundOpacity(0.85)
        self:SetBackgroundScaleType("Stretch")
        self:Set3DMode("Flat 2D")
        self:SetTiltStrength(1)
        self:SetUserScale(1)
        Library:SetEffects(true)
        Library:SetSoundEnabled(true)
        Library:SetSoundVolume(0.44)
        self:Notify({Title = "Defaults restored", Content = "Liquid Glass 2D settings reset", Type = "Info", Duration = 2.4})
    end)
    task.defer(function()
        self:_refreshCacheLabel()
    end)
end

function Window:_syncEffectSettings(e)
    if self._settingsSync and self._settingsSync.Effects then
        self._settingsSync.Effects(e)
    end
    self:_updateGlassAppearance()
end

function Library:Notify(o)
    local w = Library.Windows[rawlen(Library.Windows)]
    if w then
        return w:Notify(o)
    end
end

function Library:Confirm(o)
    local w = Library.Windows[rawlen(Library.Windows)]
    if w then
        return w:Confirm(o)
    end
end

function Library:Dialog(o)
    local w = Library.Windows[rawlen(Library.Windows)]
    if w then
        return w:Dialog(o)
    end
end

function Window:_refreshControls()
    local controls = {}
    local face = self:_activeFace()
    if face then
        for _, d in ipairs(face:GetDescendants()) do
            if d:IsA("GuiButton") or d:IsA("TextBox") or d:GetAttribute("NoDrag") then
                table.insert(controls, d)
            end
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
    local face = self:_activeFace()
    for _, c in ipairs(self._controls) do
        if c.Parent and isPointInside(point, c) and isRegionVisible(c, face, point) then
            return true
        end
    end
    return false
end

function Window:_overOverlay(point)
    if not self._in3D then
        if self._grip and isPointInside(point, self._grip) then
            return true
        end
        if self.OpenButton and self.OpenButton.Visible and isPointInside(point, self.OpenButton) then
            return true
        end
        if self._hud and self._hud.Visible and isPointInside(point, self._hud) then
            return true
        end
        for _, child in ipairs(self.NotifyHolder:GetChildren()) do
            if child:IsA("GuiObject") and isPointInside(point, child) then
                return true
            end
        end
    end
    return false
end

function Window:_enableDrag()
    local dragging = false
    local pointerDown = false
    local grabOffsetScreen = Vector2.zero
    local function getCenterScreen()
        if self._in3D then
            return self._centerPx or ((workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or self.Gui.AbsoluteSize) * 0.5)
        end
        local root = self.Root
        return root.AbsolutePosition + root.AbsoluteSize * root.AnchorPoint - self.Gui.AbsolutePosition
    end
    table.insert(self._connections, UserInputService.InputBegan:Connect(function(input)
        if not isPointerPress(input) or not self.Open or self._transitioning or self._animatingHide then
            return
        end
        if not self._in3D and not self.Root.Visible then
            return
        end
        pointerDown = true
        local sp = getPointerPosition()
        local fp = self:GetFacePointer()
        if not isPointInside(fp, self:_activeFace()) or self:_overControl(fp) or self:_overOverlay(sp) then
            return
        end
        local pressedAt = os.clock()
        local pressOffset = sp - getCenterScreen()
        task.defer(function()
            if not pointerDown or dragging or not self.Open or self._destroyed or self._transitioning or self._draggingControl or self._animatingHide then
                return
            end
            if lastControlPress >= pressedAt - 0.002 then
                return
            end
            dragging = true
            grabOffsetScreen = pressOffset
            if not self._in3D then
                tween(self.Scale, {Scale = (self._fitScale or 1) * 1.015}, 0.18, Enum.EasingStyle.Quint)
            end
        end)
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if isPointerPress(input) then
            pointerDown = false
        end
        if dragging and isPointerPress(input) then
            dragging = false
            if not self._in3D then
                tween(self.Scale, {Scale = self._fitScale or 1}, 0.36, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
            end
            self:_clampToScreen()
        end
    end))
    table.insert(self._frameSteps, function(dt)
        if not dragging then
            return
        end
        local blended = getCenterScreen():Lerp(getPointerPosition() - grabOffsetScreen, 1 - math.exp(-dt * 42))
        self._centerPx = blended
        self.Root.Position = UDim2.fromOffset(blended.X, blended.Y)
        self._basePosition = self.Root.Position
    end)
end

local TASKBAR_TOP_MARGIN = 14

function Window:_createTaskbar(options)
    local taskbar = create("Frame", {
        Name = "Taskbar",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, TASKBAR_TOP_MARGIN),
        Size = UDim2.fromOffset(240, TASKBAR_HEIGHT),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 30,
        Parent = self.Gui
    })
    local taskbarShadow = createShadow(taskbar, 24, 1, 0, 4)
    local bar = create("CanvasGroup", {
        Name = "Bar",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.GlassTint,
        BackgroundTransparency = 0.28,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        Parent = taskbar
    })
    addCorner(bar, UDim.new(0, TASKBAR_HEIGHT / 2))
    local barStroke = addStroke(bar, Color3.new(1, 1, 1), 1, 1.5)
    addFresnelGradient(barStroke, 38, 0.04, 0.54)
    createGlassBackdropBase(bar, -1, 1)
    createGlassSheenBand(bar, 0)
    createGlassGrain(bar, 0.94, 0)
    createGlassTopEdge(bar, 2, 0.08)
    createGlassBottomEdge(bar, 2, 0.42)
    local row = create("Frame", {Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Parent = bar})
    addPadding(row, 14, 9)
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 6),
        Parent = row
    })
    local logo = create("ImageLabel", {
        Size = UDim2.fromOffset(24, 22),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Accent,
        ScaleType = Enum.ScaleType.Fit,
        LayoutOrder = 1,
        Parent = row
    })
    applyIcon(logo, options.Icon or Assets.Logo)
    local badge = create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 5, 0, -5),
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
    loopTween(create("UIScale", {Parent = badge}), {Scale = 1.18}, 0.7)
    local title = createLabel({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = options.Title or "Frost Glass",
        TextSize = 14,
        FontFace = Fonts.Bold,
        TextTruncate = Enum.TextTruncate.None,
        LayoutOrder = 2,
        Parent = row
    })
    create("Frame", {
        Size = UDim2.fromOffset(1, 20),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.5,
        BorderSizePixel = 0,
        LayoutOrder = 3,
        Parent = row
    })
    local expandButton = create("TextButton", {
        Name = "Expand",
        Size = UDim2.fromOffset(32, 32),
        BackgroundColor3 = Color3.new(1, 1, 1),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = 100,
        Parent = row
    })
    addCorner(expandButton, UDim.new(1, 0))
    addGradient(expandButton, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.18), Theme.Accent, 90)
    local expandCaret = createCaret(expandButton, Theme.OnAccent, 15, 2, true)
    local pulseRing = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ZIndex = 1,
        Parent = expandButton
    })
    addCorner(pulseRing, UDim.new(1, 0))
    loopTween(create("UIScale", {Parent = pulseRing}), {Scale = 1.3}, 1.15)
    loopTween(addStroke(pulseRing, Theme.Accent, 0.35, 1.8), {Transparency = 1}, 1.15)
    bindHover(expandButton, function()
        tween(expandCaret.Holder, {Position = UDim2.new(0.5, 0, 0.5, 2)}, 0.15)
    end, function()
        tween(expandCaret.Holder, {Position = UDim2.fromScale(0.5, 0.5)}, 0.2)
    end)
    bindClick(expandButton, function()
        spawnRipple(expandButton, Theme.OnAccent)
        self:Collapse(false)
    end)
    self:_bindTooltip(expandButton, "Expand window")
    local function syncWidth()
        taskbar.Size = UDim2.fromOffset(row.AbsoluteSize.X, TASKBAR_HEIGHT)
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
    table.insert(self._connections, UserInputService.InputBegan:Connect(function(input)
        if not isPointerPress(input) or self.State ~= "Taskbar" or not taskbar.Visible then
            return
        end
        pointerDown = true
        local ptr = getPointerPosition()
        local overB = false
        for _, c in ipairs(row:GetChildren()) do
            if c:IsA("GuiButton") and isPointInside(ptr, c) then
                overB = true
                break
            end
        end
        if isPointInside(ptr, taskbar) and not overB then
            local pa = os.clock()
            local po = ptr - getAnchor()
            task.defer(function()
                if pointerDown and not dragging and self.State == "Taskbar" and not self._destroyed and lastControlPress < pa - 0.002 then
                    dragging = true
                    grabOffset = po
                end
            end)
        end
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if isPointerPress(input) then
            pointerDown = false
            if dragging then
                dragging = false
                self._taskbarBase = taskbar.Position
            end
        end
    end))
    table.insert(self._frameSteps, function(dt)
        if not dragging then
            return
        end
        local gs = self.Gui.AbsoluteSize
        local hw = taskbar.AbsoluteSize.X / 2
        local t = getPointerPosition() - grabOffset
        local clamped = Vector2.new(
            math.clamp(t.X, math.min(hw, gs.X / 2), math.max(gs.X - hw, gs.X / 2)),
            math.clamp(t.Y, 0, math.max(gs.Y - TASKBAR_HEIGHT, 0))
        )
        local bl = getAnchor():Lerp(clamped, 1 - math.exp(-dt * 40))
        taskbar.Position = UDim2.fromOffset(bl.X, bl.Y)
        self._taskbarBase = UDim2.fromOffset(bl.X, bl.Y)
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
        BackgroundColor3 = (tab._pastel or PASTELS[1]).Fill,
        BackgroundTransparency = 0.22,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = 10 + rawlen(self.Tabs),
        Parent = self._taskbarRow
    })
    addCorner(button, UDim.new(0, 10))
    addStroke(button, Color3.new(1, 1, 1), 0.34)
    self:_bindTooltip(button, tab.Name)
    local image
    if icon ~= nil then
        image = create("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(15, 15),
            BackgroundTransparency = 1,
            ImageColor3 = (tab._pastel or PASTELS[1]).Ink,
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
            Size = UDim2.fromScale(1, 1),
            Text = string.upper(string.sub(tab.Name, 1, 1)),
            TextSize = 13,
            FontFace = Fonts.Bold,
            TextColor3 = (tab._pastel or PASTELS[1]).Ink,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.None,
            Parent = button
        })
    end
    tab._taskbarActive = false
    function tab._setTaskbarActive(active)
        tab._taskbarActive = active
        local p = tab._pastel or PASTELS[1]
        tween(button, {
            BackgroundTransparency = active and 0.04 or 0.22,
            BackgroundColor3 = active and Theme.Accent or p.Fill
        }, 0.2)
        if image then
            tween(image, {ImageColor3 = active and Theme.OnAccent or p.Ink}, 0.2)
        else
            tween(letter, {TextColor3 = active and Theme.OnAccent or p.Ink}, 0.2)
        end
    end
    bindHover(button, function()
        if not tab._taskbarActive then
            tween(button, {BackgroundTransparency = 0.06}, 0.12)
        end
    end, function()
        if not tab._taskbarActive then
            tween(button, {BackgroundTransparency = 0.22}, 0.2)
        end
    end)
    bindClick(button, function()
        self:SelectTab(tab)
        self:Collapse(false)
    end)
end

function Window:_getTaskbarCenter()
    local guiSize = self.Gui.AbsoluteSize
    local base = self._taskbarBase
    return Vector2.new(base.X.Scale * guiSize.X + base.X.Offset, base.Y.Scale * guiSize.Y + base.Y.Offset + TASKBAR_HEIGHT * 0.5)
end

function Window:_restoreCorners()
    if self._bodyCorner then
        self._bodyCorner.CornerRadius = UDim.new(0, BODY_RADIUS)
    end
    if self._settingsCorner then
        self._settingsCorner.CornerRadius = UDim.new(0, BODY_RADIUS)
    end
    if self._frontAtmo and self._frontAtmo.InnerCorner then
        self._frontAtmo.InnerCorner.CornerRadius = UDim.new(0, BODY_RADIUS - 1)
    end
    if self._backAtmo and self._backAtmo.InnerCorner then
        self._backAtmo.InnerCorner.CornerRadius = UDim.new(0, BODY_RADIUS - 1)
    end
end

function Window:_playCollapseToTaskbar(generation)
    if self._collapseCleanup then
        self._collapseCleanup()
    end
    self._animatingHide = true
    if self._in3D then
        self:_exitLive3D()
    end
    self:_restoreCorners()
    local root = self.Root
    local face = self:_activeFace()
    local faceStroke = self._showingSettings and self.SettingsStroke or self.BodyStroke
    local fitScale = self._fitScale or 1
    local savedRootSize = self._defaultSize or UDim2.fromOffset(640, 480)
    local scaleVal = math.max(fitScale, 0.01)
    local startW = savedRootSize.X.Offset > 0 and savedRootSize.X.Offset or (root.AbsoluteSize.X / scaleVal)
    local startH = savedRootSize.Y.Offset > 0 and savedRootSize.Y.Offset or (root.AbsoluteSize.Y / scaleVal)
    local startFaceSize = UDim2.fromOffset(startW, startH)
    local curCenter = self._centerPx or (self.Gui.AbsoluteSize * 0.5)
    local dockCenter = self:_getTaskbarCenter()
    local gripWasVisible = self._grip and self._grip.Visible or false

    self._syncTaskbarWidth()
    local targetW = math.max(self.Taskbar.AbsoluteSize.X, 180)

    if self.Shadow then
        self.Shadow.Visible = false
    end
    if self._grip then
        self._grip.Visible = false
    end

    root.Size = startFaceSize
    root.Position = UDim2.fromOffset(curCenter.X, curCenter.Y)
    root.Visible = true
    self.Scale.Scale = fitScale

    local savedFaceAnchor = face.AnchorPoint
    local savedFacePos = face.Position
    local savedFaceSize = face.Size

    local clipHolder = create("CanvasGroup", {
        Name = "CollapseClip",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.GlassTint,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        GroupTransparency = 0,
        ZIndex = 2,
        Parent = root
    })
    local clipCorner = addCorner(clipHolder, UDim.new(0, BODY_RADIUS))
    local clipStroke = addStroke(clipHolder, Color3.new(1, 1, 1), 0.06, 1.6)
    addFresnelGradient(clipStroke, self._showingSettings and 138 or 42, 0.02, 0.56)

    face.AnchorPoint = Vector2.new(0.5, 0.5)
    face.Position = UDim2.fromScale(0.5, 0.5)
    face.Size = startFaceSize
    face.GroupTransparency = 0
    face.Parent = clipHolder
    faceStroke.Transparency = 1

    local topBar = create("Frame", {
        Name = "CollapseTopBar",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.new(1, -18, 0, 10),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 97,
        Parent = root
    })
    addCorner(topBar, UDim.new(1, 0))
    local topBarStroke = addStroke(topBar, Color3.new(1, 1, 1), 1, 1.1)
    local topBarCore = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(0.62, 0, 0, 2),
        BackgroundColor3 = Theme.Accent,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 98,
        Parent = topBar
    })
    addCorner(topBarCore, UDim.new(1, 0))

    local bottomBar = create("Frame", {
        Name = "CollapseBottomBar",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 1, 0),
        Size = UDim2.new(1, -18, 0, 10),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 97,
        Parent = root
    })
    addCorner(bottomBar, UDim.new(1, 0))
    local bottomBarStroke = addStroke(bottomBar, Color3.new(1, 1, 1), 1, 1.1)
    local bottomBarCore = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(0.62, 0, 0, 2),
        BackgroundColor3 = Theme.Accent,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 98,
        Parent = bottomBar
    })
    addCorner(bottomBarCore, UDim.new(1, 0))

    local seam = create("Frame", {
        Name = "CollapseSeam",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, -24, 0, 2),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 99,
        Parent = root
    })

    local taskbar = self.Taskbar
    local taskbarReady = false
    local cleaned = false
    local conn

    local function cleanup(isFinal)
        if cleaned then
            return
        end
        cleaned = true
        self._collapseCleanup = nil
        if conn then
            conn:Disconnect()
            conn = nil
        end
        if seam and seam.Parent then
            seam:Destroy()
        end
        if topBar and topBar.Parent then
            topBar:Destroy()
        end
        if bottomBar and bottomBar.Parent then
            bottomBar:Destroy()
        end
        if face and face.Parent == clipHolder then
            face.Parent = root
            face.AnchorPoint = savedFaceAnchor
            face.Position = savedFacePos
            face.Size = savedFaceSize
        end
        if clipHolder and clipHolder.Parent then
            clipHolder:Destroy()
        end
        if face and face.Parent then
            face.GroupTransparency = 0
        end
        if faceStroke and faceStroke.Parent then
            faceStroke.Transparency = 0.06
        end
        if self._grip and self._grip.Parent then
            self._grip.Visible = gripWasVisible
        end
        if root and root.Parent then
            root.Size = savedRootSize
            root.Position = self._basePosition
            if isFinal and self._stateGeneration == generation and self.State ~= "Open" then
                root.Visible = false
            end
        end
        if self.Scale and self.Scale.Parent then
            self.Scale.Scale = fitScale
        end
        self:_restoreCorners()
        self._animatingHide = false
    end
    self._collapseCleanup = function()
        cleanup(false)
    end

    local startedAt = os.clock()
    conn = RunService.RenderStepped:Connect(function()
        if self._stateGeneration ~= generation or self._destroyed or cleaned then
            cleanup(false)
            return
        end
        local elapsed = os.clock() - startedAt
        if elapsed < 0.34 then
            local pClose = easeInOutQuart(segT(elapsed, 0, 0.34))
            local curH = lerpNum(startH, 14, pClose)
            local curCorner = lerpNum(BODY_RADIUS, 7, pClose)
            root.Size = UDim2.fromOffset(startW, curH)
            root.Position = UDim2.fromOffset(curCenter.X, curCenter.Y)
            self.Scale.Scale = fitScale
            clipCorner.CornerRadius = UDim.new(0, curCorner)
            local faceFade = easeInOutCubic(segT(elapsed, 0.12, 0.22))
            face.GroupTransparency = faceFade
            clipHolder.BackgroundTransparency = lerpNum(1, 0.12, faceFade)
        else
            local pMorph = easeInOutQuint(segT(elapsed, 0.34, 0.3))
            local curW = lerpNum(startW, targetW, pMorph)
            local curH = lerpNum(14, TASKBAR_HEIGHT, pMorph)
            local curX = lerpNum(curCenter.X, dockCenter.X, pMorph)
            local curY = lerpNum(curCenter.Y, dockCenter.Y, pMorph)
            root.Size = UDim2.fromOffset(curW, curH)
            root.Position = UDim2.fromOffset(curX, curY)
            self.Scale.Scale = lerpNum(fitScale, 1, pMorph)
            clipCorner.CornerRadius = UDim.new(0, lerpNum(7, TASKBAR_HEIGHT / 2, pMorph))
            face.GroupTransparency = 1
            clipHolder.BackgroundTransparency = 0.12
        end

        local barAlpha
        if elapsed < 0.34 then
            local pIn = easeOutQuad(segT(elapsed, 0, 0.1))
            barAlpha = lerpNum(1, 0.04, pIn)
        else
            local pOut = easeOutCubic(segT(elapsed, 0.34, 0.2))
            barAlpha = lerpNum(0.04, 1, pOut)
        end
        topBar.BackgroundTransparency = barAlpha
        topBarStroke.Transparency = lerpNum(0.18, 1, barAlpha)
        topBarCore.BackgroundTransparency = lerpNum(0.28, 1, barAlpha)
        bottomBar.BackgroundTransparency = barAlpha
        bottomBarStroke.Transparency = lerpNum(0.18, 1, barAlpha)
        bottomBarCore.BackgroundTransparency = lerpNum(0.28, 1, barAlpha)

        if elapsed >= 0.33 and elapsed <= 0.58 then
            local pSeam = easeOutCubic(segT(elapsed, 0.33, 0.25))
            seam.Size = UDim2.new(lerpNum(0.95, 0.3, pSeam), 0, 0, lerpNum(2, 1, pSeam))
            seam.BackgroundTransparency = lerpNum(0.06, 1, pSeam)
        else
            seam.BackgroundTransparency = 1
        end

        if elapsed >= 0.54 then
            if not taskbarReady then
                taskbarReady = true
                taskbar.Position = self._taskbarBase
                self._taskbarBar.GroupTransparency = 1
                self._taskbarStroke.Transparency = 1
                self._taskbarShadow.ImageTransparency = 1
                taskbar.Visible = true
            end
            local pHand = easeOutCubic(segT(elapsed, 0.54, 0.18))
            self._taskbarBar.GroupTransparency = 1 - pHand
            self._taskbarStroke.Transparency = lerpNum(1, 0.06, pHand)
            self._taskbarShadow.ImageTransparency = lerpNum(1, 0.72, pHand)
            clipHolder.GroupTransparency = pHand
            clipHolder.BackgroundTransparency = lerpNum(0.12, 1, pHand)
            clipStroke.Transparency = lerpNum(0.06, 1, pHand)
        end

        if elapsed >= 0.72 then
            self._taskbarBar.GroupTransparency = 0
            self._taskbarStroke.Transparency = 0.06
            self._taskbarShadow.ImageTransparency = 0.72
            cleanup(true)
        end
    end)
end

function Window:_getReopenCenter()
    if not self._reopenHolder then
        return Vector2.new(38, self.Gui.AbsoluteSize.Y * 0.5)
    end
    local p = self._reopenHolder.Position
    return Vector2.new(p.X.Scale * self.Gui.AbsoluteSize.X + p.X.Offset, p.Y.Scale * self.Gui.AbsoluteSize.Y + p.Y.Offset)
end

function Window:_playMorphToIcon(generation)
    if self._collapseCleanup then
        self._collapseCleanup()
    end
    self._animatingHide = true
    if self._in3D then
        self:_exitLive3D()
    end
    local root = self.Root
    local face = self:_activeFace()
    local faceCorner = self._showingSettings and self._settingsCorner or self._bodyCorner
    local innerCorner = (self._showingSettings and self._backAtmo or self._frontAtmo).InnerCorner
    local faceStroke = self._showingSettings and self.SettingsStroke or self.BodyStroke
    local curCenter = self._centerPx or (self.Gui.AbsoluteSize * 0.5)
    local iconCenter = self:_getReopenCenter()
    root.Position = UDim2.fromOffset(curCenter.X, curCenter.Y)
    root.Visible = true
    if self.Shadow then
        self.Shadow.Visible = false
    end
    playSound("Poof")
    tween(root, {Position = UDim2.fromOffset(iconCenter.X, iconCenter.Y)}, 0.42, Enum.EasingStyle.Quint)
    tween(self.Scale, {Scale = 0.08}, 0.42, Enum.EasingStyle.Quint)
    if faceCorner then
        tween(faceCorner, {CornerRadius = UDim.new(0, 220)}, 0.34, Enum.EasingStyle.Quint)
    end
    if innerCorner then
        tween(innerCorner, {CornerRadius = UDim.new(0, 220)}, 0.34, Enum.EasingStyle.Quint)
    end
    tween(face, {GroupTransparency = 1}, 0.28, Enum.EasingStyle.Quad)
    tween(faceStroke, {Transparency = 1}, 0.24)
    task.delay(0.24, function()
        if self._stateGeneration ~= generation or self._destroyed then
            return
        end
        self:_updateReopenButton()
    end)
    task.delay(0.44, function()
        self._animatingHide = false
        self:_restoreCorners()
        if self._stateGeneration == generation and self.State ~= "Open" then
            root.Visible = false
            root.Position = self._basePosition
        end
    end)
end

function Window:_playMorphFromIcon(generation)
    if self._collapseCleanup then
        self._collapseCleanup()
    end
    self._animatingHide = true
    self:_restoreCorners()
    local root = self.Root
    local face = self:_activeFace()
    local faceCorner = self._showingSettings and self._settingsCorner or self._bodyCorner
    local innerCorner = (self._showingSettings and self._backAtmo or self._frontAtmo).InnerCorner
    local faceStroke = self._showingSettings and self.SettingsStroke or self.BodyStroke
    local fitScale = self._fitScale or 1
    local iconCenter = self:_getReopenCenter()
    local targetCenter = self._centerPx or (self.Gui.AbsoluteSize * 0.5)
    root.Size = self._defaultSize or UDim2.fromOffset(640, 480)
    root.Position = UDim2.fromOffset(iconCenter.X, iconCenter.Y)
    self.Scale.Scale = 0.08
    if faceCorner then
        faceCorner.CornerRadius = UDim.new(0, 220)
    end
    if innerCorner then
        innerCorner.CornerRadius = UDim.new(0, 220)
    end
    face.GroupTransparency = 1
    faceStroke.Transparency = 1
    root.Visible = true
    if self.Shadow then
        self.Shadow.Visible = false
    end
    tween(root, {Position = UDim2.fromOffset(targetCenter.X, targetCenter.Y)}, 0.46, Enum.EasingStyle.Quint)
    tween(self.Scale, {Scale = fitScale}, 0.46, Enum.EasingStyle.Quint)
    if faceCorner then
        tween(faceCorner, {CornerRadius = UDim.new(0, BODY_RADIUS)}, 0.36, Enum.EasingStyle.Quint)
    end
    if innerCorner then
        tween(innerCorner, {CornerRadius = UDim.new(0, BODY_RADIUS - 1)}, 0.36, Enum.EasingStyle.Quint)
    end
    tween(face, {GroupTransparency = 0}, 0.34, Enum.EasingStyle.Quint)
    tween(faceStroke, {Transparency = 0.06}, 0.28)
    task.delay(0.48, function()
        self._animatingHide = false
        if self._stateGeneration ~= generation or self._destroyed then
            return
        end
        self:_restoreCorners()
        if self.Mode3D == "Mouse Tilt (from 3D)" and workspace.CurrentCamera then
            self:_enterLive3D()
        end
        self:_syncShadowVisibility()
        self:_sweepShine()
    end)
end

function Window:_playExpandFromTaskbar(generation)
    if self._collapseCleanup then
        self._collapseCleanup()
    end
    self._animatingHide = true
    self:_restoreCorners()
    local root = self.Root
    local face = self:_activeFace()
    local faceStroke = self._showingSettings and self.SettingsStroke or self.BodyStroke
    local fitScale = self._fitScale or 1
    local savedRootSize = self._defaultSize or UDim2.fromOffset(640, 480)
    local scaleVal = math.max(fitScale, 0.01)
    local startW = savedRootSize.X.Offset > 0 and savedRootSize.X.Offset or (root.AbsoluteSize.X / scaleVal)
    local startH = savedRootSize.Y.Offset > 0 and savedRootSize.Y.Offset or (root.AbsoluteSize.Y / scaleVal)
    local startFaceSize = UDim2.fromOffset(startW, startH)
    local dockCenter = self:_getTaskbarCenter()
    local targetCenter = self._centerPx or (self.Gui.AbsoluteSize * 0.5)
    local gripWasVisible = self._grip and self._grip.Visible or false

    self._syncTaskbarWidth()
    local barW = math.max(self.Taskbar.AbsoluteSize.X, 180)

    if self.Shadow then
        self.Shadow.Visible = false
    end
    if self._grip then
        self._grip.Visible = false
    end

    root.Size = UDim2.fromOffset(barW, TASKBAR_HEIGHT)
    root.Position = UDim2.fromOffset(dockCenter.X, dockCenter.Y)
    self.Scale.Scale = 1
    root.Visible = true

    local savedFaceAnchor = face.AnchorPoint
    local savedFacePos = face.Position
    local savedFaceSize = face.Size

    local clipHolder = create("CanvasGroup", {
        Name = "ExpandClip",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.GlassTint,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        ZIndex = 2,
        Parent = root
    })
    local clipCorner = addCorner(clipHolder, UDim.new(0, TASKBAR_HEIGHT / 2))
    local clipStroke = addStroke(clipHolder, Color3.new(1, 1, 1), 1, 1.6)
    addFresnelGradient(clipStroke, self._showingSettings and 138 or 42, 0.02, 0.56)

    face.AnchorPoint = Vector2.new(0.5, 0.5)
    face.Position = UDim2.fromScale(0.5, 0.5)
    face.Size = startFaceSize
    face.GroupTransparency = 1
    face.Parent = clipHolder
    faceStroke.Transparency = 1

    local topBar = create("Frame", {
        Name = "ExpandTopBar",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.new(1, -18, 0, 10),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 97,
        Parent = root
    })
    addCorner(topBar, UDim.new(1, 0))
    local topBarStroke = addStroke(topBar, Color3.new(1, 1, 1), 1, 1.1)
    local topBarCore = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(0.62, 0, 0, 2),
        BackgroundColor3 = Theme.Accent,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 98,
        Parent = topBar
    })
    addCorner(topBarCore, UDim.new(1, 0))

    local bottomBar = create("Frame", {
        Name = "ExpandBottomBar",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 1, 0),
        Size = UDim2.new(1, -18, 0, 10),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 97,
        Parent = root
    })
    addCorner(bottomBar, UDim.new(1, 0))
    local bottomBarStroke = addStroke(bottomBar, Color3.new(1, 1, 1), 1, 1.1)
    local bottomBarCore = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(0.62, 0, 0, 2),
        BackgroundColor3 = Theme.Accent,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 98,
        Parent = bottomBar
    })
    addCorner(bottomBarCore, UDim.new(1, 0))

    local cleaned = false
    local conn

    local function cleanup()
        if cleaned then
            return
        end
        cleaned = true
        self._collapseCleanup = nil
        if conn then
            conn:Disconnect()
            conn = nil
        end
        if topBar and topBar.Parent then
            topBar:Destroy()
        end
        if bottomBar and bottomBar.Parent then
            bottomBar:Destroy()
        end
        if face and face.Parent == clipHolder then
            face.Parent = root
            face.AnchorPoint = savedFaceAnchor
            face.Position = savedFacePos
            face.Size = savedFaceSize
        end
        if clipHolder and clipHolder.Parent then
            clipHolder:Destroy()
        end
        if face and face.Parent then
            face.GroupTransparency = 0
        end
        if faceStroke and faceStroke.Parent then
            faceStroke.Transparency = 0.06
        end
        if self._grip and self._grip.Parent then
            self._grip.Visible = gripWasVisible
        end
        if root and root.Parent then
            root.Size = savedRootSize
            root.Position = self._basePosition
        end
        if self.Scale and self.Scale.Parent then
            self.Scale.Scale = fitScale
        end
        self:_restoreCorners()
        self._animatingHide = false
    end
    self._collapseCleanup = cleanup

    local startedAt = os.clock()
    conn = RunService.RenderStepped:Connect(function()
        if self._stateGeneration ~= generation or self._destroyed or cleaned then
            cleanup()
            return
        end
        local elapsed = os.clock() - startedAt
        local pOut = easeOutQuad(segT(elapsed, 0, 0.14))
        self._taskbarBar.GroupTransparency = pOut
        self._taskbarStroke.Transparency = lerpNum(0.06, 1, pOut)
        self._taskbarShadow.ImageTransparency = lerpNum(0.72, 1, pOut)

        local pFadeIn = easeOutCubic(segT(elapsed, 0, 0.12))
        clipHolder.GroupTransparency = 1 - pFadeIn
        clipStroke.Transparency = lerpNum(1, 0.06, pFadeIn)

        if elapsed < 0.26 then
            local pMorph = easeInOutQuint(segT(elapsed, 0, 0.26))
            root.Size = UDim2.fromOffset(lerpNum(barW, startW, pMorph), lerpNum(TASKBAR_HEIGHT, 14, pMorph))
            root.Position = UDim2.fromOffset(lerpNum(dockCenter.X, targetCenter.X, pMorph), lerpNum(dockCenter.Y, targetCenter.Y, pMorph))
            self.Scale.Scale = lerpNum(1, fitScale, pMorph)
            clipCorner.CornerRadius = UDim.new(0, lerpNum(TASKBAR_HEIGHT / 2, 7, pMorph))
            face.GroupTransparency = 1
            clipHolder.BackgroundTransparency = 0.12
        else
            local pOpen = easeInOutQuart(segT(elapsed, 0.26, 0.36))
            root.Size = UDim2.fromOffset(startW, lerpNum(14, startH, pOpen))
            root.Position = UDim2.fromOffset(targetCenter.X, targetCenter.Y)
            self.Scale.Scale = fitScale
            clipCorner.CornerRadius = UDim.new(0, lerpNum(7, BODY_RADIUS, pOpen))
            local pFace = easeOutCubic(segT(elapsed, 0.28, 0.28))
            face.GroupTransparency = 1 - pFace
            clipHolder.BackgroundTransparency = lerpNum(0.12, 1, pFace)
        end

        local barAlpha
        if elapsed < 0.44 then
            local pBarIn = easeOutQuad(segT(elapsed, 0.08, 0.16))
            barAlpha = lerpNum(1, 0.04, pBarIn)
        else
            local pBarOut = easeOutCubic(segT(elapsed, 0.44, 0.16))
            barAlpha = lerpNum(0.04, 1, pBarOut)
        end
        topBar.BackgroundTransparency = barAlpha
        topBarStroke.Transparency = lerpNum(0.18, 1, barAlpha)
        topBarCore.BackgroundTransparency = lerpNum(0.28, 1, barAlpha)
        bottomBar.BackgroundTransparency = barAlpha
        bottomBarStroke.Transparency = lerpNum(0.18, 1, barAlpha)
        bottomBarCore.BackgroundTransparency = lerpNum(0.28, 1, barAlpha)

        if elapsed >= 0.64 then
            self.Taskbar.Visible = false
            cleanup()
            if self.Mode3D == "Mouse Tilt (from 3D)" and workspace.CurrentCamera then
                self:_enterLive3D()
            end
            self:_syncShadowVisibility()
            self:_sweepShine()
        end
    end)
end

function Window:_animateWindowIn(fromTaskbar, generation)
    if fromTaskbar then
        self:_playExpandFromTaskbar(generation)
        return
    end
    if self._reopenHolder then
        self:_playMorphFromIcon(generation)
        return
    end
    local wantLive3D = self.Mode3D == "Mouse Tilt (from 3D)" and workspace.CurrentCamera ~= nil
    local face = self:_activeFace()
    local faceStroke = self._showingSettings and self.SettingsStroke or self.BodyStroke
    self:_restoreCorners()
    if wantLive3D then
        face.GroupTransparency = 1
        faceStroke.Transparency = 1
        self:_enterLive3D()
        tween(face, {GroupTransparency = 0}, 0.34, Enum.EasingStyle.Quint)
        tween(faceStroke, {Transparency = 0.06}, 0.32)
        task.delay(0.28, function()
            if not self._destroyed and self.Open then
                self:_sweepShine()
            end
        end)
        return
    end
    local root = self.Root
    local scale = self.Scale
    local fitScale = self._fitScale or 1
    local basePosition = self._basePosition
    if not root.Visible then
        scale.Scale = fitScale * 0.92
        root.Position = basePosition + UDim2.fromOffset(0, 18)
        face.GroupTransparency = 1
        faceStroke.Transparency = 1
        root.Visible = true
    end
    self:_syncShadowVisibility()
    task.delay(0.3, function()
        if not self._destroyed and self.Open then
            self:_sweepShine()
        end
    end)
    tween(scale, {Scale = fitScale}, 0.46, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    tween(root, {Position = basePosition}, 0.46, Enum.EasingStyle.Quint)
    tween(face, {GroupTransparency = 0}, 0.3)
    tween(faceStroke, {Transparency = 0.06}, 0.3)
end

function Window:_animateTaskbarIn(inPlace)
    local taskbar = self.Taskbar
    self._syncTaskbarWidth()
    task.defer(self._syncTaskbarWidth)
    taskbar.Position = self._taskbarBase
    self._taskbarBar.GroupTransparency = 1
    self._taskbarStroke.Transparency = 1
    self._taskbarShadow.ImageTransparency = 1
    taskbar.Visible = true
    local d = inPlace and 0.18 or 0.3
    tween(self._taskbarBar, {GroupTransparency = 0}, d, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
    tween(self._taskbarStroke, {Transparency = 0.06}, d)
    tween(self._taskbarShadow, {ImageTransparency = 0.72}, d + 0.12)
end

function Window:_animateTaskbarOut(inPlace)
    local d = inPlace and 0.18 or 0.24
    if not inPlace then
        tween(self.Taskbar, {Position = UDim2.new(self._taskbarBase.X.Scale, self._taskbarBase.X.Offset, 0, -40)}, d, Enum.EasingStyle.Quint)
    end
    tween(self._taskbarBar, {GroupTransparency = 1}, d)
    tween(self._taskbarStroke, {Transparency = 1}, d * 0.85)
    tween(self._taskbarShadow, {ImageTransparency = 1}, d)
end

function Window:_setState(state)
    if state == self.State or not self._introDone or self._destroyed or self._transitioning or self._animatingHide then
        return
    end
    local previous = self.State
    self.State = state
    self.Open = state == "Open"
    if self.OpenButton then
        self.OpenButton.Visible = state ~= "Taskbar"
    end
    if state ~= "Hidden" then
        self:_updateReopenButton()
    end
    self:_hideTooltip()
    self:_setUnread(0)
    self:_syncLoops()
    self:_updateBackdrop()
    if state == "Taskbar" or previous == "Taskbar" then
        playSound("Whoosh")
    else
        playSound(state == "Open" and "Open" or "Close")
    end
    if previous ~= "Hidden" then
        self._lastVisibleState = previous
    end
    self._stateGeneration += 1
    local gen = self._stateGeneration
    local function still()
        return self._stateGeneration == gen and not self._destroyed
    end
    local cleanupDelay = 0.66
    if state == "Taskbar" and previous == "Open" then
        cleanupDelay = 0.76
    elseif state == "Open" and previous == "Taskbar" then
        cleanupDelay = 0.68
    end
    if state == "Open" then
        if previous == "Taskbar" then
            self:_animateWindowIn(true, gen)
        else
            self:_animateWindowIn(false, gen)
        end
        task.delay(cleanupDelay, function()
            if still() then
                self:_clampToScreen()
            end
        end)
    elseif state == "Taskbar" then
        if previous == "Open" then
            self:_playCollapseToTaskbar(gen)
        else
            self:_updateReopenButton()
            self:_animateTaskbarIn(false)
        end
    else
        if previous == "Open" then
            self:_playMorphToIcon(gen)
        else
            self:_animateTaskbarOut(false)
            self:_updateReopenButton()
        end
    end
    task.delay(cleanupDelay, function()
        if not still() then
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
    self:_setState((value == nil and self.State ~= "Open" or value == true) and "Open" or "Hidden")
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

function Window:SetCollapseEnabled(e)
    e = e ~= false
    if self.CollapseEnabled == e then
        return
    end
    self.CollapseEnabled = e
    if self._collapseUiSet then
        self._collapseUiSet(e)
    end
    if not e and self.State == "Taskbar" then
        self:_setState("Open")
    end
    safeCall(self._onCollapseEnabled, e)
end

function Window:SetCursorEverywhere(e)
    self.CursorEverywhere = e ~= false
end

function Window:_hintReopen()
    if isTouch or self._destroyed then
        return
    end
    local n = os.clock()
    if n - (self._lastReopenHint or -100) < 20 then
        return
    end
    self._lastReopenHint = n
    self:Notify({
        Title = "UI hidden",
        Content = "Press " .. getKeyName(self.Keybind) .. " or click the icon to reopen",
        Type = "Info",
        Duration = 3.2
    })
end

function Window:_toggleVisibility()
    if not self._introDone then
        return
    end
    if self.State == "Hidden" then
        local r = self._lastVisibleState or "Open"
        if r == "Taskbar" and not self.CollapseEnabled then
            r = "Open"
        end
        self:_setState(r)
    elseif self.CollapseEnabled and self.State == "Open" then
        self:_setState("Taskbar")
    else
        self:_setState("Hidden")
    end
end

local function popIn(o, d, f)
    if not o.Visible and not f then
        return
    end
    o.Visible = false
    task.delay(d, function()
        if not o.Parent then
            return
        end
        local ps = create("UIScale", {Scale = 0.94, Parent = o})
        o.Visible = true
        tween(ps, {Scale = 1}, 0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        task.delay(0.44, function()
            ps:Destroy()
        end)
    end)
end

local function popScale(o, d)
    local p = create("UIScale", {Scale = 0.95, Parent = o})
    task.delay(d, function()
        if p.Parent then
            tween(p, {Scale = 1}, 0.4, Enum.EasingStyle.Quint)
            task.delay(0.42, function()
                p:Destroy()
            end)
        end
    end)
end

function Window:_revealCards(tab, delay)
    if not tab then
        return
    end
    local i = 0
    for _, c in ipairs(tab.List:GetChildren()) do
        if c:IsA("GuiObject") and c.Visible then
            popScale(c, (delay or 0) + math.min(i * 0.02, 0.22))
            i += 1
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
    local root = self.Root
    local body = self.Body
    local scale = self.Scale
    local home = UDim2.fromScale(0.5, 0.5)
    if self.CurrentTab then
        self:_revealCards(self.CurrentTab, fromLoader and 0.14 or 0.22)
    end
    root.Visible = true
    if fromLoader then
        scale.Scale = self._fitScale or 1
        root.Position = home
        tween(body, {GroupTransparency = 0}, 0.34, Enum.EasingStyle.Quint)
        tween(self.BodyStroke, {Transparency = 0.06}, 0.32)
    else
        root.Position = home + UDim2.fromOffset(0, 20)
        tween(scale, {Scale = self._fitScale or 1}, 0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        tween(root, {Position = home}, 0.48, Enum.EasingStyle.Quint)
        tween(body, {GroupTransparency = 0}, 0.34)
        tween(self.BodyStroke, {Transparency = 0.06}, 0.34)
    end
    self:_syncShadowVisibility()
    self._basePosition = home
    for i, s in ipairs(self.Sections or {}) do
        popIn(s.Header, 0.06 + i * 0.04, true)
    end
    for i, t in ipairs(self.Tabs) do
        popIn(t._button, 0.08 + i * 0.04, true)
    end
    self.Indicator.Visible = false
    local ci = table.find(self.Tabs, self.CurrentTab) or rawlen(self.Tabs)
    task.delay(0.14 + ci * 0.04, function()
        if self.CurrentTab then
            self:_placeIndicator(self.CurrentTab)
        end
    end)
    task.delay(0.45, function()
        if self._destroyed or not self.Open then
            return
        end
        if self.Mode3D == "Mouse Tilt (from 3D)" and workspace.CurrentCamera then
            self:_enterLive3D()
        end
        self:_sweepShine()
    end)
end

function Window:_showLoader(options)
    local duration = options.LoadingDuration or 1.35
    local loader = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 16),
        Size = UDim2.fromOffset(324, 136),
        BackgroundTransparency = 1,
        ZIndex = 10,
        Parent = self.Gui
    })
    local loaderScale = create("UIScale", {Scale = 0.92, Parent = loader})
    local card = create("CanvasGroup", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.GlassTint,
        BackgroundTransparency = 0.32,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        Parent = loader
    })
    local cardCorner = addCorner(card, UDim.new(0, 22))
    local cardStroke = addStroke(card, Color3.new(1, 1, 1), 1, 1.5)
    addFresnelGradient(cardStroke, 42, 0.04, 0.56)
    createGlassBackdropBase(card, -1, 1)
    createGlassSheenBand(card, 0)
    createGlassGrain(card, 0.94, 0)
    createGlassTopEdge(card, 2, 0.08)
    createGlassBottomEdge(card, 2, 0.42)
    local oh = create("Frame", {Position = UDim2.fromOffset(18, 19), Size = UDim2.fromOffset(56, 56), BackgroundTransparency = 1, Parent = card})
    local oring = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Parent = oh
    })
    addCorner(oring, UDim.new(1, 0))
    local os_ = addStroke(oring, Color3.new(1, 1, 1), 0.25, 1.5)
    create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.Accent),
            ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(1, Theme.Accent)
        }),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.5, 0.88),
            NumberSequenceKeypoint.new(1, 0)
        }),
        Rotation = 0,
        Parent = os_
    })
    local spinT = TweenService:Create(oring, TweenInfo.new(1.4, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), {Rotation = 360})
    spinT:Play()
    local ih = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(42, 42),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Parent = oh
    })
    addCorner(ih, UDim.new(0, 13))
    local ii = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(22, 20),
        Rotation = -12,
        BackgroundTransparency = 1,
        ImageColor3 = Theme.OnAccent,
        ImageTransparency = 1,
        ScaleType = Enum.ScaleType.Fit,
        Parent = ih
    })
    applyIcon(ii, options.Icon or Assets.Logo)
    task.delay(0.14, function()
        tween(ii, {Rotation = 0}, 0.55, Enum.EasingStyle.Quint)
        tween(ii, {ImageTransparency = 0}, 0.36)
    end)
    createLabel({Position = UDim2.fromOffset(86, 28), Size = UDim2.new(1, -108, 0, 22), Text = options.LoadingTitle or options.Title or "Frost Glass", TextSize = 19, FontFace = Fonts.Bold, Parent = card})
    local sl = createLabel({Position = UDim2.fromOffset(86, 51), Size = UDim2.new(1, -108, 0, 16), Text = options.LoadingText or options.Subtitle or "Initializing", TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = card})
    local pt = create("Frame", {
        Position = UDim2.new(0, 24, 1, -28),
        Size = UDim2.new(1, -48, 0, 4),
        BackgroundColor3 = Theme.Track,
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = card
    })
    addCorner(pt, UDim.new(1, 0))
    local pf = create("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = pt})
    addCorner(pf, UDim.new(1, 0))
    local sh = create("Frame", {
        Position = UDim2.fromScale(-0.4, 0),
        Size = UDim2.fromScale(0.4, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.4,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = pt
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = sh
    })
    tween(card, {GroupTransparency = 0}, 0.42, Enum.EasingStyle.Quint)
    tween(loader, {Position = UDim2.fromScale(0.5, 0.5)}, 0.42, Enum.EasingStyle.Quint)
    tween(loaderScale, {Scale = 1}, 0.48, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    local shineT = TweenService:Create(sh, TweenInfo.new(1.05, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1), {Position = UDim2.fromScale(1, 0)})
    shineT:Play()
    tween(pf, {Size = UDim2.fromScale(0.86, 1)}, duration * 0.8, Enum.EasingStyle.Quart)
    task.spawn(getIconLibrary)
    local steps = options.LoadingSteps or {"Calibrating liquid glass", "Loading monochrome icons", "Preparing studio haptics"}
    for i, st in ipairs(steps) do
        task.delay(duration * (i - 1) / rawlen(steps), function()
            if card.Parent then
                sl.Text = st
            end
        end)
    end
    task.delay(duration, function()
        tween(pf, {Size = UDim2.fromScale(1, 1)}, 0.24, Enum.EasingStyle.Quint)
        task.delay(0.24, function()
            spinT:Cancel()
            shineT:Cancel()
            for _, c in ipairs(card:GetChildren()) do
                if c:IsA("TextLabel") then
                    tween(c, {TextTransparency = 1}, 0.14)
                end
            end
            tween(ih, {BackgroundTransparency = 1}, 0.14)
            tween(ii, {ImageTransparency = 1}, 0.14)
            tween(os_, {Transparency = 1}, 0.14)
            tween(pt, {BackgroundTransparency = 1}, 0.14)
            tween(pf, {BackgroundTransparency = 1}, 0.14)
            tween(sh, {BackgroundTransparency = 1}, 0.1)
            local fs = self._fitScale or 1
            local ws = self.Root.Size
            tween(loader, {Size = UDim2.fromOffset(ws.X.Offset * fs, ws.Y.Offset * fs), Position = UDim2.fromScale(0.5, 0.5)}, 0.48, Enum.EasingStyle.Quint)
            tween(cardCorner, {CornerRadius = UDim.new(0, BODY_RADIUS)}, 0.48, Enum.EasingStyle.Quint)
            tween(loaderScale, {Scale = 1}, 0.48, Enum.EasingStyle.Quint)
            task.delay(0.24, function()
                self:_playIntro(true)
                tween(card, {GroupTransparency = 1}, 0.26)
                tween(cardStroke, {Transparency = 1}, 0.2)
            end)
            task.delay(0.56, function()
                loader:Destroy()
            end)
        end)
    end)
end

function Window:_fitToScreen(instant)
    local gs = self.Gui.AbsoluteSize
    if gs.X == 0 or gs.Y == 0 then
        return
    end
    local rs = self.Root.Size
    self._fitScale = math.clamp(math.min(1, (gs.X - 24) / math.max(rs.X.Offset, 1), (gs.Y - 24) / math.max(rs.Y.Offset, 1)) * (self.UserScale or 1), 0.45, 1.35)
    if self._introDone and self.Open and not self._transitioning and not self._animatingHide then
        if instant then
            self.Scale.Scale = self._fitScale
        else
            tween(self.Scale, {Scale = self._fitScale}, 0.22)
        end
    end
end

function Window:_clampToScreen()
    if not self.KeepOnScreen or not self.Open then
        return
    end
    local gs = self.Gui.AbsoluteSize
    local hw = self.Root.Size.X.Offset * (self._fitScale or 1) * 0.5
    local hh = self.Root.Size.Y.Offset * (self._fitScale or 1) * 0.5
    local c = self._centerPx or (self.Root.AbsolutePosition + self.Root.AbsoluteSize * 0.5 - self.Gui.AbsolutePosition)
    local cl = Vector2.new(
        math.clamp(c.X, math.min(hw, gs.X / 2), math.max(gs.X - hw, gs.X / 2)),
        math.clamp(c.Y, math.min(hh, gs.Y / 2), math.max(gs.Y - hh, gs.Y / 2))
    )
    self._centerPx = cl
    if (cl - c).Magnitude > 0.5 then
        self._basePosition = UDim2.fromOffset(cl.X, cl.Y)
        tween(self.Root, {Position = self._basePosition}, 0.3, Enum.EasingStyle.Quint)
    end
end

function Window:_createReopenButton(options)
    local shape = options.ReopenButton
    if shape == false then
        return
    end
    if shape == nil or shape == true then
        shape = "Circle"
    end
    local gui = self.Gui
    local function computeSize()
        local vp = gui.AbsoluteSize
        local minDim = math.min(vp.X > 0 and vp.X or 1280, vp.Y > 0 and vp.Y or 720)
        return math.clamp(math.floor(minDim * 0.056), isTouch and 46 or 42, isTouch and 56 or 52)
    end
    local sz = computeSize()
    local edgeMargin = isTouch and 14 or 18
    local radius = shape == "Square" and UDim.new(0, math.floor(sz * 0.32)) or UDim.new(1, 0)

    local holder = create("Frame", {
        Name = "ReopenButton",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, edgeMargin + sz * 0.5, 0.5, 0),
        Size = UDim2.fromOffset(sz, sz),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 42,
        Parent = gui
    })
    local holderScale = create("UIScale", {Scale = 0.01, Parent = holder})

    local ring = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ZIndex = 42,
        Parent = holder
    })
    local ringCorner = addCorner(ring, radius)
    loopTween(create("UIScale", {Parent = ring}), {Scale = 1.24}, 1.45)
    loopTween(addStroke(ring, Theme.Accent, 0.52, 1.4), {Transparency = 1}, 1.45)

    local glassCircle = create("CanvasGroup", {
        Name = "GlassOrb",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.GlassTint,
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        ZIndex = 43,
        Parent = holder
    })
    local orbCorner = addCorner(glassCircle, radius)
    local orbStroke = addStroke(glassCircle, Color3.new(1, 1, 1), 0.08, 1.5)
    addFresnelGradient(orbStroke, 42, 0.04, 0.54)

    local baseLayer = createGlassBackdropBase(glassCircle, 42, 1)
    local baseCorner = addCorner(baseLayer, radius)
    local grainLayer = createGlassGrain(glassCircle, 0.94, 43)
    local grainCorner = grainLayer and addCorner(grainLayer, radius) or nil
    local sheenLayer = createGlassSheenBand(glassCircle, 43)
    local sheenCorner = addCorner(sheenLayer, radius)

    local logo = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(0.52, 0.52),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Accent,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 45,
        Parent = glassCircle
    })
    applyIcon(logo, options.Icon or Assets.Logo)

    local activeDot = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.84, 0.16),
        Size = UDim2.fromOffset(9, 9),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 46,
        Parent = holder
    })
    addCorner(activeDot, UDim.new(1, 0))
    addStroke(activeDot, Color3.new(1, 1, 1), 0, 1.6)

    local button = create("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 47,
        Parent = glassCircle
    })

    self._reopenSize = sz
    self._reopenHolder = holder
    self._reopenScale = holderScale
    self._reopenOrb = glassCircle
    self._reopenShape = shape
    self._reopenLogo = logo
    self._reopenStatusDot = activeDot

    local function updateSize()
        local ns = computeSize()
        self._reopenSize = ns
        holder.Size = UDim2.fromOffset(ns, ns)
        if shape == "Square" then
            local r = UDim.new(0, math.floor(ns * 0.32))
            ringCorner.CornerRadius = r
            orbCorner.CornerRadius = r
            baseCorner.CornerRadius = r
            sheenCorner.CornerRadius = r
            if grainCorner then
                grainCorner.CornerRadius = r
            end
        end
    end
    table.insert(self._connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateSize))

    bindHover(button, function()
        tween(holderScale, {Scale = 1.08}, 0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        tween(orbStroke, {Color = Color3.new(1, 1, 1), Transparency = 0}, 0.16)
    end, function()
        tween(holderScale, {Scale = 1}, 0.24, Enum.EasingStyle.Quint)
        tween(orbStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.08}, 0.24)
    end)
    self:_bindTooltip(button, "Open UI  -  drag to move")

    local pressing = false
    local moved = false
    local grabOffset = Vector2.zero
    local pressOrigin = Vector2.zero
    button.InputBegan:Connect(function(input)
        if isPointerPress(input) then
            pressing = true
            moved = false
            pressOrigin = getPointerPosition()
            local curCenter = holder.AbsolutePosition + holder.AbsoluteSize * 0.5 - gui.AbsolutePosition
            grabOffset = pressOrigin - curCenter
            tween(holderScale, {Scale = 0.9}, 0.08)
        end
    end)
    table.insert(self._connections, UserInputService.InputChanged:Connect(function(input)
        if not pressing or not isPointerMove(input) then
            return
        end
        local ptr = getPointerPosition()
        if (ptr - pressOrigin).Magnitude > 6 then
            moved = true
        end
        if not moved then
            return
        end
        local half = self._reopenSize * 0.5
        local target = ptr - grabOffset
        holder.Position = UDim2.fromOffset(
            math.clamp(target.X, half + 4, math.max(gui.AbsoluteSize.X - half - 4, half + 4)),
            math.clamp(target.Y, half + 4, math.max(gui.AbsoluteSize.Y - half - 4, half + 4))
        )
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if pressing and isPointerPress(input) then
            pressing = false
            tween(holderScale, {Scale = 1}, 0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
            if not moved then
                playSound("Open")
                self:Toggle(true)
            else
                local half = self._reopenSize * 0.5
                local c = holder.AbsolutePosition + holder.AbsoluteSize * 0.5 - gui.AbsolutePosition
                if c.X < gui.AbsoluteSize.X * 0.22 then
                    tween(holder, {Position = UDim2.fromOffset(edgeMargin + half, c.Y)}, 0.34, Enum.EasingStyle.Quint)
                elseif c.X > gui.AbsoluteSize.X * 0.78 then
                    tween(holder, {Position = UDim2.fromOffset(gui.AbsoluteSize.X - edgeMargin - half, c.Y)}, 0.34, Enum.EasingStyle.Quint)
                end
            end
        end
    end))
end

function Window:_updateReopenButton()
    local holder = self._reopenHolder
    if not holder then
        return
    end
    self._reopenToken = (self._reopenToken or 0) + 1
    local token = self._reopenToken
    if self.State == "Hidden" and not self._destroyed then
        holder.Visible = true
        self._reopenScale.Scale = 0.25
        if self._reopenOrb then
            self._reopenOrb.GroupTransparency = 1
            tween(self._reopenOrb, {GroupTransparency = 0}, 0.24)
        end
        tween(self._reopenScale, {Scale = 1}, 0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    else
        if self._reopenOrb then
            tween(self._reopenOrb, {GroupTransparency = 1}, 0.18)
        end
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
    local btn = create("TextButton", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 14),
        Size = UDim2.fromOffset(0, 40),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.24,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 30,
        Parent = gui
    })
    addCorner(btn, UDim.new(1, 0))
    addStroke(btn, Color3.new(1, 1, 1), 0.22, 1.3)
    addGradient(btn, Theme.SkyMiddle, Theme.Card, 90)
    addPadding(btn, 12, 16)
    local bi = create("ImageLabel", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(20, 18),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Accent,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 31,
        Parent = btn
    })
    applyIcon(bi, options.Icon or Assets.Logo)
    createLabel({
        Position = UDim2.fromOffset(28, 0),
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = options.Title or "Frost Glass",
        TextSize = 13,
        FontFace = Fonts.Bold,
        TextTruncate = Enum.TextTruncate.None,
        ZIndex = 31,
        Parent = btn
    })
    self.OpenButton = btn
    local pressing = false
    local moved = false
    local grabOffset = Vector2.zero
    local pressOrigin = Vector2.zero
    btn.InputBegan:Connect(function(i)
        if isPointerPress(i) then
            pressing = true
            moved = false
            pressOrigin = getPointerPosition()
            grabOffset = pressOrigin - btn.AbsolutePosition
        end
    end)
    table.insert(self._connections, UserInputService.InputChanged:Connect(function(i)
        if not pressing or not isPointerMove(i) then
            return
        end
        local p = getPointerPosition()
        if (p - pressOrigin).Magnitude > 4 then
            moved = true
        end
        if not moved then
            return
        end
        local t = p - grabOffset - gui.AbsolutePosition
        btn.AnchorPoint = Vector2.new(0, 0)
        btn.Position = UDim2.fromOffset(
            math.clamp(t.X, 0, math.max(gui.AbsoluteSize.X - btn.AbsoluteSize.X, 0)),
            math.clamp(t.Y, 0, math.max(gui.AbsoluteSize.Y - btn.AbsoluteSize.Y, 0))
        )
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(i)
        if pressing and isPointerPress(i) then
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
    local gi = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, -16, 0.5, -16),
        Size = UDim2.fromOffset(96, 96),
        BackgroundTransparency = 1,
        Image = Assets.Grip,
        ImageColor3 = Theme.Accent,
        ImageTransparency = 0.82,
        ZIndex = 20,
        Parent = grip
    })
    local resizing = false
    local startSize = self.Root.Size
    local startPointer = Vector2.zero
    local targetSize = nil
    grip.InputBegan:Connect(function(i)
        if isPointerPress(i) and not self._transitioning and not self._animatingHide then
            resizing = true
            startSize = self.Root.Size
            startPointer = getPointerPosition()
            tween(gi, {ImageTransparency = 0.35}, 0.1)
        end
    end)
    grip.MouseEnter:Connect(function()
        if not resizing then
            tween(gi, {ImageTransparency = 0.35}, 0.1)
        end
    end)
    grip.MouseLeave:Connect(function()
        if not resizing then
            tween(gi, {ImageTransparency = 0.82}, 0.17)
        end
    end)
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(i)
        if resizing and isPointerPress(i) then
            resizing = false
            tween(gi, {ImageTransparency = 0.82}, 0.17)
            if targetSize then
                self.Root.Size = UDim2.fromOffset(targetSize.X, targetSize.Y)
                self._defaultSize = UDim2.fromOffset(targetSize.X, targetSize.Y)
                targetSize = nil
            end
            self:_fitToScreen()
            self:_clampToScreen()
        end
    end))
    table.insert(self._frameSteps, function(dt)
        if not resizing then
            return
        end
        local d = (getPointerPosition() - startPointer) / math.max(self.Scale.Scale, 0.01)
        targetSize = Vector2.new(
            math.clamp(startSize.X.Offset + d.X * 2, minimumSize.X, maximumSize.X),
            math.clamp(startSize.Y.Offset + d.Y * 2, minimumSize.Y, maximumSize.Y)
        )
        local cur = Vector2.new(self.Root.Size.X.Offset, self.Root.Size.Y.Offset)
        local bl = cur:Lerp(targetSize, 1 - math.exp(-dt * 35))
        bl = Vector2.new(math.floor(bl.X + 0.5), math.floor(bl.Y + 0.5))
        if bl ~= cur then
            self.Root.Size = UDim2.fromOffset(bl.X, bl.Y)
            self._defaultSize = UDim2.fromOffset(bl.X, bl.Y)
        end
    end)
end

local function sanitizeConfigName(name)
    name = tostring(name or ""):gsub("[%c/\\:%*%?\"<>|]", ""):gsub("%.%.+", "."):gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "")
    return name ~= "" and name or nil
end

local function getConfigPath(w, n)
    local cn = sanitizeConfigName(n)
    if not cn then
        return nil, "invalid config name"
    end
    return w.ConfigFolder .. "/" .. cn .. ".json", cn
end

local function fileApiAvailable()
    return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
end

local function ensureFolder(f)
    if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(f) then
        makefolder(f)
    end
end

local function serializeFlag(flag)
    local ft = flag._type
    local v = flag:Get()
    if ft == "Keybind" then
        return {Type = ft, Value = v and v.Name or nil}
    elseif ft == "ColorPicker" then
        return {Type = ft, Value = {v.R, v.G, v.B}}
    elseif ft == "RangeSlider" then
        return {Type = ft, Value = {v[1], v[2]}}
    end
    return {Type = ft, Value = v}
end

local function applyFlag(flag, saved, silent)
    local ft = flag._type
    local v = saved.Value
    if ft == "Keybind" then
        flag:Set(parseKeyCode(v), silent)
    elseif ft == "ColorPicker" then
        if type(v) == "table" then
            flag:Set(Color3.new(v[1], v[2], v[3]), silent)
        end
    elseif ft == "RangeSlider" then
        if type(v) == "table" then
            flag:Set(v, silent)
        end
    elseif v ~= nil then
        flag:Set(v, silent)
    end
end

function Window:SaveConfig(cn)
    if not fileApiAvailable() then
        return false, "file API unavailable"
    end
    local path, clean = getConfigPath(self, cn or self.ConfigName)
    if not path then
        return false, clean
    end
    local data = {}
    for fn, fl in pairs(self.Flags) do
        if fl._type and type(fl.Get) == "function" then
            data[fn] = serializeFlag(fl)
        end
    end
    local ok, err = pcall(function()
        ensureFolder(self.ConfigFolder)
        writefile(path, HttpService:JSONEncode(data))
    end)
    if ok then
        self.ConfigName = clean
    end
    return ok, err
end

function Window:LoadConfig(cn, silent)
    if not fileApiAvailable() then
        return false, "file API unavailable"
    end
    local path, clean = getConfigPath(self, cn or self.ConfigName)
    if not path then
        return false, clean
    end
    if not isfile(path) then
        return false, "no config named " .. clean
    end
    local ok, data = pcall(function()
        return HttpService:JSONDecode(readfile(path))
    end)
    if not ok or type(data) ~= "table" then
        return false, "config is not valid JSON"
    end
    local prev = self._autoSaveEnabled
    self._autoSaveEnabled = false
    for fn, saved in pairs(data) do
        local fl = self.Flags[fn]
        if fl and type(fl.Set) == "function" and type(saved) == "table" and saved.Type == fl._type then
            pcall(applyFlag, fl, saved, silent == true)
        end
    end
    self._autoSaveEnabled = prev
    self._autoSaveReady = true
    self.ConfigName = clean
    return true
end

function Window:DeleteConfig(cn)
    if not fileApiAvailable() or type(delfile) ~= "function" then
        return false, "file API unavailable"
    end
    local p, c = getConfigPath(self, cn)
    if not p then
        return false, c
    end
    if not isfile(p) then
        return false, "no config named " .. c
    end
    return pcall(delfile, p)
end

function Window:ListConfigs()
    local names = {}
    if type(listfiles) ~= "function" or type(isfolder) ~= "function" or not isfolder(self.ConfigFolder) then
        return names
    end
    for _, p in ipairs(listfiles(self.ConfigFolder)) do
        local n = p:match("([^/\\]+)%.json$")
        if n then
            table.insert(names, n)
        end
    end
    table.sort(names)
    return names
end

function Window:SetAutoSave(e)
    self._autoSaveEnabled = e == true
end

function Window:_autoSave()
    if not self._autoSaveEnabled or self._destroyed or not self._autoSaveReady or self._autoSavePending then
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
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        Visible = false,
        ZIndex = 60,
        Parent = self.Gui
    })
    addCorner(tip, UDim.new(0, 9))
    addStroke(tip, Color3.new(1, 1, 1), 0.72)
    addPadding(tip, 10, 10)
    self._tooltipLabel = createLabel({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        TextSize = 12,
        TextColor3 = Color3.new(1, 1, 1),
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
    local cx
    local bY
    local tY
    if self._in3D and self._rig3D and self._rig3D.Part.Parent and object:IsDescendantOf(self:_activeFace()) then
        local cam = workspace.CurrentCamera
        local part = self._rig3D.Part
        local cv = self._rig3D.FrontGui.CanvasSize
        local function ts(px, py)
            local localPt = Vector3.new((px / math.max(cv.X, 1) - 0.5) * part.Size.X, (0.5 - py / math.max(cv.Y, 1)) * part.Size.Y, part.Size.Z * 0.5)
            local sp = cam:WorldToViewportPoint(part.CFrame:PointToWorldSpace(localPt))
            return sp.X, sp.Y
        end
        local ox = object.AbsolutePosition.X + object.AbsoluteSize.X * 0.5
        cx, bY = ts(ox, object.AbsolutePosition.Y + object.AbsoluteSize.Y)
        _, tY = ts(ox, object.AbsolutePosition.Y)
        bY += 8
        tY -= 34
    else
        local op = object.AbsolutePosition - gui.AbsolutePosition
        cx = op.X + object.AbsoluteSize.X / 2
        bY = op.Y + object.AbsoluteSize.Y + 8
        tY = op.Y - 34
    end
    local y = bY + 26 > gui.AbsoluteSize.Y - 6 and tY or bY
    tip.Position = UDim2.fromOffset(cx, y)
    tip.Visible = true
    tween(tip, {GroupTransparency = 0}, 0.16)
    task.defer(function()
        local hw = tip.AbsoluteSize.X / 2
        tip.Position = UDim2.fromOffset(math.clamp(cx, hw + 6, math.max(gui.AbsoluteSize.X - hw - 6, hw + 6)), y)
    end)
end

function Window:_hideTooltip()
    self._tooltipToken += 1
    local tk = self._tooltipToken
    tween(self._tooltip, {GroupTransparency = 1}, 0.12)
    task.delay(0.14, function()
        if tk == self._tooltipToken then
            self._tooltip.Visible = false
        end
    end)
end

function Window:_bindTooltip(object, text)
    if isTouch then
        return
    end
    local prev = buttonHovers[object]
    bindHover(object, function()
        if prev and prev.Enter then
            prev.Enter()
        end
        self._tooltipToken += 1
        local tk = self._tooltipToken
        task.delay(0.45, function()
            if tk ~= self._tooltipToken or self._destroyed then
                return
            end
            self:_showTooltip(object, tostring(type(text) == "function" and text() or text))
        end)
    end, function()
        if prev and prev.Leave then
            prev.Leave()
        end
        self:_hideTooltip()
    end)
end

function Window:_setUnread(count)
    self._unread = count
    if self._badge and self._badge.Parent then
        if count <= 0 then
            self._badge.Visible = false
        else
            self._badge.Visible = true
            self._badgeLabel.Text = count > 9 and "9+" or tostring(count)
        end
    end
    if self._reopenStatusDot and self._reopenStatusDot.Parent then
        local hudCount = self._hudCount and tonumber(self._hudCount.Text) or 0
        self._reopenStatusDot.Visible = count > 0 or hudCount > 0
    end
end

function Window:_wiggleLogo()
    if not effectsEnabled then
        return
    end
    local l = self._taskbarLogo
    for i, a in ipairs({12, -8, 5, -2, 0}) do
        task.delay((i - 1) * 0.08, function()
            if l.Parent then
                tween(l, {Rotation = a}, 0.08, Enum.EasingStyle.Sine)
            end
        end)
    end
end

function Window:_onNotify(nt)
    if nt == "Success" then
        playSound("Success")
    elseif nt == "Error" or nt == "Warning" then
        playSound("Error")
    else
        playSound("Notify")
    end
    if self.State == "Taskbar" then
        self:_setUnread(self._unread + 1)
        self:_wiggleLogo()
    elseif self.State == "Hidden" then
        self:_setUnread(self._unread + 1)
    end
end

function Window:_poof(pos)
    if not effectsEnabled then
        return
    end
    playSound("Poof")
    for i = 1, 2 do
        local r = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = pos,
            Size = UDim2.fromOffset(18, 18),
            BackgroundTransparency = 1,
            ZIndex = 45,
            Parent = self.Gui
        })
        addCorner(r, UDim.new(1, 0))
        local st = addStroke(r, Color3.new(1, 1, 1), 0.25, 2)
        task.delay((i - 1) * 0.08, function()
            tween(r, {Size = UDim2.fromOffset(96 + i * 32, 96 + i * 32)}, 0.54, Enum.EasingStyle.Exponential)
            tween(st, {Transparency = 1}, 0.54, Enum.EasingStyle.Exponential)
            task.delay(0.58, function()
                r:Destroy()
            end)
        end)
    end
end

function Window:_sweepShine()
    local layer = self._showingSettings and self._settingsEffectLayer or self._effectLayer
    if not effectsEnabled or not layer or not layer.Parent then
        return
    end
    local band = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(-0.22, 0, 0.5, 0),
        Size = UDim2.new(0, 168, 1.9, 0),
        Rotation = 16,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 50,
        Parent = layer
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0.68),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = band
    })
    tween(band, {Position = UDim2.new(1.22, 0, 0.5, 0)}, 0.9, Enum.EasingStyle.Quint)
    task.delay(0.94, function()
        band:Destroy()
    end)
end

function Window:Pulse()
    if not self._introDone or not self.Open then
        return
    end
    if not self._in3D then
        local fs = self._fitScale or 1
        tween(self.Scale, {Scale = fs * 1.035}, 0.14, Enum.EasingStyle.Quad)
        task.delay(0.14, function()
            if not self._destroyed and self.Open then
                tween(self.Scale, {Scale = fs}, 0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
            end
        end)
    end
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
    local frontA = self.Open and not self._showingSettings and effectsEnabled
    local backA = self.Open and self._showingSettings and effectsEnabled
    local taskA = self.State == "Taskbar" and effectsEnabled
    for _, e in ipairs(loopEntries) do
        local inst = e.Instance
        local a = nil
        if self.Body and inst:IsDescendantOf(self.Body) then
            a = frontA or self._transitioning
        elseif self.SettingsBody and inst:IsDescendantOf(self.SettingsBody) then
            a = backA or self._transitioning
        elseif self.Taskbar and inst:IsDescendantOf(self.Taskbar) then
            a = taskA
        elseif self._backdrop and inst:IsDescendantOf(self._backdrop) then
            a = self.Open and effectsEnabled and self.ScreenEffects and screenEffectsEnabled
        elseif self._reopenHolder and inst:IsDescendantOf(self._reopenHolder) then
            a = self.State == "Hidden" and effectsEnabled
        elseif self._hud and inst:IsDescendantOf(self._hud) then
            a = self.FeatureHUDEnabled and effectsEnabled
        elseif inst:IsDescendantOf(self.Gui) then
            a = effectsEnabled
        end
        if a ~= nil and e.Active ~= a then
            e.Active = a
            pcall(function()
                if a then
                    e.Tween:Play()
                else
                    e.Tween:Pause()
                end
            end)
        end
    end
end

function Window:_pruneLoops()
    for i = rawlen(loopEntries), 1, -1 do
        local inst = loopEntries[i].Instance
        if inst:IsDescendantOf(self.Gui) or (self._rig3D and self._rig3D.Folder and inst:IsDescendantOf(self._rig3D.Folder)) then
            pcall(function()
                loopEntries[i].Tween:Cancel()
            end)
            table.remove(loopEntries, i)
        end
    end
    for i = rawlen(sparkleHolders), 1, -1 do
        local sp = sparkleHolders[i]
        if sp:IsDescendantOf(self.Gui) or (self._rig3D and self._rig3D.Folder and sp:IsDescendantOf(self._rig3D.Folder)) then
            table.remove(sparkleHolders, i)
        end
    end
end

function Window:_acquireRing()
    for _, r in ipairs(self._ringPool) do
        if not r.Busy then
            return r
        end
    end
    if rawlen(self._ringPool) >= 5 then
        return nil
    end
    local f = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(10, 10),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 2,
        Parent = self._effectLayer
    })
    addCorner(f, UDim.new(1, 0))
    local r = {Frame = f, Stroke = addStroke(f, Color3.new(1, 1, 1), 1, 1.8), Busy = false}
    table.insert(self._ringPool, r)
    return r
end

function Window:_clickBurst(pos, layer)
    local now = os.clock()
    if now - (self._lastBurst or 0) < 0.05 then
        return false
    end
    self._lastBurst = now
    local ring = self:_acquireRing()
    if ring then
        ring.Busy = true
        local f = ring.Frame
        local s = ring.Stroke
        f.Parent = layer or self._effectLayer
        f.Position = UDim2.fromOffset(pos.X, pos.Y)
        f.Size = UDim2.fromOffset(8, 8)
        s.Color = Color3.new(1, 1, 1)
        s.Thickness = 1.8
        s.Transparency = 0.2
        f.Visible = true
        tween(f, {Size = UDim2.fromOffset(84, 84)}, 0.52, Enum.EasingStyle.Exponential)
        tween(s, {Transparency = 1, Color = Theme.AccentSoft}, 0.52, Enum.EasingStyle.Exponential)
        task.delay(0.56, function()
            ring.Busy = false
            f.Visible = false
        end)
    end
    return true
end

function Window:_enableClickEffects()
    self._ringPool = {}
    self:_listen("Began", function(input)
        if not self.ClickEffect or not effectsEnabled or not self.Open or not self._introDone or self._transitioning or self._animatingHide or not isPointerPress(input) then
            return
        end
        local fp = self:GetFacePointer()
        if not isPointInside(fp, self:_activeFace()) then
            return
        end
        local layer = self._showingSettings and self._settingsEffectLayer or self._effectLayer
        local sc = self._in3D and 1 or math.max(self.Scale.Scale, 0.01)
        local pa = os.clock()
        if self:_clickBurst((fp - layer.AbsolutePosition) / sc, layer) then
            task.defer(function()
                if lastControlPress < pa - 0.002 then
                    playSound("Pop")
                end
            end)
        end
    end)
end

function Window:_createBackdrop(options)
    self.ScreenEffects = options.ScreenEffects ~= false
    self.BlurSize = options.BlurSize or 22
    local wash = create("Frame", {
        Name = "Backdrop",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = rgb(242, 244, 248),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 0,
        Parent = self.Gui
    })
    create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, rgb(252, 253, 255)),
            ColorSequenceKeypoint.new(0.5, rgb(236, 239, 245)),
            ColorSequenceKeypoint.new(1, rgb(244, 246, 250))
        }),
        Rotation = 45,
        Parent = wash
    })
    local blur
    pcall(function()
        blur = Instance.new("BlurEffect")
        blur.Name = "FrostGlassBlur"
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
    local gen = self._backdropGeneration
    if on then
        if self._blur then
            self._blur.Enabled = true
            tween(self._blur, {Size = self.BlurSize}, 0.55, Enum.EasingStyle.Quint)
        end
        if self._in3D then
            tween(backdrop, {BackgroundTransparency = 1}, 0.2)
            task.delay(0.24, function()
                if self._backdropGeneration == gen and self._in3D then
                    backdrop.Visible = false
                end
            end)
        else
            backdrop.Visible = true
            tween(backdrop, {BackgroundTransparency = 0.94}, 0.5)
        end
    else
        if self._blur then
            tween(self._blur, {Size = 0}, 0.3)
        end
        tween(backdrop, {BackgroundTransparency = 1}, 0.3)
        task.delay(0.34, function()
            if self._backdropGeneration == gen then
                backdrop.Visible = false
                if self._blur then
                    self._blur.Enabled = false
                end
            end
        end)
    end
    self:_syncLoops()
end

function Window:SetScreenEffects(e)
    self.ScreenEffects = e ~= false
    self:_updateBackdrop()
end

local CURSOR_STYLES = {"Frost", "Obsidian", "Chrome", "Ivory", "Crimson"}
local CURSOR_ALIASES = {
    Puff = "Frost",
    Dream = "Chrome",
    Rain = "Obsidian",
    Sunny = "Ivory",
    Rainbow = "Chrome",
    Crystal = "Chrome",
    Prism = "Chrome",
    Pearl = "Ivory",
    Slate = "Obsidian"
}
local ARROW_POINTS = {{0, 0}, {0, 17}, {4, 13}, {7, 20}, {10, 19}, {7, 12}, {12, 12}}
local ARROW_HEIGHT = 21

local function polygonSpans(pts, h)
    local rows = {}
    local n = rawlen(pts)
    for y = 0, h - 1 do
        local sy = y + 0.5
        local cr = {}
        for i = 1, n do
            local a = pts[i]
            local b = pts[i % n + 1]
            if (a[2] <= sy and b[2] > sy) or (b[2] <= sy and a[2] > sy) then
                table.insert(cr, a[1] + (sy - a[2]) * (b[1] - a[1]) / (b[2] - a[2]))
            end
        end
        table.sort(cr)
        local sp = {}
        for i = 1, rawlen(cr) - 1, 2 do
            table.insert(sp, {cr[i], cr[i + 1]})
        end
        rows[y] = sp
    end
    return rows
end

local function dilateSpans(rows, h)
    local out = {}
    for y = -1, h do
        local l = {}
        for nb = y - 1, y + 1 do
            for _, s in ipairs(rows[nb] or {}) do
                table.insert(l, {s[1] - 1, s[2] + 1})
            end
        end
        table.sort(l, function(a, b)
            return a[1] < b[1]
        end)
        local m = {}
        for _, s in ipairs(l) do
            local last = m[rawlen(m)]
            if last and s[1] <= last[2] then
                last[2] = math.max(last[2], s[2])
            else
                table.insert(m, {s[1], s[2]})
            end
        end
        out[y] = m
    end
    return out
end

local function buildArrow(root, tc, bc)
    local rows = polygonSpans(ARROW_POINTS, ARROW_HEIGHT)
    local out = dilateSpans(rows, ARROW_HEIGHT)
    local function paint(sr, r0, r1, cf, z, ox, oy, tr, rh)
        for y = r0, r1 do
            for _, s in ipairs(sr[y] or {}) do
                create("Frame", {
                    Position = UDim2.fromOffset(ox + s[1], oy + y),
                    Size = UDim2.fromOffset(s[2] - s[1], rh),
                    BackgroundColor3 = cf(y),
                    BackgroundTransparency = tr,
                    BorderSizePixel = 0,
                    ZIndex = z,
                    Parent = root
                })
            end
        end
    end
    paint(out, -1, ARROW_HEIGHT, function()
        return Theme.Shadow
    end, 103, 1.5, 2, 0.78, 1)
    paint(out, -1, ARROW_HEIGHT, function()
        return Color3.new(1, 1, 1)
    end, 105, 0, 0, 0, 1.4)
    paint(rows, 0, ARROW_HEIGHT - 1, function(y)
        return tc:Lerp(bc, y / (ARROW_HEIGHT - 1))
    end, 106, 0, 0, 0, 1.4)
end

local CURSOR_PALETTES = {
    Frost = {rgb(248, 248, 250), rgb(162, 162, 170), {Color3.new(1, 1, 1), rgb(212, 212, 218)}},
    Obsidian = {rgb(76, 76, 84), rgb(18, 18, 22), {rgb(124, 124, 132), rgb(64, 64, 70)}},
    Chrome = {rgb(244, 244, 246), rgb(118, 118, 126), {rgb(228, 228, 232), rgb(174, 174, 180)}},
    Ivory = {rgb(252, 250, 246), rgb(186, 180, 172), {Color3.new(1, 1, 1), rgb(232, 226, 218)}},
    Crimson = {rgb(222, 168, 174), rgb(138, 42, 54), {rgb(218, 186, 190), rgb(156, 56, 66)}}
}

function Window:_pickCursorStyle()
    local s = CURSOR_ALIASES[self.CursorStyle] or self.CursorStyle
    if s == "Cycle" then
        return CURSOR_STYLES[(table.find(CURSOR_STYLES, self._cursorSkin) or 0) % rawlen(CURSOR_STYLES) + 1]
    end
    if s == nil or s == "Random" then
        local c = {}
        for _, n in ipairs(CURSOR_STYLES) do
            if n ~= self._cursorSkin then
                table.insert(c, n)
            end
        end
        return c[math.random(1, rawlen(c))]
    end
    return table.find(CURSOR_STYLES, s) and s or CURSOR_STYLES[1]
end

function Window:_buildCursor()
    local skin = self:_pickCursorStyle()
    self._cursorSkin = skin
    local pal = CURSOR_PALETTES[skin] or CURSOR_PALETTES.Frost
    local root = create("Frame", {
        Name = "FrostCursor",
        Size = UDim2.fromOffset(32, 32),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 100,
        Parent = self.Gui
    })
    local scale = create("UIScale", {Parent = root})
    create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(6, 9),
        Size = UDim2.fromOffset(34, 34),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = pal[2],
        ImageTransparency = 0.72,
        ZIndex = 101,
        Parent = root
    })
    buildArrow(root, pal[1], pal[2])
    local trail = {}
    for _ = 1, 7 do
        local o = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(6, 6),
            BackgroundColor3 = pal[3][1],
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Visible = false,
            ZIndex = 99,
            Parent = self.Gui
        })
        addCorner(o, UDim.new(1, 0))
        table.insert(trail, {Frame = o, Busy = false})
    end
    return {Root = root, Scale = scale, Trail = trail, TrailColors = pal[3], TrailClock = 0}
end

function Window:_destroyCursor()
    if not self._cursor then
        return
    end
    self._cursor.Root:Destroy()
    for _, o in ipairs(self._cursor.Trail) do
        o.Frame:Destroy()
    end
    self._cursor = nil
end

function Window:SetCursorStyle(s)
    self.CursorStyle = s or "Random"
    if self._cursor then
        local sh = self._cursorShown == true
        self:_destroyCursor()
        self._cursor = self:_buildCursor()
        self._cursor.Root.Visible = sh
    end
end

function Window:NextCursorStyle()
    local nextIndex = (table.find(CURSOR_STYLES, self._cursorSkin or CURSOR_STYLES[1]) or 0) % rawlen(CURSOR_STYLES) + 1
    self:SetCursorStyle(CURSOR_STYLES[nextIndex])
end

function Window:_cursorShouldShow(pt)
    if isTouch or self._destroyed or GuiService.MenuIsOpen then
        return false
    end
    local beh = UserInputService.MouseBehavior
    if beh ~= nil and beh ~= Enum.MouseBehavior.Default then
        return false
    end
    if not self._cursorShown and UserInputService.MouseIconEnabled == false then
        return false
    end
    if self.CursorEverywhere then
        return true
    end
    if self.Open and isPointInside(self:GetFacePointer(), self:_activeFace()) then
        return true
    end
    if self.State == "Taskbar" and self.Taskbar.Visible and isPointInside(pt, self.Taskbar) then
        return true
    end
    if self.OpenButton and self.OpenButton.Visible and isPointInside(pt, self.OpenButton) then
        return true
    end
    return false
end

function Window:_setCursorShown(show)
    if show and not self._cursorShown and self.CursorStyle == "Cycle" then
        self:_destroyCursor()
        self._cursor = self:_buildCursor()
    end
    self._cursorShown = show
    self._cursor.Root.Visible = show
    if show then
        if self._savedMouseIcon == nil then
            self._savedMouseIcon = UserInputService.MouseIconEnabled
        end
        UserInputService.MouseIconEnabled = false
        self._cursorPosition = nil
    elseif self._savedMouseIcon ~= nil then
        UserInputService.MouseIconEnabled = self._savedMouseIcon
        self._savedMouseIcon = nil
    end
end

function Window:_cursorStep(dt)
    local cur = self._cursor
    local rp = getPointerPosition()
    local sh = self:_cursorShouldShow(rp)
    if sh ~= self._cursorShown then
        self:_setCursorShown(sh)
    end
    if not sh then
        return
    end
    if UserInputService.MouseIconEnabled then
        UserInputService.MouseIconEnabled = false
    end
    local pos = rp - self.Gui.AbsolutePosition
    local prev = self._cursorPosition or pos
    self._cursorPosition = pos
    local vel = (pos - prev) / math.max(dt, 0.001)
    cur.Root.Position = UDim2.fromOffset(pos.X, pos.Y)
    cur.TrailClock += dt
    if effectsEnabled and vel.Magnitude > 140 and cur.TrailClock > 0.05 then
        cur.TrailClock = 0
        for _, o in ipairs(cur.Trail) do
            if not o.Busy then
                o.Busy = true
                local f = o.Frame
                f.Position = UDim2.fromOffset(pos.X + 8, pos.Y + 10)
                f.Size = UDim2.fromOffset(6, 6)
                f.BackgroundTransparency = 0.44
                f.BackgroundColor3 = cur.TrailColors[math.random(1, rawlen(cur.TrailColors))]
                f.Visible = true
                tween(f, {Size = UDim2.fromOffset(13, 13), BackgroundTransparency = 1}, 0.42, Enum.EasingStyle.Exponential)
                task.delay(0.45, function()
                    o.Busy = false
                    f.Visible = false
                end)
                break
            end
        end
    end
end

function Window:SetCloudCursor(e)
    e = e == true
    self.CloudCursorEnabled = e
    if self._cursorIconSet then
        self._cursorIconSet(e)
    end
    safeCall(self._onCloudCursor, e)
    if e then
        if not self._cursor then
            self._cursor = self:_buildCursor()
        end
        if not self._cursorListening then
            self._cursorListening = true
            self:_listen("Began", function(i)
                if self._cursor and self._cursorShown and isPointerPress(i) then
                    tween(self._cursor.Scale, {Scale = 0.84}, 0.07)
                end
            end)
            self:_listen("Ended", function(i)
                if self._cursor and isPointerPress(i) then
                    tween(self._cursor.Scale, {Scale = 1}, 0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
                end
            end)
        end
        if not self._cursorStepFn then
            self._cursorStepFn = function(dt)
                self:_cursorStep(dt)
            end
            table.insert(self._frameSteps, self._cursorStepFn)
        end
    else
        if self._cursorStepFn then
            local idx = table.find(self._frameSteps, self._cursorStepFn)
            if idx then
                table.remove(self._frameSteps, idx)
            end
            self._cursorStepFn = nil
        end
        if self._cursorShown then
            self:_setCursorShown(false)
        end
    end
end

local function createEmptyState(parent, iconName, text)
    local h = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 6),
        Size = UDim2.fromOffset(220, 108),
        BackgroundTransparency = 1,
        Parent = parent
    })
    local orb = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 4),
        Size = UDim2.fromOffset(54, 54),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.28,
        BorderSizePixel = 0,
        Parent = h
    })
    addCorner(orb, UDim.new(0, 16))
    addStroke(orb, Color3.new(1, 1, 1), 0.16, 1.4)
    local ic = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(22, 22),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Muted,
        ScaleType = Enum.ScaleType.Fit,
        Parent = orb
    })
    applyIcon(ic, iconName or "layers")
    local lbl = createLabel({
        Position = UDim2.fromOffset(0, 72),
        Size = UDim2.new(1, 0, 0, 16),
        Text = text,
        TextSize = 13,
        FontFace = Fonts.Regular,
        TextColor3 = Theme.Muted,
        TextXAlignment = Enum.TextXAlignment.Center,
        Parent = h
    })
    return h, lbl
end

local function createStatCard(parent, order, icon, title, window)
    local card = create("Frame", {
        Size = UDim2.new(0.5, -4, 0, 62),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = window.LiquidGlass and math.clamp(window.GlassOpacity + 0.08, 0.14, 0.72) or (window.HasCustomBg and 0.24 or 0),
        BorderSizePixel = 0,
        LayoutOrder = order,
        Parent = parent
    })
    addCorner(card)
    addGradient(card, Theme.Card, Theme.CardShade, 90)
    local st = addStroke(card, Theme.Stroke, 0.2)
    local edge = createGlassTopEdge(card, 1, window.LiquidGlass and 0.1 or 1)
    table.insert(window._glassCards, {Frame = card, Stroke = st, Edge = edge})
    card:SetAttribute("NoDrag", true)
    local tx = 14
    if icon then
        local ch = create("Frame", {
            Position = UDim2.fromOffset(12, 17),
            Size = UDim2.fromOffset(28, 28),
            BackgroundColor3 = Theme.Surface,
            BackgroundTransparency = 0.22,
            BorderSizePixel = 0,
            Parent = card
        })
        addCorner(ch, UDim.new(0, 9))
        addStroke(ch, Color3.new(1, 1, 1), 0.28)
        createIcon(ch, icon, Theme.Text, UDim2.new(0.5, -8, 0.5, 0))
        tx = 50
    end
    createLabel({
        Position = UDim2.fromOffset(tx, 12),
        Size = UDim2.new(1, -(tx + 12), 0, 16),
        Text = title,
        TextSize = 11,
        FontFace = Fonts.Bold,
        TextColor3 = Theme.Muted,
        Parent = card
    })
    return createLabel({
        Position = UDim2.fromOffset(tx, 32),
        Size = UDim2.new(1, -(tx + 12), 0, 18),
        Text = "…",
        TextSize = 15,
        FontFace = Fonts.Bold,
        Parent = card
    })
end

local originalTransparencies = setmetatable({}, {__mode = "k"})
local function fadeInTree(root)
    local entries = {}
    local function rec(o, p)
        local orig = originalTransparencies[o]
        if orig == nil then
            orig = o[p]
            originalTransparencies[o] = orig
        end
        table.insert(entries, {o, p, orig})
    end
    local function vis(par)
        for _, c in ipairs(par:GetChildren()) do
            if c:IsA("TextLabel") or c:IsA("TextButton") or c:IsA("TextBox") then
                rec(c, "TextTransparency")
            elseif c:IsA("ImageLabel") or c:IsA("ImageButton") then
                rec(c, "ImageTransparency")
            elseif c:IsA("UIStroke") then
                rec(c, "Transparency")
            elseif c:IsA("Frame") then
                rec(c, "BackgroundTransparency")
            end
            vis(c)
        end
    end
    if root:IsA("Frame") then
        rec(root, "BackgroundTransparency")
    end
    vis(root)
    for _, e in ipairs(entries) do
        e[1][e[2]] = 1
        tween(e[1], {[e[2]] = e[3]}, 0.28)
    end
end

local function slideIn(layer, baseY)
    baseY = baseY or 0
    layer.GroupTransparency = 1
    layer.Position = UDim2.fromOffset(0, baseY + 12)
    layer.Visible = true
    tween(layer, {GroupTransparency = 0, Position = UDim2.fromOffset(0, baseY)}, 0.34, Enum.EasingStyle.Quint)
end

function Window:_buildHome(options)
    local homeTab = self:Tab({Name = options.Name or "Home", Desc = options.Desc, Icon = options.Icon or "house"})
    local list = homeTab.List
    local customPages = options.Pages or options.Tabs
    local pageEntries = {}
    local pillBar = nil
    if type(customPages) == "table" and rawlen(customPages) > 0 then
        pillBar = create("Frame", {Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, LayoutOrder = 1, Parent = list})
        create("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = pillBar})
    end
    local greeting = options.Greeting
    if greeting == nil then
        local h = tonumber(os.date("%H")) or 12
        greeting = "Good " .. (h < 12 and "morning" or (h < 18 and "afternoon" or "evening")) .. "."
    end
    local gc = create("Frame", {
        Size = UDim2.new(1, 0, 0, 66),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = self.LiquidGlass and math.clamp(self.GlassOpacity + 0.06, 0.12, 0.68) or (self.HasCustomBg and 0.24 or 0),
        BorderSizePixel = 0,
        ClipsDescendants = true,
        LayoutOrder = 2,
        Parent = list
    })
    gc:SetAttribute("NoDrag", true)
    addCorner(gc)
    addGradient(gc, Theme.Card, Theme.CardShade, 0)
    local gcS = addStroke(gc, Theme.Stroke, 0.2)
    local gcE = createGlassTopEdge(gc, 2, self.LiquidGlass and 0.1 or 1)
    table.insert(self._glassCards, {Frame = gc, Stroke = gcS, Edge = gcE})
    createGlassSheenBand(gc, 1)
    local av = create("ImageLabel", {
        Position = UDim2.fromOffset(12, 15),
        Size = UDim2.fromOffset(36, 36),
        BackgroundColor3 = Theme.Surface,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = gc
    })
    addCorner(av, UDim.new(0, 11))
    addStroke(av, Color3.new(1, 1, 1), 0.16, 1.4)
    task.spawn(function()
        local ok, th = pcall(function()
            return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
        end)
        if ok and th then
            av.Image = th
        end
    end)
    createLabel({Position = UDim2.fromOffset(58, 15), Size = UDim2.new(1, -74, 0, 18), Text = (options.Welcome or "Welcome, ") .. LocalPlayer.DisplayName, TextSize = 15, FontFace = Fonts.Bold, ZIndex = 2, Parent = gc})
    createLabel({Position = UDim2.fromOffset(58, 34), Size = UDim2.new(1, -74, 0, 16), Text = greeting, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, ZIndex = 2, Parent = gc})
    local df = create("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 3, Parent = list})
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = df})
    if options.Sections ~= false then
        local sh = create("Frame", {Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = 1, Parent = df})
        createSectionChip(sh, options.SectionName or "System info", 2, self)
    end
    local sg = create("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = df})
    create("UIGridLayout", {CellSize = UDim2.new(0.5, -4, 0, 62), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sg})
    local en = {}
    local so = 0
    for _, s in ipairs(options.Stats or {"FPS", "Ping", "Executor", "Game", "Region", "Time"}) do
        en[s] = true
    end
    local function addS(n, ic, t)
        if not en[n] then
            return nil
        end
        so += 1
        return createStatCard(sg, so, ic, t, self)
    end
    local fpsV = addS("FPS", "activity", "FPS")
    local pingV = addS("Ping", "wifi", "PING")
    local execV = addS("Executor", "terminal", "EXECUTOR")
    local gameV = addS("Game", "gamepad-2", "GAME")
    local regV = addS("Region", "globe", "REGION")
    local timeV = addS("Time", "clock", "TIME")
    local plV = addS("Players", "users", "PLAYERS")
    local upV = addS("Uptime", "timer", "SESSION")
    if execV then
        execV.Text = getExecutorName()
    end
    if gameV then
        gameV.Text = "Loading"
        task.spawn(function()
            gameV.Text = getGameName()
        end)
    end
    if regV then
        regV.Text = "Loading"
        fetchServerRegion(function(r)
            regV.Text = r
        end)
    end
    local fc = 0
    local sc = os.clock()
    self:_listen("Render", function()
        fc += 1
    end)
    task.spawn(function()
        while not self._destroyed and homeTab.List.Parent and homeTab._page.Parent do
            if not self.Open or self.CurrentTab ~= homeTab then
                fc = 0
                task.wait(1)
                continue
            end
            if fpsV then
                fpsV.Text = tostring(fc)
            end
            fc = 0
            if pingV then
                local ok, p = pcall(function()
                    return math.floor(LocalPlayer:GetNetworkPing() * 1000)
                end)
                pingV.Text = (ok and p or 0) .. " ms"
            end
            if timeV then
                timeV.Text = os.date(options.TimeFormat or "%H:%M")
            end
            if plV then
                plV.Text = rawlen(Players:GetPlayers()) .. " / " .. Players.MaxPlayers
            end
            if upV then
                local s = math.floor(os.clock() - sc)
                upV.Text = string.format("%d:%02d", math.floor(s / 60), s % 60)
            end
            task.wait(1)
        end
    end)
    table.insert(pageEntries, {Title = options.SectionName or "Details", Icon = options.TabIcon or "layout-grid", Frame = df})
    if pillBar then
        for _, pi in ipairs(customPages) do
            local pf = create("Frame", {
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                Visible = false,
                LayoutOrder = 3,
                Parent = list
            })
            create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = pf})
            if type(pi.Content) == "string" then
                local cc = create("Frame", {
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundColor3 = Theme.Card,
                    BackgroundTransparency = self.LiquidGlass and math.clamp(self.GlassOpacity + 0.08, 0.14, 0.72) or 0,
                    BorderSizePixel = 0,
                    LayoutOrder = 1,
                    Parent = pf
                })
                cc:SetAttribute("NoDrag", true)
                addCorner(cc)
                table.insert(self._glassCards, {Frame = cc, Stroke = addStroke(cc, Theme.Stroke, 0.2)})
                addPadding(cc, 14, 14, 12, 14)
                createLabel({
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    Text = pi.Content,
                    TextSize = 13,
                    FontFace = Fonts.Regular,
                    TextColor3 = Theme.Muted,
                    TextWrapped = true,
                    TextTruncate = Enum.TextTruncate.None,
                    TextYAlignment = Enum.TextYAlignment.Top,
                    Parent = cc
                })
            end
            if type(pi.Entries) == "table" then
                for ei, e in ipairs(pi.Entries) do
                    local ec = create("Frame", {
                        Size = UDim2.new(1, 0, 0, 0),
                        AutomaticSize = Enum.AutomaticSize.Y,
                        BackgroundColor3 = Theme.Card,
                        BackgroundTransparency = self.LiquidGlass and math.clamp(self.GlassOpacity + 0.08, 0.14, 0.72) or 0,
                        BorderSizePixel = 0,
                        LayoutOrder = ei,
                        Parent = pf
                    })
                    ec:SetAttribute("NoDrag", true)
                    addCorner(ec)
                    table.insert(self._glassCards, {Frame = ec, Stroke = addStroke(ec, Theme.Stroke, 0.2)})
                    addPadding(ec, 14, 14, 12, 14)
                    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = ec})
                    local eh = create("Frame", {Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, LayoutOrder = 1, Parent = ec})
                    createLabel({Size = UDim2.new(1, -70, 1, 0), Text = e.Title or e.Version or "Update", TextSize = 14, FontFace = Fonts.Bold, Parent = eh})
                    if e.Date or e.Tag then
                        local tc = create("Frame", {
                            AnchorPoint = Vector2.new(1, 0.5),
                            Position = UDim2.new(1, 0, 0.5, 0),
                            Size = UDim2.fromOffset(0, 20),
                            AutomaticSize = Enum.AutomaticSize.X,
                            BackgroundColor3 = Theme.Surface,
                            BackgroundTransparency = 0.24,
                            BorderSizePixel = 0,
                            Parent = eh
                        })
                        addCorner(tc, UDim.new(0, 7))
                        addStroke(tc, Color3.new(1, 1, 1), 0.28)
                        addPadding(tc, 8, 8)
                        createLabel({
                            Size = UDim2.new(0, 0, 1, 0),
                            AutomaticSize = Enum.AutomaticSize.X,
                            Text = e.Tag or e.Date,
                            TextSize = 11,
                            FontFace = Fonts.Bold,
                            TextColor3 = Theme.AccentText,
                            TextTruncate = Enum.TextTruncate.None,
                            Parent = tc
                        })
                    end
                    local bt = type(e.Changes) == "table" and ("• " .. table.concat(e.Changes, "\n• ")) or (e.Content or e.Body)
                    if bt then
                        createLabel({
                            Size = UDim2.new(1, 0, 0, 0),
                            AutomaticSize = Enum.AutomaticSize.Y,
                            Text = bt,
                            TextSize = 13,
                            FontFace = Fonts.Regular,
                            TextColor3 = Theme.Muted,
                            TextWrapped = true,
                            TextTruncate = Enum.TextTruncate.None,
                            TextYAlignment = Enum.TextYAlignment.Top,
                            LayoutOrder = 2,
                            Parent = ec
                        })
                    end
                end
            end
            if type(pi.Build) == "function" then
                safeCall(pi.Build, pf)
                for _, ch in ipairs(pf:GetChildren()) do
                    if ch:IsA("GuiObject") then
                        ch:SetAttribute("NoDrag", true)
                    end
                end
            end
            table.insert(pageEntries, {Title = pi.Name or pi.Title or "Page", Icon = pi.Icon, Frame = pf})
        end
        local pe = {}
        local function selHP(idx, inst)
            local chg = self._homeIndex ~= idx
            self._homeIndex = idx
            gc.Visible = idx == 1
            if idx == 1 and chg and not inst then
                fadeInTree(gc)
            end
            for i, e in ipairs(pageEntries) do
                local s = i == idx
                e.Frame.Visible = s
                if s and chg and not inst then
                    for _, ch in ipairs(e.Frame:GetChildren()) do
                        if ch:IsA("GuiObject") then
                            fadeInTree(ch)
                        end
                    end
                end
                local p = pe[i]
                if p then
                    tween(p.Frame, {BackgroundTransparency = s and 0.14 or 1}, 0.16)
                    tween(p.Stroke, {Transparency = s and 0.22 or 1}, 0.16)
                    tween(p.Label, {TextColor3 = s and Theme.AccentText or Theme.Muted}, 0.16)
                    if p.Icon then
                        tween(p.Icon, {ImageColor3 = s and Theme.Accent or Theme.Muted}, 0.16)
                    end
                end
            end
        end
        for i, e in ipairs(pageEntries) do
            local pb = create("TextButton", {
                Size = UDim2.fromOffset(0, 32),
                AutomaticSize = Enum.AutomaticSize.X,
                BackgroundColor3 = Theme.Card,
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = i,
                Parent = pillBar
            })
            addCorner(pb, UDim.new(1, 0))
            local ps = addStroke(pb, Color3.new(1, 1, 1), 1)
            addPadding(pb, 12, 12)
            local pic
            if e.Icon then
                pic = create("ImageLabel", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 0, 0.5, 0),
                    Size = UDim2.fromOffset(14, 14),
                    BackgroundTransparency = 1,
                    ImageColor3 = Theme.Muted,
                    ScaleType = Enum.ScaleType.Fit,
                    Parent = pb
                })
                applyIcon(pic, e.Icon)
            end
            local pl = createLabel({
                Position = UDim2.fromOffset(pic and 20 or 0, 0),
                Size = UDim2.new(0, 0, 1, 0),
                AutomaticSize = Enum.AutomaticSize.X,
                Text = e.Title,
                TextSize = 12,
                FontFace = Fonts.Bold,
                TextColor3 = Theme.Muted,
                TextTruncate = Enum.TextTruncate.None,
                Parent = pb
            })
            pe[i] = {Frame = pb, Stroke = ps, Label = pl, Icon = pic}
            bindHover(pb, function()
                if self._homeIndex ~= i then
                    tween(pb, {BackgroundTransparency = 0.45}, 0.12)
                    tween(ps, {Transparency = 0.46}, 0.12)
                end
            end, function()
                if self._homeIndex ~= i then
                    tween(pb, {BackgroundTransparency = 1}, 0.2)
                    tween(ps, {Transparency = 1}, 0.2)
                end
            end)
            bindClick(pb, function()
                selHP(i)
            end)
        end
        selHP(1)
    end
    homeTab._order = 10
    self.Home = homeTab
    return homeTab
end

local SectionClass = {}
SectionClass.__index = SectionClass

function SectionClass:Tab(o, i)
    o = normalizeOptions(o, {})
    o.Section = self
    return self.Window:Tab(o, i)
end

function Window:Section(name)
    if type(name) == "table" then
        name = name.Name or name.Title
    end
    name = tostring(name or "")
    self.Sections = self.Sections or {}
    local sec = setmetatable({Name = name, Window = self, Order = (rawlen(self.Sections) + 1) * 1000, Count = 0}, SectionClass)
    local h = create("Frame", {
        Name = "Section",
        Size = UDim2.new(1, 0, 0, 26),
        BackgroundTransparency = 1,
        LayoutOrder = sec.Order,
        Visible = self._introDone == true,
        Parent = self.TabList
    })
    local bar = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 14, 0, 16),
        Size = UDim2.fromOffset(8, 1.5),
        BackgroundColor3 = Theme.Muted,
        BackgroundTransparency = 0.35,
        BorderSizePixel = 0,
        Parent = h
    })
    addCorner(bar, UDim.new(1, 0))
    local lbl = createLabel({
        Position = UDim2.fromOffset(26, 8),
        Size = UDim2.new(0, 0, 0, 16),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = string.upper(name),
        TextSize = 10,
        FontFace = Fonts.Bold,
        TextColor3 = Theme.Muted,
        TextTruncate = Enum.TextTruncate.None,
        Parent = h
    })
    local ln = create("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -4, 0, 16),
        Size = UDim2.new(1, -60, 0, 1),
        BackgroundColor3 = Theme.Stroke,
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        Parent = h
    })
    local function ul()
        local scale = self._in3D and 1 or math.max(self.Scale.Scale, 0.01)
        ln.Size = UDim2.new(1, -(26 + lbl.AbsoluteSize.X / scale + 10), 0, 1)
    end
    lbl:GetPropertyChangedSignal("AbsoluteSize"):Connect(ul)
    task.defer(ul)
    sec.Header = h
    self._currentSection = sec
    table.insert(self.Sections, sec)
    return sec
end

Window.TabSection = Window.Section

function Window:_resolveSection(v)
    if type(v) == "table" and v.Window == self then
        return v
    end
    if type(v) == "string" then
        for _, s in ipairs(self.Sections or {}) do
            if s.Name == v then
                return s
            end
        end
        return self:Section(v)
    end
    return self._currentSection
end

function Window:Tab(options, icon)
    options = normalizeOptions(options, {Title = "Name", Description = "Desc"})
    if icon ~= nil and options.Icon == nil then
        options.Icon = icon
    end
    local section = self:_resolveSection(options.Section)
    local order
    if section then
        section.Count += 1
        order = section.Order + section.Count
    else
        self._rootCount = (self._rootCount or 0) + 1
        order = self._rootCount
    end
    local tab = setmetatable({Name = options.Name or "Tab", SidebarSection = section, Window = self, _order = 0}, Tab)
    local btn = create("TextButton", {
        Size = UDim2.new(1, 0, 0, 38),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = order,
        Parent = self.TabList
    })
    addCorner(btn, UDim.new(0, 13))
    local bs = addStroke(btn, Color3.new(1, 1, 1), 1)
    tab._button = btn
    local pastel = pastelAt(rawlen(self.Tabs) + 1)
    tab._pastel = pastel
    local hasIcon = options.Icon ~= nil
    if hasIcon then
        local ch = create("Frame", {
            Position = UDim2.fromOffset(8, 6),
            Size = UDim2.fromOffset(26, 26),
            BackgroundColor3 = pastel.Fill,
            BackgroundTransparency = 0.22,
            BorderSizePixel = 0,
            Active = false,
            Parent = btn
        })
        addCorner(ch, UDim.new(0, 9))
        tab._chipStroke = addStroke(ch, Color3.new(1, 1, 1), 0.24, 1)
        tab._chip = ch
        local ti = create("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(14, 14),
            BackgroundTransparency = 1,
            ImageColor3 = pastel.Ink,
            ScaleType = Enum.ScaleType.Fit,
            Parent = ch
        })
        applyIcon(ti, options.Icon)
        if ti.Image == "" then
            ti:Destroy()
            tab._chipLabel = createLabel({
                Size = UDim2.fromScale(1, 1),
                Text = string.upper(string.sub(tab.Name, 1, 1)),
                TextSize = 12,
                FontFace = Fonts.Bold,
                TextColor3 = pastel.Ink,
                TextXAlignment = Enum.TextXAlignment.Center,
                TextTruncate = Enum.TextTruncate.None,
                Parent = ch
            })
        else
            tab._icon = ti
        end
    end
    tab._label = createLabel({
        Position = UDim2.fromOffset(hasIcon and 42 or 14, 0),
        Size = UDim2.new(1, -(hasIcon and 50 or 22), 1, 0),
        Text = tab.Name,
        TextSize = 13,
        TextColor3 = Theme.Muted,
        Parent = btn
    })
    local page = create("Frame", {Name = tab.Name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = self.Content})
    tab._page = page
    local reserve = self.CollapseEnabled and 240 or 200
    tab._titleLabel = createLabel({Position = UDim2.fromOffset(24, 20), Size = UDim2.new(1, -reserve, 0, 24), Text = tab.Name, TextSize = 21, FontFace = Fonts.Bold, Parent = page})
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
    local lt = options.Desc and 70 or 58
    local sc = create("ScrollingFrame", {
        Position = UDim2.fromOffset(0, lt),
        Size = UDim2.new(1, 0, 1, -lt),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Accent,
        ScrollBarImageTransparency = 0.45,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(),
        Parent = page
    })
    addPadding(sc, 24, 24, 2, 24)
    if isTouch then
        sc:SetAttribute("NoDrag", true)
    end
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = sc})
    tab.List = sc
    local es = createEmptyState(page, options.Icon or "layers", options.EmptyText or "Nothing here yet")
    local ec = 0
    sc.ChildAdded:Connect(function(c)
        if c:IsA("GuiObject") then
            ec += 1
            es.Visible = false
        end
    end)
    sc.ChildRemoved:Connect(function(c)
        if c:IsA("GuiObject") then
            ec = math.max(ec - 1, 0)
            es.Visible = ec <= 0
        end
    end)
    es.Visible = true
    bindHover(btn, function()
        if self.CurrentTab ~= tab then
            tween(btn, {BackgroundTransparency = 0.56}, 0.14)
            tween(bs, {Transparency = 0.4}, 0.14)
            if tab._icon then
                tween(tab._icon, {ImageColor3 = Theme.Text}, 0.14)
            end
        end
    end, function()
        if self.CurrentTab ~= tab then
            tween(btn, {BackgroundTransparency = 1}, 0.22)
            tween(bs, {Transparency = 1}, 0.22)
            if tab._icon then
                tween(tab._icon, {ImageColor3 = tab._pastel.Ink}, 0.22)
            end
        end
    end)
    bindClick(btn, function()
        self:SelectTab(tab)
    end)
    tab._stroke = bs
    if not self._introDone then
        btn.Visible = false
    end
    self:_addTaskbarTab(tab, options.Icon)
    table.insert(self.Tabs, tab)
    if self._layoutHeaderButtons then
        self._layoutHeaderButtons(true)
    end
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
    options = normalizeOptions(options, {Text = "Content", Message = "Content"})
    if self._dialog then
        self._dialog.Close()
    end
    local padding = 18
    local hh = options.Icon and 42 or 24
    local bd = create("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.Text,
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 40,
        Parent = self:_activeFace()
    })
    local card = create("TextButton", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 10),
        Size = UDim2.fromOffset(304, 120),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 41,
        Parent = bd
    })
    addCorner(card, UDim.new(0, 20))
    local cs = addStroke(card, Color3.new(1, 1, 1), 1, 1.5)
    addFresnelGradient(cs, 45, 0.04, 0.54)
    local csc = create("UIScale", {Scale = 0.92, Parent = card})
    local ft = {}
    local is = 0
    if options.Icon then
        local b = create("Frame", {
            Position = UDim2.fromOffset(padding, padding),
            Size = UDim2.fromOffset(32, 32),
            BackgroundColor3 = Theme.Accent,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 42,
            Parent = card
        })
        addCorner(b, UDim.new(0, 10))
        table.insert(ft, {b, "BackgroundTransparency", 0.88})
        local ih, ii = createIcon(b, options.Icon, Theme.Accent, UDim2.new(0.5, -8, 0.5, 0))
        ii.ImageTransparency = 1
        ih.ZIndex = 43
        ii.ZIndex = 43
        table.insert(ft, {ii, "ImageTransparency", 0})
        is = 44
    end
    local titleLabel = createLabel({
        Position = UDim2.fromOffset(padding + is, padding + (options.Icon and 7 or 0)),
        Size = UDim2.new(1, -(padding * 2 + is), 0, 18),
        Text = options.Title or "Are you sure?",
        TextSize = 15,
        FontFace = Fonts.Bold,
        TextTransparency = 1,
        ZIndex = 42,
        Parent = card
    })
    table.insert(ft, {titleLabel, "TextTransparency", 0})
    local ch = 0
    if options.Content then
        local cl = createLabel({
            Position = UDim2.fromOffset(padding, padding + hh),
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
        table.insert(ft, {cl, "TextTransparency", 0})
        ch = math.max(cl.TextBounds.Y, 16) + 6
        cl:GetPropertyChangedSignal("TextBounds"):Connect(function()
            local nh = math.max(cl.TextBounds.Y, 16) + 6
            if nh ~= ch then
                ch = nh
                card.Size = UDim2.fromOffset(304, padding + hh + ch + 12 + 34 + padding)
                local r = card:FindFirstChild("ButtonRow")
                if r then
                    r.Position = UDim2.fromOffset(padding, padding + hh + ch + 12)
                end
            end
        end)
    end
    local br = create("Frame", {
        Name = "ButtonRow",
        Position = UDim2.fromOffset(padding, padding + hh + ch + 12),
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
        Parent = br
    })
    card.Size = UDim2.fromOffset(304, padding + hh + ch + 12 + 34 + padding)
    local dialog = {}
    local closed = false
    dialog.Close = function()
        if closed then
            return
        end
        closed = true
        if self._dialog == dialog then
            self._dialog = nil
        end
        tween(bd, {BackgroundTransparency = 1}, 0.18)
        tween(card, {BackgroundTransparency = 1, Position = UDim2.new(0.5, 0, 0.5, 8)}, 0.18, Enum.EasingStyle.Quint)
        tween(csc, {Scale = 0.95}, 0.18, Enum.EasingStyle.Quint)
        tween(cs, {Transparency = 1}, 0.12)
        for _, t in ipairs(ft) do
            tween(t[1], {[t[2]] = 1}, 0.12)
        end
        task.delay(0.2, function()
            bd:Destroy()
        end)
    end
    for bi, info in ipairs(options.Buttons or {}) do
        local p = info.Variant == "Primary"
        local b = create("TextButton", {
            Size = UDim2.fromOffset(0, 34),
            AutomaticSize = Enum.AutomaticSize.X,
            BackgroundColor3 = p and Theme.Accent or Theme.Surface,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            ClipsDescendants = true,
            LayoutOrder = bi,
            ZIndex = 43,
            Parent = br
        })
        addCorner(b, UDim.new(1, 0))
        local bs = addStroke(b, p and Theme.Accent or Color3.new(1, 1, 1), 1)
        addPadding(b, 15, 15)
        local bl = createLabel({
            Size = UDim2.new(0, 0, 1, 0),
            AutomaticSize = Enum.AutomaticSize.X,
            Text = info.Title or info.Name or "OK",
            TextSize = 13,
            FontFace = Fonts.Bold,
            TextColor3 = p and Theme.OnAccent or Theme.Text,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTransparency = 1,
            ZIndex = 44,
            Parent = b
        })
        local rb = p and 0.04 or 0.18
        local rs = p and 0.4 or 0.28
        table.insert(ft, {b, "BackgroundTransparency", rb})
        table.insert(ft, {bs, "Transparency", rs})
        table.insert(ft, {bl, "TextTransparency", 0})
        bindHover(b, function()
            if closed then
                return
            end
            if p then
                tween(b, {BackgroundTransparency = 0}, 0.12)
                tween(bs, {Transparency = 0}, 0.12)
            else
                tween(bs, {Color = Color3.new(1, 1, 1), Transparency = 0}, 0.12)
            end
        end, function()
            if closed then
                return
            end
            if p then
                tween(b, {BackgroundTransparency = rb}, 0.2)
                tween(bs, {Transparency = rs}, 0.2)
            else
                tween(bs, {Color = Color3.new(1, 1, 1), Transparency = rs}, 0.2)
            end
        end)
        bindClick(b, function()
            playSound("Click")
            dialog.Close()
            safeCall(info.Callback)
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
        bindClick(bd, dialog.Cancel)
    end
    self._dialog = dialog
    tween(bd, {BackgroundTransparency = 0.48}, 0.24)
    tween(card, {BackgroundTransparency = self.LiquidGlass and 0.14 or 0, Position = UDim2.fromScale(0.5, 0.5)}, 0.34, Enum.EasingStyle.Quint)
    tween(cs, {Transparency = 0.08}, 0.24)
    tween(csc, {Scale = 1}, 0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    for _, t in ipairs(ft) do
        tween(t[1], {[t[2]] = t[3]}, 0.24)
    end
    return dialog
end

function Window:Confirm(o)
    o = normalizeOptions(o, {Text = "Content", Message = "Content"})
    return self:Dialog({
        Title = o.Title or "Are you sure?",
        Content = o.Content,
        Icon = o.Icon,
        OnCancel = o.OnCancel,
        Buttons = {
            {Title = o.CancelText or "Cancel", Callback = o.OnCancel},
            {Title = o.ConfirmText or "Confirm", Variant = "Primary", Callback = o.Callback}
        }
    })
end

function Window:_listen(ev, cb, owner)
    local ls = self._inputListeners[ev]
    table.insert(ls, cb)
    local function dc()
        for i, l in ipairs(ls) do
            if l == cb then
                table.remove(ls, i)
                break
            end
        end
    end
    if owner then
        owner._listeners = owner._listeners or {}
        table.insert(owner._listeners, dc)
    end
    return dc
end

function Window:_indicatorY(tab)
    local l = self.TabList
    local s = self._in3D and 1 or math.max(self.Scale.Scale, 0.01)
    return (tab._button.AbsolutePosition.Y - l.AbsolutePosition.Y + tab._button.AbsoluteSize.Y / 2) / s + l.Position.Y.Offset
end

function Window:_placeIndicator(tab)
    local ind = self.Indicator
    local iy = self:_indicatorY(tab)
    if not ind.Visible then
        ind.Visible = true
        self._indY = iy
        self._indVel = 0
        self._indTargetY = nil
        ind.Position = UDim2.fromOffset(14, iy)
        ind.Size = UDim2.fromOffset(150, 0)
        tween(ind, {Position = UDim2.fromOffset(14, iy), Size = UDim2.fromOffset(150, 38)}, 0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        return
    end
    burstSparks(ind, Color3.new(1, 1, 1))
    if self._indY == nil then
        self._indY = ind.Position.Y.Offset
    end
    self._indTargetY = iy
end

local function setTabChipState(tab, active)
    if tab._chip then
        tween(tab._chip, {
            BackgroundColor3 = active and Color3.new(1, 1, 1) or tab._pastel.Fill,
            BackgroundTransparency = active and 0.78 or 0.22
        }, 0.26)
    end
    if tab._chipStroke then
        tween(tab._chipStroke, {Transparency = active and 0.5 or 0.24}, 0.26)
    end
    local ink = active and Theme.OnAccent or tab._pastel.Ink
    if tab._icon then
        tween(tab._icon, {ImageColor3 = ink}, 0.26)
    end
    if tab._chipLabel then
        tween(tab._chipLabel, {TextColor3 = ink}, 0.26)
    end
end

function Window:SelectTab(target)
    if type(target) == "string" then
        for _, t in ipairs(self.Tabs) do
            if t.Name == target then
                target = t
                break
            end
        end
    end
    if type(target) ~= "table" or self.CurrentTab == target then
        return
    end
    local prev = self.CurrentTab
    self.CurrentTab = target
    playSound("Tab")
    self:_settleTransition()
    self._transitionGeneration = (self._transitionGeneration or 0) + 1
    local gen = self._transitionGeneration
    if prev then
        tween(prev._button, {BackgroundTransparency = 1}, 0.2)
        tween(prev._stroke, {Transparency = 1}, 0.2)
        tween(prev._label, {TextColor3 = Theme.Muted}, 0.2)
        setTabChipState(prev, false)
        if prev._setTaskbarActive then
            prev._setTaskbarActive(false)
        end
        prev._page.Parent = self._outLayer
        self._outPage = prev._page
        self._outLayer.GroupTransparency = 0
        self._outLayer.Position = UDim2.fromOffset(0, 0)
        self._outLayer.Visible = true
        tween(self._outLayer, {GroupTransparency = 1, Position = UDim2.fromOffset(0, -10)}, 0.18)
        task.delay(0.18, function()
            if self._transitionGeneration == gen then
                self:_settleOut()
            end
        end)
    end
    tween(target._button, {BackgroundTransparency = 1}, 0.2)
    tween(target._stroke, {Transparency = 1}, 0.2)
    tween(target._label, {TextColor3 = Theme.OnAccent}, 0.26)
    setTabChipState(target, true)
    if target._setTaskbarActive then
        target._setTaskbarActive(true)
    end
    self:_placeIndicator(target)
    target._page.Position = UDim2.fromOffset(0, 0)
    target._page.Visible = true
    target._page.Parent = self._inLayer
    self._inPage = target._page
    slideIn(self._inLayer)
    self:_revealCards(target, 0.04)
    task.delay(0.34, function()
        if self._transitionGeneration == gen then
            self:_settleIn()
        end
    end)
end

function Window:_settleOut()
    if self._outPage then
        self._outPage.Parent = self.Content
        self._outPage.Visible = false
        self._outPage = nil
    end
    self._outLayer.Visible = false
end

function Window:_settleIn()
    if self._inPage then
        self._inPage.Parent = self.Content
        self._inPage.Position = UDim2.fromOffset(0, 0)
        self._inPage = nil
    end
    self._inLayer.Visible = false
end

function Window:_settleTransition()
    self:_settleOut()
    self:_settleIn()
end

function Window:SetKeepOnScreen(e)
    self.KeepOnScreen = e ~= false
    if self.KeepOnScreen then
        self:_clampToScreen()
    end
end

function Window:SetKeybind(k)
    k = parseKeyCode(k)
    if not k then
        return
    end
    self.Keybind = k
    self._keyChipLabel.Text = getKeyName(k)
end

function Window:SetTitle(t)
    self._titleLabel.Text = tostring(t)
    self._taskbarTitle.Text = tostring(t)
end

function Window:SetSubtitle(t)
    self._subtitleLabel.Text = tostring(t)
end

function Window:SetIcon(i)
    applyIcon(self._logo, i)
    applyIcon(self._taskbarLogo, i)
    if self._reopenLogo then
        applyIcon(self._reopenLogo, i)
    end
end

function Window:Notify(options)
    options = normalizeOptions(options, {Text = "Content", Message = "Content", Image = "Icon"})
    local dur = options.Duration or 4
    local tc = NOTIFICATION_COLORS[options.Type]
    local ac = tc or Theme.Accent
    local tcol = (tc and options.Type ~= "Info") and tc or Theme.Text
    local bt = options.Title or "Notification"
    local gk = tostring(options.Type) .. "|" .. bt .. "|" .. tostring(options.Content)
    self:_onNotify(options.Type)
    local ex = self._toastGroups[gk]
    if ex and not ex.Dismissed then
        ex.Count += 1
        ex.CountLabel.Text = "×" .. tostring(ex.Count)
        ex.CountBadge.Visible = true
        ex.TitleLabel.Size = UDim2.new(1, -112, 0, 17)
        if ex.CountScale and ex.CountScale.Parent then
            tween(ex.CountScale, {Scale = 1.24}, 0.09, Enum.EasingStyle.Quad)
            task.delay(0.09, function()
                if ex.CountScale and ex.CountScale.Parent then
                    tween(ex.CountScale, {Scale = 1}, 0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
                end
            end)
        end
        if ex.CardScale and ex.CardScale.Parent then
            tween(ex.CardScale, {Scale = 1.028}, 0.08, Enum.EasingStyle.Quad)
            task.delay(0.08, function()
                if ex.CardScale and ex.CardScale.Parent then
                    tween(ex.CardScale, {Scale = 1}, 0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
                end
            end)
        end
        ex.Restart()
        return ex.Handle
    end
    self._notifyOrder += 1
    local slot = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        BackgroundTransparency = 1,
        ClipsDescendants = false,
        LayoutOrder = self._notifyOrder,
        Parent = self.NotifyHolder
    })
    local sl = create("Frame", {
        Position = UDim2.fromOffset(320, 0),
        Size = UDim2.new(1, 0, 0, 68),
        BackgroundTransparency = 1,
        Parent = slot
    })
    local cardScale = create("UIScale", {Scale = 0.92, Parent = sl})
    local toastShadow = createShadow(sl, 18, 1, 0, 5)
    local card = create("CanvasGroup", {
        Size = UDim2.new(1, 0, 0, 68),
        BackgroundColor3 = Theme.GlassTint,
        BackgroundTransparency = self.LiquidGlass and 0.22 or 0,
        BorderSizePixel = 0,
        GroupTransparency = 1,
        ZIndex = 1,
        Parent = sl
    })
    addCorner(card, UDim.new(0, 18))
    local cs = addStroke(card, Color3.new(1, 1, 1), 0.08, 1.4)
    addFresnelGradient(cs, 42, 0.03, 0.56)
    createGlassBackdropBase(card, -1, self.LiquidGlass and 0.95 or 0)
    createGlassSheenBand(card, 0)
    createGlassGrain(card, 0.94, 0)
    createGlassTopEdge(card, 3, 0.08)
    createGlassBottomEdge(card, 3, 0.44)

    local shimmerClip = create("Frame", {
        Name = "ShimmerClip",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        ZIndex = 8,
        Parent = card
    })
    local sh = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(-0.26, 0, 0.5, 0),
        Size = UDim2.new(0, 88, 2.2, 0),
        Rotation = 18,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 8,
        Parent = shimmerClip
    })
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0.66),
            NumberSequenceKeypoint.new(1, 1)
        }),
        Parent = sh
    })
    task.delay(0.24, function()
        if sh.Parent then
            tween(sh, {Position = UDim2.new(1.26, 0, 0.5, 0)}, 0.82, Enum.EasingStyle.Quint)
        end
    end)
    task.delay(1.16, function()
        if shimmerClip.Parent then
            shimmerClip:Destroy()
        end
    end)

    local cf = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        ZIndex = 2,
        Parent = card
    })
    addPadding(cf, 14, 14, 13, 21)

    local orbHolder = create("Frame", {
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.fromOffset(34, 34),
        BackgroundTransparency = 1,
        ZIndex = 3,
        Parent = cf
    })
    create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(52, 52),
        BackgroundTransparency = 1,
        Image = Assets.Glow,
        ImageColor3 = ac,
        ImageTransparency = 0.72,
        ZIndex = 2,
        Parent = orbHolder
    })
    local orb = create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = ac,
        BackgroundTransparency = 0.86,
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = orbHolder
    })
    addCorner(orb, UDim.new(0, 11))
    addStroke(orb, Color3.new(1, 1, 1), 0.34, 1.1)
    createIcon(orb, options.Icon or NOTIFICATION_ICONS[options.Type] or "bell", ac, UDim2.new(0.5, -8, 0.5, 0))
    if options.Type == "Success" then
        task.delay(0.3, function()
            if orb.Parent then
                burstSparks(orb, ac)
            end
        end)
    end

    local tl = createLabel({
        Position = UDim2.fromOffset(44, 0),
        Size = UDim2.new(1, -76, 0, 17),
        Text = bt,
        TextSize = 14,
        FontFace = Fonts.Bold,
        TextColor3 = tcol,
        ZIndex = 3,
        Parent = cf
    })
    local countBadge = create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -28, 0, -1),
        Size = UDim2.fromOffset(0, 18),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = ac,
        BackgroundTransparency = 0.14,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 4,
        Parent = cf
    })
    addCorner(countBadge, UDim.new(1, 0))
    addStroke(countBadge, Color3.new(1, 1, 1), 0.45, 1)
    addPadding(countBadge, 6, 6)
    local countScale = create("UIScale", {Scale = 1, Parent = countBadge})
    local countLabel = createLabel({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = "×1",
        TextSize = 10,
        FontFace = Fonts.Bold,
        TextColor3 = Theme.OnAccent,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.None,
        ZIndex = 5,
        Parent = countBadge
    })

    local cb = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 2, 0, -2),
        Size = UDim2.fromOffset(22, 22),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = isTouch and 0.56 or 0.78,
        Text = "×",
        TextColor3 = Theme.Muted,
        TextSize = 16,
        FontFace = Fonts.Bold,
        AutoButtonColor = false,
        ZIndex = 5,
        Parent = cf
    })
    addCorner(cb, UDim.new(1, 0))
    addStroke(cb, Color3.new(1, 1, 1), 0.55, 1)
    cb.MouseEnter:Connect(function()
        tween(cb, {BackgroundTransparency = 0.24, TextColor3 = Theme.Text}, 0.14)
    end)
    cb.MouseLeave:Connect(function()
        tween(cb, {BackgroundTransparency = isTouch and 0.56 or 0.78, TextColor3 = Theme.Muted}, 0.2)
    end)

    if options.Content then
        createLabel({
            Position = UDim2.fromOffset(44, 19),
            Size = UDim2.new(1, -46, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Text = options.Content,
            TextSize = 13,
            FontFace = Fonts.Regular,
            TextColor3 = Theme.Muted,
            TextWrapped = true,
            TextTruncate = Enum.TextTruncate.None,
            TextYAlignment = Enum.TextYAlignment.Top,
            ZIndex = 3,
            Parent = cf
        })
    end

    local pt = create("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 16, 1, -8),
        Size = UDim2.new(1, -32, 0, 3),
        BackgroundColor3 = Theme.Track,
        BackgroundTransparency = 0.58,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 4,
        Parent = card
    })
    addCorner(pt, UDim.new(1, 0))
    local pf = create("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = pt
    })
    addCorner(pf, UDim.new(1, 0))
    addGradient(pf, ac:Lerp(Color3.new(1, 1, 1), 0.24), ac, 0)

    local dismissed = false
    local settled = false
    local hovering = false
    local rem = dur
    local ptw = nil
    local grp = {
        Count = 1,
        TitleLabel = tl,
        CountBadge = countBadge,
        CountLabel = countLabel,
        CountScale = countScale,
        CardScale = cardScale,
        Dismissed = false
    }

    local function measureContentHeight()
        local scale = cardScale and cardScale.Scale or 1
        return math.max(math.ceil(cf.AbsoluteSize.Y / math.max(scale, 0.01)), 68)
    end

    local function syncHeight(animate)
        if dismissed or not slot.Parent or not cf.Parent then
            return
        end
        local h = measureContentHeight()
        if math.abs(h - card.Size.Y.Offset) >= 2 then
            card.Size = UDim2.new(1, 0, 0, h)
            sl.Size = UDim2.new(1, 0, 0, h)
        end
        if animate then
            tween(slot, {Size = UDim2.new(1, 0, 0, h)}, 0.34, Enum.EasingStyle.Quint)
        elseif settled then
            slot.Size = UDim2.new(1, 0, 0, h)
        end
    end

    cf:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if settled and not dismissed and slot.Parent then
            syncHeight(false)
        end
    end)

    task.defer(function()
        if dismissed or not slot.Parent then
            return
        end
        local h = measureContentHeight()
        card.Size = UDim2.new(1, 0, 0, h)
        sl.Size = UDim2.new(1, 0, 0, h)
        tween(slot, {Size = UDim2.new(1, 0, 0, h)}, 0.34, Enum.EasingStyle.Quint)
        tween(sl, {Position = UDim2.fromOffset(0, 0)}, 0.46, Enum.EasingStyle.Quint)
        tween(cardScale, {Scale = 1}, 0.46, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
        tween(card, {GroupTransparency = 0}, 0.28)
        tween(toastShadow, {ImageTransparency = 0.82}, 0.34)
    end)
    task.delay(0.42, function()
        settled = true
        syncHeight(false)
    end)

    local function restart()
        rem = dur
        if ptw then
            ptw:Cancel()
        end
        pf.Size = UDim2.fromScale(1, 1)
        ptw = tween(pf, {Size = UDim2.fromScale(0, 1)}, dur, Enum.EasingStyle.Linear)
        if hovering and ptw then
            ptw:Pause()
        end
    end
    local function dismiss()
        if dismissed then
            return
        end
        dismissed = true
        grp.Dismissed = true
        if ptw then
            ptw:Cancel()
        end
        if self._toastGroups[gk] == grp then
            self._toastGroups[gk] = nil
        end
        for i, t in ipairs(self._toasts) do
            if t == dismiss then
                table.remove(self._toasts, i)
                break
            end
        end
        tween(sl, {Position = UDim2.fromOffset(320, 0)}, 0.3, Enum.EasingStyle.Quint)
        tween(cardScale, {Scale = 0.94}, 0.26, Enum.EasingStyle.Quint)
        tween(card, {GroupTransparency = 1}, 0.22)
        tween(toastShadow, {ImageTransparency = 1}, 0.2)
        tween(cs, {Transparency = 1}, 0.16)
        task.delay(0.22, function()
            if slot.Parent then
                slot.ClipsDescendants = true
                tween(slot, {Size = UDim2.new(1, 0, 0, -8)}, 0.24, Enum.EasingStyle.Quint)
                task.delay(0.26, function()
                    slot:Destroy()
                end)
            end
        end)
    end
    grp.Restart = restart
    grp.Handle = {Dismiss = dismiss}
    self._toastGroups[gk] = grp
    restart()
    card.MouseEnter:Connect(function()
        hovering = true
        tween(cs, {Transparency = 0}, 0.16)
        tween(pf, {BackgroundTransparency = 0.35}, 0.16)
        if ptw then
            ptw:Pause()
        end
    end)
    card.MouseLeave:Connect(function()
        hovering = false
        tween(cs, {Transparency = 0.08}, 0.22)
        tween(pf, {BackgroundTransparency = 0}, 0.22)
        if ptw then
            ptw:Play()
        end
    end)
    task.spawn(function()
        while not dismissed do
            local e = task.wait(0.1)
            if not hovering then
                rem -= type(e) == "number" and e or 0.1
            end
            if rem <= 0 then
                dismiss()
            end
        end
    end)
    cb.MouseButton1Click:Connect(dismiss)
    table.insert(self._toasts, dismiss)
    while rawlen(self._toasts) > self.MaxNotifications do
        table.remove(self._toasts, 1)()
    end
    return grp.Handle
end

function Window:Destroy()
    if self._destroyed then
        return
    end
    self._destroyed = true
    self._bgToken += 1
    if self._collapseCleanup then
        self._collapseCleanup()
    end
    if self._registry and self._registry[self._instanceKey] == self then
        self._registry[self._instanceKey] = nil
    end
    self:_pruneLoops()
    self:SetCloudCursor(false)
    if self._in3D then
        self:_exitLive3D()
    end
    if self._rig3D then
        pcall(function()
            self._rig3D.Part:Destroy()
            self._rig3D.Folder:Destroy()
        end)
        self._rig3D = nil
    end
    if self._blur then
        local b = self._blur
        tween(b, {Size = 0}, 0.22)
        task.delay(0.26, function()
            b:Destroy()
        end)
    end
    if self._backdrop then
        tween(self._backdrop, {BackgroundTransparency = 1}, 0.2)
    end
    for i, w in ipairs(Library.Windows) do
        if w == self then
            table.remove(Library.Windows, i)
            break
        end
    end
    for _, c in ipairs(self._connections) do
        c:Disconnect()
    end
    self._connections = {}
    for fn, fl in pairs(self.Flags) do
        if Library.Flags[fn] == fl then
            Library.Flags[fn] = nil
        end
    end
    self.Flags = {}
    local af = self:_activeFace()
    local as = self._showingSettings and self.SettingsStroke or self.BodyStroke
    if self.Shadow then
        self.Shadow.Visible = false
    end
    tween(self.Scale, {Scale = 0.9}, 0.2, Enum.EasingStyle.Quint)
    if af then
        tween(af, {GroupTransparency = 1}, 0.2)
    end
    if as then
        tween(as, {Transparency = 1}, 0.12)
    end
    tween(self._taskbarBar, {GroupTransparency = 1}, 0.2)
    if self._hud then
        tween(self._hud, {GroupTransparency = 1}, 0.2)
    end
    task.delay(0.22, function()
        self.Gui:Destroy()
    end)
end

return Library
