-- Quetra FR: ambulans ekibi ve sedye
--
-- Ambulans gelir, iki saglikci iner, arka kapilari acip sedyeyi cikarir, yaraliya goturur,
-- yaraliyi sedyeye alir, sedyeyi araca yukler ve gider. Olculer oyunun modellerinden alindi:
-- sedye 1.92 m uzun, yatak ustu 0.90 m; ambulans2'nin ic zemini aracin merkezi hizasinda,
-- arka kapilari merkezin 3.88 m gerisinde. Uzunluklar metre, acilar radyan.
--
-- Koordinata yurutme cagrisinin parametreleri kesin bilinmedigi icin saglikcilar, ambulansin
-- arkasina konan gorunmez bir nesneye yurutulur (varliga yurutme cagrisi bu oyunda calisiyor).

return function(K: any): any
    local nat, exists, alive, dead, pos, gap = K.nat, K.exists, K.alive, K.dead, K.pos, K.gap
    local vehicle_of, Task, Props, Motion = K.vehicle_of, K.Task, K.Props, K.Motion
    local M: { [string]: any } = { slides = {}, beds = {}, reserve = K.reserve }

    local COT, MARK = { "prop_am_gurney_01a" }, { "prop_am_com_bag_firstaid_01a", "prop_am_defibrillator_01a" }
    local DOORS = { 1, 3 } -- bu oyunda 1 sol arka, 3 sag arka
    local BED = 0.90 -- sedyenin tabanindan yatagin ustune
    local BODY = -0.17 -- yatan kisinin merkezi, sedyenin ortasina gore
    local ARM = 1.35 -- iten kisiyle sedyenin ortasi arasi
    local BAY, OUT, FLOOR, ROAD = -2.6, -5.3, 0.02, -0.92 -- aractaki yer, arkasi, ic zemin, yol
    local PI = math.pi

    local function key_of(name: string): number
        local h = vise.joaat(name)
        return if h < 0 then h + 4294967296 else h
    end
    local HANDS = "ambient@scenarios@stand@table@baggingpills@male_a@average@zip_bag@base" -- iki el bel hizasinda
    local PUSH = { { HANDS, "base", free = true, filter = key_of("bonemask_upperonly") } }
    local LIFT = { { HANDS, "base" } }
    local TREAT = { { "gameplay@interaction_ped@revive@buddy", "revive", once = true }, { HANDS, "base" } }
    local LIE = {
        { "ambient@scenarios@lying@beachchair@flat@sunbathe@faceup@male_a@average@base", "base" },
        { "ambient@scenarios@beachchair_noarms@lying@sunbathe@male_a@average@base", "base" },
    }

    local function offset(h: any, x: number, y: number, z: number): (number?, number, number)
        local ox, oy, oz = nat("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", h, x, y, z)
        if type(ox) ~= "number" then
            return nil, 0, 0
        end
        return ox, oy, oz
    end
    local function facing(h: any): number
        local ax, ay = offset(h, 0, 0, 0)
        local bx, by = offset(h, 0, 1, 0)
        return if ax == nil or bx == nil then 0 else Motion.bearing(ax, ay, bx, by)
    end
    local function ground(x: number, y: number, z: number): number
        return K.ground_at(x, y, z) or z
    end

    local function freeze(h: any, on: boolean)
        nat("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, on)
    end
    local function ghost(h: any)
        nat("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
    end
    local function health(h: any, n: number)
        nat("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", h, n, "0x0000000000000000", "0x0000000000000000", false, false)
    end
    local function show(h: any, on: boolean)
        nat("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, on)
    end
    local function put(h: any, x: number, y: number, z: number, hd: number)
        nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", h, x, y, z, false, false, false, 0.0)
        nat("ENTITY::SET_ENTITY_HEADING", "h,f32->", h, hd)
    end
    local function pin(h: any, to: any, x: number, y: number, z: number, yaw: number)
        ghost(h)
        freeze(h, false)
        nat("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", h, to, -1, x, y, z, 0.0, 0.0, yaw, false, false, false, false, 2)
    end
    -- Kisiyi to'nun ustune yatirir ve orada tutar. Yatma klibi her zaman tutmuyor: o zaman kisi ayakta
    -- kaliyordu. Bas ve ayak kemikleri olculur; govde dik duruyorsa 90 derece devrilir (flat), klip
    -- oturunca duz baglanir. Boylece hangi klip oynarsa oynasin kisi yatar.
    local HEAD, FOOT = "SKEL_Head", "SKEL_L_Foot"
    local function bone(h: any, name: string): (number?, number, number)
        local i = nat("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", h, key_of(name))
        if type(i) ~= "number" or i < 0 then
            return nil, 0, 0
        end
        local x, y, z = nat("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", h, i)
        if type(x) ~= "number" then
            return nil, 0, 0
        end
        return x, y, z
    end
    -- Govdenin ortasinin su an olmasi gereken yer (b.to'ya gore, yuzeyde).
    local function spot(b: any): (number, number, number)
        local x, y, z = 0, b.y, b.z
        if b.k < 1 then -- yerden sedyeye: once yukselir, sonra uzerine kayar
            local e, up, a = b.k * b.k * (3 - 2 * b.k), math.min(1, b.k * 1.7), b.from
            x, y, z = a[1] * (1 - e), a[2] + (b.y - a[2]) * e, a[3] + (b.z - a[3]) * up
        end
        return x, y, z
    end
    -- Baglama noktasi ile govdenin ortasi arasi; durusa gore degisir. Olculdukce ogrenilir.
    local FIX = { flat = { 0, -0.9, 0.14 }, clip = { 0, BODY, 0 } }
    local function stick(b: any)
        local x, y, z = spot(b)
        local f, c = FIX[if b.flat then "flat" else "clip"], math.cos(b.yaw)
        local pitch = if b.flat then b.sign * PI / 2 else 0.0
        x, y, z = x + f[1] * c, y + f[2] * c, z + f[3]
        nat("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", b.h, b.to, -1, x, y, z, pitch, 0.0, b.yaw, false, false, false, false, 2)
    end
    local function lay(u: any, h: any, to: any, y: number, z: number, yaw: number, from: any, secs: number)
        ghost(h)
        freeze(h, false)
        local old = u.bed
        u.bed = {
            u = u, h = h, to = to, y = y, z = z, yaw = yaw, from = from, secs = secs, k = if from ~= nil then 0 else 1, since = K.now(), born = K.now(),
            flat = old == nil or old.flat, sign = if old ~= nil then old.sign else 1, flips = 0, fixes = 0,
        }
        M.beds[u] = u.bed
        stick(u.bed)
    end
    -- Govdenin ortasi (bas ile ayagin arasi) sedyenin ortasina gelsin: baglama noktasi durusa gore
    -- degistigi icin (devrik govde 90 cm disari tasiyordu) sapma olculup geri alinir. Ortadaysa true.
    local function centre(b: any, mx: number, my: number, mz: number): boolean
        local ox, oy, oz = offset(b.to, 0, 0, 0)
        -- Klip kendi yerinde dogru duruyor; otururken olcmek bedeni sedyenin icine indiriyordu.
        if ox == nil or not b.flat or b.fixes >= 3 or (b.k > 0 and b.k < 1) then
            return true
        end
        local wx, wy, wz = spot(b)
        wz += 0.10
        local e, far = {}, 0
        for i, want in ipairs({ wx, wy, wz }) do
            local ax, ay, az = offset(b.to, if i == 1 then 1 else 0, if i == 2 then 1 else 0, if i == 3 then 1 else 0)
            e[i] = (mx - ox) * (ax - ox) + (my - oy) * (ay - oy) + (mz - oz) * (az - oz) - want
            if i == 3 then -- yukseklik bas ve ayaktan olculemez, sabit kalir
                e[i] = 0
            end
            far = math.max(far, math.abs(e[i]))
        end
        if far < 0.07 then
            return true
        elseif far > 2.5 then -- olcum bozuk
            return false
        end
        vise.log(string.format("quetra_fr: yatis ortalandi: yana %.2f, boyuna %.2f, yukari %.2f, %s", e[1], e[2], e[3], if b.flat then "govde" else "klip"))
        local key, c = if b.flat then "flat" else "clip", math.cos(b.yaw)
        local f = FIX[key]
        FIX[key] = { math.clamp(f[1] - e[1] * c, -1.5, 1.5), math.clamp(f[2] - e[2] * c, -1.5, 1.5), math.clamp(f[3] - e[3], -1.5, 1.5) }
        b.fixes, b.since = b.fixes + 1, K.now()
        stick(b)
        return far < 0.2
    end
    local function watch(b: any)
        local now = K.now()
        if b.k < 1 and not b.hold then
            b.k = math.clamp((now - b.born) / b.secs, 0, 1)
            stick(b)
        end
        if b.locked or now - b.since < 0.15 then
            return
        end
        local hx, hy, hz = bone(b.h, HEAD)
        local fx, fy, fz = bone(b.h, FOOT)
        local dx, dy, dz = (hx or 0) - (fx or 0), hy - fy, hz - fz
        local len = math.sqrt(dx * dx + dy * dy + dz * dz)
        -- duz mu: boylu boyunca ve bas, sedyenin bas tarafina bakiyor
        local ox, oy = offset(b.to, 0, 0, 0)
        local ux, uy = offset(b.to, 0, -math.cos(b.yaw), 0)
        b.len, b.rise = len, if len > 0.01 then math.abs(dz) / len else 1
        b.line = if ox ~= nil and ux ~= nil and len > 0.01 then (dx * (ux - ox) + dy * (uy - oy)) / len else 0
        b.good = if hx ~= nil and fx ~= nil and len > 1.3 and len < 2.4 and b.line > 0.9 then b.good or now else nil
        if hx == nil or fx == nil or len < 0.7 or len > 2.4 then -- olculemiyor: klibin oturma suresi kadar devrik kalir
            if now - b.born > 1.2 then
                b.flat, b.locked = false, true
                stick(b)
                vise.log("quetra_fr: yatis olculemedi")
            end
        elseif math.abs(dz) > len * 0.75 then
            b.flat, b.since, b.flips = not b.flat, now, b.flips + 1
            if b.flips <= 3 then
                vise.log("quetra_fr: yatis " .. (if b.flat then "govde devrildi" else "klip oturdu"))
            elseif b.flips > 8 then -- klip bir gelip bir gidiyor: klipsiz, devrik yatar
                Motion.stop(b.h)
                b.flat, b.locked = true, true
            end
            stick(b)
        elseif b.flat and not b.turned then
            -- bas, sedyenin bas tarafinda mi?
            if len > 1.3 and math.abs(b.line) > 0.9 then
                b.turned = true
                if b.line < 0 then
                    b.sign, b.since = -b.sign, now
                    stick(b)
                end
            end
        end
        if b.good ~= nil and b.since ~= now and not centre(b, (hx + fx) / 2, (hy + fy) / 2, (hz + fz) / 2) then
            b.good = nil
        end
    end
    -- Oldugu yerde sabit birakir.
    local function unpin(h: any)
        local hd = facing(h)
        local x, y, z = pos(h)
        nat("ENTITY::DETACH_ENTITY", "h,b,b->", h, false, false)
        freeze(h, true)
        if x ~= nil then
            put(h, x, y, z, hd)
        end
    end

    -- h'yi noktalardan sirayla gecirir: { x, y, z, yon, saniye }. Her karede ilerler.
    local function slide(u: any, h: any, path: { any }, done: () -> ())
        local x, y, z = pos(h)
        if x ~= nil then
            table.insert(M.slides, { u = u, h = h, path = path, i = 1, from = { x, y, z, facing(h) }, since = K.now(), done = done })
        end
    end
    local function sliding(u: any): boolean
        for _, s in ipairs(M.slides) do
            if s.u == u then
                return true
            end
        end
        return false
    end
    function M.frame()
        for u, b in pairs(M.beds) do
            if u.gone or not exists(b.h) or not exists(b.to) then
                M.beds[u] = nil
            else
                watch(b)
            end
        end
        for i = #M.slides, 1, -1 do
            local s = M.slides[i]
            local to = if s ~= nil then s.path[s.i] else nil
            if to == nil or s.u.gone or not exists(s.h) then
                table.remove(M.slides, i)
            else
                local k = math.clamp((K.now() - s.since) / to[5], 0, 1)
                local e, a = k * k * (3 - 2 * k), s.from
                local turn = (to[4] - a[4] + PI) % (2 * PI) - PI
                put(s.h, a[1] + (to[1] - a[1]) * e, a[2] + (to[2] - a[2]) * e, a[3] + (to[3] - a[3]) * e, a[4] + turn * e)
                if k >= 1 then
                    s.from, s.i, s.since = to, s.i + 1, K.now()
                    if s.path[s.i] == nil then
                        table.remove(M.slides, i)
                        s.done()
                    end
                end
            end
        end
    end

    local function doors(u: any, open: boolean)
        for _, d in ipairs(DOORS) do
            if open then
                nat("VEHICLE::SET_VEHICLE_DOOR_OPEN", "h,i32,b,b->", u.veh, d, false, false)
            else
                nat("VEHICLE::SET_VEHICLE_DOOR_SHUT", "h,i32,b->", u.veh, d, false)
            end
        end
    end

    local function set(u: any, stage: string)
        u.stage, u.since, u.act = stage, K.now(), 0
        vise.log("quetra_fr: ambulans " .. stage)
    end
    local function both(u: any, fn: (any) -> ())
        for _, p in ipairs({ u.lead, u.aide }) do
            if alive(p) then
                fn(p)
            end
        end
    end
    -- Yurume cok uzadiysa (duvar, cit, kopru) kisi hedefin yanina alinir.
    local function hop(ped: any, x: number, y: number, z: number, hd: number)
        put(ped, x, y, ground(x, y, z) + 1.0, hd)
    end

    local function make(u: any, what: string, names: { string }, y: number, done: (any) -> ())
        local x, by, z = offset(u.veh, 0, y, 0)
        local model = Props.model(names)
        if x == nil or model == nil then
            if model == nil then
                vise.log("quetra_fr: ambulans modeli yok: " .. names[1])
            end
            u[what .. "_job"] = false
            return
        end
        u[what .. "_n"] = (u[what .. "_n"] or 0) + 1
        u[what .. "_job"] = Props.make(model, x, by, z, function(h)
            u[what .. "_job"], u[what] = false, h
            ghost(h)
            done(h)
        end)
    end
    -- Sedye arac durunca iceride hazir olur; arkadaki gorunmez hedef yurumek icindir.
    local function stock(u: any)
        for _, what in ipairs({ "cot", "mark" }) do
            local job = u[what .. "_job"]
            if u[what] ~= nil and not exists(u[what]) then
                u[what] = nil
            end
            local waiting = job ~= nil and job ~= false and table.find(Props.jobs, job) ~= nil
            if u[what] == nil and not waiting and (u[what .. "_n"] or 0) < 3 and not u.loaded then
                if what == "cot" then
                    make(u, what, COT, BAY, function(h)
                        pin(h, u.veh, 0, BAY, FLOOR, PI)
                    end)
                else
                    make(u, what, MARK, OUT - ARM, function(h)
                        show(h, false)
                        freeze(h, true)
                        local x, y, z = offset(u.veh, 0, OUT - ARM, ROAD)
                        if x ~= nil then
                            put(h, x, y, ground(x, y, z) + 0.1, 0)
                        end
                    end)
                end
            end
        end
    end

    local function push(u: any)
        if not exists(u.cot) then
            return
        end
        -- sedye once itenin onune kayar, sonra baglanir: yerinden ziplamasin
        local x, y, z = offset(u.lead, 0, ARM, -1.0)
        unpin(u.cot)
        slide(u, u.cot, { { x, y, z, facing(u.lead) + PI, 0.6 } }, function()
            if exists(u.lead) then
                pin(u.cot, u.lead, 0, ARM, -1.0, PI)
                Motion.play(u.lead, PUSH)
            end
        end)
    end
    local function to_mark(u: any)
        if exists(u.mark) then
            Task.go_to(u.lead, u.mark, 0.7, if u.stage == "back" then 1.0 else 2.0)
            if alive(u.aide) then
                Task.go_to(u.aide, u.mark, 1.8, if u.stage == "back" then 1.2 else 2.0)
            end
        end
    end
    -- Basdaki saglikci ambulansin arkasina vardi mi? Uzarsa oraya alinir.
    local function at_mark(u: any, limit: number): boolean
        local age = K.now() - u.since
        if exists(u.mark) and gap(u.lead, u.mark) < 1.9 then
            return true
        elseif age > limit then
            local x, y, z = offset(u.veh, 0, OUT - ARM, ROAD)
            if x ~= nil then
                hop(u.lead, x, y, z, facing(u.veh))
            end
            return true
        end
        return false
    end

    -- Yaralisi alinamayan ya da bulunamayan ekip: sedyeyi (varsa) geri koyup gider.
    local function skip(u: any, why: string)
        vise.log("quetra_fr: ambulans yaraliyi alamadi: " .. why)
        set(u, "back")
    end

    local function tell(u: any, ok: boolean)
        if not u.told and u.done ~= nil then
            u.told = true
            u.done(u, ok)
        end
    end
    local function board(u: any)
        both(u, function(p)
            Motion.stop(p)
        end)
        doors(u, false)
        Props.drop(u.mark)
        u.mark = nil
        set(u, "board")
    end

    local STAGE: { [string]: (any, number) -> () } = {}

    function STAGE.drive(u: any, age: number)
        local p = u.goal_ent
        if not exists(p) or p == K.P.ped then
            p = nil
            if K.now() >= (u.look or 0) then
                u.look = K.now() + 3
                p = K.find()
            end
            if p ~= nil then
                K.reserve(p)
                u.goal_ent = p
            end
        end
        local x, y, z = pos(p)
        if x == nil then
            x, y, z = u.gx, u.gy, u.gz
        else
            u.gx, u.gy, u.gz = x, y, z
        end
        local vx, vy, vz = pos(u.veh)
        if vx == nil then
            return
        end
        local d, level = math.sqrt((vx - x) ^ 2 + (vy - y) ^ 2), math.abs(vz - z) < 4.5
        -- Yaralinin yanindaki seritte durulacak yer; yarali yer degistirdiyse yeniden bulunur.
        local L = u.lane
        if L ~= nil and (L.px - x) ^ 2 + (L.py - y) ^ 2 > 64 then
            L = K.lane(x, y, z, 36)
            u.lane = L
        end
        local tx, ty, tz, left, past = x, y, z, d, false
        if L ~= nil then
            tx, ty, tz = L.x, L.y, L.z
            left = math.sqrt((vx - tx) ^ 2 + (vy - ty) ^ 2)
            past = left < 16 and (vx - tx) * L.dx + (vy - ty) * L.dy > 0
        end
        -- Yarali tam onundeyse ustune surmez.
        local ahead = false
        local fx, fy = offset(u.veh, 0, 1, 0)
        if fx ~= nil and level and p ~= nil then
            fx, fy = fx - vx, fy - vy
            local front = (x - vx) * fx + (y - vy) * fy
            ahead = front > 0 and front < 12 and math.abs((x - vx) * fy - (y - vy) * fx) < 2.4
        end
        if left < (u.best or math.huge) - 2 then
            u.best, u.best_at = left, K.now()
        end
        u.slow = if level and d < (if u.moved then 45 else 20) and age > 4 and K.speed(u.veh) < 1 then (u.slow or 0) + 0.2 else 0
        local stuck = age > (if u.moved then 20 else 28) or K.now() - (u.best_at or u.since) > (if u.moved then 7 else 11)
        if (level and (ahead or past or u.slow > 2.5 or left < (if L ~= nil then 3.5 else 13))) or (u.moved and stuck) then
            vise.log(string.format("quetra_fr: ambulans durdu, yaraliya %.0f m%s", d, if L ~= nil then "" else ", serit yok"))
            Task.brake(u.driver, u.veh, 90000)
            if p == nil then
                K.note("Yakında yaralı yok, ambulans geri dönüyor", "Sağlık ekibi", "radio")
                tell(u, false)
                K.leave(u)
                return
            end
            u.lead = if alive(u.mate) then u.mate else u.driver
            u.aide = if u.lead ~= u.driver then u.driver else nil
            set(u, "out")
        elseif stuck then
            -- Oyuncunun gozu onunde yer degistirmesin: once kadrajdan cikmasi beklenir.
            u.wait = u.wait or K.now()
            if K.closer(u, x, y, z, K.now() - u.wait > 14) then
                vise.log("quetra_fr: ambulans yolda takildi, yakina alindi")
                u.moved = true
                u.since, u.act, u.best, u.best_at = K.now(), 0, nil, nil
            end
        else
            -- yaklastikca yavaslar
            local pace = if L == nil or left > 34 then 17.0 elseif left > 15 then 10.0 else 5.5
            if K.now() >= u.act or pace ~= u.pace then
                u.act, u.pace = K.now() + 1.5, pace
                Task.drive_to(u.driver, u.veh, tx, ty, tz, pace, K.WILD, if L ~= nil then 2.0 else 7.0)
            end
        end
    end

    -- Iki saglikci iner, arkaya yurur.
    function STAGE.out(u: any, age: number)
        stock(u)
        if K.now() >= u.act and age > 0.8 then
            u.act = K.now() + 2.5
            local seated = false
            both(u, function(p)
                if vehicle_of(p) ~= nil then
                    seated = true
                    if age > 7 then -- kapinin onu kapali, inemiyor: aracin arkasina alinir
                        local x, y, z = offset(u.veh, if p == u.lead then 0.5 else -0.7, OUT - ARM, ROAD)
                        if x ~= nil then
                            vise.log("quetra_fr: ambulans saglikci inemedi, arkaya alindi")
                            nat("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", p, false, false)
                            hop(p, x, y, z, facing(u.veh))
                        end
                    else
                        Task.leave_car(p)
                    end
                end
            end)
            if not seated then
                to_mark(u)
            end
        end
        if vehicle_of(u.lead) == nil and (vehicle_of(u.aide) == nil or age > 12) and at_mark(u, 14) then
            set(u, "open")
            Motion.turn(u.lead, facing(u.veh))
            doors(u, true)
        elseif age > 20 then
            tell(u, false)
            board(u)
        end
    end

    function STAGE.open(u: any, age: number)
        if age < 1.2 or (not exists(u.cot) and age < 5) then
            stock(u)
            return
        end
        set(u, "pull")
        if exists(u.cot) then
            local h = facing(u.veh) + PI
            local ax, ay, az = offset(u.veh, 0, OUT, FLOOR)
            Motion.play(u.lead, LIFT)
            unpin(u.cot)
            slide(u, u.cot, { { ax, ay, az, h, 1.6 }, { ax, ay, ground(ax, ay, az + ROAD - FLOOR), h, 0.6 } }, function() end)
        end
    end

    function STAGE.pull(u: any)
        if not sliding(u) then
            set(u, "go")
            push(u)
        end
    end

    function STAGE.go(u: any, age: number)
        local p = u.goal_ent
        if not exists(p) then
            skip(u, "kayip")
            return
        elseif sliding(u) then
            return
        end
        local d, near = gap(u.lead, p), gap(u.aide, p) < 2.6 or not alive(u.aide)
        local limit = 14 + (u.far or d)
        u.far = u.far or math.min(d, 60)
        if (d < 2.9 and near) or (d < 2.9 and age > 10) or age > limit then
            local x, y, z = pos(p)
            if d > 6 then
                hop(u.lead, x - 1.6, y - 1.6, z, Motion.bearing(x - 1.6, y - 1.6, x, y))
            end
            if alive(u.aide) and gap(u.aide, p) > 6 then
                hop(u.aide, x + 0.8, y + 0.6, z, Motion.bearing(x + 0.8, y + 0.6, x, y))
            end
            set(u, "treat")
            K.take(u, p)
            if exists(u.cot) then
                unpin(u.cot)
            end
            Motion.stop(u.lead)
            both(u, function(m)
                Task.stand(m, 20000)
                Motion.face(m, p)
            end)
            K.say("Sağlık ekibi", "Yaralıyla ilgileniyoruz, buradan sonrası bizde.")
        elseif K.now() >= u.act then
            u.act = K.now() + 3
            Task.go_to(u.lead, p, 2.2, 1.0)
            if alive(u.aide) then
                Task.go_to(u.aide, p, 1.1, 2.0)
            end
        end
    end

    -- Yaraliyi "yarali" durumundan cikarir. Bu durumdayken oyunun kivranma durusu her klibi bastiriyor.
    local function heal(p: any)
        nat("PED::DISABLE_PED_INJURED_ON_GROUND_BEHAVIOUR", "h->", p)
        nat("PED::SET_PED_CAN_BE_INCAPACITATED", "h,b->", p, false)
        nat("PED::REVIVE_INJURED_PED", "h->", p)
        nat("PED::_REVIVE_DYING_PED", "h->", p)
        nat("PED::_REMOVE_KNOCKED_OUT_STATE", "h->", p)
        nat("PED::_RESET_PED_INJURY_STATE", "h->", p)
        local full = nat("PED::GET_PED_MAX_HEALTH", "h->i32", p)
        health(p, if type(full) == "number" and full > 0 and full < 100000 then full else 200)
    end
    -- Oyuncunun ilk yardimi: part, canin ne kadari geri gelsin (0..1)
    function M.aid(p: any, part: number)
        if dead(p) then
            nat("PED::RESURRECT_PED", "h->", p)
        end
        heal(p)
        if part < 1 then
            local full = nat("PED::GET_PED_MAX_HEALTH", "h->i32", p)
            health(p, math.floor((if type(full) == "number" and full > 0 and full < 100000 then full else 200) * part))
        end
        Task.clear(p)
    end
    local function settle(p: any)
        nat("PED::SET_PED_CAN_RAGDOLL", "h,b->", p, false)
        nat("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", p, true)
        Task.block(p, true)
        Motion.play(p, LIE)
    end
    -- Yerde, sirtustu duzeltilir. Beden duz degilse adim adim daha guclu yol denenir. Bitince true.
    local TRY = { 1.6, 1.6, 2.2 }
    local function straighten(u: any, p: any): boolean
        local now = K.now()
        if u.try == nil then
            u.try, u.try_at, u.lifted = 1, now, true
            if dead(p) then
                nat("PED::RESURRECT_PED", "h->", p)
            else
                heal(p)
            end
            Task.clear(p)
            settle(p)
            local px, py, pz = pos(p)
            if exists(u.cot) then
                local cx, cy, cz = pos(u.cot)
                local h, dx, dy = facing(u.cot), px - cx, py - cy
                local c, s = math.cos(h), math.sin(h)
                lay(u, p, u.cot, 0, BED, 0, { dx * c + dy * s, dy * c - dx * s, ground(px, py, pz) + 0.05 - cz }, 1.5)
                u.bed.hold = true
            else
                ghost(p)
                freeze(p, true)
                put(p, px, py, ground(px, py, pz) + 0.05, facing(p))
            end
            return false
        end
        local bed = u.bed
        if bed == nil then
            return now - u.try_at > 1.5
        elseif bed.good ~= nil and now - bed.good > 0.35 then
            return true
        elseif u.waiting then -- son yol: oldurulup canlandirilir (olenlerde sorunsuz calisiyor)
            if dead(p) then
                u.waiting = nil
                nat("PED::RESURRECT_PED", "h->", p)
                Task.clear(p)
                settle(p)
            elseif now - u.try_at > 0.8 then
                u.waiting = nil
                heal(p)
                settle(p)
            end
        elseif bed.good == nil and now - u.try_at > TRY[u.try] then
            vise.log(string.format("quetra_fr: yatis denemesi %d tutmadi: boy %.2f, hiza %.2f, dik %.2f, klip %s, durum %s", u.try, bed.len or -1, bed.line or -1, bed.rise or -1, tostring(Motion.active(p)), tostring(K.state(p))))
            if u.try >= #TRY then
                return true
            end
            u.try, u.try_at = u.try + 1, now
            if u.try == 2 then
                heal(p)
                nat("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", p, false, false)
                settle(p)
            else
                u.waiting = true
                Motion.stop(p)
                nat("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", p, false)
                health(p, 0)
            end
        end
        return false
    end

    function STAGE.treat(u: any, age: number)
        local p = u.patient
        if not exists(p) then
            skip(u, "kayip")
            return
        end
        if vehicle_of(p) ~= nil then
            if age > 9 then
                skip(u, "aractan cikmadi")
            elseif not dead(p) and K.now() >= u.act then
                u.act = K.now() + 3
                Task.leave_car(p)
            end
            return
        end
        if age > 0.9 and not u.treated then
            u.treated = true
            Motion.load(LIE)
            Motion.play(if alive(u.aide) then u.aide else u.lead, TREAT, 4.6)
        end
        if age > 1.8 and straighten(u, p) and age > 5.2 then
            vise.log("quetra_fr: yarali duz yatiyor: " .. (if u.bed ~= nil and u.bed.good ~= nil then "evet, deneme " .. u.try else "olculemedi"))
            set(u, "lift")
        end
    end

    function STAGE.lift(u: any, age: number)
        if not exists(u.patient) then
            skip(u, "kayip")
            return
        end
        if not u.laid then
            u.laid = true
            both(u, function(m)
                Motion.play(m, LIFT)
            end)
            if u.bed ~= nil then
                u.bed.hold, u.bed.born = nil, K.now()
            end
        elseif age > 2 and (u.bed == nil or u.bed.k >= 1) then
            both(u, function(m)
                Motion.stop(m)
            end)
            set(u, "back")
        end
    end

    function STAGE.back(u: any, age: number)
        if not u.pushed then
            u.pushed = true
            push(u)
        end
        if sliding(u) then
            return
        end
        if K.now() >= u.act then
            u.act = K.now() + 3
            to_mark(u)
        end
        if at_mark(u, 14 + (u.far or 20)) then
            set(u, "load")
            Motion.turn(u.lead, facing(u.veh))
            local h = facing(u.veh) + PI
            local ax, ay, az = offset(u.veh, 0, OUT, FLOOR)
            local bx, by, bz = offset(u.veh, 0, BAY, FLOOR)
            if exists(u.cot) then
                unpin(u.cot)
                slide(u, u.cot, { { ax, ay, ground(ax, ay, az + ROAD - FLOOR), h, 0.9 }, { ax, ay, az, h, 0.7 }, { bx, by, bz, h, 1.6 } }, function()
                    pin(u.cot, u.veh, 0, BAY, FLOOR, PI)
                end)
            elseif u.lifted and exists(u.patient) then
                lay(u, u.patient, u.veh, BAY, FLOOR + BED, PI, nil, 0)
            end
        end
    end

    function STAGE.load(u: any, age: number)
        if age > 1 and not sliding(u) then
            u.loaded = u.lifted == true
            tell(u, u.loaded)
            board(u)
        end
    end

    function STAGE.board(u: any, age: number)
        local out = false
        for _, s in ipairs({ { u.driver, -1 }, { u.mate, 0 } }) do
            local p = s[1]
            if alive(p) and vehicle_of(p) ~= u.veh then
                out = true
                if age > 11 then
                    Task.put_in(p, u.veh, s[2])
                elseif K.now() >= u.act then
                    Task.enter(p, u.veh, s[2])
                end
            end
        end
        if K.now() >= u.act then
            u.act = K.now() + 5
        end
        if not out or age > 14 then
            K.leave(u)
        end
    end

    -- Ekip birimleri dongusunden cagrilir.
    function M.tick(u: any)
        -- ayakta duran yarali ekip gelene kadar yerinde bekler
        if (u.stage == nil or u.stage == "drive" or u.stage == "out" or u.stage == "open" or u.stage == "pull" or u.stage == "go") and K.now() >= (u.calm or 0) then
            u.calm = K.now() + 5
            K.hold(u.goal_ent)
        end
        if u.stage ~= nil and u.stage ~= "drive" and not alive(u.lead) then
            if not alive(u.aide) then
                K.leave(u)
                return
            end
            u.lead, u.aide = u.aide, nil
            if u.stage == "go" or u.stage == "back" then
                push(u)
            end
        end
        STAGE[u.stage or "drive"](u, K.now() - u.since)
    end

    -- Birim birakilirken: sedye ve hedef silinir. Sedyeye alinan kisi ortada ayaga kalkmasin diye
    -- o da silinir; henuz alinmamis yarali oldugu yerde oyuna birakilir.
    function M.drop(u: any)
        for i = #M.slides, 1, -1 do
            if M.slides[i].u == u then
                table.remove(M.slides, i)
            end
        end
        for _, what in ipairs({ "cot", "mark" }) do
            local job = u[what .. "_job"]
            if job then
                job.cancelled = true
            end
        end
        both(u, Motion.stop)
        local p = u.patient
        u.patient = nil
        if exists(p) then
            Motion.stop(p)
            if u.lifted then
                nat("ENTITY::DETACH_ENTITY", "h,b,b->", p, false, false)
                K.delete(p)
            else
                K.release(p)
            end
        end
        Props.drop(u.cot)
        Props.drop(u.mark)
        u.cot, u.mark = nil, nil
        tell(u, false)
    end
    return M
end
