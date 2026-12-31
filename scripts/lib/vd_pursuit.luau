-- Quetra FR: arac kovalamacasi
--
-- Takip edilen arac hangisi, kacan surucunun hizi ve megafon. Megafon: kovalarken SOL SHIFT.

return function(K: any): any
    local nat, S, P, Sub = K.nat, K.S, K.P, K.Sub
    local M: { [string]: any } = { shout_at = 0, order = {} }

    local CAR = { idle = true, pulling = true, fleeing = true }
    M.LINES = {
        "Aracı durdur! Hemen sağa çek!",
        "Polis! Motoru kapat ve kenara çek!",
        "Kaçma, her yer sarıldı! Aracı durdur!",
        "Sağa yanaş ve ellerini direksiyona koy!",
        "Son uyarı! Aracı hemen durdur!",
        "Yavaşla ve aracı yol kenarına çek!",
        "Birine zarar vereceksin, dur artık!",
        "Öndeki araç, sağa çek!",
    }
    -- m/s; zorluga gore. Daha yuksegi surucuyu her virajda sert frene zorluyordu.
    local PACE = { 32.0, 36.0, 40.0 }

    -- Kacan arac; yoksa cagridaki en yakin surucu (tehlikeli surucu henuz kacmiyor olabilir).
    -- make: haritada sari isaretli surucu de olur, kaydi acilir.
    function M.target(make: boolean?, range: number?): any
        local p = S.pursuit
        if p ~= nil and p.result == nil and K.vehicle_of(p.ped) ~= nil then
            return p
        end
        local best, best_d = nil, range or 350
        for _, s in ipairs(S.subs) do
            if not s.extra and s.rider == nil and s.result == nil and CAR[s.state] and not (s.wait and s.state == "idle") and K.vehicle_of(s.ped) ~= nil then
                local d = K.dist_to(s.ped)
                if d < best_d then
                    best, best_d = s, d
                end
            end
        end
        local tip = K.Map.tip
        if best == nil and make and tip ~= nil and Sub.find(tip.e) == nil then
            local v = K.vehicle_of(tip.e)
            if v ~= nil and K.dist_to(v) < best_d and K.seat_ped(v, -1) == tip.e then
                best = Sub.new(tip.e, "idle", { veh = v, pace = 26.0, trigger = function(s, d)
                    if d > 450 then
                        Sub.finish(s, "lost")
                    else
                        K.driving(s, d)
                    end
                end })
            end
        end
        return best
    end

    -- Telsiz menusunde takip satirlari gorunsun mu?
    function M.any(): boolean
        return M.target(false) ~= nil or (K.Map.tip ~= nil and K.vehicle_of(K.Map.tip.e) ~= nil)
    end

    -- Kacan surucu gaza basar: motoru guclenir, surucusu usta olur. Hizi dondurur (m/s).
    function M.pace(s: any, v: any): number
        if s.flat then
            return 11.0
        end
        if K.chase() ~= 2 then
            nat("VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE", "h,f32->", v, 1.2)
        end
        return PACE[K.level()] or 36.0
    end

    -- Surus emri yinelenmez: yeniden verilen her emir araci once yavaslatiyor. Hiz degisirse yalniz hiz
    -- bildirilir; emir ancak hedef degisince ya da arac takilinca yeniden verilir.
    -- Kovalamacadaki surucu: kendi seridinde kalir, dolu seritten obur seride gecer. Eski bayraklarda
    -- (WILD) karsi serit de serbestti (0x200) ve serit degistirme (0x80000) yoktu.
    -- 0x4000 (hizi yolun hiz sinirina gore ayarla) bilerek yok: kacani bos yolda bile yavas tutuyordu.
    M.ROAD = 0x18003C
    -- Yolun ilerideki virajina uygun hiz; emin degilse nil. Aracin tam onundeki noktaya en yakin yol noktasi yana
    -- kaymissa viraj vardir: yaricap = D^2 / (2 * kayma). Yolun oradaki yonu de ayni yaricapi gostermelidir; yan
    -- sokak, kavsak ve paralel yol boyle elenir. (Yalniz yone bakan eski hesap duz yolda da viraj buluyor, araci
    -- surekli gaz-fren yaptiriyordu.)
    function M.corner(x: number, y: number, z: number, fx: number, fy: number, mps: number): (number?, number)
        local best, side = nil, 0
        for _, t in ipairs({ 1.0, 1.8, 2.6, 3.4 }) do
            local D = math.max(30, mps * t)
            local nx, ny, _, hd = K.road_node(x + fx * D, y + fy * D, z)
            if nx ~= nil then
                local rx, ry = nx - x, ny - y
                local ahead, right = rx * fx + ry * fy, rx * fy - ry * fx
                if ahead > 20 and math.abs(right) > 9 and math.abs(right) < ahead then
                    local dx, dy = -math.sin(hd), math.cos(hd)
                    if dx * fx + dy * fy < 0 then
                        dx, dy = -dx, -dy
                    end
                    local turn = math.atan2(dx * fy - dy * fx, dx * fx + dy * fy) -- saga arti
                    local R = (ahead * ahead + right * right) / (2 * math.abs(right))
                    local expect = 2 * math.atan2(right, ahead)
                    if math.abs(turn) < 1.2 and math.abs(turn - expect) < 0.05 + 0.35 * math.abs(expect) then -- dik aci: yan sokak
                        local v = math.max(13, math.sqrt(7.5 * R))
                        local cap = math.sqrt(v * v + 2 * 6 * ahead * 0.4) -- donus yolun ortasindan once baslar
                        if cap < (best or 999) then
                            best, side = cap, if right > 0 then 1 else -1
                        end
                    end
                end
            end
        end
        return best, side
    end
    -- Hiz emri yalniz iki nedenle dusurulur: dogrulanmis viraj ve carpmak uzere oldugu arac. Dusunce bir sure
    -- oyle kalir, sonra kademeli artar.
    local function guard(s: any, v: any, want: number): number
        local now = K.now()
        if s.skilled ~= v then -- hizli giden her surucu usta olur (yarisci kacmaya baslamadan da)
            s.skilled = v
            nat("PED::SET_DRIVER_ABILITY", "h,f32->", s.ped, 1.0)
            nat("PED::SET_DRIVER_AGGRESSIVENESS", "h,f32->", s.ped, 0.5) -- 1.0 aralardan gecmeye calisip savruluyordu
            nat("PED::SET_DRIVER_RACING_MODIFIER", "h,f32->", s.ped, 1.0)
            nat("VEHICLE::_SET_VEHICLE_SLOW_AT_CORNERS", "h,b->", v, true) -- adi tahmin; oyunda ise yaradigi gorulmedi
        end
        local e = s.easing
        if e == nil or e.v ~= v then
            e = { v = v, want = want, at = 0, free = 0, cap = want, cuts = 0, bends = 0, bend = 0, cut_at = 0, told = now, last = now }
            s.easing = e
        end
        if e.want ~= want then -- istenen hiz degisti (kacmaya basladi, lastigi patladi)
            e.cap = if e.cap >= e.want then want else math.min(e.cap, want)
            e.want = want
        end
        if now >= e.at then
            e.at = now + 0.35
            local x, y, z = K.pos(v)
            local fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", v)
            local flat = if type(fx) == "number" then math.sqrt(fx * fx + fy * fy) else 0
            local mps = K.speed(v)
            if x ~= nil and flat > 0.2 and mps > 12 then
                fx, fy = fx / flat, fy / flat
                local cap, side = M.corner(x, y, z, fx, fy, mps)
                e.bend = if cap == nil or cap >= want then 0 elseif side == e.side then e.bend + 1 else 1
                e.side = side
                if e.bend >= 2 and cap ~= nil then -- ust uste iki olcum ayni seyi soyledi
                    if now >= e.free then
                        e.bends += 1
                    end
                    if cap < e.cap - 1 or now >= e.free then
                        e.cap = math.min(e.cap, cap)
                    end
                    e.free = math.max(e.free, now + 1.0)
                end
                -- savruluyor: hizina gore cok sert donuyor
                local dt = now - (e.yaw_at or -9)
                if dt < 1 and dt > 0.05 then
                    local rate = math.atan2(fx * e.fy - fy * e.fx, fx * e.fx + fy * e.fy) / dt
                    local hard = math.abs(rate * mps) > 8
                    if hard and e.hard ~= nil and e.hard * rate > 0 then
                        e.cap, e.free = math.min(e.cap, math.max(12, mps * 0.85)), math.max(e.free, now + 1.0)
                    end
                    e.hard = if hard then rate else nil
                end
                e.fx, e.fy, e.yaw_at = fx, fy, now
                for _, t in ipairs({ 0.4, 0.9 }) do
                    local o = K.probe(x + fx * mps * t, y + fy * mps * t, z, math.clamp(mps * 0.25, 5, 9))
                    local ox, oy = K.pos(o)
                    if ox ~= nil and o ~= v then
                        local dx, dy = ox - x, oy - y
                        local ahead, side = dx * fx + dy * fy, math.abs(dx * fy - dy * fx)
                        local gx, gy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", o)
                        local along = if type(gx) == "number" then math.max(0, K.speed(o) * (gx * fx + gy * fy)) else 0
                        -- serit degistirmeye firsati kalmadi: bir saniye icinde carpacak
                        if ahead > 4 and ahead < 25 and side < 1.6 and now < e.free and now - e.cut_at < 4 then
                            e.free = now + 0.8 -- hala onunde: hemen gaza basip yeniden fren yapmasin
                        end
                        if ahead > 4 and side < 1.6 and mps - along > 5 and (ahead - 5) / (mps - along) < 1.0 then
                            if now >= e.free then
                                e.cuts += 1
                                e.cap, e.cut_at = want, now
                            end
                            e.cap, e.free = math.min(e.cap, math.max(12, along + 4)), now + 1.2
                        end
                    end
                end
            end
            if now - e.told > 10 then
                local kind = nat("TASK::GET_ACTIVE_VEHICLE_MISSION_TYPE", "h->i32", v)
                vise.log(string.format("quetra_fr: surucu: durum %s, hiz %.0f, istenen %.0f, yol %s, gorev %s, oyuncuya %.0f m, 10 sn'de %d fren, %d viraj", tostring(s.state), mps, want, if s.order ~= nil then s.order.key else "-", tostring(kind), K.dist_to(v), e.cuts, e.bends))
                e.told, e.cuts, e.bends = now, 0, 0
            end
        end
        if now >= e.free and e.cap < want then -- yol acildi: kademeli hizlanir
            e.cap = math.min(want, e.cap + 8 * math.min(now - e.last, 1))
        end
        e.last = now
        return math.min(want, e.cap)
    end

    -- Oyunun kendi "kac" gorevi (tur 8, oyunda dogrulandi). Bir yere takilip 10 saniye yol alamayan surucu 12 saniye
    -- gezinme goreviyle yola cikarilir, sonra yine kacar.
    local function escaping(s: any, v: any): boolean
        local now, k = K.now(), s.escape
        if s.flat then
            return false
        elseif k == nil or k.v ~= v or now - k.last > 2 then
            k = { v = v, fast_at = now, last = now }
            s.escape = k
        end
        k.last = now
        if K.speed(v) > 8 then
            k.fast_at = now
        end
        if k.rest ~= nil then
            if now < k.rest then
                return false
            end
            k.rest, k.fast_at = nil, now
        elseif now - k.fast_at > 10 then
            k.rest = now + 12
            vise.log("quetra_fr: kacan takildi, yola cikmasi icin gezinme gorevi verildi")
            return false
        end
        return true
    end
    local function order(s: any, v: any, key: string, mps: number, flags: number, give: () -> ())
        local now, o = K.now(), s.order
        if o ~= nil and K.speed(v) > 2.5 then
            o.moved_at = now
        end
        if o == nil or o.v ~= v or o.key ~= key or o.flags ~= flags or now - o.moved_at > 5 then
            s.order = { v = v, key = key, flags = flags, mps = mps, moved_at = now }
            give()
        elseif math.abs(o.mps - mps) > 1 then
            o.mps = mps
            nat("TASK::SET_DRIVE_TASK_CRUISE_SPEED", "h,f32->", s.ped or s.driver, mps)
        end
    end
    -- "Oyunun kendisi" ayari: mod ne hiz, ne viraj, ne fren karisir. Once oyunun genel kacis gorevi (TASK_FLEE_PED);
    -- surucu onunla yol almazsa ya da aractan inerse arac kacis gorevi, aracin kendi en yuksek hiziyla.
    local function wild(s: any, v: any)
        local now, w = K.now(), s.wild
        if w == nil or w.v ~= v or w.since ~= s.since then
            w = { v = v, since = s.since, fast_at = now, told = now, top = 0, way = if M.no_flee then "arac" else "genel" }
            s.wild = w
            nat("VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE", "h,f32->", v, 1.0)
            local top = nat("VEHICLE::GET_VEHICLE_ESTIMATED_MAX_SPEED", "h->f32", v)
            w.max = if type(top) == "number" and top == top and top > 10 then math.min(top, 90) else 50
        end
        if s.fled ~= P.ped then
            s.fled, s.order = P.ped, nil
        end
        local mps = K.speed(v)
        w.top = math.max(w.top, mps)
        if mps > 6 then
            w.fast_at = now
        elseif w.way == "genel" and now - w.fast_at > 4.5 then
            w.way, w.fast_at = "arac", now
            vise.log("quetra_fr: oyunun genel kacisi yol almadi, arac kacisina gecildi")
        end
        if now - w.told > 10 then
            vise.log(string.format("quetra_fr: surucu (oyunun kendisi): yol %s, hiz %.0f, 10 sn'de en cok %.0f, arac siniri %.0f, oyuncuya %.0f m", w.way, mps, w.top, w.max, K.dist_to(v)))
            w.told, w.top = now, 0
        end
        order(s, v, "oyun " .. w.way, w.max, M.ROAD, function()
            if w.way == "genel" then
                nat("PED::SET_PED_FLEE_ATTRIBUTES", "h,i32,b->", s.ped, 2, true) -- 2: aracla kacabilir (GTA V'ten)
                K.Task.flee(s.ped, P.ped)
            else
                nat("TASK::TASK_VEHICLE_MISSION_PED_TARGET", "h,h,h,i32,f32,i32,f32,f32,b->", s.ped, v, P.ped, 8, w.max, M.ROAD, 3000.0, 5.0, false)
            end
        end)
    end
    function M.cruise(s: any, v: any, mps: number, flags: number)
        if flags == K.WILD and K.chase() == 2 then
            flags = M.ROAD
            if s.state == "fleeing" and not s.flat and P.ped ~= nil then
                wild(s, v)
                return
            end
        elseif flags == K.WILD then
            flags, mps = M.ROAD, guard(s, v, mps)
            if s.state == "fleeing" and P.ped ~= nil and escaping(s, v) then
                if s.fled ~= P.ped then -- oyuncu karakter degistirdi: gorev eski karakterden kacmasin
                    s.fled, s.order = P.ped, nil
                end
                order(s, v, "kac", mps, flags, function() -- 8: kac. 3000 m: hedefe ulasti sayilip gorev bitmesin
                    nat("TASK::TASK_VEHICLE_MISSION_PED_TARGET", "h,h,h,i32,f32,i32,f32,f32,b->", s.ped, v, P.ped, 8, mps, flags, 3000.0, 5.0, false)
                end)
                return
            end
        end
        order(s, v, "gez", mps, flags, function()
            K.Task.drive(s.ped, v, mps, flags)
        end)
    end
    function M.steer(s: any, v: any, x: number, y: number, z: number, mps: number, flags: number)
        if flags == K.WILD then
            flags, mps = M.ROAD, if K.chase() == 2 then mps else guard(s, v, mps)
        end
        order(s, v, string.format("%.0f %.0f", x, y), mps, flags, function()
            K.Task.drive_to(s.ped, v, x, y, z, mps, flags, 2.0)
        end)
    end

    -- Destek araci sabit bir noktaya gider; emir burada da yinelenmez.
    function M.go(u: any, x: number, y: number, z: number, mps: number, flags: number)
        order(u, u.veh, string.format("%.0f %.0f", x, y), mps, flags, function()
            K.Task.drive_to(u.driver, u.veh, x, y, z, mps, flags, 3.0)
        end)
    end

    -- Takip ekibi. Emir bir kez verilir, sonra hedefin yeri ve hiz bildirilir: yinelenen emir ekibi
    -- gaz-fren yaptiriyordu, "araci izle" gorevi (TASK_VEHICLE_FOLLOW) ise oyunda oyuncunun ardina takiliyordu.
    -- Once "kovala": oyunda "nokta" ekibi 3 saniye yerinde birakti (hiz 0).
    -- Iki yol var: "nokta" (hedefin yerine sur) ve "kovala" (oyunun polis kovalamasi). Kimildamayan ya da
    -- geride kalan ekip obur yola gecer. Kac saniyedir takili oldugunu dondurur. u.track baska emirde silinmeli.
    function M.follow(u: any, job: any, job_d: number, mps: number): number
        local now = K.now()
        local v = K.vehicle_of(job.ped)
        local x, y, z = K.pos(v or job.ped)
        if x == nil then
            return 0
        end
        local mine = K.speed(u.veh)
        local o = u.track
        if o == nil or now - o.seen > 3 then
            o = { way = M.way or "kovala", moved_at = now, given = -99, mps = mps, near = job_d, near_at = now, told = now }
            u.track = o
        end
        o.seen = now
        if mine > 2 or job_d <= 30 then -- yetistiyse durmasi dogal
            o.moved_at = now
        end
        if job_d < o.near - 5 or job_d < 45 or (mine > 12 and job_d < o.near + 40 and (job_d < 80 or now - o.given < 20)) then
            o.near, o.near_at = math.min(o.near, job_d), now
        end
        local still = now - o.moved_at
        local again = o.job ~= job or (o.way == "kovala" and o.car ~= v)
        if now - o.given > 4 and (still > 3 or now - o.near_at > 7) then
            again = true
            o.way = if o.way == "nokta" then "kovala" else "nokta"
            o.near, o.near_at, o.told = job_d, now, now
            vise.log(string.format("quetra_fr: takip ekibi yetisemiyor: %.0f sn yerinde, supheliye %.0f m, oyuncuya %.0f m, yeni yol: %s", still, job_d, K.dist_to(u.veh), o.way))
        elseif now - o.told > 10 then
            o.told = now
            vise.log(string.format("quetra_fr: takip ekibi: yol %s, hiz %.0f, supheliye %.0f m, oyuncuya %.0f m", o.way, mine, job_d, K.dist_to(u.veh)))
        end
        if v ~= nil then -- arac bir saniye sonra nerede olacaksa oraya
            local fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", v)
            if type(fx) == "number" then
                local lead = math.min(K.speed(v) * 0.8, 25)
                x, y = x + fx * lead, y + fy * lead
            end
        end
        if again then
            o.job, o.car, o.given, o.mps = job, v, now, mps
            if o.way == "kovala" then
                nat("TASK::TASK_VEHICLE_CHASE", "h,h,i32->", u.driver, job.ped, 0)
                nat("TASK::SET_TASK_VEHICLE_CHASE_IDEAL_PURSUIT_DISTANCE", "h,f32->", u.driver, 12.0)
            else
                K.Task.drive_to(u.driver, u.veh, x, y, z, mps, M.ROAD, 5.0)
            end
        elseif o.way == "nokta" then
            nat("TASK::_SET_DRIVE_TASK_TARGET_COORD", "h,v3->", u.veh, x, y, z)
            if math.abs(o.mps - mps) > 2 then
                o.mps = mps
                nat("TASK::SET_DRIVE_TASK_CRUISE_SPEED", "h,f32->", u.driver, mps)
            end
        end
        return still
    end
    -- Kapisi kapali kalip inemeyen kisi aracin yanina alinir. side: -1 sol, 1 sag
    function M.evict(ped: any, v: any, side: number)
        local x, y, z = nat("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", v, side * 1.9, 0.0, 0.0)
        if type(x) ~= "number" then
            return
        end
        vise.log("quetra_fr: kisi aractan inemedi, yanina alindi")
        nat("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", ped, false, false)
        local wet = nat("ENTITY::IS_ENTITY_IN_WATER", "h->b", v) == true
        local floor = if wet then z else K.ground_at(x, y, z) or z
        nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", ped, x, y, floor + 1.0, false, false, false, 0.0)
        if K.vehicle_of(ped) ~= nil then -- yine cikmadi: gorevsiz kalmasin
            K.Task.brake(ped, v, 6000)
        end
    end

    -- Yaya kacan: yuruyusu alttan sinirlanir, hep kosar. Yavas kalirsa kacis emri yinelenir.
    function M.run(s: any)
        local now = K.now()
        if s.running == nil then
            if s.wild ~= nil and s.wild.since == s.since and s.wild.way == "genel" and not M.no_flee then
                M.no_flee = true -- oyunun genel kacisi surucuyu indirdi: sonrakiler arac goreviyle kacar
                vise.log("quetra_fr: oyunun genel kacisi surucuyu aractan indirdi")
            end
            s.running, s.run_at, s.slow_at = now, 0, nil
            K.Task.flee(s.ped)
        end
        if now >= s.run_at then
            s.run_at = now + 1
            nat("PED::SET_PED_MIN_MOVE_BLEND_RATIO", "h,f32->", s.ped, 2.6)
        end
        local fast = K.speed(s.ped)
        if fast > 1.8 then
            s.slow_at = now
        elseif now - (s.slow_at or s.running) > 2 then
            s.slow_at = now + 2
            K.Task.clear(s.ped)
            K.Task.flee(s.ped)
        end
        if not M.told_run and now - s.running > 3 then
            M.told_run = true
            vise.log(string.format("quetra_fr: yaya kacanin hizi %.1f m/s", fast))
        end
    end
    function M.walk(s: any)
        if s.running ~= nil then
            s.running = nil
            if K.exists(s.ped) then
                nat("PED::_CLEAR_PED_MIN_MOVE_BLEND_RATIO", "h->", s.ped)
            end
        end
    end

    -- Megafon ------------------------------------------------------------------------------------

    local function line(): string
        if #M.order == 0 then -- hepsi bir kez soylenmeden ayni soz yinelenmez
            for i = 1, #M.LINES do
                table.insert(M.order, math.random(#M.order + 1), i)
            end
        end
        return M.LINES[table.remove(M.order) :: number]
    end

    local function answer(s: any)
        local v = K.vehicle_of(s.ped)
        if s.result ~= nil or v == nil or K.dist_to(s.ped) > 90 then
            return
        end
        s.shouts = (s.shouts or 0) + 1
        if s.state == "fleeing" then
            if s.flat and s.fate ~= nil and s.fate ~= "hands" then -- lastigi patladi ama teslim olmayacak
                return
            end
            local p = 0.05 + (if s.flat then 0.25 else 0) + (if K.speed(v) < 8 then 0.12 else 0) + math.min(s.shouts, 6) * 0.01
                - (if s.armed then 0.04 else 0)
            if K.chance(p) then -- pes eder
                S.pursuit = if S.pursuit == s then nil else S.pursuit
                s.decided = true
                Sub.set(s, "pulling")
                K.note("Şüpheli pes etti, kenara çekiyor!", "Telsiz", "ok")
            end
        elseif s.state == "idle" then
            if K.chance(0.4) then
                Sub.set(s, "pulling")
            elseif not s.calm and (s.will_flee or K.chance(0.15)) then
                Sub.flee(s)
            end
        end
    end

    -- Her karede; menu kapaliyken.
    function M.megaphone()
        local now = K.now()
        if P.veh == nil or now < M.shout_at then
            return
        end
        local down = false
        for _, key in ipairs({ "LSHIFT", "SHIFT" }) do
            local ok, on = pcall(vise.input.is_down, key)
            if ok then -- LSHIFT adi varsa yalniz sol shift
                down = on == true
                break
            end
        end
        if not down then
            return
        end
        local s = M.target(false, 120)
        if s == nil or K.dist_to(s.ped) > 160 then
            return
        end
        M.shout_at = now + 3.6
        K.say("Megafon", line(), nil, { now = true })
        K.after(1.8, function() answer(s) end)
    end
    return M
end
