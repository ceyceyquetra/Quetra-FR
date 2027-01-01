-- Quetra FR: yaka telsizi ve sesli ikaz

return function(K: any): any
    local nat, P, Motion = K.nat, K.P, K.Motion
    local M: { [string]: any } = { until_at = 0 }

    local HOLD = 2.7 -- saniye
    -- Hareketin oynayacagi vucut bolumu (oyunun kendi maskeleri). Once yalniz telsize
    -- giden kol. Duzgun calismayan elenir, siradaki denenir.
    local function side(letter: string, list: any): any
        return {
            try = 1, list = list, hand = "SKEL_" .. string.upper(letter) .. "_Hand",
            filters = { "bonemask_armonly_" .. letter, "bonemask_upperonly", "upperbodyfixup_filter", "upperbody_filter" },
        }
    end
    local RIGHT, LEFT = side("r", Motion.RADIO), side("l", Motion.RADIO_L)
    local S = RIGHT -- telsize giden el

    local function key_of(name: string): number
        local h = vise.joaat(name)
        return if h < 0 then h + 4294967296 else h
    end
    local function pick_filter(s: any)
        local name = s.filters[s.try]
        s.list[1].filter = if name ~= nil then key_of(name) else nil
    end
    pick_filter(RIGHT)
    pick_filter(LEFT)
    -- Sag elde silah ya da el radari (M.full) varsa sol el
    local function pick_side()
        local busy = M.full or nat("WEAPON::IS_PED_ARMED", "h,i32->b", P.ped, 7) == true
        S = if busy or RIGHT.off or not Motion.has(Motion.RADIO) then LEFT else RIGHT
    end

    -- Oyuncu yurumek istiyor mu?
    local function wants(): boolean
        for _, key in ipairs({ "W", "A", "S", "D" }) do
            local ok, on = pcall(vise.input.is_down, key)
            if ok and on == true then
                return true
            end
        end
        local ok, x, y = pcall(function()
            return vise.input.pad_axis("LX"), vise.input.pad_axis("LY")
        end)
        return ok and type(x) == "number" and type(y) == "number" and x * x + y * y > 0.12
    end

    local function able(): boolean
        if P.ped == nil or P.veh ~= nil or M.blocked then -- blocked: elinde tablet var
            return false
        end
        pick_side()
        return not S.off and nat("PED::_IS_PED_AIMING", "h->b", P.ped) ~= true
            and not (S.filters[S.try] == nil and wants()) -- hicbir maske ise yaramadiysa hareket yalniz dururken
    end

    local function heading(): number
        return nat("ENTITY::GET_ENTITY_HEADING", "h->f32", P.ped) or 0
    end
    local function begin(until_at: number)
        M.until_at, M.stuck_at = until_at, nil
        M.see = { t = 0, push = 0, walk = 0, back = 0, lo = math.huge, hi = 0, h = heading() }
    end

    -- Telsizle konusma: el yakadaki telsize gider. Eline ayrica bir telsiz verilmez.
    function M.radio()
        if able() then
            begin(K.now() + HOLD)
            Motion.play(P.ped, S.list, HOLD)
        end
    end
    -- Konusma tusu basili oldugu surece.
    function M.talk(on: boolean)
        if on and able() then
            M.talking = true
            begin(math.huge)
            Motion.play(P.ped, S.list)
        elseif not on and M.talking then
            M.talking, M.until_at = nil, 0
            Motion.stop(P.ped)
        end
    end

    -- Kemigin dunyadaki yeri; bulunamazsa nil.
    local bones: { [string]: any } = {}
    local function bone(name: string): (number?, number, number)
        if bones.ped ~= P.ped then
            bones = { ped = P.ped }
        end
        if bones[name] == nil then
            bones[name] = nat("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", P.ped, key_of(name)) or -1
        end
        if bones[name] < 0 then
            return nil, 0, 0
        end
        local x, y, z = nat("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", P.ped, bones[name])
        if type(x) ~= "number" or x == 0 then
            return nil, 0, 0
        end
        return x, y, z
    end

    -- Bu maske olmadi: hareketi hemen birak, siradakine gec.
    local function drop(why: string)
        local name = S.filters[S.try]
        vise.log("quetra_fr: telsiz hareketi " .. why .. ": " .. (name or "maskesiz"))
        if name == nil then
            S.off = true
        end
        S.try += 1
        M.until_at, M.stuck_at = 0, nil
        pick_filter(S)
        Motion.stop(P.ped)
    end

    -- Hareket ilk oynadiginda bakar: karakter ters donuyor mu, el yakaya cikiyor mu, bacaklar yuruyor mu?
    function M.tick(dt: number)
        local now, see = K.now(), M.see
        if S.proved or S.off or see == nil or P.ped == nil or P.veh ~= nil then
            return
        elseif M.stuck_at ~= nil then -- hareket kesilince yurudu mu? Duvara yaslanmis da olabilir
            if K.speed(P.ped) > 0.8 then
                drop("yurumeyi kesiyor")
            elseif now - M.stuck_at > 1.5 then
                M.stuck_at = nil
            end
            return
        elseif now >= M.until_at then
            return
        end
        local going = wants()
        if going and S.filters[S.try] == nil then
            M.until_at = 0
            Motion.stop(P.ped)
            return
        elseif not Motion.active(P.ped) then
            return -- henuz baslamadi ya da klip bitti
        end
        see.t += dt
        local h, v = heading(), K.speed(P.ped)

        -- omuzlarin baktigi yon karakterin yonunun tersi mi, karakter kendiliginden dondu mu?
        local lx, ly = bone("SKEL_L_UpperArm")
        local rx, ry = bone("SKEL_R_UpperArm")
        local reversed = lx ~= nil and rx ~= nil and (rx - lx) * math.cos(h) + (ry - ly) * math.sin(h) < -0.08
        local spun = see.t < 0.7 and not going and v < 0.3 and math.cos(h - see.h) < 0.3
        see.back = if reversed or spun then see.back + dt else 0
        if see.back > 0.12 then
            drop("karakteri donduruyor")
            return
        end

        local _, _, hand = bone(S.hand)
        local _, _, z = K.pos(P.ped)
        if hand ~= 0 and hand - z > 0.25 then
            see.up = true
        elseif hand ~= 0 and see.t > 0.9 and not see.up then
            drop("kolu oynatmiyor")
            return
        end

        if not going then
            see.push = 0
        elseif v > 0.8 then
            see.push = 0
            see.walk += dt
            local ax, ay, az = bone("SKEL_L_Foot")
            local bx, by, bz = bone("SKEL_R_Foot")
            if ax ~= nil and bx ~= nil then
                local d = math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2)
                see.lo, see.hi = math.min(see.lo, d), math.max(see.hi, d)
            end
            if see.walk > 1.2 then
                if see.hi > 0 and see.hi - see.lo < 0.12 then
                    drop("bacaklari donduruyor")
                elseif see.up or hand == 0 then
                    S.proved = true
                    vise.log("quetra_fr: yururken telsiz calisiyor: " .. (S.filters[S.try] or "maskesiz"))
                end
            end
        else
            see.push += dt
            if see.push > 0.45 and v < 0.4 then
                M.until_at, M.stuck_at = 0, now
                Motion.stop(P.ped)
            end
        end
    end

    function M.clear()
        M.talking, M.until_at, M.stuck_at = nil, 0, nil
    end

    -- Sesli ikaz -------------------------------------------------------------------

    M.WARN = { "Polis! Dur! Ellerini kaldır!", "Dur! Polis! Eller yukarı!", "Kaçma! Teslim ol! Ellerini kaldır!" }

    function M.shout()
        K.say("Sen", M.WARN[math.random(#M.WARN)], nil, { now = true })
    end
    return M
end
