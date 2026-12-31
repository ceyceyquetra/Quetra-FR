-- Quetra FR: vurulup yere dusen ama olmeyen supheliler
--
-- Yaralanip savasamaz hale gelen kisi (nisangah sari) etkisiz sayilir: olmesi gerekmez.
-- Once oyunun kendi yarali durumlarina bakilir. Bunlar her yaraliyi gostermedigi icin yarali bir
-- saldirganin yerde yatip ates etmedigi de olculur.

return function(K: any): any
    local nat, S = K.nat, K.S
    local M: { [string]: any } = { told = 0 }

    local KNOWN, LYING, STUN = 0.6, 3.5, 8 -- saniye: oyun soyluyorsa, yalniz yatiyorsa, sok sonrasi bekleme
    local FIGHTER = { hostile = true, fleeing = true, hands = true }

    local function bone_z(ped: any, name: string): number?
        local key = vise.joaat(name)
        local i = nat("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", ped, if key < 0 then key + 4294967296 else key)
        if type(i) ~= "number" or i < 0 then
            return nil
        end
        local x, y, z = nat("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", ped, i)
        local px, py, pz = K.pos(ped)
        if type(x) ~= "number" or px == nil or math.abs(x - px) + math.abs(y - py) + math.abs(z - pz) > 5 then
            return nil -- okunamadi
        end
        return z
    end
    -- Bas, ayaktan ne kadar yukarida (m); okunamazsa nil
    local function height(ped: any): number?
        local a, b = bone_z(ped, "SKEL_Head"), bone_z(ped, "SKEL_L_Foot")
        return if a ~= nil and b ~= nil then a - b else nil
    end
    local function lying(ped: any): boolean
        local h = height(ped)
        return h ~= nil and h < 0.6
    end

    -- Oyun "yerde" ya da "baygin" diyorsa gercekten yatiyor mu, ayrica bakilir: sendeleyen birine de
    -- bunu soyleyebiliyor, o zaman ihbar ortada kimse vurulmadan kapaniyordu.
    local SOFT = { yerde = true, baygin = true }
    local function state_of(ped: any): string?
        local why = K.state(ped)
        if why ~= nil and SOFT[why] and K.vehicle_of(ped) == nil then
            local h = height(ped)
            if h ~= nil and h >= 0.6 then
                return nil
            end
        end
        return why
    end

    -- Supheli etkisiz mi? s.falling: yere dustu, destek ates etmesin.
    function M.check(s: any): boolean
        local now, ped = K.now(), s.ped
        if s.extra or s.hurt or K.held(s.state) then
            s.falling = nil
            return false
        end
        if FIGHTER[s.state] and K.stunned(ped) then
            s.stun_at = now
        end
        if now - (s.stun_at or -99) <= STUN then -- sok yiyen yatar ama yarali degildir: kelepcelenir
            s.falling = nil
            return false
        end
        local why = state_of(ped)
        local wait = if why ~= nil and SOFT[why] then 2.5 else KNOWN
        if why == nil and FIGHTER[s.state] and K.vehicle_of(ped) == nil then
            local left = K.health(ped)
            if left < 0.95 then
                if nat("PED::IS_PED_SHOOTING", "h->b", ped) ~= true and lying(ped) then
                    why, wait = "yatiyor", LYING
                end
            end
            if why == nil and left < 0.6 and s.state == "hostile" and not s.probed and M.told < 8 then
                s.probed, M.told = true, M.told + 1
                vise.log(string.format("quetra_fr: yarali saldirgan ayakta: can %.2f, bas-ayak %.2f", left, height(ped) or -1))
            end
        end
        if why == nil then
            s.falling = nil
            return false
        end
        s.falling = s.falling or now
        if now - s.falling < wait then
            return false
        end
        s.falling = nil
        vise.log(string.format("quetra_fr: supheli etkisiz: %s, can %.2f, durum %s", why, K.health(ped), s.state))
        return true
    end

    -- Yaralanip birakilan biri ayaga kalkarsa yeniden supheli olur ve teslim olur.
    function M.tick()
        local now = K.now()
        for i = #S.bodies, 1, -1 do
            local b = S.bodies[i]
            if b.sub ~= nil and not b.busy and not b.saved and K.alive(b.ped) then
                if state_of(b.ped) ~= nil or height(b.ped) == nil or lying(b.ped) then
                    b.up_at = nil
                else
                    b.up_at = b.up_at or now
                    if now - b.up_at > 2 then
                        M.rise(b)
                    end
                end
            end
        end
    end
    function M.rise(b: any)
        local i = table.find(S.bodies, b)
        if i ~= nil then
            table.remove(S.bodies, i)
        end
        K.back(b.sub)
        K.note("Yaralı kalktı, teslim oluyor", "Telsiz")
    end
    -- Oyuncu yerdeki supheliye ilk yardim yapti mi?
    function M.of(ped: any): any
        for _, b in ipairs(S.bodies) do
            if b.ped == ped and b.sub ~= nil then
                return b
            end
        end
        return nil
    end
    return M
end
