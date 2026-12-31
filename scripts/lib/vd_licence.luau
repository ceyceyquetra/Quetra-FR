-- Quetra FR: ekrandaki kimlik karti
--
-- Kimlik istenince gercek bir Amerikan ehliyetine benzeyen kart sagda belirir. Zemin, basliklar ve
-- silüet hazir resimdir (kart_*.png, tek parca cizilir); yazilar ustune oyunun fontuyla yazilir.

return function(K: any): any
    local UI, Hud, T = K.UI, K.Hud, K.T
    local Draw = UI.draw
    local M: { [string]: any } = { cur = nil }

    local Z = 0.78 -- kartin olcegi; asagidaki olculer tam boya gore
    local W, H, SECS = 430 * Z, 270 * Z, 11
    local INK, RED, SOFT = { 24, 28, 40 }, { 176, 24, 36 }, { 236, 238, 244 }
    local STREETS = { "Ocean Dr", "Collins Ave", "Palm Way", "Flagler St", "Coral Rd", "Bayside Ln", "Sunset Blvd", "Mangrove Ct" }
    local TOWNS = { "Vice City", "Port Gellhorn", "Ambrosia", "Key Lento", "Starfish" }

    -- Kisinin hep ayni kalan kart bilgileri
    local function facts(id: any, male: boolean): any
        local c = id.card
        if c ~= nil then
            return c
        end
        local d, m, y = string.match(id.born, "^(%d+)%.(%d+)%.(%d+)$")
        local first, last = string.match(id.name, "^(%S+) (.+)$")
        c = { male = male, first = first or id.name, last = last or "", has = id.licence ~= "yok" }
        c.no = string.format("%s%03d-%03d-%s-%03d-%d", string.upper(string.match(c.last, "^%a") or "Q"), math.random(100, 999), math.random(100, 999), string.sub(y or "80", -2), math.random(100, 999), math.random(0, 9))
        c.born = if d ~= nil then m .. "/" .. d .. "/" .. y else id.born
        c.height = string.format("%d'%02d\"", if male then math.random(5, 6) else 5, if male then math.random(1, 9) else math.random(1, 8))
        c.expires = if d ~= nil then string.format("%s/%s/%d", m, d, if id.licence == "süresi dolmuş" then 2025 else math.random(2028, 2033)) else "-"
        c.where = string.format("%d %s, %s", math.random(100, 9800), STREETS[math.random(#STREETS)], TOWNS[math.random(#TOWNS)])
        id.card = c
        return c
    end

    function M.show(id: any, male: boolean)
        M.cur = { id = id, c = facts(id, male), age = 0 }
    end
    function M.hide()
        M.cur = nil
    end

    local function text(s: string, x: number, y: number, cap: number, color: any, face: string?, align: string?, wide: number?)
        UI.text(s, x, y, { size = Draw.cap_size(cap * Z, face or "bold"), face = face or "bold", capline = true, color = color, align = align, max_width = if wide ~= nil then wide * Z else nil })
    end

    local function state_of(id: any, c: any): string
        return T(if c.has then "Ehliyet: " .. id.licence else "Ehliyeti yok") .. "  " .. T(id.job)
    end
    -- Kartin kac parca (harf) tuttugu; menu buna gore kisalir.
    function M.cost(): number
        local k = M.cur
        if k == nil or k.age > SECS then
            return 0
        end
        local c = k.c
        return 14 + #c.no + #c.first + #c.last + #c.born + #c.expires + #c.height + #state_of(k.id, c)
    end

    function M.draw(dt: number)
        local k = M.cur
        if k == nil then
            return
        end
        k.age += dt
        if k.age > SECS then
            M.cur = nil
            return
        end
        local id, c = k.id, k.c
        local state = state_of(id, c)
        if not Hud.room(M.cost()) then
            return
        end
        local u = 1 - math.clamp(k.age / 0.35, 0, 1)
        local show = (1 - u * u * u) * math.clamp((SECS - k.age) / 0.3, 0, 1)
        local x, y = math.floor(Draw.width() - 40 - W + (1 - show) * 120 + 0.5), 818 - H
        Draw.set_alpha(show)
        local pic = Draw.picture(K.DIR .. "kart_" .. (if c.has then "ehliyet" else "kimlik") .. (if c.male then "_e" else "_k") .. ".png")
        if pic ~= nil then
            Draw.image(pic, x, y, W, H)
        else
            Draw.round_rect(x, y, W, H, 16 * Z, { 226, 234, 238, 1 })
            Draw.round_rect(x, y, W, 44 * Z, 16 * Z, { 24, 62, 120, 1 })
        end
        text(c.no, x + 144 * Z, y + 71 * Z, 12, RED, "bold", nil, 170)
        if c.has then
            text("E", x + 346 * Z, y + 71 * Z, 12, INK)
        end
        text(T(c.last), x + 144 * Z, y + 106 * Z, 13, INK, "bold", nil, 180)
        text(T(c.first), x + 144 * Z, y + 126 * Z, 13, INK, "bold", nil, 180)
        text(c.born, x + 144 * Z, y + 195 * Z, 11, RED)
        text(if c.male then "M" else "F", x + 246 * Z, y + 195 * Z, 11, INK)
        text(c.height, x + 286 * Z, y + 195 * Z, 11, INK)
        text(c.expires, x + 340 * Z, y + 195 * Z, 11, if id.licence == "süresi dolmuş" then RED else INK)
        text(state, x + 20 * Z, y + 247 * Z, 10, SOFT, "plain", nil, 390)
        if Hud.room(#c.where) then -- en son: yer kalmadiysa adres yazilmaz
            text(c.where, x + 144 * Z, y + 160 * Z, 10, INK, "plain", nil, 270)
        end
        Draw.set_alpha(1)
    end
    Hud.licence = M.draw
    return M
end
