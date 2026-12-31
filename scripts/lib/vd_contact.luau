-- Quetra FR: E tusu
--   iki kez bas: onundeki kisiyle etkilesim menusu
--   nisan alirken basili tut: sesli ikaz, kisi teslim olabilir

return function(K: any): any
    local nat, S, P, Sub, Motion, Hand = K.nat, K.S, K.P, K.Sub, K.Motion, K.Hand
    local M: { [string]: any } = { last = -9, held = 0, look = 0, shout_at = 0 }

    local DOUBLE, HOLD = 0.45, 0.55 -- saniye
    local REACH, REACH_CAR, WARN_RANGE = 4.5, 6.5, 35 -- metre
    local OPEN = { idle = true, fleeing = true, hostile = true, talk = true }
    -- aractaki kisiler: nisan alip E basili tutunca elleri havada iner
    local SEATED = { idle = true, pulling = true, stopped = true, passenger = true, fleeing = true, hostile = true }
    local REFUSE = { "Beni yakalayamazsın!", "Rahat bırak beni!", "Teslim olmam!", "Ben bir şey yapmadım!" }

    -- Oyuncunun baktigi yonle arasindaki acinin kosinusu ve uzaklik.
    local function ahead(ped: any): (number, number)
        local x, y = K.pos(ped)
        if x == nil then
            return -1, math.huge
        end
        local dx, dy = x - P.x, y - P.y
        local d = math.sqrt(dx * dx + dy * dy)
        return if d < 0.6 then 1 else (dx * P.fx + dy * P.fy) / d, d
    end

    local function open()
        local best, best_d, known = nil, REACH_CAR, nil
        for _, s in ipairs(S.subs) do
            local c, d = ahead(s.ped)
            local reach = if K.vehicle_of(s.ped) ~= nil then REACH_CAR else REACH
            if d < reach and d < best_d and (c > 0.4 or d < 1.5) then
                best, best_d, known = s.ped, d, s
            end
        end
        local h = K.ped_ahead()
        if h ~= nil and Sub.find(h) == nil and K.dist_to(h) < math.min(best_d, REACH) then
            best, best_d, known = h, K.dist_to(h), nil
        end
        for _, o in ipairs(S.officers) do
            local c, d = ahead(o.ped)
            if o.partner and d < 3 and d < best_d and c > 0.6 then
                K.show_partners()
                return
            end
        end
        if best == nil then
            return
        end
        if known == nil then
            if K.is_cop(best) then
                K.show_partners()
                return
            end
            known = Sub.new(best, "talk")
            K.say("Sen", "Merhaba, polis. Bir dakikanı alabilir miyim?")
            if known.id.wanted ~= nil and K.chance(0.3 * K.nerve()) then
                Sub.flee(known)
                return
            end
        end
        K.show(known)
    end

    -- Nisan alinan kisi. Kosan birinin tam ustunde kalmak zor: birkac derece pay var.
    local function aimed(): any
        local loose = nat("PED::_IS_PED_AIMING", "h->b", P.ped) == true
        local best, best_c = nil, 0.985
        local function look(ped: any): boolean
            local c, d = ahead(ped)
            if d < WARN_RANGE then
                if K.aiming_at(ped) then
                    best = ped
                    return true
                elseif loose and c > best_c then
                    best, best_c = ped, c
                end
            end
            return false
        end
        for _, s in ipairs(S.subs) do
            if (if K.vehicle_of(s.ped) == nil then OPEN else SEATED)[s.state] and K.alive(s.ped) and look(s.ped) then
                return best
            end
        end
        for _, h in ipairs(K.peds_around()) do
            if Sub.find(h) == nil and not K.is_ours(h) and K.alive(h) and nat("PED::IS_PED_HUMAN", "h->b", h) == true
                and K.vehicle_of(h) == nil and not K.is_cop(h) and look(h) then
                return best
            end
        end
        for _, v in ipairs(K.vehicles_around()) do -- duran aractaki surucu
            if v ~= P.last_veh and K.speed(v) < 3 and K.dist_to(v) < 20 then
                local h = K.seat_ped(v, -1)
                if h ~= nil and Sub.find(h) == nil and not K.is_ours(h) and not K.is_cop(h) and (look(h) or K.aiming_at(v)) then
                    return h
                end
            end
        end
        return best
    end

    -- Aractaki kisi. Duran arac: iner ve teslim olur; giden arac nadiren durur.
    local function warn_seated(ped: any, v: any)
        local s = Sub.find(ped)
        if s == nil then
            s = Sub.new(ped, "stopped", { veh = v, approached = true, decided = true })
        end
        local state, moving = s.state, K.speed(v) > 3
        if not SEATED[state] then
            return
        end
        s.warnings = (s.warnings or 0) + 1
        local p = if state == "fleeing" then (if moving then 0.1 else 0.6)
            elseif state == "hostile" then 0.35
            elseif moving then 0.45
            else 0.9
        p += 0.12 * (s.warnings - 1) - (if s.id.wanted ~= nil then 0.1 else 0) - (if s.armed then 0.1 else 0)
        Motion.after(0.8, function()
            if s.result ~= nil or s.state ~= state or not K.alive(ped) or K.vehicle_of(ped) == nil then
                return
            end
            if K.chance(p) then
                S.pursuit = if S.pursuit == s then nil else S.pursuit
                s.warned, s.decided, s.trigger = true, true, nil
                K.say(s.id.name, K.pick(K.SURRENDER), nil, { ped = ped })
                if K.speed(K.vehicle_of(ped)) > 3 and state ~= "passenger" then
                    s.yield = true
                    Sub.set(s, "pulling")
                else
                    Sub.order_out(s)
                    s.next_state = "hands"
                end
            elseif state == "fleeing" or state == "hostile" or state == "passenger" or K.chance(0.6) then
                K.say(s.id.name, K.pick(REFUSE), nil, { ped = ped })
            else
                Sub.flee(s)
            end
        end)
    end

    -- spoken: ikazi oyuncu kendi sesiyle yapti
    local function warn(ped: any, spoken: boolean?)
        local now = K.now()
        if now < M.shout_at then
            return
        end
        M.shout_at = now + 2.2
        if not spoken then
            Hand.shout()
        end
        local ride = K.vehicle_of(ped)
        if ride ~= nil then
            warn_seated(ped, ride)
            return
        end
        local s = Sub.find(ped) or Sub.new(ped, "talk")
        local state = s.state
        if not OPEN[state] then
            return
        end
        local d = K.dist_to(ped)
        s.warnings = (s.warnings or 0) + 1
        local p = if state == "fleeing" then (if d < 10 then 0.85 elseif d < 20 then 0.7 else 0.5)
            elseif state == "hostile" then (if s.armed then 0.35 else 0.6)
            else 0.92
        p += 0.15 * (s.warnings - 1) - (if s.id.wanted ~= nil then 0.1 else 0) -- israr etmek ise yarar
        Motion.after(0.8, function()
            if s.result ~= nil or s.state ~= state or not K.alive(ped) then
                return
            end
            if K.chance(p) then
                s.warned = true
                Sub.surrender(s)
            elseif s.grudge and s.armed and K.chance(0.5) then
                Sub.hostile(s)
            elseif state == "fleeing" or state == "hostile" then
                K.say(s.id.name, K.pick(REFUSE), nil, { ped = ped })
            else
                Sub.flee(s)
            end
        end)
    end

    M.warn = warn

    -- Kendi sesinle konusma: nisan alinan ya da en yakin kacan / saldiran kisi.
    function M.runner(): any
        local h = aimed()
        if h ~= nil then
            local ride = K.vehicle_of(h)
            return Sub.find(h) or (if ride ~= nil then Sub.new(h, "stopped", { veh = ride, approached = true, decided = true }) else Sub.new(h, "talk"))
        end
        local best, best_d = nil, WARN_RANGE
        for _, s in ipairs(S.subs) do
            local d = K.dist_to(s.ped)
            if d < best_d and (s.state == "fleeing" or s.state == "hostile") and K.alive(s.ped) and (K.vehicle_of(s.ped) == nil or K.speed(K.vehicle_of(s.ped)) < 3) then
                best, best_d = s, d
            end
        end
        return best
    end
    -- Oyuncunun karsisindaki kisi. peek: yeni birini durdurmaz.
    function M.facing(range: number, peek: boolean?): any
        local best, best_v = nil, math.huge
        for _, s in ipairs(S.subs) do
            local c, d = ahead(s.ped)
            local v = d * (if c > 0.8 then 1 else 1.8) -- tam onundeki, yandakinden once gelir
            if d < range and (c > 0.3 or d < 2) and v < best_v and s.result == nil and K.alive(s.ped) then
                best, best_v = s, v
            end
        end
        local h = if peek then nil else K.ped_ahead()
        if h ~= nil and Sub.find(h) == nil and not K.is_cop(h) and K.dist_to(h) < math.min(best_v, REACH + 1.5) then
            best = Sub.new(h, "talk")
        end
        return best
    end

    function M.tick(dt: number, busy: boolean)
        local now = K.now()
        if busy or P.veh ~= nil then
            M.last, M.held = -9, 0
            return
        end
        if vise.input.just_pressed(K.key) then
            M.held, M.done, M.target = 0, false, nil
            if now - M.last < DOUBLE then
                M.last = -9
                open()
                return
            end
            M.last = now
        end
        if vise.input.is_down(K.key) ~= true then
            M.held = 0
            return
        end
        M.held += dt
        if M.done then
            return
        end
        if now >= M.look then
            M.look = now + 0.1
            local h = aimed()
            if h ~= nil then
                M.target, M.target_at = h, now
            end
        end
        if M.held >= HOLD and M.target ~= nil and now - M.target_at < 1 then
            M.done = true
            warn(M.target)
        end
    end
    return M
end
