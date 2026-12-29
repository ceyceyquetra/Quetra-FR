-- Quetra FR: uniformayla gelen techizat
--
-- Uniforma giyilince karakterin kendi atesli ve yakin dovus silahlari envanterden silinir
-- (dolu bir yuva birimin tabancasina engel oluyordu), sonra birimin silahlari dolu sarjor ve
-- yedek mermiyle verilir. Uzun namlulu yalnizca SWAT uniformasindadir. El bombasi, durbun,
-- kamera gibi esyalara dokunulmaz.

return function(K: any): any
    local nat, P = K.nat, K.P
    local M: { [string]: any } = { jobs = {}, lent = {}, later = {}, look = 0 }

    local PISTOL, TASER, BATON, TORCH, PUMP, CARBINE = 0x5875B5DC, 0xF591E1D5, 0x304358ED, 0xEBA4BBDE, 0xF238661C, 0x298D4E30
    local HEAVY = { CARBINE, PUMP }
    local PATROL = { TASER, BATON, TORCH, PISTOL }
    local NAKED = 0x5595784F
    -- sarjor (oyun soylemezse) ve yedek sarjor sayisi
    local CLIP = { [PISTOL] = { 12, 7 }, [TASER] = { 12, 5 }, [PUMP] = { 5, 9 }, [CARBINE] = { 30, 7 } }

    local function hash(name: string): number
        local h = vise.joaat(name)
        return if h < 0 then h + 4294967296 else h
    end
    local DEFAULT = hash("default")

    -- Karakterde bulunabilecek silahlar: "weaponspec_<tur>_<ad>_<cesit>"
    local KINDS = {
        pistol = "civilian fiftycal military military_burst polymer polymer_auto service tactical",
        revolver = "civilian compact heavy long magnum",
        shotgun = "assault auto combat double double_short pumpaction pumpaction_short sbs semiauto",
        smg = "assault combatpdw compact compact_short heavy machine micro tactical",
        autorifle = "assault assault_short battle bullpup carbine special",
        tacrifle = "carbine hunting marksman sporting",
        sniper = "country heavy hunter service",
        heavy = "combatmg gpmg",
        launched = "compactgl grenade rpg speargun",
        special = "flaregun stungun",
        melee = "bat bat_metal baton crowbar hammer katana knife knife_combat knife_edc knife_fillet knife_survival knife_switchblade knife_folding knife_spring knuckle machete poolcue sledgehammer",
    }
    local VARIANT = { short = true, burst = true, auto = true, metal = true, combat = true, edc = true, fillet = true, survival = true, switchblade = true }
    local OWN: { number } = { PISTOL, TASER, BATON, PUMP, CARBINE }
    for kind, names in pairs(KINDS) do
        for _, n in ipairs(string.split(names, " ")) do
            local tail = string.match(n, "_(%a+)$")
            table.insert(OWN, hash("weaponspec_" .. kind .. "_" .. n .. (if tail ~= nil and VARIANT[tail] then "" else "_default")))
        end
    end

    local function got(weapon: number): boolean
        return nat("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", P.ped, weapon, 0, false) == true
    end
    local function draw(weapon: number, how: number?)
        nat("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", P.ped, weapon, true, 0, false, false, how or 4)
    end
    -- fit 0: yer varsa kusan, 3: kusanmadan sakla
    local function give(weapon: number, fit: number)
        nat("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", P.ped, weapon, 1, fit)
    end
    local function held(): number
        local out = buffer.create(16)
        nat("WEAPON::GET_CURRENT_PED_WEAPON", "h,buf,i32,b->b", P.ped, out, 0, false)
        return buffer.readu32(out, 0)
    end
    -- Eldeki silahin envanter numarasi; elde istenen silah yoksa nil
    local function in_hand(weapon: number): buffer?
        local guid = buffer.create(16)
        if nat("WEAPON::_GET_CURRENT_PED_WEAPON_GUID", "h,buf->b", P.ped, guid) ~= true then
            return nil
        end
        local w = nat("WEAPON::_GET_WEAPONTYPE_OF_PED_WEAPON_GUID", "h,buf->u32", P.ped, guid)
        return if w == weapon or held() == weapon then guid else nil
    end
    function M.empty_hands()
        draw(NAKED)
    end

    local function heavy(w: number): boolean
        return w == CARBINE or w == PUMP
    end
    M.heavy = heavy

    local function wanted(u: any): { number }
        if u == nil or u.gear == "none" then
            return {}
        elseif u.gear == "plain" then
            return { TASER, PISTOL }
        elseif u.swat then
            return { TASER, TORCH, PISTOL, PUMP, CARBINE }
        end
        return PATROL
    end
    local function add(kind: string, w: number)
        table.insert(M.jobs, { kind = kind, weapon = w })
    end

    -- u: giyilen uniforma; nil: kendi kiyafeti
    function M.wear(u: any)
        table.clear(M.jobs)
        table.clear(M.later)
        local kit = wanted(u)
        if #kit > 0 then
            for _, w in ipairs(OWN) do
                if not table.find(kit, w) then
                    add("take", w)
                end
            end
            table.insert(M.jobs, { kind = "check", kit = kit })
        else
            for _, w in ipairs(HEAVY) do
                if M.lent[w] then
                    add("take", w)
                end
            end
        end
        for _, w in ipairs(kit) do
            add("give", w)
        end
        M.told = #kit > 0
    end
    -- Dolaptan: verir ya da mermisini tamamlar.
    function M.hand(w: number)
        add("give", w)
    end

    local function clip_size(w: number): number
        local size = nat("WEAPON::GET_MAX_AMMO_IN_CLIP", "h,u32->i32", P.ped, w)
        return if type(size) == "number" and size > 0 and size < 500 then size else CLIP[w][1]
    end
    -- Yedek mermi: silahin elde olmasi gerekmez. true: envanterde yeterince var
    local function reserve(w: number): boolean
        local kind = nat("WEAPON::GET_PED_AMMO_TYPE_FROM_WEAPON", "h,u32->u32", P.ped, w)
        if type(kind) ~= "number" or kind == 0 then
            kind = nat("WEAPON::_GET_DEFAULT_AMMO_TYPE_FOR_WEAPON", "u32->u32", w)
        end
        if type(kind) ~= "number" or kind == 0 then
            vise.log(string.format("quetra_fr: mermi turu yok: %08X", w))
            return false
        end
        local want = clip_size(w) * CLIP[w][2]
        local has = nat("WEAPON::GET_PED_AMMO_BY_TYPE", "h,u32->i32", P.ped, kind) or 0
        if has >= want then
            return true
        end
        nat("WEAPON::SET_PED_AMMO_BY_TYPE", "h,u32,i32,u32->", P.ped, kind, want, DEFAULT)
        local after = nat("WEAPON::GET_PED_AMMO_BY_TYPE", "h,u32->i32", P.ped, kind) or 0
        vise.log(string.format("quetra_fr: muhimmat %08X tur %08X: %d -> %d (istenen %d)", w, kind, has, after, want))
        return after > has or after >= clip_size(w)
    end
    local function in_clip(guid: buffer): number
        local out = buffer.create(16)
        nat("WEAPON::GET_AMMO_IN_CLIP_BY_INVENTORY_UID", "h,buf,buf->b", P.ped, out, guid)
        return buffer.readi32(out, 0)
    end
    -- Dolu sarjor. Silah eldeyken cagrilir.
    local function load(w: number, guid: buffer)
        local size, before = clip_size(w), in_clip(guid)
        if before < size then
            nat("WEAPON::SET_AMMO_IN_CLIP", "h,buf,i32->b", P.ped, guid, size)
            if in_clip(guid) < size then
                nat("WEAPON::_RELOAD_PED_WEAPON_BY_GUID", "h,buf->b", P.ped, guid)
            end
            if in_clip(guid) < 1 then
                nat("WEAPON::_REFILL_AMMO_IN_CURRENT_PED_WEAPON", "h->b", P.ped)
            end
        end
        vise.log(string.format("quetra_fr: sarjor %08X: %d -> %d / %d", w, before, in_clip(guid), size))
    end
    -- Yedek hic verilemediyse sok tabancasi yine de bos kalmasin
    local function endless(w: number)
        if w == TASER then
            nat("WEAPON::SET_PED_INFINITE_AMMO", "h,b,u32->", P.ped, true, w)
            vise.log("quetra_fr: sok tabancasina sinirsiz kartus")
        end
    end

    -- true: is bitti
    local STEP: { [string]: (any, number) -> boolean } = {}
    function STEP.give(j: any, now: number): boolean
        if j.full ~= nil then -- oyun sarjoru geri bosaltmis olabilir: bir daha bakilir
            if now < j.full then
                return false
            end
            local guid = in_hand(j.weapon)
            if guid ~= nil and in_clip(guid) < clip_size(j.weapon) then
                load(j.weapon, guid)
            end
            return true
        elseif j.drawn ~= nil then -- sarjor icin ele alindi
            local guid = in_hand(j.weapon)
            if guid ~= nil then
                load(j.weapon, guid)
                j.full = now + 0.6
                return false
            elseif now < j.drawn then
                if j.again ~= nil and now > j.again then
                    j.again = nil
                    draw(j.weapon, 0)
                end
                return false
            end
            vise.log(string.format("quetra_fr: silah ele alinamadi: %08X, elde %08X", j.weapon, held()))
            M.later[j.weapon] = true -- oyuncu kendisi cekince doldurulur
            return true
        end
        if got(j.weapon) then
            if j.at ~= nil and heavy(j.weapon) then
                M.lent[j.weapon] = true
            end
            if CLIP[j.weapon] == nil then
                return true
            end
            if not reserve(j.weapon) then
                endless(j.weapon)
            end
            j.again, j.drawn = now + 1.2, now + 2.5
            draw(j.weapon)
            return false
        elseif j.at == nil then
            j.at, j.fit = now + 1.2, 0
            give(j.weapon, 0)
            return false
        elseif now < j.at then
            return false
        elseif j.fit == 0 then
            j.at, j.fit = now + 1.2, 3
            give(j.weapon, 3)
            return false
        end
        vise.log(string.format("quetra_fr: techizat verilemedi: %08X", j.weapon))
        return true
    end
    -- silah ele alinir, elde gercekten o varsa envanterden silinir
    function STEP.take(j: any, now: number): boolean
        if not got(j.weapon) then
            M.lent[j.weapon] = nil
            return true
        elseif j.at == nil then
            j.at = now + 1.5
            draw(j.weapon)
            return false
        end
        local guid = if j.gone then nil else in_hand(j.weapon)
        if guid ~= nil then
            nat("WEAPON::_REMOVE_WEAPON_FROM_PED_BY_GUID", "h,buf,u32->i32", P.ped, guid, DEFAULT)
            j.gone = true
            M.lent[j.weapon] = nil
            return false
        elseif now < j.at then
            return false
        end
        vise.log(string.format("quetra_fr: silah silinemedi: %08X", j.weapon))
        return true
    end
    -- Tek tek silinemeyen kaldiysa oyunun toplu silme cagrisi
    function STEP.check(j: any, _: number): boolean
        for _, w in ipairs(OWN) do
            if not table.find(j.kit, w) and got(w) then
                vise.log("quetra_fr: silahlar toplu siliniyor")
                for kind = 1, 3 do
                    nat("WEAPON::_REMOVE_PED_WEAPONS_OF_TYPE", "h,i32,u64->", P.ped, kind, "0x0000000000000000")
                end
                break
            end
        end
        return true
    end

    function M.tick()
        if M.jobs[1] == nil and next(M.later) ~= nil and P.ped ~= nil and K.now() >= M.look then
            M.look = K.now() + 0.3
            for w in pairs(M.later) do
                local guid = in_hand(w)
                if guid ~= nil then
                    M.later[w] = nil
                    reserve(w)
                    load(w, guid)
                    break
                end
            end
        end
        if M.jobs[1] == nil or P.ped == nil or P.veh ~= nil then
            return -- aractayken bekler
        end
        for _ = 1, 8 do -- karakterde olmayan silahlar hizla gecilir
            local j = M.jobs[1]
            if j == nil or not STEP[j.kind](j, K.now()) then
                break
            end
            table.remove(M.jobs, 1)
        end
        if #M.jobs == 0 then
            draw(NAKED)
            if M.told then
                M.told = nil
                K.note("Teçhizatın hazır", "Ekipman", "ok")
            end
        end
    end
    return M
end