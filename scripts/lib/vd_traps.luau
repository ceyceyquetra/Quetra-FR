-- Quetra FR: civili serit ve barikat
--
-- Kacan aracin onundeki yola gercek nesneler ve bir ekip araci konur, yeri haritada
-- isaretlenir ve kacan surucu o yola yonelir. Serit ancak uzerinden gecilince patlatir.

return function(K: any): any
    local nat, exists, pos, Props = K.nat, K.exists, K.pos, K.Props
    local M: { [string]: any } = { list = {} }
    local BAR = { "prop_am_rebar_01a", "prop_am_wood_plank_01a" }
    local CONE = { "prop_am_roadcone_light_01a", "prop_am_roadcone_01a", "prop_am_roadcone_02a" }
    local GATE = { "prop_am_trafficbarricade_01a", "prop_am_trafficbarricade_02a", "prop_am_barrier_metal_01a" }
    local FLARE = { "prop_am_ped_flare_01a" }

    -- Nesneler ---------------------------------------------------------------------

    -- solid: araba carpabilir; degilse ustunden gecilir.
    local function put(t: any, names: { string }, x: number, y: number, h: number, solid: boolean)
        local model = Props.model(names)
        if model == nil then
            return
        end
        table.insert(t.jobs, Props.make(model, x, y, t.z, function(o)
            table.insert(t.props, o)
            nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", o, x, y, (K.ground_at(x, y, t.z) or t.z) + 0.03, false, false, false, 0.0)
            nat("ENTITY::SET_ENTITY_HEADING", "h,f32->", o, h)
            nat("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", o, true)
            nat("ENTITY::SET_ENTITY_VISIBLE", "h,b->", o, true)
            if not solid then
                nat("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", o, false, false, false)
            end
        end))
    end

    -- Tuzaklar -----------------------------------------------------------------------

    -- Aracin gittigi yonde, yolun ustunde, ekibin yetisecegi kadar ileride bir nokta.
    local function road_ahead(v: any): (number?, number, number, number)
        local x, y, z = pos(v)
        local fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", v)
        if x == nil or type(fx) ~= "number" then
            return nil, 0, 0, 0
        end
        local far = math.clamp(K.speed(v) * 7, 120, 230)
        for _, k in ipairs({ 1.0, 0.8, 1.3 }) do
            for _, a in ipairs({ 0, 0.3, -0.3, 0.65, -0.65 }) do
                local c, s = math.cos(a), math.sin(a)
                local nx, ny, nz, h = K.road_node(x + (fx * c - fy * s) * far * k, y + (fx * s + fy * c) * far * k, z)
                if nx ~= nil then
                    local dx, dy = nx - x, ny - y
                    local d = math.sqrt(dx * dx + dy * dy)
                    if d > 75 and d < 340 and dx * fx + dy * fy > d * 0.5 then
                        return nx, ny, nz, h
                    end
                end
            end
        end
        return nil, 0, 0, 0
    end

    function M.active(kind: string): any
        for _, t in ipairs(M.list) do
            if t.kind == kind and not t.hit then
                return t
            end
        end
        return nil
    end

    -- Basarisizsa false. s: kacan supheli
    function M.lay(kind: string, s: any): boolean
        local v = K.vehicle_of(s.ped)
        if v == nil then
            return false
        end
        local x, y, z, h = road_ahead(v)
        if x == nil then
            return false
        end
        local vx, vy = pos(v)
        local fx, fy = -math.sin(h), math.cos(h) -- yolun yonu
        if vx ~= nil and (x - vx) * fx + (y - vy) * fy < 0 then
            fx, fy, h = -fx, -fy, h + math.pi
        end
        local rx, ry = math.cos(h), math.sin(h) -- yolun eni
        local t: { [string]: any } = { kind = kind, x = x, y = y, z = z, h = h, fx = fx, fy = fy, sub = s, since = K.now(), props = {}, jobs = {} }
        local function at(ahead: number, side: number): (number, number)
            return x + fx * ahead + rx * side, y + fy * ahead + ry * side
        end
        local function lay(names: { string }, ahead: number, side: number, turn: number, solid: boolean)
            local px, py = at(ahead, side)
            put(t, names, px, py, h + turn, solid)
        end
        t.mark = K.Map.place(x, y, z)
        if kind == "spike" then
            for i = -3, 3 do -- birbirine capraz demirler: sivri bir hasir gibi durur
                lay(BAR, 0, i * 1.5, math.pi / 2, false)
                lay(BAR, 0.35, i * 1.5, 0.5, false)
            end
            for _, side in ipairs({ -6, 6 }) do
                lay(CONE, 0, side, 0, true)
                lay(FLARE, -10, side, 0, false)
            end
            local cx, cy = at(5, 8.5)
            K.unit(t, cx, cy, z, h)
        else
            for i = -1, 1 do
                lay(GATE, -9, i * 3.4, 0, true)
                lay(CONE, -17, i * 4, 0, true)
                lay(FLARE, -24, i * 4, 0, false)
            end
            for _, side in ipairs({ -3, 3 }) do
                local cx, cy = at(0, side)
                K.unit(t, cx, cy, z, h + math.pi / 2)
            end
        end
        table.insert(M.list, t)
        s.act = 0 -- surucu hemen yeni yola yonelsin
        return true
    end

    -- Kacan surucunun gidecegi nokta; tuzaga cok yaklasinca ya da gecince yok.
    function M.aim(s: any): (number?, number, number)
        for _, t in ipairs(M.list) do
            if t.sub == s and not t.hit and not t.over and (t.along == nil or t.along < -25) then
                return t.x, t.y, t.z
            end
        end
        return nil, 0, 0
    end

    local function finish(t: any, i: number)
        t.over = true
        table.remove(M.list, i)
        K.Map.drop(t.mark)
        for _, j in ipairs(t.jobs) do
            j.cancelled = true
        end
        for _, h in ipairs(t.props) do
            Props.drop(h)
        end
    end

    local function check(t: any, now: number)
        local s = t.sub
        local v = if s.result == nil and exists(s.ped) then K.vehicle_of(s.ped) else nil
        local x, y = pos(v)
        if v == nil or x == nil then
            return
        end
        local dx, dy = x - t.x, y - t.y
        local along, side = dx * t.fx + dy * t.fy, dx * math.cos(t.h) + dy * math.sin(t.h)
        local before = t.along
        t.along = along
        if before == nil then
            return
        end
        if before <= -25 and along > -25 then
            s.act = 0
        end
        local reach = if t.kind == "spike" then 3 else 11
        local crossed = (before < 0 and along >= 0) or math.abs(along) < reach
        if not crossed or math.abs(side) > 40 then
            return
        end
        t.hit = now
        if math.abs(side) > 8 then
            K.note(if t.kind == "spike" then "Şüpheli çivili şeridin etrafından dolandı" else "Şüpheli barikatın etrafından dolandı", "Telsiz")
        elseif K.chance(if t.kind == "spike" then 0.9 else 0.75) then
            K.burst(s, v)
            K.note(if t.kind == "spike" then "Çivili şerit isabet etti, lastikler patladı!" else "Şüpheli barikata çarptı!", "Telsiz")
        else
            K.note(if t.kind == "spike" then "Şüpheli çivili şeridi atlattı" else "Şüpheli barikatı aştı", "Telsiz")
        end
    end

    function M.tick()
        local now = K.now()
        for i = #M.list, 1, -1 do
            local t = M.list[i]
            if t.hit == nil then
                check(t, now)
            end
            if now - t.since > 80 or (t.hit ~= nil and now - t.hit > 25) or (t.sub.result ~= nil and now - t.since > 15) then
                finish(t, i)
            end
        end
    end

    function M.clear()
        for i = #M.list, 1, -1 do
            finish(M.list[i], i)
        end
    end
    return M
end
