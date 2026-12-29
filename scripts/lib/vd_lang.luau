-- Quetra FR: dil
--
-- Mod Turkce yazar; Ingilizce seciliyse her yazi ekrana cikarken burada cevrilir. Once birebir
-- karsilik, sonra kaliplar ("{} kacti"), en son parcalar ("a, b") denenir.

local M: { [string]: any } = { on = false, missing = {} }

local WORDS = require("vd_english")
local EXACT: { [string]: string } = {}
local SHAPES: { any } = {} -- { kalip, Ingilizcesi, sabit kisim }
local CACHE: { [string]: string } = {}
local cached = 0
local PARTS = { "  ", " · ", " / ", ": ", ", ", " ve " }
local HEADS = { "^(%[[ x]+%] )(.+)$", "^(%d+%. )(.+)$", "^(%d+:%d+  )(.+)$" } -- kutucuk, sira numarasi, saat
local JOIN = { [" ve "] = " and " }

local function build()
    M.built = true
    for line in string.gmatch(WORDS, "[^\r\n]+") do
        local at, to = string.find(line, " => ", 1, true)
        if at ~= nil then
            local tr, en = string.sub(line, 1, at - 1), string.sub(line, to + 1)
            if string.find(tr, "{}", 1, true) == nil then
                EXACT[tr] = en
            else
                local shape = string.gsub(tr, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
                shape = "^" .. string.gsub(shape, "{}", "(.-)") .. "$"
                local plain = string.gsub(tr, "{}", "\0")
                local longest = ""
                for piece in string.gmatch(plain, "[^%z]+") do
                    if #piece > #longest then
                        longest = piece
                    end
                end
                table.insert(SHAPES, { shape = shape, en = en, need = longest, size = #plain })
            end
        end
    end
    table.sort(SHAPES, function(a, b) -- en belirgin kalip once
        return a.size > b.size
    end)
end

local convert: (string, number) -> string?

local function each(text: string, depth: number): string
    local got = convert(text, depth)
    if got == nil and M.watch then -- deneme icin: karsiligi olmayanlar
        M.missing[text] = true
    end
    return got or text
end

convert = function(text: string, depth: number): string?
    local hit = EXACT[text]
    if hit ~= nil then
        return hit
    elseif depth > 5 or string.find(text, "%a") == nil then
        return nil
    end
    for _, p in ipairs(HEADS) do
        local head, rest = string.match(text, p)
        if head ~= nil then
            return head .. each(rest :: string, depth + 1)
        end
    end
    for _, s in ipairs(SHAPES) do
        if string.find(text, s.need, 1, true) ~= nil then
            local got = table.pack(string.match(text, s.shape))
            if got[1] ~= nil then
                return (string.gsub(s.en, "{(%d)}", function(n)
                    return each(got[tonumber(n) :: number] or "", depth + 1)
                end))
            end
        end
    end
    for _, sep in ipairs(PARTS) do
        local at, to = string.find(text, sep, 1, true)
        if at ~= nil and at > 1 and to < #text then
            local a, b = string.sub(text, 1, at - 1), string.sub(text, to + 1)
            local ta, tb = convert(a, depth + 1), convert(b, depth + 1)
            if ta ~= nil or tb ~= nil then
                return (ta or each(a, 9)) .. (JOIN[sep] or sep) .. (tb or each(b, 9))
            end
        end
    end
    return nil
end

function M.set(on: boolean)
    M.on = on
end

function M.tr(text: string): string
    if not M.on then
        return text
    end
    local c = CACHE[text]
    if c ~= nil then
        return c
    end
    if not M.built then
        build()
    end
    local out = convert(text, 0)
    if out == nil then
        out = text
        if M.watch then
            M.missing[text] = true
        end
    end
    if cached >= 1500 then -- sureler ve mesafeler surekli yeni metin uretir
        table.clear(CACHE)
        cached = 0
    end
    CACHE[text] = out :: string
    cached += 1
    return out :: string
end

return M
