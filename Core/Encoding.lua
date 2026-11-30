-- The sim's saved-data text ("wowsims-saved:v1:" + base64 of zlib-compressed JSON), read and written
-- through the client's C_EncodingUtil. Clients without compression can't use it; everything else works.

local _, ns = ...
local L = ns.L

local Encoding = {}
ns.Encoding = Encoding

local PREFIX = "wowsims-saved:v1:"

---Quote a string for JSON.
function Encoding.Quote(value)
    return '"' .. tostring(value):gsub('[%c"\\]', function(char)
        if char == '"' then return '\\"' end
        if char == "\\" then return "\\\\" end
        if char == "\n" then return "\\n" end
        return ("\\u%04x"):format(char:byte())
    end) .. '"'
end

---Adler-32 checksum, the zlib trailer.
local function Adler32(data)
    local a, b = 1, 0
    for i = 1, #data do
        a = (a + data:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return b * 65536.0 + a
end

local function Uint32BigEndian(value)
    return string.char(math.floor(value / 0x1000000) % 0x100, math.floor(value / 0x10000) % 0x100,
        math.floor(value / 0x100) % 0x100, value % 0x100)
end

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

---Whether this client can read and write saved-data text.
function Encoding.Available()
    return Mode() ~= false
end

local function Compress(data)
    local methods = Enum.CompressionMethod
    if Mode() == "zlib" then return C_EncodingUtil.CompressString(data, methods.Zlib) end
    if Mode() == "zlib-deflate" then return C_EncodingUtil.CompressString(data, methods.Deflate) end
    if Mode() == "raw" then
        return "\120\156" .. C_EncodingUtil.CompressString(data, methods.Deflate) .. Uint32BigEndian(Adler32(data))
    end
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

---JSON into saved-data text.
---@return string|nil text
---@return string|nil error
function Encoding.Encode(json)
    if not Encoding.Available() then return nil, L["This game client can't compress data, which the sim's saved-data text needs."] end
    local ok, compressed = pcall(Compress, json)
    if not ok or not compressed then return nil, L["Compressing failed."] end
    return PREFIX .. C_EncodingUtil.EncodeBase64(compressed)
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
