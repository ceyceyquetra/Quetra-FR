-- Quetra FR: ortak secimi ve oyunun kendi polisleri

return function(K: any): any
    local nat, S, P, row, note, Task = K.nat, K.S, K.P, K.row, K.note, K.Task
    local M: { [string]: any } = {}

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

    function M.current(): any
        for _, o in ipairs(S.officers) do
            if o.partner then
                return o
            end
        end
        return nil
    end

    function M.dismiss()
        local o = M.current()
        if o ~= nil then
            o.partner = nil
            o.since = K.now() - 61 -- siradaki turda serbest kalir
            note("Ortağın devriyeden ayrıldı")
        end
    end

    local function join(ped: any, kind: string)
        table.insert(S.officers, { ped = ped, since = K.now(), act = 0, partner = true, kind = kind })
        K.greet(ped)
    end

    function M.call(t: any)
        if S.partner_wait ~= nil and K.now() < S.partner_wait then
            return
        end
        S.partner_wait = K.now() + 12
        M.dismiss()
        note(t[1] .. " geliyor", "Ortak")
        K.spawn(t[2], P.x - P.fx * 5, P.y - P.fy * 5, P.z, function(ped)
            S.partner_wait = nil
            if ped == nil then
                note("Ortak gelemedi, biraz sonra tekrar dene")
                return
            end
            K.arm(ped)
            if t[3] then
                nat("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", ped, K.carbine, 1)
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
        end
        M.dismiss()
        K.claim(ped)
        Task.block(ped, true)
        Task.clear(ped)
        join(ped, "Bölge polisi")
    end

    function M.page(): (string, { any })
        local list = {}
        local o = M.current()
        if o ~= nil then
            table.insert(list, row("Ortağı gönder", M.dismiss, o.kind))
        end
        local cop = nearest_cop()
        if cop ~= nil then
            table.insert(list, row("Yanımdaki polisi ortak yap", function() M.recruit(cop) end, string.format("%d m", K.dist_to(cop))))
        end
        for _, t in ipairs(M.TYPES) do
            if t[2] == nil then
                table.insert(list, row(t[1], nil, "ORTAK SEÇ"))
            else
                if t.ok == nil then
                    t.ok = false
                    for _, name in ipairs(t[2]) do
                        t.ok = t.ok or nat("STREAMING::IS_MODEL_VALID", "u64->b", vise.mm3_64(name)) == true
                    end
                end
                if t.ok then
                    table.insert(list, row(t[1], function() M.call(t) end, if o ~= nil and o.kind == t[1] then "yanında" else nil))
                end
            end
        end
        return "Ortak", list
    end

    -- Oyunun polisi oyuncuya cephe almasin ---------------------------------------------------

    local PED_FLAGS = { "LAW::_SET_ALL_POLICE_IGNORE_PED", "LAW::_SET_LAW_IGNORE_PED", "LAW::_SET_AMBIENT_LAW_IGNORE_PED", "LAW::_SUPPRESS_LAW_REACTIONS_TO_PED",
        "LAW::_SUPPRESS_LAW_DETECTION_FOR_PED", "LAW::_SUPPRESS_WITNESS_REPORTS_FOR_PED" }

    function M.peace(on: boolean)
        for _, name in ipairs(PED_FLAGS) do
            nat(name, "h,b->", P.ped, on)
        end
    end

    -- Yine de silah dogrultan yaya polisin gorevini siler. Aractakilere dokunulmaz.
    function M.calm()
        for _, h in ipairs(K.peds_around()) do
            local d = K.dist_to(h)
            if d < 45 and cop_on_foot(h) then
                local mad = nat("PED::IS_PED_IN_COMBAT", "h,h->b", h, P.ped) == true
                if not mad and nat("PED::_IS_PED_AIMING", "h->b", h) == true then
                    local x, y = nat("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
                    local fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", h)
                    mad = type(x) == "number" and type(fx) == "number" and ((P.x - x) * fx + (P.y - y) * fy) > 0.85 * d
                end
                if mad then
                    Task.clear(h)
                    S.calmed = (S.calmed or 0) + 1
                    if S.calmed == 1 then
                        vise.log("quetra_fr: silah dogrultan polis sakinlestirildi")
                    end
                end
            end
        end
    end
    return M
end