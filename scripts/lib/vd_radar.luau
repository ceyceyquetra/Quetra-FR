-- Quetra FR: arac radari ve plaka okuyucu (sag altta ayri cihaz)
--
-- Uc gorunum, bugun kullanilan cihazlarin duzeninden esinlenir. Govde, pencere ve etiketler hazir
-- resimdir (radar_*.png, tek parca cizilir); rakamlar ustune yazilir. Resim yoksa sade govde kalir.
--   DSR 2X    bes pencere: iki antenin hedef ve kilit hizi, ortada devriye hizi
--   Dual SL   ince uzun uc pencere: hedef, kilit, devriye
--   Dokunmatik ekran   ayni uc deger, araca monte tablet gorunumunde
-- Limitin ustundeki en yuksek hiz KILIT penceresinde 20 saniye kalir.

return function(UI: any, Hud: any, limit: number): any
    local Draw = UI.draw
    local R: { [string]: any } = { on = false, model = 1, patrol = 0, plate = nil, hot = false }
    R.MODELS = { "Stalker DSR 2X tarzı", "Stalker Dual SL tarzı", "Dokunmatik ekran", "Kapalı" }
    local HOLD = 20

    local BODY, EDGE, GLASS = { 24, 26, 31, 0.97 }, { 58, 62, 72, 1 }, { 6, 7, 9, 1 }
    local LABEL, SOFT = { 196, 201, 214 }, { 126, 132, 148 }
    local AMBER, RED, GREEN = { 255, 172, 40 }, { 255, 58, 48 }, { 74, 232, 108 }
    local CYAN, WHITE = { 120, 224, 255 }, { 236, 242, 248 }

    --  a
    -- f b    her rakamin yanan parcalari
    --  g
    -- e c
    --  d
    local SEGS = { [0] = "abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg" }

    local function digits(v: number?): string
        return if v == nil then "" else tostring(math.clamp(math.floor(v + 0.5), 0, 999))
    end
    local function cost_of(v: number?): number
        local n = 0
        for d in string.gmatch(digits(v), "%d") do
            n += #SEGS[tonumber(d) :: number]
        end
        return n
    end

    local function digit(d: number, x: number, y: number, w: number, h: number, c: { number })
        local t = math.max(3, math.floor(h * 0.13))
        local half = math.floor((h - t) / 2)
        for s in string.gmatch(SEGS[d], "%a") do
            if s == "a" then
                Draw.rect(x + t, y, w - t * 2, t, c)
            elseif s == "g" then
                Draw.rect(x + t, y + half, w - t * 2, t, c)
            elseif s == "d" then
                Draw.rect(x + t, y + h - t, w - t * 2, t, c)
            else
                local right, low = s == "b" or s == "c", s == "c" or s == "e"
                Draw.rect(if right then x + w - t else x, y + (if low then half + t + 1 else t - 1), t, half - t + 1, c)
            end
        end
    end

    local function text(s: string, x: number, y: number, cap: number, c: { number }, align: string?, face: string?)
        UI.text(s, x, y, { size = Draw.cap_size(cap, face or "bold"), capline = true, face = face or "bold", color = c, align = align })
    end

    -- Bir pencere: ustunde adi, icinde saga dayali uc hane.
    local painted = false -- govde resmi cizildi: pencere ve etiket onun ustunde
    local function window(name: string, v: number?, x: number, y: number, h: number, c: { number })
        local dw = math.floor(h * 0.52)
        local gap = math.floor(dw * 0.3)
        local w = dw * 3 + gap * 2 + 20
        if not painted then
            Draw.rect(x, y, w, h + 16, GLASS)
            text(name, x + w / 2, y - 14, 8, LABEL, "center")
        end
        local s = digits(v)
        for i = 1, #s do
            digit(tonumber(string.sub(s, i, i)) :: number, x + 10 + (3 - #s + i - 1) * (dw + gap), y + 8, dw, h, c)
        end
        return w
    end

    local front: { [string]: any } = {}
    local rear: { [string]: any } = {}

    local function feed(a: { [string]: any }, car: any, v: number?, dt: number)
        a.speed = v
        a.left = math.max(0, (a.left or 0) - dt)
        if v ~= nil and v > limit then
            if a.car ~= car or a.left <= 0 or a.lock == nil or v > a.lock then
                a.car, a.lock = car, v
            end
            a.left = HOLD
        end
        if a.left <= 0 then
            a.lock, a.car = nil, nil
        end
    end

    -- Saniyede bes kez: devriye hizi, on ve arka antendeki arac ile hizi (km/s).
    function R.read(patrol: number, fcar: any, fv: number?, rcar: any, rv: number?, dt: number)
        R.on, R.patrol = true, patrol
        feed(front, fcar, fv, dt)
        feed(rear, rcar, rv, dt)
    end

    function R.reset()
        R.on, R.plate, R.hot = false, nil, false
        front, rear = {}, {}
    end

    function R.wants_rear(): boolean
        return R.model == 1
    end

    local function body(x: number, y: number, w: number, h: number)
        Draw.round_rect(x - 2, y - 2, w + 4, h + 4, 12, EDGE)
        Draw.round_rect(x, y, w, h, 10, BODY)
    end

    local function shell(file: string, x: number, y: number, w: number, h: number)
        local pic = Draw.picture("quetra_fr_resim/" .. file .. ".png")
        painted = pic ~= nil
        if painted then
            Draw.image(pic, x, y, w, h)
        end
    end

    -- Plaka satiri; y ust kenari
    local function plate_line(x: number, y: number, w: number)
        Draw.rect(x + 14, y, w - 28, 1, { 255, 255, 255, 0.14 })
        text(R.T("PLAKA"), x + 16, y + 13, 8, SOFT)
        text(R.plate or "---", x + w - 16, y + 11, 11, if R.hot then AMBER else LABEL, "right")
    end

    function R.draw()
        if not R.on then
            return
        end
        local m = R.model
        local strip = R.plate_on
        local extra = if strip then 8 + #(R.plate or "---") else 0
        if m == 4 and not strip then
            return
        end
        local right, bottom = Draw.width() - 40, 1040
        if m == 4 then
            if Hud.room(16 + extra) then
                body(right - 312, bottom - 36, 312, 36)
                plate_line(right - 312, bottom - 36, 312)
            end
            return
        end
        local foot = if strip then 36 else 0
        local core = cost_of(front.speed) + cost_of(front.lock) + cost_of(R.patrol)
        if m == 1 then
            local back = cost_of(rear.speed) + cost_of(rear.lock)
            if not Hud.room(62 + core + back + extra) then
                return
            end
            local w, h = 372, 170 + foot
            local x, y = right - w, bottom - h
            body(x, y, w, h)
            shell("radar_dsr", x, y, w, 170)
            window("ILERI", front.speed, x + 14, y + 26, 40, AMBER)
            window("KILIT", front.lock, x + 130, y + 26, 40, RED)
            window("ARKA", rear.speed, x + 14, y + 102, 40, AMBER)
            window("KILIT", rear.lock, x + 130, y + 102, 40, RED)
            window("DEVRIYE", R.patrol, x + 266, y + 64, 40, GREEN)
            text(R.T("km/s"), x + 312, y + 130, 8, SOFT, "center", "plain")
            if strip then
                plate_line(x, y + 170, w)
            end
            return
        end
        if not Hud.room(48 + core + extra) then
            return
        end
        local w, h = 372, 94 + foot
        local x, y = right - w, bottom - h
        body(x, y, w, h)
        shell(if m == 2 then "radar_sl" else "radar_ekran", x, y, w, 94)
        window("HEDEF", front.speed, x + 14, y + 26, 40, if m == 2 then AMBER else CYAN)
        window("KILIT", front.lock, x + 140, y + 26, 40, RED)
        window("DEVRIYE", R.patrol, x + 266, y + 26, 40, if m == 2 then GREEN else WHITE)
        if strip then
            plate_line(x, y + 94, w)
        end
    end
    Hud.extra = R.draw
    return R
end