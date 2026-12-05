-- A small JSON reader for the sim's Export > JSON and the WowSims exporter's text.
-- null becomes nil; arrays keep their positions (a null leaves a gap).

local _, ns = ...
local L = ns.L

local Json = {}
ns.Json = Json

local escapes = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

---Encode a code point as UTF-8.
local function Utf8(codePoint)
    if codePoint < 0x80 then
        return string.char(codePoint)
    elseif codePoint < 0x800 then
        return string.char(0xC0 + math.floor(codePoint / 0x40), 0x80 + codePoint % 0x40)
    elseif codePoint < 0x10000 then
        return string.char(0xE0 + math.floor(codePoint / 0x1000), 0x80 + math.floor(codePoint / 0x40) % 0x40,
            0x80 + codePoint % 0x40)
    end
    return string.char(0xF0 + math.floor(codePoint / 0x40000), 0x80 + math.floor(codePoint / 0x1000) % 0x40,
        0x80 + math.floor(codePoint / 0x40) % 0x40, 0x80 + codePoint % 0x40)
end

---Decode JSON text. null becomes nil; arrays keep their positions (a null leaves a gap).
---@param text string
---@return any value
---@return string|nil error
function Json.Decode(text)
    local pos = 1
    local ParseValue

    local function Fail(message)
        error({ jsonError = L["%s at character %d"]:format(message, pos) })
    end

    local function SkipSpace()
        pos = text:find("[^ \t\r\n]", pos) or (#text + 1)
    end

    local function ParseString()
        pos = pos + 1 -- opening quote
        local parts = {}
        while true do
            local stop = text:find('["\\]', pos)
            if not stop then Fail(L["unterminated string"]) end
            table.insert(parts, text:sub(pos, stop - 1))
            if text:sub(stop, stop) == '"' then
                pos = stop + 1
                return table.concat(parts)
            end
            local escape = text:sub(stop + 1, stop + 1)
            if escape == "u" then
                local hex = text:sub(stop + 2, stop + 5)
                local codePoint = tonumber(hex, 16)
                if not codePoint then Fail(L["bad unicode escape"]) end
                table.insert(parts, Utf8(codePoint))
                pos = stop + 6
            elseif escapes[escape] then
                table.insert(parts, escapes[escape])
                pos = stop + 2
            else
                Fail(L["bad escape"])
            end
        end
    end

    local function ParseNumber()
        local number = text:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
        if not number or number == "" then Fail(L["bad number"]) end
        pos = pos + #number
        return tonumber(number)
    end

    local function ParseArray()
        pos = pos + 1
        local array, index = {}, 0
        SkipSpace()
        if text:sub(pos, pos) == "]" then
            pos = pos + 1
            return array
        end
        while true do
            index = index + 1
            array[index] = ParseValue()
            SkipSpace()
            local char = text:sub(pos, pos)
            pos = pos + 1
            if char == "]" then return array end
            if char ~= "," then Fail(L["expected , or ]"]) end
        end
    end

    local function ParseObject()
        pos = pos + 1
        local object = {}
        SkipSpace()
        if text:sub(pos, pos) == "}" then
            pos = pos + 1
            return object
        end
        while true do
            SkipSpace()
            if text:sub(pos, pos) ~= '"' then Fail(L["expected a key"]) end
            local key = ParseString()
            SkipSpace()
            if text:sub(pos, pos) ~= ":" then Fail(L["expected :"]) end
            pos = pos + 1
            object[key] = ParseValue()
            SkipSpace()
            local char = text:sub(pos, pos)
            pos = pos + 1
            if char == "}" then return object end
            if char ~= "," then Fail(L["expected , or }"]) end
        end
    end

    function ParseValue()
        SkipSpace()
        local char = text:sub(pos, pos)
        if char == "{" then return ParseObject() end
        if char == "[" then return ParseArray() end
        if char == '"' then return ParseString() end
        if char == "-" or char:match("%d") then return ParseNumber() end
        if text:sub(pos, pos + 3) == "true" then pos = pos + 4 return true end
        if text:sub(pos, pos + 4) == "false" then pos = pos + 5 return false end
        if text:sub(pos, pos + 3) == "null" then pos = pos + 4 return nil end
        Fail(L["unexpected character"])
    end

    local ok, result = pcall(function()
        local value = ParseValue()
        SkipSpace()
        if pos <= #text then Fail(L["extra text after the value"]) end
        return value
    end)
    if ok then return result, nil end
    if type(result) == "table" and result.jsonError then return nil, result.jsonError end
    return nil, tostring(result)
end
