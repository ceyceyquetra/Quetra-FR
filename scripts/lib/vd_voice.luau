-- Quetra FR: konusma sirasi
--
-- Butun sozler buradan gecer: sirayla yazilir ve ses dosyasi varsa seslendirilir. Dosyalar
-- quetra_fr_ses klasorundedir: <ses>_<metnin numarasi>.wav; Ingilizceleri en klasorunde ayni adla
-- (numara hep Turkce metnindir). Dosya yoksa yalnizca yazi gorunur.
--   m / n  sen (erkek / kadin)    e / d / f  erkekler    k / l / p  kadinlar    t  telsiz
--   h / j  megafon (erkek / kadin memur)

return function(K: any): any
    local nat, P = K.nat, K.P
    local M: { [string]: any } = { queue = {}, cur = nil, hold = false, on = true }

    local DIR = "quetra_fr_ses/"
    local MOST, OLD = 6, 16 -- siradaki soz sayisi; bu kadar saniye bekleyen soz atlanir

    M.who, M.show = K.voice_of, K.show

    local told: { [string]: boolean } = {}
    local function tell(text: string)
        if not told[text] then
            told[text] = true
            vise.log("quetra_fr: ses " .. text)
        end
    end

    -- Metnin numarasi; ses dosyalarini ureten program ayni hesabi yapar.
    function M.id(text: string): string
        local h = 7
        for i = 1, #text do
            h = (h * 257 + string.byte(text, i)) % 4294967291
        end
        return string.format("%08x", h)
    end

    local function audio(): any
        local a = (vise :: any).audio
        return if type(a) == "table" and type(a.play_at) == "function" and type(a.playing) == "function" then a else nil
    end
    local function place(c: any): (number, number, number)
        if c.ped ~= nil then
            local x, y, z = K.pos(c.ped)
            if x ~= nil then
                return x, y, z + 0.6
            end
        end
        return P.x, P.y, P.z + 0.6
    end

    -- Sozun siradaki parcasini calar. Parcalar: isim, plaka harfi gibi degisen kisimlar.
    local function start_piece(c: any): boolean
        local a = audio()
        if a == nil or not M.on then
            return false
        end
        while c.n < #c.voice do
            c.n += 1
            local x, y, z = place(c)
            -- dosyalarin tepesi 0.66: 1.5'in ustu sesi bozar
            local volume = 1.5
            if c.ped ~= nil then -- uzaktaki daha kisik
                local d = math.sqrt((x - P.x) ^ 2 + (y - P.y) ^ 2)
                volume *= math.clamp(1.1 - d / 60, 0.3, 1)
            end
            local piece = c.voice[c.n]
            local own = string.sub(piece, 1, 1) == "#" -- telsiz tiki: iki dilde ayni
            local file = DIR .. (if M.lang == "en" and not own then "en/" else "") .. c.kind .. "_" .. (if string.sub(piece, 1, 1) == "#" then string.sub(piece, 2) else M.id(piece)) .. ".wav"
            if string.sub(piece, 1, 1) == "@" then -- sohbet: o an uretilen ses
                file = DIR .. "canli/" .. string.sub(piece, 2) .. ".wav"
            end
            local ok, id = pcall(a.play_at, file, x, y, z, { volume = volume, near = 12, far = 80 })
            if ok and type(id) == "number" then
                c.id, c.spoke = id, true
                tell("caliyor")
                return true
            end
            if string.sub(piece, 1, 1) == "@" and c.n > 1 then -- ikinci parca hala uretiliyor olabilir
                c.late = c.late or c.age
                if c.age - c.late < 5 then
                    c.n -= 1
                    c.again = c.age + 0.2
                    return true
                end
            end
            tell("dosyasi calinamadi: " .. file .. " (" .. piece .. ")")
        end
        return false
    end

    -- Sozlerden bagimsiz kisa sesler: telsiz tusu, vucut kamerasi (t_<ad>.wav)
    function M.click(name: string)
        local a = audio()
        if a ~= nil and M.on and P.x ~= nil then
            local ok, id = pcall(a.play_at, DIR .. "t_" .. name .. ".wav", P.x, P.y, P.z + 0.6, { volume = 1.3, near = 12, far = 60 })
            if not ok or type(id) ~= "number" then
                tell("tiki calinamadi: " .. name)
            end
        end
    end

    local function silence(c: any)
        local a = audio()
        if c ~= nil and c.id ~= nil and a ~= nil then
            pcall(a.stop, c.id)
        end
        if c ~= nil then
            c.id = nil
        end
    end

    local function finish(c: any, now_gone: boolean?)
        if c.card ~= nil then -- yazi: sesten sonra biraz daha; sonuc yazilari istenen sure kadar
            local least = if now_gone or #M.queue > 0 then 0 else math.max(c.card.age + 0.6, c.secs or 0)
            c.card.secs = math.max(c.card.age, least)
        end
        if M.cur == c then
            M.cur = nil
        end
    end

    -- Suren konusmayi keser. all: sirada bekleyenleri de.
    function M.cut(all: boolean?)
        if all then
            table.clear(M.queue)
        end
        local c = M.cur
        if c ~= nil then
            silence(c)
            finish(c, true)
        end
    end

    -- opt.v: seslendirilecek metin ya da parcalari (yoksa text'in kendisi; false: sessiz)
    -- opt.ped: konusan kisi   opt.now: siradakileri keser
    -- opt.low: baska biri konusunca yarida kalabilir (cagri anonsu)   opt.quiet: yazi gostermez
    function M.say(who: string?, text: string, secs: number?, opt: any)
        if M.hush and who == "Sen" then
            return -- oyuncu bunu kendi sesiyle soyledi
        end
        local o = opt or {}
        local v = o.v
        if v == nil then
            v = text
        end
        local c: { [string]: any } = {
            who = who, text = text, secs = secs, at = K.now(), age = 0, n = 0,
            voice = if v == false then {} elseif type(v) == "table" then v else { v },
            low = o.low, quiet = o.quiet,
        }
        c.kind, c.ped = K.voice_of(who, o.ped)
        if c.kind == "t" and #c.voice > 0 then -- telsizin acilip kapanma sesi
            c.voice = table.clone(c.voice)
            table.insert(c.voice, 1, "#ac")
            table.insert(c.voice, "#kapa")
        end
        if o.now then
            M.cut(true)
        elseif M.cur ~= nil and M.cur.low and not o.low then
            M.cut()
        end
        if #M.queue >= MOST then
            table.remove(M.queue, 1)
        end
        table.insert(M.queue, c)
    end

    -- Her karede.
    function M.tick(dt: number)
        local c, now = M.cur, K.now()
        if c ~= nil then
            c.age += dt
            if c.id ~= nil and (c.again == nil or c.age >= c.again) then
                c.again = nil
                local a = audio()
                local ok, on = pcall(function() return a.playing(c.id) end)
                if ok and on == true and c.age < 25 then
                    local x, y, z = place(c)
                    pcall(a.move, c.id, x, y, z)
                elseif not start_piece(c) then
                    c.id, c.over = nil, c.age
                end
            end
            if c.id == nil and c.age >= (if c.spoke then (c.over or 0) + 0.18 else c.wait) then
                finish(c)
            end
        end
        if M.cur == nil and not M.hold and #M.queue > 0 then
            c = table.remove(M.queue, 1)
            if now - c.at > OLD then
                return
            end
            M.cur = c
            start_piece(c)
            c.wait = c.secs or math.clamp(1.8 + #c.text * 0.05, 2.5, 7)
            if not c.quiet then
                c.card = K.show(c, if c.spoke then 60 else c.wait)
            elseif not c.spoke then
                c.wait = 0
            end
        end
    end
    return M
end
