-- Quetra FR: civili serit ve barikat
--
-- Kacan aracin onundeki yola gercek nesneler ve bir ekip araci konur, yeri haritada
-- isaretlenir ve kacan surucu o yola yonelir. Serit ancak uzerinden gecilince patlatir.

return function(K: any): any
    local nat, exists, pos, Props = K.nat, K.exists, K.pos, K.Props
    local M: { [string]: any } = { list = {}, searches = {} }
    local SPIKES = { "prop_am_ld_stinger_01a" } -- polis civili seridi: dort bolmeli, 1.84 m, uzun kenari y, dikenler yukari
    local BAR = { "prop_am_rebar_01a", "prop_am_wood_plank_01a" }
    local CONE = { "prop_am_roadcone_light_01a", "prop_am_roadcone_01a", "prop_am_roadcone_02a" }
    local GATE = { "prop_am_trafficbarricade_01a", "prop_am_trafficbarricade_02a", "prop_am_barrier_metal_01a" }
    local FLARE = { "prop_am_ped_flare_01a" }

    -- Nesneler ---------------------------------------------------------------------

    -- solid: araba carpabilir; degilse ustunden gecilir.
    local function put(t: any, names: { string }, x: number, y: number, h: number, solid: boolean, lift: number?)
        local model = Props.model(names)
        if model == nil then
            return
        end
        table.insert(t.jobs, Props.make(model, x, y, t.z, function(o)
            table.insert(t.props, o)
            nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", o, x, y, (K.ground_at(x, y, t.z) or t.z) + (lift or 0.03), false, false, false, 0.0)
            nat("ENTITY::SET_ENTITY_HEADING", "h,f32->", o, h)
            nat("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", o, true)
            nat("ENTITY::SET_ENTITY_VISIBLE", "h,b->", o, true)
            if not solid then
                nat("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", o, false, false, false)
            end
        end))
    end

    -- Tuzaklar -----------------------------------------------------------------------

    -- Yolun bu noktasindan, ayni gidis yonundeki komsu serit. Bolunmus yolda en yakin nokta karsi
    -- serit olabiliyor; tuzak o zaman ters tarafa kuruluyordu. Bulunamazsa yol iki yonludur.
    local function same_way(x: number, y: number, z: number, h: number, dx: number, dy: number): (number, number, number, number, boolean)
        if -math.sin(h) * dx + math.cos(h) * dy > 0.5 then
            return x, y, z, h, true
        end
        for _, side in ipairs({ 7, 11, 15, 20 }) do
            local nx, ny, nz, nh = K.road_node(x + dy * side, y - dx * side, z) -- sagdaki yol
            if nx ~= nil and math.abs(nz - z) < 3 and (nx - x) * dy - (ny - y) * dx > 3 and -math.sin(nh) * dx + math.cos(nh) * dy > 0.5 then
                return nx, ny, nz, nh, true
            end
        end
        return x, y, z, (if -math.sin(h) * dx + math.cos(h) * dy < 0 then h + math.pi else h), false
    end

    -- Yol aramasi. Hepsi tek karede yapilinca (en cok 260 yol sorgusu) oyun takiliyordu: her karede
    -- bir adim atilir, adim basina en cok 9 sorgu. Arama q icinde durur, sonuc q.found'a yazilir.
    local ANGLES, WIDE, REACH = { 0, 0.35, -0.35, 0.8, -0.8 }, { 0, 0.3, -0.3, 0.65, -0.65 }, { 1.0, 0.8, 1.3 }

    -- Aracin gittigi yolu adim adim izler; ekibin yetisecegi kadar ileride, onun seridinde bir nokta.
    -- Izlenecek yol kalmayinca true.
    local function follow_road(q: any): boolean
        local cx, cy, cz, dx, dy = q.cx, q.cy, q.cz, q.dx, q.dy
        local step = if q.wide then 26 else 14
        local best, best_v = nil, -math.huge
        for _, a in ipairs(ANGLES) do
            local c, s = math.cos(a), math.sin(a)
            local ax, ay = dx * c - dy * s, dx * s + dy * c
            local nx, ny, nz, h = K.road_node(cx + ax * step, cy + ay * step, cz)
            if nx ~= nil and math.abs(nz - cz) < 5 then
                local mx, my = nx - cx, ny - cy
                local len = math.sqrt(mx * mx + my * my)
                local onward = if len > 5 then (mx * dx + my * dy) / len else -1
                if len < 45 and onward > 0.5 then
                    local way = (-math.sin(h) * mx + math.cos(h) * my) / len
                    local v = onward + (if way > 0.5 then 0.6 else 0) - math.abs(a) * 0.3
                    if v > best_v then
                        best, best_v = { nx, ny, nz, h, mx / len, my / len, len }, v
                    end
                end
            end
        end
        if best == nil then
            if q.wide then
                return true
            end
            q.wide = true -- noktalar seyrek: sonraki karede daha uzaga bakilir
            return false
        end
        q.wide = false
        q.cx, q.cy, q.cz, q.dx, q.dy, q.gone, q.steps = best[1], best[2], best[3], best[5], best[6], q.gone + best[7], q.steps + 1
        local d = math.sqrt((q.cx - q.x) ^ 2 + (q.cy - q.y) ^ 2)
        if d > 75 then
            local px, py, pz, ph, ok = same_way(q.cx, q.cy, q.cz, best[4], q.dx, q.dy)
            if not ok then -- iki yonlu yolun ortasi: yonu gidise cevrilir
                ph = math.atan2(-q.dx, q.dy)
            end
            q.found = { px, py, pz, ph }
            if d >= q.far then
                return true
            end
        end
        return q.gone > 420 or q.steps >= 26
    end

    -- Yol izlenemediyse: dogrudan ileride bir yol noktasi. Bakilacak yer kalmayinca true.
    local function look_ahead(q: any): boolean
        q.ring = (q.ring or 0) + 1
        local k = REACH[q.ring]
        if k == nil then
            return true
        end
        for _, a in ipairs(WIDE) do
            local c, s = math.cos(a), math.sin(a)
            local nx, ny, nz, h = K.road_node(q.x + (q.fx * c - q.fy * s) * q.far * k, q.y + (q.fx * s + q.fy * c) * q.far * k, q.z)
            if nx ~= nil then
                local dx, dy = nx - q.x, ny - q.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d > 75 and d < 340 and dx * q.fx + dy * q.fy > d * 0.5 then
                    q.found = { same_way(nx, ny, nz, h, dx / d, dy / d) }
                    return true
                end
            end
        end
        return false
    end
    function M.active(kind: string): any
        for _, t in ipairs(M.list) do
            if t.kind == kind and not t.hit then
                return t
            end
        end
        return nil
    end

    -- Bulunan noktaya tuzagi kurar.
    local function build(kind: string, s: any, x: number, y: number, z: number, h: number): any
        local fx, fy = -math.sin(h), math.cos(h) -- yolun yonu, kacanin gidisine donuk
        local rx, ry = math.cos(h), math.sin(h) -- yolun eni
        local t: { [string]: any } = { kind = kind, x = x, y = y, z = z, h = h, fx = fx, fy = fy, sub = s, since = K.now(), props = {}, jobs = {} }
        local function at(ahead: number, side: number): (number, number)
            return x + fx * ahead + rx * side, y + fy * ahead + ry * side
        end
        local function lay(names: { string }, ahead: number, side: number, turn: number, solid: boolean, lift: number?)
            local px, py = at(ahead, side)
            put(t, names, px, py, h + turn, solid, lift)
        end
        t.mark = K.Map.place(x, y, z)
        if kind == "spike" then
            if Props.model(SPIKES) ~= nil then -- uc uca bes parca, yolu enlemesine kapatir
                for i = -2, 2 do
                    lay(SPIKES, 0, i * 1.84, math.pi / 2, false, 0.05)
                end
            else
                for i = -3, 3 do
                    lay(BAR, 0, i * 1.5, math.pi / 2, false)
                    lay(BAR, 0.35, i * 1.5, 0.5, false)
                end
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
        return t
    end

    -- s: kacan supheli. done: kurulunca tuzakla, uygun yol yoksa nil ile cagrilir.
    function M.lay(kind: string, s: any, done: (any) -> ())
        local v = K.vehicle_of(s.ped)
        local x, y, z = pos(v)
        local fx, fy = nil, nil
        if x ~= nil then
            fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", v)
        end
        if x == nil or type(fx) ~= "number" then
            done(nil)
            return
        end
        local n = math.max(0.01, math.sqrt(fx * fx + fy * fy))
        fx, fy = fx / n, fy / n
        table.insert(M.searches, {
            kind = kind, sub = s, veh = v, done = done, x = x, y = y, z = z, fx = fx, fy = fy, far = math.clamp(K.speed(v) * 7, 120, 230),
            cx = x, cy = y, cz = z, dx = fx, dy = fy, gone = 0, steps = 0, wide = false,
        })
    end

    -- Her karede: suren yol aramasini bir adim ilerletir.
    function M.frame()
        local q = M.searches[1]
        if q == nil then
            return
        end
        local lost = q.sub.result ~= nil or K.vehicle_of(q.sub.ped) ~= q.veh
        if not lost then
            if not q.straight then
                if not follow_road(q) then
                    return
                end
                q.straight = true
                if q.found == nil then
                    return
                end
            elseif not look_ahead(q) then
                return
            end
        end
        table.remove(M.searches, 1)
        local f, x, y = q.found, pos(q.veh)
        -- arama surerken arac ilerledi: nokta hala yeterince uzakta olmali
        if lost or f == nil or x == nil or (f[1] - x) ^ 2 + (f[2] - y) ^ 2 < 45 ^ 2 then
            q.done(nil)
        else
            q.done(build(q.kind, q.sub, f[1], f[2], f[3], f[4]))
        end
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

    -- Oyuncu da serdigi seridin ustunden gecerse lastikleri patlar.
    local function check_player(t: any)
        local v = K.P.veh
        local x, y, z = pos(v)
        if t.kind ~= "spike" or t.stepped or x == nil then
            t.mine = nil
            return
        end
        local dx, dy = x - t.x, y - t.y
        local along, side = dx * t.fx + dy * t.fy, dx * math.cos(t.h) + dy * math.sin(t.h)
        local before = t.mine
        t.mine = along
        if before ~= nil and (before < 0) ~= (along < 0) and math.abs(along - before) < 40 and math.abs(side) < 5 and math.abs(z - t.z) < 4 then
            t.stepped = true
            K.pop(v)
            K.note("Çivili şeride bastın, lastiklerin patladı!", "Telsiz", "bad")
        end
    end

    function M.tick()
        local now = K.now()
        for i = #M.list, 1, -1 do
            local t = M.list[i]
            check_player(t)
            if t.hit == nil then
                check(t, now)
            end
            if now - t.since > 80 or (t.hit ~= nil and now - t.hit > 25) or (t.sub.result ~= nil and now - t.since > 15) then
                finish(t, i)
            end
        end
    end

    function M.clear()
        M.searches = {}
        for i = #M.list, 1, -1 do
            finish(M.list[i], i)
        end
    end
    return M
end
