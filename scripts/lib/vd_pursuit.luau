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
    local PACE = { 31.0, 35.0, 39.0 }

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
        elseif s.boosted ~= v then
            s.boosted = v
            nat("PED::SET_DRIVER_ABILITY", "h,f32->", s.ped, 1.0)
            nat("PED::SET_DRIVER_AGGRESSIVENESS", "h,f32->", s.ped, 1.0)
        end
        nat("VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE", "h,f32->", v, 1.3)
        return PACE[K.level()] or 48.0
    end

    -- Surus emri yinelenmez: yeniden verilen her emir araci once yavaslatiyor. Hiz degisirse yalniz hiz
    -- bildirilir; emir ancak hedef degisince ya da arac takilinca yeniden verilir.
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
            nat("TASK::SET_DRIVE_TASK_CRUISE_SPEED", "h,f32->", s.ped, mps)
        end
    end
    function M.cruise(s: any, v: any, mps: number, flags: number)
        order(s, v, "gez", mps, flags, function()
            K.Task.drive(s.ped, v, mps, flags)
        end)
    end
    function M.steer(s: any, v: any, x: number, y: number, z: number, mps: number, flags: number)
        order(s, v, string.format("%.0f %.0f", x, y), mps, flags, function()
            K.Task.drive_to(s.ped, v, x, y, z, mps, flags, 2.0)
        end)
    end

    -- Yaya kacan: yuruyusu alttan sinirlanir, hep kosar. Yavas kalirsa kacis emri yinelenir.
    function M.run(s: any)
        local now = K.now()
        if s.running == nil then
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
