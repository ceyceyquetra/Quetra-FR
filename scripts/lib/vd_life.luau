-- Quetra FR: olay yerinde bekleyenlerin canliligi
--
-- Tanik, magdur ve bekleyen supheli heykel gibi durmaz: ilgilendigi kisiye doner, el kol hareketi
-- yapar, birkac adim atar, tanik memura yaklasir. Yakinda silah cekilirse tanik kacar.

return function(K: any): any
    local nat, S, P, Task, Motion = K.nat, K.S, K.P, K.Task, K.Motion
    local M: { [string]: any } = {}

    local MALE, FEMALE = "gameplay@gestures@amb@male@neutral@standing", "gameplay@gestures@amb@female@neutral@standing"
    local function pool(dict: string, clips: { string }): { any }
        return { { dict, clips, once = true, free = true } }
    end
    -- { erkek, kadin }
    local TALK = {
        pool(MALE, { "mnu_con_punct_frontmid_lr_003", "mnu_con_punct_frontmid_lr_004", "mnu_con_pointself_frontmid_r_001", "mnu_frustr_shrug_sidelow_lr_001", "mnu_frustr_openarms_sidemid_lr_002" }),
        pool(FEMALE, { "fnu_con_punct_frontmid_lr_002", "fnu_con_punct_frontmid_lr_003", "fnu_con_shrug_sidemid_lr_001", "fnu_con_shrug_frontmid_lr_001", "fnu_con_shrug_touchchest_lr_001" }),
    }
    local POINT = {
        pool(MALE, { "neut_agg_point_frontmid_r_003", "mnu_ang_point_frontmid_r_006" }),
        pool(FEMALE, { "fnu_pos_point_frontmid_r_001", "fnu_pos_point_frontmid_r_002", "fnu_agg_point_frontmid_r_001" }),
    }
    local ANGRY = {
        pool(MALE, { "mnu_ang_punct_frontmid_lr_001", "mnu_ang_punct_frontmid_r_001", "mnu_frust_dismiss_sidemid_lr_001", "mnu_frust_punct_fronthigh_lr_005", "mnu_ang_dismiss_fronthigh_lr_001", "mnu_ang_point_fronthigh_r_002" }),
        pool(FEMALE, { "fnu_ang_punct_frontmid_lr_004", "fnu_ang_punct_sidemid_lr_002", "fnu_frust_dismiss_fronthigh_lr_001", "fnu_frust_shrug_sidehigh_lr_001", "fnu_ang_point_frontmid_r_001" }),
    }

    local function show(s: any, set: any)
        if s.woman == nil then
            s.woman = nat("PED::IS_PED_MALE", "h->b", s.ped) == false
        end
        Motion.play(s.ped, set[if s.woman then 2 else 1], 3.4)
    end

    -- En yakin silahli ya da sopali saldirgan
    local function threat(s: any): any
        for _, o in ipairs(S.subs) do
            if o ~= s and o.state == "hostile" and K.gap(s.ped, o.ped) < 32 then
                return o
            end
        end
        return nil
    end
    -- Ayni olaydaki en yakin diger kisi
    local function company(s: any): any
        local best, best_d = nil, 14
        for _, o in ipairs(S.subs) do
            if o ~= s and K.vehicle_of(o.ped) == nil then
                local d = K.gap(s.ped, o.ped)
                if d < best_d then
                    best, best_d = o, d
                end
            end
        end
        return best
    end
    -- Hedefe zaten bakiyorsa donmez
    local function turn_to(s: any, to: any)
        local x, y = K.pos(s.ped)
        local tx, ty = K.pos(to)
        local fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", s.ped)
        if x == nil or tx == nil or type(fx) ~= "number" then
            return
        end
        local dx, dy = tx - x, ty - y
        local len = math.max(0.1, math.sqrt(dx * dx + dy * dy))
        if (dx * fx + dy * fy) / len < 0.85 then
            Motion.face(s.ped, to)
        end
    end

    -- Bekleyen kisi, her adimda. angry: ofkeli (tehdit eden, tartisan)
    function M.stay(s: any, d: number, angry: boolean?)
        local now = K.now()
        if K.vehicle_of(s.ped) ~= nil then
            if now >= s.act then
                s.act = now + 25
                Task.stand(s.ped, 30000)
            end
            return
        end
        if s.scared_at ~= nil then -- kaciyor; tehlike bitince ya da yeterince uzaklasinca durur
            if now - s.scared_at > 5 and (threat(s) == nil or now - s.scared_at > 12) then
                s.scared_at, s.calm_until, s.life_at = nil, now + 10, now + 1
                Task.clear(s.ped)
            end
            return
        end
        if now < (s.life_at or 0) then
            if s.after_at ~= nil and now >= s.after_at then
                s.after_at = nil
                show(s, s.after)
            end
            return
        end
        s.life_at = now + 3.5 + math.random() * 4
        local foe = if s.extra and now > (s.calm_until or 0) then threat(s) else nil
        if foe ~= nil then
            s.scared_at = now
            Motion.stop(s.ped)
            Task.flee(s.ped, foe.ped)
            return
        end
        local mate = company(s)
        local me = d < 16 or mate == nil
        local to = if me then P.ped else mate.ped
        local r = math.random()
        if s.extra and not s.hurt and P.veh == nil and d > 6 and d < 13 and not s.came then
            s.came = true -- tanik memura dogru birkac adim atar
            Task.go_to(s.ped, P.ped, 4.2, 1.0)
            return
        elseif not s.extra and angry and mate ~= nil and d > 16 and K.gap(s.ped, mate.ped) > 5 and r < 0.4 then
            Task.go_to(s.ped, mate.ped, 3.2, 1.0) -- karsisindakinin ustune yurur
            return
        elseif not s.hurt and d > 16 and r < 0.22 then
            s.life_at = now + 2.6 -- gezinir, sonra durur
            s.pacing = true
            Task.wander(s.ped)
            return
        end
        if s.pacing then
            s.pacing = nil
            Task.clear(s.ped)
        end
        if now >= s.act then
            s.act = now + 25
            Task.stand(s.ped, 30000)
        end
        if d < 60 or mate ~= nil then
            turn_to(s, to)
        end
        if r < 0.85 and not (s.hurt and r > 0.35) then
            s.after_at = now + 1
            s.after = if angry then ANGRY elseif s.extra and d > 7 and d < 40 then POINT else TALK
        end
    end

    -- Konusurken ara sira el hareketi
    function M.talk(s: any)
        if not s.hurt and math.random() < 0.65 then
            show(s, TALK)
        end
    end
    return M
end
