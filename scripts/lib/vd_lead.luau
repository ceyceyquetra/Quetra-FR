-- Quetra FR: tutuklu nakli, kolundan tutup goturme ve ekiplerin geri donusu
--
-- Nakil: kaplamali bir devriye araci supheliye en yakin seride iki memurla gelir. Memur inip
-- suphelinin yanina yurur, onu onune alip tutarak araca goturur ve arka koltuga bindirir. Yakinda
-- kelepceli biri daha varsa onu da ikinci memur ayni anda alir (en cok iki kisi).
-- Geri donus: isi biten memurlar geldikleri araca binip gider.

return function(K: any): any
    local nat, S, P, Sub, Task, Motion, Unit = K.nat, K.S, K.P, K.Sub, K.Task, K.Motion, K.Unit
    local M: { [string]: any } = { marked = {} }

    local CUFFED = "gameplay@locomotion@male_type@arrest@handcuffs@back@"
    local WALK = { { CUFFED .. "walk@stance_neutral", "move" }, Motion.BOUND[1], Motion.BOUND[2] }
    local IDLE = { { CUFFED .. "idle@stance_left", "idle" }, Motion.BOUND[1], Motion.BOUND[2] }
    -- memurun sag kolu one uzanir: eli suphelinin omzunda. Yurumesi kesilmesin diye yalniz kol oynar.
    local mask = vise.joaat("bonemask_armonly_r")
    local GRIP = { { Motion.RADAR[1][1], Motion.RADAR[1][2], free = true, filter = if mask < 0 then mask + 4294967296 else mask } }
    local AHEAD = { -0.01, 0.48 } -- supheli memurun onunde (sag, ileri; metre)

    local function flat(ax: number, ay: number, bx: number, by: number): number
        return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
    end
    local function stage(u: any, name: string, act: number?)
        u.stage, u.since, u.act = name, K.now(), act or 0
    end

    -- Kolundan tutma ---------------------------------------------------------------------------

    local function grab(s: any, w: any)
        Task.clear(s.ped)
        nat("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", s.ped, w, -1,
            AHEAD[1], AHEAD[2], 0.0, 0.0, 0.0, 0.0, false, false, false, false, 2)
        s.led, s.gait, s.gait_at = w, "walk", nil -- memur hemen yola cikar
        Motion.play(s.ped, WALK)
        Motion.play(w, GRIP)
        if not M.told then
            M.told = true
            vise.log("quetra_fr: supheli kolundan tutuldu, bagli: " .. tostring(nat("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", "h,h->b", s.ped, w)))
        end
    end
    -- Birakir. Sub.set ve Sub.finish de cagirir: supheli hicbir durumda memura bagli kalmaz.
    function M.let(s: any)
        local w = s.led
        if w == nil then
            return
        end
        s.led, s.gait = nil, nil
        if K.exists(s.ped) then
            nat("ENTITY::DETACH_ENTITY", "h,b,b->", s.ped, false, false)
            Motion.stop(s.ped)
        end
        if K.exists(w) then
            Motion.stop(w)
        end
    end
    -- Memur yururken supheli de yurur, durunca durur. Kisa duraksamalar yuruyusu kesmez.
    local function gait(s: any)
        local v = K.speed(s.led)
        local want = if v > 0.35 then "walk" elseif v < 0.15 then "idle" else s.gait
        if want ~= s.gait then
            s.gait_at = s.gait_at or K.now()
            if K.now() - s.gait_at > (if want == "walk" then 0.1 else 0.9) then
                s.gait, s.gait_at = want, nil
                Motion.play(s.ped, if want == "walk" then WALK else IDLE)
            end
        else
            s.gait_at = nil
        end
    end

    -- Yuruyen memur. Gorevi her seferinde bastan vermek adimi kesiyordu: bir kez verilir, ancak
    -- durup kaldiysa yenilenir. Ne kadar suredir durdugunu dondurur.
    local function standing(h: any, w: any, now: number): number
        if K.speed(w) > 0.2 then
            h.still = now
        end
        return now - (h.still or now)
    end

    -- Arka kapinin onu: arac, koltuk (1 sol arka, 2 sag arka)
    local function door(veh: any, slot: number): (number?, number, number)
        local x, y, z = nat("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", veh, if slot == 1 then -1.75 else 1.75, -0.9, 0.0)
        if type(x) ~= "number" then
            return K.pos(veh)
        end
        return x, y, z
    end
    -- Oyunda koordinata yuruten cagri ise yaramazsa siradaki denemede dogrudan araca yurur.
    local function walk_to_door(h: any, w: any, veh: any)
        h.walks = (h.walks or 0) + 1
        local x, y, z = door(veh, h.slot)
        if h.walks % 2 == 1 and x ~= nil then
            nat("TASK::TASK_GO_TO_COORD_ANY_MEANS", "h,v3,f32,h,b,u32,f32->", w, x, y, z, 1.0, string.rep("\0", 16), false, 0, -1.0)
        else
            Task.go_to(w, veh, 2.0, 1.0)
        end
    end

    -- Nakil ------------------------------------------------------------------------------------

    -- Aracin duracagi yer { x, y, z, yon } ve ayni seritte nereden baslayacagi.
    local function goal_for(x: number, y: number, z: number): (any, any)
        local L = Unit.lane(x, y, z, 60)
        if L ~= nil then
            return { L.x, L.y, L.z, math.atan2(-L.dx, L.dy) }, L.from
        end
        local nx, ny, nz, h = K.road_node(x, y, z)
        if nx ~= nil and flat(x, y, nx, ny) < 160 then
            return { nx, ny, nz, h }, nil
        end
        return nil, nil
    end
    local function place(veh: any, g: any)
        nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", veh, g[1], g[2], g[3] + 0.7, false, false, false, 0.0)
        nat("ENTITY::SET_ENTITY_HEADING", "h,f32->", veh, g[4])
        nat("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", veh, true, 0, true)
    end

    function M.call(s: any)
        K.say("Merkez", "Nakil aracı yolda, şüpheliyle bekle.")
        s.pickup = {} -- arac gelene kadar kaciyor sayilmasin
        local token = s.pickup
        local x, y, z = K.pos(s.ped)
        if x == nil then
            x, y, z = P.x, P.y, P.z
        end
        local goal, from = goal_for(x, y, z)
        local o: { [string]: any } = { car = Unit.sedan(), role = "transport", mate = true, near = 60, far = 140 }
        if from ~= nil then
            o.x, o.y, o.z, o.heading = from[1], from[2], from[3], from[4]
        end
        Unit.send(o, function(u)
            if s.result ~= nil or s.pickup ~= token then
                if u ~= nil then
                    u.sub = s
                end
            elseif u ~= nil then
                u.sub, u.goal, s.pickup = s, goal, u
            else -- cevrede hic yol yok: memur yaya gelip goturur
                s.pickup = nil
                K.note("Yakında yol yok, nakil memuru yürüyerek geliyor", "Nakil", "radio")
                Sub.hand_over(s, true)
            end
        end)
    end

    -- Kelepceli, kimsenin almadigi ikinci kisi. soon: su an kelepceleniyor
    local function another(u: any): (any, boolean)
        local best, best_d, soon = nil, 45, false
        for _, s in ipairs(S.subs) do
            if s.result == nil and s.pickup == nil then
                local d = K.gap(u.veh, s.ped)
                if (s.state == "cuffed" or s.state == "follow") and d < best_d then
                    best, best_d = s, d
                elseif s.state == "cuffing" and d < 45 then
                    soon = true
                end
            end
        end
        return best, soon
    end

    -- Memur yolda takildi (cit, duvar): gorunmuyorsa suphelinin yanina alinir.
    -- Uzun sure ulasamadiysa (kopru alti, duvar arkasi) gorunse de alinir; yoksa hic bitmez.
    local function near(u: any, w: any, s: any)
        u.stuck = (u.stuck or 0) + 1
        if u.stuck < 4 and nat("ENTITY::IS_ENTITY_ON_SCREEN", "h->b", w) == true then
            return
        end
        local x, y, z = K.pos(s.ped)
        if x ~= nil then
            local g = K.ground_at(x - P.fx * 1.3, y - P.fy * 1.3, z) or z
            nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", w, x - P.fx * 1.3, y - P.fy * 1.3, g + 1.0, false, false, false, 0.0)
        end
    end

    -- Arac duracagi yere varana kadar. true: vardi, memurlar inebilir.
    local function drive(u: any, s: any, now: number): boolean
        local x, y, z = K.pos(s.ped)
        local vx, vy = K.pos(u.veh)
        if x == nil or vx == nil then
            return false
        end
        local age = now - u.since
        u.goal = u.goal or goal_for(x, y, z) or { x, y, z, 0 }
        local g = u.goal
        local d, ds = flat(vx, vy, g[1], g[2]), flat(vx, vy, x, y)
        if d < (u.best or math.huge) - 2 then
            u.best, u.best_at = d, now
        end
        u.slow = if d < 45 and age > 5 and K.speed(u.veh) < 1 then (u.slow or 0) + 0.2 else 0
        local late = age > (if u.moved then 25 else 45) or now - (u.best_at or u.since) > (if u.moved then 9 else 14)
        if d < 8 or (u.slow > 2.5 and ds < 70) or (late and u.moved == 2) then
            Task.brake(u.driver, u.veh, 90000)
            K.siren(u.veh, true)
            return true
        elseif late then -- once ayni seritte daha yakina, olmazsa dogrudan duracagi yere
            u.moved = (u.moved or 0) + 1
            u.since, u.act, u.best, u.best_at = now, 0, nil, nil
            if u.moved == 1 then
                Unit.closer(u, x, y, z, true)
            else
                place(u.veh, g)
            end
            vise.log("quetra_fr: nakil araci takildi, yaklastirildi: " .. u.moved)
        elseif now >= u.act then
            u.act = now + 1.5
            Task.drive_to(u.driver, u.veh, g[1], g[2], g[3], if d < 35 then 8.0 else 19.0, K.WILD, 4.0)
        end
        return false
    end

    -- Her memur kendi isini yurutur: h = { w = memur, seat, s = suphelisi, slot = arka koltuk, stage }
    local JOB: { [string]: (any, any, any, any, number, number) -> () } = {}

    JOB.walk = function(u, h, s, w, age, now)
        if K.vehicle_of(w) ~= nil then
            if now >= h.act then
                h.act = now + 3
                Task.leave_car(w)
            end
        elseif K.gap(w, s.ped) < (if (h.stuck or 0) > 0 then 2.6 else 1.6) then
            Motion.face(w, s.ped)
            s.ride, s.seat, s.by_unit = u.veh, h.slot, true
            h.far = K.gap(w, u.veh)
            Sub.set(s, "boarding")
            K.say("Nakil memuru", "Bizde. Hadi, araca.")
            stage(h, "lead", now + 0.9)
        elseif age > 14 + (h.far or 20) * 0.7 then
            h.since, h.far = now - 8, 0
            near(h, w, s)
        else
            local run = K.gap(w, s.ped) > 9
            local still = standing(h, w, now)
            if now >= h.act and (h.run == nil or (h.run and not run) or still > 1.2) then
                h.act, h.run, h.still = now + 1, run, now
                Task.go_to(w, s.ped, 0.8, if run then 2.0 else 1.0)
            end
        end
    end

    JOB.lead = function(u, h, s, w, age, now)
        if s.led == nil then
            if now >= h.act then
                h.act, h.walks, h.still = 0, 0, now
                -- yakin taraftaki arka kapi, obur koltuk bossa
                local other = if h.slot == 2 then 1 else 2
                if not u.slots[other] and K.seat_free(u.veh, other) == true then
                    local x, y = K.pos(w)
                    local ax, ay = door(u.veh, h.slot)
                    local bx, by = door(u.veh, other)
                    if x ~= nil and ax ~= nil and bx ~= nil and flat(x, y, bx, by) < flat(x, y, ax, ay) then
                        u.slots[h.slot], u.slots[other] = nil, true
                        h.slot, s.seat = other, other
                    end
                end
                grab(s, w)
            end
            return
        end
        -- Onune arac cikarsa supheliyi birakmaz: tutarak bekler, yolu acilinca surdurur.
        local x, y = K.pos(w)
        local dx, dy, dz = door(u.veh, h.slot)
        local d = if x ~= nil and dx ~= nil then flat(x, y, dx, dy) else 99
        local still = standing(h, w, now)
        if d < 1.3 or (still > 1.5 and K.gap(w, u.veh) < 3.6) then
            M.let(s)
            stage(h, "load")
            return
        elseif age > 25 + (h.far or 20) * 1.6 and dx ~= nil then
            -- Hic gecemedi. Ikisi birlikte kapinin yanina alinir; once kimse bakmazken, en son yine de.
            if nat("ENTITY::IS_ENTITY_ON_SCREEN", "h->b", w) ~= true or age > 55 + (h.far or 20) * 1.6 then
                vise.log(string.format("quetra_fr: nakil yolu kapali, memur ve supheli kapiya alindi (%.0f m)", d))
                nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", w, dx, dy, (K.ground_at(dx, dy, dz) or dz - 0.5) + 1.0, false, false, false, 0.0)
                h.still = now - 5
                return
            end
        end
        if now >= h.act and (h.walks == 0 or still > 1.5) then
            h.act, h.still = now + 1, now
            walk_to_door(h, w, u.veh)
        end
        gait(s)
    end

    -- Arabaya bindiginde STEP.boarding fark eder ve Sub.aboard'u cagirir.
    JOB.load = function(u, h, s, w, age, now)
        if age > 20 then
            s.pickup, s.by_unit = nil, nil
            Sub.set(s, "cuffed")
            u.failed = true
            K.note("Nakil ekibi şüpheliyi bindiremedi, tekrar çağır")
        elseif now >= h.act then
            local other = if h.slot == 2 then 1 else 2
            if K.seat_free(s.ride, s.seat) ~= true and not (u.slots or {})[other] then
                u.slots[h.slot], u.slots[other] = nil, true
                h.slot, s.seat = other, other
            end
            if age > 11 then -- kapinin dibinde ama binemiyor
                h.act = now + 3
                Task.put_in(s.ped, s.ride, s.seat)
            else
                h.act = now + 11.2
                Motion.face(w, s.ped)
                Task.enter(s.ped, s.ride, s.seat)
            end
        end
    end

    local function take(u: any, h: any, s: any)
        h.s, s.pickup, h.stuck, h.far = s, u, 0, K.gap(u.veh, s.ped)
        h.slot = if u.slots[1] then 2 else 1
        u.slots[h.slot] = true
        h.run, h.still = nil, nil
        stage(h, "walk", K.now() + 0.5)
    end
    local function abandon(u: any, h: any)
        local s = h.s
        h.s = nil
        if s ~= nil and s.result == nil and s.pickup == u then
            M.let(s)
            s.pickup, s.by_unit = nil, nil
            if s.state == "boarding" then
                Sub.set(s, "cuffed")
            end
        end
    end
    -- Ekip araci kayboldu ya da soforu dustu: tuttuklari kisi bosta kalmasin.
    function M.lost(u: any)
        for _, h in ipairs(u.hands or {}) do
            abandon(u, h)
        end
        if u.sub ~= nil and u.sub.pickup == u then
            u.sub.pickup = nil
        end
    end

    function M.transport(u: any)
        local s, now = u.sub, K.now()
        if s == nil then
            return
        end
        if u.stage == nil then
            if s.result ~= nil or s.pickup ~= u then -- yoldayken vazgecildi
                stage(u, "back")
            elseif drive(u, s, now) then
                stage(u, "work")
                u.slots, u.hands = {}, {}
                if K.alive(u.mate) then
                    table.insert(u.hands, { w = u.mate, seat = 0 })
                end
                table.insert(u.hands, { w = u.driver, seat = -1 })
            end
            return
        end
        if u.stage == "work" then
            local busy, soon = 0, false
            for i = #u.hands, 1, -1 do
                local h = u.hands[i]
                if not K.alive(h.w) then
                    if h.s ~= nil then
                        u.slots[h.slot] = nil
                    end
                    abandon(u, h)
                    table.remove(u.hands, i)
                elseif h.s ~= nil and (h.s.result ~= nil or h.s.pickup ~= u) then -- bindi, oldu ya da vazgecildi
                    local aboard = h.s.result == "arrested"
                    M.let(h.s)
                    if not aboard then
                        u.slots[h.slot] = nil
                    end
                    h.s = nil
                end
            end
            for _, h in ipairs(u.hands) do
                if h.s == nil and not u.failed and not (u.slots[1] and u.slots[2]) then
                    local held = false -- ilk supheliyi obur memur aldiysa bu memur ikinciye gider
                    for _, o in ipairs(u.hands) do
                        held = held or o.s == s
                    end
                    if s.result == nil and s.pickup == u and not held then
                        take(u, h, s)
                    else
                        local more, wait = another(u)
                        soon = soon or wait
                        if more ~= nil then
                            take(u, h, more)
                        end
                    end
                end
                if h.s ~= nil then
                    busy += 1
                    JOB[h.stage](u, h, h.s, h.w, now - h.since, now)
                end
            end
            if busy > 0 then
                u.idle_at = nil
                return
            end
            u.idle_at = u.idle_at or now
            if u.failed or not soon or now - u.idle_at > 25 then
                stage(u, "back")
            end
            return
        end
        -- herkes yerine biner, arac gider
        local out = 0
        for _, m in ipairs({ { u.mate, 0 }, { u.driver, -1 } }) do
            if K.alive(m[1]) and K.vehicle_of(m[1]) ~= u.veh then
                out += 1
                if now >= u.act then
                    if now - u.since > 12 then
                        Task.put_in(m[1], u.veh, m[2])
                    else
                        Task.enter(m[1], u.veh, m[2])
                    end
                end
            end
        end
        if out == 0 then
            Unit.leave(u)
        elseif now - u.since > 40 then -- binemeyen kalir, arac onsuz gider
            vise.log("quetra_fr: nakil memuru araca binemedi, yaya gidiyor")
            local function inside(p: any): boolean
                return K.alive(p) and K.vehicle_of(p) == u.veh
            end
            if not inside(u.driver) and inside(u.mate) then -- direksiyona arkadasi gecer
                Task.put_in(u.mate, u.veh, -1)
                u.driver, u.mate = u.mate, u.driver
            end
            if u.mate ~= nil and not inside(u.mate) then
                if K.exists(u.mate) then
                    K.send_off(u.mate)
                end
                u.mate = nil
            end
            Unit.leave(u)
        elseif now >= u.act then
            u.act = now + 5
        end
    end

    -- Geri donus ---------------------------------------------------------------------------------

    -- Isi biten memur geldigi araca doner. Araci yoksa false: yuruyup gider.
    function M.go_back(o: any): boolean
        local u = o.unit
        if u == nil or u.gone or u.role ~= "empty" or not K.exists(u.veh) or K.gap(o.ped, u.veh) > 150 then
            return false
        end
        u.back = u.back or {}
        table.insert(u.back, { ped = o.ped, seat = o.seat or 0, since = K.now(), act = 0 })
        return true
    end

    -- Arabayla kacan var mi?
    local function runaway(u: any): any
        for _, s in ipairs(S.subs) do
            if s.state == "fleeing" and s.falling == nil and K.vehicle_of(s.ped) ~= nil and K.speed(s.ped) > 5 and K.gap(u.veh, s.ped) < 600 then
                return s
            end
        end
        return nil
    end
    -- Supheli yeniden arabayla kacti: inen memurlar kosarak aracina doner ve kovalar.
    local function recall(u: any, now: number)
        local prey = if now < (u.recall_at or 0) then nil else runaway(u)
        if prey == nil then
            return
        end
        u.recall_at, u.prey = now + 6, prey
        for i = #S.officers, 1, -1 do
            local o = S.officers[i]
            if o.unit == u and not o.partner and not o.off and K.alive(o.ped) and K.gap(o.ped, u.veh) < 120 then
                table.remove(S.officers, i)
                Task.block(o.ped, true)
                u.back = u.back or {}
                table.insert(u.back, { ped = o.ped, seat = o.seat or 0, since = now, act = 0 })
                u.again = true
            end
        end
    end

    -- Memurlari sahada olan arac bekler; hepsi binince gider.
    function M.empty(u: any)
        local now, waiting = K.now(), 0
        recall(u, now)
        for _, o in ipairs(S.officers) do
            waiting += if o.unit == u then 1 else 0
        end
        if u.back == nil then
            if waiting > 0 then
                u.since = now
            elseif now - u.since > 60 and K.dist_to(u.veh) > 40 or now - u.since > 150 then
                Unit.drop(u)
            end
            return
        end
        for i = #u.back, 1, -1 do
            local m = u.back[i]
            if not K.alive(m.ped) then
                table.remove(u.back, i)
                K.release(m.ped)
            elseif K.vehicle_of(m.ped) ~= u.veh then
                waiting += 1
                local age, d = now - m.since, K.gap(m.ped, u.veh)
                if m.act == 0 then
                    m.limit = if u.again then 5 + math.min(d, 80) * 0.35 else 14 + math.min(d, 80) * 0.8
                    Task.clear(m.ped)
                end
                if age > m.limit + 30 then -- hicbir yolla binemedi: yuruyup gider, arac onu beklemez
                    vise.log("quetra_fr: memur araca binemedi, yaya gidiyor")
                    table.remove(u.back, i)
                    waiting -= 1
                    K.send_off(m.ped)
                elseif now >= m.act then
                    m.act = now + (if d <= 9 then (if u.again then 5 else 8) elseif u.again then 1.5 else 3)
                    if age > m.limit then
                        Task.put_in(m.ped, u.veh, m.seat)
                    elseif d > 9 then
                        Task.go_to(m.ped, u.veh, 2.5, if u.again then 3.0 else 2.0)
                    else
                        Task.enter(m.ped, u.veh, m.seat)
                    end
                end
            elseif m.seat == -1 and now >= m.act then -- sofor arkadaslarini beklerken gorevsiz kalmasin
                m.act = now + 8
                Task.brake(m.ped, u.veh, 10000)
            end
        end
        if #u.back == 0 and waiting == 0 then
            Unit.drop(u)
        elseif waiting == 0 then
            local lead = 1
            for i, m in ipairs(u.back) do
                lead = if m.seat == -1 then i else lead
            end
            local d = table.remove(u.back, lead) :: any
            if d.seat ~= -1 then -- sofor dusmus: arkadasi direksiyona gecer
                Task.put_in(d.ped, u.veh, -1)
            end
            u.driver, u.mate, u.more = d.ped, nil, {}
            for _, m in ipairs(u.back) do
                if m.seat == 0 then
                    u.mate = m.ped
                else
                    table.insert(u.more, m.ped)
                end
            end
            u.back = nil
            if u.again then
                u.again = nil
                u.role, u.since, u.act, u.busy_at = "chase", now, 0, now
                K.siren(u.veh, true)
            else
                Unit.leave(u)
            end
        end
    end

    -- Geri gonderilecek destek var mi?
    function M.out(): boolean
        for _, o in ipairs(S.officers) do
            if not o.partner and not o.off then
                return true
            end
        end
        for _, u in ipairs(S.units) do
            if u.role == "chase" or u.role == "assist" then
                return true
            end
        end
        return false
    end
    -- Kod 4: sahadaki butun destek doner. Kac kisi / arac gonderildi?
    function M.dismiss(): number
        local n = 0
        for _, o in ipairs(S.officers) do
            if not o.partner and not o.off then
                o.off, o.act = true, 0
                n += 1
            end
        end
        for _, u in ipairs(S.units) do
            u.again = nil
            if u.role == "chase" or u.role == "assist" then
                Unit.leave(u)
                n += 1
            end
        end
        return n
    end

    -- Ihbar nasil biterse bitsin destek birkac saniye sonra doner; ortada saldirgan ya da kacan varsa bekler.
    function M.send_home()
        if S.send_home == nil or K.now() < S.send_home then
            return
        end
        for _, s in ipairs(S.subs) do
            if s.state == "hostile" or s.state == "fleeing" then
                return
            end
        end
        S.send_home = nil
        if M.dismiss() > 0 then
            K.note("Destek ekipleri araçlarına dönüyor", "Destek", "radio")
        end
    end

    -- Haritada mavi nokta: gelen araclar ve yaya memurlar ----------------------------------------

    function M.marks(clear: boolean?)
        local want: { [any]: any } = {}
        if not clear then
            for _, u in ipairs(S.units) do
                if u.role ~= "empty" and u.role ~= "leave" and u.role ~= "medic" and u.role ~= "service" then
                    want[u] = u.veh
                end
            end
            for _, o in ipairs(S.officers) do
                if not o.partner and K.vehicle_of(o.ped) == nil then
                    want[o] = o.ped
                end
            end
        end
        for key, mark in pairs(table.clone(M.marked)) do
            if want[key] == nil then
                K.Map.drop(mark)
                M.marked[key] = nil
            end
        end
        for key, ent in pairs(want) do
            if M.marked[key] == nil then
                M.marked[key] = K.Map.add(ent, "mavi")
            end
        end
    end
    return M
end
