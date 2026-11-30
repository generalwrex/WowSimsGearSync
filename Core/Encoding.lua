-- Reading the sim's saved-data text ("wowsims-saved:v1:" + base64 of zlib-compressed JSON) through the
-- client's C_EncodingUtil. Clients without compression can't read it; everything else works. (Gear
-- Sync only reads it: exporting to the sim is the WowSims exporter's job.)

local _, ns = ...
local L = ns.L

local Encoding = {}
ns.Encoding = Encoding

local PREFIX = "wowsims-saved:v1:"

-- How the client's compression maps to zlib, worked out once: "zlib", "zlib-deflate" (its Deflate
-- already writes a zlib header), "raw" (raw deflate, wrapped by hand) or false (none).
local mode

local function Mode()
    if mode ~= nil then return mode end
    mode = false
    local util = C_EncodingUtil
    local methods = Enum and Enum.CompressionMethod
    if not (util and util.CompressString and util.EncodeBase64 and methods) then return mode end
    if methods.Zlib then
        mode = "zlib"
    elseif methods.Deflate then
        local ok, sample = pcall(util.CompressString, "wowsims", methods.Deflate)
        if ok and sample then mode = (sample:byte(1) == 0x78) and "zlib-deflate" or "raw" end
    end
    return mode
end

---Whether this client can read saved-data text.
function Encoding.Available()
    return Mode() ~= false
end

local function Decompress(data)
    local methods = Enum.CompressionMethod
    if Mode() == "zlib" then return C_EncodingUtil.DecompressString(data, methods.Zlib) end
    if Mode() == "zlib-deflate" then return C_EncodingUtil.DecompressString(data, methods.Deflate) end
    if Mode() == "raw" then return C_EncodingUtil.DecompressString(data:sub(3, -5), methods.Deflate) end
end

---Whether text is saved-data text.
function Encoding.IsSavedData(text)
    return type(text) == "string" and text:match("^%s*wowsims%-saved:v%d+:") ~= nil
end

---Saved-data text back into JSON.
---@return string|nil json
---@return string|nil error
function Encoding.Decode(text)
    local version, body = strtrim(text):match("^wowsims%-saved:v(%d+):(.+)$")
    if not version then return nil, L["That isn't the sim's saved-data text."] end
    if version ~= "1" then return nil, L["That saved data is a newer version than this addon knows."] end
    if not Encoding.Available() then return nil, L["This game client can't decompress data, which the sim's saved-data text needs."] end
    local ok, json = pcall(function() return Decompress(C_EncodingUtil.DecodeBase64(strtrim(body))) end)
    if not ok or not json then return nil, L["The text is damaged or incomplete. Copy all of it again."] end
    return json
end
