-- Quetra FR: tablet (MDT)
--
-- Yayayken karakter eline tablet alir, ekranin saginda tabletin ekrani acilir. Aractayken yalniz ekran.
-- Yayayken WASD ve Enter, aractayken sayi tuslari, sekmeler Q / E; fare kullanilmaz, kamera serbesttir.
-- Sabit yazilar hazir resimdir (kur/tablet37.py, yerleri vd_tabtext.luau): oyun karede en cok 360 parca
-- cizer ve her harf bir parcadir. Yalniz degisen yazilar harf harf cizilir.

local PLACES = require("vd_tabtext")

return function(K: any): any
    local UI, Hud, nat, P, S, T, Props, Motion = K.UI, K.Hud, K.nat, K.P, K.S, K.T, K.Props, K.Motion
    local Draw, C = UI.draw, Hud.colors
    local KIND = C.kind
    local M: { [string]: any } = { tab = 1 }

    local W, H, FULL = 900, 600, 340
    local TABS = { "Sorgu", "Ceza yaz", "Arananlar", "Raporlar", "Mahkeme", "Sicil" }
    local LOOKUP, TICKET = 1, 2
    local NEAR, SEEN = 7, 40 -- metre: yaninda sayilir, listede kalir
    local THINK, HANDOVER = 0.9, 4.4 -- saniye: sorgu, makbuz yazilirken tabletin elde kalmasi

    -- Eldeki tablet -----------------------------------------------------------------------

    local MODEL = { "prop_am_tablet_01a" }
    local FIT = {
        name = "tablet",
        { "SKEL_L_Hand", { 0.156, 0.115, 0.102 }, { -0.696, 1.967, 2.777 } }, -- oyun fotografindan olculdu
        body = { { 0.016, 0.312, 0.108 }, { -0.127, -0.781, 1.571 } },
    }
    local function armed(): boolean
        return nat("WEAPON::IS_PED_ARMED", "h,i32->b", P.ped, 7) == true
    end
    function M.put_away()
        local h = M.held
        M.held = nil
        if h == nil then
            return
        end
        if h.job ~= nil then
            h.job.cancelled = true
        end
        Props.drop(h.obj)
        Motion.stop(h.ped)
    end
    -- Oyuncuya baska bir hareket baslarken: ekran acikken gecikmis hareket oynamaz, yoksa tablet birakilir.
    function Motion.before(ped: any, list: any): boolean
        local h = M.held
        if h == nil or ped ~= h.ped or list == Motion.TABLET then
            return true
        elseif M.is_open and list ~= Motion.CUFF then
            return false
        end
        M.clear()
        return true
    end
    local function take_out(face: any)
        if M.held ~= nil then
            M.held.left = nil
            return
        end
        K.free_hands()
        local h: { [string]: any } = { ped = P.ped }
        M.held = h
        if face ~= nil then
            Motion.face(P.ped, face)
        end
        Motion.play(P.ped, Motion.TABLET)
        local model = Props.model(MODEL)
        if model ~= nil then
            h.job = Props.make(model, P.x, P.y, P.z, function(obj)
                h.job, h.obj = nil, obj
                K.Attach.pin(obj, h.ped, FIT)
            end)
        end
    end

    -- Cizim -------------------------------------------------------------------------------

    local ox, oy = 0, 0 -- tabletin sol ust kosesi
    local function atlas(): (any, any)
        local lang = if K.lang() == "en" then "en" else "tr"
        return Draw.picture("quetra_fr_resim/tablet_yazi_" .. lang .. ".png"), PLACES[lang]
    end
    function M.pictures()
        atlas()
        return Draw.picture("quetra_fr_resim/tablet.png")
    end
    -- Metni harf siniriyla keser (bayt degil harf sayar).
    local function cut(s: string, most: number): string
        if #s <= most then
            return s
        end
        local n, last = 0, #s -- oyunda utf8 kutuphanesi yok: harfin ilk bayti sayilir
        for i = 1, #s do
            local b = string.byte(s, i)
            if b < 128 or b >= 192 then
                n += 1
                if n == most - 2 then
                    last = i - 1
                end
            end
        end
        return if n <= most then s else string.sub(s, 1, last) .. "..."
    end
    -- Degisen yazi; cy satirin ortasi. Yer kalmadiysa cizilmez.
    local function live(s: any, x: number, cy: number, cap: number, o: { [string]: any }?): number
        local t = tostring(s)
        if (Draw.state.count or 0) + #t > FULL then
            return 0
        end
        local v = o or {}
        v.size, v.capline, v.color = Draw.cap_size(cap, v.face or "plain"), true, v.color or C.text
        return (UI.text(t, ox + x, oy + cy - cap / 2, v))
    end
    -- Hazir yazi; enini dondurur.
    local function word(style: string, s: string, x: number, cy: number, c: any, align: string?): number
        local pic, at = atlas()
        local p = at[style .. "|" .. s]
        if pic == nil or p == nil then
            return live(T(s), x, cy, 10, { color = c, align = align })
        end
        local w, h = p[3] / PLACES.scale, p[4] / PLACES.scale
        local left = x - (if align == "right" then w elseif align == "center" then w / 2 else 0)
        Draw.image(pic, ox + left, oy + cy - h / 2 - 1, w, h, c, { p[1] / 1024, p[2] / 1024, (p[1] + p[3]) / 1024, (p[2] + p[4]) / 1024 })
        return w
    end
    local function width_of(style: string, s: string): number
        local _, at = atlas()
        local p = at[style .. "|" .. s]
        return if p ~= nil then p[3] / PLACES.scale else 90
    end
    local function shape(name: string, x: number, y: number, w: number, h: number, c: any)
        local pic, at = atlas()
        local p = at[name]
        if pic ~= nil then
            Draw.image(pic, ox + x, oy + y, w, h, c, { p[1] / 1024, p[2] / 1024, (p[1] + p[3]) / 1024, (p[2] + p[4]) / 1024 })
        end
    end
    -- Yuvarlak koseli kutu: uc parca, koseler bozulmaz.
    local function pill(x: number, y: number, w: number, h: number, c: any)
        local pic, at = atlas()
        if pic == nil then
            Draw.rect(ox + x, oy + y, w, h, c)
            return
        end
        local p = at.kutu
        local e = math.floor(h / p[4] * 16 + 0.5)
        local v, v2 = p[2] / 1024, (p[2] + p[4]) / 1024
        local function slice(px: number, pw: number, a: number, b: number)
            Draw.image(pic, ox + px, oy + y, pw, h, c, { (p[1] + a) / 1024, v, (p[1] + b) / 1024, v2 })
        end
        slice(x, e, 0, 16)
        slice(x + e, w - 2 * e, 16, p[3] - 16)
        slice(x + w - e, e, p[3] - 16, p[3])
    end
    local function panel(y: number, h: number)
        Draw.rect(ox + 216, oy + y, 648, h, { 255, 255, 255, 0.05 })
    end
    local function tint(c: any, a: number): any
        return { c[1], c[2], c[3], a }
    end

    -- Ekran -------------------------------------------------------------------------------

    local app: { [string]: any } = { hot = {} }

    local function say(text: string, kind: string?, ready: boolean?)
        app.status = { text = if ready then text else T(text), kind = kind or "info", left = 6 }
    end
    -- Secilebilir yer: cizilirken bildirilir, girdi bir sonraki karede ona gore okunur.
    local function hot(id: string, x: number, y: number, w: number, h: number, fn: () -> ()): boolean
        table.insert(app.hot, { id = id, x = x, y = y, w = w, h = h, fn = fn })
        return app.sel == id
    end
    -- Aracta secim sayi tusuyla: siradaki yerin numarasi.
    local function digit(): string?
        return if P.veh ~= nil and #app.hot < 10 then tostring((#app.hot + 1) % 10) else nil
    end
    local function button(name: string, x: number, y: number, strong: boolean, fn: () -> ()): number
        local n = digit()
        local w = math.ceil(width_of("btn", name)) + (if n ~= nil then 50 else 30)
        local on = hot(name, x, y, w, 38, fn)
        pill(x, y, w, 38, if on then C.accent elseif strong then tint(KIND.info, 0.42) else { 255, 255, 255, 0.13 })
        if n ~= nil then
            live(n, x + 14, y + 19, 11, { face = "bold", color = C.ring })
        end
        word("btn", name, x + w - 15, y + 19, C.text, "right")
        return w
    end

    -- Kisiler
    local function open(s: any): boolean
        return s ~= nil and s.result == nil and table.find(S.subs, s) ~= nil and K.dist_to(s.ped) < SEEN
    end
    local function calm(s: any): boolean
        return s.state == "hands" or s.state == "talk" or s.state == "stopped" or s.state == "passenger"
    end
    local function can_cite(s: any): boolean
        return open(s) and calm(s) and not s.extra
    end
    local function everyone(ok: (any) -> boolean): { any }
        local list = {}
        for _, s in ipairs(S.subs) do
            if ok(s) then
                table.insert(list, s)
            end
        end
        table.sort(list, function(a, b) return K.dist_to(a.ped) < K.dist_to(b.ped) end)
        return list
    end
    -- Ekrandaki kisi: once yaninda durdugun, yoksa en yakin olan.
    local function person(): any
        if not open(app.s) then
            local near = K.target()
            app.s = if open(near) then near else everyone(open)[1]
        end
        return app.s
    end
    local function next_person()
        local list = table.clone(S.subs)
        local i = table.find(list, app.s) or 0
        app.car = nil
        for step = 1, #list do
            local o = list[(i - 1 + step) % #list + 1]
            if o ~= app.s and open(o) then
                app.s = o
                return
            end
        end
    end
    local function near(s: any): boolean
        if P.veh ~= nil and not (s.veh ~= nil and s.veh == P.veh) or K.dist_to(s.ped) > NEAR then
            say("Kişi uzakta, yanına git", "warn")
            return false
        end
        return true
    end

    -- Ekrandaki kisi ya da arac degisti: eskisi icin baslayan sorgu ve basili dugme yenisine gecmesin.
    local function about(who: any)
        if app.who ~= who then
            app.who, app.query, app.sel = who, nil, nil
        end
    end
    -- Sorgular: kisa bir bekleyisten sonra kayit gorunur.
    local function ask(what: string, who: any, done: () -> ())
        about(who)
        if app.query == nil or app.query.what ~= what then
            app.query = { what = what, left = THINK, done = done }
        end
    end
    local function verdict(bad: string?, good: string)
        say(bad or good, if bad ~= nil then "bad" else "ok")
    end
    local function plate_verdict(r: any)
        verdict(if r.stolen then "DİKKAT: Araç çalıntı" elseif r.bolo ~= nil then "DİKKAT: Araç arananlar listesinde" else nil, "Plaka kaydı geldi")
    end
    local function run_person(s: any)
        ask("kisi", s, function()
            if open(s) then
                K.check_person(s)
                verdict(if s.id.wanted ~= nil then "DİKKAT: Aranıyor" else nil, "Kayıt temiz")
            end
        end)
    end
    local function run_plate(s: any)
        ask("plaka", s, function()
            if open(s) then
                K.check_plate(s)
                plate_verdict(s.car)
            end
        end)
    end
    local function run_ahead()
        local v, drv = K.vehicle_ahead(40, 0.86)
        if v == nil then
            say("Önünde plakası okunacak araç yok", "warn")
            return
        end
        local s = K.find(drv)
        if open(s) and s.car ~= nil then -- durdurulmus biri: kaydi onun dosyasina gecer
            app.s, app.car = s, nil
            run_plate(s)
            return
        end
        local r = K.car_record(v, drv)
        app.car = r
        ask("plaka", r, function()
            r.read = true
            plate_verdict(r)
        end)
    end
    local function papers(s: any)
        if not open(s) or not calm(s) then -- dugme cizildikten sonra kacmis olabilir
            say("Bu kişi şu an sorgulanamaz", "warn")
        elseif near(s) then
            K.papers(s)
        end
    end
    local function to_ticket()
        app.tab_to = TICKET
    end

    -- Ceza: yalniz yayayken, kisinin yaninda verilir. Isaretler kisinin ustunde kalir.
    local function hand_over(s: any, fn: (any) -> ())
        if not can_cite(s) then
            say("Bu kişiye ceza yazılamaz", "warn")
            return
        elseif P.veh ~= nil or K.dist_to(s.ped) > NEAR then
            say("Cezayı vermek için araçtan inip yanına git", "warn")
            return
        elseif s.writing then
            return
        end
        fn(s)
        if s.writing then -- yaziliyor: ekran kapanir, tablet makbuz bitene kadar elde kalir
            app.done = true
            if M.held ~= nil then
                M.held.left = HANDOVER
            end
        end
    end

    -- Sayfalar ----------------------------------------------------------------------------

    local function field(name: string, x: number, cy: number, value: any, c: any?, most: number?)
        word("lab", name, x, cy, C.muted)
        live(cut(T(value), most or 20), x + 122, cy, 10, { color = c, max_width = 188 })
    end
    local function wait_or(what: string, x: number, cy: number, missing: string)
        word("lab", if app.query ~= nil and app.query.what == what then "Sorgulanıyor..." else missing, x, cy, C.muted)
    end
    local function car_card(r: any, read: boolean)
        panel(252, 104)
        word("head", "Araç", 234, 272, KIND.radio)
        field("Plaka", 234, 302, r.plate)
        if not read then
            wait_or("plaka", 234, 330, "Plaka henüz sorgulanmadı")
            return
        end
        field("Araç sahibi", 234, 330, r.owner)
        field("Ruhsat", 548, 302, r.registration, if r.registration == "geçerli" then KIND.ok else KIND.bad)
        field("Sigorta", 548, 330, r.insurance, if r.insurance == "var" then KIND.ok else KIND.bad)
    end
    local function findings(list: { string })
        panel(368, 84)
        word("head", "Tespitler", 234, 388, KIND.radio)
        if #list == 0 then
            word("lab", "Tespit edilmiş bir suç yok", 360, 388, C.muted)
        end
        for i = 1, math.min(#list, 3) do
            live(cut(T(list[i]), 44), 360, 388 + (i - 1) * 24, 10, { color = KIND.bad, max_width = 490 })
        end
    end
    local function lookup()
        local s, r = person(), app.car
        about(r or s)
        local bx, by = 216, 464
        local function add(name: string, strong: boolean, fn: () -> ())
            local w = width_of("btn", name) + (if P.veh ~= nil then 50 else 30)
            if bx + w > 866 then
                bx, by = 216, by + 44
            end
            bx += button(name, bx, by, strong, fn) + 8
        end
        if r ~= nil then -- ondeki arac
            car_card(r, r.read == true)
            findings(if r.read and r.stolen then { "çalıntı araç" } elseif r.read and r.bolo ~= nil then { "arama kararı: " .. r.bolo } else {})
        elseif s ~= nil then
            local id = s.id
            panel(92, 148)
            word("head", "Kişi", 234, 112, KIND.radio)
            if s.seen.papers then
                live(cut(T(id.name), 28), 234, 142, 14, { face = "bold" })
                field("Doğum tarihi", 234, 170, id.born)
                field("Meslek", 234, 194, id.job)
                field("Ehliyet", 548, 170, id.licence, if id.licence == "geçerli" then KIND.ok else KIND.bad)
                if s.seen.person then
                    live(cut(T(if id.wanted ~= nil then "ARANIYOR" else "Kayıt temiz"), 20), 846, 142, 11, { face = "bold", align = "right", color = if id.wanted ~= nil then KIND.bad else KIND.ok })
                    field("Arama kaydı", 548, 194, id.wanted or "yok", if id.wanted ~= nil then KIND.bad else KIND.ok, 24)
                    field("Sabıka", 548, 218, id.priors .. " kayıt", if id.priors > 0 then KIND.warn else nil)
                else
                    word("lab", "Arama kaydı", 548, 194, C.muted)
                    wait_or("kisi", 670, 194, "merkeze sorulmadı")
                end
            else
                word("lab", "Kimliği henüz alınmadı", 234, 150, C.muted)
            end
            if s.car ~= nil then
                car_card(s.car, s.seen.plate == true)
            else
                panel(252, 104)
                word("head", "Araç", 234, 272, KIND.radio)
                word("lab", "Aracı yok", 234, 304, C.muted)
            end
            local list = {}
            for text in pairs(s.offences) do
                table.insert(list, text)
            end
            table.sort(list)
            findings(list)
            local still = calm(s)
            if still and not s.seen.papers then
                add("Kimlik iste", true, function() papers(s) end)
            elseif s.seen.papers and not s.seen.person then
                add("Kişiyi sorgula", true, function() run_person(s) end)
            end
            if s.car ~= nil and not s.seen.plate then
                add("Plakayı sorgula", true, function() run_plate(s) end)
            end
            if can_cite(s) then
                add("Ceza yaz", s.seen.papers == true, to_ticket)
            end
        else
            word("lab", "Yakınında durdurduğun kimse yok", 540, 270, C.muted, "center")
        end
        if r ~= nil and s ~= nil or #everyone(open) > 1 then
            add("Sonraki kişi", false, if r ~= nil then function() app.car = nil end else next_person)
        end
        add("Önümdeki aracı sorgula", s == nil, run_ahead)
    end

    local function ticket()
        local s = app.s
        if not can_cite(s) then
            s = everyone(can_cite)[1]
        end
        if s == nil then
            word("lab", "Yakınında durdurduğun kimse yok", 540, 270, C.muted, "center")
            return
        end
        app.s = s
        about(s)
        local total = 0
        for i, c in ipairs(K.cites) do
            local y = 88 + (i - 1) * 43
            local on, n = s.cites[c[1]] == true, digit()
            local picked = hot("kalem" .. i, 216, y, 648, 39, function()
                s.cites[c[1]] = not s.cites[c[1]]
            end)
            Draw.rect(ox + 216, oy + y, 648, 39, if picked then tint(C.accent, 0.5) else { 255, 255, 255, if on then 0.1 else 0.04 })
            if n ~= nil then
                live(n, 222, y + 19.5, 10, { face = "bold", color = C.text })
            end
            shape(if on then "tik" else "kare", 234, y + 7.5, 24, 24, if on then KIND.ok else C.muted)
            word("row", c[2], 272, y + 19.5, C.text)
            local hint = K.hint(s, c[1])
            if hint ~= nil then
                live(T(hint), 760, y + 19.5, 10, { align = "right", color = KIND.warn })
            end
            live("$" .. c[3], 850, y + 19.5, 11, { align = "right", color = if on then C.text else C.muted })
            total += if on then c[3] else 0
        end
        live(cut(T(if s.seen.papers then s.id.name else (s.role or "Şüpheli")), 28), 216, 452, 12, { face = "bold" })
        live("$" .. total, 850, 452, 14, { face = "bold", align = "right", color = if total > 0 then C.ring else C.muted })
        word("lab", "Toplam", 770, 452, C.muted, "right")
        local w = button("Cezayı kes", 216, 478, total > 0, function()
            if total == 0 then
                say("Önce en az bir ceza kalemi işaretle", "warn")
            else
                hand_over(s, K.ticket)
            end
        end)
        button("Mahkeme celbi", 224 + w, 478, false, function() hand_over(s, K.summons) end)
    end

    -- Uzun listeler: karede ne kadar harf sigarsa o kadar satir.
    local function list(rows: { any }, empty: string, h: number, draw: (any, number) -> ())
        app.rows = #rows
        app.top = math.clamp(app.top, 1, math.max(1, #rows))
        if #rows == 0 then
            word("lab", empty, 540, 270, C.muted, "center")
            return
        end
        local n, y = 0, 92
        while app.top + n <= #rows and y + h <= 488 do
            local r = rows[app.top + n]
            if n > 0 and (Draw.state.count or 0) + #r[1] + #(r[2] or "") + #(r[3] or "") + 12 > FULL then
                break
            end
            Draw.rect(ox + 216, oy + y, 648, h - 6, { 255, 255, 255, 0.05 })
            draw(r, y)
            y += h
            n += 1
        end
        app.shown = n
        local x = 216
        if app.top > 1 then
            x += button("Yukarı", x, 500, false, function() app.top = math.max(1, app.top - math.max(1, n)) end) + 8
        end
        if app.top + n <= #rows then
            button("Aşağı", x, 500, false, function() app.top += math.max(1, n) end)
        end
    end
    local function wanted()
        local rows = {}
        for _, b in ipairs(S.bolos) do
            table.insert(rows, { b.plate, b.owner, b.why })
        end
        list(rows, "Liste boş", 46, function(r, y)
            live(r[1], 232, y + 20, 12, { face = "bold", color = C.ring })
            live(cut(T(r[2]), 24), 360, y + 20, 10)
            live(cut(T(r[3]), 30), 850, y + 20, 10, { align = "right", color = KIND.warn })
        end)
    end
    local function reports()
        local rows = {}
        for _, r in ipairs(K.reports()) do
            table.insert(rows, { cut(T(r), 74) })
        end
        list(rows, "Henüz rapor yok", 42, function(r, y)
            live(r[1], 232, y + 18, 10, { max_width = 620 })
        end)
    end
    local function court()
        local rows, all = {}, K.cases()
        for i = #all, 1, -1 do
            table.insert(rows, { cut(T(all[i].n .. ": " .. all[i].c), 70), all[i].r })
        end
        list(rows, "Dava yok", 62, function(r, y)
            live(r[1], 232, y + 17, 10, { max_width = 620 })
            if r[2] ~= nil then
                live(cut(T(r[2]), 60), 232, y + 40, 10, { color = KIND.ok, max_width = 620 })
            else
                word("lab", "duruşma bekliyor", 232, y + 40, KIND.warn)
            end
        end)
    end
    local function record()
        word("head", "Görev sicili", 234, 104, KIND.radio)
        for i, r in ipairs(app.record) do
            local y = 132 + (i - 1) * 28
            word("lab", r[1], 234, y, C.muted)
            live(cut(T(r[2]), 18), 512, y, 10, { align = "right" })
        end
        word("head", "Madalyalar", 548, 104, KIND.radio)
        for i, m in ipairs(K.medals) do
            local y = 126 + (i - 1) * 47
            local won = K.won(m[1])
            shape(if won then "tik" else "kare", 548, y + 6, 24, 24, if won then KIND.warn else C.muted)
            word("row", m[2], 582, y + 9, if won then C.text else C.muted)
            word("lab", m[3], 582, y + 29, C.muted)
        end
    end
    local PAGES = { lookup, ticket, wanted, reports, court, record }

    local function go(i: number)
        i = math.clamp(i, 1, #TABS) -- bastan sona sarmaz: Q hep yukari, E hep asagi
        if i == M.tab and app.hot[1] ~= nil then
            return
        end
        M.tab, app.sel, app.top = i, nil, 1
        if M.tab == #TABS then
            app.record = K.record()
        end
    end

    -- Girdi -------------------------------------------------------------------------------

    local function down(key: string): boolean
        local ok, on = pcall(vise.input.is_down, key)
        return ok and on == true
    end
    -- Basista bir kez true; acilirken zaten basili olan tus birakilana kadar sayilmaz. Iki kare arasindaki
    -- cok kisa basisi just_pressed yakalar. Tus en az GAP kadar birakilmadan yeni basis sayilmaz (titreme).
    local GAP = 0.09
    local function tapped(a: any, key: string): boolean
        local on, k = down(key), a.keys[key]
        if k == nil then
            a.keys[key] = { on = on, seen = if on then a.t else -1 }
            return false
        end
        local ok, quick = pcall(vise.input.just_pressed, key)
        local now = on or ok and quick == true
        local hit = now and not k.on and a.t - k.seen >= GAP
        k.on = on
        if now then
            k.seen, a.pad = a.t, false -- klavye kullaniliyor
        end
        return hit
    end
    -- Secimi yone gore en yakin yere tasir; yukari asagi bir sey yoksa siradakine.
    local function step(a: any, dx: number, dy: number)
        local from, best, least, at = nil, nil, math.huge, 0
        for i, r in ipairs(a.hot) do
            if r.id == a.sel then
                from, at = r, i
            end
        end
        if from == nil then
            return
        end
        for _, r in ipairs(a.hot) do
            local x, y = r.x + r.w / 2 - from.x - from.w / 2, r.y + r.h / 2 - from.y - from.h / 2
            local along = x * dx + y * dy
            local cost = if along > 4 then along + math.abs(x * dy + y * dx) * (if dy ~= 0 then 0.05 else 8) else math.huge
            if cost < least then
                best, least = r, cost
            end
        end
        if best == nil and dy ~= 0 then
            best = a.hot[at + dy]
        end
        if best ~= nil then
            a.sel = best.id
        end
    end

    local function danger(): boolean
        for _, s in ipairs(S.subs) do
            if s.state == "hostile" and K.dist_to(s.ped) < 40 then
                return true
            end
        end
        return false
    end

    function app.update(a: any, dt: number): boolean
        if a.lost or P.ped == nil or not K.able() or P.veh ~= a.veh or danger() then
            return false
        end
        a.t += dt
        if a.status ~= nil then
            a.status.left -= dt
            if a.status.left <= 0 then
                a.status = nil
            end
        end
        local q = a.query
        if q ~= nil then
            q.left -= dt
            if q.left <= 0 then
                a.query = nil
                q.done()
            end
        end
        K.wheel().hold(dt)
        -- Tuslar dogrudan klavyeden okunur. Oyun klavye basisinda kendi menu eylemini de uretir, arayuz
        -- kutuphanesi bunu gamepad sanar: klavyeye bir kez basildiysa gamepad bu acilista sayilmaz.
        local foot = P.veh == nil -- aractayken W/S/A/D arabada kalir, sayi tuslari secer
        local hit = {}
        for _, k in ipairs({ "UP", "DOWN", "LEFT", "RIGHT", "W", "S", "A", "D", "BACK", "Q", "E", "RETURN", K.key }) do
            hit[k] = tapped(a, k)
        end
        local function key(action: string, name: string, walk: string?): boolean
            return hit[name] or foot and walk ~= nil and hit[walk] or a.pad and UI.input.pressed(action)
        end
        local up, dn, lt, rt = key("up", "UP", "W"), key("down", "DOWN", "S"), key("left", "LEFT", "A"), key("right", "RIGHT", "D")
        local back, menu = key("back", "BACK"), hit[K.key]
        local prev, after, enter = key("tab_left", "Q"), key("tab_right", "E"), key("accept", "RETURN")
        local number = nil
        if not foot then
            for i = 1, 10 do
                if tapped(a, tostring(i % 10)) then
                    number = i
                end
            end
        end
        local fire = nil
        for _, h in ipairs(a.hot) do
            fire = if h.id == a.sel then h else fire
        end
        if fire == nil and a.hot[1] ~= nil then -- secim hep gorunur
            fire = a.hot[1]
            a.sel = fire.id
        end
        if back or menu then
            return false
        elseif prev or after then
            fire = nil
            go(M.tab + (if after then 1 else -1))
        elseif number ~= nil then
            fire = a.hot[number]
        elseif up or dn or lt or rt then
            fire = nil
            if a.rows ~= nil and (up or dn) then
                a.top = if up then math.max(1, a.top - 1) elseif a.top + (a.shown or 1) <= a.rows then a.top + 1 else a.top
            else
                step(a, if rt then 1 elseif lt then -1 else 0, if up or dn then (if dn then 1 else -1) else 0)
            end
        elseif not enter then
            fire = nil
        end
        if fire ~= nil then
            fire.fn()
        end
        if a.tab_to ~= nil then
            go(a.tab_to)
            a.tab_to = nil
        end
        return not a.done
    end

    function app.draw(a: any, on_top: boolean)
        a.lost = a.lost or not on_top -- ustune baska ekran acildi
        if a.lost or P.ped == nil then
            return
        end
        local show = math.clamp(a.t / 0.18, 0, 1)
        show = 1 - (1 - show) ^ 3
        ox, oy = math.floor(Draw.width() - 30 - W + (1 - show) * 120), math.floor((1080 - H) / 2)
        Draw.set_alpha(show)
        local pic = M.pictures()
        if pic ~= nil then
            Draw.image(pic, ox, oy, W, H, { 255, 255, 255, 1 }, { 0, 0, 1, 1 })
        else
            Draw.round_rect(ox, oy, W, H, 30, { 17, 17, 44, 0.98 })
        end
        a.hot, a.rows = {}, nil
        live("Quetra MDT", 90, 48, 13, { face = "bold" })
        live(K.clock(), 862, 48, 12, { face = "bold", align = "right" })
        live(K.unit(), 790, 48, 10, { align = "right", color = C.muted })
        for i, name in ipairs(TABS) do
            local y = 90 + (i - 1) * 48
            if i == M.tab then
                pill(28, y, 160, 42, C.accent)
            end
            word("tab", name, 42, y + 21, if i == M.tab then C.text else C.muted)
        end
        for i, h in ipairs(if P.veh == nil then { "Q / E: sekme", "W A S D: gezin", "Enter: seç" } else { "Q / E: sekme", "Sayı tuşları: seç" }) do
            word("lab", h, 34, 468 + i * 22, tint(C.muted, 0.8))
        end
        live(T(K.key .. ": kapat"), 34, 556, 9, { color = tint(C.muted, 0.8) })
        PAGES[M.tab]()
        if a.status ~= nil then
            live(cut(a.status.text, 72), 216, 560, 10, { color = KIND[a.status.kind] or C.text, max_width = 640 })
        end
        Draw.set_alpha(1)
    end

    function app._closed(a: any)
        M.is_open, S.tablet, a.query = false, nil, nil
        K.wheel().give_back()
        K.closed()
        if M.held ~= nil and not a.done then
            M.put_away()
        end
    end

    -- Disaridan ---------------------------------------------------------------------------

    function M.open()
        if M.is_open or P.ped == nil or not K.able() then
            return
        end
        local s = K.target()
        app.s, app.car, app.query, app.status, app.done, app.lost, app.tab_to = if s ~= nil then s else app.s, nil, nil, nil, nil, false, nil
        app.t, app.hot, app.veh, app.keys, app.pad = 0, {}, P.veh, {}, UI.input.device() == "pad"
        go(1)
        app.who = nil
        M.is_open = true
        local ok, err = pcall(function()
            if P.veh == nil then
                take_out(if s ~= nil then s.ped else nil)
            end
            K.wheel().lend()
            UI.focus(app)
        end)
        if ok then
            S.tablet = say -- acikken sozler ve bildirimler tabletin altinda yazilir
        else
            vise.log("quetra_fr HATA (tablet): " .. tostring(err))
            M.clear()
        end
    end

    -- Her karede: makbuz yazildiktan sonra tablet kaldirilir.
    function M.tick(dt: number)
        local h = M.held
        if h == nil then
            return
        elseif h.ped ~= P.ped or P.veh ~= nil then
            M.put_away()
            return
        end
        local gun = armed()
        h.bare = h.bare or not gun
        if h.bare and gun then -- silahini cekti
            M.put_away()
        elseif h.left ~= nil then
            h.left -= dt
            if h.left <= 0 then
                M.put_away()
            end
        elseif not M.is_open then
            M.put_away()
        end
    end

    function M.clear()
        if M.is_open then
            app.done = nil
            UI.unfocus(app) -- app._closed calisir
            if M.is_open then
                app:_closed()
            end
        end
        M.put_away()
    end
    return M
end
