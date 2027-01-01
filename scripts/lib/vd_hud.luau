-- Quetra FR: ekran kartlari (durum, bildirim, cagri, konusma)
--
-- Hepsi yuvarlak koseli koyu kart; kayarak acilir, solarak kapanir. Metinler
-- buraya oyunun fontuna cevrilmis (T) olarak gelir. Oyun kare basina 360 parca
-- cizdigi icin kartlar kucuk ve en fazla uc bildirim ayni anda durur.

return function(UI: any): any
    local Draw = UI.draw
    local H: { [string]: any } = { toasts = {}, speech = {}, status = nil, offer = nil, offer_t = 0 }

    -- Renkler logodan: kalkanin laciverdi, Q'nun kremi, kenarin mavisi ve pembesi, gun batiminin sarisi.
    local CARD = { 17, 17, 44, 0.94 }
    local TEXT, SOFT, MUTED, INK = { 255, 243, 224 }, { 216, 208, 226 }, { 176, 168, 198 }, { 16, 14, 38 }
    local KIND = {
        info = { 104, 160, 255 }, ok = { 96, 218, 164 }, bad = { 255, 78, 96 }, warn = { 255, 190, 92 }, radio = { 255, 120, 184 },
    }
    H.colors = { card = CARD, text = TEXT, muted = MUTED, ink = INK, kind = KIND, accent = { 214, 52, 116 }, ring = { 255, 132, 110 } }

    -- Hazir resimler (kur/tema37.py cizer). Yuklenemezse sade bicimler cizilir.
    local LOGO = 0.893 -- en / boy
    function H.pictures(): (any, any, any)
        return Draw.picture("quetra_fr_resim/tema_logo.png"), Draw.picture("quetra_fr_resim/tema_secim.png"), Draw.picture("quetra_fr_resim/tema_serit.png")
    end
    -- Logo; kapladigi eni dondurur (resim yoksa 0)
    function H.logo(x: number, y: number, h: number): number
        local pic = H.pictures()
        if pic == nil then
            return 0
        end
        local w = math.floor(h * LOGO + 0.5)
        Draw.image(pic, x, y, w, h, { 255, 255, 255, 1 }, { 0, 0, 1, 1 })
        return w
    end
    -- Secili satirin zemini
    function H.ribbon(x: number, y: number, w: number, h: number)
        local _, pic = H.pictures()
        if pic ~= nil then
            Draw.image(pic, x, y, w, h, { 255, 255, 255, 1 }, { 0, 0, 1, 1 })
        else
            Draw.round_rect(x, y, w, h, 11, { 255, 116, 124 })
        end
    end

    local function tint(c: { number }, a: number): { number }
        return { c[1], c[2], c[3], a }
    end
    local function ease(t: number): number
        local u = 1 - math.clamp(t, 0, 1)
        return 1 - u * u * u
    end
    local function px(v: number): number
        return math.floor(v + 0.5) -- yari saydam parcalarin arasinda cizgi kalmasin
    end

    local function text(s: string, x: number, y: number, cap: number, o: { [string]: any }?): number
        local opts = o or {}
        opts.size, opts.capline = Draw.cap_size(cap, opts.face or "plain"), true
        opts.color = opts.color or TEXT
        return (UI.text(s, x, y, opts))
    end

    -- Metni satirlara boler; limit'i asan kisim "..." olur.
    local function wrap(s: string, cap: number, max_w: number, limit: number): { string }
        local size = Draw.cap_size(cap, "plain")
        local lines, line = {}, ""
        for word in string.gmatch(s, "%S+") do
            local try = if line == "" then word else line .. " " .. word
            if line ~= "" and Draw.measure(try, size, "plain") > max_w then
                table.insert(lines, line)
                line = word
            else
                line = try
            end
        end
        if line ~= "" then
            table.insert(lines, line)
        end
        if #lines > limit then
            lines[limit] ..= "..."
            for i = #lines, limit + 1, -1 do
                lines[i] = nil
            end
        end
        return lines
    end

    -- Bu karede n parcaya daha yer var mi?
    local function room(n: number): boolean
        return (Draw.state.count or 0) + n + (if H.menu_open then H.menu_cost() else 0) <= 350
    end

    H.room = room

    local function card(x: number, y: number, w: number, h: number)
        Draw.shadow(x + 4, y + 8, w - 8, h - 8, 18, { 0, 0, 0, 0.3 })
        Draw.round_rect(x, y, w, h, 18, CARD)
        local _, _, line = H.pictures()
        if line ~= nil then
            Draw.image(line, x + 14, y, w - 28, 3, { 255, 255, 255, 1 }, { 0, 0, 1, 1 })
        end
    end
    H.card = card

    local function badge(x: number, y: number, d: number, kind: string)
        local c = KIND[kind] or KIND.info
        Draw.shape("circle", x, y, d, d, tint(c, 0.2))
        if kind == "ok" then
            Draw.shape("check", x + d * 0.24, y + d * 0.24, d * 0.52, d * 0.52, c)
        else
            text(if kind == "info" then "i" elseif kind == "radio" then "R" else "!", x + d / 2, y + d * 0.32, d * 0.36,
                { face = "bold", align = "center", color = c })
        end
    end

    local function keycap(x: number, y: number, key: string, label: string): number
        Draw.round_rect(x, y, 26, 26, 8, TEXT)
        text(key, x + 13, y + 7, 12, { face = "bold", align = "center", color = INK })
        return x + 34 + text(label, x + 34, y + 8, 11, { color = TEXT }) + 18
    end

    -- Disaridan kullanilanlar ---------------------------------------------------------

    function H.toast(body: string, title: string?, kind: string?)
        for _, t in ipairs(H.toasts) do
            if t.body == body and t.title == title and t.age < t.secs then -- ayni bildirim ust uste binmesin
                t.age = math.min(t.age, 0.3)
                return
            end
        end
        local t = { body = body, title = title, kind = kind or "info", age = 0, y = nil }
        t.lines = wrap(body, 11, 236, 4)
        t.secs = math.clamp(2.6 + #body * 0.045, 3.2, 8)
        t.cost = 35 + #body + #(title or "")
        t.h = 28 + #t.lines * 21 + (if title ~= nil then 23 else 0)
        table.insert(H.toasts, t)
        while #H.toasts > 3 do
            table.remove(H.toasts, 1)
        end
    end

    function H.say(who: string?, body: string, secs: number?): any
        local s = { who = who, lines = wrap(body, 13, 560, 3), age = 0, secs = secs or math.clamp(1.8 + #body * 0.05, 2.5, 7) }
        table.insert(H.speech, s)
        while #H.speech > 4 do
            table.remove(H.speech, 1)
        end
        return s
    end

    -- Cizim -----------------------------------------------------------------------------

    -- Sag ustteki durum karti; alt kenarini dondurur.
    local function draw_status(): number
        local s = H.status
        local cost = 61
        for _, l in ipairs(if s ~= nil then s.lines else {}) do
            cost += #l.text + 1
        end
        if s == nil or not room(cost + #s.rank + #s.sub + #s.code) then
            return 40
        end
        local w, x, y = 312, Draw.width() - 40 - 312, 40
        local h = 88 + #s.lines * 25
        card(x, y, w, h)
        text(s.rank, x + 20, y + 20, 14, { face = "bold", max_width = 170 })
        local on = s.free
        local pw = 64
        Draw.round_rect(x + w - 18 - pw, y + 14, pw, 25, 12, tint(if on then KIND.ok else KIND.warn, 0.2))
        text(s.code, x + w - 18 - pw / 2, y + 21, 11, { face = "bold", align = "center", color = if on then KIND.ok else KIND.warn })
        text(s.sub, x + 20, y + 47, 10, { color = MUTED, max_width = w - 40 })
        for i, l in ipairs(s.lines) do
            local ly = y + 72 + (i - 1) * 25
            local c = if l.kind ~= nil then KIND[l.kind] else MUTED
            Draw.shape("circle", x + 20, ly + 2, 8, 8, c)
            text(l.text, x + 36, ly, 11, { max_width = w - 56, color = if l.kind ~= nil then TEXT else SOFT })
        end
        local by = y + h - 18
        Draw.round_rect(x + 20, by, w - 40, 5, 2, { 255, 255, 255, 0.12 })
        if s.frac > 0.02 then
            Draw.round_rect(x + 20, by, px((w - 40) * math.min(1, s.frac)), 5, 2, KIND.radio)
        end
        return y + h
    end

    local function draw_toasts(dt: number, top: number)
        local y = top + 14
        for i = #H.toasts, 1, -1 do
            local t = H.toasts[i]
            t.age += if t.held then 0 else dt -- yer bulamayan bildirim bekler
            if t.age > t.secs + 0.35 then
                table.remove(H.toasts, i)
            end
        end
        for i, t in ipairs(H.toasts) do
            if H.menu_open and i < #H.toasts then
                continue -- menu acikken yalnizca en yenisi
            end
            t.held = not room(t.cost)
            if t.held then
                continue
            end
            t.y = if t.y == nil then y else t.y + (y - t.y) * math.min(1, dt * 12)
            local show = ease(t.age / 0.32) * (1 - ease((t.age - t.secs) / 0.35))
            local w = 312
            local x, ty = px(Draw.width() - 40 - w + (1 - show) * 90), px(t.y)
            Draw.set_alpha(show)
            card(x, ty, w, t.h)
            badge(x + 14, ty + 14, 32, t.kind)
            local ly = ty + 17
            if t.title ~= nil then
                text(t.title, x + 58, ly, 12, { face = "bold", max_width = 236 })
                ly += 23
            end
            for _, l in ipairs(t.lines) do
                text(l, x + 58, ly, 11, { color = if t.title ~= nil then SOFT else TEXT })
                ly += 21
            end
            Draw.set_alpha(1)
            y += t.h + 10
        end
    end

    -- Cagri karti: ustte ortadan iner. offer = { name, text, place, left (0..1), key, menu_key }
    local function draw_offer(dt: number)
        if H.offer ~= nil then
            if H.last_offer == nil or H.last_offer.name ~= H.offer.name then
                H.offer_t = 0
                H.offer.lines = wrap(H.offer.text, 11, 330, 2)
            else
                H.offer.lines = H.last_offer.lines
            end
            H.last_offer = H.offer
            H.offer_t = math.min(1, H.offer_t + dt / 0.35)
        else
            H.offer_t = math.max(0, H.offer_t - dt / 0.25)
        end
        local o = H.last_offer
        if o == nil then
            return
        elseif H.offer_t <= 0 and H.offer == nil then
            H.last_offer = nil
            return
        end
        local show = ease(H.offer_t)
        local w, h = 420, 138 + #o.lines * 20
        local x, y = px((Draw.width() - w) / 2), px(36 - (1 - show) * 70)
        Draw.set_alpha(show)
        card(x, y, w, h)
        badge(x + 18, y + 18, 42, "warn")
        text(H.T("YENI CAGRI"), x + 74, y + 20, 9, { face = "bold", color = KIND.warn })
        text(o.place, x + w - 20, y + 20, 10, { align = "right", color = MUTED })
        text(o.name, x + 74, y + 40, 15, { face = "bold", max_width = w - 96 })
        for i, l in ipairs(o.lines) do
            text(l, x + 74, y + 66 + (i - 1) * 20, 11, { color = SOFT })
        end
        local ky = y + h - 56
        local nx = keycap(x + 74, ky, o.key, H.T("Kabul et"))
        keycap(nx, ky, o.menu_key, H.T("Menü"))
        Draw.round_rect(x + 20, y + h - 16, w - 40, 5, 2, { 255, 255, 255, 0.12 })
        if o.left > 0.02 then
            Draw.round_rect(x + 20, y + h - 16, px((w - 40) * o.left), 5, 2, KIND.warn)
        end
        Draw.set_alpha(1)
    end

    local function draw_speech(dt: number)
        local s = H.speech[1]
        if s == nil then
            return
        end
        s.age += dt
        if s.age > s.secs + 0.25 then
            table.remove(H.speech, 1)
            return
        end
        if s.w == nil then
            local widest = 0
            for _, l in ipairs(s.lines) do
                widest = math.max(widest, Draw.measure(l, Draw.cap_size(13, "plain"), "plain"))
            end
            if s.who ~= nil then
                widest = math.max(widest, Draw.measure(s.who, Draw.cap_size(11, "bold"), "bold"))
            end
            s.w = px(widest) + 48
            s.h = 28 + #s.lines * 24 + (if s.who ~= nil then 22 else 0)
        end
        local show = ease(s.age / 0.2) * (1 - ease((s.age - s.secs) / 0.25))
        local x, y = px((Draw.width() - s.w) / 2), px(1010 - s.h + (1 - show) * 24)
        Draw.set_alpha(show)
        card(x, y, s.w, s.h)
        local ly = y + 17
        if s.who ~= nil then
            text(s.who, x + s.w / 2, ly, 11, { face = "bold", align = "center", color = KIND.radio })
            ly += 22
        end
        for _, l in ipairs(s.lines) do
            text(l, x + s.w / 2, ly, 13, { align = "center" })
            ly += 24
        end
        Draw.set_alpha(1)
    end

    UI.hud(function(dt: number)
        local ok, err = pcall(function()
            if H.hidden then
                return
            end
            if H.menu_open then -- kare basina parca siniri: menuyle birlikte yalnizca bildirimler
                if H.licence ~= nil then
                    H.licence(dt)
                end
                draw_toasts(dt, 26)
                return
            end
            draw_offer(dt)
            draw_speech(dt)
            local top = draw_status()
            if H.licence ~= nil then
                H.licence(dt)
            end
            draw_toasts(dt, top)
            if H.extra ~= nil and H.status_on then -- radar: yer kalirsa
                H.extra()
            end
        end)
        Draw.set_alpha(1)
        if not ok and not H.failed then
            H.failed = true
            vise.log("quetra_fr HATA (ekran): " .. tostring(err))
        end
    end)
    return H
end
