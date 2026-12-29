-- Quetra FR: ortak secimi ve oyunun kendi polisleri

return function(K: any): any
    local nat, S, P, row, note, Task = K.nat, K.S, K.P, K.row, K.note, K.Task
    local M: { [string]: any } = { MOST = 6, tamed = {} }

    -- { ad, modeller, uzun namlulu mu }
    M.TYPES = {
        { "Devriye", nil },
        { "Vice Beach polisi (erkek)", { "s_m_x_vb_policeambient_00" } },
        { "Vice Beach polisi (kadın)", { "s_f_x_vb_policeambient_00" } },
        { "Leonard şerifi (erkek)", { "s_m_x_lc_policeambient_00" } },
        { "Leonard şerifi (kadın)", { "s_f_x_lc_policeambient_00" } },
        { "KC polisi (erkek)", { "s_m_x_kc_policeambient_00" } },
        { "KC polisi (kadın)", { "s_f_x_kc_policeambient_00" } },
        { "Port Gellhorn polisi (erkek)", { "s_m_x_pg_policeambient_00" } },
        { "Port Gellhorn polisi (kadın)", { "s_f_x_pg_policeambient_00" } },
        { "Uzman ekipler", nil },
        { "Motorize polis (erkek)", { "s_m_x_vc_policebike_00", "s_m_x_vb_policebike_00" } },
        { "Motorize polis (kadın)", { "s_f_x_vc_policebike_00", "s_f_x_vb_policebike_00" } },
        { "Plaj polisi (erkek)", { "s_m_x_vb_policebeach_00" } },
        { "Plaj polisi (kadın)", { "s_f_x_vb_policebeach_00" } },
        { "Havalimanı polisi (erkek)", { "s_m_x_vd_policeairport_00" } },
        { "Havalimanı polisi (kadın)", { "s_f_x_vd_policeairport_00" } },
        { "Park korucusu", { "s_m_x_aa_parkranger_00", "s_f_x_aa_parkranger_00" } },
        { "Sivil dedektif", { "a_m_m_aa_corporate_formal_mixed_high_00" } },
        { "SWAT", nil },
        { "SWAT zırhlı (ağır)", { "s_m_x_aa_armoredswat_00" }, true },
        { "SWAT hafif zırhlı", { "s_m_x_aa_lightarmoredswat_00" }, true },
        { "Vice City SWAT", { "s_m_x_vc_tacticallight_00" }, true },
        { "Vice Beach SWAT", { "s_m_x_vb_tacticallight_00" }, true },
        { "Leonard SWAT (ağır)", { "s_m_x_lc_tacticalheavy_00" }, true },
        { "Havalimanı SWAT", { "s_m_x_vd_policeairporttacticallight_00" }, true },
        { "Sahil güvenlik taktik", { "s_m_x_aa_coastguardtacticallight_00" }, true },
    }

    -- Oyunun polis modelleri: s_<cinsiyet>_x_<bolge>_<tur>_00
    local COPS: { [string]: boolean } = {}
    for _, area in ipairs({ "aa", "ab", "bv", "ca", "ha", "kc", "kl", "lc", "lx", "mc", "pg", "vb", "vc", "vd", "wb", "ws" }) do
        for _, kind in ipairs({ "policeambient", "policebike", "policebeach", "policeairport", "policeboat", "policedispatch", "tacticallight",
            "tacticalheavy", "policelighttactical", "policeairporttacticallight", "armoredswat", "lightarmoredswat", "parkranger" }) do
            for _, sex in ipairs({ "m", "f" }) do
                COPS[string.upper(vise.mm3_64(string.format("s_%s_x_%s_%s_00", sex, area, kind)))] = true
            end
        end
    end
    local function is_cop(ped: any): boolean
        local model = nat("ENTITY::GET_ENTITY_MODEL", "h->u64", ped)
        return model ~= nil and COPS[string.upper(tostring(model))] == true
    end
    M.is_cop = is_cop

    function M.list(): { any }
        local out = {}
        for _, o in ipairs(S.officers) do
            if o.partner then
                table.insert(out, o)
            end
        end
        return out
    end
    -- Ekipman menusunde gorunen kisa ozet
    function M.summary(): string?
        local l = M.list()
        return if #l == 0 then nil elseif #l == 1 then l[1].kind else #l .. " kişi"
    end

    local function part(o: any)
        o.partner, o.off = nil, true -- siradaki turda yola cikar
    end
    function M.dismiss(o: any)
        K.say("Sen", "Teşekkürler ortak, gidebilirsin.")
        part(o)
        note(o.kind .. " devriyeden ayrıldı", "Ortak")
    end
    local function dismiss_all()
        K.say("Sen", "Teşekkürler arkadaşlar, gidebilirsiniz.")
        for _, o in ipairs(M.list()) do
            part(o)
        end
        note("Bütün ortakların devriyeden ayrıldı", "Ortak")
    end

    -- Yolda olanlar: S.partner_wait, her biri icin vazgecme ani
    local function coming(): number
        local w = S.partner_wait or {}
        for i = #w, 1, -1 do
            if K.now() > w[i] then
                table.remove(w, i)
            end
        end
        S.partner_wait = w
        return #w
    end

    local function full(): boolean
        if #M.list() + coming() < M.MOST then
            return false
        end
        note("En fazla " .. M.MOST .. " ortağın olabilir, önce birini gönder")
        return true
    end

    local function join(ped: any, kind: string)
        Task.friend(ped)
        table.insert(S.officers, { ped = ped, since = K.now(), act = 0, partner = true, kind = kind })
        K.greet(ped)
        if #M.list() == 4 then
            note("Araca seninle birlikte 3 ortak sığar, diğerleri sen inince yanına gelir", "Ortak")
        end
    end

    -- Pesinden gelme ve araca binme -------------------------------------------------

    local SEAT_FREE = "0x355B131B1FAD3E4E"
    local function free_seat(o: any): number?
        for seat = 0, 2 do
            if (seat == 0 or not K.suspect_aboard()) and nat(SEAT_FREE, "h,i32->b", P.veh, seat) == true then
                local taken = false
                for _, p in ipairs(M.list()) do
                    taken = taken or (p ~= o and p.boarding == P.veh and p.seat == seat)
                end
                if not taken then
                    return seat
                end
            end
        end
        return nil
    end

    -- Supheliye yer acmak icin arka koltuktaki ortagi indirir; bosalan koltuk.
    function M.make_room(veh: any): number?
        for _, seat in ipairs({ 2, 1 }) do
            for _, o in ipairs(M.list()) do
                if K.seat_ped(veh, seat) == o.ped then
                    o.boarding, o.seat = nil, nil
                    Task.leave_car(o.ped)
                    return seat
                end
            end
        end
        return nil
    end

    function M.follow(o: any)
        local now, ride, d = K.now(), K.vehicle_of(o.ped), K.dist_to(o.ped)
        if o.stay then
            if ride ~= nil and ride == P.veh then
                Task.leave_car(o.ped)
            end
            return
        end
        if P.veh ~= nil then
            if ride == P.veh then
                o.boarding = nil
            elseif ride ~= nil then
                Task.leave_car(o.ped)
            elseif o.boarding ~= P.veh or o.seat == nil then
                o.seat = free_seat(o)
                if o.seat ~= nil and d < 60 then
                    o.boarding, o.board_at = P.veh, now
                    Task.enter(o.ped, P.veh, o.seat)
                else
                    o.boarding = nil
                end
            elseif now - o.board_at > 7 then
                if d < 60 and nat(SEAT_FREE, "h,i32->b", P.veh, o.seat) == true then
                    Task.put_in(o.ped, P.veh, o.seat)
                end
                o.boarding = nil
            end
            return
        end
        o.boarding, o.seat = nil, nil
        if ride ~= nil then
            Task.leave_car(o.ped)
            return
        end
        local i = table.find(M.list(), o) or 1
        if d > 70 then -- araca sigmayip geride kalan: arkandan yetisir
            local side = (i % 2 * 2 - 1) * (1 + i * 0.6)
            local x, y = P.x - P.fx * (9 + i) + P.fy * side, P.y - P.fy * (9 + i) - P.fx * side
            local z = K.ground_at(x, y, P.z)
            if z ~= nil then
                nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", o.ped, x, y, z + 1.0, false, false, false, 0.0)
                Task.go_to(o.ped, P.ped, 2.4 + i * 0.7, 2.0)
            end
        elseif d > 4.5 + i * 0.7 then
            Task.go_to(o.ped, P.ped, 2.4 + i * 0.7, if d > 12 then 3.0 else 1.5)
        end
    end

    function M.call(t: any)
        if full() then
            return
        end
        local n = #M.list() + coming()
        local mine = K.now() + 25
        table.insert(S.partner_wait, mine)
        note(t[1] .. " geliyor", "Ortak")
        K.say("Merkez", "Anlaşıldı, ortağın yola çıktı.")
        local side = (n % 3 - 1) * 1.6 -- yan yana dizilsinler
        K.spawn(t[2], P.x - P.fx * (5 + n) + P.fy * side, P.y - P.fy * (5 + n) - P.fx * side, P.z, function(ped)
            local i = table.find(S.partner_wait or {}, mine)
            if i ~= nil then
                table.remove(S.partner_wait, i)
            end
            if ped ~= nil and K.is_ours(ped) then
                return
            elseif ped == nil then
                note("Ortak gelemedi, biraz sonra tekrar dene")
                return
            end
            K.arm(ped)
            if t[3] then
                nat("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", ped, K.carbine, 1)
                nat("WEAPON::_SET_PED_INFINITE_AMMO_ALL", "h,b->", ped, true)
            end
            join(ped, t[1])
        end)
    end

    local function cop_on_foot(ped: any): boolean
        return not K.is_ours(ped) and not K.is_subject(ped) and K.alive(ped) and is_cop(ped) and K.vehicle_of(ped) == nil
    end

    -- En yakin yaya polis (15 m)
    local function nearest_cop(): any
        local best, best_d = nil, 15
        for _, h in ipairs(K.peds_around()) do
            local d = K.dist_to(h)
            if d < best_d and cop_on_foot(h) then
                best, best_d = h, d
            end
        end
        return best
    end

    function M.recruit(ped: any)
        if not cop_on_foot(ped) then
            note("Bu polis artık müsait değil")
            return
        elseif full() then
            return
        end
        K.claim(ped)
        Task.clear(ped)
        K.say("Sen", "Benimle gel, yardımın lazım.")
        join(ped, "Bölge polisi")
    end

    function M.page(): (string, { any })
        local list, mates, kinds = {}, M.list(), {}
        if #mates > 0 then
            table.insert(list, row("Ekip", nil, "EKİBİN " .. #mates .. "/" .. M.MOST))
        end
        for i, o in ipairs(mates) do
            kinds[o.kind] = (kinds[o.kind] or 0) + 1
            table.insert(list, { label = K.T(i .. ". " .. o.kind), value = K.T(if o.stay then "bekliyor" else "yanında"), page = function()
                if not o.partner then
                    return "Ortak", { row("Bu ortak ayrıldı", function() end) }
                end
                return "Ortak " .. i, {
                    row(if o.stay then "Beni takip et" else "Burada bekle", function()
                        o.stay = not o.stay
                        if o.stay then
                            K.say("Sen", "Burada bekle.")
                        else
                            K.say("Sen", "Beni takip et.")
                        end
                        Task.clear(o.ped)
                    end, nil, true),
                    row("Devriyeden ayrılsın", function() M.dismiss(o) end),
                }
            end })
        end
        if #mates > 1 then
            table.insert(list, row("Hepsini gönder", dismiss_all))
        end
        local cop = nearest_cop()
        if cop ~= nil then
            table.insert(list, row("Yanımdaki polisi ortak yap", function() M.recruit(cop) end, string.format("%d m", K.dist_to(cop))))
        end
        for _, t in ipairs(M.TYPES) do
            if t[2] == nil then
                table.insert(list, row(t[1], nil, "ORTAK EKLE"))
            else
                if t.ok == nil then
                    t.ok = false
                    for _, name in ipairs(t[2]) do
                        t.ok = t.ok or nat("STREAMING::IS_MODEL_VALID", "u64->b", vise.mm3_64(name)) == true
                    end
                end
                if t.ok then
                    table.insert(list, row(t[1], function()
                        K.say("Sen", "Merkez, bir ortak istiyorum.")
                        K.radio()
                        M.call(t)
                    end, if kinds[t[1]] ~= nil then kinds[t[1]] .. " kişi" else nil))
                end
            end
        end
        return "Ortaklar", list
    end

    -- Isi biten ekip ------------------------------------------------------------------------

    -- Memur yuruyup gider. Oyuna ancak uzaklasinca geri birakilir: yakinda birakilan silahli memur
    -- oyunun kendi polisine donusup oyuncuya silah dogrultuyordu.
    function M.send_off(ped: any)
        if K.exists(ped) then
            table.insert(S.homebound, { ped = ped, since = K.now(), act = 0 })
        end
    end
    function M.tick_home()
        local now = K.now()
        for i = #S.homebound, 1, -1 do
            local h = S.homebound[i]
            local d = K.dist_to(h.ped)
            if not K.alive(h.ped) or d > 90 or (d > 40 and now - h.since > 240) then
                table.remove(S.homebound, i)
                K.release(h.ped)
            elseif now >= h.act then
                local ride = K.vehicle_of(h.ped)
                h.act = now + (if ride ~= nil then 4 else 20)
                if ride == nil then
                    Task.clear(h.ped)
                    Task.wander(h.ped)
                elseif K.speed(ride) < 2 then
                    Task.leave_car(h.ped)
                end
            end
        end
    end

    -- Oyunun polisi oyuncuya cephe almasin ---------------------------------------------------

    local PED_FLAGS = { "LAW::_SET_ALL_POLICE_IGNORE_PED", "LAW::_SET_LAW_IGNORE_PED", "LAW::_SET_AMBIENT_LAW_IGNORE_PED", "LAW::_SUPPRESS_LAW_REACTIONS_TO_PED",
        "LAW::_SUPPRESS_LAW_DETECTION_FOR_PED", "LAW::_SUPPRESS_WITNESS_REPORTS_FOR_PED" }

    function M.peace(on: boolean)
        for _, name in ipairs(PED_FLAGS) do
            nat(name, "h,b->", P.ped, on)
        end
        if not on then -- sakinlestirilen polisler eski haline doner
            for h, group in pairs(M.tamed) do
                if K.exists(h) then
                    if group ~= 0 then
                        nat("PED::SET_PED_RELATIONSHIP_GROUP_HASH", "h,u32->", h, group)
                    end
                    Task.block(h, false)
                end
            end
            table.clear(M.tamed)
        end
    end

    local function tame(h: any, ours: boolean)
        if ours then
            for _, o in ipairs(S.officers) do
                if o.ped == h then
                    o.act, o.fighting = 0, nil
                end
            end
        elseif M.tamed[h] == nil then
            M.tamed[h] = nat("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", h) or 0
        end
        S.calmed = (S.calmed or 0) + 1
        if S.calmed <= 3 then
            vise.log(string.format("quetra_fr: silah dogrultan polis sakinlestirildi (%s, grup %X)", if ours then "ekipten" else "bolgeden", M.tamed[h] or 0))
        end
        Task.friend(h)
        Task.clear(h)
        if not ours then
            Task.wander(h)
        end
    end

    -- Yine de silah dogrultan ya da saldiran yaya polisi dost yapip yoluna gonderir. Aractakilere dokunulmaz.
    function M.calm()
        local fighting: { [any]: boolean } = {} -- supheliyle catisan memura karisilmaz
        for _, o in ipairs(S.officers) do
            fighting[o.ped] = o.fighting ~= nil
        end
        for _, h in ipairs(K.peds_around()) do
            local d = K.dist_to(h)
            local ours = d < 45 and not fighting[h] and K.is_ours(h) and K.alive(h) and K.vehicle_of(h) == nil
            if ours or (d < 45 and cop_on_foot(h)) then
                local mad = nat("PED::IS_PED_IN_COMBAT", "h,h->b", h, P.ped) == true
                if not mad and not ours and nat("PED::_IS_PED_AIMING", "h->b", h) == true then
                    local x, y = nat("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
                    local fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", h)
                    mad = type(x) == "number" and type(fx) == "number" and ((P.x - x) * fx + (P.y - y) * fy) > 0.85 * d
                end
                if mad then
                    tame(h, ours)
                end
            end
        end
    end
    return M
end