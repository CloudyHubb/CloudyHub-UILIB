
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
            end
        end
    end
    function api:Destroy()
        if api._destroyed then return end
        api._destroyed = true
        for _, disconnect in ipairs(api._listeners) do disconnect() end
        api._listeners = {}
        if options.Flag then
            if Library.Flags[options.Flag] == api then Library.Flags[options.Flag] = nil end
            if window and window.Flags[options.Flag] == api then window.Flags[options.Flag] = nil end
        end
        if window then
            window._controlsDirty = true
            if api._hudEntry and window._hudEntries then
                local hIdx = table.find(window._hudEntries, api._hudEntry)
                if hIdx then table.remove(window._hudEntries, hIdx) window:RefreshFeatureHUD() end
            end
            if api._glassEntry and window._glassCards then
                local idx = table.find(window._glassCards, api._glassEntry)
                if idx then table.remove(window._glassCards, idx) end
            end
        end
        if frame then frame:Destroy() end
    end
    if frame then
        attachElementMethods(api, frame, options)
        if window and options.Tooltip then window:_bindTooltip(frame, options.Tooltip) end
    end
    return api
end

local function rgb(red, green, blue) return Color3.fromRGB(red, green, blue) end

local Theme = {
    Background = rgb(238, 238, 240), Card = rgb(250, 250, 252), CardShade = rgb(228, 228, 232),
    AccentSoft = rgb(196, 196, 204), Blush = rgb(214, 196, 200), Surface = rgb(230, 230, 234),
    Track = rgb(198, 198, 204), Stroke = rgb(206, 206, 212), StrokeHover = rgb(88, 88, 96),
    Accent = rgb(36, 36, 40), AccentText = rgb(20, 20, 24), OnAccent = rgb(250, 250, 252),
    Text = rgb(18, 18, 22), Muted = rgb(104, 104, 112), Glow = rgb(216, 216, 220),
    Cloud = rgb(255, 255, 255), Shadow = rgb(12, 12, 16), SkyTop = rgb(248, 248, 250),
    SkyMiddle = rgb(232, 232, 236), SkyBottom = rgb(216, 216, 222), GlassTint = rgb(244, 244, 246),
    GlassEdgeTop = rgb(255, 255, 255), GlassEdgeBottom = rgb(194, 194, 200),
    Warning = rgb(128, 108, 78), Success = rgb(62, 108, 82), Error = rgb(156, 56, 66)
}

local ACCENT_PRESETS = {
    ["Obsidian"] = rgb(36, 36, 40), ["Ash Frost"] = rgb(86, 86, 94), ["Chrome Silver"] = rgb(132, 132, 140),
    ["Crimson Ink"] = rgb(154, 48, 60), ["Bone Ivory"] = rgb(108, 102, 94), ["Void Noir"] = rgb(18, 18, 22)
}

Library.Theme, Library.ThemeName = Theme, "FrostNoir"
Library.Assets = {Shadow = "rbxassetid://6014261993", Glow = "rbxassetid://8992230677", Logo = "rbxassetid://105360479023346", Grip = "rbxassetid://120997033468887"}
local Assets = Library.Assets
local iconLibrary
local ICON_SOURCE_URL = "https://raw.githubusercontent.com/Footagesus/Icons/refs/heads/main/lucide/dist/Icons.lua"
local ICON_ALIASES = {["x-circle"] = "circle-x", ["check-circle"] = "circle-check", ["alert-triangle"] = "triangle-alert", ["alert-circle"] = "circle-alert", ["home"] = "house"}
Library.CacheFolder = "FrostGlassCache"

local function canUseFiles() return type(isfile) == "function" and type(readfile) == "function" and type(writefile) == "function" end
local function canMakeCustomAssets() return type(writefile) == "function" and type(isfile) == "function" and typeof(getcustomasset) == "function" end
local function ensureCacheFolder() pcall(function() if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(Library.CacheFolder) then makefolder(Library.CacheFolder) end end) end

local function formatBytes(bytes)
    if bytes < 1024 then return string.format("%d B", bytes)
    elseif bytes < 1048576 then return string.format("%.1f KB", bytes / 1024) end
    return string.format("%.2f MB", bytes / 1048576)
end
local function isMediaCacheFile(fn) return string.sub(fn, 1, 3) == "bg_" or string.sub(fn, 1, 4) == "gif_" end
local function getMediaCacheStats()
    local cnt, bytes = 0, 0
    if type(listfiles) ~= "function" or type(isfolder) ~= "function" or not isfolder(Library.CacheFolder) then return 0, 0 end
    pcall(function()
        for _, p in ipairs(listfiles(Library.CacheFolder)) do
            if isMediaCacheFile(p:match("([^/\\]+)$") or "") then
                cnt += 1
                if type(readfile) == "function" then local ok, c = pcall(readfile, p) if ok and type(c) == "string" then bytes += string.len(c) end end
            end
        end
    end)
    return cnt, bytes
end
local function clearMediaCache()
    if type(listfiles) ~= "function" or type(delfile) ~= "function" then return false, "file delete API unavailable" end
    if type(isfolder) ~= "function" or not isfolder(Library.CacheFolder) then return true, 0, 0 end
    local del, freed = 0, 0
    pcall(function()
        for _, p in ipairs(listfiles(Library.CacheFolder)) do
            if isMediaCacheFile(p:match("([^/\\]+)$") or "") then
                if type(readfile) == "function" then local ok, c = pcall(readfile, p) if ok and type(c) == "string" then freed += string.len(c) end end
                if pcall(delfile, p) then del += 1 end
            end
        end
    end)
    return true, del, freed
end
function Library:GetMediaCacheStats() return getMediaCacheStats() end
function Library:ClearMediaCache() return clearMediaCache() end

local function simpleHash(str) local h = 5381 for i = 1, string.len(str) do h = (h * 33 + string.byte(str, i)) % 2147483647 end return string.format("%08x", h) end
local crcTable
local function getCrcTable()
    if crcTable then return crcTable end
    crcTable = {}
    for index = 0, 255 do
        local c = index
        for _ = 1, 8 do if bit32.band(c, 1) == 1 then c = bit32.bxor(0xEDB88320, bit32.rshift(c, 1)) else c = bit32.rshift(c, 1) end end
        crcTable[index] = c
    end
    return crcTable
end
local function crc32(data) local tbl, crc, len = getCrcTable(), 0xFFFFFFFF, string.len(data) for i = 1, len do crc = bit32.bxor(tbl[bit32.band(bit32.bxor(crc, string.byte(data, i)), 0xFF)], bit32.rshift(crc, 8)) end return bit32.bxor(crc, 0xFFFFFFFF) end
local function adler32(data) local s1, s2, len = 1, 0, string.len(data) for i = 1, len do s1 = (s1 + string.byte(data, i)) % 65521 s2 = (s2 + s1) % 65521 end return s2 * 65536 + s1 end
local function encodePng(width, height, rawPixels)
    local sig = string.char(137, 80, 78, 71, 13, 10, 26, 10)
    local function mk(t, d) local b = t .. d return string.pack(">I4", string.len(d)) .. b .. string.pack(">I4", crc32(b)) end
    local ihdr = string.pack(">I4I4BBBBB", width, height, 8, 6, 0, 0, 0)
    local blocks, totalLen, offset = {string.char(0x78, 0x01)}, string.len(rawPixels), 1
    while offset <= totalLen do
        local ce = math.min(offset + 65534, totalLen)
        local sl = string.sub(rawPixels, offset, ce) local ln = string.len(sl)
        table.insert(blocks, string.pack("<BI2I2", ce >= totalLen and 1 or 0, ln, bit32.bxor(ln, 0xFFFF)))
        table.insert(blocks, sl) offset = ce + 1
    end
    table.insert(blocks, string.pack(">I4", adler32(rawPixels)))
    return sig .. mk("IHDR", ihdr) .. mk("IDAT", table.concat(blocks)) .. mk("IEND", "")
end
local function hash2D(ix, iy, seed) local v = math.sin(ix * 12.9898 + iy * 78.233 + seed * 37.719) * 43758.5453 return v - math.floor(v) end
local glassGrainAsset
local function getGlassNoiseTexture()
    if glassGrainAsset ~= nil then return glassGrainAsset or nil end
    if not canMakeCustomAssets() then glassGrainAsset = false return nil end
    local path, asset = Library.CacheFolder .. "/frost_grain_v3.png", nil
    pcall(function()
        ensureCacheFolder()
        if not isfile(path) then
            local size, rows, zb = 64, table.create(64, ""), string.char(0)
            for y = 0, size - 1 do
                local line = table.create(size + 1, "") line[1] = zb
                for x = 0, size - 1 do local n = hash2D(x, y, 251) local t = math.floor(214 + n * 41 + 0.5) line[x + 2] = string.char(t, t, t, math.floor((0.2 + n * 0.8) * 32 + 0.5)) end
                rows[y + 1] = table.concat(line)
            end
            writefile(path, encodePng(size, size, table.concat(rows)))
        end
        asset = getcustomasset(path)
    end)
    glassGrainAsset = asset or false return asset
end

local function readU16LE(data, pos) local a, b = string.byte(data, pos, pos + 1) if not a or not b then return 0 end return a + b * 256 end
local function decodeGifLzw(minCodeSize, compressed)
    local clearCode, eoiCode, codeSize = bit32.lshift(1, minCodeSize), bit32.lshift(1, minCodeSize) + 1, minCodeSize + 1
    local maxCode, nextCode = bit32.lshift(1, codeSize), clearCode + 2
    local dataLen, bytePos, bitBuf, bitCount = string.len(compressed), 1, 0, 0
    local prefix, suffix, firstByte, stack = table.create(4096, 0), table.create(4096, 0), table.create(4096, 0), table.create(4096, 0)
    local output, outIdx = {}, 0
    for i = 0, clearCode - 1 do prefix[i], suffix[i], firstByte[i] = -1, i, i end
    local function readCode()
        while bitCount < codeSize do
            if bytePos > dataLen then return nil end
            bitBuf = bit32.bor(bitBuf, bit32.lshift(string.byte(compressed, bytePos), bitCount))
            bitCount += 8 bytePos += 1
        end
        local c = bit32.band(bitBuf, bit32.lshift(1, codeSize) - 1)
        bitBuf = bit32.rshift(bitBuf, codeSize) bitCount -= codeSize return c
    end
    local prevCode = -1
    while true do
        local code = readCode() if not code or code == eoiCode then break end
        if code == clearCode then codeSize, maxCode, nextCode, prevCode = minCodeSize + 1, bit32.lshift(1, minCodeSize + 1), eoiCode + 1, -1 continue end
        if prevCode == -1 then outIdx += 1 output[outIdx] = suffix[code] or 0 prevCode = code continue end
        local top, cur = 0, code
        if code == nextCode then if nextCode >= 4096 then break end top += 1 stack[top] = firstByte[prevCode] or 0 cur = prevCode
        elseif code > nextCode then break end
        while cur >= 0 and top < 4096 do top += 1 stack[top] = suffix[cur] or 0 cur = prefix[cur] if not cur then break end end
        local first = stack[top] or 0
        for i = top, 1, -1 do outIdx += 1 output[outIdx] = stack[i] end
        if nextCode < 4096 then
            prefix[nextCode], suffix[nextCode], firstByte[nextCode] = prevCode, first, firstByte[prevCode] or first
            nextCode += 1 if nextCode >= maxCode and codeSize < 12 then codeSize += 1 maxCode = bit32.lshift(1, codeSize) end
        end
        prevCode = code
    end
    return output
end

local function decodeGifToFrames(rawData, cacheKey, isCancelled)
    local totalLen = string.len(rawData) if totalLen < 14 then return nil, "GIF data too short" end
    local sig = string.sub(rawData, 1, 6) if sig ~= "GIF87a" and sig ~= "GIF89a" then return nil, "Invalid GIF header" end
    local canvasW, canvasH = readU16LE(rawData, 7), readU16LE(rawData, 9)
    if canvasW <= 0 or canvasH <= 0 or canvasW > 4096 or canvasH > 4096 then return nil, "Invalid GIF dimensions" end
    local packed, pos, gct = string.byte(rawData, 11), 14, {}
    if bit32.band(packed, 0x80) ~= 0 then
        for i = 0, bit32.lshift(1, bit32.band(packed, 0x07) + 1) - 1 do local r, g, b = string.byte(rawData, pos, pos + 2) gct[i] = {r or 0, g or 0, b or 0} pos += 3 end
    end
    local scale = math.min(1, 360 / canvasW, 260 / canvasH)
    local outW, outH = math.max(1, math.floor(canvasW * scale + 0.5)), math.max(1, math.floor(canvasH * scale + 0.5))
    local xMap, yMap = table.create(outW, 0), table.create(outH, 0)
    for ox = 0, outW - 1 do xMap[ox + 1] = math.min(canvasW - 1, math.floor((ox + 0.5) / scale)) end
    for oy = 0, outH - 1 do yMap[oy + 1] = math.min(canvasH - 1, math.floor((oy + 0.5) / scale)) * canvasW end
    local pc = canvasW * canvasH
    local cR, cG, cB, cA = table.create(pc, 0), table.create(pc, 0), table.create(pc, 0), table.create(pc, 0)
    local frames, disp, dSec, tFlag, tIdx, zb, fi = {}, 0, 0.08, false, -1, string.char(0), 0
    local iSt, iSp = {0, 4, 2, 1}, {8, 8, 4, 2}
    local function readSB() local ch = {} while pos <= totalLen do local bs = string.byte(rawData, pos) pos += 1 if not bs or bs == 0 then break end table.insert(ch, string.sub(rawData, pos, pos + bs - 1)) pos += bs end return table.concat(ch) end
    while pos <= totalLen and fi < 60 do
        if isCancelled and isCancelled() then return nil, "Cancelled" end
        local intro = string.byte(rawData, pos) pos += 1
        if not intro or intro == 0x3B then break
        elseif intro == 0x21 then
            local el = string.byte(rawData, pos) pos += 1
            if el == 0xF9 then
                local bs = string.byte(rawData, pos) or 0 pos += 1
                if bs >= 4 then
                    local gp = string.byte(rawData, pos) or 0
                    disp, tFlag = bit32.band(bit32.rshift(gp, 2), 0x07), bit32.band(gp, 0x01) ~= 0
                    local dCs = readU16LE(rawData, pos + 1) dSec = dCs > 1 and (dCs / 100) or 0.08
                    tIdx = string.byte(rawData, pos + 3) or -1
                end
                pos += bs readSB()
            else readSB() end
        elseif intro == 0x2C then
            if pos + 8 > totalLen then break end
            local ix, iy, iw, ih, ip = readU16LE(rawData, pos), readU16LE(rawData, pos + 2), readU16LE(rawData, pos + 4), readU16LE(rawData, pos + 6), string.byte(rawData, pos + 8) or 0
            pos += 9
            local pal = gct
            if bit32.band(ip, 0x80) ~= 0 then pal = {} for i = 0, bit32.lshift(1, bit32.band(ip, 0x07) + 1) - 1 do local r, g, b = string.byte(rawData, pos, pos + 2) pal[i] = {r or 0, g or 0, b or 0} pos += 3 end end
            local interl, mcs = bit32.band(ip, 0x40) ~= 0, string.byte(rawData, pos) or 8 pos += 1
            local comp = readSB()
            if iw > 0 and ih > 0 and mcs >= 1 and mcs <= 11 then
                local pR, pG, pB, pA if disp == 3 then pR, pG, pB, pA = table.clone(cR), table.clone(cG), table.clone(cB), table.clone(cA) end
                local idxs, si = decodeGifLzw(mcs, comp), 1
                local function wRow(dy)
                    local cy = iy + dy if cy < 0 or cy >= canvasH then si += iw return end
                    local rb = cy * canvasW
                    for dx = 0, iw - 1 do local ci = idxs[si] si += 1 if ci ~= nil and not (tFlag and ci == tIdx) then local cx = ix + dx if cx >= 0 and cx < canvasW then local c = pal[ci] if c then local p = rb + cx + 1 cR[p], cG[p], cB[p], cA[p] = c[1], c[2], c[3], 255 end end end end
                end
                if interl then for pass = 1, 4 do local y = iSt[pass] while y < ih do wRow(y) y += iSp[pass] end end else for y = 0, ih - 1 do wRow(y) end end
                fi += 1
                local fp = Library.CacheFolder .. "/gif_" .. cacheKey .. "_" .. fi .. ".png"
                if not isfile(fp) then
                    local rows = table.create(outH, "")
                    for oy = 1, outH do local yb, ln = yMap[oy], table.create(outW + 1, "") ln[1] = zb for ox = 1, outW do local p = yb + xMap[ox] + 1 ln[ox + 1] = string.char(cR[p], cG[p], cB[p], cA[p]) end rows[oy] = table.concat(ln) end
                    writefile(fp, encodePng(outW, outH, table.concat(rows)))
                end
                local okA, asset = pcall(getcustomasset, fp)
                if okA and asset then table.insert(frames, {Asset = asset, Delay = dSec}) end
                if disp == 2 then
                    for dy = 0, ih - 1 do local cy = iy + dy if cy >= 0 and cy < canvasH then local rb = cy * canvasW for dx = 0, iw - 1 do local cx = ix + dx if cx >= 0 and cx < canvasW then local p = rb + cx + 1 cR[p], cG[p], cB[p], cA[p] = 0, 0, 0, 0 end end end end
                elseif disp == 3 and pR then cR, cG, cB, cA = pR, pG, pB, pA end
                disp, dSec, tFlag, tIdx = 0, 0.08, false, -1
                if fi % 2 == 0 then task.wait() end
            end
        end
    end
    if rawlen(frames) == 0 then return nil, "No GIF frames decoded" end
    return frames
end

local function fetchUrlBytes(url)
    local ok, data = pcall(function() return game:HttpGet(url) end)
    if ok and type(data) == "string" and string.len(data) > 16 then return data end
    local reqFn = request or http_request or (syn and syn.request) or (http and http.request)
    if type(reqFn) == "function" then
        local okR, res = pcall(reqFn, {Url = url, Method = "GET", Headers = {["User-Agent"] = "Mozilla/5.0"}})
        if okR and type(res) == "table" then local b = res.Body or res.body if type(b) == "string" and string.len(b) > 16 then return b end end
    end
    return nil, "Download failed"
end

local function detectImageFormat(bytes)
    if string.sub(bytes, 1, 6) == "GIF87a" or string.sub(bytes, 1, 6) == "GIF89a" then return "gif" end
    if string.sub(bytes, 1, 4) == string.char(137, 80, 78, 71) then return "png" end
    if string.sub(bytes, 1, 3) == string.char(255, 216, 255) then return "jpg" end
    if string.sub(bytes, 1, 4) == "RIFF" and string.sub(bytes, 9, 12) == "WEBP" then return "webp" end
    return nil
end

local function resolveBackgroundMedia(source, isCancelled)
    source = tostring(source or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if source == "" then return nil, "Empty URL or Asset ID" end
    if string.match(source, "^%d+$") then return {Kind = "Image", Asset = "rbxassetid://" .. source} end
    if source:find("^rbxassetid://") or source:find("^rbxasset://") then return {Kind = "Image", Asset = source} end
    if not canMakeCustomAssets() then return nil, "URL/GIF decoding needs writefile & getcustomasset" end
    if not source:find("^https?://") then
        if isfile(source) then
            local okR, data = pcall(readfile, source)
            if okR and type(data) == "string" then
                local fmt = detectImageFormat(data) ensureCacheFolder()
                if fmt == "gif" then local f, e = decodeGifToFrames(data, simpleHash(source), isCancelled) if f then return {Kind = "Gif", Frames = f} end return nil, e end
                local okA, a = pcall(getcustomasset, source) if okA and a then return {Kind = "Image", Asset = a} end
            end
        end
        return nil, "Enter a valid URL, GIF link, or Roblox asset ID"
    end
    local bytes, err = fetchUrlBytes(source) if not bytes then return nil, err end
    local fmt = detectImageFormat(bytes) if not fmt then return nil, "URL did not return a PNG, JPG, WebP, or GIF" end
    ensureCacheFolder()
    local key = simpleHash(source)
    if fmt == "gif" then local f, de = decodeGifToFrames(bytes, key, isCancelled) if not f then return nil, de end return {Kind = "Gif", Frames = f} end
    local fp = Library.CacheFolder .. "/bg_" .. key .. "." .. fmt
    if not pcall(writefile, fp, bytes) then return nil, "Could not cache background image" end
    local okA, asset = pcall(getcustomasset, fp) if not okA or not asset then return nil, "getcustomasset failed for image" end
    return {Kind = "Image", Asset = asset}
end

local function getIconCachePath() return Library.CacheFolder .. "/icons.lua" end
local function loadIconTable(src) local ok, res = pcall(function() return loadstring(src)() end) if ok and type(res) == "table" then return res end return nil, res end
local function getIconLibrary()
    if iconLibrary ~= nil then return iconLibrary end
    local result
    if canUseFiles() then local ok, cs = pcall(function() if isfile(getIconCachePath()) then return readfile(getIconCachePath()) end return nil end) if ok and type(cs) == "string" and string.len(cs) > 0 then result = loadIconTable(cs) end end
    if not result then
        local ok, src = pcall(function() return game:HttpGet(ICON_SOURCE_URL) end)
        local fail
        if ok and type(src) == "string" then result, fail = loadIconTable(src) if result and canUseFiles() then pcall(function() ensureCacheFolder() writefile(getIconCachePath(), src) end) end else fail = src end
        if not result then warn("[FrostGlass] lucide icons unavailable: " .. tostring(fail)) end
    end
    iconLibrary = result or false return iconLibrary
end
function Library:ClearIconCache() if type(isfile) == "function" and type(delfile) == "function" then pcall(function() if isfile(getIconCachePath()) then delfile(getIconCachePath()) end end) end iconLibrary = nil end

local FONT_SOURCES = {ValleySans = {Regular = "https://raw.githubusercontent.com/HelsinkiTypeStudio/valley-sans/main/fonts/ttf/ValleySans-Regular.ttf", Medium = "https://raw.githubusercontent.com/HelsinkiTypeStudio/valley-sans/main/fonts/ttf/ValleySans-Medium.ttf", SemiBold = "https://raw.githubusercontent.com/HelsinkiTypeStudio/valley-sans/main/fonts/ttf/ValleySans-SemiBold.ttf"}}
local FONT_WEIGHTS = {Regular = {400, Enum.FontWeight.Regular}, Medium = {500, Enum.FontWeight.Medium}, SemiBold = {600, Enum.FontWeight.SemiBold}, Bold = {700, Enum.FontWeight.Bold}}
local FONT_FAMILY = "rbxasset://fonts/families/BuilderSans.json"
Library.Fonts = {Regular = Font.new(FONT_FAMILY, Enum.FontWeight.Regular), Medium = Font.new(FONT_FAMILY, Enum.FontWeight.Medium), Bold = Font.new(FONT_FAMILY, Enum.FontWeight.SemiBold)}
local Fonts = Library.Fonts

function Library:LoadFont(options)
    options = normalizeOptions(options, {})
    if not canMakeCustomAssets() then return false end
    local fn, wt = options.Name or "CustomFont", options.Weights or FONT_SOURCES[options.Name or "CustomFont"]
    if type(wt) ~= "table" then return false end
    local fld = options.Folder or "FrostGlassFonts"
    pcall(function() if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(fld) then makefolder(fld) end end)
    local faces = {}
    for wn, url in pairs(wt) do
        local wi = FONT_WEIGHTS[wn]
        if wi then local p, av = fld .. "/" .. fn .. "-" .. wn .. ".ttf", true if not isfile(p) then av = pcall(function() writefile(p, game:HttpGet(url)) end) end if av then table.insert(faces, {name = wn, weight = wi[1], style = "normal", assetId = getcustomasset(p)}) end end
    end
    if rawlen(faces) == 0 then return false end
    local mp = fld .. "/" .. fn .. ".json"
    if not pcall(function() writefile(mp, HttpService:JSONEncode({name = fn, faces = faces})) end) then return false end
    local ma = getcustomasset(mp)
    local function pf(wn, fb) local wi = FONT_WEIGHTS[wn] if wi and wt[wn] then return Font.new(ma, wi[2]) end return fb end
    Fonts.Regular, Fonts.Medium, Fonts.Bold = pf("Regular", Fonts.Regular), pf("Medium", pf("Regular", Fonts.Medium)), pf("SemiBold", pf("Bold", Fonts.Bold))
    return true
end
function Library:PreloadIcons() return getIconLibrary() ~= false end

local function resolveIcon(icon)
    if typeof(icon) == "table" then return icon.Image, icon.RectOffset, icon.RectSize end
    if type(icon) ~= "string" then return nil end
    if icon:find("^rbxassetid://") or icon:find("^rbxasset://") or icon:find("^http") then return icon end
    local nm = ICON_ALIASES[icon:gsub("^lucide:", "")] or icon:gsub("^lucide:", "")
    local icons = getIconLibrary() if not icons then return nil end
    local entry = icons.Icons and icons.Icons[nm] or icons[nm]
    if type(entry) == "table" then
        local img = type(entry.Image) == "number" and ("rbxassetid://" .. tostring(entry.Image)) or entry.Image
        return icons.Spritesheets and icons.Spritesheets[tostring(img)] or img, entry.ImageRectPosition, entry.ImageRectSize
    elseif type(entry) == "string" then return entry end
    warn("[FrostGlass] unknown lucide icon: " .. nm) return nil
end

local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
Library.Touch = isTouch
local ROW_HEIGHT, ROW_HEIGHT_WITH_DESC, OPTION_HEIGHT, CHIP_HEIGHT = isTouch and 54 or 48, isTouch and 70 or 64, isTouch and 40 or 34, isTouch and 34 or 28
local CARD_RADIUS, CHIP_RADIUS, BODY_RADIUS, TASKBAR_HEIGHT = 13, 9, 20, 50

local tweenInfoCache = {}
local function tween(instance, properties, duration, easingStyle, easingDirection)
    duration = duration or 0.22
    if duration <= 0 then for p, v in pairs(properties) do instance[p] = v end return nil end
    easingStyle, easingDirection = easingStyle or Enum.EasingStyle.Exponential, easingDirection or Enum.EasingDirection.Out
    local byD = tweenInfoCache[duration] if not byD then byD = {} tweenInfoCache[duration] = byD end
    local byS = byD[easingStyle] if not byS then byS = {} byD[easingStyle] = byS end
    local info = byS[easingDirection] if not info then info = TweenInfo.new(duration, easingStyle, easingDirection) byS[easingDirection] = info end
    local t = TweenService:Create(instance, info, properties) t:Play() return t
end

local effectsEnabled, loopEntries, sparkleHolders, screenEffectsEnabled = true, {}, {}, true
Library.Effects, Library.ScreenEffects = true, true
function Library:SetScreenEffects(e) screenEffectsEnabled = e ~= false Library.ScreenEffects = screenEffectsEnabled for _, w in ipairs(Library.Windows) do w:_updateBackdrop() end end
function Library:SetCloudCursor(e) for _, w in ipairs(Library.Windows) do w:SetCloudCursor(e) end end
function Library:SetCollapseEnabled(e) for _, w in ipairs(Library.Windows) do w:SetCollapseEnabled(e) end end
function Library:SetCursorEverywhere(e) for _, w in ipairs(Library.Windows) do w:SetCursorEverywhere(e) end end
function Library:SetCursorStyle(s) for _, w in ipairs(Library.Windows) do w:SetCursorStyle(s) end end
function Library:SetEffects(e)
    e = e ~= false effectsEnabled, Library.Effects = e, e
    for _, sp in ipairs(sparkleHolders) do if sp.Parent then sp.Visible = e end end
    for _, w in ipairs(Library.Windows) do w:_syncLoops() if w._syncEffectSettings then w:_syncEffectSettings(e) end end
end
local function loopTween(inst, props, dur)
    local t = TweenService:Create(inst, TweenInfo.new(dur, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), props)
    table.insert(loopEntries, {Tween = t, Instance = inst, Active = effectsEnabled})
    if effectsEnabled then t:Play() end return t
end

Library.Sounds, Library.SoundsEnabled, Library.SoundVolume = {}, true, 0.44
function Library:SetSounds(m) Library.Sounds = type(m) == "table" and m or {} end
function Library:SetSoundEnabled(e) Library.SoundsEnabled = e ~= false end
function Library:SetSoundVolume(v) Library.SoundVolume = math.clamp(tonumber(v) or 0.44, 0, 1) end

local SOUND_RATE = 28000
local SOUND_SPECS = {
    Click = {{0, 0.055, 1180, 740, 0.42, 46, "nebula"}, {0, 0.04, 2360, 1680, 0.14, 62, "bell"}},
    ToggleOn = {{0, 0.14, 440, 444, 0.24, 13, "pad"}, {0.038, 0.22, 659, 663, 0.34, 9, "nebula"}, {0.072, 0.28, 988, 994, 0.22, 8, "bell"}},
    ToggleOff = {{0, 0.14, 659, 648, 0.28, 12, "nebula"}, {0.048, 0.2, 440, 430, 0.26, 10, "pad"}},
    Open = {{0, 0.56, 196, 198, 0.24, 4.5, "pad"}, {0.03, 0.54, 294, 296, 0.2, 4.8, "pad"}, {0.07, 0.5, 440, 443, 0.22, 5.2, "nebula"}, {0.11, 0.48, 659, 663, 0.2, 5.5, "bell"}, {0, 0.36, 0, 0, 0.16, 6, "air"}},
    Close = {{0, 0.28, 440, 428, 0.22, 7.5, "nebula"}, {0.05, 0.32, 294, 286, 0.2, 7, "pad"}, {0.09, 0.36, 196, 188, 0.22, 6.2, "pad"}},
    SettingsOpen = {{0, 0.48, 0, 0, 0.28, 4.5, "air"}, {0.02, 0.52, 262, 265, 0.22, 4.8, "pad"}, {0.07, 0.48, 392, 396, 0.24, 5, "nebula"}, {0.13, 0.5, 587, 592, 0.26, 5.2, "bell"}, {0.19, 0.44, 784, 790, 0.18, 6, "bell"}},
    SettingsClose = {{0, 0.34, 0, 0, 0.22, 6.5, "air"}, {0.02, 0.36, 587, 578, 0.2, 7, "bell"}, {0.08, 0.38, 392, 384, 0.22, 6.2, "nebula"}, {0.12, 0.4, 262, 254, 0.2, 5.8, "pad"}},
    Notify = {{0, 0.58, 988, 991, 0.28, 5, "bell"}, {0.045, 0.52, 1480, 1484, 0.22, 5.4, "nebula"}, {0, 0.44, 247, 248, 0.12, 6.2, "pad"}},
    Success = {{0, 0.24, 523, 525, 0.26, 8, "nebula"}, {0.06, 0.28, 659, 662, 0.26, 7.2, "nebula"}, {0.12, 0.48, 988, 993, 0.3, 5.2, "bell"}, {0.18, 0.46, 1319, 1324, 0.18, 5.5, "bell"}},
    Error = {{0, 0.16, 220, 206, 0.34, 11, "pad"}, {0.095, 0.24, 165, 152, 0.36, 9, "pad"}},
    Tab = {{0, 0.085, 880, 680, 0.22, 34, "nebula"}, {0.01, 0.075, 1760, 1420, 0.1, 42, "bell"}},
    Whoosh = {{0, 0.4, 0, 0, 0.3, 5, "air"}, {0.04, 0.28, 220, 330, 0.1, 8, "pad"}},
    Pop = {{0, 0.075, 480, 860, 0.28, 26, "nebula"}},
    Tick = {{0, 0.022, 1920, 1340, 0.24, 110, "bell"}},
    Poof = {{0, 0.28, 0, 0, 0.24, 7.5, "air"}, {0.02, 0.18, 659, 988, 0.12, 14, "bell"}},
    PopUp = {{0, 0.09, 523, 740, 0.24, 22, "nebula"}, {0.04, 0.12, 988, 1080, 0.16, 20, "bell"}},
    PopDown = {{0, 0.09, 740, 500, 0.24, 22, "nebula"}, {0.04, 0.12, 440, 380, 0.16, 22, "pad"}}
}
local SOUND_ECHO = {Open = 0.34, Close = 0.24, SettingsOpen = 0.38, SettingsClose = 0.28, Notify = 0.34, Success = 0.32, ToggleOn = 0.2, ToggleOff = 0.14, Whoosh = 0.26, PopUp = 0.16, PopDown = 0.16}
local SOUND_GAIN = {Click = 0.52, Tab = 0.44, Whoosh = 0.58, SettingsOpen = 0.72, SettingsClose = 0.62, Notify = 0.8, Pop = 0.38, Tick = 0.28, Poof = 0.48, PopUp = 0.48, PopDown = 0.44}
local SOUND_STEADY = {Open = true, Close = true, SettingsOpen = true, SettingsClose = true, Notify = true, Success = true, Error = true}

local function synthesizeWav(notes, echoAmount)
    local td = 0.05 for _, n in ipairs(notes) do td = math.max(td, n[1] + n[2] + 0.05) end if echoAmount then td += 0.32 end
    local sc = math.floor(td * SOUND_RATE) local samples = table.create(sc, 0)
    for _, n in ipairs(notes) do
        local st, dur, sf, ef, amp, dec, kind = n[1], n[2], n[3], n[4], n[5], n[6], n[7] or "nebula"
        local f, l, lp, bp = math.floor(st * SOUND_RATE) + 1, math.min(sc, math.floor((st + dur) * SOUND_RATE) + 1), 0, 0
        for i = f, l do
            local t = (i - f) / SOUND_RATE
            local att = (kind == "air" or kind == "pad") and math.min(1, t / math.min(0.08, dur * 0.3)) or math.min(1, t / 0.005)
            local env = att * math.min(1, (dur - t) / math.min(0.04, dur * 0.4)) * math.exp(-t * dec)
            local val
            if kind == "air" then local sw = 0.028 + 0.11 * math.sin(math.min(1, t / math.max(dur, 0.01)) * math.pi) lp += ((math.random() * 2 - 1) - lp) * sw bp += (lp - bp) * (sw * 0.65) val = (lp - bp) * 2.4
            else
                local ph = 2 * math.pi * (sf * t + (ef - sf) * t * t / (2 * math.max(dur, 0.001)))
                if kind == "pad" then val = 0.45 * math.sin(ph) + 0.32 * math.sin(ph * 1.004) + 0.28 * math.sin(ph * 0.996) + 0.14 * math.sin(ph * 0.5)
                elseif kind == "bell" then val = 0.6 * math.sin(ph) + 0.28 * math.sin(ph * 2.003) * math.exp(-t * dec * 1.3) + 0.18 * math.sin(ph * 3.007) * math.exp(-t * dec * 2.1) + 0.09 * math.sin(ph * 4.98) * math.exp(-t * dec * 3.0)
                else val = 0.52 * math.sin(ph) + 0.28 * math.sin(ph * 1.0035) + 0.22 * math.sin(ph * 0.9965) + 0.18 * math.sin(ph * 2.002) * math.exp(-t * dec * 1.5) end
            end
            samples[i] += val * env * amp
        end
    end
    local sm = 0 for i = 1, sc do sm += (samples[i] - sm) * 0.56 samples[i] = sm end
    if echoAmount then for _, tap in ipairs({{math.floor(0.058 * SOUND_RATE), echoAmount}, {math.floor(0.118 * SOUND_RATE), echoAmount * 0.54}, {math.floor(0.196 * SOUND_RATE), echoAmount * 0.28}}) do local d, g = tap[1], tap[2] for i = d + 1, sc do samples[i] += samples[i - d] * g end end end
    local pk = 0.0001 for i = 1, sc do pk = math.max(pk, math.abs(samples[i])) end
    local scale, ch = 0.86 / pk, table.create(sc, "")
    for i = 1, sc do local s = samples[i] * scale ch[i] = string.pack("<h", math.floor(math.clamp(s / (1 + math.abs(s) * 0.22), -1, 1) * 32767)) end
    local d = table.concat(ch)
    return string.pack("<c4I4c4c4I4I2I2I4I4I2I2c4I4", "RIFF", 36 + string.len(d), "WAVE", "fmt ", 16, 1, 1, SOUND_RATE, SOUND_RATE * 2, 2, 16, "data", string.len(d)) .. d
end

Library.SynthesizeSound = function(_, k) return SOUND_SPECS[k] and synthesizeWav(SOUND_SPECS[k], SOUND_ECHO[k]) or nil end
local soundAssets = {}
local function getSynthSound(k)
    local cached = soundAssets[k] if cached ~= nil then return cached or nil end
    local spec = SOUND_SPECS[k] if not spec or not canMakeCustomAssets() then soundAssets[k] = false return nil end
    local p, a = Library.CacheFolder .. "/sfx_" .. string.lower(k) .. "_v4.wav", nil
    pcall(function() ensureCacheFolder() if not isfile(p) then writefile(p, synthesizeWav(spec, SOUND_ECHO[k])) end a = getcustomasset(p) end)
    soundAssets[k] = a or false return a
end
function Library:PreloadSounds() task.spawn(function() for k in pairs(SOUND_SPECS) do getSynthSound(k) task.wait() end end) end
local function playSound(k, sp)
    if not Library.SoundsEnabled then return end
    local id = Library.Sounds[k] if id == nil and (k == "ToggleOn" or k == "ToggleOff") then id = Library.Sounds.Toggle end
    id = id or getSynthSound(k) if type(id) ~= "string" or id == "" then return end
    pcall(function() local s = Instance.new("Sound") s.SoundId, s.Volume, s.PlaybackSpeed, s.Parent = id, Library.SoundVolume * (SOUND_GAIN[k] or 1), (sp or 1) * (SOUND_STEADY[k] and 1 or 1 + (math.random() - 0.5) * 0.05), game:GetService("SoundService") s:Play() task.delay(3, function() s:Destroy() end) end)
end

local lastControlPress = -1
local function create(cn, props, children)
    local inst = Instance.new(cn)
    for p, v in pairs(props) do if p ~= "Parent" then inst[p] = v end end
    if children then for _, c in ipairs(children) do c.Parent = inst end end
    if props.Parent then inst.Parent = props.Parent end
    if cn == "TextButton" or cn == "ImageButton" or cn == "TextBox" then
        inst.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then lastControlPress = os.clock() end end)
    end
    return inst
end
local function attachPressFeedback(btn)
    local ps = btn:FindFirstChild("PressScale") or create("UIScale", {Name = "PressScale", Scale = 1, Parent = btn})
    btn.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then tween(ps, {Scale = 0.985}, 0.08, Enum.EasingStyle.Quad) end end)
    btn.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then tween(ps, {Scale = 1}, 0.24, Enum.EasingStyle.Exponential) end end)
    btn.MouseLeave:Connect(function() tween(ps, {Scale = 1}, 0.22, Enum.EasingStyle.Exponential) end)
end
local function addCorner(p, r) return create("UICorner", {CornerRadius = r or UDim.new(0, CARD_RADIUS), Parent = p}) end
local function addStroke(p, c, t, th) return create("UIStroke", {Color = c or Theme.Stroke, Transparency = t or 0, Thickness = th or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = p}) end
local function addFresnelGradient(st, rot, ta, ba)
    return create("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Theme.GlassEdgeTop), ColorSequenceKeypoint.new(0.3, Theme.GlassTint), ColorSequenceKeypoint.new(0.65, Theme.GlassEdgeBottom), ColorSequenceKeypoint.new(1, Theme.GlassEdgeTop)}), Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, ta or 0.04), NumberSequenceKeypoint.new(0.42, ba or 0.54), NumberSequenceKeypoint.new(0.76, 0.34), NumberSequenceKeypoint.new(1, ta or 0.08)}), Rotation = rot or 42, Parent = st})
end
local function addPadding(p, l, r, t, b) return create("UIPadding", {PaddingLeft = UDim.new(0, l or 0), PaddingRight = UDim.new(0, r or 0), PaddingTop = UDim.new(0, t or 0), PaddingBottom = UDim.new(0, b or 0), Parent = p}) end
local function addGradient(p, tc, bc, rot) return create("UIGradient", {Color = ColorSequence.new(tc, bc), Rotation = rot or 90, Parent = p}) end
local function createLabel(props)
    local m = {BackgroundTransparency = 1, TextColor3 = Theme.Text, TextSize = 14, FontFace = Fonts.Medium, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd}
    for p, v in pairs(props) do m[p] = v end return create("TextLabel", m)
end
local function createShadow(p, sp, tr, z) return create("ImageLabel", {Position = UDim2.fromOffset(-sp, -sp), Size = UDim2.new(1, sp * 2, 1, sp * 2), BackgroundTransparency = 1, Image = Assets.Shadow, ImageColor3 = Theme.Shadow, ImageTransparency = tr, ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(49, 49, 450, 450), ZIndex = z or 0, Parent = p}) end
local function createGlassGrain(p, tr, z) local ga = getGlassNoiseTexture() if not ga then return nil end return create("ImageLabel", {Name = "GlassGrain", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = ga, ImageTransparency = tr or 0.92, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(64, 64), ZIndex = z or 0, Parent = p}) end
local function createGlassTopEdge(p, z, a)
    local e = create("Frame", {Name = "GlassTopEdge", Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = a or 0.14, BorderSizePixel = 0, ClipsDescendants = true, ZIndex = z or 2, Parent = p})
    create("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.22, 0), NumberSequenceKeypoint.new(0.78, 0.08), NumberSequenceKeypoint.new(1, 1)}), Parent = e}) return e
end
local function createGlassSheenBand(p, z)
    local b = create("Frame", {Name = "TopSheen", Size = UDim2.new(1, 0, 0.38, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.72, BorderSizePixel = 0, ZIndex = z or 0, Parent = p})
    create("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.45, 0.62), NumberSequenceKeypoint.new(1, 1)}), Rotation = 90, Parent = b}) return b
end

local PASTELS = {
    {Fill = rgb(236, 236, 240), Mid = rgb(166, 166, 174), Ink = rgb(26, 26, 30)},
    {Fill = rgb(228, 228, 232), Mid = rgb(146, 146, 154), Ink = rgb(22, 22, 26)},
    {Fill = rgb(242, 242, 244), Mid = rgb(180, 180, 188), Ink = rgb(36, 36, 42)},
    {Fill = rgb(236, 232, 234), Mid = rgb(168, 154, 158), Ink = rgb(48, 30, 36)},
    {Fill = rgb(232, 232, 236), Mid = rgb(154, 154, 162), Ink = rgb(28, 28, 34)}
}
local function pastelAt(i) return PASTELS[(i - 1) % rawlen(PASTELS) + 1] end

local function createGlassBackdropBase(parent, zIndex, opacityScale)
    opacityScale = opacityScale or 1
    local layer = create("Frame", {Name = "GlassBase", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = zIndex or -1, Parent = parent})
    local gradient = create("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Theme.SkyTop), ColorSequenceKeypoint.new(0.5, Theme.SkyMiddle), ColorSequenceKeypoint.new(1, Theme.SkyBottom)}), Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, math.clamp(0.4 * opacityScale, 0, 0.96)), NumberSequenceKeypoint.new(0.52, math.clamp(0.6 * opacityScale, 0, 0.96)), NumberSequenceKeypoint.new(1, math.clamp(0.48 * opacityScale, 0, 0.96))}), Rotation = 128, Parent = layer})
    return layer, gradient
end

local function createLightMote(parent, pos, size, color, delay)
    local h = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(size * 2.4, size * 2.4), BackgroundTransparency = 1, ZIndex = 0, Visible = effectsEnabled, Parent = parent})
    table.insert(sparkleHolders, h)
    create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = Assets.Glow, ImageColor3 = color, ImageTransparency = 0.68, ZIndex = 0, Parent = h})
    local p = create("UIScale", {Scale = 0.68, Parent = h})
    task.delay(delay or 0, function() if h:IsDescendantOf(game) then loopTween(p, {Scale = 1.18}, 3.2 + (delay or 0) % 1.4) end end)
    return h
end
local function burstSparks(parent, color)
    for i = 1, 6 do
        local a = i / 6 * math.pi * 2
        local g = create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(8, 8), BackgroundTransparency = 1, Image = Assets.Glow, ImageColor3 = color, ImageTransparency = 0.25, ZIndex = 6, Parent = parent})
        tween(g, {Position = UDim2.new(0.5, math.cos(a) * 20, 0.5, math.sin(a) * 14), Size = UDim2.fromOffset(2, 2), ImageTransparency = 1}, 0.5, Enum.EasingStyle.Exponential)
        task.delay(0.55, function() g:Destroy() end)
    end
end
local function applyIcon(img, icon) local i, ro, rs = resolveIcon(icon) if not i then return end img.Image, img.ImageRectOffset, img.ImageRectSize = i, ro or Vector2.zero, rs or Vector2.zero end
local function getGuiParent()
    local h pcall(function() if typeof(gethui) == "function" then h = gethui() end end)
    if typeof(h) == "Instance" then return h end
    local cg pcall(function() cg = game:GetService("CoreGui") local p = Instance.new("Folder") p.Parent = cg p:Destroy() end)
    return cg or LocalPlayer:WaitForChild("PlayerGui")
end

local pointerOffset, calibratedOffset, calibrating, lastInsetTime, cachedInset = Vector2.zero, nil, false, nil, Vector2.zero
Library.PointerCalibration = nil
function Library:SetPointerOffset(x, y) pointerOffset = Vector2.new(x or 0, y or 0) end
local function getPointerPosition()
    local raw = UserInputService:GetMouseLocation()
    if calibratedOffset then return raw + calibratedOffset + pointerOffset end
    local n = time() if lastInsetTime ~= n then lastInsetTime, cachedInset = n, GuiService:GetGuiInset() end
    return raw - cachedInset + pointerOffset
end
local function startPointerCalibration(gui)
    if calibratedOffset ~= nil or calibrating or isTouch then return end
    local inset = GuiService:GetGuiInset()
    if math.abs(inset.X) + math.abs(inset.Y) < 2 then calibratedOffset, Library.PointerCalibration = Vector2.zero, Vector2.zero return end
    calibrating = true
    local cands, ps, votes, probes = {Vector2.zero, Vector2.new(-inset.X, -inset.Y), Vector2.new(inset.X, inset.Y)}, math.max(math.floor(math.max(math.abs(inset.X), math.abs(inset.Y)) * 0.6), 8), {}, {}
    for i = 1, rawlen(cands) do votes[i] = 0 local pr = create("Frame", {Name = "PointerProbe", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(ps, ps), BackgroundTransparency = 1, ZIndex = 500, Parent = gui}) local function v() votes[i] += 1 end pr.MouseMoved:Connect(v) pr.MouseEnter:Connect(v) probes[i] = pr end
    local st, conn = os.clock(), nil
    local function fin(r) conn:Disconnect() for _, p in ipairs(probes) do p:Destroy() end calibrating = false if r then calibratedOffset, Library.PointerCalibration = cands[r], cands[r] end end
    conn = RunService.RenderStepped:Connect(function()
        if not gui.Parent then fin(nil) return end
        local raw, o = UserInputService:GetMouseLocation(), gui.AbsolutePosition
        for i, c in ipairs(cands) do probes[i].Position = UDim2.fromOffset(raw.X + c.X - o.X, raw.Y + c.Y - o.Y) end
        local b, bv, sv = nil, 0, 0 for i, ct in ipairs(votes) do if ct > bv then sv = bv b, bv = i, ct elseif ct > sv then sv = ct end end
        if b and bv >= 6 and bv >= sv * 2 + 2 then fin(b) elseif os.clock() - st > 120 then fin(nil) end
    end)
end
function Library:RecalibratePointer() calibratedOffset, Library.PointerCalibration = nil, nil local w = Library.Windows[rawlen(Library.Windows)] if w then startPointerCalibration(w.Gui) end end

local function isPointerPress(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
local function isPointerMove(i) return i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch end
local function createIcon(p, ic, col, pos)
    local h = create("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = pos, Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, Parent = p})
    local im = create("ImageLabel", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ImageColor3 = col, ScaleType = Enum.ScaleType.Fit, Parent = h})
    applyIcon(im, ic) return h, im
end
local function createCaret(p, col, sz, z, down)
    local h = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(sz, sz), Rotation = down and 180 or 0, BackgroundTransparency = 1, ZIndex = z or 1, Parent = p})
    local al, at, arms = sz * 0.62, math.max(sz * 0.17, 2), {}
    local r, ay = al * 0.3535, sz * 0.3
    for _, s in ipairs({-1, 1}) do local arm = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(sz / 2 + s * r, ay + r + at * 0.2), Size = UDim2.fromOffset(al, at), Rotation = s * 45, BackgroundColor3 = col, BorderSizePixel = 0, ZIndex = z or 1, Parent = h}) addCorner(arm, UDim.new(1, 0)) table.insert(arms, arm) end
    local c = {Holder = h} function c:SetColor(nc, d) for _, a in ipairs(arms) do tween(a, {BackgroundColor3 = nc}, d or 0.15) end end return c
end
local function createChevron(p, ax, ox)
    local h = create("Frame", {AnchorPoint = Vector2.new(ax, 0.5), Position = UDim2.new(ax, ox, 0.5, 0), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Parent = p})
    local ch, im = {}, create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, ImageColor3 = Theme.Muted, ScaleType = Enum.ScaleType.Fit, Parent = h})
    applyIcon(im, "chevron-down")
    if im.Image ~= "" then function ch:Set(o) tween(im, {Rotation = o and 180 or 0, ImageColor3 = o and Theme.Accent or Theme.Muted}, 0.32, Enum.EasingStyle.Exponential) end return ch end
    im:Destroy()
    local cG = createLabel({AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), Text = "›", TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Theme.Muted, Rotation = 90, Parent = h})
    local oG = createLabel({AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), Text = "›", TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Theme.Muted, TextTransparency = 1, Rotation = 270, Parent = h})
    function ch:Set(o) tween(cG, {TextTransparency = o and 1 or 0}, 0.2) tween(oG, {TextTransparency = o and 0 or 1, TextColor3 = o and Theme.Accent or Theme.Muted}, 0.2) end return ch
end
local ripplePool = {}
local function spawnRipple(tgt, col, win)
    local ptr, diam, r = win and win:GetFacePointer() or getPointerPosition(), math.max(tgt.AbsoluteSize.X, tgt.AbsoluteSize.Y) * 2.2, table.remove(ripplePool)
    if not r then r = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0}) addCorner(r, UDim.new(1, 0)) end
    r.BackgroundColor3, r.Position, r.Size, r.BackgroundTransparency, r.ZIndex, r.Parent = col or Theme.Accent, UDim2.fromOffset(ptr.X - tgt.AbsolutePosition.X, ptr.Y - tgt.AbsolutePosition.Y), UDim2.fromOffset(0, 0), 0.8, tgt.ZIndex + 1, tgt
    tween(r, {Size = UDim2.fromOffset(diam, diam), BackgroundTransparency = 1}, 0.54, Enum.EasingStyle.Exponential)
    task.delay(0.56, function() if r.Parent ~= tgt then return end r.Parent = nil if rawlen(ripplePool) < 4 then table.insert(ripplePool, r) else r:Destroy() end end)
end
local function flashStroke(st) if not st then return end tween(st, {Color = Theme.Accent, Transparency = 0.14}, 0.08) task.delay(0.12, function() tween(st, {Color = Theme.Stroke, Transparency = 0.18}, 0.34) end) end
local function bindHoverStroke(t, st) bindHover(t, function() tween(st, {Color = Theme.StrokeHover, Transparency = 0.08}, 0.14) end, function() tween(st, {Color = Theme.Stroke, Transparency = 0.18}, 0.26) end) end

local KEY_DISPLAY_NAMES = {[Enum.KeyCode.LeftControl] = "LCtrl", [Enum.KeyCode.RightControl] = "RCtrl", [Enum.KeyCode.LeftShift] = "LShift", [Enum.KeyCode.RightShift] = "RShift", [Enum.KeyCode.LeftAlt] = "LAlt", [Enum.KeyCode.RightAlt] = "RAlt", [Enum.KeyCode.Return] = "Enter", [Enum.KeyCode.Escape] = "Esc", [Enum.KeyCode.Backspace] = "Backspace"}
local function getKeyName(k) if k == nil then return "None" end return KEY_DISPLAY_NAMES[k] or k.Name end
local function parseKeyCode(v) if typeof(v) == "EnumItem" then return v end if type(v) ~= "string" or v == "" or v == "None" then return nil end local ok, kc = pcall(function() return Enum.KeyCode[v] end) return ok and kc or nil end
local function safeCall(cb, ...) if type(cb) ~= "function" then return end local ok, e = pcall(cb, ...) if not ok then warn("[FrostGlass] callback error: " .. tostring(e)) end end

local function createValueSnapper(mn, mx, st)
    if mx < mn then mn, mx = mx, mn end if not st or st <= 0 then st = 1 end
    local d = 0 while d < 6 do if math.abs(st * 10 ^ d - math.floor(st * 10 ^ d + 0.5)) < 0.000000001 then break end d += 1 end
    local f = "%." .. d .. "f"
    return {snap = function(v) v = math.floor(v / st + 0.5) * st return math.clamp(tonumber(string.format(f, v)) or v, mn, mx) end, format = function(v) return string.format(f, v) end}
end

local function createElementFrame(tab, cn, h, plain)
    local w = tab.Window
    local ug = w and w.LiquidGlass ~= false
    local ba = ug and math.clamp((w.GlassOpacity or 0.34) + 0.08, 0.08, 0.68) or (w and w.HasCustomBg and 0.28 or 0)
    local props = {Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = plain and Theme.Card or Color3.new(1, 1, 1), BackgroundTransparency = plain and 0 or ba, BorderSizePixel = 0, LayoutOrder = tab:_nextOrder(), Parent = tab.List}
    if cn == "TextButton" then props.AutoButtonColor, props.Text = false, "" end
    local fr = create(cn, props) fr:SetAttribute("NoDrag", true) addCorner(fr)
    if not plain then addGradient(fr, Theme.Card, Theme.CardShade, 90) end
    local st = addStroke(fr, Theme.Stroke, plain and 0 or 0.18)
    if not plain then local e = createGlassTopEdge(fr, 1, ug and 0.16 or 1) if w and w._glassCards then table.insert(w._glassCards, {Frame = fr, Stroke = st, Edge = e}) end end
    return fr, st
end
local function createTitleLabels(p, t, d, rw)
    if d then local top = (ROW_HEIGHT_WITH_DESC - 38) / 2 return createLabel({Name = "Title", Position = UDim2.fromOffset(14, top), Size = UDim2.new(1, -(14 + rw), 0, 18), Text = t, Parent = p}), createLabel({Name = "Desc", Position = UDim2.fromOffset(14, top + 20), Size = UDim2.new(1, -(14 + rw), 0, 17), Text = d, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = p}) end
    return createLabel({Name = "Title", Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -(14 + rw), 1, 0), Text = t, Parent = p}), nil
end
local function beginElement(tab, opts, al, cn, rw, dt)
    opts = normalizeOptions(opts, al)
    local h = opts.Desc and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT
    local fr, st = createElementFrame(tab, cn or "Frame", h) bindHoverStroke(fr, st)
    local tl, dl if rw then tl, dl = createTitleLabels(fr, opts.Name or dt, opts.Desc, rw) end
    return opts, fr, st, h, tl, dl
end
local function resizeTitleLabels(tl, dl, rw)
    if tl then tl.Size = UDim2.new(1, -(14 + rw), tl.Size.Y.Scale, tl.Size.Y.Offset) end
    if dl then dl.Size = UDim2.new(1, -(14 + rw), 0, dl.Size.Y.Offset) end
end

attachElementMethods = function(api, frame, options)
    local function fc(n) return frame:FindFirstChild(n, true) end
    if api.SetTitle == nil then function api:SetTitle(t) local l = fc("Title") if l then l.Text = tostring(t) end if api._hudEntry then api._hudEntry.Name = tostring(t) if api._window then api._window:RefreshFeatureHUD() end end end end
    if api.SetDesc == nil then function api:SetDesc(t) local l = fc("Desc") if l then l.Text = tostring(t) end end end
    api.Visible = true function api:SetVisible(v) api.Visible = v ~= false frame.Visible = api.Visible end
    api.Locked = false local lo, ll
    function api:SetLocked(lk, rsn)
        api.Locked = lk == true if api.Locked and type(api.SetOpen) == "function" then api:SetOpen(false) end
        if not lo then
            if not api.Locked then return end
            lo = create("TextButton", {Name = "Lock", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Background, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 20, Parent = frame}) addCorner(lo)
            local ch = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(0, CHIP_HEIGHT), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Card, BackgroundTransparency = 0.2, BorderSizePixel = 0, ZIndex = 21, Parent = lo})
            addCorner(ch, UDim.new(0, CHIP_RADIUS)) addStroke(ch, Color3.new(1, 1, 1), 0.35) addPadding(ch, 8, 10)
            create("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = ch})
            applyIcon(create("ImageLabel", {Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1, ImageColor3 = Theme.Muted, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1, ZIndex = 22, Parent = ch}), "lock")
            ll = createLabel({Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, TextSize = 12, TextColor3 = Theme.Muted, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2, ZIndex = 22, Parent = ch})
        end
        ll.Text, lo.Visible, lo.BackgroundTransparency = rsn or "Locked", api.Locked, api.Locked and 0.35 or 1
    end
    if options.Locked then api:SetLocked(true, options.LockedReason) end
    if options.Visible == false then api:SetVisible(false) end
end

local Tab = {} Tab.__index = Tab
function Tab:_nextOrder() self._order += 1 return self._order end
local function createSectionChip(h, t, i, w)
    local p = pastelAt(i)
    local ch = create("Frame", {Position = UDim2.fromOffset(2, 4), Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = p.Fill, BackgroundTransparency = 0.25, BorderSizePixel = 0, Parent = h})
    addCorner(ch, UDim.new(0, 6)) addStroke(ch, Color3.new(1, 1, 1), 0.35, 1) addPadding(ch, 9, 9)
    local lbl = createLabel({Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = string.upper(t), TextSize = 10, FontFace = Fonts.Bold, TextColor3 = p.Ink, TextTruncate = Enum.TextTruncate.None, Parent = ch})
    local ln = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0, 14), Size = UDim2.new(1, -60, 0, 1), BackgroundColor3 = p.Mid, BackgroundTransparency = 0.58, BorderSizePixel = 0, Parent = h})
    local function ul() ln.Size = UDim2.new(1, -(ch.AbsoluteSize.X / (w._in3D and 1 or math.max(w.Scale.Scale, 0.01)) + 12), 0, 1) end
    ch:GetPropertyChangedSignal("AbsoluteSize"):Connect(ul) task.defer(ul) return lbl
end
function Tab:Section(t) if type(t) == "table" then t = t.Name or t.Title or "" end local h = create("Frame", {Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = self:_nextOrder(), Parent = self.List}) self._sectionCount = (self._sectionCount or 0) + 1 local l = createSectionChip(h, tostring(t), self._sectionCount, self.Window) return registerElement(self, {}, {Set = function(_, x) l.Text = string.upper(x) end}, h, "Section") end
function Tab:Divider() return registerElement(self, {}, {}, create("Frame", {Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Theme.Stroke, BackgroundTransparency = 0.3, BorderSizePixel = 0, LayoutOrder = self:_nextOrder(), Parent = self.List}), "Divider") end
function Tab:Label(o)
    o = normalizeOptions(o, {Name = "Text", Title = "Text"})
    local l = createLabel({Size = UDim2.new(1, 0, 0, 18), Text = o.Text or "", TextSize = 13, FontFace = Fonts.Regular, TextColor3 = o.Color or Theme.Muted, LayoutOrder = self:_nextOrder(), Parent = self.List}) addPadding(l, 2)
    local api = {Set = function(_, x) l.Text = tostring(x) end, Get = function() return l.Text end}
    if type(o.Update) == "function" then local rt, run = math.max(tonumber(o.UpdateRate) or 1, 0.05), true api._listeners = api._listeners or {} table.insert(api._listeners, function() run = false end) task.spawn(function() while run and l.Parent do local ok, v = pcall(o.Update) if ok and v ~= nil then l.Text = tostring(v) end task.wait(rt) end end) function api:SetUpdateRate(nr) rt = math.max(tonumber(nr) or rt, 0.05) end end
    return registerElement(self, o, api, l, "Label")
end
function Tab:Paragraph(o)
    o = normalizeOptions(o, {Title = "Name"}) local fr = createElementFrame(self, "Frame", 0) fr.AutomaticSize = Enum.AutomaticSize.Y addPadding(fr, 14, 14, 11, 12)
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = fr})
    createLabel({Name = "Title", Size = UDim2.new(1, 0, 0, 14), Text = o.Name or "", LayoutOrder = 1, Parent = fr})
    local c = createLabel({Name = "Content", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = o.Content or "", TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = 2, Parent = fr})
    return registerElement(self, o, {Set = function(_, x) c.Text = tostring(x) end, Get = function() return c.Text end}, fr, "Paragraph")
end

local BUTTON_STYLE_COLORS = {Primary = Theme.Accent, Danger = Theme.Error}
function Tab:Button(o)
    o = normalizeOptions(o, {Title = "Name", Description = "Desc"})
    local sc = BUTTON_STYLE_COLORS[o.Style] local isS = sc ~= nil
    local b, st = createElementFrame(self, "TextButton", o.Desc and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT, isS) b.ClipsDescendants = true attachPressFeedback(b)
    local sh = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(-0.25, 0, 0.5, 0), Size = UDim2.new(0, 40, 2.4, 0), Rotation = 18, BackgroundColor3 = isS and Color3.new(1, 1, 1) or Theme.Accent, BackgroundTransparency = isS and 0.78 or 0.92, BorderSizePixel = 0, ZIndex = 0, Parent = b})
    if isS then b.BackgroundColor3, b.BackgroundTransparency = Color3.new(1, 1, 1), 0.06 addGradient(b, sc:Lerp(Color3.new(1, 1, 1), 0.16), sc, 90) st.Color, st.Transparency = Color3.new(1, 1, 1), 0.5 createGlassTopEdge(b, 1, 0.28) end
    bindHover(b, function() if isS then tween(b, {BackgroundTransparency = 0}, 0.14) tween(st, {Transparency = 0.2}, 0.14) else tween(st, {Color = Theme.StrokeHover, Transparency = 0.08}, 0.14) end if effectsEnabled then sh.Position = UDim2.new(-0.25, 0, 0.5, 0) tween(sh, {Position = UDim2.new(1.25, 0, 0.5, 0)}, 0.68, Enum.EasingStyle.Exponential) end end, function() if isS then tween(b, {BackgroundTransparency = 0.06}, 0.26) tween(st, {Transparency = 0.5}, 0.26) else tween(st, {Color = Theme.Stroke, Transparency = 0.18}, 0.26) end end)
    local is = 0 if o.Icon then createIcon(b, o.Icon, isS and Theme.OnAccent or Theme.Accent, UDim2.new(0, 14, 0.5, 0)) is = 26 end
    local tl = createTitleLabels(b, o.Name or "Button", o.Desc, 30)
    for _, c in ipairs(b:GetChildren()) do if c:IsA("TextLabel") then if is > 0 then c.Position += UDim2.fromOffset(is, 0) c.Size -= UDim2.fromOffset(is, 0) end if isS then c.TextColor3 = Theme.OnAccent end end end
    createIcon(b, "chevron-right", isS and Theme.OnAccent or Theme.Muted, UDim2.new(1, -30, 0.5, 0))
    bindClick(b, function() playSound("Click") spawnRipple(b, isS and Theme.OnAccent or Theme.Accent, self.Window) safeCall(o.Callback) end)
    local api = {} function api:SetText(t) tl.Text = tostring(t) end api.SetTitle = api.SetText
    return registerElement(self, o, api, b, "Button")
end

function Tab:Toggle(o)
    local fr, st o, fr, st = beginElement(self, o, {Title = "Name", Description = "Desc", CurrentValue = "Default", Value = "Default"}, "TextButton", 56, "Toggle")
    attachPressFeedback(fr)
    local tw, ks = isTouch and 44 or 38, isTouch and 18 or 14
    local tr = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(tw, isTouch and 24 or 20), BackgroundColor3 = Theme.Track, BackgroundTransparency = 0.2, BorderSizePixel = 0, Active = false, Parent = fr})
    addCorner(tr, UDim.new(1, 0)) addStroke(tr, Color3.new(1, 1, 1), 0.35)
    local kn = create("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(ks, ks), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Active = false, Parent = tr})
    addCorner(kn, UDim.new(1, 0))
    local gl = create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 20, 1, 20), BackgroundTransparency = 1, Image = Assets.Glow, ImageColor3 = Theme.Accent, ImageTransparency = 1, ZIndex = 0, Parent = tr})
    local api = {Value = o.Default == true, _window = self.Window}
    if o.ShowInHUD ~= false then api._hudEntry = {Kind = "Toggle", Name = o.Name or "Toggle", API = api} table.insert(self.Window._hudEntries, api._hudEntry) end
    local function ref(a) local on, d = api.Value, a and 0.28 or 0 tween(tr, {BackgroundColor3 = on and Theme.Accent or Theme.Track, BackgroundTransparency = on and 0.04 or 0.2}, d) tween(gl, {ImageTransparency = on and 0.78 or 1}, d) tween(kn, {Position = on and UDim2.new(0, tw - 3 - ks, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)}, d, Enum.EasingStyle.Exponential) if a then tween(kn, {Size = UDim2.fromOffset(ks + 4, ks - 2)}, 0.08) task.delay(0.08, function() tween(kn, {Size = UDim2.fromOffset(ks, ks)}, 0.22, Enum.EasingStyle.Exponential) end) end end
    local ck = false
    function api:Set(v, s) v = v == true if v == api.Value then return end api.Value = v ref(true) if v then burstSparks(tr, Theme.Accent) end if not ck then flashStroke(st) end self.Window:RefreshFeatureHUD() if not s then safeCall(o.Callback, v) end end
    function api:Get() return api.Value end
    ref(false) bindClick(fr, function() playSound(api.Value and "ToggleOff" or "ToggleOn") ck = true api:Set(not api.Value) ck = false end)
    local reg = registerElement(self, o, api, fr, "Toggle")
    if api.Value then self.Window:RefreshFeatureHUD() safeCall(o.Callback, true) end
    return reg
end

function Tab:Slider(o)
    o = normalizeOptions(o, {Title = "Name", Description = "Desc", CurrentValue = "Default", Value = "Default", Increment = "Step"})
    local mn, mx, stp, sfx = math.min(o.Min or 0, o.Max or 100), math.max(o.Min or 0, o.Max or 100), o.Step or 1, o.Suffix or ""
    local snp, h = createValueSnapper(mn, mx, stp), ROW_HEIGHT_WITH_DESC + (o.Desc and 18 or 0)
    local fr, st = createElementFrame(self, "Frame", h) bindHoverStroke(fr, st)
    createLabel({Name = "Title", Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -120, 0, 18), Text = o.Name or "Slider", Parent = fr})
    if o.Desc then createLabel({Name = "Desc", Position = UDim2.fromOffset(14, 31), Size = UDim2.new(1, -28, 0, 17), Text = o.Desc, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = fr}) end
    local vc = create("Frame", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 9), Size = UDim2.fromOffset(40, 24), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, ClipsDescendants = true, Parent = fr})
    addCorner(vc, UDim.new(0, CHIP_RADIUS)) local cs = addStroke(vc, Color3.new(1, 1, 1), 0.35)
    local vl = createLabel({Size = UDim2.new(1, 0, 1, 0), TextSize = 13, TextColor3 = Theme.AccentText, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Parent = vc})
    local vi = create("TextBox", {Position = UDim2.fromOffset(9, 0), Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Text = "", TextColor3 = Theme.Text, TextSize = 13, FontFace = Fonts.Medium, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, Visible = false, Parent = vc})
    create("UISizeConstraint", {MinSize = Vector2.new(14, 0), Parent = vi})
    local sl = createLabel({Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = sfx, TextSize = 13, TextColor3 = Theme.AccentText, TextTruncate = Enum.TextTruncate.None, Visible = false, Parent = vc})
    local cb = create("TextButton", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 2, Parent = vc})
    local ed = false
    local function ucs(i) local sc = self.Window._in3D and 1 or math.max(self.Window.Scale.Scale, 0.01) local w = ed and (9 + vi.AbsoluteSize.X / sc + sl.TextBounds.X + 9) or (vl.TextBounds.X + 18) if ed then sl.Position = UDim2.fromOffset(9 + vi.AbsoluteSize.X / sc, 0) end w = math.max(w, 36) if i then vc.Size = UDim2.fromOffset(w, 24) else tween(vc, {Size = UDim2.fromOffset(w, 24)}, 0.2) end end
    vl:GetPropertyChangedSignal("TextBounds"):Connect(function() if not ed then ucs(false) end end)
    vi:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if ed then ucs(false) end end)
    local tr = create("Frame", {Position = UDim2.new(0, 14, 0, h - 19), Size = UDim2.new(1, -28, 0, 5), BackgroundColor3 = Theme.Track, BackgroundTransparency = 0.2, BorderSizePixel = 0, Parent = fr}) addCorner(tr, UDim.new(1, 0))
    local fl = create("Frame", {Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = tr}) addCorner(fl, UDim.new(1, 0)) addGradient(fl, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.24), Theme.Accent, 0)
    local tg = create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1, Image = Assets.Glow, ImageColor3 = Theme.Accent, ImageTransparency = 0.88, ZIndex = 2, Parent = tr})
    local th = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Parent = tr}) addCorner(th, UDim.new(1, 0)) addStroke(th, Theme.Accent, 0, 2.5)
    local dz = create("TextButton", {Position = UDim2.new(0, 8, 0, h - (isTouch and 37 or 31)), Size = UDim2.new(1, -16, 0, isTouch and 40 or 28), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 4, Parent = fr})
    local api, dr, lt = {Value = math.clamp(o.Default or mn, mn, mx)}, false, 0
    bindHover(cb, function() tween(cs, {Color = Theme.StrokeHover, Transparency = 0.08}, 0.12) end, function() if not vi:IsFocused() then tween(cs, {Color = Color3.new(1, 1, 1), Transparency = 0.35}, 0.2) end end)
    bindClick(cb, function() ed, vi.Text, vl.Visible, vi.Visible, sl.Visible, cb.Visible = true, snp.format(api.Value), false, true, sfx ~= "", false tween(cs, {Color = Theme.StrokeHover, Transparency = 0.08}, 0.12) vi:CaptureFocus() task.defer(ucs, false) end)
    vi.FocusLost:Connect(function() local tv = tonumber(vi.Text) ed, vi.Visible, sl.Visible, vl.Visible, cb.Visible = false, false, false, true, true tween(cs, {Color = Color3.new(1, 1, 1), Transparency = 0.35}, 0.2) if tv then api:Set(tv) end ucs(false) end)
    bindHover(dz, function() if not dr then tween(tg, {ImageTransparency = 0.8, Size = UDim2.fromOffset(30, 30)}, 0.15) end end, function() if not dr then tween(tg, {ImageTransparency = 0.88, Size = UDim2.fromOffset(24, 24)}, 0.2) end end)
    local function gf() return mx - mn == 0 and 0 or (api.Value - mn) / (mx - mn) end
    local function sv(d, sy) sy = sy or Enum.EasingStyle.Linear local f = gf() tween(fl, {Size = UDim2.new(f, 0, 1, 0)}, d, sy) tween(th, {Position = UDim2.new(f, 0, 0.5, 0)}, d, sy) tween(tg, {Position = UDim2.new(f, 0, 0.5, 0)}, d, sy) vl.Text = snp.format(api.Value) .. sfx end
    function api:Set(v, s) v = snp.snap(tonumber(v) or mn) if v == api.Value then return end api.Value = v if dr then sv(0.05) local n = os.clock() if n - lt > 0.045 then lt = n playSound("Tick", 0.9 + gf() * 0.38) end else sv(0.28, Enum.EasingStyle.Exponential) flashStroke(st) end if not s then safeCall(o.Callback, v) end end
    function api:Get() return api.Value end
    local function sfp(px) local w = tr.AbsoluteSize.X if w > 0 then api:Set(mn + (mx - mn) * math.clamp((px - tr.AbsolutePosition.X) / w, 0, 1)) end end
    bindPress(dz, function(i) if isPointerPress(i) and not self.Window._showingSettings and not self.Window._transitioning then dr, self.Window._draggingControl = true, true tween(th, {Size = UDim2.fromOffset(16, 16)}, 0.14, Enum.EasingStyle.Exponential) tween(tg, {Size = UDim2.fromOffset(38, 38), ImageTransparency = 0.72}, 0.14) sfp(self.Window:GetFacePointer().X) end end)
    self.Window:_listen("Changed", function(i) if dr and isPointerMove(i) then sfp(self.Window:GetFacePointer().X) end end, api)
    self.Window:_listen("Ended", function(i) if dr and isPointerPress(i) then dr, self.Window._draggingControl = false, false tween(th, {Size = UDim2.fromOffset(12, 12)}, 0.2) tween(tg, {Size = UDim2.fromOffset(24, 24), ImageTransparency = 0.88}, 0.2) safeCall(o.OnRelease, api.Value) burstSparks(th, Theme.Accent) end end, api)
    api.Value = snp.snap(api.Value) sv(0) task.defer(ucs, true) return registerElement(self, o, api, fr, "Slider")
end

function Tab:RangeSlider(o)
    o = normalizeOptions(o, {Title = "Name", Description = "Desc", CurrentValue = "Default", Value = "Default", Increment = "Step"})
    local mnB, mxB, stp, sfx = math.min(o.Min or 0, o.Max or 100), math.max(o.Min or 0, o.Max or 100), o.Step or 1, o.Suffix or ""
    local snp = createValueSnapper(mnB, mxB, stp)
    local dp = type(o.Default) == "table" and o.Default or {mnB, mxB}
    local cMn, cMx = snp.snap(tonumber(dp[1]) or mnB), snp.snap(tonumber(dp[2]) or mxB)
    if cMn > cMx then cMn, cMx = cMx, cMn end
    local h = ROW_HEIGHT_WITH_DESC + (o.Desc and 18 or 0)
    local fr, st = createElementFrame(self, "Frame", h) bindHoverStroke(fr, st)
    createLabel({Name = "Title", Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -140, 0, 18), Text = o.Name or "Range Slider", Parent = fr})
    if o.Desc then createLabel({Name = "Desc", Position = UDim2.fromOffset(14, 31), Size = UDim2.new(1, -28, 0, 17), Text = o.Desc, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = fr}) end
    local vc = create("Frame", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 9), Size = UDim2.fromOffset(64, 24), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, ClipsDescendants = true, Parent = fr})
    addCorner(vc, UDim.new(0, CHIP_RADIUS)) addStroke(vc, Color3.new(1, 1, 1), 0.35)
    local vl = createLabel({Size = UDim2.fromScale(1, 1), TextSize = 12, FontFace = Fonts.Bold, TextColor3 = Theme.AccentText, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Parent = vc})
    vl:GetPropertyChangedSignal("TextBounds"):Connect(function() tween(vc, {Size = UDim2.fromOffset(math.max(vl.TextBounds.X + 18, 52), 24)}, 0.18) end)
    local tr = create("Frame", {Position = UDim2.new(0, 14, 0, h - 19), Size = UDim2.new(1, -28, 0, 5), BackgroundColor3 = Theme.Track, BackgroundTransparency = 0.2, BorderSizePixel = 0, Parent = fr}) addCorner(tr, UDim.new(1, 0))
    local fl = create("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = tr})
    addCorner(fl, UDim.new(1, 0)) addGradient(fl, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.22), Theme.Accent, 0)
    local function mkT()
        local g = create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Image = Assets.Glow, ImageColor3 = Theme.Accent, ImageTransparency = 0.88, ZIndex = 2, Parent = tr})
        local t = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Parent = tr})
        addCorner(t, UDim.new(1, 0)) addStroke(t, Theme.Accent, 0, 2.5) return t, g
    end
    local tMn, gMn = mkT() local tMx, gMx = mkT()
    local dz = create("TextButton", {Position = UDim2.new(0, 8, 0, h - (isTouch and 37 or 31)), Size = UDim2.new(1, -16, 0, isTouch and 40 or 28), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 4, Parent = fr})
    local api, ah, lt = {Value = {cMn, cMx}}, nil, 0
    local function gf(v) return mxB - mnB == 0 and 0 or (v - mnB) / (mxB - mnB) end
    local function sv(d, sy)
        sy = sy or Enum.EasingStyle.Linear local fMn, fMx = gf(api.Value[1]), gf(api.Value[2])
        tween(fl, {Position = UDim2.fromScale(fMn, 0.5), Size = UDim2.new(math.max(fMx - fMn, 0), 0, 1, 0)}, d, sy)
        tween(tMn, {Position = UDim2.fromScale(fMn, 0.5)}, d, sy) tween(gMn, {Position = UDim2.fromScale(fMn, 0.5)}, d, sy)
        tween(tMx, {Position = UDim2.fromScale(fMx, 0.5)}, d, sy) tween(gMx, {Position = UDim2.fromScale(fMx, 0.5)}, d, sy)
        vl.Text = snp.format(api.Value[1]) .. sfx .. " - " .. snp.format(api.Value[2]) .. sfx
    end
    local function ap(nMn, nMx, s)
        nMn, nMx = snp.snap(tonumber(nMn) or mnB), snp.snap(tonumber(nMx) or mxB)
        if nMn > nMx then nMn, nMx = nMx, nMn end
        if nMn == api.Value[1] and nMx == api.Value[2] then return end
        api.Value = {nMn, nMx}
        if ah then sv(0.05) local n = os.clock() if n - lt > 0.045 then lt = n playSound("Tick", 0.9 + gf(ah == "min" and nMn or nMx) * 0.36) end
        else sv(0.28, Enum.EasingStyle.Exponential) flashStroke(st) end
        if not s then safeCall(o.Callback, nMn, nMx) end
    end
    function api:Set(a, b, s) if type(a) == "table" then ap(a[1], a[2], b == true) else ap(a, b, s == true) end end
    function api:Get() return {api.Value[1], api.Value[2]} end
    local function vfx(px) local w = tr.AbsoluteSize.X if w <= 0 then return nil end return mnB + (mxB - mnB) * math.clamp((px - tr.AbsolutePosition.X) / w, 0, 1) end
    bindPress(dz, function(i)
        if not isPointerPress(i) or self.Window._showingSettings or self.Window._transitioning then return end
        local v = vfx(self.Window:GetFacePointer().X) if not v then return end
        local d1, d2 = math.abs(v - api.Value[1]), math.abs(v - api.Value[2])
        ah = (d1 < d2 and "min") or (d2 < d1 and "max") or (v >= api.Value[2] and "max" or "min")
        self.Window._draggingControl = true
        local t, g = ah == "min" and tMn or tMx, ah == "min" and gMn or gMx
        tween(t, {Size = UDim2.fromOffset(16, 16)}, 0.14, Enum.EasingStyle.Exponential) tween(g, {Size = UDim2.fromOffset(36, 36), ImageTransparency = 0.72}, 0.14)
        if ah == "min" then ap(math.min(v, api.Value[2]), api.Value[2]) else ap(api.Value[1], math.max(v, api.Value[1])) end
    end)
    self.Window:_listen("Changed", function(i) if not ah or not isPointerMove(i) then return end local v = vfx(self.Window:GetFacePointer().X) if not v then return end if ah == "min" then ap(math.min(v, api.Value[2]), api.Value[2]) else ap(api.Value[1], math.max(v, api.Value[1])) end end, api)
    self.Window:_listen("Ended", function(i) if not ah or not isPointerPress(i) then return end local t, g = ah == "min" and tMn or tMx, ah == "min" and gMn or gMx ah, self.Window._draggingControl = nil, false tween(t, {Size = UDim2.fromOffset(12, 12)}, 0.2) tween(g, {Size = UDim2.fromOffset(22, 22), ImageTransparency = 0.88}, 0.2) safeCall(o.OnRelease, api.Value[1], api.Value[2]) burstSparks(t, Theme.Accent) end, api)
    sv(0) task.defer(function() vc.Size = UDim2.fromOffset(math.max(vl.TextBounds.X + 18, 52), 24) end)
    return registerElement(self, o, api, fr, "RangeSlider")
end

function Tab:Dropdown(o)
    o = normalizeOptions(o, {Title = "Name", Description = "Desc", CurrentOption = "Default", Value = "Default", MultipleOptions = "Multi", Values = "Options"})
    if o.Multi and type(o.Default) ~= "table" and o.Default ~= nil then o.Default = {o.Default} elseif not o.Multi and type(o.Default) == "table" then o.Default = o.Default[1] end
    local isM, ol = o.Multi == true, o.Options or {}
    local fr, st, bh o, fr, st, bh = beginElement(self, o, {}, "Frame") fr.ClipsDescendants = true
    local hb = create("TextButton", {Size = UDim2.new(1, 0, 0, bh), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = fr})
    local tl, dl = createTitleLabels(hb, o.Name or "Dropdown", o.Desc, 180)
    local vc = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(60, CHIP_HEIGHT), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, ClipsDescendants = true, Parent = hb})
    addCorner(vc, UDim.new(0, CHIP_RADIUS)) local cs = addStroke(vc, Color3.new(1, 1, 1), 0.35)
    local vl = createLabel({Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -34, 1, 0), TextColor3 = Theme.Muted, TextSize = 13, TextTruncate = Enum.TextTruncate.None, ClipsDescendants = true, Parent = vc})
    local chev, ml, dt = createChevron(vc, 1, -6), createLabel({Size = UDim2.fromOffset(0, CHIP_HEIGHT), AutomaticSize = Enum.AutomaticSize.X, TextSize = 13, Visible = false, Parent = vc}), ""
    local function td()
        ml.Text = dt if ml.TextBounds.X <= 146 then return dt end
        local cc = utf8.len(dt) local function pr(c) if not cc then return dt:sub(1, c) end return dt:sub(1, (utf8.offset(dt, c + 1) or string.len(dt) + 1) - 1) end
        local l, h = 0, (cc or string.len(dt)) - 1 while l < h do local m = math.ceil((l + h) / 2) ml.Text = pr(m) .. ".." if ml.TextBounds.X <= 146 then l = m else h = m - 1 end end return pr(l) .. ".."
    end
    local function ucs(i) local w = math.clamp(vl.TextBounds.X + 44, 60, 190) resizeTitleLabels(tl, dl, w + 20) if i then vc.Size = UDim2.fromOffset(w, CHIP_HEIGHT) else tween(vc, {Size = UDim2.fromOffset(w, CHIP_HEIGHT)}, 0.2) end end
    vl:GetPropertyChangedSignal("TextBounds"):Connect(function() ucs(false) end)
    local oh = create("Frame", {Position = UDim2.new(0, 10, 0, bh), Size = UDim2.new(1, -20, 0, 0), BackgroundTransparency = 1, Parent = fr})
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = oh})
    local api, sel, oe, sq = {Open = false}, {}, {}, ""
    local sa, ph = o.SearchAfter or 6, o.Placeholder or "None"
    local sb = create("Frame", {Size = UDim2.new(1, 0, 0, OPTION_HEIGHT), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 1, BorderSizePixel = 0, LayoutOrder = 0, Visible = false, Parent = oh})
    addCorner(sb, UDim.new(0, CHIP_RADIUS)) local ss = addStroke(sb, Theme.Stroke, 1)
    local si = create("TextBox", {Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -20, 1, 0), BackgroundTransparency = 1, Text = "", PlaceholderText = "Search", PlaceholderColor3 = Theme.Muted, TextColor3 = Theme.Text, TextSize = 13, FontFace = Fonts.Regular, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, TextTransparency = 1, Parent = sb})
    local function ms(op) return sq == "" or string.find(string.lower(tostring(op)), sq, 1, true) ~= nil end
    if isM then for _, v in ipairs(o.Default or {}) do sel[v] = true end elseif o.Default ~= nil then sel[o.Default] = true end
    local function gs() if isM then local r = {} for _, op in ipairs(ol) do if sel[op] then table.insert(r, op) end end return r end for _, op in ipairs(ol) do if sel[op] then return op end end return nil end
    local function rs()
        local s = gs() if isM then local n = {} for i, v in ipairs(s) do n[i] = tostring(v) end dt = rawlen(n) > 0 and table.concat(n, ", ") or ph else dt = s ~= nil and tostring(s) or ph end
        vl.Text = td()
        for op, e in pairs(oe) do local on = sel[op] == true if e.On ~= on then e.On = on tween(e.Label, {TextColor3 = on and Theme.AccentText or Theme.Muted}, 0.15) if api.Open then tween(e.Check, {ImageTransparency = on and 0 or 1}, 0.15) tween(e.CheckScale, {Scale = on and 1 or 0.6}, on and 0.28 or 0.15, Enum.EasingStyle.Exponential) end end end
    end
    local function cv() local c = 0 for _, op in ipairs(ol) do if ms(op) then c += 1 end end return c end
    local function af() for op, e in pairs(oe) do e.Frame.Visible = ms(op) end end
    local function coh() return bh + (cv() + (sb.Visible and 1 or 0)) * (OPTION_HEIGHT + 4) + 8 end
    local function setO(open)
        if open ~= api.Open then playSound(open and "PopUp" or "PopDown") end
        api.Open, sb.Visible = open, rawlen(ol) > sa
        if not open then sq, si.Text = "", "" af() end
        tween(fr, {Size = UDim2.new(1, 0, 0, open and coh() or bh)}, 0.34, Enum.EasingStyle.Exponential)
        tween(sb, {BackgroundTransparency = open and 0.22 or 1}, 0.2) tween(ss, {Transparency = open and 0.25 or 1}, 0.2) tween(si, {TextTransparency = open and 0 or 1}, 0.2)
        chev:Set(open) tween(cs, {Color = open and Theme.StrokeHover or Color3.new(1, 1, 1), Transparency = open and 0.08 or 0.35}, 0.2)
        local function an(e) if not e.Stroke then e.Stroke = addStroke(e.Frame, Theme.Stroke, 1) end local sc = open and e.On tween(e.Check, {ImageTransparency = sc and 0 or 1}, 0.18) e.CheckScale.Scale = sc and 1 or 0.6 tween(e.Label, {TextTransparency = open and 0 or 1}, 0.18) tween(e.Stroke, {Transparency = open and 0.28 or 1}, 0.18) tween(e.Frame, {BackgroundTransparency = open and 0.28 or 1}, 0.18) end
        local gen = (api._openGeneration or 0) + 1 api._openGeneration = gen
        if open then task.spawn(function() local f = true for _, op in ipairs(ol) do local e = oe[op] if e and e.Frame.Visible then if not f then task.wait(0.022) if api._openGeneration ~= gen or not api.Open then return end end f = false an(e) end end end)
        else local vis = {} for _, op in ipairs(ol) do local e = oe[op] if e and e.Frame.Visible then table.insert(vis, e) end end task.spawn(function() for i = rawlen(vis), 1, -1 do an(vis[i]) if i > 1 then task.wait(0.012) if api._openGeneration ~= gen or api.Open then return end end end end) end
    end
    local function rbl()
        local im = {} for i, op in ipairs(ol) do im[op] = i end
        for op, e in pairs(oe) do if not im[op] then e.Frame:Destroy() oe[op] = nil end end
        for i, op in ipairs(ol) do
            local ex = oe[op] if ex then ex.Frame.LayoutOrder = i continue end
            local ef = create("TextButton", {Size = UDim2.new(1, 0, 0, OPTION_HEIGHT), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, LayoutOrder = i, Parent = oh}) addCorner(ef, UDim.new(0, CHIP_RADIUS))
            local ck = create("ImageLabel", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1, ImageColor3 = Theme.Accent, ImageTransparency = 1, ScaleType = Enum.ScaleType.Fit, Parent = ef}) applyIcon(ck, "check")
            local csk = create("UIScale", {Scale = 0.6, Parent = ck})
            local el = createLabel({Position = UDim2.fromOffset(12, -1), Size = UDim2.new(1, -36, 1, 0), Text = tostring(op), TextSize = 13, TextColor3 = Theme.Muted, TextTransparency = 1, Parent = ef})
            bindHover(ef, function() tween(el, {TextColor3 = Theme.Text}, 0.14) local e = oe[op] if e and e.Stroke then tween(e.Stroke, {Color = Theme.StrokeHover}, 0.12) end end, function() tween(el, {TextColor3 = sel[op] and Theme.AccentText or Theme.Muted}, 0.2) local e = oe[op] if e and e.Stroke then tween(e.Stroke, {Color = Theme.Stroke}, 0.2) end end)
            bindClick(ef, function() if sel[op] then sel[op] = nil else if not isM then sel = {} end sel[op] = true end rs() safeCall(o.Callback, gs()) if not isM and sel[op] then setO(false) end end)
            oe[op] = {Frame = ef, Label = el, Check = ck, CheckScale = csk, Stroke = nil, On = nil}
        end
        af() if api.Open then fr.Size = UDim2.new(1, 0, 0, coh()) end
    end
    function api:Set(v, s) sel = {} if isM then for _, e in ipairs(type(v) == "table" and v or {v}) do sel[e] = true end elseif v ~= nil then sel[v] = true end rs() flashStroke(st) if not s then safeCall(o.Callback, gs()) end end
    function api:Get() return gs() end
    function api:Refresh(no, ks) ol = no or {} if not ks then sel = {} else local vm = {} for _, op in ipairs(ol) do vm[op] = true end for k in pairs(sel) do if not vm[k] then sel[k] = nil end end end rbl() rs() if api.Open then setO(true) end end
    function api:SetOpen(open) setO(open == true) end
    bindClick(hb, function() setO(not api.Open) end)
    si:GetPropertyChangedSignal("Text"):Connect(function() sq = string.lower(si.Text) af() if api.Open then tween(fr, {Size = UDim2.new(1, 0, 0, coh())}, 0.22, Enum.EasingStyle.Exponential) end end)
    rbl() rs() task.defer(ucs, true) return registerElement(self, o, api, fr, "Dropdown")
end

function Tab:PlayerDropdown(o)
    o = normalizeOptions(o, {Title = "Name", Description = "Desc", CurrentOption = "Default", Value = "Default", MultipleOptions = "Multi"})
    local exL, sD, pMap = o.ExcludeLocal == true, o.ShowDisplayName == true, {}
    local function bl(ex) local n = {} pMap = {} for _, pl in ipairs(Players:GetPlayers()) do if pl ~= ex and not (exL and pl == LocalPlayer) then local lb = sD and (pl.DisplayName .. " (@" .. pl.Name .. ")") or pl.Name table.insert(n, lb) pMap[lb] = pl end end table.sort(n) return n end
    o.Options, o.Name, o.Placeholder = bl(nil), o.Name or "Player", o.Placeholder or "Select player"
    local dd = self:Dropdown(o)
    function dd:RefreshPlayers(ex) local pv = dd:Get() dd:Refresh(bl(ex), true) local af = dd:Get() if type(pv) ~= type(af) or (type(pv) == "table" and rawlen(pv) ~= rawlen(af)) or (type(pv) ~= "table" and pv ~= af) then safeCall(o.Callback, af) end end
    function dd:GetPlayer() local s = dd:Get() if type(s) == "table" then local l = {} for _, lb in ipairs(s) do local p = pMap[lb] if p and p.Parent then table.insert(l, p) end end return l end local p = s and pMap[s] or nil return (p and p.Parent) and p or nil end
    local ac, rc = Players.PlayerAdded:Connect(function() dd:RefreshPlayers(nil) end), Players.PlayerRemoving:Connect(function(lv) dd:RefreshPlayers(lv) end)
    dd._listeners = dd._listeners or {} table.insert(dd._listeners, function() ac:Disconnect() end) table.insert(dd._listeners, function() rc:Disconnect() end)
    return dd
end

function Tab:Input(o)
    local fr, st, rh, tl, dl o, fr, st, rh, tl, dl = beginElement(self, o, {Title = "Name", Description = "Desc", PlaceholderText = "Placeholder", CurrentValue = "Default", Value = "Default"}, "Frame", 160, "Input")
    local fld = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(170, 30), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, ClipsDescendants = true, Parent = fr})
    addCorner(fld, UDim.new(0, CHIP_RADIUS)) local fs = addStroke(fld, Color3.new(1, 1, 1), 0.35)
    local ic = o.Icon if ic then createIcon(fld, ic, Theme.Muted, UDim2.new(0, 8, 0.5, 0)) end
    local ml = tonumber(o.MaxLength) local function lt(t) t = tostring(t or "") if ml and string.len(t) > ml then return t:sub(1, ml) end return t end
    local tb = create("TextBox", {Position = UDim2.fromOffset(ic and 30 or 8, 0), Size = UDim2.new(1, ic and -38 or -16, 1, 0), BackgroundTransparency = 1, Text = lt(o.Default), PlaceholderText = o.Placeholder or "", PlaceholderColor3 = Theme.Muted, TextColor3 = Theme.Text, TextSize = 14, FontFace = Fonts.Regular, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = o.ClearOnFocus == true, TextTruncate = Enum.TextTruncate.None, ClipsDescendants = true, Parent = fld})
    local foc, to = false, (ic and 30 or 8) + 8
    local function ufs(i) local sc = self.Window._in3D and 1 or math.max(self.Window.Scale.Scale, 0.01) local mw = math.clamp(fr.AbsoluteSize.X / sc - 144, 100, 200) local tw = string.len(tb.Text) == 0 and math.min(tb.TextBounds.X, 90) or tb.TextBounds.X local w = math.min(math.clamp(tw + to + 12, 90, mw) + (foc and 8 or 0), mw + 8) resizeTitleLabels(tl, dl, w + 20) if i then fld.Size = UDim2.fromOffset(w, 30) else tween(fld, {Size = UDim2.fromOffset(w, 30)}, 0.18) end end
    fr:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() ufs(true) end)
    tb:GetPropertyChangedSignal("Text"):Connect(function() local lim = lt(tb.Text) if lim ~= tb.Text then tb.Text = lim return end ufs(false) if tb:IsFocused() then safeCall(o.OnChanged, tb.Text) end end)
    tb:GetPropertyChangedSignal("TextBounds"):Connect(function() ufs(false) end) task.defer(ufs, true)
    tb.Focused:Connect(function() foc = true tween(fs, {Color = Theme.Accent, Transparency = 0}, 0.15) ufs(false) end)
    tb.FocusLost:Connect(function(ep) foc = false tween(fs, {Color = Color3.new(1, 1, 1), Transparency = 0.35}, 0.15) ufs(false) if o.Numeric and not tonumber(tb.Text) then tb.Text = "" return end safeCall(o.Callback, tb.Text, ep) end)
    local api = {} function api:Set(v, s) tb.Text = lt(v) flashStroke(st) if not s then safeCall(o.Callback, tb.Text, false) end end function api:Get() return tb.Text end function api:SetPlaceholder(t) tb.PlaceholderText = tostring(t) end
    return registerElement(self, o, api, fr, "Input")
end

function Tab:Keybind(o)
    local fr, st, rh, tl, dl o, fr, st, rh, tl, dl = beginElement(self, o, {Title = "Name", Description = "Desc", CurrentKeybind = "Default", Value = "Default"}, "Frame", 110, "Keybind")
    o.Default = parseKeyCode(o.Default) local isH = o.Mode == "Hold"
    local cb = create("TextButton", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(44, CHIP_HEIGHT), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ClipsDescendants = true, Parent = fr})
    addCorner(cb, UDim.new(0, CHIP_RADIUS)) local cs = addStroke(cb, Color3.new(1, 1, 1), 0.35)
    local kl = createLabel({Size = UDim2.new(1, 0, 1, 0), TextSize = 13, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Parent = cb})
    local api = {Value = o.Default, Listening = false, Held = false, HoldMode = isH, _window = self.Window}
    if o.ShowInHUD ~= false then api._hudEntry = {Kind = "Keybind", Name = o.Name or "Keybind", API = api} table.insert(self.Window._hudEntries, api._hudEntry) end
    local function ucs(i) local w = math.max(kl.TextBounds.X + 20, isTouch and 44 or 36) resizeTitleLabels(tl, dl, w + 20) if i then cb.Size = UDim2.fromOffset(w, CHIP_HEIGHT) else tween(cb, {Size = UDim2.fromOffset(w, CHIP_HEIGHT)}, 0.2) end end
    kl:GetPropertyChangedSignal("TextBounds"):Connect(function() ucs(false) end)
    local function rd() kl.Text = api.Listening and "..." or getKeyName(api.Value) tween(cs, {Color = api.Listening and Theme.Accent or Color3.new(1, 1, 1), Transparency = api.Listening and 0 or 0.35}, 0.15) tween(kl, {TextColor3 = api.Listening and Theme.AccentText or Theme.Muted}, 0.15) end
    local function rhld() if api.Held then api.Held = false self.Window:RefreshFeatureHUD() safeCall(o.Callback, false) end end
    function api:Set(kc, s) local wl = api.Listening rhld() api.Value, api.Listening = parseKeyCode(kc), false rd() if not wl then flashStroke(st) end self.Window:RefreshFeatureHUD() if not s then safeCall(o.OnChanged, api.Value) end end
    bindClick(cb, function() api.Listening = not api.Listening rd() end)
    self.Window:_listen("Began", function(i, pr)
        if i.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if api.Listening and UserInputService:GetFocusedTextBox() then api.Listening = false rd() return end
        if api.Listening then self.Window._consumedKey, self.Window._consumedAt = i.KeyCode, os.clock() if i.KeyCode == Enum.KeyCode.Escape then api.Listening = false rd() elseif i.KeyCode == Enum.KeyCode.Backspace or i.KeyCode == Enum.KeyCode.Delete then api:Set(nil) else api:Set(i.KeyCode) end return end
        if pr or api.Locked or api.Value == nil or i.KeyCode ~= api.Value then return end
        if isH then api.Held = true self.Window:RefreshFeatureHUD() safeCall(o.Callback, true) else safeCall(o.Callback, i.KeyCode) end
    end, api)
    if isH then self.Window:_listen("Ended", function(i) if i.KeyCode == api.Value then rhld() end end, api) end
    rd() task.defer(ucs, true) function api:Get() return api.Value end
    local reg = registerElement(self, o, api, fr, "Keybind", "OnChanged")
    if api.Value ~= nil then self.Window:RefreshFeatureHUD() end
    return reg
end

local HASH = string.char(35)
local HEX_PATTERN = "^%s*" .. HASH .. "?(%x%x)(%x%x)(%x%x)%s*$"
function Tab:ColorPicker(o)
    local fr, st, rh o, fr, st, rh = beginElement(self, o, {Title = "Name", Description = "Desc", Color = "Default", CurrentValue = "Default", Value = "Default"}, "Frame") fr.ClipsDescendants = true
    local hb = create("TextButton", {Size = UDim2.new(1, 0, 0, rh), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = fr})
    createTitleLabels(hb, o.Name or "Color", o.Desc, 90)
    local sw = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -34, 0.5, 0), Size = UDim2.fromOffset(36, 20), BorderSizePixel = 0, Parent = hb}) addCorner(sw, UDim.new(0, 6)) addStroke(sw, Color3.new(1, 1, 1), 0.25)
    local chev, ph = createChevron(hb, 1, -12), create("Frame", {Position = UDim2.fromOffset(14, rh + 2), Size = UDim2.new(1, -28, 0, 156), BackgroundTransparency = 1, Visible = false, Parent = fr})
    local sa = create("TextButton", {Size = UDim2.new(1, -30, 0, 110), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Text = "", AutoButtonColor = false, ClipsDescendants = true, Parent = ph}) addCorner(sa, UDim.new(0, 6))
    local sg = create("UIGradient", {Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 0, 0)), Parent = sa})
    create("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0)}), Rotation = 90, Parent = create("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = sa})})
    local ac = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, ZIndex = 3, Parent = sa}) addCorner(ac, UDim.new(1, 0)) addStroke(ac, Color3.new(1, 1, 1), 0, 2)
    local hub = create("TextButton", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(14, 110), BorderSizePixel = 0, Text = "", AutoButtonColor = false, Parent = ph}) addCorner(hub, UDim.new(0, 6))
    create("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)), ColorSequenceKeypoint.new(0.166666666666667, Color3.fromRGB(255, 255, 0)), ColorSequenceKeypoint.new(0.333333333333333, Color3.fromRGB(0, 255, 0)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 255, 255)), ColorSequenceKeypoint.new(0.666666666666667, Color3.fromRGB(0, 0, 255)), ColorSequenceKeypoint.new(0.833333333333333, Color3.fromRGB(255, 0, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0))}), Rotation = 90, Parent = hub})
    local hc = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(18, 5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Parent = hub}) addCorner(hc, UDim.new(1, 0)) addStroke(hc, Theme.Text, 0.5)
    local hf = create("Frame", {Position = UDim2.fromOffset(6, 122), Size = UDim2.fromOffset(118, 28), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, Parent = ph}) addCorner(hf, UDim.new(0, CHIP_RADIUS)) local hs = addStroke(hf, Color3.new(1, 1, 1), 0.35)
    local hi = create("TextBox", {Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -24, 1, 0), BackgroundTransparency = 1, Text = "", TextTruncate = Enum.TextTruncate.None, ClipsDescendants = false, TextColor3 = Theme.Text, TextSize = 13, FontFace = Fonts.Regular, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, Parent = hf})
    local rl = createLabel({Position = UDim2.fromOffset(134, 122), Size = UDim2.new(1, -134, 0, 28), TextXAlignment = Enum.TextXAlignment.Right, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = ph})
    local api, ic = {Open = false}, o.Default
    if type(ic) == "string" then local ok, p = pcall(Color3.fromHex, ic) ic = ok and p or nil end if typeof(ic) ~= "Color3" then ic = Theme.Accent end
    local hue, sat, bri, ad = Color3.toHSV(ic)
    local function th(c) return HASH .. string.format("%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)) end
    local function uv(d) local c = Color3.fromHSV(hue, sat, bri) api.Value, sw.BackgroundColor3, sg.Color = c, c, ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHSV(hue, 1, 1)) tween(ac, {Position = UDim2.fromScale(sat, 1 - bri)}, d, Enum.EasingStyle.Linear) tween(hc, {Position = UDim2.new(0.5, 0, hue, 0)}, d, Enum.EasingStyle.Linear) if not hi:IsFocused() then hi.Text = th(c) end rl.Text = string.format("RGB %d, %d, %d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)) end
    local function apc(d, s) uv(d) if not s then safeCall(o.Callback, api.Value) end end
    function api:Set(c, s) if type(c) == "string" then local ok, p = pcall(Color3.fromHex, c) c = ok and p or nil end if typeof(c) ~= "Color3" then return end hue, sat, bri = Color3.toHSV(c) apc(0.25, s) flashStroke(st) end
    function api:Get() return api.Value end
    local function setO(open) api.Open = open tween(fr, {Size = UDim2.new(1, 0, 0, open and rh + 168 or rh)}, 0.36, Enum.EasingStyle.Exponential) chev:Set(open) if open then ph.Visible = true else task.delay(0.36, function() if not api.Open then ph.Visible = false end end) end end
    function api:SetOpen(open) setO(open == true) end bindClick(hb, function() setO(not api.Open) end)
    local function psv(p) sat, bri = math.clamp((p.X - sa.AbsolutePosition.X) / math.max(sa.AbsoluteSize.X, 1), 0, 1), 1 - math.clamp((p.Y - sa.AbsolutePosition.Y) / math.max(sa.AbsoluteSize.Y, 1), 0, 1) apc(0.04) end
    local function phu(p) hue = math.clamp((p.Y - hub.AbsolutePosition.Y) / math.max(hub.AbsoluteSize.Y, 1), 0, 0.999) apc(0.04) end
    bindPress(sa, function(i) if isPointerPress(i) and not self.Window._showingSettings and not self.Window._transitioning then ad, self.Window._draggingControl = "sv", true tween(ac, {Size = UDim2.fromOffset(14, 14)}, 0.14, Enum.EasingStyle.Exponential) psv(self.Window:GetFacePointer()) end end)
    bindPress(hub, function(i) if isPointerPress(i) and not self.Window._showingSettings and not self.Window._transitioning then ad, self.Window._draggingControl = "hue", true tween(hc, {Size = UDim2.fromOffset(20, 7)}, 0.14, Enum.EasingStyle.Exponential) phu(self.Window:GetFacePointer()) end end)
    self.Window:_listen("Changed", function(i) if not ad or not isPointerMove(i) then return end local p = self.Window:GetFacePointer() if ad == "sv" then psv(p) else phu(p) end end, api)
    self.Window:_listen("Ended", function(i) if ad and isPointerPress(i) then ad, self.Window._draggingControl = nil, false tween(ac, {Size = UDim2.fromOffset(10, 10)}, 0.2) tween(hc, {Size = UDim2.fromOffset(18, 5)}, 0.2) end end, api)
    hi.Focused:Connect(function() tween(hs, {Color = Theme.Accent, Transparency = 0}, 0.15) end)
    hi.FocusLost:Connect(function() tween(hs, {Color = Color3.new(1, 1, 1), Transparency = 0.35}, 0.15) local r, g, b = hi.Text:match(HEX_PATTERN) if r then api:Set(Color3.fromRGB(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16))) else hi.Text = th(api.Value) end end)
    uv(0) return registerElement(self, o, api, fr, "ColorPicker")
end

function Tab:Stepper(o)
    local fr, st, rh, tl, dl o, fr, st, rh, tl, dl = beginElement(self, o, {Title = "Name", Description = "Desc", CurrentValue = "Default", Value = "Default", Increment = "Step"}, "Frame", 150, "Stepper")
    local mn, mx, stp, sfx = math.min(o.Min or 0, o.Max or 100), math.max(o.Min or 0, o.Max or 100), o.Step or 1, o.Suffix or ""
    local snp, bx = createValueSnapper(mn, mx, stp), create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(0, CHIP_HEIGHT), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, Parent = fr})
    addCorner(bx, UDim.new(0, CHIP_RADIUS)) local bs = addStroke(bx, Color3.new(1, 1, 1), 0.35)
    create("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center, Parent = bx})
    local function mb(t, ord) local b = create("TextButton", {Size = UDim2.fromOffset(CHIP_HEIGHT, CHIP_HEIGHT), BackgroundTransparency = 1, Text = t, TextColor3 = Theme.Muted, TextSize = 18, FontFace = Fonts.Medium, AutoButtonColor = false, LayoutOrder = ord, Parent = bx}) bindHover(b, function() tween(b, {TextColor3 = Theme.AccentText}, 0.12) end, function() tween(b, {TextColor3 = Theme.Muted}, 0.2) end) return b end
    local db, vl, ib = mb("−", 1), createLabel({Size = UDim2.new(0, 30, 1, 0), TextSize = 13, TextColor3 = Theme.AccentText, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2, Parent = bx}), mb("+", 3)
    vl:GetPropertyChangedSignal("TextBounds"):Connect(function() tween(vl, {Size = UDim2.new(0, math.max(vl.TextBounds.X + 12, 30), 1, 0)}, 0.2) end)
    bx:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() resizeTitleLabels(tl, dl, bx.AbsoluteSize.X / (self.Window._in3D and 1 or math.max(self.Window.Scale.Scale, 0.01)) + 20) end)
    local api, nd = {Value = math.clamp(o.Default or mn, mn, mx)}, false
    local function ref() vl.Text = snp.format(api.Value) .. sfx tween(db, {TextTransparency = api.Value <= mn and 0.6 or 0}, 0.15) tween(ib, {TextTransparency = api.Value >= mx and 0.6 or 0}, 0.15) end
    function api:Set(v, s) v = snp.snap(tonumber(v) or mn) if v == api.Value then return end api.Value = v ref() if not nd then flashStroke(st) end if not s then safeCall(o.Callback, v) end end
    function api:Get() return api.Value end
    local function ng(d) nd = true api:Set(api.Value + d * stp) nd = false tween(bs, {Color = Theme.StrokeHover, Transparency = 0.08}, 0.08) task.delay(0.12, function() tween(bs, {Color = Color3.new(1, 1, 1), Transparency = 0.35}, 0.2) end) end
    local function br(b, d) local pc, h = 0, false bindPress(b, function(i) if not isPointerPress(i) then return end pc += 1 local cp = pc h = true ng(d) task.delay(0.4, function() while h and pc == cp and not api.Locked and not api._destroyed and b.Parent do ng(d) task.wait(0.07) end end) end) b.InputEnded:Connect(function(i) if isPointerPress(i) then h = false end end) self.Window:_listen("Ended", function(i) if isPointerPress(i) then h = false end end, api) b.MouseLeave:Connect(function() h = false end) end
    br(db, -1) br(ib, 1) ref() task.defer(function() vl.Size = UDim2.new(0, math.max(vl.TextBounds.X + 12, 30), 1, 0) end) return registerElement(self, o, api, fr, "Stepper")
end

function Tab:Progress(o)
    o = normalizeOptions(o, {Title = "Name", Description = "Desc", CurrentValue = "Default", Value = "Default"})
    local fr, st = createElementFrame(self, "Frame", o.Desc and ROW_HEIGHT_WITH_DESC + 10 or ROW_HEIGHT + 10) bindHoverStroke(fr, st)
    local top = o.Desc and (ROW_HEIGHT_WITH_DESC - 38) / 2 - 2 or 12
    createLabel({Name = "Title", Position = UDim2.fromOffset(14, top), Size = UDim2.new(1, -110, 0, 18), Text = o.Name or "Progress", Parent = fr})
    if o.Desc then createLabel({Name = "Desc", Position = UDim2.fromOffset(14, top + 20), Size = UDim2.new(1, -110, 0, 17), Text = o.Desc, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = fr}) end
    local vl = createLabel({AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, top), Size = UDim2.fromOffset(90, 18), TextXAlignment = Enum.TextXAlignment.Right, TextSize = 13, TextColor3 = Theme.AccentText, Parent = fr})
    local tr = create("Frame", {Position = UDim2.new(0, 14, 1, -17), Size = UDim2.new(1, -28, 0, 5), BackgroundColor3 = Theme.Track, BackgroundTransparency = 0.2, BorderSizePixel = 0, Parent = fr}) addCorner(tr, UDim.new(1, 0))
    local fl = create("Frame", {Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = tr}) addCorner(fl, UDim.new(1, 0))
    local fg = addGradient(fl, (o.Color or Theme.Accent):Lerp(Color3.new(1, 1, 1), 0.24), o.Color or Theme.Accent, 0)
    local api, fm = {Value = math.clamp(o.Default or 0, 0, 1)}, o.Format
    local function ref(d) tween(fl, {Size = UDim2.new(api.Value, 0, 1, 0)}, d, Enum.EasingStyle.Exponential) vl.Text = type(fm) == "function" and tostring(fm(api.Value)) or string.format("%d%%", math.floor(api.Value * 100 + 0.5)) end
    function api:Set(v, s) v = math.clamp(tonumber(v) or 0, 0, 1) if v == api.Value then return end api.Value = v ref(0.36) if not s then safeCall(o.Callback, v) end end
    function api:Get() return api.Value end function api:SetColor(c) fg.Color = ColorSequence.new(c:Lerp(Color3.new(1, 1, 1), 0.24), c) end ref(0)
    return registerElement(self, o, api, fr, "Progress")
end

function Tab:ConfigManager(o)
    o = normalizeOptions(o, {}) local w, m = self.Window, {} self:Section(o.Name or "Configs")
    local ni = self:Input({Name = "Config name", Placeholder = w.ConfigName, Callback = function(t, ep) if ep and string.len(t) > 0 then m:Save(t) end end})
    local cd = self:Dropdown({Name = "Saved configs", Options = w:ListConfigs(), Default = w.ConfigName, Callback = function(s) if s then ni:Set(s, true) end end})
    function m:Refresh() cd:Refresh(w:ListConfigs(), true) end
    function m:Save(cn) cn = cn or cd:Get() or w.ConfigName local ok, err = w:SaveConfig(cn) m:Refresh() if ok then cd:Set(w.ConfigName, true) end w:Notify({Title = ok and "Config saved" or "Save failed", Content = ok and w.ConfigName or tostring(err), Type = ok and "Success" or "Error", Duration = 3}) end
    function m:Load(cn) cn = cn or cd:Get() if not cn then return end local ok, err = w:LoadConfig(cn) w:Notify({Title = ok and "Config loaded" or "Load failed", Content = ok and cn or tostring(err), Type = ok and "Success" or "Error", Duration = 3}) end
    function m:Delete(cn) cn = cn or cd:Get() if not cn then return end local ok, err = w:DeleteConfig(cn) m:Refresh() w:Notify({Title = ok and "Config deleted" or "Delete failed", Content = ok and cn or tostring(err), Type = ok and "Info" or "Error", Duration = 3}) end
    self:Button({Name = "Save", Desc = "Writes every flagged element to the selected name", Icon = "save", Style = "Primary", Callback = function() local t = ni:Get() m:Save(string.len(t) > 0 and t or nil) end})
    self:Button({Name = "Load", Icon = "folder-open", Callback = function() m:Load() end})
    self:Button({Name = "Delete", Icon = "trash-2", Callback = function() local s = cd:Get() if not s then return end w:Confirm({Title = "Delete config", Content = "Remove " .. s .. "? This cannot be undone.", Icon = "trash-2", ConfirmText = "Delete", Callback = function() m:Delete(s) end}) end})
    self:Toggle({Name = "Auto save", Desc = "Save whenever a flagged element changes", Default = w._autoSaveEnabled, Callback = function(e) w:SetAutoSave(e) end})
    return m
end

function Tab:Select() self.Window:SelectTab(self) end
for name, method in pairs(table.clone(Tab)) do if type(method) == "function" and name:sub(1, 1) ~= "_" and name:sub(1, 6) ~= "Create" and name ~= "Select" then Tab["Create" .. name] = method end end

local function getExecutorName() local n pcall(function() if typeof(identifyexecutor) == "function" then n = (identifyexecutor()) elseif typeof(getexecutorname) == "function" then n = getexecutorname() end end) return (type(n) == "string" and string.len(n) > 0) and n or (RunService:IsStudio() and "Studio" or "Unknown") end
local function getGameName() local ok, i = pcall(function() return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId) end) return (ok and type(i) == "table" and i.Name) and i.Name or "Unknown game" end
local COUNTRY_NAMES = {US = "United States", GB = "United Kingdom", DE = "Germany", FR = "France", NL = "Netherlands", SG = "Singapore", JP = "Japan", AU = "Australia", BR = "Brazil", IN = "India", HK = "Hong Kong", CA = "Canada", VN = "Vietnam"}
local function fetchServerRegion(onRes) task.spawn(function() local rq, reg = request or http_request or (syn and syn.request) or (http and http.request), nil if type(rq) == "function" then pcall(function() local r = rq({Url = "https://ipinfo.io/json", Method = "GET"}) local b = type(r) == "table" and (r.Body or r.body) or nil if type(b) == "string" then local d = HttpService:JSONDecode(b) if type(d) == "table" and d.country then local cn = COUNTRY_NAMES[d.country] or d.country reg = d.city and (d.city .. ", " .. cn) or cn end end end) end onRes(reg or "Unavailable") end) end

local NOTIFICATION_COLORS = {Info = Theme.Accent, Success = Theme.Success, Warning = Theme.Warning, Error = Theme.Error}
local NOTIFICATION_ICONS = {Info = "info", Success = "circle-check", Warning = "triangle-alert", Error = "circle-x"}
local Window = {} Window.__index = Window

function Library:SetAccent(c)
    if typeof(c) ~= "Color3" then return end
    local h, s, b = Color3.toHSV(c)
    Theme.Accent, Theme.AccentText, Theme.AccentSoft, Theme.Glow, Theme.GlassEdgeBottom, Theme.StrokeHover = c, Color3.fromHSV(h, math.min(s, 1), math.min(b * 0.78, 0.28)), c:Lerp(Color3.new(1, 1, 1), 0.72), c:Lerp(Color3.new(1, 1, 1), 0.72), c:Lerp(Color3.new(1, 1, 1), 0.76), c:Lerp(Color3.new(1, 1, 1), 0.25)
    BUTTON_STYLE_COLORS.Primary, NOTIFICATION_COLORS.Info = c, c
    for _, w in ipairs(Library.Windows) do if w._applyAccentTheme then w:_applyAccentTheme() end end
end

local NullWindow = setmetatable({}, {__index = function(s, k) if type(k) == "number" then return nil end return s end, __call = function(s) return s end})
local fallbackRegistry = {}
local function getWindowRegistry() local r pcall(function() local env = (type(getgenv) == "function" and getgenv()) or shared or _G env.FrostGlassWindows = env.FrostGlassWindows or {} r = env.FrostGlassWindows end) return r or fallbackRegistry end
local function removeStrayGuis(n) pcall(function() for _, c in ipairs(getGuiParent():GetChildren()) do if (c.Name == n and c:IsA("ScreenGui")) or (c.Name == n .. "_3DRig" and c:IsA("Folder")) then c:Destroy() end end end) end

local function buildGlassAtmosphere(parent, window)
    local bg = create("ImageLabel", {Name = "CustomBackground", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "", ImageTransparency = 1 - (window.BgOpacity or 0.85), ScaleType = window.BgScaleType or Enum.ScaleType.Stretch, Visible = false, ZIndex = -2, Parent = parent})
    local base, bg_ = createGlassBackdropBase(parent, -1, window.LiquidGlass and 1 or 0)
    local nA = create("ImageLabel", {Name = "NebulaAuroraA", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.18, 0.22), Size = UDim2.fromOffset(480, 380), BackgroundTransparency = 1, Image = Assets.Glow, ImageColor3 = rgb(255, 255, 255), ImageTransparency = 0.82, ZIndex = 0, Parent = parent})
    local nB = create("ImageLabel", {Name = "NebulaAuroraB", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.84, 0.78), Size = UDim2.fromOffset(440, 360), BackgroundTransparency = 1, Image = Assets.Glow, ImageColor3 = rgb(196, 196, 204), ImageTransparency = 0.86, ZIndex = 0, Parent = parent})
    loopTween(nA, {Position = UDim2.fromScale(0.32, 0.3), ImageTransparency = 0.9}, 9.5)
    loopTween(nB, {Position = UDim2.fromScale(0.7, 0.68), ImageTransparency = 0.92}, 11.5)
    local sb, gr, mt = createGlassSheenBand(parent, 0), createGlassGrain(parent, 0.92, 0), create("Frame", {Name = "Motes", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0, Parent = parent})
    createLightMote(mt, UDim2.new(0.18, 0, 0.14, 0), 32, Color3.new(1, 1, 1), 0) createLightMote(mt, UDim2.new(0.84, 0, 0.82, 0), 40, rgb(222, 222, 228), 1.2)
    local gP = create("ImageLabel", {Name = "GlassGlarePrimary", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.24, 0.16), Size = UDim2.fromOffset(440, 360), BackgroundTransparency = 1, Image = Assets.Glow, ImageColor3 = Color3.new(1, 1, 1), ImageTransparency = 0.64, ZIndex = 0, Parent = parent})
    local gS = create("ImageLabel", {Name = "GlassGlareSecondary", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.8, 0.84), Size = UDim2.fromOffset(360, 280), BackgroundTransparency = 1, Image = Assets.Glow, ImageColor3 = rgb(228, 228, 232), ImageTransparency = 0.8, ZIndex = 0, Parent = parent})
    local ir = create("Frame", {Name = "InnerMeniscus", Position = UDim2.fromOffset(1, 1), Size = UDim2.new(1, -2, 1, -2), BackgroundTransparency = 1, ZIndex = 3, Parent = parent})
    local ic, is = addCorner(ir, UDim.new(0, BODY_RADIUS - 1)), addStroke(ir, Color3.new(1, 1, 1), 0.3, 1)
    local ig = create("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(0.45, rgb(212, 212, 218)), ColorSequenceKeypoint.new(0.75, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(1, rgb(202, 202, 208))}), Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.08), NumberSequenceKeypoint.new(0.5, 0.64), NumberSequenceKeypoint.new(1, 0.16)}), Rotation = 120, Parent = is})
    local tb = createGlassTopEdge(parent, 4, 0.12)
    local bgL = create("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(-0.1, 0), Size = UDim2.new(0, 96, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 5, Parent = tb})
    create("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1)}), Parent = bgL})
    loopTween(bgL, {Position = UDim2.fromScale(1.1, 0)}, 4.8)
    return {BgImage = bg, Base = base, BaseGradient = bg_, NebulaA = nA, NebulaB = nB, SheenBand = sb, Grain = gr, Motes = mt, Glare = gP, GlareSecondary = gS, InnerGrad = ig, InnerStroke = is, InnerCorner = ic, TopBevel = tb, BevelGlint = bgL, PortalLayer = create("Frame", {Name = "PortalFX", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 90, Parent = parent})}
end

local function normalizeMode3D(m) return m == "Flat 2D" and "Flat 2D" or "Mouse Tilt (from 3D)" end
local function getPrefsPath() return Library.CacheFolder .. "/ui_prefs.json" end

Library.Window = function(_, options)
    local DEFAULT_NAME = "FrostGlassUI"
    options = normalizeOptions(options, {Name = "Title", LoadingSubtitle = "Subtitle", ToggleUIKeybind = "Keybind"})
    if options.Effects ~= nil then Library:SetEffects(options.Effects ~= false) end
    if typeof(options.Accent) == "Color3" then Library:SetAccent(options.Accent) end
    local instanceKey, instanceMode = tostring(options.Id or options.Name or DEFAULT_NAME), options.SingleInstance
    if instanceMode == nil or instanceMode == true then instanceMode = "Replace" end
    local reg = getWindowRegistry()
    if instanceMode ~= false then
        local prev = reg[instanceKey]
        if prev and not prev._destroyed and prev.Gui and prev.Gui.Parent then
            if instanceMode == "Reuse" then prev:Restore() return NullWindow, true end
            if not pcall(function() prev:Destroy() end) then pcall(function() prev.Gui:Destroy() end) end
        end
        reg[instanceKey] = nil if instanceMode == "Replace" then removeStrayGuis(options.Name or DEFAULT_NAME) end
    end
    local ws, tk, gp = options.Size or UDim2.fromOffset(640, 480), parseKeyCode(options.Keybind) or Enum.KeyCode.RightControl, options.Parent or getGuiParent()
    local window = setmetatable({
        Tabs = {}, Flags = {}, CurrentTab = nil, Open = true, State = "Open", Keybind = tk,
        LiquidGlass = options.LiquidGlass ~= false, GlassOpacity = math.clamp(tonumber(options.GlassOpacity) or 0.34, 0, 0.72),
        BgOpacity = math.clamp(tonumber(options.BackgroundOpacity) or 0.85, 0, 1), BgScaleType = Enum.ScaleType.Stretch, BgScaleName = "Stretch",
        BgSource = "", HasCustomBg = false, AccentName = "Obsidian",
        Mode3D = normalizeMode3D(options.Mode3D or (isTouch and "Flat 2D" or "Mouse Tilt (from 3D)")),
        TiltStrength = math.clamp(tonumber(options.TiltStrength) or 1, 0, 2), UserScale = math.clamp(tonumber(options.UserScale) or 1, 0.7, 1.25),
        FeatureHUDEnabled = options.FeatureHUD == true, HUDShowKeybinds = options.HUDShowKeybinds ~= false,
        _hudEntries = {}, _hudRows = {}, _in3D = false, _showingSettings = false, _transitioning = false, _draggingControl = false, _animatingHide = false,
        _tiltPitch = 0, _tiltYaw = 0, _hoverLift = 0, _bgToken = 0, _glassCards = {}, _settingsSync = {}, _connections = {}, _controls = {},
        _inputListeners = {Began = {}, Changed = {}, Ended = {}, Render = {}}, _frameSteps = {}, _stateGeneration = 0, _toastGroups = {}, _unread = 0,
        _guiParent = gp, _windowName = options.Name or DEFAULT_NAME, _destroyed = false
    }, Window)

    local function dp(ev) return function(...) for _, l in ipairs(window._inputListeners[ev]) do l(...) end end end
    local dR = dp("Render")
    table.insert(window._connections, RunService.RenderStepped:Connect(function(dt) dR(dt) for _, s in ipairs(window._frameSteps) do s(dt) end end))
    table.insert(window._connections, UserInputService.InputBegan:Connect(dp("Began")))
    table.insert(window._connections, UserInputService.InputChanged:Connect(dp("Changed")))
    table.insert(window._connections, UserInputService.InputEnded:Connect(dp("Ended")))

    local gui = create("ScreenGui", {Name = options.Name or DEFAULT_NAME, IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling})
    window.Gui = gui window:_createTooltip()
    local root = create("Frame", {Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = ws, BackgroundTransparency = 1, Parent = gui})
    window.Root, window._basePosition, window._defaultSize, window.Scale = root, root.Position, ws, create("UIScale", {Parent = root})
    local shadow = createShadow(root, 24, 0.76) shadow.Visible = false window.Shadow = shadow

    local body = create("CanvasGroup", {Name = "Body", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.GlassTint, BackgroundTransparency = window.LiquidGlass and window.GlassOpacity or 0, BorderSizePixel = 0, Parent = root})
    window.Body, window._frontScale, window._bodyCorner = body, create("UIScale", {Name = "PortalScale", Scale = 1, Parent = body}), addCorner(body, UDim.new(0, BODY_RADIUS))
    window.BodyStroke = addStroke(body, Color3.new(1, 1, 1), 0.08, 1.5)
    window.BodyStrokeGradient = addFresnelGradient(window.BodyStroke, 42, 0.04, 0.52)
    window._frontAtmo = buildGlassAtmosphere(body, window)

    local sidebar = create("Frame", {Name = "Sidebar", Size = UDim2.new(0, 178, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = window.LiquidGlass and 0.62 or 0.3, BorderSizePixel = 0, ZIndex = 1, Parent = body})
    window._sidebar = sidebar
    create("Frame", {Position = UDim2.new(0, 178, 0, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.44, BorderSizePixel = 0, ZIndex = 2, Parent = body})
    local header = create("Frame", {Name = "Header", Size = UDim2.new(1, 0, 0, 76), BackgroundTransparency = 1, Parent = sidebar})
    local logoBadge = create("Frame", {Position = UDim2.fromOffset(16, 16), Size = UDim2.fromOffset(44, 44), BackgroundColor3 = Theme.Accent, BackgroundTransparency = 0.08, BorderSizePixel = 0, Parent = header})
    window._logoBadge = logoBadge addCorner(logoBadge, UDim.new(0, 13)) addStroke(logoBadge, Color3.new(1, 1, 1), 0.55, 1.2)
    local logo = create("ImageLabel", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "", ImageColor3 = Theme.OnAccent, ScaleType = Enum.ScaleType.Fit, Parent = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(26, 22), BackgroundTransparency = 1, Parent = logoBadge})})
    applyIcon(logo, options.Icon or Assets.Logo) window._logo = logo
    window._titleLabel = createLabel({Position = UDim2.fromOffset(70, 21), Size = UDim2.new(1, -78, 0, 20), Text = options.Title or "Frost Glass", TextSize = 19, FontFace = Fonts.Bold, Parent = header})
    window._subtitleLabel = createLabel({Position = UDim2.fromOffset(70, 42), Size = UDim2.new(1, -78, 0, 14), Text = options.Subtitle or "nebula interface", TextSize = 12, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = header})
    local tabList = create("ScrollingFrame", {Name = "Tabs", Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 1, -124), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = sidebar})
    window.TabList = tabList if isTouch then tabList:SetAttribute("NoDrag", true) end addPadding(tabList, 14, 14, 4, 4) create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = tabList})

    local indicator = create("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(150, 38), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false, ZIndex = 0, Parent = sidebar})
    addCorner(indicator, UDim.new(0, 12)) window._indicatorGradient = addGradient(indicator, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.14), Theme.Accent, 90) addStroke(indicator, Color3.new(1, 1, 1), 0.62, 1.2)
    addCorner(create("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(3, 18), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.12, BorderSizePixel = 0, ZIndex = 1, Parent = indicator}), UDim.new(1, 0))
    window.Indicator = indicator
    local lastCY = tabList.CanvasPosition.Y
    table.insert(window._frameSteps, function()
        local cy = tabList.CanvasPosition.Y if cy == lastCY or not window.CurrentTab or not window._introDone then return end lastCY = cy
        local iy, sc = window:_indicatorY(window.CurrentTab), window._in3D and 1 or math.max(window.Scale.Scale, 0.01)
        indicator.Visible, indicator.Position = iy > tabList.Position.Y.Offset and iy < tabList.Position.Y.Offset + tabList.AbsoluteSize.Y / sc, UDim2.fromOffset(14, iy)
    end)

    local footer = create("Frame", {Position = UDim2.new(0, 18, 1, -38), Size = UDim2.new(1, -36, 0, 22), BackgroundTransparency = 1, Parent = sidebar})
    local kc = create("Frame", {Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Card, BackgroundTransparency = 0.2, BorderSizePixel = 0, Parent = footer})
    addCorner(kc, UDim.new(0, 6)) addStroke(kc, Color3.new(1, 1, 1), 0.3) addPadding(kc, 8, 8)
    window._keyChipLabel = createLabel({Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = getKeyName(tk), TextSize = 11, FontFace = Fonts.Bold, TextColor3 = Theme.AccentText, TextTruncate = Enum.TextTruncate.None, Parent = kc})
    local hl = createLabel({Size = UDim2.new(1, -18, 1, 0), Text = isTouch and "tap icon" or "to hide", TextSize = 12, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = footer})
    local sd = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(6, 6), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = footer})
    addCorner(sd, UDim.new(1, 0)) window._statusDot = sd loopTween(sd, {BackgroundTransparency = 0.65}, 1.8)
    local function ph() hl.Position = UDim2.fromOffset(kc.AbsoluteSize.X / (window._in3D and 1 or math.max(window.Scale.Scale, 0.01)) + 8, 0) end
    kc:GetPropertyChangedSignal("AbsoluteSize"):Connect(ph) task.defer(ph)

    local content = create("Frame", {Name = "Content", Position = UDim2.fromOffset(179, 0), Size = UDim2.new(1, -179, 1, 0), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 1, Parent = body})
    window.Content = content
    window._outLayer = create("CanvasGroup", {Name = "TransitionOut", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 2, Parent = content})
    window._inLayer = create("CanvasGroup", {Name = "TransitionIn", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 3, Parent = content})

    local function chb(ox) local b = create("TextButton", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, ox, 0, 31), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = Theme.Card, BackgroundTransparency = 0.26, Text = "", AutoButtonColor = false, ZIndex = 10, Parent = content}) addCorner(b, UDim.new(1, 0)) local s = addStroke(b, Color3.new(1, 1, 1), 0.3, 1.2) attachPressFeedback(b) return b, s end
    local clB, clS = chb(-14)
    local clL = createLabel({Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, -1), Text = "×", TextSize = 24, FontFace = Fonts.Bold, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, ZIndex = 11, Parent = clB})
    bindHover(clB, function() tween(clB, {BackgroundTransparency = 0.06}, 0.14) tween(clS, {Color = Theme.StrokeHover, Transparency = 0}, 0.14) tween(clL, {TextColor3 = Theme.Error}, 0.14) end, function() tween(clB, {BackgroundTransparency = 0.26}, 0.22) tween(clS, {Color = Color3.new(1, 1, 1), Transparency = 0.3}, 0.22) tween(clL, {TextColor3 = Theme.Muted}, 0.22) end)
    bindClick(clB, function() window:Toggle(false) window:_hintReopen() end)
    window:_bindTooltip(clB, function() return "Hide  -  press " .. getKeyName(window.Keybind) .. " to show" end)

    local mnB, mnS = chb(-54) local mnC = createCaret(mnB, Theme.Muted, 16, 11)
    bindHover(mnB, function() tween(mnB, {BackgroundTransparency = 0.06}, 0.14) tween(mnS, {Color = Theme.StrokeHover, Transparency = 0}, 0.14) mnC:SetColor(Theme.Accent, 0.14) tween(mnC.Holder, {Position = UDim2.new(0.5, 0, 0.5, -2)}, 0.14) end, function() tween(mnB, {BackgroundTransparency = 0.26}, 0.22) tween(mnS, {Color = Color3.new(1, 1, 1), Transparency = 0.3}, 0.22) mnC:SetColor(Theme.Muted, 0.22) tween(mnC.Holder, {Position = UDim2.fromScale(0.5, 0.5)}, 0.22) end)
    bindClick(mnB, function() window:Collapse(true) end)
    window:_bindTooltip(mnB, "Collapse to top bar") window.MinimizeButton = mnB

    local crB, crS = chb(-94)
    local crI = create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, ImageColor3 = Theme.Muted, ScaleType = Enum.ScaleType.Fit, ZIndex = 11, Parent = crB})
    applyIcon(crI, "mouse-pointer-2") window.CloudCursorEnabled = false
    window._cursorIconSet = function(a) tween(crI, {ImageColor3 = a and Theme.Accent or Theme.Muted}, 0.2) tween(crS, {Color = a and Theme.Accent or Color3.new(1, 1, 1), Transparency = a and 0.06 or 0.3}, 0.2) if window._settingsSync.CloudCursor then window._settingsSync.CloudCursor(a) end end
    bindHover(crB, function() tween(crB, {BackgroundTransparency = 0.06}, 0.14) tween(crS, {Color = Theme.StrokeHover, Transparency = 0}, 0.14) end, function() tween(crB, {BackgroundTransparency = 0.26}, 0.22) tween(crS, {Color = window.CloudCursorEnabled and Theme.Accent or Color3.new(1, 1, 1), Transparency = window.CloudCursorEnabled and 0.06 or 0.3}, 0.22) end)
    bindClick(crB, function() playSound("Click") window:SetCloudCursor(not window.CloudCursorEnabled) end)
    bindRightClick(crB, function() playSound("Click") window:NextCursorStyle() end)
    window:_bindTooltip(crB, function() return (window.CloudCursorEnabled and "Frost cursor: on" or "Frost cursor: off") .. "  -  right-click style" end)
    if isTouch then crB.Visible = false end

    local stB, stS = chb(-134)
    local stI = create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(17, 17), BackgroundTransparency = 1, ImageColor3 = Theme.Muted, ScaleType = Enum.ScaleType.Fit, ZIndex = 11, Parent = stB})
    applyIcon(stI, "settings")
    if stI.Image == "" then stI:Destroy() stI = nil createLabel({Size = UDim2.fromScale(1, 1), Text = "⚙", TextSize = 17, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 11, Parent = stB}) end
    window._settingsIcon = stI
    bindHover(stB, function() tween(stB, {BackgroundTransparency = 0.06}, 0.14) tween(stS, {Color = Theme.StrokeHover, Transparency = 0}, 0.14) if stI then tween(stI, {ImageColor3 = Theme.Accent, Rotation = 90}, 0.38, Enum.EasingStyle.Exponential) end end, function() tween(stB, {BackgroundTransparency = 0.26}, 0.22) tween(stS, {Color = Color3.new(1, 1, 1), Transparency = 0.3}, 0.22) if stI then tween(stI, {ImageColor3 = Theme.Muted, Rotation = 0}, 0.38, Enum.EasingStyle.Exponential) end end)
    bindClick(stB, function() window:OpenSettings(true, stB) end)
    window:_bindTooltip(stB, "Open Settings") window.SettingsButton = stB

    local dockT = create("TextButton", {Name = "DockToggle", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -176, 0, 31), Size = UDim2.fromOffset(50, 28), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Text = "", AutoButtonColor = false, Active = true, Selectable = false, ZIndex = 10, Parent = content})
    window._dockTrack = dockT addCorner(dockT, UDim.new(1, 0)) addStroke(dockT, Color3.new(1, 1, 1), 0.35, 1.3)
    local dockK = create("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 26, 0.5, 0), Size = UDim2.fromOffset(20, 20), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Active = false, ZIndex = 11, Parent = dockT}) addCorner(dockK, UDim.new(1, 0))
    local dockD = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Active = false, ZIndex = 12, Parent = dockK}) addCorner(dockD, UDim.new(1, 0)) window._dockDot = dockD
    local ldt = 0
    local function tgD() local n = os.clock() if n - ldt < 0.08 then return end ldt = n local en = not window.CollapseEnabled playSound(en and "ToggleOn" or "ToggleOff") window:SetCollapseEnabled(en) if en then burstSparks(dockT, Theme.Accent) end end
    buttonClicks[dockT] = tgD dockT.Activated:Connect(function() nativeClickTimes[dockT] = os.clock() tgD() end) dockT.MouseButton1Click:Connect(function() nativeClickTimes[dockT] = os.clock() tgD() end)

    local function lhb(inst)
        local d, x = inst and 0 or 0.32, -14
        local function pl(b, w, ex) local p = UDim2.new(1, x, 0, 31) if d <= 0 then b.Position = p else tween(b, {Position = p}, d, Enum.EasingStyle.Exponential) end x -= (w + 6 + (ex or 0)) end
        pl(clB, 34) if mnB.Visible then pl(mnB, 34) end if crB.Visible then pl(crB, 34) end pl(stB, 34, 2) pl(dockT, 50)
        local rsv = math.abs(x) + 12 for _, t in ipairs(window.Tabs) do if t._titleLabel then t._titleLabel.Size = UDim2.new(1, -rsv, 0, 24) end if t._descLabel then t._descLabel.Size = UDim2.new(1, -rsv, 0, 16) end end
    end
    window._layoutHeaderButtons = lhb
    window._collapseUiSet = function(en, inst)
        local d = inst and 0 or 0.28
        tween(dockT, {BackgroundColor3 = en and Theme.Accent or Theme.Track}, d) tween(dockK, {Position = en and UDim2.new(0, 26, 0.5, 0) or UDim2.new(0, 4, 0.5, 0)}, d, Enum.EasingStyle.Exponential) tween(dockD, {BackgroundColor3 = en and Theme.Accent or Theme.Muted}, d)
        mnB.Visible = en lhb(inst) if window._settingsSync.CollapseEnabled then window._settingsSync.CollapseEnabled(en) end
    end
    window:_bindTooltip(dockT, function() return window.CollapseEnabled and "Taskbar collapse: on  -  click to turn off" or "Taskbar collapse: off  -  click to turn on" end)

    window:_buildSettingsBody(options)

    local nh = create("Frame", {Name = "Notifications", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -20), Size = UDim2.new(0, 280, 1, -40), BackgroundTransparency = 1, Parent = gui})
    table.insert(window._connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() nh.Size = UDim2.new(0, math.min(280, gui.AbsoluteSize.X - 40), 1, -40) end))
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 4), Parent = nh})
    window.NotifyHolder, window._notifyOrder, window._toasts, window.MaxNotifications = nh, 0, {}, options.MaxNotifications or 4
    window._effectLayer = create("Frame", {Name = "Effects", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 60, Parent = body})
    window.ClickEffect, window._controlsDirty = options.ClickEffect ~= false, true
    table.insert(window._connections, body.DescendantAdded:Connect(function(d) if d.Parent ~= window._effectLayer then window._controlsDirty = true end end))
    table.insert(window._connections, body.DescendantRemoving:Connect(function(d) if d.Parent ~= window._effectLayer then window._controlsDirty = true end end))
    table.insert(window._connections, window.SettingsBody.DescendantAdded:Connect(function(d) if d.Parent ~= window._settingsEffectLayer then window._controlsDirty = true end end))
    table.insert(window._connections, window.SettingsBody.DescendantRemoving:Connect(function(d) if d.Parent ~= window._settingsEffectLayer then window._controlsDirty = true end end))

    window:_createFeatureHUD(options) window:_enableLive3DStep() window:_bind3DInputFallback()
    window:_createTaskbar(options) window:_createBackdrop(options) window:_updateGlassAppearance() window:_updateBackdrop()
    window:_enableDrag() window:_enableClickEffects()
    window.MaxSize, window.KeepOnScreen = options.MaxSize, options.KeepOnScreen ~= false
    window:_enableResize(options.MinSize or Vector2.new(480, 360))
    local sav = options.ConfigurationSaving
    if type(sav) == "table" and sav.Enabled ~= false then window.ConfigFolder, window.ConfigName, window._autoSaveEnabled = sav.FolderName or DEFAULT_NAME, sav.FileName or "default", sav.AutoSave == true
    else window.ConfigFolder, window.ConfigName, window._autoSaveEnabled = DEFAULT_NAME, "default", false end
    table.insert(window._connections, UserInputService.InputBegan:Connect(function(i, pr)
        if pr then return end
        if i.KeyCode == Enum.KeyCode.Escape and window._dialog and window._dialog.Dismissable then window._dialog.Cancel() return end
        if i.UserInputType == Enum.UserInputType.Keyboard and i.KeyCode == window.Keybind then
            task.defer(function() local wc = window._consumedKey == i.KeyCode and os.clock() - (window._consumedAt or 0) < 0.2 window._consumedKey = nil if not wc and not window._destroyed then window:_toggleVisibility() end end)
        end
    end))
    pcall(function() if typeof(syn) == "table" and typeof(syn.protect_gui) == "function" then syn.protect_gui(gui) end end)
    gui.Parent = gp startPointerCalibration(gui)
    rootScale.Scale, body.GroupTransparency, window.BodyStroke.Transparency, root.Visible = 0.9, 1, 1, false
    window:_fitToScreen(true)
    table.insert(window._connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() window:_fitToScreen() window:_clampToScreen() end))
    if options.OpenButton ~= nil and options.OpenButton ~= false then window:_createOpenButton(type(options.OpenButton) == "table" and options.OpenButton or {}) end
    window:_createReopenButton(options)
    window._introDone, window._instanceKey, window._registry = false, instanceKey, reg
    if instanceMode ~= false then reg[instanceKey] = window end
    table.insert(Library.Windows, window)
    if options.Home then window:_buildHome(type(options.Home) == "table" and options.Home or {}) end
    local ld = options.Loading
    if type(ld) == "table" then options.LoadingDuration, options.LoadingText, options.LoadingSteps, options.LoadingTitle = ld.Duration or options.LoadingDuration, ld.Text or ld.Subtitle or options.LoadingText, ld.Steps or options.LoadingSteps, ld.Title or options.LoadingTitle ld = ld.Enabled ~= false end
    if ld == false then task.defer(function() window:_playIntro() end) else window:_showLoader(options) end
    window.CursorEverywhere, window.CollapseEnabled, window._onCollapseEnabled = options.CursorEverywhere ~= false, options.CollapseEnabled ~= false, options.OnCollapseEnabled
    window._collapseUiSet(window.CollapseEnabled, true)
    window._onCloudCursor, window.CursorStyle = options.OnCloudCursor, options.CursorStyle or "Random"
    if options.CloudCursor == true then window:SetCloudCursor(true) end
    if options.Background then window:SetBackground(options.Background) end
    window:_syncLoops()
    return window, false
end
Library.CreateWindow = Library.Window

function Window:_createFeatureHUD(options)
    local hud = create("CanvasGroup", {Name = "ActiveFeatureHUD", Position = options.HUDPosition or UDim2.new(0, 18, 0, isTouch and 68 or 18), Size = UDim2.fromOffset(isTouch and 172 or 188, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.GlassTint, BackgroundTransparency = 0.24, BorderSizePixel = 0, GroupTransparency = 1, Visible = false, ZIndex = 36, Parent = self.Gui})
    addCorner(hud, UDim.new(0, 12)) local hs = addStroke(hud, Color3.new(1, 1, 1), 0.14, 1.3) addFresnelGradient(hs, 42, 0.06, 0.54)
    createGlassBackdropBase(hud, -1, 1) createGlassGrain(hud, 0.93, 0) createGlassTopEdge(hud, 3, 0.14)
    local inn = create("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 2, Parent = hud})
    addPadding(inn, 10, 10, 8, 9) create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = inn})
    local hdr = create("Frame", {Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, LayoutOrder = 0, Parent = inn})
    local dot = create("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(6, 6), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = hdr})
    addCorner(dot, UDim.new(1, 0)) loopTween(dot, {BackgroundTransparency = 0.55}, 1.6)
    createLabel({Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -44, 1, 0), Text = "ACTIVE", TextSize = 10, FontFace = Fonts.Bold, TextColor3 = Theme.Text, Parent = hdr})
    local cc = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(20, 16), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = hdr})
    addCorner(cc, UDim.new(1, 0))
    local cl = createLabel({Size = UDim2.fromScale(1, 1), Text = "0", TextSize = 9, FontFace = Fonts.Bold, TextColor3 = Theme.OnAccent, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Parent = cc})
    local lf = create("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1, Parent = inn})
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3), Parent = lf})
    local el = createLabel({Size = UDim2.new(1, 0, 0, 16), Text = "Idle", TextSize = 11, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, LayoutOrder = 2, Parent = inn})
    local dr, go = false, Vector2.zero
    hud.InputBegan:Connect(function(i) if isPointerPress(i) and hud.Visible then dr, go = true, getPointerPosition() - hud.AbsolutePosition end end)
    table.insert(self._connections, UserInputService.InputChanged:Connect(function(i) if not dr or not isPointerMove(i) then return end local p = getPointerPosition() - go - self.Gui.AbsolutePosition hud.Position = UDim2.fromOffset(math.clamp(p.X, 4, math.max(self.Gui.AbsoluteSize.X - hud.AbsoluteSize.X - 4, 4)), math.clamp(p.Y, 4, math.max(self.Gui.AbsoluteSize.Y - hud.AbsoluteSize.Y - 4, 4))) end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(i) if isPointerPress(i) then dr = false end end))
    self._hud, self._hudList, self._hudCount, self._hudCountChip, self._hudDot, self._hudEmpty = hud, lf, cl, cc, dot, el
    if self.FeatureHUDEnabled then hud.Visible = true tween(hud, {GroupTransparency = 0}, 0.28) end
end
function Window:RefreshFeatureHUD()
    if not self._hudList then return end
    for _, r in ipairs(self._hudRows) do r:Destroy() end self._hudRows = {}
    local items = {}
    for _, e in ipairs(self._hudEntries) do
        local a = e.API
        if a and not a._destroyed then
            if e.Kind == "Toggle" and a.Value == true then table.insert(items, {Name = e.Name, Badge = "ON", Active = true})
            elseif e.Kind == "Keybind" and a.Value ~= nil and (a.Held == true or self.HUDShowKeybinds) then table.insert(items, {Name = e.Name, Badge = getKeyName(a.Value), Active = a.Held == true}) end
        end
    end
    local cnt = rawlen(items) self._hudCount.Text, self._hudEmpty.Visible = tostring(cnt), cnt == 0
    for idx, it in ipairs(items) do
        local row = create("Frame", {Size = UDim2.new(1, 0, 0, 22), BackgroundColor3 = Theme.Card, BackgroundTransparency = it.Active and 0.16 or 0.42, BorderSizePixel = 0, LayoutOrder = idx, Parent = self._hudList})
        addCorner(row, UDim.new(0, 6)) addStroke(row, Color3.new(1, 1, 1), it.Active and 0.3 or 0.55)
        createLabel({Position = UDim2.fromOffset(7, 0), Size = UDim2.new(1, -48, 1, 0), Text = it.Name, TextSize = 11, FontFace = it.Active and Fonts.Bold or Fonts.Regular, TextColor3 = it.Active and Theme.Text or Theme.Muted, Parent = row})
        local ch = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(0, 15), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = it.Active and Theme.Accent or Theme.Surface, BorderSizePixel = 0, Parent = row})
        addCorner(ch, UDim.new(0, 4)) addPadding(ch, 5, 5)
        createLabel({Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = it.Badge, TextSize = 9, FontFace = Fonts.Bold, TextColor3 = it.Active and Theme.OnAccent or Theme.Muted, TextTruncate = Enum.TextTruncate.None, Parent = ch})
        table.insert(self._hudRows, row)
    end
    if self._reopenStatusDot then self._reopenStatusDot.Visible = cnt > 0 or self._unread > 0 end
end
function Window:SetFeatureHUD(e)
    self.FeatureHUDEnabled = e == true if not self._hud then return end
    if self.FeatureHUDEnabled then self:RefreshFeatureHUD() self._hud.Visible = true tween(self._hud, {GroupTransparency = 0}, 0.28, Enum.EasingStyle.Exponential)
    else tween(self._hud, {GroupTransparency = 1}, 0.2) task.delay(0.22, function() if not self.FeatureHUDEnabled and self._hud then self._hud.Visible = false end end) end
    if self._settingsSync.FeatureHUD then self._settingsSync.FeatureHUD(self.FeatureHUDEnabled) end
end
function Window:SetHUDShowKeybinds(e) self.HUDShowKeybinds = e == true self:RefreshFeatureHUD() end

function Window:_activeFace() return self._showingSettings and self.SettingsBody or self.Body end
function Window:_syncShadowVisibility()
    if not self.Shadow then return end
    local show = (not self._in3D) and (not self.LiquidGlass) and (not self.HasCustomBg) and self.Open and (not self._animatingHide)
    self.Shadow.Visible = show if show then self.Shadow.Position, self.Shadow.ImageTransparency = UDim2.fromOffset(-24, -24), 0.76 end
end
function Window:_get3DGeometry()
    local cam = workspace.CurrentCamera if not cam then return nil end
    local vp, fov, dist = cam.ViewportSize, math.rad(cam.FieldOfView), 2.05
    local spp = (2 * dist * math.tan(fov * 0.5)) / math.max(vp.Y, 1)
    local bW, bH, fs = math.max(self.Root.Size.X.Offset, 100), math.max(self.Root.Size.Y.Offset, 100), self._fitScale or 1
    local pW, pH, cPx = bW * fs * spp, bH * fs * spp, self._centerPx or (vp * 0.5)
    return cam, vp, dist, spp, bW, bH, pW, pH, math.max(pH * 0.03, 0.022), (cPx.X - vp.X * 0.5) * spp, -(cPx.Y - vp.Y * 0.5) * spp, cPx
end
function Window:GetFacePointer()
    if self._in3D and self._rig3D and self._rig3D.Part and self._rig3D.Part.Parent then
        local cam = workspace.CurrentCamera
        if cam then
            local raw, part = UserInputService:GetMouseLocation(), self._rig3D.Part
            local fCF, fN = part.CFrame, -part.CFrame.LookVector
            local ray = cam:ViewportPointToRay(raw.X, raw.Y)
            local dn = ray.Direction:Dot(fN)
            if math.abs(dn) > 0.0001 then
                local t = ((fCF.Position + fN * (part.Size.Z * 0.5)) - ray.Origin):Dot(fN) / dn
                if t > 0 then local lh, cv = fCF:PointToObjectSpace(ray.Origin + ray.Direction * t), self._rig3D.FrontGui.CanvasSize return Vector2.new((lh.X / math.max(part.Size.X, 0.001) + 0.5) * cv.X, (0.5 - lh.Y / math.max(part.Size.Y, 0.001)) * cv.Y) end
            end
        end
    end
    return getPointerPosition()
end
function Window:_ensure3DRig()
    if self._rig3D then return self._rig3D end
    local f = create("Folder", {Name = self._windowName .. "_3DRig", Parent = self._guiParent})
    local p = Instance.new("Part") p.Name, p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Transparency, p.Size = "FrostGlassSlab", true, false, true, false, false, 1, Vector3.new(2, 1.5, 0.04)
    local fg = create("SurfaceGui", {Name = "FrontFace", Adornee = p, Face = Enum.NormalId.Back, AlwaysOnTop = true, Active = true, LightInfluence = 0, ResetOnSpawn = false, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = Vector2.new(640, 480), ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false, Parent = f})
    local function mE(n, fc, hz) local eg = create("SurfaceGui", {Name = n, Adornee = p, Face = fc, AlwaysOnTop = true, LightInfluence = 0, ResetOnSpawn = false, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = hz and Vector2.new(480, 18) or Vector2.new(18, 480), Enabled = false, Parent = f}) create("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, rgb(252, 252, 254)), ColorSequenceKeypoint.new(0.45, rgb(206, 206, 212)), ColorSequenceKeypoint.new(1, rgb(252, 252, 254))}), Rotation = hz and 0 or 90, Parent = create("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.22, BorderSizePixel = 0, Parent = eg})}) return eg end
    self._rig3D = {Folder = f, Part = p, FrontGui = fg, LeftEdge = mE("LeftEdge", Enum.NormalId.Left, false), RightEdge = mE("RightEdge", Enum.NormalId.Right, false), TopEdge = mE("TopEdge", Enum.NormalId.Top, true), BottomEdge = mE("BottomEdge", Enum.NormalId.Bottom, true)}
    return self._rig3D
end
function Window:_enterLive3D()
    if self._in3D or self._destroyed or self._animatingHide then return false end
    local cam = workspace.CurrentCamera if not cam then return false end
    local rig = self:_ensure3DRig() local _, _, _, _, bW, bH = self:_get3DGeometry()
    rig.FrontGui.CanvasSize = Vector2.new(bW, bH)
    self.Body.Parent, self.SettingsBody.Parent, self.Body.Size, self.SettingsBody.Size = rig.FrontGui, rig.FrontGui, UDim2.fromScale(1, 1), UDim2.fromScale(1, 1)
    self.Body.Visible, self.SettingsBody.Visible, rig.FrontGui.Enabled, rig.Part.Parent, self._in3D, self._controlsDirty = not self._showingSettings, self._showingSettings, true, cam, true, true
    self:_syncShadowVisibility() self:_updateBackdrop() return true
end
function Window:_exitLive3D()
    if not self._in3D then return end self._in3D = false
    if self._hovered3D then local h = buttonHovers[self._hovered3D] if h and h.Leave then safeCall(h.Leave) end self._hovered3D = nil end
    self.Body.Parent, self.SettingsBody.Parent, self.Body.Size, self.SettingsBody.Size = self.Root, self.Root, UDim2.fromScale(1, 1), UDim2.fromScale(1, 1)
    self.Body.Visible, self.SettingsBody.Visible = not self._showingSettings, self._showingSettings
    if self._rig3D then self._rig3D.FrontGui.Enabled, self._rig3D.LeftEdge.Enabled, self._rig3D.RightEdge.Enabled, self._rig3D.TopEdge.Enabled, self._rig3D.BottomEdge.Enabled, self._rig3D.Part.Parent = false, false, false, false, false, nil end
    self._tiltPitch, self._tiltYaw, self._hoverLift = 0, 0, 0
    if self.BodyStrokeGradient then self.BodyStrokeGradient.Rotation = 42 end if self.SettingsStrokeGradient then self.SettingsStrokeGradient.Rotation = 138 end
    self._controlsDirty = true self:_syncShadowVisibility() self:_updateBackdrop()
end

function Window:_enableLive3DStep()
    local gp = Vector2.zero
    table.insert(self._frameSteps, function(dt)
        if not self.Open or not self._introDone or self._destroyed or self._animatingHide then return end
        local cam = workspace.CurrentCamera
        local want = self.Mode3D == "Mouse Tilt (from 3D)" and cam ~= nil
        if want and not self._in3D then self:_enterLive3D() elseif not want and self._in3D then self:_exitLive3D() end
        if not self._in3D then return end
        local aa, ag = self._showingSettings and self._backAtmo or self._frontAtmo, self._showingSettings and self.SettingsStrokeGradient or self.BodyStrokeGradient
        local ptr, vp = getPointerPosition(), cam.ViewportSize
        local cp = self._centerPx or (vp * 0.5)
        local hw, hh = math.max((self.Root.Size.X.Offset * (self._fitScale or 1)) * 0.5, 100), math.max((self.Root.Size.Y.Offset * (self._fitScale or 1)) * 0.5, 100)
        local nx, ny = math.clamp((ptr.X - cp.X) / math.max(hw * 1.4, 220), -1, 1), math.clamp((ptr.Y - cp.Y) / math.max(hh * 1.4, 180), -1, 1)
        gp = gp:Lerp(Vector2.new(nx, ny), 1 - math.exp(-dt * 10))
        if aa and self.LiquidGlass then local gs = math.min(self.TiltStrength, 1.4) aa.Glare.Position = UDim2.fromScale(math.clamp(0.5 + gp.X * 0.42 * gs, 0.05, 0.95), math.clamp(0.5 + gp.Y * 0.42 * gs, 0.05, 0.95)) aa.GlareSecondary.Position = UDim2.fromScale(math.clamp(0.5 - gp.X * 0.36 * gs, 0.05, 0.95), math.clamp(0.5 - gp.Y * 0.36 * gs, 0.05, 0.95)) if aa.InnerGrad then aa.InnerGrad.Rotation = math.deg(math.atan2(gp.Y, gp.X)) + 205 end end
        if ag then ag.Rotation = math.deg(math.atan2(gp.Y, gp.X)) + 135 end
        if self._rig3D and self._rig3D.Part.Parent then
            local _, _, dist, _, bW, bH, pW, pH, pT, oX, oY = self:_get3DGeometry() local rig = self._rig3D
            if rig.FrontGui.CanvasSize.X ~= bW or rig.FrontGui.CanvasSize.Y ~= bH then rig.FrontGui.CanvasSize = Vector2.new(bW, bH) end
            rig.Part.Size = Vector3.new(pW, pH, pT)
            local ty, tp = -nx * math.rad(11.5) * self.TiltStrength, ny * math.rad(8.5) * self.TiltStrength
            if self._draggingControl or isTouch then ty *= 0.2 tp *= 0.2 end
            local ta = 1 - math.exp(-dt * 11)
            self._tiltYaw, self._tiltPitch = self._tiltYaw + (ty - self._tiltYaw) * ta, self._tiltPitch + (tp - self._tiltPitch) * ta
            self._hoverLift += (((math.abs(ptr.X - cp.X) <= hw and math.abs(ptr.Y - cp.Y) <= hh) and 0.04 or 0) - self._hoverLift) * ta
            local tl = CFrame.fromEulerAnglesYXZ(self._tiltPitch, self._tiltYaw, 0)
            rig.Part.CFrame = cam.CFrame * CFrame.new(oX, oY, -(dist - self._hoverLift)) * tl
            local ln = tl.LookVector
            rig.LeftEdge.Enabled, rig.RightEdge.Enabled, rig.TopEdge.Enabled, rig.BottomEdge.Enabled = ln.X > 0.025, ln.X < -0.025, ln.Y > 0.025, ln.Y < -0.025
            if not isTouch and not self._transitioning and (os.clock() - lastNativeHoverAt) > 0.22 then
                local tb = self:_findTopControl(self:GetFacePointer(), true)
                if tb ~= self._hovered3D then if self._hovered3D then local p = buttonHovers[self._hovered3D] if p and p.Leave then safeCall(p.Leave) end end self._hovered3D = tb if tb then local c = buttonHovers[tb] if c and c.Enter then safeCall(c.Enter) end end end
            end
        end
    end)
end

local function isPointInside(pt, o) local p, s = o.AbsolutePosition, o.AbsoluteSize return pt.X >= p.X and pt.X <= p.X + s.X and pt.Y >= p.Y and pt.Y <= p.Y + s.Y end
local function isRegionVisible(o, bd, pt) local c = o while c and c ~= bd and c:IsA("GuiObject") do if not c.Visible then return false end local p = c.Parent if p and p ~= bd and p:IsA("GuiObject") and (p.ClipsDescendants or p:IsA("ScrollingFrame")) and not isPointInside(pt, p) then return false end c = p end return true end
function Window:_findTopControl(pt, bo)
    local f = self:_activeFace() if not f then return nil end local bO, bS = nil, -1
    local function w(p, d) for _, c in ipairs(p:GetChildren()) do if c:IsA("GuiObject") and c.Visible then local m = bo and (c:IsA("GuiButton") or c:IsA("TextBox")) or c:IsA("ScrollingFrame") if m and isPointInside(pt, c) and isRegionVisible(c, f, pt) then local s = c.ZIndex * 1000 + d if s >= bS then bS, bO = s, c end end w(c, d + 1) end end end
    w(f, 1) return bO
end
function Window:_bind3DInputFallback()
    local pb, ls = nil, 0
    table.insert(self._connections, UserInputService.InputBegan:Connect(function(i)
        if not self._in3D or self._transitioning or not self.Open or self._destroyed or self._animatingHide then return end
        local isL, isR = isPointerPress(i), i.UserInputType == Enum.UserInputType.MouseButton2 if not isL and not isR then return end
        local fp = self:GetFacePointer() if not isPointInside(fp, self:_activeFace()) then return end
        local hit = self:_findTopControl(fp, true) if not hit then return end
        local pa = os.clock()
        if isR then task.defer(function() if self._destroyed or not self._in3D then return end local r = buttonRightClicks[hit] if r then safeCall(r) elseif type(firesignal) == "function" then pcall(firesignal, hit.MouseButton2Click) end end) return end
        if hit:IsA("TextBox") then task.defer(function() if hit.Parent and not hit:IsFocused() then hit:CaptureFocus() end end) return end
        pb = hit task.defer(function() if self._destroyed or not self._in3D then return end if lastControlPress < pa - 0.004 then lastControlPress = os.clock() local p = buttonPresses[hit] if p then safeCall(p, i) end end end)
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(i)
        if not isPointerPress(i) or not pb then return end
        local b, ra, ins = pb, os.clock(), pb.Parent and isPointInside(self:GetFacePointer(), pb) pb = nil
        task.defer(function() if self._destroyed or not self._in3D or not ins then return end local ln = nativeClickTimes[b] or 0 if ra - ln > 0.08 and (os.clock() - ln) > 0.08 then local c = buttonClicks[b] if c then safeCall(c) elseif type(firesignal) == "function" then pcall(firesignal, b.MouseButton1Click) end end end)
    end))
    table.insert(self._connections, UserInputService.InputChanged:Connect(function(i)
        if not self._in3D or self._transitioning or not self.Open or self._destroyed or i.UserInputType ~= Enum.UserInputType.MouseWheel then return end
        local n = os.clock() if n - ls < 0.008 then return end ls = n
        local sc = self:_findTopControl(self:GetFacePointer(), false) if sc and sc:IsA("ScrollingFrame") then sc.CanvasPosition = Vector2.new(0, math.clamp(sc.CanvasPosition.Y - i.Position.Z * 52, 0, math.max(sc.AbsoluteCanvasSize.Y - sc.AbsoluteSize.Y, 0))) end
    end))
end

function Window:_updateGlassAppearance()
    local go, pbg = self.LiquidGlass, (not self.LiquidGlass) and self.HasCustomBg
    local ba, ca = pbg and 1 or (go and self.GlassOpacity or 0), go and math.clamp(self.GlassOpacity + 0.08, 0.08, 0.68) or (self.HasCustomBg and 0.24 or 0)
    if self.Body then self.Body.BackgroundTransparency = ba end if self.SettingsBody then self.SettingsBody.BackgroundTransparency = ba end
    if self._sidebar then self._sidebar.BackgroundTransparency = pbg and 0.72 or (go and math.clamp(0.46 + self.GlassOpacity * 0.5, 0.42, 0.86) or 0.26) end
    local function upd(a)
        if not a then return end
        if pbg then a.Base.Visible, a.NebulaA.Visible, a.NebulaB.Visible, a.SheenBand.Visible, a.Glare.Visible, a.GlareSecondary.Visible = false, false, false, false, false, false if a.Grain then a.Grain.Visible = false end a.InnerStroke.Transparency, a.TopBevel.BackgroundTransparency, a.BgImage.ImageTransparency, a.BgImage.ScaleType, a.BgImage.Visible = 0.82, 1, 1 - self.BgOpacity, self.BgScaleType, true return end
        a.Base.Visible = true
        local ss = go and (self.HasCustomBg and 1.38 or math.clamp(0.85 + self.GlassOpacity * 0.85, 0.5, 1.5)) or 0
        a.BaseGradient.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, math.clamp(0.4 * ss, 0, 0.96)), NumberSequenceKeypoint.new(0.52, math.clamp(0.6 * ss, 0, 0.96)), NumberSequenceKeypoint.new(1, math.clamp(0.48 * ss, 0, 0.96))})
        a.NebulaA.Visible, a.NebulaB.Visible, a.Glare.Visible, a.GlareSecondary.Visible, a.SheenBand.Visible = go and effectsEnabled, go and effectsEnabled, go and effectsEnabled, go and effectsEnabled, go
        if a.Grain then a.Grain.Visible = go end
        a.InnerStroke.Transparency, a.TopBevel.BackgroundTransparency, a.BgImage.ImageTransparency, a.BgImage.ScaleType, a.BgImage.Visible = go and 0.3 or 0.85, go and 0.12 or 1, 1 - self.BgOpacity, self.BgScaleType, self.HasCustomBg
    end
    upd(self._frontAtmo) upd(self._backAtmo)
    for i = rawlen(self._glassCards), 1, -1 do local e = self._glassCards[i] if e.Frame and e.Frame.Parent then e.Frame.BackgroundTransparency = ca if e.Edge then e.Edge.BackgroundTransparency = go and 0.16 or 1 end else table.remove(self._glassCards, i) end end
    self:_syncShadowVisibility()
end
function Window:_applyAccentTheme()
    if self._indicatorGradient then self._indicatorGradient.Color = ColorSequence.new(Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.14), Theme.Accent) end
    if self._logoBadge then self._logoBadge.BackgroundColor3 = Theme.Accent end if self._logo then self._logo.ImageColor3 = Theme.OnAccent end
    if self._statusDot then self._statusDot.BackgroundColor3 = Theme.Accent end if self._taskbarLogo then self._taskbarLogo.ImageColor3 = Theme.Accent end
    if self._dockTrack and self.CollapseEnabled then self._dockTrack.BackgroundColor3 = Theme.Accent end if self._dockDot and self.CollapseEnabled then self._dockDot.BackgroundColor3 = Theme.Accent end
    if self._keyChipLabel then self._keyChipLabel.TextColor3 = Theme.AccentText end if self._settingsBadgeIcon then self._settingsBadgeIcon.ImageColor3 = Theme.Accent end
    if self._settingsScroll then self._settingsScroll.ScrollBarImageColor3 = Theme.Accent end if self._hudCountChip then self._hudCountChip.BackgroundColor3 = Theme.Accent end
    if self._hudCount then self._hudCount.TextColor3 = Theme.OnAccent end if self._hudDot then self._hudDot.BackgroundColor3 = Theme.Accent end
    if self._reopenLogo then self._reopenLogo.ImageColor3 = Theme.Accent end if self._reopenStatusDot then self._reopenStatusDot.BackgroundColor3 = Theme.Accent end
    for _, t in ipairs(self.Tabs) do if t.List then t.List.ScrollBarImageColor3 = Theme.Accent end if self.CurrentTab == t and t._setTaskbarActive then t._setTaskbarActive(true) end end
    if self._accentPaintCallbacks then for _, fn in ipairs(self._accentPaintCallbacks) do fn() end end self:RefreshFeatureHUD()
end

function Window:SetLiquidGlass(e) self.LiquidGlass = e ~= false self:_updateGlassAppearance() self:_updateBackdrop() end
function Window:SetBlurSize(s) self.BlurSize = math.clamp(tonumber(s) or 16, 0, 32) if self._blur and self._blur.Enabled then tween(self._blur, {Size = self.BlurSize}, 0.2) end end
function Window:SetGlassOpacity(v) self.GlassOpacity = math.clamp(tonumber(v) or 0.34, 0, 0.72) self:_updateGlassAppearance() end
function Window:SetBackgroundOpacity(v) self.BgOpacity = math.clamp(tonumber(v) or 0.85, 0, 1) self:_updateGlassAppearance() end
function Window:SetBackgroundScaleType(m) local map = {Stretch = Enum.ScaleType.Stretch, Fit = Enum.ScaleType.Fit, Crop = Enum.ScaleType.Crop, Tile = Enum.ScaleType.Tile} if type(m) == "string" and map[m] then self.BgScaleName, self.BgScaleType = m, map[m] elseif typeof(m) == "EnumItem" then self.BgScaleType = m else self.BgScaleName, self.BgScaleType = "Stretch", Enum.ScaleType.Stretch end self:_updateGlassAppearance() end
function Window:_refreshCacheLabel() if not self._cacheDescLabel then return end local c, b = getMediaCacheStats() self._cacheDescLabel.Text = string.format("%d %s · %s cached  ·  tap to clear", c, c == 1 and "file" or "files", formatBytes(b)) end
function Window:ClearMediaCache()
    local ok, d, f = clearMediaCache()
    if ok then if self.HasCustomBg and not (self.BgSource:find("^rbxassetid://") or self.BgSource:find("^%d+$")) then self:ClearBackground() end self:_refreshCacheLabel() self:Notify({Title = "Media cache cleared", Content = string.format("Removed %d %s (%s)", d, d == 1 and "file" or "files", formatBytes(f)), Type = "Success", Duration = 2.8})
    else self:Notify({Title = "Cache clear failed", Content = tostring(d), Type = "Error", Duration = 3}) end
end
function Window:ClearBackground() self._bgToken += 1 self.BgSource, self.HasCustomBg = "", false if self._frontAtmo then self._frontAtmo.BgImage.Image, self._frontAtmo.BgImage.Visible = "", false end if self._backAtmo then self._backAtmo.BgImage.Image, self._backAtmo.BgImage.Visible = "", false end self:_updateGlassAppearance() end
function Window:SetBackground(src)
    self._bgToken += 1 local tk = self._bgToken src = tostring(src or ""):gsub("^%s+", ""):gsub("%s+$", "") if src == "" then self:ClearBackground() return end
    self.BgSource = src self:Notify({Title = "Loading background", Content = "Fetching & decoding media...", Type = "Info", Duration = 2.4})
    local function ic() return self._destroyed or self._bgToken ~= tk end
    task.spawn(function()
        local res, err = resolveBackgroundMedia(src, ic) if ic() then return end
        if not res then self:Notify({Title = "Background failed", Content = tostring(err), Type = "Error", Duration = 4}) return end
        self.HasCustomBg = true self:_updateGlassAppearance() self:_refreshCacheLabel()
        if res.Kind == "Image" then self._frontAtmo.BgImage.Image, self._backAtmo.BgImage.Image, self._frontAtmo.BgImage.Visible, self._backAtmo.BgImage.Visible = res.Asset, res.Asset, true, true task.spawn(function() pcall(ContentProvider.PreloadAsync, ContentProvider, {self._frontAtmo.BgImage}) end) self:Notify({Title = "Background applied", Content = "Media stretched across frame", Type = "Success", Duration = 2.6})
        else local fr, pl = res.Frames, {} for i, f in ipairs(fr) do pl[i] = f.Asset end task.spawn(function() pcall(ContentProvider.PreloadAsync, ContentProvider, pl) end) self:Notify({Title = "GIF background active", Content = "Decoded " .. tostring(rawlen(fr)) .. " frames", Type = "Success", Duration = 2.8}) local i, ct = 1, rawlen(fr) while not ic() and ct > 0 do if self.Open then local f = fr[i] self._frontAtmo.BgImage.Image, self._backAtmo.BgImage.Image = f.Asset, f.Asset i = i % ct + 1 task.wait(math.max(f.Delay or 0.08, 0.03)) else task.wait(0.2) end end end
    end)
end

function Window:Set3DMode(m)
    m = normalizeMode3D(m) self.Mode3D = m
    if self._settingsModeBadge then self._settingsModeBadge.Text = m == "Flat 2D" and "FLAT 2D" or "3D TILT" end
    if m == "Flat 2D" and self._in3D then self:_exitLive3D() elseif m == "Mouse Tilt (from 3D)" and not self._in3D and self.Open and self._introDone and not self._animatingHide then self:_enterLive3D() end
    self:_syncShadowVisibility() self:_updateBackdrop()
end
function Window:SetTiltStrength(v) self.TiltStrength = math.clamp(tonumber(v) or 1, 0, 2) end
function Window:SetUserScale(s) self.UserScale = math.clamp(tonumber(s) or 1, 0.7, 1.25) self:_fitToScreen() self:_clampToScreen() end
function Window:ApplyAccentTheme(nc) if typeof(nc) == "Color3" then Library:SetAccent(nc) elseif ACCENT_PRESETS[nc] then self.AccentName = nc Library:SetAccent(ACCENT_PRESETS[nc]) end end
function Window:SaveUIPrefs()
    if not canUseFiles() then return false, "file API unavailable" end
    return pcall(function() ensureCacheFolder() writefile(getPrefsPath(), HttpService:JSONEncode({LiquidGlass = self.LiquidGlass, GlassOpacity = self.GlassOpacity, BlurSize = self.BlurSize, ScreenEffects = self.ScreenEffects, Effects = effectsEnabled, Mode3D = self.Mode3D, TiltStrength = self.TiltStrength, AccentName = self.AccentName, UserScale = self.UserScale, BgSource = self.BgSource, BgOpacity = self.BgOpacity, BgScaleName = self.BgScaleName, FeatureHUDEnabled = self.FeatureHUDEnabled, HUDShowKeybinds = self.HUDShowKeybinds, SoundsEnabled = Library.SoundsEnabled, SoundVolume = Library.SoundVolume, CollapseEnabled = self.CollapseEnabled, KeepOnScreen = self.KeepOnScreen})) end)
end
function Window:LoadUIPrefs()
    if not canUseFiles() or not isfile(getPrefsPath()) then return false, "No saved UI prefs found" end
    local ok, d = pcall(function() return HttpService:JSONDecode(readfile(getPrefsPath())) end) if not ok or type(d) ~= "table" then return false, "Invalid UI prefs file" end
    if d.AccentName then self:ApplyAccentTheme(d.AccentName) end if d.LiquidGlass ~= nil then self:SetLiquidGlass(d.LiquidGlass) end if d.GlassOpacity ~= nil then self:SetGlassOpacity(d.GlassOpacity) end if d.BlurSize ~= nil then self:SetBlurSize(d.BlurSize) end if d.ScreenEffects ~= nil then self:SetScreenEffects(d.ScreenEffects) end if d.Effects ~= nil then Library:SetEffects(d.Effects) end if d.Mode3D then self:Set3DMode(d.Mode3D) end if d.TiltStrength ~= nil then self:SetTiltStrength(d.TiltStrength) end if d.UserScale ~= nil then self:SetUserScale(d.UserScale) end if d.BgOpacity ~= nil then self:SetBackgroundOpacity(d.BgOpacity) end if d.BgScaleName then self:SetBackgroundScaleType(d.BgScaleName) end if type(d.BgSource) == "string" and string.len(d.BgSource) > 0 then self:SetBackground(d.BgSource) end if d.HUDShowKeybinds ~= nil then self:SetHUDShowKeybinds(d.HUDShowKeybinds) end if d.FeatureHUDEnabled ~= nil then self:SetFeatureHUD(d.FeatureHUDEnabled) end if d.SoundsEnabled ~= nil then Library:SetSoundEnabled(d.SoundsEnabled) end if d.SoundVolume ~= nil then Library:SetSoundVolume(d.SoundVolume) end if d.CollapseEnabled ~= nil then self:SetCollapseEnabled(d.CollapseEnabled) end if d.KeepOnScreen ~= nil then self:SetKeepOnScreen(d.KeepOnScreen) end return true
end

function Window:_spawnPortalFX(layer, originButton, incoming)
    if not effectsEnabled or not layer or not layer.Parent then return end
    local origin = Vector2.new(layer.AbsoluteSize.X * (incoming and 0.72 or 0.14), 31)
    if originButton and originButton.Parent then origin = ((originButton.AbsolutePosition + originButton.AbsoluteSize * 0.5) - layer.AbsolutePosition) / (self._in3D and 1 or math.max(self.Scale.Scale, 0.01)) end
    local md = math.max(layer.AbsoluteSize.X, layer.AbsoluteSize.Y) * 2.1
    local iris = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(origin.X, origin.Y), Size = UDim2.fromOffset(18, 18), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.65, BorderSizePixel = 0, ZIndex = 92, Parent = layer})
    addCorner(iris, UDim.new(1, 0)) local is = addStroke(iris, Color3.new(1, 1, 1), 0.1, 2.5)
    tween(iris, {Size = UDim2.fromOffset(md, md), BackgroundTransparency = 1}, 0.58, Enum.EasingStyle.Exponential) tween(is, {Transparency = 1, Thickness = 0.5}, 0.58, Enum.EasingStyle.Exponential)
    local cur = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(incoming and -0.25 or 1.25, 0.5), Size = UDim2.new(0, 190, 1.9, 0), Rotation = 18, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.42, BorderSizePixel = 0, ZIndex = 93, Parent = layer})
    create("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.15), NumberSequenceKeypoint.new(1, 1)}), Parent = cur})
    tween(cur, {Position = UDim2.fromScale(incoming and 1.25 or -0.25, 0.5)}, 0.52, Enum.EasingStyle.Exponential)
    task.delay(0.62, function() iris:Destroy() cur:Destroy() end)
end
function Window:_cascadeSettingsCards()
    local sc = self._settingsScroll if not sc then return end local i = 0
    for _, c in ipairs(sc:GetChildren()) do if c:IsA("GuiObject") and c.Visible then local s = c:FindFirstChild("CascadeScale") or create("UIScale", {Name = "CascadeScale", Parent = c}) s.Scale = 0.96 task.delay(math.min(i * 0.018, 0.24), function() if s.Parent then tween(s, {Scale = 1}, 0.36, Enum.EasingStyle.Exponential) end end) i += 1 end end
end
function Window:OpenSettings(toS, ob)
    if self._destroyed or not self._introDone or not self.Open or self._transitioning or self._animatingHide then return end
    if toS == nil then toS = not self._showingSettings else toS = toS == true end if toS == self._showingSettings then return end
    self._transitioning = true self:_hideTooltip() playSound(toS and "SettingsOpen" or "SettingsClose")
    local oF, iF = self._showingSettings and self.SettingsBody or self.Body, toS and self.SettingsBody or self.Body
    local oSc, iSc = self._showingSettings and self._backScale or self._frontScale, toS and self._backScale or self._frontScale
    local oSt, iSt = self._showingSettings and self.SettingsStroke or self.BodyStroke, toS and self.SettingsStroke or self.BodyStroke
    iF.GroupTransparency, iSt.Transparency, iSc.Scale, iF.ZIndex, oF.ZIndex, iF.Visible = 1, 1, 1.045, 2, 1, true
    self:_spawnPortalFX((toS and self._backAtmo or self._frontAtmo).PortalLayer, ob, toS)
    if toS then self:_refreshCacheLabel() self:_cascadeSettingsCards() end
    tween(oSc, {Scale = 0.94}, 0.34, Enum.EasingStyle.Exponential) tween(oF, {GroupTransparency = 1}, 0.28, Enum.EasingStyle.Quad) tween(oSt, {Transparency = 1}, 0.22)
    task.delay(0.06, function() if self._destroyed then return end tween(iSc, {Scale = 1}, 0.44, Enum.EasingStyle.Exponential) tween(iF, {GroupTransparency = 0}, 0.34, Enum.EasingStyle.Exponential) tween(iSt, {Transparency = 0.08}, 0.32) end)
    task.delay(0.46, function() if self._destroyed then return end oF.Visible, oF.GroupTransparency, oSc.Scale, oSt.Transparency, iF.ZIndex = false, 0, 1, 0.08, 1 self._showingSettings, self._transitioning, self._controlsDirty = toS, false, true self:_syncLoops() end)
end
Window.Flip = Window.OpenSettings
function Window:ToggleSettings() self:OpenSettings(not self._showingSettings) end

function Window:_buildSettingsBody(options)
    local sb = create("CanvasGroup", {Name = "SettingsBody", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.GlassTint, BackgroundTransparency = self.LiquidGlass and self.GlassOpacity or 0, BorderSizePixel = 0, Visible = false, Parent = self.Root})
    self.SettingsBody, self._backScale, self._settingsCorner = sb, create("UIScale", {Name = "PortalScale", Scale = 1, Parent = sb}), addCorner(sb, UDim.new(0, BODY_RADIUS))
    self.SettingsStroke = addStroke(sb, Color3.new(1, 1, 1), 0.08, 1.5) self.SettingsStrokeGradient = addFresnelGradient(self.SettingsStroke, 138, 0.04, 0.52)
    self._backAtmo = buildGlassAtmosphere(sb, self)
    self._settingsEffectLayer = create("Frame", {Name = "SettingsEffects", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 60, Parent = sb})
    self._accentPaintCallbacks = {}
    local hb = create("Frame", {Name = "SettingsHeader", Size = UDim2.new(1, 0, 0, 66), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.64, BorderSizePixel = 0, ZIndex = 2, Parent = sb})
    create("Frame", {AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.44, BorderSizePixel = 0, ZIndex = 3, Parent = hb})
    local bb = create("TextButton", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 16, 0.5, 0), Size = UDim2.fromOffset(78, 34), BackgroundColor3 = Theme.Card, BackgroundTransparency = 0.24, Text = "", AutoButtonColor = false, ZIndex = 10, Parent = hb})
    attachPressFeedback(bb) addCorner(bb, UDim.new(1, 0)) local bbs = addStroke(bb, Color3.new(1, 1, 1), 0.3, 1.2)
    createIcon(bb, "arrow-left", Theme.Text, UDim2.new(0, 12, 0.5, 0)) createLabel({Position = UDim2.fromOffset(33, 0), Size = UDim2.new(1, -40, 1, 0), Text = "Back", TextSize = 13, ZIndex = 11, Parent = bb})
    bindHover(bb, function() tween(bb, {BackgroundTransparency = 0.08}, 0.14) tween(bbs, {Color = Theme.StrokeHover, Transparency = 0}, 0.14) end, function() tween(bb, {BackgroundTransparency = 0.24}, 0.22) tween(bbs, {Color = Color3.new(1, 1, 1), Transparency = 0.3}, 0.22) end)
    bindClick(bb, function() self:OpenSettings(false, bb) end) self:_bindTooltip(bb, "Return to main panel")
    local bd = create("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 108, 0.5, 0), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.2, BorderSizePixel = 0, ZIndex = 4, Parent = hb}) addCorner(bd, UDim.new(0, 10)) addStroke(bd, Color3.new(1, 1, 1), 0.25)
    local _, bi = createIcon(bd, "sliders-horizontal", Theme.Accent, UDim2.new(0.5, -8, 0.5, 0)) self._settingsBadgeIcon = bi
    createLabel({Position = UDim2.fromOffset(152, 14), Size = UDim2.new(1, -240, 0, 20), Text = "Settings", TextSize = 18, FontFace = Fonts.Bold, ZIndex = 4, Parent = hb})
    createLabel({Position = UDim2.fromOffset(152, 35), Size = UDim2.new(1, -240, 0, 15), Text = "Frost Glass  ·  Media  ·  3D", TextSize = 12, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, ZIndex = 4, Parent = hb})
    local mt = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -56, 0.5, 0), Size = UDim2.fromOffset(64, 22), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, ZIndex = 4, Parent = hb}) addCorner(mt, UDim.new(0, 6)) addStroke(mt, Color3.new(1, 1, 1), 0.35)
    local mtl = createLabel({Size = UDim2.fromScale(1, 1), Text = self.Mode3D == "Flat 2D" and "FLAT 2D" or "3D TILT", TextSize = 10, FontFace = Fonts.Bold, TextColor3 = Theme.AccentText, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, ZIndex = 5, Parent = mt})
    self._settingsModeBadge = mtl table.insert(self._accentPaintCallbacks, function() mtl.TextColor3 = Theme.AccentText end)
    local cb = create("TextButton", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = Theme.Card, BackgroundTransparency = 0.26, Text = "", AutoButtonColor = false, ZIndex = 10, Parent = hb})
    attachPressFeedback(cb) addCorner(cb, UDim.new(1, 0)) local cbs = addStroke(cb, Color3.new(1, 1, 1), 0.3, 1.2)
    local cbl = createLabel({Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, -1), Text = "×", TextSize = 24, FontFace = Fonts.Bold, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 11, Parent = cb})
    bindHover(cb, function() tween(cb, {BackgroundTransparency = 0.06}, 0.14) tween(cbs, {Color = Theme.StrokeHover, Transparency = 0}, 0.14) tween(cbl, {TextColor3 = Theme.Error}, 0.14) end, function() tween(cb, {BackgroundTransparency = 0.26}, 0.22) tween(cbs, {Color = Color3.new(1, 1, 1), Transparency = 0.3}, 0.22) tween(cbl, {TextColor3 = Theme.Muted}, 0.22) end)
    bindClick(cb, function() self:Toggle(false) self:_hintReopen() end)

    local catB = create("Frame", {Name = "CategoryBar", Position = UDim2.fromOffset(24, 76), Size = UDim2.new(1, -48, 0, 32), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.34, BorderSizePixel = 0, ZIndex = 3, Parent = sb})
    addCorner(catB, UDim.new(0, 10)) addStroke(catB, Color3.new(1, 1, 1), 0.35) addPadding(catB, 4, 4, 3, 3)
    create("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = catB})
    local scroll = create("ScrollingFrame", {Name = "SettingsScroll", Position = UDim2.fromOffset(0, 118), Size = UDim2.new(1, 0, 1, -118), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = Theme.Accent, ScrollBarImageTransparency = 0.45, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 2, Parent = sb})
    self._settingsScroll = scroll addPadding(scroll, 24, 24, 6, 26) if isTouch then scroll:SetAttribute("NoDrag", true) end
    create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = scroll})

    local cItems, aCat, cBtns = {}, "All", {}
    local function rC(c, o) table.insert(cItems, {Category = c, Object = o}) o.Visible = aCat == "All" or aCat == c end
    local function sC(cn) aCat = cn for _, it in ipairs(cItems) do it.Object.Visible = cn == "All" or it.Category == cn end for n, i in pairs(cBtns) do local s = n == cn tween(i.Btn, {BackgroundColor3 = s and Theme.Accent or Color3.new(1, 1, 1), BackgroundTransparency = s and 0.08 or 1}, 0.22) tween(i.Lbl, {TextColor3 = s and Theme.OnAccent or Theme.Muted}, 0.22) end scroll.CanvasPosition = Vector2.zero self:_cascadeSettingsCards() end
    table.insert(self._accentPaintCallbacks, function() for n, i in pairs(cBtns) do if n == aCat then i.Btn.BackgroundColor3, i.Lbl.TextColor3 = Theme.Accent, Theme.OnAccent end end end)
    for idx, cn in ipairs({"All", "Glass", "Media", "3D", "System"}) do
        local b = create("TextButton", {Size = UDim2.new(0.2, -3, 1, 0), BackgroundColor3 = cn == "All" and Theme.Accent or Color3.new(1, 1, 1), BackgroundTransparency = cn == "All" and 0.08 or 1, BorderSizePixel = 0, Text = "", AutoButtonColor = false, LayoutOrder = idx, ZIndex = 4, Parent = catB}) addCorner(b, UDim.new(0, 7))
        local l = createLabel({Size = UDim2.fromScale(1, 1), Text = cn, TextSize = 11, FontFace = Fonts.Bold, TextColor3 = cn == "All" and Theme.OnAccent or Theme.Muted, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, ZIndex = 5, Parent = b})
        cBtns[cn] = {Btn = b, Lbl = l} bindClick(b, function() playSound("Tab") sC(cn) end)
    end
    local ord, sIdx = 0, 0 local function nO() ord += 1 return ord end
    local function mC(cat, cn, h) local pr = {Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = self.LiquidGlass and math.clamp(self.GlassOpacity + 0.08, 0.08, 0.68) or 0, BorderSizePixel = 0, LayoutOrder = nO(), Parent = scroll} if cn == "TextButton" then pr.AutoButtonColor, pr.Text = false, "" end local c = create(cn, pr) c:SetAttribute("NoDrag", true) addCorner(c) addGradient(c, Theme.Card, Theme.CardShade, 90) local st = addStroke(c, Theme.Stroke, 0.18) local ed = createGlassTopEdge(c, 1, self.LiquidGlass and 0.16 or 1) table.insert(self._glassCards, {Frame = c, Stroke = st, Edge = ed}) bindHoverStroke(c, st) rC(cat, c) return c, st end
    local function aSec(cat, t) sIdx += 1 local h = create("Frame", {Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = nO(), Parent = scroll}) createSectionChip(h, t, sIdx, self) rC(cat, h) end
    local function aTg(cat, t, d, ini, cb)
        local c = mC(cat, "TextButton", d and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT) attachPressFeedback(c) createTitleLabels(c, t, d, 62)
        local tw, ks = isTouch and 44 or 38, isTouch and 18 or 14
        local tr = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(tw, isTouch and 24 or 20), BackgroundColor3 = Theme.Track, BackgroundTransparency = 0.2, BorderSizePixel = 0, Active = false, Parent = c}) addCorner(tr, UDim.new(1, 0)) addStroke(tr, Color3.new(1, 1, 1), 0.35)
        local kn = create("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(ks, ks), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Active = false, Parent = tr}) addCorner(kn, UDim.new(1, 0))
        local st = ini == true local function pt(a) local dr = a and 0.26 or 0 tween(tr, {BackgroundColor3 = st and Theme.Accent or Theme.Track, BackgroundTransparency = st and 0.04 or 0.2}, dr) tween(kn, {Position = st and UDim2.new(0, tw - 3 - ks, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)}, dr, Enum.EasingStyle.Exponential) end
        pt(false) table.insert(self._accentPaintCallbacks, function() if st then tr.BackgroundColor3 = Theme.Accent end end)
        bindClick(c, function() st = not st playSound(st and "ToggleOn" or "ToggleOff") pt(true) if st then burstSparks(tr, Theme.Accent) end safeCall(cb, st) end)
        return function(v) v = v == true if v ~= st then st = v pt(true) end end
    end
    local function aSl(cat, t, d, mn, mx, stp, ini, sfx, cb)
        local sn, h = createValueSnapper(mn, mx, stp), ROW_HEIGHT_WITH_DESC + (d and 18 or 0) local c = mC(cat, "Frame", h)
        createLabel({Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -110, 0, 18), Text = t, Parent = c})
        if d then createLabel({Position = UDim2.fromOffset(14, 31), Size = UDim2.new(1, -28, 0, 17), Text = d, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = c}) end
        local ch = create("Frame", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(48, 22), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, Parent = c}) addCorner(ch, UDim.new(0, CHIP_RADIUS)) addStroke(ch, Color3.new(1, 1, 1), 0.35)
        local vl = createLabel({Size = UDim2.fromScale(1, 1), TextSize = 12, FontFace = Fonts.Bold, TextColor3 = Theme.AccentText, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Parent = ch})
        local tr = create("Frame", {Position = UDim2.new(0, 14, 0, h - 19), Size = UDim2.new(1, -28, 0, 5), BackgroundColor3 = Theme.Track, BackgroundTransparency = 0.2, BorderSizePixel = 0, Parent = c}) addCorner(tr, UDim.new(1, 0))
        local fl = create("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = tr}) addCorner(fl, UDim.new(1, 0)) local fg = addGradient(fl, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.24), Theme.Accent, 0)
        local th = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 3, Parent = tr}) addCorner(th, UDim.new(1, 0)) local ts = addStroke(th, Theme.Accent, 0, 2.5)
        table.insert(self._accentPaintCallbacks, function() fg.Color = ColorSequence.new(Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.24), Theme.Accent) ts.Color, vl.TextColor3 = Theme.Accent, Theme.AccentText end)
        local zn = create("TextButton", {Position = UDim2.new(0, 8, 0, h - (isTouch and 37 or 31)), Size = UDim2.new(1, -16, 0, isTouch and 40 or 28), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 4, Parent = c})
        local cur, dr, lt = sn.snap(ini), false, 0
        local function pt(dr_) local f = (mx - mn) == 0 and 0 or (cur - mn) / (mx - mn) tween(fl, {Size = UDim2.new(f, 0, 1, 0)}, dr_, Enum.EasingStyle.Linear) tween(th, {Position = UDim2.new(f, 0, 0.5, 0)}, dr_, Enum.EasingStyle.Linear) vl.Text = sn.format(cur) .. (sfx or "") ch.Size = UDim2.fromOffset(math.max(vl.TextBounds.X + 16, 40), 22) end
        local function sv(v) local s = sn.snap(v) if s == cur then return end cur = s pt(0.05) local n = os.clock() if n - lt > 0.05 then lt = n playSound("Tick", 0.9 + ((cur - mn) / math.max(mx - mn, 1)) * 0.38) end safeCall(cb, cur) end
        local function fx(px) local w = tr.AbsoluteSize.X if w > 0 then sv(mn + (mx - mn) * math.clamp((px - tr.AbsolutePosition.X) / w, 0, 1)) end end
        bindPress(zn, function(i) if isPointerPress(i) and self._showingSettings and not self._transitioning then dr, self._draggingControl = true, true tween(th, {Size = UDim2.fromOffset(16, 16)}, 0.14, Enum.EasingStyle.Exponential) fx(self:GetFacePointer().X) end end)
        self:_listen("Changed", function(i) if dr and isPointerMove(i) then fx(self:GetFacePointer().X) end end)
        self:_listen("Ended", function(i) if dr and isPointerPress(i) then dr, self._draggingControl = false, false tween(th, {Size = UDim2.fromOffset(12, 12)}, 0.2) end end)
        task.defer(pt, 0) pt(0)
    end
    local function aDd(cat, t, d, items, ini, cb)
        local bh = d and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT local c = mC(cat, "Frame", bh) c.ClipsDescendants = true
        local hbt = create("TextButton", {Size = UDim2.new(1, 0, 0, bh), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = c}) createTitleLabels(hbt, t, d, 185)
        local ch = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(152, CHIP_HEIGHT), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, Parent = hbt}) addCorner(ch, UDim.new(0, CHIP_RADIUS)) addStroke(ch, Color3.new(1, 1, 1), 0.35)
        local vl = createLabel({Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -30, 1, 0), Text = tostring(ini), TextSize = 12, FontFace = Fonts.Bold, TextColor3 = Theme.AccentText, Parent = ch})
        local cv, lh = createChevron(ch, 1, -6), create("Frame", {Position = UDim2.fromOffset(10, bh), Size = UDim2.new(1, -20, 0, 0), BackgroundTransparency = 1, Parent = c}) create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = lh})
        local op, cur, oL = false, ini, {}
        local function pt() for _, inf in ipairs(oL) do inf.L.TextColor3 = inf.N == cur and Theme.AccentText or Theme.Muted end vl.Text, vl.TextColor3 = tostring(cur), Theme.AccentText end
        table.insert(self._accentPaintCallbacks, pt)
        local function sO(v) if v ~= op then playSound(v and "PopUp" or "PopDown") end op = v cv:Set(op) tween(c, {Size = UDim2.new(1, 0, 0, op and (bh + rawlen(items) * (OPTION_HEIGHT + 4) + 8) or bh)}, 0.32, Enum.EasingStyle.Exponential) end
        for idx, it in ipairs(items) do local b = create("TextButton", {Size = UDim2.new(1, 0, 0, OPTION_HEIGHT), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.24, Text = "", AutoButtonColor = false, LayoutOrder = idx, Parent = lh}) addCorner(b, UDim.new(0, CHIP_RADIUS)) addStroke(b, Color3.new(1, 1, 1), 0.35) local l = createLabel({Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), Text = tostring(it), TextSize = 13, TextColor3 = it == cur and Theme.AccentText or Theme.Muted, Parent = b}) table.insert(oL, {N = it, L = l}) bindClick(b, function() cur = it pt() sO(false) safeCall(cb, it) end) end
        bindClick(hbt, function() sO(not op) end)
    end
    local function aIn(cat, t, ph, os_)
        local c = mC(cat, "Frame", ROW_HEIGHT_WITH_DESC) createLabel({Position = UDim2.fromOffset(14, 11), Size = UDim2.new(1, -28, 0, 17), Text = t, Parent = c})
        local f = create("Frame", {Position = UDim2.fromOffset(14, 32), Size = UDim2.new(1, -28, 0, 26), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.2, BorderSizePixel = 0, Parent = c}) addCorner(f, UDim.new(0, 8)) local fs = addStroke(f, Color3.new(1, 1, 1), 0.35)
        local bx = create("TextBox", {Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0), BackgroundTransparency = 1, Text = "", PlaceholderText = ph or "", PlaceholderColor3 = Theme.Muted, TextColor3 = Theme.Text, TextSize = 12, FontFace = Fonts.Regular, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, ClipsDescendants = true, Parent = f})
        bx.Focused:Connect(function() tween(fs, {Color = Theme.Accent, Transparency = 0}, 0.15) end) bx.FocusLost:Connect(function(ep) tween(fs, {Color = Color3.new(1, 1, 1), Transparency = 0.35}, 0.15) if ep and os_ then safeCall(os_, bx.Text) end end) return bx
    end
    local function aKb(cat, t, d, ini, cb)
        local c = mC(cat, "Frame", d and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT) createTitleLabels(c, t, d, 110)
        local cbB = create("TextButton", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(66, CHIP_HEIGHT), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, Text = "", AutoButtonColor = false, Parent = c}) addCorner(cbB, UDim.new(0, CHIP_RADIUS)) local st = addStroke(cbB, Color3.new(1, 1, 1), 0.35)
        local l = createLabel({Size = UDim2.fromScale(1, 1), Text = getKeyName(ini), TextSize = 12, FontFace = Fonts.Bold, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Parent = cbB})
        local lis, v = false, ini local function ref() l.Text = lis and "..." or getKeyName(v) tween(st, {Color = lis and Theme.Accent or Color3.new(1, 1, 1), Transparency = lis and 0 or 0.35}, 0.15) tween(l, {TextColor3 = lis and Theme.AccentText or Theme.Muted}, 0.15) end
        bindClick(cbB, function() lis = not lis ref() end)
        self:_listen("Began", function(i) if not lis or not self._showingSettings or i.UserInputType ~= Enum.UserInputType.Keyboard then return end self._consumedKey, self._consumedAt, lis = i.KeyCode, os.clock(), false if i.KeyCode ~= Enum.KeyCode.Escape then v = i.KeyCode safeCall(cb, v) end ref() end)
    end
    local function aBt(cat, t, d, ic, p, cb)
        local c = mC(cat, "TextButton", d and ROW_HEIGHT_WITH_DESC or ROW_HEIGHT) c.ClipsDescendants = true attachPressFeedback(c)
        if p then c.BackgroundTransparency = 0.06 local g = c:FindFirstChildOfClass("UIGradient") if g then g.Color = ColorSequence.new(Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.16), Theme.Accent) table.insert(self._accentPaintCallbacks, function() g.Color = ColorSequence.new(Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.16), Theme.Accent) end) end end
        if ic then createIcon(c, ic, p and Theme.OnAccent or Theme.Accent, UDim2.new(0, 14, 0.5, 0)) end
        local tl, dl = createTitleLabels(c, t, d, 34) if ic then tl.Position += UDim2.fromOffset(26, 0) tl.Size -= UDim2.fromOffset(26, 0) if dl then dl.Position += UDim2.fromOffset(26, 0) dl.Size -= UDim2.fromOffset(26, 0) end end
        if p then tl.TextColor3 = Theme.OnAccent if dl then dl.TextColor3 = rgb(228, 228, 232) end end
        createIcon(c, "chevron-right", p and Theme.OnAccent or Theme.Muted, UDim2.new(1, -30, 0.5, 0))
        bindClick(c, function() playSound("Click") spawnRipple(c, p and Theme.OnAccent or Theme.Accent, self) safeCall(cb) end) return tl, dl
    end

    aSec("Glass", "Liquid Glass Surface")
    aTg("Glass", "Liquid Glass", "Frosted overlay (off shows pure background media)", self.LiquidGlass, function(v) self:SetLiquidGlass(v) end)
    aSl("Glass", "Blur Strength", "Depth blur applied behind the glass panel", 0, 32, 1, options.BlurSize or 16, "", function(v) self:SetBlurSize(v) end)
    aSl("Glass", "Glass Transparency", "Adjust translucency of the frosted white pane", 0, 0.72, 0.01, self.GlassOpacity, "", function(v) self:SetGlassOpacity(v) end)
    aTg("Glass", "Screen Backdrop", "Subtle neutral wash in Flat 2D mode", options.ScreenEffects ~= false, function(v) self:SetScreenEffects(v) end)
    self._settingsSync.Effects = aTg("Glass", "Glass GFX", "Aurora blooms, glares, bevel glint & ripples", effectsEnabled, function(v) Library:SetEffects(v) end)
    aDd("Glass", "Accent Theme", "Monochrome emo-frost accent presets", {"Obsidian", "Ash Frost", "Chrome Silver", "Crimson Ink", "Bone Ivory", "Void Noir"}, self.AccentName, function(v) self:ApplyAccentTheme(v) end)
    aSec("Media", "Background Image / GIF")
    local bgBox = aIn("Media", "Paste Image URL, GIF URL, or Asset ID", "https://...gif  or  rbxassetid://...  or  ID", function(t) self:SetBackground(t) end)
    aBt("Media", "Apply Background", "Decodes & stretches PNG, JPG, WebP, GIF, or ID", "image", true, function() self:SetBackground(bgBox.Text) end)
    aBt("Media", "Clear Background", "Remove media and restore pure frosted glass", "circle-x", false, function() bgBox.Text = "" self:ClearBackground() end)
    aSl("Media", "Background Opacity", "Visibility of the stretched image or GIF", 0, 1, 0.05, self.BgOpacity, "", function(v) self:SetBackgroundOpacity(v) end)
    aDd("Media", "Scale Mode", "Stretch fills the entire UI frame edge-to-edge", {"Stretch", "Fit", "Crop", "Tile"}, self.BgScaleName, function(v) self:SetBackgroundScaleType(v) end)
    aSec("3D", "3D Perspective Mode")
    aDd("3D", "3D Mode", "Tilt toward mouse from 3D or stay flat in 2D", {"Mouse Tilt (from 3D)", "Flat 2D"}, self.Mode3D, function(v) self:Set3DMode(v) end)
    aSl("3D", "Tilt Intensity", "Strength of 3D mouse tilt & specular shift", 0, 2, 0.1, self.TiltStrength, "x", function(v) self:SetTiltStrength(v) end)
    aBt("3D", "Return to Main Panel", "Play portal bloom transition back to front", "arrow-left", true, function() self:OpenSettings(false, bb) end)
    aSec("System", "HUD & Interface")
    self._settingsSync.FeatureHUD = aTg("System", "Active Feature HUD", "Floating pill listing active toggles & keybinds", self.FeatureHUDEnabled, function(v) self:SetFeatureHUD(v) end)
    aTg("System", "HUD Shows Bound Keys", "Include bound keybinds even when not held", self.HUDShowKeybinds, function(v) self:SetHUDShowKeybinds(v) end)
    aSl("System", "Window Scale", "Resize the overall interface scale", 0.7, 1.25, 0.05, self.UserScale, "x", function(v) self:SetUserScale(v) end)
    if not isTouch then self._settingsSync.CloudCursor = aTg("System", "Frost Cursor", "Minimal monochrome glass cursor with trail", options.CloudCursor == true, function(v) self:SetCloudCursor(v) end) aDd("System", "Cursor Style", "Choose the monochrome cursor finish", {"Frost", "Obsidian", "Chrome", "Ivory", "Crimson", "Cycle", "Random"}, options.CursorStyle or "Random", function(v) self:SetCursorStyle(v) end) end
    aKb("System", "Toggle UI Keybind", "Press this key to hide or show the window", self.Keybind, function(k) self:SetKeybind(k) end)
    self._settingsSync.CollapseEnabled = aTg("System", "Taskbar Collapse", "Two-bar pull-down collapse vs morph into icon", options.CollapseEnabled ~= false, function(v) self:SetCollapseEnabled(v) end)
    aTg("System", "Keep On Screen", "Prevent dragging the window outside the viewport", options.KeepOnScreen ~= false, function(v) self:SetKeepOnScreen(v) end)
    aTg("System", "Click Ripple Effects", "Expanding frosted ring on click", options.ClickEffect ~= false, function(v) self.ClickEffect = v end)
    aTg("System", "Sound Effects", "Nebula-style spatial glass & chime SFX", Library.SoundsEnabled, function(v) Library:SetSoundEnabled(v) end)
    aSl("System", "Sound Volume", "Master output level for UI sound effects", 0, 100, 5, math.floor(Library.SoundVolume * 100 + 0.5), "%", function(v) Library:SetSoundVolume(v / 100) end)
    aSec("System", "Cache & Preferences")
    local _, cDesc = aBt("System", "Clear Media Cache", "0 files · 0 B cached  ·  tap to clear", "trash-2", false, function() self:ClearMediaCache() end) self._cacheDescLabel = cDesc
    aBt("System", "Save UI Preferences", "Persist glass, 3D, HUD, theme & background", "save", true, function() local ok, e = self:SaveUIPrefs() self:Notify({Title = ok and "Preferences saved" or "Save failed", Content = ok and "Stored in " .. getPrefsPath() or tostring(e), Type = ok and "Success" or "Error", Duration = 2.6}) end)
    aBt("System", "Load UI Preferences", "Restore your saved UI & background settings", "folder-open", false, function() local ok, e = self:LoadUIPrefs() self:Notify({Title = ok and "Preferences loaded" or "Load failed", Content = ok and "Applied saved UI settings" or tostring(e), Type = ok and "Success" or "Error", Duration = 2.6}) end)
    aBt("System", "Reset Window Position", "Smoothly re-center the panel on your screen", "locate-fixed", false, function() local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or self.Gui.AbsoluteSize self._centerPx, self._basePosition = vp * 0.5, UDim2.fromScale(0.5, 0.5) tween(self.Root, {Position = self._basePosition}, 0.38, Enum.EasingStyle.Exponential) end)
    aBt("System", "Reset UI Defaults", "Restore default frost glass, theme & 3D settings", "rotate-ccw", false, function() self:ApplyAccentTheme("Obsidian") self:SetLiquidGlass(true) self:SetGlassOpacity(0.34) self:SetBlurSize(16) self:SetBackgroundOpacity(0.85) self:SetBackgroundScaleType("Stretch") self:Set3DMode(isTouch and "Flat 2D" or "Mouse Tilt (from 3D)") self:SetTiltStrength(1) self:SetUserScale(1) Library:SetEffects(true) Library:SetSoundEnabled(true) Library:SetSoundVolume(0.44) self:Notify({Title = "Defaults restored", Content = "Frost Glass settings reset", Type = "Info", Duration = 2.4}) end)
    task.defer(function() self:_refreshCacheLabel() end)
end

function Window:_syncEffectSettings(e) if self._settingsSync and self._settingsSync.Effects then self._settingsSync.Effects(e) end self:_updateGlassAppearance() end
function Library:Notify(o) local w = Library.Windows[rawlen(Library.Windows)] if w then return w:Notify(o) end end
function Library:Confirm(o) local w = Library.Windows[rawlen(Library.Windows)] if w then return w:Confirm(o) end end
function Library:Dialog(o) local w = Library.Windows[rawlen(Library.Windows)] if w then return w:Dialog(o) end end

function Window:_refreshControls()
    local c, f = {}, self:_activeFace()
    if f then for _, d in ipairs(f:GetDescendants()) do if d:IsA("GuiButton") or d:IsA("TextBox") or d:GetAttribute("NoDrag") then table.insert(c, d) end end end
    self._controls, self._controlsDirty = c, false
end
function Window:_overControl(pt) if self._dialog then return true end if self._controlsDirty then self:_refreshControls() end local f = self:_activeFace() for _, c in ipairs(self._controls) do if c.Parent and isPointInside(pt, c) and isRegionVisible(c, f, pt) then return true end end return false end
function Window:_overOverlay(pt)
    if not self._in3D then
        if self._grip and isPointInside(pt, self._grip) then return true end
        if self.OpenButton and self.OpenButton.Visible and isPointInside(pt, self.OpenButton) then return true end
        if self._hud and self._hud.Visible and isPointInside(pt, self._hud) then return true end
        for _, c in ipairs(self.NotifyHolder:GetChildren()) do if c:IsA("GuiObject") and isPointInside(pt, c) then return true end end
    end
    return false
end

function Window:_enableDrag()
    local dr, pd, go = false, false, Vector2.zero
    local function gCS() if self._in3D then return self._centerPx or ((workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or self.Gui.AbsoluteSize) * 0.5) end local r = self.Root return r.AbsolutePosition + r.AbsoluteSize * r.AnchorPoint - self.Gui.AbsolutePosition end
    table.insert(self._connections, UserInputService.InputBegan:Connect(function(i)
        if not isPointerPress(i) or not self.Open or self._transitioning or self._animatingHide then return end
        if not self._in3D and not self.Root.Visible then return end pd = true
        local sp, fp = getPointerPosition(), self:GetFacePointer()
        if not isPointInside(fp, self:_activeFace()) or self:_overControl(fp) or self:_overOverlay(sp) then return end
        local pa, po = os.clock(), sp - gCS()
        task.defer(function() if pd and not dr and self.Open and not self._destroyed and not self._transitioning and not self._draggingControl and not self._animatingHide and lastControlPress < pa - 0.002 then dr, go = true, po if not self._in3D then tween(self.Scale, {Scale = (self._fitScale or 1) * 1.012}, 0.16) end end end)
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(i) if isPointerPress(i) then pd = false if dr then dr = false if not self._in3D then tween(self.Scale, {Scale = self._fitScale or 1}, 0.36, Enum.EasingStyle.Exponential) end self:_clampToScreen() end end end))
    table.insert(self._frameSteps, function(dt) if not dr then return end local bl = gCS():Lerp(getPointerPosition() - go, 1 - math.exp(-dt * 42)) self._centerPx, self.Root.Position, self._basePosition = bl, UDim2.fromOffset(bl.X, bl.Y), UDim2.fromOffset(bl.X, bl.Y) end)
end

local TASKBAR_TOP_MARGIN = 14

function Window:_createTaskbar(options)
    local taskbar = create("Frame", {Name = "Taskbar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, TASKBAR_TOP_MARGIN), Size = UDim2.fromOffset(240, TASKBAR_HEIGHT), BackgroundTransparency = 1, Visible = false, ZIndex = 30, Parent = self.Gui})
    local tbScale = create("UIScale", {Scale = 1, Parent = taskbar})
    local taskbarShadow = createShadow(taskbar, 20, 1)
    local bar = create("CanvasGroup", {Name = "Bar", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.GlassTint, BackgroundTransparency = 0.24, BorderSizePixel = 0, GroupTransparency = 1, Parent = taskbar})
    addCorner(bar, UDim.new(0, TASKBAR_HEIGHT / 2))
    local barStroke = addStroke(bar, Color3.new(1, 1, 1), 1, 1.4)
    addFresnelGradient(barStroke, 38, 0.08, 0.52)
    createGlassBackdropBase(bar, -1, 1) createGlassSheenBand(bar, 0) createGlassGrain(bar, 0.93, 0) createGlassTopEdge(bar, 2, 0.14)
    local row = create("Frame", {Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Parent = bar})
    addPadding(row, 14, 9) create("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = row})
    local logo = create("ImageLabel", {Size = UDim2.fromOffset(24, 22), BackgroundTransparency = 1, ImageColor3 = Theme.Accent, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1, Parent = row})
    applyIcon(logo, options.Icon or Assets.Logo)
    local badge = create("Frame", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 5, 0, -5), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = Theme.Error, BorderSizePixel = 0, Visible = false, ZIndex = 5, Parent = logo})
    addCorner(badge, UDim.new(1, 0)) addStroke(badge, Color3.new(1, 1, 1), 0, 2)
    local bl = createLabel({Size = UDim2.fromScale(1, 1), Text = "1", TextSize = 10, FontFace = Fonts.Bold, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, ZIndex = 6, Parent = badge})
    loopTween(create("UIScale", {Parent = badge}), {Scale = 1.18}, 0.7)
    local title = createLabel({Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = options.Title or "Frost Glass", TextSize = 14, FontFace = Fonts.Bold, TextTruncate = Enum.TextTruncate.None, LayoutOrder = 2, Parent = row})
    create("Frame", {Size = UDim2.fromOffset(1, 20), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.44, BorderSizePixel = 0, LayoutOrder = 3, Parent = row})
    local exB = create("TextButton", {Name = "Expand", Size = UDim2.fromOffset(32, 32), BackgroundColor3 = Color3.new(1, 1, 1), Text = "", AutoButtonColor = false, LayoutOrder = 100, Parent = row})
    addCorner(exB, UDim.new(1, 0)) addGradient(exB, Theme.Accent:Lerp(Color3.new(1, 1, 1), 0.16), Theme.Accent, 90)
    local exC = createCaret(exB, Theme.OnAccent, 15, 2, true)
    local pr = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1, Parent = exB})
    addCorner(pr, UDim.new(1, 0)) loopTween(create("UIScale", {Parent = pr}), {Scale = 1.3}, 1.15) loopTween(addStroke(pr, Theme.Accent, 0.35, 1.8), {Transparency = 1}, 1.15)
    bindHover(exB, function() tween(exC.Holder, {Position = UDim2.new(0.5, 0, 0.5, 2)}, 0.15) end, function() tween(exC.Holder, {Position = UDim2.fromScale(0.5, 0.5)}, 0.2) end)
    bindClick(exB, function() spawnRipple(exB, Theme.OnAccent) self:Collapse(false) end) self:_bindTooltip(exB, "Expand window")
    local function syncW() local rw = row.AbsoluteSize.X if rw > 40 then taskbar.Size = UDim2.fromOffset(rw, TASKBAR_HEIGHT) end end
    row:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncW) task.defer(syncW)
    self._syncTaskbarWidth, self._taskbarBase, self._taskbarScale = syncW, UDim2.new(0.5, 0, 0, TASKBAR_TOP_MARGIN), tbScale
    local dr, pd, go = false, false, Vector2.zero
    local function ga() return taskbar.AbsolutePosition + Vector2.new(taskbar.AbsoluteSize.X / 2, 0) - self.Gui.AbsolutePosition end
    table.insert(self._connections, UserInputService.InputBegan:Connect(function(i)
        if not isPointerPress(i) or self.State ~= "Taskbar" or not taskbar.Visible then return end pd = true
        local pt, ov = getPointerPosition(), false for _, c in ipairs(row:GetChildren()) do if c:IsA("GuiButton") and isPointInside(pt, c) then ov = true break end end
        if isPointInside(pt, taskbar) and not ov then local pa, po = os.clock(), pt - ga() task.defer(function() if pd and not dr and self.State == "Taskbar" and not self._destroyed and lastControlPress < pa - 0.002 then dr, go = true, po end end) end
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(i) if isPointerPress(i) then pd = false if dr then dr, self._taskbarBase = false, taskbar.Position end end end))
    table.insert(self._frameSteps, function(dt)
        if not dr then return end local gs, hw, t = self.Gui.AbsoluteSize, taskbar.AbsoluteSize.X / 2, getPointerPosition() - go
        local b = ga():Lerp(Vector2.new(math.clamp(t.X, math.min(hw, gs.X / 2), math.max(gs.X - hw, gs.X / 2)), math.clamp(t.Y, 0, math.max(gs.Y - TASKBAR_HEIGHT, 0))), 1 - math.exp(-dt * 40))
        taskbar.Position, self._taskbarBase = UDim2.fromOffset(b.X, b.Y), UDim2.fromOffset(b.X, b.Y)
    end)
    self.Taskbar, self._taskbarBar, self._taskbarStroke, self._taskbarShadow, self._taskbarRow, self._taskbarTitle, self._taskbarLogo, self._badge, self._badgeLabel = taskbar, bar, barStroke, taskbarShadow, row, title, logo, badge, bl
end

function Window:_addTaskbarTab(tab, icon)
    local b = create("TextButton", {Size = UDim2.fromOffset(32, 32), BackgroundColor3 = (tab._pastel or PASTELS[1]).Fill, BackgroundTransparency = 0.22, Text = "", AutoButtonColor = false, LayoutOrder = 10 + rawlen(self.Tabs), Parent = self._taskbarRow})
    addCorner(b, UDim.new(0, 10)) addStroke(b, Color3.new(1, 1, 1), 0.4) self:_bindTooltip(b, tab.Name)
    local im if icon ~= nil then im = create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(15, 15), BackgroundTransparency = 1, ImageColor3 = (tab._pastel or PASTELS[1]).Ink, ScaleType = Enum.ScaleType.Fit, Parent = b}) applyIcon(im, icon) if im.Image == "" then im:Destroy() im = nil end end
    local lt if not im then lt = createLabel({Size = UDim2.fromScale(1, 1), Text = string.upper(string.sub(tab.Name, 1, 1)), TextSize = 13, FontFace = Fonts.Bold, TextColor3 = (tab._pastel or PASTELS[1]).Ink, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Parent = b}) end
    tab._taskbarActive = false
    function tab._setTaskbarActive(a) tab._taskbarActive = a local p = tab._pastel or PASTELS[1] tween(b, {BackgroundTransparency = a and 0.04 or 0.22, BackgroundColor3 = a and Theme.Accent or p.Fill}, 0.2) if im then tween(im, {ImageColor3 = a and Theme.OnAccent or p.Ink}, 0.2) else tween(lt, {TextColor3 = a and Theme.OnAccent or p.Ink}, 0.2) end end
    bindHover(b, function() if not tab._taskbarActive then tween(b, {BackgroundTransparency = 0.05}, 0.12) end end, function() if not tab._taskbarActive then tween(b, {BackgroundTransparency = 0.22}, 0.2) end end)
    bindClick(b, function() self:SelectTab(tab) self:Collapse(false) end)
end

function Window:_getTaskbarCenterPx()
    local guiSize = self.Gui.AbsoluteSize
    local base = self._taskbarBase
    return Vector2.new(base.X.Scale * guiSize.X + base.X.Offset, base.Y.Scale * guiSize.Y + base.Y.Offset + TASKBAR_HEIGHT * 0.5)
end

function Window:_getTaskbarTargetWidth()
    local rowW = self._taskbarRow and self._taskbarRow.AbsoluteSize.X or 0
    if rowW > 60 then return rowW end
    return math.max(190 + rawlen(self.Tabs) * 38, 220)
end

function Window:_clearCollapseFX()
    if self._collapseFX then
        self._collapseFX:Destroy()
        self._collapseFX = nil
    end
end

function Window:_restoreCorners()
    if self._bodyCorner then self._bodyCorner.CornerRadius = UDim.new(0, BODY_RADIUS) end
    if self._settingsCorner then self._settingsCorner.CornerRadius = UDim.new(0, BODY_RADIUS) end
    if self._frontAtmo and self._frontAtmo.InnerCorner then self._frontAtmo.InnerCorner.CornerRadius = UDim.new(0, BODY_RADIUS - 1) end
    if self._backAtmo and self._backAtmo.InnerCorner then self._backAtmo.InnerCorner.CornerRadius = UDim.new(0, BODY_RADIUS - 1) end
end

function Window:_playCollapseToTaskbar(generation)
    self._animatingHide = true
    self:_clearCollapseFX()
    if self._in3D then self:_exitLive3D() end
    self:_restoreCorners()

    local root, face = self.Root, self:_activeFace()
    local faceCorner = self._showingSettings and self._settingsCorner or self._bodyCorner
    local innerCorner = (self._showingSettings and self._backAtmo or self._frontAtmo).InnerCorner
    local faceStroke = self._showingSettings and self.SettingsStroke or self.BodyStroke
    local fitScale = math.max(self._fitScale or 1, 0.01)
    local startSize = self._defaultSize or UDim2.fromOffset(640, 480)
    local curCenter = self._centerPx or (self.Gui.AbsoluteSize * 0.5)

    root.Size = startSize
    root.Position = UDim2.fromOffset(curCenter.X, curCenter.Y)
    root.Visible = true
    self.Scale.Scale = fitScale
    if self.Shadow then self.Shadow.Visible = false end

    self.Taskbar.Position = self._taskbarBase
    self._taskbarBar.GroupTransparency = 1
    self._taskbarStroke.Transparency = 1
    self._taskbarShadow.ImageTransparency = 1
    self._taskbarScale.Scale = 0.98
    self.Taskbar.Visible = true
    self._syncTaskbarWidth()
    local targetCenter = self:_getTaskbarCenterPx()
    local pillW = self:_getTaskbarTargetWidth() / fitScale
    local pillH = TASKBAR_HEIGHT / fitScale

    local fxHolder = create("CanvasGroup", {Name = "CollapseBarsFX", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 0, ZIndex = 20, Parent = root})
    self._collapseFX = fxHolder
    local fxCorner = addCorner(fxHolder, UDim.new(0, BODY_RADIUS))
    local topVeil = create("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(1, 0, 0, 0), BackgroundColor3 = Theme.GlassTint, BackgroundTransparency = 0.14, BorderSizePixel = 0, ZIndex = 1, Parent = fxHolder})
    addGradient(topVeil, Theme.SkyTop, Theme.SkyMiddle, 90)
    local barUpper = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.new(1, -24, 0, 12), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.05, BorderSizePixel = 0, ZIndex = 3, Parent = fxHolder})
    addCorner(barUpper, UDim.new(1, 0))
    addStroke(barUpper, Theme.Stroke, 0.2, 1)
    local barLower = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 23), Size = UDim2.new(0.82, -24, 0, 5), BackgroundColor3 = Theme.Accent, BackgroundTransparency = 0.12, BorderSizePixel = 0, ZIndex = 2, Parent = fxHolder})
    addCorner(barLower, UDim.new(1, 0))

    local stage1Dur = 0.24
    local foldedH = math.max(pillH + 26, 76)
    local dropOffset = (startSize.Y.Offset - foldedH) * fitScale * 0.22
    tween(topVeil, {Size = UDim2.new(1, 0, 1, 0)}, stage1Dur, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
    tween(barUpper, {Position = UDim2.new(0.5, 0, 0.5, -6), Size = UDim2.new(1, -28, 0, 10)}, stage1Dur, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
    tween(barLower, {Position = UDim2.new(0.5, 0, 0.5, 6), Size = UDim2.new(0.86, -28, 0, 5)}, stage1Dur, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
    tween(root, {Size = UDim2.fromOffset(startSize.X.Offset, foldedH), Position = UDim2.fromOffset(curCenter.X, curCenter.Y + dropOffset)}, stage1Dur, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
    tween(face, {GroupTransparency = 0.45}, stage1Dur, Enum.EasingStyle.Quad)
    tween(fxCorner, {CornerRadius = UDim.new(0, 26)}, stage1Dur, Enum.EasingStyle.Quint)
    if faceCorner then tween(faceCorner, {CornerRadius = UDim.new(0, 26)}, stage1Dur, Enum.EasingStyle.Quint) end
    if innerCorner then tween(innerCorner, {CornerRadius = UDim.new(0, 25)}, stage1Dur, Enum.EasingStyle.Quint) end

    task.delay(stage1Dur * 0.9, function()
        if self._stateGeneration ~= generation or self._destroyed then self:_clearCollapseFX() return end
        local stage2Dur = 0.3
        local pillRadius = UDim.new(0, pillH * 0.5)
        tween(root, {Size = UDim2.fromOffset(pillW, pillH), Position = UDim2.fromOffset(targetCenter.X, targetCenter.Y)}, stage2Dur, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
        tween(barUpper, {Position = UDim2.new(0.5, 0, 0.5, 0), BackgroundTransparency = 1}, stage2Dur * 0.8, Enum.EasingStyle.Quint)
        tween(barLower, {Position = UDim2.new(0.5, 0, 0.5, 0), BackgroundTransparency = 1}, stage2Dur * 0.8, Enum.EasingStyle.Quint)
        tween(fxCorner, {CornerRadius = pillRadius}, stage2Dur, Enum.EasingStyle.Exponential)
        if faceCorner then tween(faceCorner, {CornerRadius = pillRadius}, stage2Dur, Enum.EasingStyle.Exponential) end
        if innerCorner then tween(innerCorner, {CornerRadius = pillRadius}, stage2Dur, Enum.EasingStyle.Exponential) end
        tween(face, {GroupTransparency = 0.85}, stage2Dur * 0.75)

        task.delay(stage2Dur * 0.62, function()
            if self._stateGeneration ~= generation or self._destroyed then self:_clearCollapseFX() return end
            self._syncTaskbarWidth()
            tween(self._taskbarBar, {GroupTransparency = 0}, 0.16, Enum.EasingStyle.Exponential)
            tween(self._taskbarStroke, {Transparency = 0.08}, 0.16)
            tween(self._taskbarShadow, {ImageTransparency = 0.62}, 0.22)
            tween(self._taskbarScale, {Scale = 1}, 0.2, Enum.EasingStyle.Exponential)
            tween(fxHolder, {GroupTransparency = 1}, 0.14)
            tween(face, {GroupTransparency = 1}, 0.14)
            tween(faceStroke, {Transparency = 1}, 0.12)
        end)

        task.delay(stage2Dur + 0.08, function()
            self:_clearCollapseFX()
            if self._stateGeneration ~= generation or self._destroyed then return end
            root.Visible = false
            root.Size = startSize
            root.Position = self._basePosition
            self:_restoreCorners()
            self._animatingHide = false
        end)
    end)
end

function Window:_playExpandFromTaskbar(generation)
    self._animatingHide = true
    self:_clearCollapseFX()
    self:_restoreCorners()
    local root, face = self.Root, self:_activeFace()
    local faceCorner = self._showingSettings and self._settingsCorner or self._bodyCorner
    local innerCorner = (self._showingSettings and self._backAtmo or self._frontAtmo).InnerCorner
    local faceStroke = self._showingSettings and self.SettingsStroke or self.BodyStroke
    local fitScale = math.max(self._fitScale or 1, 0.01)
    local targetSize = self._defaultSize or UDim2.fromOffset(640, 480)
    local targetCenter = self._centerPx or (self.Gui.AbsoluteSize * 0.5)
    local startCenter = self:_getTaskbarCenterPx()
    local pillW = self:_getTaskbarTargetWidth() / fitScale
    local pillH = TASKBAR_HEIGHT / fitScale

    tween(self._taskbarBar, {GroupTransparency = 1}, 0.14)
    tween(self._taskbarStroke, {Transparency = 1}, 0.12)
    tween(self._taskbarShadow, {ImageTransparency = 1}, 0.14)
    tween(self._taskbarScale, {Scale = 0.96}, 0.16)

    root.Size = UDim2.fromOffset(pillW, pillH)
    root.Position = UDim2.fromOffset(startCenter.X, startCenter.Y)
    self.Scale.Scale = fitScale
    if faceCorner then faceCorner.CornerRadius = UDim.new(0, pillH * 0.5) end
    if innerCorner then innerCorner.CornerRadius = UDim.new(0, pillH * 0.5) end
    face.GroupTransparency = 0.65
    faceStroke.Transparency = 0.5
    root.Visible = true
    if self.Shadow then self.Shadow.Visible = false end

    tween(root, {Size = targetSize, Position = UDim2.fromOffset(targetCenter.X, targetCenter.Y)}, 0.42, Enum.EasingStyle.Exponential)
    if faceCorner then tween(faceCorner, {CornerRadius = UDim.new(0, BODY_RADIUS)}, 0.34, Enum.EasingStyle.Quint) end
    if innerCorner then tween(innerCorner, {CornerRadius = UDim.new(0, BODY_RADIUS - 1)}, 0.34, Enum.EasingStyle.Quint) end
    tween(face, {GroupTransparency = 0}, 0.28, Enum.EasingStyle.Exponential)
    tween(faceStroke, {Transparency = 0.08}, 0.26)

    task.delay(0.18, function()
        if self._stateGeneration == generation and not self._destroyed then
            self.Taskbar.Visible = false
        end
    end)

    task.delay(0.44, function()
        if self._stateGeneration ~= generation or self._destroyed then return end
        self._animatingHide = false
        self:_restoreCorners()
        if self.Mode3D == "Mouse Tilt (from 3D)" and workspace.CurrentCamera then self:_enterLive3D() end
        self:_syncShadowVisibility()
        self:_sweepShine()
    end)
end

function Window:_getReopenCenter()
    if not self._reopenHolder then return Vector2.new(38, self.Gui.AbsoluteSize.Y * 0.5) end
    local sz, p = self._reopenSize or 46, self._reopenHolder.Position
    return Vector2.new(p.X.Scale * self.Gui.AbsoluteSize.X + p.X.Offset + (0.5 - self._reopenHolder.AnchorPoint.X) * sz, p.Y.Scale * self.Gui.AbsoluteSize.Y + p.Y.Offset + (0.5 - self._reopenHolder.AnchorPoint.Y) * sz)
end

function Window:_playMorphToIcon(generation)
    self._animatingHide = true self:_clearCollapseFX()
    if self._in3D then self:_exitLive3D() end
    local root, face = self.Root, self:_activeFace()
    local faceCorner = self._showingSettings and self._settingsCorner or self._bodyCorner
    local innerCorner = (self._showingSettings and self._backAtmo or self._frontAtmo).InnerCorner
    local faceStroke = self._showingSettings and self.SettingsStroke or self.BodyStroke
    local curCenter, iconCenter = self._centerPx or (self.Gui.AbsoluteSize * 0.5), self:_getReopenCenter()
    root.Position, root.Visible = UDim2.fromOffset(curCenter.X, curCenter.Y), true
    if self.Shadow then self.Shadow.Visible = false end
    playSound("Poof")
    tween(root, {Position = UDim2.fromOffset(iconCenter.X, iconCenter.Y)}, 0.42, Enum.EasingStyle.Exponential)
    tween(self.Scale, {Scale = 0.08}, 0.42, Enum.EasingStyle.Exponential)
    if faceCorner then tween(faceCorner, {CornerRadius = UDim.new(0, 220)}, 0.34, Enum.EasingStyle.Quint) end
    if innerCorner then tween(innerCorner, {CornerRadius = UDim.new(0, 220)}, 0.34, Enum.EasingStyle.Quint) end
    tween(face, {GroupTransparency = 1}, 0.32, Enum.EasingStyle.Quad) tween(faceStroke, {Transparency = 1}, 0.24)
    task.delay(0.24, function() if self._stateGeneration == generation and not self._destroyed then self:_updateReopenButton() end end)
    task.delay(0.46, function() self._animatingHide = false self:_restoreCorners() if self._stateGeneration == generation and self.State ~= "Open" then root.Visible, root.Position = false, self._basePosition end end)
end

function Window:_playMorphFromIcon(generation)
    self._animatingHide = true self:_clearCollapseFX() self:_restoreCorners()
    local root, face = self.Root, self:_activeFace()
    local faceCorner = self._showingSettings and self._settingsCorner or self._bodyCorner
    local innerCorner = (self._showingSettings and self._backAtmo or self._frontAtmo).InnerCorner
    local faceStroke = self._showingSettings and self.SettingsStroke or self.BodyStroke
    local fitScale, iconCenter, targetCenter = self._fitScale or 1, self:_getReopenCenter(), self._centerPx or (self.Gui.AbsoluteSize * 0.5)
    root.Size, root.Position, self.Scale.Scale = self._defaultSize or UDim2.fromOffset(640, 480), UDim2.fromOffset(iconCenter.X, iconCenter.Y), 0.08
    if faceCorner then faceCorner.CornerRadius = UDim.new(0, 220) end if innerCorner then innerCorner.CornerRadius = UDim.new(0, 220) end
    face.GroupTransparency, faceStroke.Transparency, root.Visible = 1, 1, true if self.Shadow then self.Shadow.Visible = false end
    tween(root, {Position = UDim2.fromOffset(targetCenter.X, targetCenter.Y)}, 0.46, Enum.EasingStyle.Exponential)
    tween(self.Scale, {Scale = fitScale}, 0.46, Enum.EasingStyle.Exponential)
    if faceCorner then tween(faceCorner, {CornerRadius = UDim.new(0, BODY_RADIUS)}, 0.36, Enum.EasingStyle.Quint) end
    if innerCorner then tween(innerCorner, {CornerRadius = UDim.new(0, BODY_RADIUS - 1)}, 0.36, Enum.EasingStyle.Quint) end
    tween(face, {GroupTransparency = 0}, 0.34, Enum.EasingStyle.Exponential) tween(faceStroke, {Transparency = 0.08}, 0.3)
    task.delay(0.48, function() self._animatingHide = false if self._stateGeneration ~= generation or self._destroyed then return end self:_restoreCorners() if self.Mode3D == "Mouse Tilt (from 3D)" and workspace.CurrentCamera then self:_enterLive3D() end self:_syncShadowVisibility() self:_sweepShine() end)
end

function Window:_animateTaskbarIn()
    local tb = self.Taskbar
    tb.Position = self._taskbarBase
    self._taskbarScale.Scale = 0.96
    self._taskbarBar.GroupTransparency, self._taskbarStroke.Transparency, self._taskbarShadow.ImageTransparency, tb.Visible = 1, 1, 1, true
    self._syncTaskbarWidth() task.defer(self._syncTaskbarWidth)
    tween(self._taskbarBar, {GroupTransparency = 0}, 0.24)
    tween(self._taskbarStroke, {Transparency = 0.08}, 0.24)
    tween(self._taskbarShadow, {ImageTransparency = 0.62}, 0.3)
    tween(self._taskbarScale, {Scale = 1}, 0.28, Enum.EasingStyle.Exponential)
end
function Window:_animateTaskbarOut()
    tween(self._taskbarBar, {GroupTransparency = 1}, 0.18)
    tween(self._taskbarStroke, {Transparency = 1}, 0.16)
    tween(self._taskbarShadow, {ImageTransparency = 1}, 0.18)
    tween(self._taskbarScale, {Scale = 0.96}, 0.18)
end

function Window:_setState(state)
    if state == self.State or not self._introDone or self._destroyed or self._transitioning or self._animatingHide then return end
    local prev = self.State
    self.State, self.Open = state, state == "Open"
    if self.OpenButton then self.OpenButton.Visible = state ~= "Taskbar" end
    if state ~= "Hidden" then self:_updateReopenButton() end
    self:_hideTooltip() self:_setUnread(0) self:_syncLoops() self:_updateBackdrop()
    if state == "Taskbar" or prev == "Taskbar" then playSound("Whoosh") else playSound(state == "Open" and "Open" or "Close") end
    if prev ~= "Hidden" then self._lastVisibleState = prev end
    self._stateGeneration += 1
    local gen = self._stateGeneration
    if state == "Open" then
        if prev == "Taskbar" then self:_playExpandFromTaskbar(gen)
        else self:_playMorphFromIcon(gen) end
        task.delay(0.55, function() if self._stateGeneration == gen and not self._destroyed then self:_clampToScreen() end end)
    elseif state == "Taskbar" then
        if prev == "Open" then self:_playCollapseToTaskbar(gen)
        else self:_updateReopenButton() self:_animateTaskbarIn() end
    else
        if prev == "Open" then self:_playMorphToIcon(gen)
        else self:_animateTaskbarOut() task.delay(0.2, function() if self._stateGeneration == gen and self.State ~= "Taskbar" then self.Taskbar.Visible = false end end) self:_updateReopenButton() end
    end
end

function Window:Toggle(v) if not self._introDone then return end self:_setState((v == nil and self.State ~= "Open" or v == true) and "Open" or "Hidden") end
function Window:Collapse(v) if not self._introDone then return end if v == nil then v = self.State == "Open" end if v and not self.CollapseEnabled then self:_setState("Hidden") self:_hintReopen() return end self:_setState(v and "Taskbar" or "Open") end
function Window:SetCollapseEnabled(e) e = e ~= false if self.CollapseEnabled == e then return end self.CollapseEnabled = e if self._collapseUiSet then self._collapseUiSet(e) end if not e and self.State == "Taskbar" then self:_setState("Open") end safeCall(self._onCollapseEnabled, e) end
function Window:SetCursorEverywhere(e) self.CursorEverywhere = e ~= false end
function Window:_hintReopen() if isTouch or self._destroyed then return end local n = os.clock() if n - (self._lastReopenHint or -100) < 20 then return end self._lastReopenHint = n self:Notify({Title = "UI hidden", Content = "Press " .. getKeyName(self.Keybind) .. " or click the icon to reopen", Type = "Info", Duration = 3.2}) end
function Window:_toggleVisibility()
    if not self._introDone then return end
    if self.State == "Hidden" then local r = self._lastVisibleState or "Open" if r == "Taskbar" and not self.CollapseEnabled then r = "Open" end self:_setState(r)
    elseif self.CollapseEnabled and self.State == "Open" then self:_setState("Taskbar")
    else self:_setState("Hidden") end
end

local function popIn(o, d, f) if not o.Visible and not f then return end o.Visible = false task.delay(d, function() if not o.Parent then return end local ps = create("UIScale", {Scale = 0.94, Parent = o}) o.Visible = true tween(ps, {Scale = 1}, 0.4, Enum.EasingStyle.Exponential) task.delay(0.42, function() ps:Destroy() end) end) end
local function popScale(o, d) local p = create("UIScale", {Scale = 0.94, Parent = o}) task.delay(d, function() if p.Parent then tween(p, {Scale = 1}, 0.42, Enum.EasingStyle.Exponential) task.delay(0.44, function() p:Destroy() end) end end) end
function Window:_revealCards(tab, d) if not tab then return end local i = 0 for _, c in ipairs(tab.List:GetChildren()) do if c:IsA("GuiObject") and c.Visible then popScale(c, (d or 0) + math.min(i * 0.025, 0.25)) i += 1 end end end

function Window:_playIntro(fl)
    if self._introDone then return end self._introDone = true
    if not Library._soundsPreloaded then Library._soundsPreloaded = true Library:PreloadSounds() end
    task.delay(1, function() self._autoSaveReady = true end)
    local root, body, scale, home = self.Root, self.Body, self.Scale, UDim2.fromScale(0.5, 0.5)
    if self.CurrentTab then self:_revealCards(self.CurrentTab, fl and 0.14 or 0.22) end
    root.Visible = true
    if fl then scale.Scale, root.Position = self._fitScale or 1, home tween(body, {GroupTransparency = 0}, 0.34, Enum.EasingStyle.Exponential) tween(self.BodyStroke, {Transparency = 0.08}, 0.32)
    else root.Position = home + UDim2.fromOffset(0, 22) tween(scale, {Scale = self._fitScale or 1}, 0.5, Enum.EasingStyle.Exponential) tween(root, {Position = home}, 0.5, Enum.EasingStyle.Exponential) tween(body, {GroupTransparency = 0}, 0.36) tween(self.BodyStroke, {Transparency = 0.08}, 0.36) end
    self:_syncShadowVisibility() self._basePosition = home
    for i, s in ipairs(self.Sections or {}) do popIn(s.Header, 0.07 + i * 0.045, true) end
    for i, t in ipairs(self.Tabs) do popIn(t._button, 0.09 + i * 0.045, true) end
    self.Indicator.Visible = false
    local ci = table.find(self.Tabs, self.CurrentTab) or rawlen(self.Tabs)
    task.delay(0.14 + ci * 0.045, function() if self.CurrentTab then self:_placeIndicator(self.CurrentTab) end end)
    task.delay(0.45, function() if self._destroyed or not self.Open then return end if self.Mode3D == "Mouse Tilt (from 3D)" and workspace.CurrentCamera then self:_enterLive3D() end self:_sweepShine() end)
end

function Window:_showLoader(options)
    local dur = options.LoadingDuration or 1.35
    local ld = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 16), Size = UDim2.fromOffset(324, 136), BackgroundTransparency = 1, ZIndex = 10, Parent = self.Gui})
    local ls = create("UIScale", {Scale = 0.92, Parent = ld})
    local card = create("CanvasGroup", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.GlassTint, BackgroundTransparency = 0.28, BorderSizePixel = 0, GroupTransparency = 1, Parent = ld})
    local cc, cs = addCorner(card, UDim.new(0, 18)), addStroke(card, Color3.new(1, 1, 1), 1, 1.5)
    addFresnelGradient(cs, 42, 0.06, 0.52) createGlassBackdropBase(card, -1, 1) createGlassSheenBand(card, 0) createGlassGrain(card, 0.93, 0) createGlassTopEdge(card, 2, 0.14)
    local oh = create("Frame", {Position = UDim2.fromOffset(18, 19), Size = UDim2.fromOffset(56, 56), BackgroundTransparency = 1, Parent = card})
    local or_ = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = oh}) addCorner(or_, UDim.new(1, 0))
    local ost = addStroke(or_, Color3.new(1, 1, 1), 0.25, 1.5)
    create("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Theme.Accent), ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(1, Theme.Accent)}), Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.88), NumberSequenceKeypoint.new(1, 0)}), Rotation = 0, Parent = ost})
    local spT = TweenService:Create(or_, TweenInfo.new(1.4, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), {Rotation = 360}) spT:Play()
    local ih = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(42, 42), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = oh}) addCorner(ih, UDim.new(0, 12))
    local ii = create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(22, 20), Rotation = -12, BackgroundTransparency = 1, ImageColor3 = Theme.OnAccent, ImageTransparency = 1, ScaleType = Enum.ScaleType.Fit, Parent = ih}) applyIcon(ii, options.Icon or Assets.Logo)
    task.delay(0.14, function() tween(ii, {Rotation = 0}, 0.55, Enum.EasingStyle.Exponential) tween(ii, {ImageTransparency = 0}, 0.36) end)
    createLabel({Position = UDim2.fromOffset(86, 28), Size = UDim2.new(1, -108, 0, 22), Text = options.LoadingTitle or options.Title or "Frost Glass", TextSize = 19, FontFace = Fonts.Bold, Parent = card})
    local sl = createLabel({Position = UDim2.fromOffset(86, 51), Size = UDim2.new(1, -108, 0, 16), Text = options.LoadingText or options.Subtitle or "Initializing", TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = card})
    local pt = create("Frame", {Position = UDim2.new(0, 24, 1, -28), Size = UDim2.new(1, -48, 0, 4), BackgroundColor3 = Theme.Track, BackgroundTransparency = 0.25, BorderSizePixel = 0, ClipsDescendants = true, Parent = card}) addCorner(pt, UDim.new(1, 0))
    local pf = create("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.Accent, BorderSizePixel = 0, Parent = pt}) addCorner(pf, UDim.new(1, 0))
    local sh = create("Frame", {Position = UDim2.fromScale(-0.4, 0), Size = UDim2.fromScale(0.4, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.4, BorderSizePixel = 0, ZIndex = 2, Parent = pt})
    create("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1)}), Parent = sh})
    tween(card, {GroupTransparency = 0}, 0.42, Enum.EasingStyle.Exponential) tween(ld, {Position = UDim2.fromScale(0.5, 0.5)}, 0.42, Enum.EasingStyle.Exponential) tween(ls, {Scale = 1}, 0.48, Enum.EasingStyle.Exponential)
    local shT = TweenService:Create(sh, TweenInfo.new(1.05, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1), {Position = UDim2.fromScale(1, 0)}) shT:Play()
    tween(pf, {Size = UDim2.fromScale(0.86, 1)}, dur * 0.8, Enum.EasingStyle.Quart) task.spawn(getIconLibrary)
    local steps = options.LoadingSteps or {"Calibrating frost glass", "Loading monochrome icons", "Preparing nebula audio"}
    for i, st in ipairs(steps) do task.delay(dur * (i - 1) / rawlen(steps), function() if card.Parent then sl.Text = st end end) end
    task.delay(dur, function()
        tween(pf, {Size = UDim2.fromScale(1, 1)}, 0.24, Enum.EasingStyle.Exponential)
        task.delay(0.24, function()
            spT:Cancel() shT:Cancel()
            for _, c in ipairs(card:GetChildren()) do if c:IsA("TextLabel") then tween(c, {TextTransparency = 1}, 0.14) end end
            tween(ih, {BackgroundTransparency = 1}, 0.14) tween(ii, {ImageTransparency = 1}, 0.14) tween(ost, {Transparency = 1}, 0.14) tween(pt, {BackgroundTransparency = 1}, 0.14) tween(pf, {BackgroundTransparency = 1}, 0.14) tween(sh, {BackgroundTransparency = 1}, 0.1)
            local fs, ws = self._fitScale or 1, self.Root.Size
            tween(ld, {Size = UDim2.fromOffset(ws.X.Offset * fs, ws.Y.Offset * fs), Position = UDim2.fromScale(0.5, 0.5)}, 0.5, Enum.EasingStyle.Exponential) tween(cc, {CornerRadius = UDim.new(0, BODY_RADIUS)}, 0.5, Enum.EasingStyle.Exponential) tween(ls, {Scale = 1}, 0.5, Enum.EasingStyle.Exponential)
            task.delay(0.26, function() self:_playIntro(true) tween(card, {GroupTransparency = 1}, 0.26) tween(cs, {Transparency = 1}, 0.2) end)
            task.delay(0.58, function() ld:Destroy() end)
        end)
    end)
end

function Window:_fitToScreen(inst) local gs = self.Gui.AbsoluteSize if gs.X == 0 or gs.Y == 0 then return end local rs = self.Root.Size self._fitScale = math.clamp(math.min(1, (gs.X - 24) / math.max(rs.X.Offset, 1), (gs.Y - 24) / math.max(rs.Y.Offset, 1)) * (self.UserScale or 1), 0.45, 1.35) if self._introDone and self.Open and not self._transitioning and not self._animatingHide then if inst then self.Scale.Scale = self._fitScale else tween(self.Scale, {Scale = self._fitScale}, 0.2) end end end
function Window:_clampToScreen() if not self.KeepOnScreen or not self.Open then return end local gs, hw, hh = self.Gui.AbsoluteSize, self.Root.Size.X.Offset * (self._fitScale or 1) * 0.5, self.Root.Size.Y.Offset * (self._fitScale or 1) * 0.5 local c = self._centerPx or (self.Root.AbsolutePosition + self.Root.AbsoluteSize * 0.5 - self.Gui.AbsolutePosition) local cl = Vector2.new(math.clamp(c.X, math.min(hw, gs.X / 2), math.max(gs.X - hw, gs.X / 2)), math.clamp(c.Y, math.min(hh, gs.Y / 2), math.max(gs.Y - hh, gs.Y / 2))) self._centerPx = cl if (cl - c).Magnitude > 0.5 then self._basePosition = UDim2.fromOffset(cl.X, cl.Y) tween(self.Root, {Position = self._basePosition}, 0.28, Enum.EasingStyle.Exponential) end end

function Window:_createReopenButton(options)
    local shape = options.ReopenButton
    if shape == false then return end
    if shape == nil or shape == true then shape = "Circle" end
    local gui = self.Gui
    local function computeSize()
        local vp = gui.AbsoluteSize
        local minDim = math.min(vp.X > 0 and vp.X or 1280, vp.Y > 0 and vp.Y or 720)
        return math.clamp(math.floor(minDim * 0.056), isTouch and 46 or 42, isTouch and 56 or 52)
    end
    local sz = computeSize()
    local radius = shape == "Square" and UDim.new(0, math.floor(sz * 0.32)) or UDim.new(1, 0)
    local holder = create("Frame", {
        Name = "ReopenButton",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, isTouch and 14 or 18, 0.5, 0),
        Size = UDim2.fromOffset(sz, sz),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 42,
        Parent = gui
    })
    local holderScale = create("UIScale", {Scale = 0.01, Parent = holder})

    local ring = create("Frame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 42, Parent = holder})
    local ringCorner = addCorner(ring, radius)
    loopTween(create("UIScale", {Parent = ring}), {Scale = 1.24}, 1.45)
    loopTween(addStroke(ring, Theme.Accent, 0.48, 1.4), {Transparency = 1}, 1.45)

    local orb = create("CanvasGroup", {
        Name = "Orb",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.GlassTint,
        BackgroundTransparency = 0.16,
        BorderSizePixel = 0,
        ZIndex = 43,
        Parent = holder
    })
    local orbCorner = addCorner(orb, radius)
    local orbStroke = addStroke(orb, Color3.new(1, 1, 1), 0.1, 1.5)
    addFresnelGradient(orbStroke, 42, 0.05, 0.52)

    local baseLayer = createGlassBackdropBase(orb, 0, 1)
    local baseCorner = addCorner(baseLayer, radius)
    local grainLayer = createGlassGrain(orb, 0.93, 1)
    local grainCorner = grainLayer and addCorner(grainLayer, radius) or nil
    local topSheen = createGlassSheenBand(orb, 1)
    local sheenCorner = addCorner(topSheen, radius)
    local logo = create("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(0.52, 0.52),
        BackgroundTransparency = 1,
        ImageColor3 = Theme.Accent,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 2,
        Parent = orb
    })
    applyIcon(logo, options.Icon or Assets.Logo)

    local hitBtn = create("TextButton", {
        Name = "Hit",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 46,
        Parent = holder
    })

    local activeDot = create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -1, 0, 1),
        Size = UDim2.fromOffset(9, 9),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 47,
        Parent = holder
    })
    addCorner(activeDot, UDim.new(1, 0))
    addStroke(activeDot, Color3.new(1, 1, 1), 0, 1.5)

    self._reopenSize, self._reopenHolder, self._reopenScale, self._reopenShape, self._reopenLogo, self._reopenStatusDot = sz, holder, holderScale, shape, logo, activeDot
    local function updateSize()
        local ns = computeSize()
        self._reopenSize = ns
        holder.Size = UDim2.fromOffset(ns, ns)
        if shape == "Square" then
            local r = UDim.new(0, math.floor(ns * 0.32))
            ringCorner.CornerRadius, orbCorner.CornerRadius, baseCorner.CornerRadius, sheenCorner.CornerRadius = r, r, r, r
            if grainCorner then grainCorner.CornerRadius = r end
        end
    end
    table.insert(self._connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateSize))

    bindHover(hitBtn, function()
        tween(holderScale, {Scale = 1.08}, 0.16, Enum.EasingStyle.Exponential)
        tween(orbStroke, {Color = Theme.StrokeHover, Transparency = 0.02}, 0.16)
    end, function()
        tween(holderScale, {Scale = 1}, 0.22, Enum.EasingStyle.Exponential)
        tween(orbStroke, {Color = Color3.new(1, 1, 1), Transparency = 0.1}, 0.22)
    end)
    self:_bindTooltip(hitBtn, "Open UI  -  drag to move")

    local pressing, moved, grabOffset, pressOrigin = false, false, Vector2.zero, Vector2.zero
    hitBtn.InputBegan:Connect(function(input)
        if isPointerPress(input) then
            pressing, moved, pressOrigin = true, false, getPointerPosition()
            grabOffset = pressOrigin - holder.AbsolutePosition
            tween(holderScale, {Scale = 0.9}, 0.08)
        end
    end)
    table.insert(self._connections, UserInputService.InputChanged:Connect(function(input)
        if not pressing or not isPointerMove(input) then return end
        local ptr = getPointerPosition()
        if (ptr - pressOrigin).Magnitude > 6 then moved = true end
        if not moved then return end
        local target = ptr - grabOffset - gui.AbsolutePosition
        holder.AnchorPoint = Vector2.new(0, 0)
        holder.Position = UDim2.fromOffset(math.clamp(target.X, 4, math.max(gui.AbsoluteSize.X - self._reopenSize - 4, 4)), math.clamp(target.Y, 4, math.max(gui.AbsoluteSize.Y - self._reopenSize - 4, 4)))
    end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
        if pressing and isPointerPress(input) then
            pressing = false
            tween(holderScale, {Scale = 1}, 0.28, Enum.EasingStyle.Exponential)
            if not moved then
                playSound("Open")
                self:Toggle(true)
            else
                local edgeMargin = isTouch and 14 or 18
                local cx = holder.AbsolutePosition.X + self._reopenSize * 0.5 - gui.AbsolutePosition.X
                local cy = holder.AbsolutePosition.Y - gui.AbsolutePosition.Y
                if cx < gui.AbsoluteSize.X * 0.22 then
                    tween(holder, {Position = UDim2.fromOffset(edgeMargin, cy)}, 0.3, Enum.EasingStyle.Exponential)
                elseif cx > gui.AbsoluteSize.X * 0.78 then
                    tween(holder, {Position = UDim2.fromOffset(gui.AbsoluteSize.X - self._reopenSize - edgeMargin, cy)}, 0.3, Enum.EasingStyle.Exponential)
                end
            end
        end
    end))
end

function Window:_updateReopenButton()
    local holder = self._reopenHolder if not holder then return end
    self._reopenToken = (self._reopenToken or 0) + 1
    local tk = self._reopenToken
    if self.State == "Hidden" and not self._destroyed then
        holder.Visible = true
        self._reopenScale.Scale = 0.25
        tween(self._reopenScale, {Scale = 1}, 0.42, Enum.EasingStyle.Exponential)
    else
        tween(self._reopenScale, {Scale = 0.01}, 0.24, Enum.EasingStyle.Exponential)
        task.delay(0.26, function() if self._reopenToken == tk then holder.Visible = false end end)
    end
end

function Window:_createOpenButton(options)
    local gui = self.Gui
    local btn = create("TextButton", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.fromOffset(0, 40), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Card, BackgroundTransparency = 0.22, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 30, Parent = gui})
    addCorner(btn, UDim.new(1, 0)) addStroke(btn, Color3.new(1, 1, 1), 0.25, 1.2) addGradient(btn, Theme.SkyMiddle, Theme.Card, 90) addPadding(btn, 12, 16)
    local bi = create("ImageLabel", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(20, 18), BackgroundTransparency = 1, ImageColor3 = Theme.Accent, ScaleType = Enum.ScaleType.Fit, ZIndex = 31, Parent = btn}) applyIcon(bi, options.Icon or Assets.Logo)
    createLabel({Position = UDim2.fromOffset(28, 0), Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = options.Title or "Frost Glass", TextSize = 13, FontFace = Fonts.Bold, TextTruncate = Enum.TextTruncate.None, ZIndex = 31, Parent = btn})
    self.OpenButton = btn
    local pr, mv, go, po = false, false, Vector2.zero, Vector2.zero
    btn.InputBegan:Connect(function(i) if isPointerPress(i) then pr, mv, po, go = true, false, getPointerPosition(), getPointerPosition() - btn.AbsolutePosition end end)
    table.insert(self._connections, UserInputService.InputChanged:Connect(function(i) if not pr or not isPointerMove(i) then return end local p = getPointerPosition() if (p - po).Magnitude > 4 then mv = true end if not mv then return end local t = p - go - gui.AbsolutePosition btn.AnchorPoint, btn.Position = Vector2.new(0, 0), UDim2.fromOffset(math.clamp(t.X, 0, math.max(gui.AbsoluteSize.X - btn.AbsoluteSize.X, 0)), math.clamp(t.Y, 0, math.max(gui.AbsoluteSize.Y - btn.AbsoluteSize.Y, 0))) end))
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(i) if pr and isPointerPress(i) then pr = false if not mv then self:Toggle() end end end))
end

function Window:_enableResize(minSz)
    local maxSz = self.MaxSize or Vector2.new(math.huge, math.huge)
    local grip = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, 4, 1, 4), Size = UDim2.fromOffset(32, 32), BackgroundTransparency = 1, Active = true, ZIndex = 20, Parent = self.Root})
    self._grip = grip
    local gi = create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, -16, 0.5, -16), Size = UDim2.fromOffset(96, 96), BackgroundTransparency = 1, Image = Assets.Grip, ImageColor3 = Theme.Accent, ImageTransparency = 0.82, ZIndex = 20, Parent = grip})
    local rs, ss, sp, ts = false, self.Root.Size, Vector2.zero, nil
    grip.InputBegan:Connect(function(i) if isPointerPress(i) and not self._transitioning and not self._animatingHide then rs, ss, sp = true, self.Root.Size, getPointerPosition() tween(gi, {ImageTransparency = 0.35}, 0.1) end end)
    grip.MouseEnter:Connect(function() if not rs then tween(gi, {ImageTransparency = 0.35}, 0.1) end end) grip.MouseLeave:Connect(function() if not rs then tween(gi, {ImageTransparency = 0.82}, 0.17) end end)
    table.insert(self._connections, UserInputService.InputEnded:Connect(function(i) if rs and isPointerPress(i) then rs = false tween(gi, {ImageTransparency = 0.82}, 0.17) if ts then self.Root.Size, self._defaultSize, ts = UDim2.fromOffset(ts.X, ts.Y), UDim2.fromOffset(ts.X, ts.Y), nil end self:_fitToScreen() self:_clampToScreen() end end))
    table.insert(self._frameSteps, function(dt) if not rs then return end local d = (getPointerPosition() - sp) / math.max(self.Scale.Scale, 0.01) ts = Vector2.new(math.clamp(ss.X.Offset + d.X * 2, minSz.X, maxSz.X), math.clamp(ss.Y.Offset + d.Y * 2, minSz.Y, maxSz.Y)) local cur = Vector2.new(self.Root.Size.X.Offset, self.Root.Size.Y.Offset) local bl = cur:Lerp(ts, 1 - math.exp(-dt * 35)) bl = Vector2.new(math.floor(bl.X + 0.5), math.floor(bl.Y + 0.5)) if bl ~= cur then self.Root.Size, self._defaultSize = UDim2.fromOffset(bl.X, bl.Y), UDim2.fromOffset(bl.X, bl.Y) end end)
end

local function sanitizeConfigName(n) n = tostring(n or ""):gsub("[%c/\\:%*%?\"<>|]", ""):gsub("%.%.+", "."):gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "") return n ~= "" and n or nil end
local function getConfigPath(w, n) local cn = sanitizeConfigName(n) if not cn then return nil, "invalid config name" end return w.ConfigFolder .. "/" .. cn .. ".json", cn end
local function fileApiAvailable() return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function" end
local function ensureFolder(f) if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(f) then makefolder(f) end end
local function serializeFlag(fl) local ft, v = fl._type, fl:Get() if ft == "Keybind" then return {Type = ft, Value = v and v.Name or nil} elseif ft == "ColorPicker" then return {Type = ft, Value = {v.R, v.G, v.B}} elseif ft == "RangeSlider" then return {Type = ft, Value = {v[1], v[2]}} end return {Type = ft, Value = v} end
local function applyFlag(fl, sv, sl) local ft, v = fl._type, sv.Value if ft == "Keybind" then fl:Set(parseKeyCode(v), sl) elseif ft == "ColorPicker" then if type(v) == "table" then fl:Set(Color3.new(v[1], v[2], v[3]), sl) end elseif ft == "RangeSlider" then if type(v) == "table" then fl:Set(v, sl) end elseif v ~= nil then fl:Set(v, sl) end end
function Window:SaveConfig(cn) if not fileApiAvailable() then return false, "file API unavailable" end local p, cl = getConfigPath(self, cn or self.ConfigName) if not p then return false, cl end local d = {} for fn, fl in pairs(self.Flags) do if fl._type and type(fl.Get) == "function" then d[fn] = serializeFlag(fl) end end local ok, e = pcall(function() ensureFolder(self.ConfigFolder) writefile(p, HttpService:JSONEncode(d)) end) if ok then self.ConfigName = cl end return ok, e end
function Window:LoadConfig(cn, sl) if not fileApiAvailable() then return false, "file API unavailable" end local p, cl = getConfigPath(self, cn or self.ConfigName) if not p then return false, cl end if not isfile(p) then return false, "no config named " .. cl end local ok, d = pcall(function() return HttpService:JSONDecode(readfile(p)) end) if not ok or type(d) ~= "table" then return false, "config is not valid JSON" end local pv = self._autoSaveEnabled self._autoSaveEnabled = false for fn, sv in pairs(d) do local fl = self.Flags[fn] if fl and type(fl.Set) == "function" and type(sv) == "table" and sv.Type == fl._type then pcall(applyFlag, fl, sv, sl == true) end end self._autoSaveEnabled, self._autoSaveReady, self.ConfigName = pv, true, cl return true end
function Window:DeleteConfig(cn) if not fileApiAvailable() or type(delfile) ~= "function" then return false, "file API unavailable" end local p, c = getConfigPath(self, cn) if not p then return false, c end if not isfile(p) then return false, "no config named " .. c end return pcall(delfile, p) end
function Window:ListConfigs() local ns = {} if type(listfiles) ~= "function" or type(isfolder) ~= "function" or not isfolder(self.ConfigFolder) then return ns end for _, p in ipairs(listfiles(self.ConfigFolder)) do local n = p:match("([^/\\]+)%.json$") if n then table.insert(ns, n) end end table.sort(ns) return ns end
function Window:SetAutoSave(e) self._autoSaveEnabled = e == true end
function Window:_autoSave() if not self._autoSaveEnabled or self._destroyed or not self._autoSaveReady or self._autoSavePending then return end self._autoSavePending = true task.delay(0.5, function() self._autoSavePending = false if not self._destroyed then self:SaveConfig(self.ConfigName) end end) end

function Window:_createTooltip()
    local t = create("CanvasGroup", {Name = "Tooltip", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Text, BackgroundTransparency = 0.06, BorderSizePixel = 0, GroupTransparency = 1, Visible = false, ZIndex = 60, Parent = self.Gui})
    addCorner(t, UDim.new(0, 8)) addStroke(t, Color3.new(1, 1, 1), 0.72) addPadding(t, 10, 10)
    self._tooltipLabel = createLabel({Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), TextTruncate = Enum.TextTruncate.None, ZIndex = 61, Parent = t})
    self._tooltip, self._tooltipToken = t, 0
end
function Window:_showTooltip(obj, msg)
    local t, gui = self._tooltip, self.Gui self._tooltipLabel.Text = msg
    local cx, bY, tY
    if self._in3D and self._rig3D and self._rig3D.Part.Parent and obj:IsDescendantOf(self:_activeFace()) then
        local cam, pt, cv = workspace.CurrentCamera, self._rig3D.Part, self._rig3D.FrontGui.CanvasSize
        local function ts(px, py) local sp = cam:WorldToViewportPoint(pt.CFrame:PointToWorldSpace(Vector3.new((px / math.max(cv.X, 1) - 0.5) * pt.Size.X, (0.5 - py / math.max(cv.Y, 1)) * pt.Size.Y, pt.Size.Z * 0.5))) return sp.X, sp.Y end
        local ox = obj.AbsolutePosition.X + obj.AbsoluteSize.X * 0.5 cx, bY = ts(ox, obj.AbsolutePosition.Y + obj.AbsoluteSize.Y) _, tY = ts(ox, obj.AbsolutePosition.Y) bY += 8 tY -= 34
    else local op = obj.AbsolutePosition - gui.AbsolutePosition cx, bY, tY = op.X + obj.AbsoluteSize.X / 2, op.Y + obj.AbsoluteSize.Y + 8, op.Y - 34 end
    local y = bY + 26 > gui.AbsoluteSize.Y - 6 and tY or bY
    t.Position, t.Visible = UDim2.fromOffset(cx, y), true tween(t, {GroupTransparency = 0}, 0.16)
    task.defer(function() local hw = t.AbsoluteSize.X / 2 t.Position = UDim2.fromOffset(math.clamp(cx, hw + 6, math.max(gui.AbsoluteSize.X - hw - 6, hw + 6)), y) end)
end
function Window:_hideTooltip() self._tooltipToken += 1 local tk = self._tooltipToken tween(self._tooltip, {GroupTransparency = 1}, 0.12) task.delay(0.14, function() if tk == self._tooltipToken then self._tooltip.Visible = false end end) end
function Window:_bindTooltip(obj, txt) if isTouch then return end local pv = buttonHovers[obj] bindHover(obj, function() if pv and pv.Enter then pv.Enter() end self._tooltipToken += 1 local tk = self._tooltipToken task.delay(0.45, function() if tk ~= self._tooltipToken or self._destroyed then return end self:_showTooltip(obj, tostring(type(txt) == "function" and txt() or txt)) end) end, function() if pv and pv.Leave then pv.Leave() end self:_hideTooltip() end) end
function Window:_setUnread(c) self._unread = c if c <= 0 then self._badge.Visible = false else self._badge.Visible, self._badgeLabel.Text = true, c > 9 and "9+" or tostring(c) end if self._reopenStatusDot then self._reopenStatusDot.Visible = c > 0 or (self._hudCount and tonumber(self._hudCount.Text) and tonumber(self._hudCount.Text) > 0) end end
function Window:_wiggleLogo() if not effectsEnabled then return end local l = self._taskbarLogo for i, a in ipairs({12, -8, 5, -2, 0}) do task.delay((i - 1) * 0.08, function() if l.Parent then tween(l, {Rotation = a}, 0.08, Enum.EasingStyle.Sine) end end) end end
function Window:_onNotify(nt) if nt == "Success" then playSound("Success") elseif nt == "Error" or nt == "Warning" then playSound("Error") else playSound("Notify") end if self.State == "Taskbar" then self:_setUnread(self._unread + 1) self:_wiggleLogo() elseif self.State == "Hidden" then self:_setUnread(self._unread + 1) end end
function Window:_poof(pos) if not effectsEnabled then return end playSound("Poof") for i = 1, 2 do local r = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, ZIndex = 45, Parent = self.Gui}) addCorner(r, UDim.new(1, 0)) local st = addStroke(r, Color3.new(1, 1, 1), 0.25, 2) task.delay((i - 1) * 0.08, function() tween(r, {Size = UDim2.fromOffset(96 + i * 32, 96 + i * 32)}, 0.54, Enum.EasingStyle.Exponential) tween(st, {Transparency = 1}, 0.54, Enum.EasingStyle.Exponential) task.delay(0.58, function() r:Destroy() end) end) end end
function Window:_sweepShine() local l = self._showingSettings and self._settingsEffectLayer or self._effectLayer if not effectsEnabled or not l or not l.Parent then return end local b = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(-0.2, 0, 0.5, 0), Size = UDim2.new(0, 148, 1.85, 0), Rotation = 16, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 50, Parent = l}) create("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.74), NumberSequenceKeypoint.new(1, 1)}), Parent = b}) tween(b, {Position = UDim2.new(1.2, 0, 0.5, 0)}, 0.88, Enum.EasingStyle.Exponential) task.delay(0.92, function() b:Destroy() end) end
function Window:Pulse() if not self._introDone or not self.Open then return end if not self._in3D then local fs = self._fitScale or 1 tween(self.Scale, {Scale = fs * 1.04}, 0.14, Enum.EasingStyle.Quad) task.delay(0.14, function() if not self._destroyed and self.Open then tween(self.Scale, {Scale = fs}, 0.42, Enum.EasingStyle.Exponential) end end) end self:_sweepShine() end
function Window:Restore() if self._destroyed then return end local wo = self.Open self:Toggle(true) task.delay(wo and 0 or 0.6, function() if not self._destroyed then self:Pulse() end end) self:Notify({Title = self._titleLabel.Text, Content = "Already running, so the existing window was brought back.", Type = "Info", Duration = 3}) end

function Window:_syncLoops()
    local fA, bA, tA = self.Open and not self._showingSettings and effectsEnabled, self.Open and self._showingSettings and effectsEnabled, self.State == "Taskbar" and effectsEnabled
    for _, e in ipairs(loopEntries) do
        local ins, a = e.Instance, nil
        if self.Body and ins:IsDescendantOf(self.Body) then a = fA or self._transitioning elseif self.SettingsBody and ins:IsDescendantOf(self.SettingsBody) then a = bA or self._transitioning elseif self.Taskbar and ins:IsDescendantOf(self.Taskbar) then a = tA elseif self._backdrop and ins:IsDescendantOf(self._backdrop) then a = self.Open and effectsEnabled and self.ScreenEffects and screenEffectsEnabled elseif self._reopenHolder and ins:IsDescendantOf(self._reopenHolder) then a = self.State == "Hidden" and effectsEnabled elseif self._hud and ins:IsDescendantOf(self._hud) then a = self.FeatureHUDEnabled and effectsEnabled elseif ins:IsDescendantOf(self.Gui) then a = effectsEnabled end
        if a ~= nil and e.Active ~= a then e.Active = a pcall(function() if a then e.Tween:Play() else e.Tween:Pause() end end) end
    end
end
function Window:_pruneLoops()
    for i = rawlen(loopEntries), 1, -1 do local ins = loopEntries[i].Instance if ins:IsDescendantOf(self.Gui) or (self._rig3D and self._rig3D.Folder and ins:IsDescendantOf(self._rig3D.Folder)) then pcall(function() loopEntries[i].Tween:Cancel() end) table.remove(loopEntries, i) end end
    for i = rawlen(sparkleHolders), 1, -1 do local sp = sparkleHolders[i] if sp:IsDescendantOf(self.Gui) or (self._rig3D and self._rig3D.Folder and sp:IsDescendantOf(self._rig3D.Folder)) then table.remove(sparkleHolders, i) end end
end
function Window:_acquireRing() for _, r in ipairs(self._ringPool) do if not r.Busy then return r end end if rawlen(self._ringPool) >= 5 then return nil end local f = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, ZIndex = 2, Parent = self._effectLayer}) addCorner(f, UDim.new(1, 0)) local r = {Frame = f, Stroke = addStroke(f, Color3.new(1, 1, 1), 1, 1.8), Busy = false} table.insert(self._ringPool, r) return r end
function Window:_clickBurst(pos, layer) local n = os.clock() if n - (self._lastBurst or 0) < 0.05 then return false end self._lastBurst = n local r = self:_acquireRing() if r then r.Busy = true local f, s = r.Frame, r.Stroke f.Parent, f.Position, f.Size, s.Color, s.Thickness, s.Transparency, f.Visible = layer or self._effectLayer, UDim2.fromOffset(pos.X, pos.Y), UDim2.fromOffset(8, 8), Color3.new(1, 1, 1), 1.8, 0.25, true tween(f, {Size = UDim2.fromOffset(78, 78)}, 0.5, Enum.EasingStyle.Exponential) tween(s, {Transparency = 1, Color = Theme.AccentSoft}, 0.5, Enum.EasingStyle.Exponential) task.delay(0.54, function() r.Busy, f.Visible = false, false end) end return true end
function Window:_enableClickEffects() self._ringPool = {} self:_listen("Began", function(i) if not self.ClickEffect or not effectsEnabled or not self.Open or not self._introDone or self._transitioning or self._animatingHide or not isPointerPress(i) then return end local fp = self:GetFacePointer() if not isPointInside(fp, self:_activeFace()) then return end local l, sc, pa = self._showingSettings and self._settingsEffectLayer or self._effectLayer, self._in3D and 1 or math.max(self.Scale.Scale, 0.01), os.clock() if self:_clickBurst((fp - l.AbsolutePosition) / sc, l) then task.defer(function() if lastControlPress < pa - 0.002 then playSound("Pop") end end) end end) end

function Window:_createBackdrop(options)
    self.ScreenEffects, self.BlurSize = options.ScreenEffects ~= false, options.BlurSize or 16
    local wash = create("Frame", {Name = "Backdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(240, 240, 242), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, ZIndex = 0, Parent = self.Gui})
    create("UIGradient", {Color = ColorSequence.new({ColorSequenceKeypoint.new(0, rgb(248, 248, 250)), ColorSequenceKeypoint.new(0.5, rgb(232, 232, 236)), ColorSequenceKeypoint.new(1, rgb(242, 242, 244))}), Rotation = 45, Parent = wash})
    local blur pcall(function() blur = Instance.new("BlurEffect") blur.Name, blur.Size, blur.Enabled, blur.Parent = "FrostGlassBlur", 0, false, game:GetService("Lighting") end)
    self._backdrop, self._blur = wash, blur
end
function Window:_updateBackdrop()
    local bd = self._backdrop if not bd then return end
    local on = self.Open and self.ScreenEffects and screenEffectsEnabled and not self._destroyed
    self._backdropGeneration = (self._backdropGeneration or 0) + 1 local g = self._backdropGeneration
    if on then
        if self._blur then self._blur.Enabled = true tween(self._blur, {Size = self.BlurSize}, 0.55, Enum.EasingStyle.Exponential) end
        if self._in3D then tween(bd, {BackgroundTransparency = 1}, 0.2) task.delay(0.24, function() if self._backdropGeneration == g and self._in3D then bd.Visible = false end end)
        else bd.Visible = true tween(bd, {BackgroundTransparency = 0.92}, 0.5) end
    else
        if self._blur then tween(self._blur, {Size = 0}, 0.3) end tween(bd, {BackgroundTransparency = 1}, 0.3)
        task.delay(0.34, function() if self._backdropGeneration == g then bd.Visible = false if self._blur then self._blur.Enabled = false end end end)
    end
    self:_syncLoops()
end
function Window:SetScreenEffects(e) self.ScreenEffects = e ~= false self:_updateBackdrop() end

local CURSOR_STYLES = {"Frost", "Obsidian", "Chrome", "Ivory", "Crimson"}
local CURSOR_ALIASES = {Puff = "Frost", Dream = "Chrome", Rain = "Obsidian", Sunny = "Ivory", Rainbow = "Chrome", Crystal = "Chrome", Prism = "Chrome", Pearl = "Ivory", Slate = "Obsidian"}
local ARROW_POINTS, ARROW_HEIGHT = {{0, 0}, {0, 17}, {4, 13}, {7, 20}, {10, 19}, {7, 12}, {12, 12}}, 21
local function polygonSpans(pts, h) local rows, n = {}, rawlen(pts) for y = 0, h - 1 do local sy, cr = y + 0.5, {} for i = 1, n do local a, b = pts[i], pts[i % n + 1] if (a[2] <= sy and b[2] > sy) or (b[2] <= sy and a[2] > sy) then table.insert(cr, a[1] + (sy - a[2]) * (b[1] - a[1]) / (b[2] - a[2])) end end table.sort(cr) local sp = {} for i = 1, rawlen(cr) - 1, 2 do table.insert(sp, {cr[i], cr[i + 1]}) end rows[y] = sp end return rows end
local function dilateSpans(rows, h) local out = {} for y = -1, h do local l = {} for nb = y - 1, y + 1 do for _, s in ipairs(rows[nb] or {}) do table.insert(l, {s[1] - 1, s[2] + 1}) end end table.sort(l, function(a, b) return a[1] < b[1] end) local m = {} for _, s in ipairs(l) do local last = m[rawlen(m)] if last and s[1] <= last[2] then last[2] = math.max(last[2], s[2]) else table.insert(m, {s[1], s[2]}) end end out[y] = m end return out end
local function buildArrow(root, tc, bc)
    local rows = polygonSpans(ARROW_POINTS, ARROW_HEIGHT) local out = dilateSpans(rows, ARROW_HEIGHT)
    local function p(sr, r0, r1, cf, z, ox, oy, tr, rh) for y = r0, r1 do for _, s in ipairs(sr[y] or {}) do create("Frame", {Position = UDim2.fromOffset(ox + s[1], oy + y), Size = UDim2.fromOffset(s[2] - s[1], rh), BackgroundColor3 = cf(y), BackgroundTransparency = tr, BorderSizePixel = 0, ZIndex = z, Parent = root}) end end end
    p(out, -1, ARROW_HEIGHT, function() return Theme.Shadow end, 103, 1.5, 2, 0.78, 1) p(out, -1, ARROW_HEIGHT, function() return Color3.new(1, 1, 1) end, 105, 0, 0, 0, 1.4) p(rows, 0, ARROW_HEIGHT - 1, function(y) return tc:Lerp(bc, y / (ARROW_HEIGHT - 1)) end, 106, 0, 0, 0, 1.4)
end
local CURSOR_PALETTES = {Frost = {rgb(248, 248, 250), rgb(162, 162, 170), {Color3.new(1, 1, 1), rgb(212, 212, 218)}}, Obsidian = {rgb(76, 76, 84), rgb(18, 18, 22), {rgb(124, 124, 132), rgb(64, 64, 70)}}, Chrome = {rgb(244, 244, 246), rgb(118, 118, 126), {rgb(228, 228, 232), rgb(174, 174, 180)}}, Ivory = {rgb(252, 250, 246), rgb(186, 180, 172), {Color3.new(1, 1, 1), rgb(232, 226, 218)}}, Crimson = {rgb(222, 168, 174), rgb(138, 42, 54), {rgb(218, 186, 190), rgb(156, 56, 66)}}}
function Window:_pickCursorStyle() local s = CURSOR_ALIASES[self.CursorStyle] or self.CursorStyle if s == "Cycle" then return CURSOR_STYLES[(table.find(CURSOR_STYLES, self._cursorSkin) or 0) % rawlen(CURSOR_STYLES) + 1] end if s == nil or s == "Random" then local c = {} for _, n in ipairs(CURSOR_STYLES) do if n ~= self._cursorSkin then table.insert(c, n) end end return c[math.random(1, rawlen(c))] end return table.find(CURSOR_STYLES, s) and s or CURSOR_STYLES[1] end
function Window:_buildCursor()
    local sk = self:_pickCursorStyle() self._cursorSkin = sk local pal = CURSOR_PALETTES[sk] or CURSOR_PALETTES.Frost
    local r = create("Frame", {Name = "FrostCursor", Size = UDim2.fromOffset(32, 32), BackgroundTransparency = 1, Visible = false, ZIndex = 100, Parent = self.Gui})
    local sc = create("UIScale", {Parent = r})
    create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(6, 9), Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1, Image = Assets.Glow, ImageColor3 = pal[2], ImageTransparency = 0.72, ZIndex = 101, Parent = r})
    buildArrow(r, pal[1], pal[2])
    local tr = {} for _ = 1, 7 do local o = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(6, 6), BackgroundColor3 = pal[3][1], BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, ZIndex = 99, Parent = self.Gui}) addCorner(o, UDim.new(1, 0)) table.insert(tr, {Frame = o, Busy = false}) end
    return {Root = r, Scale = sc, Trail = tr, TrailColors = pal[3], TrailClock = 0}
end
function Window:_destroyCursor() if not self._cursor then return end self._cursor.Root:Destroy() for _, o in ipairs(self._cursor.Trail) do o.Frame:Destroy() end self._cursor = nil end
function Window:SetCursorStyle(s) self.CursorStyle = s or "Random" if self._cursor then local sh = self._cursorShown == true self:_destroyCursor() self._cursor = self:_buildCursor() self._cursor.Root.Visible = sh end end
function Window:NextCursorStyle() self:SetCursorStyle(CURSOR_STYLES[(table.find(CURSOR_STYLES, self._cursorSkin or CURSOR_STYLES[1]) or 0) % rawlen(CURSOR_STYLES) + 1]) end
function Window:_cursorShouldShow(pt) if isTouch or self._destroyed or GuiService.MenuIsOpen then return false end local b = UserInputService.MouseBehavior if b ~= nil and b ~= Enum.MouseBehavior.Default then return false end if not self._cursorShown and UserInputService.MouseIconEnabled == false then return false end if self.CursorEverywhere then return true end if self.Open and isPointInside(self:GetFacePointer(), self:_activeFace()) then return true end if self.State == "Taskbar" and self.Taskbar.Visible and isPointInside(pt, self.Taskbar) then return true end if self.OpenButton and self.OpenButton.Visible and isPointInside(pt, self.OpenButton) then return true end return false end
function Window:_setCursorShown(sh) if sh and not self._cursorShown and self.CursorStyle == "Cycle" then self:_destroyCursor() self._cursor = self:_buildCursor() end self._cursorShown, self._cursor.Root.Visible = sh, sh if sh then if self._savedMouseIcon == nil then self._savedMouseIcon = UserInputService.MouseIconEnabled end UserInputService.MouseIconEnabled, self._cursorPosition = false, nil elseif self._savedMouseIcon ~= nil then UserInputService.MouseIconEnabled, self._savedMouseIcon = self._savedMouseIcon, nil end end
function Window:_cursorStep(dt)
    local c, rp = self._cursor, getPointerPosition() local sh = self:_cursorShouldShow(rp) if sh ~= self._cursorShown then self:_setCursorShown(sh) end if not sh then return end
    if UserInputService.MouseIconEnabled then UserInputService.MouseIconEnabled = false end
    local pos = rp - self.Gui.AbsolutePosition local prev = self._cursorPosition or pos self._cursorPosition = pos
    local v = (pos - prev) / math.max(dt, 0.001) c.Root.Position = UDim2.fromOffset(pos.X, pos.Y) c.TrailClock += dt
    if effectsEnabled and v.Magnitude > 140 and c.TrailClock > 0.05 then c.TrailClock = 0 for _, o in ipairs(c.Trail) do if not o.Busy then o.Busy = true local f = o.Frame f.Position, f.Size, f.BackgroundTransparency, f.BackgroundColor3, f.Visible = UDim2.fromOffset(pos.X + 8, pos.Y + 10), UDim2.fromOffset(6, 6), 0.44, c.TrailColors[math.random(1, rawlen(c.TrailColors))], true tween(f, {Size = UDim2.fromOffset(13, 13), BackgroundTransparency = 1}, 0.42, Enum.EasingStyle.Exponential) task.delay(0.45, function() o.Busy, f.Visible = false, false end) break end end end
end
function Window:SetCloudCursor(e)
    e = e == true self.CloudCursorEnabled = e if self._cursorIconSet then self._cursorIconSet(e) end safeCall(self._onCloudCursor, e)
    if e then
        if not self._cursor then self._cursor = self:_buildCursor() end
        if not self._cursorListening then self._cursorListening = true self:_listen("Began", function(i) if self._cursor and self._cursorShown and isPointerPress(i) then tween(self._cursor.Scale, {Scale = 0.84}, 0.07) end end) self:_listen("Ended", function(i) if self._cursor and isPointerPress(i) then tween(self._cursor.Scale, {Scale = 1}, 0.3, Enum.EasingStyle.Exponential) end end) end
        if not self._cursorStepFn then self._cursorStepFn = function(dt) self:_cursorStep(dt) end table.insert(self._frameSteps, self._cursorStepFn) end
    else
        if self._cursorStepFn then local idx = table.find(self._frameSteps, self._cursorStepFn) if idx then table.remove(self._frameSteps, idx) end self._cursorStepFn = nil end
        if self._cursorShown then self:_setCursorShown(false) end
    end
end

local function createEmptyState(p, ic, t)
    local h = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 6), Size = UDim2.fromOffset(220, 108), BackgroundTransparency = 1, Parent = p})
    local orb = create("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(54, 54), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.28, BorderSizePixel = 0, Parent = h}) addCorner(orb, UDim.new(0, 16)) addStroke(orb, Color3.new(1, 1, 1), 0.16, 1.4)
    applyIcon(create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, ImageColor3 = Theme.Muted, ScaleType = Enum.ScaleType.Fit, Parent = orb}), ic or "layers")
    return h, createLabel({Position = UDim2.fromOffset(0, 72), Size = UDim2.new(1, 0, 0, 16), Text = t, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, TextXAlignment = Enum.TextXAlignment.Center, Parent = h})
end
local function createStatCard(p, ord, ic, t, w)
    local c = create("Frame", {Size = UDim2.new(0.5, -4, 0, 62), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = w.LiquidGlass and math.clamp(w.GlassOpacity + 0.08, 0.08, 0.68) or (w.HasCustomBg and 0.24 or 0), BorderSizePixel = 0, LayoutOrder = ord, Parent = p})
    addCorner(c) addGradient(c, Theme.Card, Theme.CardShade, 90) local s, e = addStroke(c, Theme.Stroke, 0.18), createGlassTopEdge(c, 1, w.LiquidGlass and 0.16 or 1)
    table.insert(w._glassCards, {Frame = c, Stroke = s, Edge = e}) c:SetAttribute("NoDrag", true)
    local tx = 14 if ic then local ch = create("Frame", {Position = UDim2.fromOffset(12, 17), Size = UDim2.fromOffset(28, 28), BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.2, BorderSizePixel = 0, Parent = c}) addCorner(ch, UDim.new(0, 8)) addStroke(ch, Color3.new(1, 1, 1), 0.35) createIcon(ch, ic, Theme.Text, UDim2.new(0.5, -8, 0.5, 0)) tx = 50 end
    createLabel({Position = UDim2.fromOffset(tx, 12), Size = UDim2.new(1, -(tx + 12), 0, 16), Text = t, TextSize = 11, FontFace = Fonts.Bold, TextColor3 = Theme.Muted, Parent = c})
    return createLabel({Position = UDim2.fromOffset(tx, 32), Size = UDim2.new(1, -(tx + 12), 0, 18), Text = "…", TextSize = 15, FontFace = Fonts.Bold, Parent = c})
end

local origTr = setmetatable({}, {__mode = "k"})
local function fadeInTree(r)
    local es = {} local function rc(o, p) local og = origTr[o] if og == nil then og = o[p] origTr[o] = og end table.insert(es, {o, p, og}) end
    local function vs(pa) for _, c in ipairs(pa:GetChildren()) do if c:IsA("TextLabel") or c:IsA("TextButton") or c:IsA("TextBox") then rc(c, "TextTransparency") elseif c:IsA("ImageLabel") or c:IsA("ImageButton") then rc(c, "ImageTransparency") elseif c:IsA("UIStroke") then rc(c, "Transparency") elseif c:IsA("Frame") then rc(c, "BackgroundTransparency") end vs(c) end end
    if r:IsA("Frame") then rc(r, "BackgroundTransparency") end vs(r) for _, e in ipairs(es) do e[1][e[2]] = 1 tween(e[1], {[e[2]] = e[3]}, 0.28) end
end
local function slideIn(l, by) by = by or 0 l.GroupTransparency, l.Position, l.Visible = 1, UDim2.fromOffset(0, by + 12), true tween(l, {GroupTransparency = 0, Position = UDim2.fromOffset(0, by)}, 0.34, Enum.EasingStyle.Exponential) end

function Window:_buildHome(o)
    local ht = self:Tab({Name = o.Name or "Home", Desc = o.Desc, Icon = o.Icon or "house"})
    local l, cp, pe, pb = ht.List, o.Pages or o.Tabs, {}, nil
    if type(cp) == "table" and rawlen(cp) > 0 then pb = create("Frame", {Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, LayoutOrder = 1, Parent = l}) create("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = pb}) end
    local gr = o.Greeting if gr == nil then local h = tonumber(os.date("%H")) or 12 gr = "Good " .. (h < 12 and "morning" or (h < 18 and "afternoon" or "evening")) .. "." end
    local gc = create("Frame", {Size = UDim2.new(1, 0, 0, 66), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = self.LiquidGlass and math.clamp(self.GlassOpacity + 0.06, 0.06, 0.64) or (self.HasCustomBg and 0.24 or 0), BorderSizePixel = 0, ClipsDescendants = true, LayoutOrder = 2, Parent = l})
    gc:SetAttribute("NoDrag", true) addCorner(gc) addGradient(gc, Theme.Card, Theme.CardShade, 0) local gs, ge = addStroke(gc, Theme.Stroke, 0.18), createGlassTopEdge(gc, 2, self.LiquidGlass and 0.16 or 1) table.insert(self._glassCards, {Frame = gc, Stroke = gs, Edge = ge}) createGlassSheenBand(gc, 1)
    local av = create("ImageLabel", {Position = UDim2.fromOffset(12, 15), Size = UDim2.fromOffset(36, 36), BackgroundColor3 = Theme.Surface, BorderSizePixel = 0, ZIndex = 2, Parent = gc}) addCorner(av, UDim.new(0, 11)) addStroke(av, Color3.new(1, 1, 1), 0.18, 1.4)
    task.spawn(function() local ok, th = pcall(function() return Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100) end) if ok and th then av.Image = th end end)
    createLabel({Position = UDim2.fromOffset(58, 15), Size = UDim2.new(1, -74, 0, 18), Text = (o.Welcome or "Welcome, ") .. LocalPlayer.DisplayName, TextSize = 15, FontFace = Fonts.Bold, ZIndex = 2, Parent = gc})
    createLabel({Position = UDim2.fromOffset(58, 34), Size = UDim2.new(1, -74, 0, 16), Text = gr, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, ZIndex = 2, Parent = gc})
    local df = create("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 3, Parent = l}) create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = df})
    if o.Sections ~= false then createSectionChip(create("Frame", {Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = 1, Parent = df}), o.SectionName or "System info", 2, self) end
    local sg = create("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = df}) create("UIGridLayout", {CellSize = UDim2.new(0.5, -4, 0, 62), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sg})
    local en, so = {}, 0 for _, s in ipairs(o.Stats or {"FPS", "Ping", "Executor", "Game", "Region", "Time"}) do en[s] = true end
    local function aS(n, ic, t) if not en[n] then return nil end so += 1 return createStatCard(sg, so, ic, t, self) end
    local fV, pV, eV, gV, rV, tV, plV, uV = aS("FPS", "activity", "FPS"), aS("Ping", "wifi", "PING"), aS("Executor", "terminal", "EXECUTOR"), aS("Game", "gamepad-2", "GAME"), aS("Region", "globe", "REGION"), aS("Time", "clock", "TIME"), aS("Players", "users", "PLAYERS"), aS("Uptime", "timer", "SESSION")
    if eV then eV.Text = getExecutorName() end if gV then gV.Text = "Loading" task.spawn(function() gV.Text = getGameName() end) end if rV then rV.Text = "Loading" fetchServerRegion(function(r) rV.Text = r end) end
    local fc, sc = 0, os.clock() self:_listen("Render", function() fc += 1 end)
    task.spawn(function() while not self._destroyed and ht.List.Parent and ht._page.Parent do if not self.Open or self.CurrentTab ~= ht then fc = 0 task.wait(1) continue end if fV then fV.Text = tostring(fc) end fc = 0 if pV then local ok, p = pcall(function() return math.floor(LocalPlayer:GetNetworkPing() * 1000) end) pV.Text = (ok and p or 0) .. " ms" end if tV then tV.Text = os.date(o.TimeFormat or "%H:%M") end if plV then plV.Text = rawlen(Players:GetPlayers()) .. " / " .. Players.MaxPlayers end if uV then local s = math.floor(os.clock() - sc) uV.Text = string.format("%d:%02d", math.floor(s / 60), s % 60) end task.wait(1) end end)
    table.insert(pe, {Title = o.SectionName or "Details", Icon = o.TabIcon or "layout-grid", Frame = df})
    if pb then
        for _, pi in ipairs(cp) do
            local pf = create("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = false, LayoutOrder = 3, Parent = l}) create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = pf})
            if type(pi.Content) == "string" then local cc = create("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Card, BackgroundTransparency = self.LiquidGlass and math.clamp(self.GlassOpacity + 0.08, 0.08, 0.68) or 0, BorderSizePixel = 0, LayoutOrder = 1, Parent = pf}) cc:SetAttribute("NoDrag", true) addCorner(cc) table.insert(self._glassCards, {Frame = cc, Stroke = addStroke(cc, Theme.Stroke, 0.18)}) addPadding(cc, 14, 14, 12, 14) createLabel({Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = pi.Content, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top, Parent = cc}) end
            if type(pi.Entries) == "table" then for ei, e in ipairs(pi.Entries) do local ec = create("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Card, BackgroundTransparency = self.LiquidGlass and math.clamp(self.GlassOpacity + 0.08, 0.08, 0.68) or 0, BorderSizePixel = 0, LayoutOrder = ei, Parent = pf}) ec:SetAttribute("NoDrag", true) addCorner(ec) table.insert(self._glassCards, {Frame = ec, Stroke = addStroke(ec, Theme.Stroke, 0.18)}) addPadding(ec, 14, 14, 12, 14) create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4), Parent = ec}) local eh = create("Frame", {Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, LayoutOrder = 1, Parent = ec}) createLabel({Size = UDim2.new(1, -70, 1, 0), Text = e.Title or e.Version or "Update", TextSize = 14, FontFace = Fonts.Bold, Parent = eh}) if e.Date or e.Tag then local tc = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Surface, BackgroundTransparency = 0.22, BorderSizePixel = 0, Parent = eh}) addCorner(tc, UDim.new(0, 6)) addStroke(tc, Color3.new(1, 1, 1), 0.35) addPadding(tc, 8, 8) createLabel({Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = e.Tag or e.Date, TextSize = 11, FontFace = Fonts.Bold, TextColor3 = Theme.AccentText, TextTruncate = Enum.TextTruncate.None, Parent = tc}) end local bt = type(e.Changes) == "table" and ("• " .. table.concat(e.Changes, "\n• ")) or (e.Content or e.Body) if bt then createLabel({Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = bt, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = 2, Parent = ec}) end end end
            if type(pi.Build) == "function" then safeCall(pi.Build, pf) for _, ch in ipairs(pf:GetChildren()) do if ch:IsA("GuiObject") then ch:SetAttribute("NoDrag", true) end end end
            table.insert(pe, {Title = pi.Name or pi.Title or "Page", Icon = pi.Icon, Frame = pf})
        end
        local pl = {} local function sP(idx, inst) local cg = self._homeIndex ~= idx self._homeIndex = idx gc.Visible = idx == 1 if idx == 1 and cg and not inst then fadeInTree(gc) end for i, e in ipairs(pe) do local s = i == idx e.Frame.Visible = s if s and cg and not inst then for _, ch in ipairs(e.Frame:GetChildren()) do if ch:IsA("GuiObject") then fadeInTree(ch) end end end local p = pl[i] if p then tween(p.Frame, {BackgroundTransparency = s and 0.14 or 1}, 0.15) tween(p.Stroke, {Transparency = s and 0.25 or 1}, 0.15) tween(p.Label, {TextColor3 = s and Theme.AccentText or Theme.Muted}, 0.15) if p.Icon then tween(p.Icon, {ImageColor3 = s and Theme.Accent or Theme.Muted}, 0.15) end end end end
        for i, e in ipairs(pe) do local b = create("TextButton", {Size = UDim2.fromOffset(0, 32), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Card, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, LayoutOrder = i, Parent = pb}) addCorner(b, UDim.new(0, 9)) local ps = addStroke(b, Color3.new(1, 1, 1), 1) addPadding(b, 12, 12) local pic if e.Icon then pic = create("ImageLabel", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1, ImageColor3 = Theme.Muted, ScaleType = Enum.ScaleType.Fit, Parent = b}) applyIcon(pic, e.Icon) end local lb = createLabel({Position = UDim2.fromOffset(pic and 20 or 0, 0), Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = e.Title, TextSize = 12, FontFace = Fonts.Bold, TextColor3 = Theme.Muted, TextTruncate = Enum.TextTruncate.None, Parent = b}) pl[i] = {Frame = b, Stroke = ps, Label = lb, Icon = pic} bindHover(b, function() if self._homeIndex ~= i then tween(b, {BackgroundTransparency = 0.45}, 0.12) tween(ps, {Transparency = 0.5}, 0.12) end end, function() if self._homeIndex ~= i then tween(b, {BackgroundTransparency = 1}, 0.2) tween(ps, {Transparency = 1}, 0.2) end end) bindClick(b, function() sP(i) end) end
        sP(1)
    end
    ht._order, self.Home = 10, ht return ht
end

local SectionClass = {} SectionClass.__index = SectionClass
function SectionClass:Tab(o, i) o = normalizeOptions(o, {}) o.Section = self return self.Window:Tab(o, i) end
function Window:Section(name)
    if type(name) == "table" then name = name.Name or name.Title end name = tostring(name or "") self.Sections = self.Sections or {}
    local sec = setmetatable({Name = name, Window = self, Order = (rawlen(self.Sections) + 1) * 1000, Count = 0}, SectionClass)
    local h = create("Frame", {Name = "Section", Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, LayoutOrder = sec.Order, Visible = self._introDone == true, Parent = self.TabList})
    addCorner(create("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0, 16), Size = UDim2.fromOffset(8, 1.5), BackgroundColor3 = Theme.Muted, BackgroundTransparency = 0.35, BorderSizePixel = 0, Parent = h}), UDim.new(1, 0))
    local lbl = createLabel({Position = UDim2.fromOffset(26, 8), Size = UDim2.new(0, 0, 0, 16), AutomaticSize = Enum.AutomaticSize.X, Text = string.upper(name), TextSize = 10, FontFace = Fonts.Bold, TextColor3 = Theme.Muted, TextTruncate = Enum.TextTruncate.None, Parent = h})
    local ln = create("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0, 16), Size = UDim2.new(1, -60, 0, 1), BackgroundColor3 = Theme.Stroke, BackgroundTransparency = 0.28, BorderSizePixel = 0, Parent = h})
    local function ul() ln.Size = UDim2.new(1, -(26 + lbl.AbsoluteSize.X / (self._in3D and 1 or math.max(self.Scale.Scale, 0.01)) + 10), 0, 1) end
    lbl:GetPropertyChangedSignal("AbsoluteSize"):Connect(ul) task.defer(ul)
    sec.Header, self._currentSection = h, sec table.insert(self.Sections, sec) return sec
end
Window.TabSection = Window.Section
function Window:_resolveSection(v) if type(v) == "table" and v.Window == self then return v end if type(v) == "string" then for _, s in ipairs(self.Sections or {}) do if s.Name == v then return s end end return self:Section(v) end return self._currentSection end

function Window:Tab(o, ic)
    o = normalizeOptions(o, {Title = "Name", Description = "Desc"}) if ic ~= nil and o.Icon == nil then o.Icon = ic end
    local sec, ord = self:_resolveSection(o.Section), nil if sec then sec.Count += 1 ord = sec.Order + sec.Count else self._rootCount = (self._rootCount or 0) + 1 ord = self._rootCount end
    local tab = setmetatable({Name = o.Name or "Tab", SidebarSection = sec, Window = self, _order = 0}, Tab)
    local b = create("TextButton", {Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = Theme.Card, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, LayoutOrder = ord, Parent = self.TabList})
    addCorner(b, UDim.new(0, 12)) local bs = addStroke(b, Color3.new(1, 1, 1), 1) tab._button = b
    local p = pastelAt(rawlen(self.Tabs) + 1) tab._pastel = p local hi = o.Icon ~= nil
    if hi then
        local ch = create("Frame", {Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(26, 26), BackgroundColor3 = p.Fill, BackgroundTransparency = 0.24, BorderSizePixel = 0, Active = false, Parent = b}) addCorner(ch, UDim.new(0, 8)) tab._chipStroke, tab._chip = addStroke(ch, Color3.new(1, 1, 1), 0.3, 1), ch
        local ti = create("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1, ImageColor3 = p.Ink, ScaleType = Enum.ScaleType.Fit, Parent = ch}) applyIcon(ti, o.Icon)
        if ti.Image == "" then ti:Destroy() tab._chipLabel = createLabel({Size = UDim2.fromScale(1, 1), Text = string.upper(string.sub(tab.Name, 1, 1)), TextSize = 12, FontFace = Fonts.Bold, TextColor3 = p.Ink, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Parent = ch}) else tab._icon = ti end
    end
    tab._label = createLabel({Position = UDim2.fromOffset(hi and 42 or 14, 0), Size = UDim2.new(1, -(hi and 50 or 22), 1, 0), Text = tab.Name, TextSize = 13, TextColor3 = Theme.Muted, Parent = b})
    local pg = create("Frame", {Name = tab.Name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = self.Content}) tab._page = pg
    local rsv = self.CollapseEnabled and 240 or 200 tab._titleLabel = createLabel({Position = UDim2.fromOffset(24, 20), Size = UDim2.new(1, -rsv, 0, 24), Text = tab.Name, TextSize = 21, FontFace = Fonts.Bold, Parent = pg})
    if o.Desc then tab._descLabel = createLabel({Position = UDim2.fromOffset(24, 44), Size = UDim2.new(1, -rsv, 0, 16), Text = o.Desc, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, Parent = pg}) end
    local lt = o.Desc and 70 or 58
    local sc = create("ScrollingFrame", {Position = UDim2.fromOffset(0, lt), Size = UDim2.new(1, 0, 1, -lt), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = Theme.Accent, ScrollBarImageTransparency = 0.45, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = pg})
    addPadding(sc, 24, 24, 2, 24) if isTouch then sc:SetAttribute("NoDrag", true) end create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = sc}) tab.List = sc
    local es, ec = createEmptyState(pg, o.Icon or "layers", o.EmptyText or "Nothing here yet"), 0
    sc.ChildAdded:Connect(function(c) if c:IsA("GuiObject") then ec += 1 es.Visible = false end end)
    sc.ChildRemoved:Connect(function(c) if c:IsA("GuiObject") then ec = math.max(ec - 1, 0) es.Visible = ec <= 0 end end) es.Visible = true
    bindHover(b, function() if self.CurrentTab ~= tab then tween(b, {BackgroundTransparency = 0.54}, 0.12) tween(bs, {Transparency = 0.46}, 0.12) if tab._icon then tween(tab._icon, {ImageColor3 = Theme.Text}, 0.12) end end end, function() if self.CurrentTab ~= tab then tween(b, {BackgroundTransparency = 1}, 0.2) tween(bs, {Transparency = 1}, 0.2) if tab._icon then tween(tab._icon, {ImageColor3 = tab._pastel.Ink}, 0.2) end end end)
    bindClick(b, function() self:SelectTab(tab) end) tab._stroke = bs if not self._introDone then b.Visible = false end
    self:_addTaskbarTab(tab, o.Icon) table.insert(self.Tabs, tab) if self._layoutHeaderButtons then self._layoutHeaderButtons(true) end
    if rawlen(self.Tabs) == 1 then task.defer(function() if not self.CurrentTab then self:SelectTab(tab) end end) end
    return tab
end
Window.CreateTab, Window.CreateSection = Window.Tab, Window.Section

function Window:Dialog(o)
    o = normalizeOptions(o, {Text = "Content", Message = "Content"}) if self._dialog then self._dialog.Close() end
    local pd, hh = 18, o.Icon and 42 or 24
    local bd = create("TextButton", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Text, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 40, Parent = self:_activeFace()})
    local c = create("TextButton", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 10), Size = UDim2.fromOffset(300, 120), BackgroundColor3 = Theme.Card, BackgroundTransparency = 1, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 41, Parent = bd})
    addCorner(c, UDim.new(0, 18)) local cs = addStroke(c, Color3.new(1, 1, 1), 1, 1.4) addFresnelGradient(cs, 45, 0.08, 0.52)
    local csc, ft, is = create("UIScale", {Scale = 0.94, Parent = c}), {}, 0
    if o.Icon then local b = create("Frame", {Position = UDim2.fromOffset(pd, pd), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = Theme.Accent, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 42, Parent = c}) addCorner(b, UDim.new(0, 10)) table.insert(ft, {b, "BackgroundTransparency", 0.88}) local ih, ii = createIcon(b, o.Icon, Theme.Accent, UDim2.new(0.5, -8, 0.5, 0)) ii.ImageTransparency, ih.ZIndex, ii.ZIndex = 1, 43, 43 table.insert(ft, {ii, "ImageTransparency", 0}) is = 44 end
    table.insert(ft, {createLabel({Position = UDim2.fromOffset(pd + is, pd + (o.Icon and 7 or 0)), Size = UDim2.new(1, -(pd * 2 + is), 0, 18), Text = o.Title or "Are you sure?", TextSize = 15, FontFace = Fonts.Bold, TextTransparency = 1, ZIndex = 42, Parent = c}), "TextTransparency", 0})
    local ch = 0
    if o.Content then
        local cl = createLabel({Position = UDim2.fromOffset(pd, pd + hh), Size = UDim2.new(1, -pd * 2, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = o.Content, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, TextWrapped = true, TextTransparency = 1, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 42, Parent = c})
        table.insert(ft, {cl, "TextTransparency", 0}) ch = math.max(cl.TextBounds.Y, 16) + 6
        cl:GetPropertyChangedSignal("TextBounds"):Connect(function() local nh = math.max(cl.TextBounds.Y, 16) + 6 if nh ~= ch then ch = nh c.Size = UDim2.fromOffset(300, pd + hh + ch + 12 + 34 + pd) local r = c:FindFirstChild("ButtonRow") if r then r.Position = UDim2.fromOffset(pd, pd + hh + ch + 12) end end end)
    end
    local br = create("Frame", {Name = "ButtonRow", Position = UDim2.fromOffset(pd, pd + hh + ch + 12), Size = UDim2.new(1, -pd * 2, 0, 34), BackgroundTransparency = 1, ZIndex = 42, Parent = c})
    create("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = br})
    c.Size = UDim2.fromOffset(300, pd + hh + ch + 12 + 34 + pd)
    local dlg, clsd = {}, false
    dlg.Close = function() if clsd then return end clsd = true if self._dialog == dlg then self._dialog = nil end tween(bd, {BackgroundTransparency = 1}, 0.18) tween(c, {BackgroundTransparency = 1, Position = UDim2.new(0.5, 0, 0.5, 8)}, 0.18, Enum.EasingStyle.Exponential) tween(csc, {Scale = 0.96}, 0.18, Enum.EasingStyle.Exponential) tween(cs, {Transparency = 1}, 0.12) for _, t in ipairs(ft) do tween(t[1], {[t[2]] = 1}, 0.12) end task.delay(0.2, function() bd:Destroy() end) end
    for bi, info in ipairs(o.Buttons or {}) do
        local p = info.Variant == "Primary" local b = create("TextButton", {Size = UDim2.fromOffset(0, 34), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = p and Theme.Accent or Theme.Surface, BackgroundTransparency = 1, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ClipsDescendants = true, LayoutOrder = bi, ZIndex = 43, Parent = br})
        addCorner(b, UDim.new(0, 10)) local bs = addStroke(b, p and Theme.Accent or Color3.new(1, 1, 1), 1) addPadding(b, 14, 14)
        local bl = createLabel({Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = info.Title or info.Name or "OK", TextSize = 13, FontFace = Fonts.Bold, TextColor3 = p and Theme.OnAccent or Theme.Text, TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1, ZIndex = 44, Parent = b})
        local rb, rs = p and 0.04 or 0.18, p and 0.45 or 0.3 table.insert(ft, {b, "BackgroundTransparency", rb}) table.insert(ft, {bs, "Transparency", rs}) table.insert(ft, {bl, "TextTransparency", 0})
        bindHover(b, function() if clsd then return end if p then tween(b, {BackgroundTransparency = 0}, 0.12) tween(bs, {Transparency = 0}, 0.12) else tween(bs, {Color = Theme.StrokeHover, Transparency = 0}, 0.12) end end, function() if clsd then return end if p then tween(b, {BackgroundTransparency = rb}, 0.2) tween(bs, {Transparency = rs}, 0.2) else tween(bs, {Color = Color3.new(1, 1, 1), Transparency = rs}, 0.2) end end)
        bindClick(b, function() playSound("Click") dlg.Close() safeCall(info.Callback) end)
    end
    dlg.Cancel, dlg.Dismissable = function() if clsd then return end dlg.Close() safeCall(o.OnCancel) end, o.CloseOnBackdrop ~= false
    if dlg.Dismissable then bindClick(bd, dlg.Cancel) end self._dialog = dlg
    tween(bd, {BackgroundTransparency = 0.52}, 0.24) tween(c, {BackgroundTransparency = self.LiquidGlass and 0.12 or 0, Position = UDim2.fromScale(0.5, 0.5)}, 0.32, Enum.EasingStyle.Exponential) tween(cs, {Transparency = 0.1}, 0.24) tween(csc, {Scale = 1}, 0.36, Enum.EasingStyle.Exponential)
    for _, t in ipairs(ft) do tween(t[1], {[t[2]] = t[3]}, 0.24) end return dlg
end
function Window:Confirm(o) o = normalizeOptions(o, {Text = "Content", Message = "Content"}) return self:Dialog({Title = o.Title or "Are you sure?", Content = o.Content, Icon = o.Icon, OnCancel = o.OnCancel, Buttons = {{Title = o.CancelText or "Cancel", Callback = o.OnCancel}, {Title = o.ConfirmText or "Confirm", Variant = "Primary", Callback = o.Callback}}}) end

function Window:_listen(ev, cb, owner) local ls = self._inputListeners[ev] table.insert(ls, cb) local function dc() for i, l in ipairs(ls) do if l == cb then table.remove(ls, i) break end end end if owner then owner._listeners = owner._listeners or {} table.insert(owner._listeners, dc) end return dc end
function Window:_indicatorY(t) local l, s = self.TabList, self._in3D and 1 or math.max(self.Scale.Scale, 0.01) return (t._button.AbsolutePosition.Y - l.AbsolutePosition.Y + t._button.AbsoluteSize.Y / 2) / s + l.Position.Y.Offset end
function Window:_placeIndicator(t) local ind, iy = self.Indicator, self:_indicatorY(t) if not ind.Visible then ind.Visible, ind.Position, ind.Size = true, UDim2.fromOffset(14, iy), UDim2.fromOffset(150, 0) tween(ind, {Position = UDim2.fromOffset(14, iy), Size = UDim2.fromOffset(150, 38)}, 0.4, Enum.EasingStyle.Exponential) return end burstSparks(ind, Color3.new(1, 1, 1)) tween(ind, {Position = UDim2.fromOffset(14, iy)}, 0.38, Enum.EasingStyle.Exponential) tween(ind, {Size = UDim2.fromOffset(156, 44)}, 0.1, Enum.EasingStyle.Quad) task.delay(0.1, function() tween(ind, {Size = UDim2.fromOffset(150, 38)}, 0.32, Enum.EasingStyle.Exponential) end) end
local function setTabChipState(t, a) if t._chip then tween(t._chip, {BackgroundColor3 = a and Color3.new(1, 1, 1) or t._pastel.Fill, BackgroundTransparency = a and 0.8 or 0.24}, 0.26) end if t._chipStroke then tween(t._chipStroke, {Transparency = a and 0.55 or 0.3}, 0.26) end local ink = a and Theme.OnAccent or t._pastel.Ink if t._icon then tween(t._icon, {ImageColor3 = ink}, 0.26) end if t._chipLabel then tween(t._chipLabel, {TextColor3 = ink}, 0.26) end end
function Window:SelectTab(tg)
    if type(tg) == "string" then for _, t in ipairs(self.Tabs) do if t.Name == tg then tg = t break end end end if type(tg) ~= "table" or self.CurrentTab == tg then return end
    local pv = self.CurrentTab self.CurrentTab = tg playSound("Tab") self:_settleTransition() self._transitionGeneration = (self._transitionGeneration or 0) + 1 local g = self._transitionGeneration
    if pv then tween(pv._button, {BackgroundTransparency = 1}, 0.2) tween(pv._stroke, {Transparency = 1}, 0.2) tween(pv._label, {TextColor3 = Theme.Muted}, 0.2) setTabChipState(pv, false) if pv._setTaskbarActive then pv._setTaskbarActive(false) end pv._page.Parent, self._outPage = self._outLayer, pv._page self._outLayer.GroupTransparency, self._outLayer.Position, self._outLayer.Visible = 0, UDim2.fromOffset(0, 0), true tween(self._outLayer, {GroupTransparency = 1, Position = UDim2.fromOffset(0, -10)}, 0.18) task.delay(0.18, function() if self._transitionGeneration == g then self:_settleOut() end end) end
    tween(tg._button, {BackgroundTransparency = 1}, 0.2) tween(tg._stroke, {Transparency = 1}, 0.2) tween(tg._label, {TextColor3 = Theme.OnAccent}, 0.26) setTabChipState(tg, true) if tg._setTaskbarActive then tg._setTaskbarActive(true) end self:_placeIndicator(tg)
    tg._page.Position, tg._page.Visible, tg._page.Parent, self._inPage = UDim2.fromOffset(0, 0), true, self._inLayer, tg._page slideIn(self._inLayer) self:_revealCards(tg, 0.04) task.delay(0.34, function() if self._transitionGeneration == g then self:_settleIn() end end)
end
function Window:_settleOut() if self._outPage then self._outPage.Parent, self._outPage.Visible, self._outPage = self.Content, false, nil end self._outLayer.Visible = false end
function Window:_settleIn() if self._inPage then self._inPage.Parent, self._inPage.Position, self._inPage = self.Content, UDim2.fromOffset(0, 0), nil end self._inLayer.Visible = false end
function Window:_settleTransition() self:_settleOut() self:_settleIn() end
function Window:SetKeepOnScreen(e) self.KeepOnScreen = e ~= false if self.KeepOnScreen then self:_clampToScreen() end end
function Window:SetKeybind(k) k = parseKeyCode(k) if not k then return end self.Keybind, self._keyChipLabel.Text = k, getKeyName(k) end
function Window:SetTitle(t) self._titleLabel.Text, self._taskbarTitle.Text = tostring(t), tostring(t) end
function Window:SetSubtitle(t) self._subtitleLabel.Text = tostring(t) end
function Window:SetIcon(i) applyIcon(self._logo, i) applyIcon(self._taskbarLogo, i) if self._reopenLogo then applyIcon(self._reopenLogo, i) end end

function Window:Notify(o)
    o = normalizeOptions(o, {Text = "Content", Message = "Content", Image = "Icon"})
    local dur, tc = o.Duration or 4, NOTIFICATION_COLORS[o.Type]
    local ac, tcol, bt = tc or Theme.Accent, (tc and o.Type ~= "Info") and tc or Theme.Text, o.Title or "Notification"
    local gk = tostring(o.Type) .. "|" .. bt .. "|" .. tostring(o.Content) self:_onNotify(o.Type)
    local ex = self._toastGroups[gk] if ex and not ex.Dismissed then ex.Count += 1 ex.TitleLabel.Text = bt .. "  x" .. ex.Count ex.Restart() return ex.Handle end
    self._notifyOrder += 1
    local slot = create("Frame", {Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, LayoutOrder = self._notifyOrder, Parent = self.NotifyHolder})
    local sl = create("Frame", {Position = UDim2.fromOffset(320, 0), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = slot})
    local card = create("CanvasGroup", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.Card, BackgroundTransparency = self.LiquidGlass and 0.18 or 0, BorderSizePixel = 0, GroupTransparency = 1, Parent = sl})
    addCorner(card, UDim.new(0, 14)) local cs = addStroke(card, Color3.new(1, 1, 1), 0.16, 1.3) addFresnelGradient(cs, 45, 0.08, 0.52) createGlassSheenBand(card, 0) createGlassGrain(card, 0.94, 0) createGlassTopEdge(card, 3, 0.14)
    local sh = create("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(-0.2, 0, 0.5, 0), Size = UDim2.new(0, 70, 2, 0), Rotation = 18, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 8, Parent = card})
    create("UIGradient", {Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.72), NumberSequenceKeypoint.new(1, 1)}), Parent = sh})
    task.delay(0.28, function() if sh.Parent then tween(sh, {Position = UDim2.new(1.2, 0, 0.5, 0)}, 0.85, Enum.EasingStyle.Exponential) end end) task.delay(1.25, function() sh:Destroy() end)
    local cf = create("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = card}) addPadding(cf, 18, 16, 14, 24)
    addCorner(create("Frame", {Position = UDim2.fromOffset(0, 14), Size = UDim2.new(0, 3, 1, -28), BackgroundColor3 = ac, BorderSizePixel = 0, Parent = card}), UDim.new(1, 0))
    local b = create("Frame", {Size = UDim2.fromOffset(30, 30), BackgroundColor3 = ac, BackgroundTransparency = 0.88, BorderSizePixel = 0, Parent = cf}) addCorner(b, UDim.new(0, 9))
    createIcon(b, o.Icon or NOTIFICATION_ICONS[o.Type] or "bell", ac, UDim2.new(0.5, -8, 0.5, 0)) if o.Type == "Success" then task.delay(0.32, function() if b.Parent then burstSparks(b, ac) end end) end
    local tl = createLabel({Position = UDim2.fromOffset(40, 0), Size = UDim2.new(1, -68, 0, 16), Text = bt, TextSize = 14, FontFace = Fonts.Bold, TextColor3 = tcol, Parent = cf})
    local cb = create("TextButton", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 6, 0, -5), Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1, Text = "×", TextColor3 = Theme.Muted, TextSize = 22, FontFace = Fonts.Bold, AutoButtonColor = false, Parent = cf})
    cb.MouseEnter:Connect(function() tween(cb, {TextColor3 = Theme.Text}, 0.14) end) cb.MouseLeave:Connect(function() tween(cb, {TextColor3 = Theme.Muted}, 0.2) end)
    if o.Content then createLabel({Position = UDim2.fromOffset(40, 21), Size = UDim2.new(1, -40, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = o.Content, TextSize = 13, FontFace = Fonts.Regular, TextColor3 = Theme.Muted, TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top, Parent = cf}) end
    local pt = create("Frame", {AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 18, 1, -8), Size = UDim2.new(1, -34, 0, 3), BackgroundColor3 = Theme.Track, BackgroundTransparency = 0.25, BorderSizePixel = 0, Parent = card}) addCorner(pt, UDim.new(1, 0))
    local pf = create("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = ac, BorderSizePixel = 0, Parent = pt}) addCorner(pf, UDim.new(1, 0))
    task.defer(function() if slot.Parent then tween(slot, {Size = UDim2.new(1, 0, 0, card.AbsoluteSize.Y)}, 0.3, Enum.EasingStyle.Exponential) end end)
    tween(sl, {Position = UDim2.fromOffset(0, 0)}, 0.45, Enum.EasingStyle.Exponential) tween(card, {GroupTransparency = 0}, 0.3)
    local dm, sd, hv, rem, ptw, grp = false, false, false, dur, nil, {Count = 1, TitleLabel = tl, Dismissed = false}
    task.delay(0.4, function() sd = true end)
    card:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if sd and not dm and slot.Parent then slot.Size = UDim2.new(1, 0, 0, card.AbsoluteSize.Y) end end)
    local function rs() rem, pf.Size = dur, UDim2.fromScale(1, 1) ptw = tween(pf, {Size = UDim2.fromScale(0, 1)}, dur, Enum.EasingStyle.Linear) if hv and ptw then ptw:Pause() end end
    local function dis() if dm then return end dm, grp.Dismissed = true, true if self._toastGroups[gk] == grp then self._toastGroups[gk] = nil end for i, t in ipairs(self._toasts) do if t == dis then table.remove(self._toasts, i) break end end tween(sl, {Position = UDim2.fromOffset(320, 0)}, 0.3, Enum.EasingStyle.Exponential) tween(card, {GroupTransparency = 1}, 0.2) tween(cs, {Transparency = 1}, 0.15) task.delay(0.22, function() slot.ClipsDescendants = true tween(slot, {Size = UDim2.new(1, 0, 0, -4)}, 0.22, Enum.EasingStyle.Exponential) task.delay(0.24, function() slot:Destroy() end) end) end
    grp.Restart, grp.Handle, self._toastGroups[gk] = rs, {Dismiss = dis}, grp rs()
    card.MouseEnter:Connect(function() hv = true if ptw then ptw:Pause() end end) card.MouseLeave:Connect(function() hv = false if ptw then ptw:Play() end end)
    task.spawn(function() while not dm do local e = task.wait(0.1) if not hv then rem -= type(e) == "number" and e or 0.1 end if rem <= 0 then dis() end end end)
    cb.MouseButton1Click:Connect(dis) table.insert(self._toasts, dis) while rawlen(self._toasts) > self.MaxNotifications do table.remove(self._toasts, 1)() end
    return grp.Handle
end

function Window:Destroy()
    if self._destroyed then return end self._destroyed = true self._bgToken += 1 self:_clearCollapseFX()
    if self._registry and self._registry[self._instanceKey] == self then self._registry[self._instanceKey] = nil end
    self:_pruneLoops() self:SetCloudCursor(false) if self._in3D then self:_exitLive3D() end
    if self._rig3D then pcall(function() self._rig3D.Part:Destroy() self._rig3D.Folder:Destroy() end) self._rig3D = nil end
    if self._blur then local b = self._blur tween(b, {Size = 0}, 0.22) task.delay(0.26, function() b:Destroy() end) end
    if self._backdrop then tween(self._backdrop, {BackgroundTransparency = 1}, 0.2) end
    for i, w in ipairs(Library.Windows) do if w == self then table.remove(Library.Windows, i) break end end
    for _, c in ipairs(self._connections) do c:Disconnect() end self._connections = {}
    for fn, fl in pairs(self.Flags) do if Library.Flags[fn] == fl then Library.Flags[fn] = nil end end self.Flags = {}
    local af, as = self:_activeFace(), self._showingSettings and self.SettingsStroke or self.BodyStroke
    if self.Shadow then self.Shadow.Visible = false end
    tween(self.Scale, {Scale = 0.9}, 0.2, Enum.EasingStyle.Exponential)
    if af then tween(af, {GroupTransparency = 1}, 0.2) end if as then tween(as, {Transparency = 1}, 0.12) end
    tween(self._taskbarBar, {GroupTransparency = 1}, 0.2)
    if self._hud then tween(self._hud, {GroupTransparency = 1}, 0.2) end
    task.delay(0.22, function() self.Gui:Destroy() end)
end

return Library
