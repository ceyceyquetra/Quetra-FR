-- Quetra FR: uniformalar
--
-- Kiyafet, oyunun "outfit collection" kayitlariyla giyilir: oyuncunun kopyasi alinir,
-- uzerine uniforma parcalari eklenir, oyun yukleyince oyuncuya giydirilir. Ilk
-- uniformanin parcalari sabittir; digerleri o modelden kisa sureligine cagrilan bir
-- kisiden kopyalanir. Degisiklik kayda yazilmaz; eski kiyafet her zaman geri giyilebilir.

return function(K: any): any
    local nat = K.nat
    local NONE_H, NONE_ITEM = string.rep("\0", 16), "0x0000000000000000"
    local O: { [string]: any } = { job = nil, own = nil, wearing = nil }

    -- { ad, erkek model, kadin model }; pieces olan dogrudan yuklenir.
    O.LIST = {
        { "Sokak üniforması", "s_m_x_pg_policeambient_00", "s_f_x_pg_policeambient_00", hash = "0x9A48388B0AD1E29F", outfit = 0xDC7E739B, pieces = {
            "0x44E21C9003B49E0F", "0x1E2F08344EFA7DCE", "0x44E21C90B324B7E8", "0x8B3A54BCB7591832", "0x44E21C909774A3AB", "0x44E21C9004E13C86",
        } },
        { "Vice Beach polisi", "s_m_x_vb_policeambient_00", "s_f_x_vb_policeambient_00" },
        { "Leonard şerifi", "s_m_x_lc_policeambient_00", "s_f_x_lc_policeambient_00" },
        { "Plaj polisi", "s_m_x_vb_policebeach_00", "s_f_x_vb_policebeach_00" },
        { "Motosikletli polis", "s_m_x_vb_policebike_00", "s_f_x_vb_policebike_00" },
        { "Havalimanı polisi", "s_m_x_vd_policeairport_00", "s_f_x_vd_policeairport_00" },
        { "Deniz polisi", "s_m_x_ab_policeboat_00", "s_f_x_ab_policeboat_00" },
        { "Sağlık görevlisi", "s_m_x_aa_emt_00", "s_f_x_aa_emt_00", gear = "none" },
        { "Sivil dedektif", "a_m_m_aa_corporate_formal_mixed_high_00", "a_f_m_aa_corporate_formal_mixed_high_00", gear = "plain" },
    }
    -- Ozel harekat takimlari. Oyunda yalnizca erkek modelleri var; kadin karakterde de onlar denenir.
    O.SWAT = {
        { "SWAT zırhlı (tam teçhizat)", "s_m_x_aa_armoredswat_00", swat = true },
        { "SWAT hafif zırhlı", "s_m_x_aa_lightarmoredswat_00", swat = true },
        { "Vice City SWAT (hafif)", "s_m_x_vc_tacticallight_00", swat = true },
        { "Vice Beach SWAT (hafif)", "s_m_x_vb_tacticallight_00", swat = true },
        { "Havalimanı SWAT", "s_m_x_vd_policeairporttacticallight_00", swat = true },
        { "VD SWAT (ağır)", "s_m_x_vd_tacticalheavy_00", swat = true },
        { "VD SWAT (hafif)", "s_m_x_vd_tacticallight_00", swat = true },
        { "Leonard SWAT (ağır)", "s_m_x_lc_tacticalheavy_00", swat = true },
        { "Leonard SWAT (hafif)", "s_m_x_lc_tacticallight_00", swat = true },
        { "KC SWAT (ağır)", "s_m_x_kc_tacticalheavy_00", swat = true },
        { "KC SWAT (hafif)", "s_m_x_kc_tacticallight_00", swat = true },
        { "MC SWAT (ağır)", "s_m_x_mc_tacticalheavy_00", swat = true },
        { "MC SWAT (hafif)", "s_m_x_mc_tacticallight_00", swat = true },
        { "CA SWAT (ağır)", "s_m_x_ca_tacticalheavy_00", swat = true },
        { "CA SWAT (hafif)", "s_m_x_ca_tacticallight_00", swat = true },
        { "LX SWAT (ağır)", "s_m_x_lx_tacticalheavy_00", swat = true },
        { "LX SWAT (hafif)", "s_m_x_lx_policelighttactical_00", swat = true },
        { "PG SWAT (hafif)", "s_m_x_pg_tacticallight_00", swat = true },
        { "BV SWAT (hafif)", "s_m_x_bv_tacticallight_00", swat = true },
        { "Sahil güvenlik taktik (ağır)", "s_m_x_aa_coastguardtacticalheavy_00", swat = true },
        { "Sahil güvenlik taktik (hafif)", "s_m_x_aa_coastguardtacticallight_00", swat = true },
    }
    function O.find(name: string): any
        for _, list in ipairs({ O.LIST, O.SWAT }) do
            for _, u in ipairs(list) do
                if u[1] == name then
                    return u
                end
            end
        end
        return nil
    end
    -- Kopyalanan kisinin bedenini degil yalnizca giysilerini almak icin.
    local BODY = { "head", "heads", "hair", "hairstyles", "eyes", "eyebrows", "skin", "teeth", "stubble", "beard", "beards", "makeup", "body", "hands" }

    local function new_coll(): number?
        local c = nat("MISC::_REQUEST_OUTFIT_COLLECTION", "->i32")
        return if type(c) == "number" and c % 65536 ~= 65535 then c else nil
    end
    local function free(c: number?)
        if c ~= nil then
            nat("MISC::_RELEASE_OUTFIT_COLLECTION", "i32->", c)
        end
    end
    local function copy_of(ped: any): number?
        local c = new_coll()
        if c ~= nil and nat("MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "h,i32->b", ped, c) ~= true then
            free(c)
            return nil
        end
        return c
    end
    local function items_of(c: number): { string }
        local out = {}
        for i = 0, 127 do
            local item = nat("VISE::_GET_OUTFIT_COLLECTION_ITEM", "i32,i32->u64", c, i)
            if type(item) ~= "string" or item == NONE_ITEM then
                break
            end
            table.insert(out, item)
        end
        return out
    end

    local function finish(ok: boolean, text: string?)
        local j = O.job
        if j == nil then
            return
        end
        O.job = nil
        free(j.coll)
        if j.request ~= nil then
            nat("MISC::_RELEASE_OUTFIT_REQUEST", "h->", j.request)
        end
        if j.model_ped ~= nil then
            K.delete_ped(j.model_ped)
        end
        if text ~= nil then
            K.note(text, "Kıyafet", if ok then "ok" else "bad")
        end
    end

    -- Koleksiyonu yuklemeye verir; hazir olunca tick giydirir.
    local function load(j: any, c: number): boolean
        if nat("VISE::_LOAD_OUTFIT_COLLECTION", "i32->b", c) ~= true then
            return false
        end
        j.load, j.step, j.wait = c, "loading", 0
        return true
    end

    -- Oyuncunun ustune parcalari ekler.
    local function dress(j: any, pieces: { string }): boolean
        local c = copy_of(K.player())
        if c == nil then
            return false
        end
        j.coll = c
        local put = 0
        for _, p in ipairs(pieces) do
            if nat("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "i32,u64->b", c, p) == true then
                put += 1
            end
        end
        return put >= math.max(1, #pieces * 0.6) and load(j, c)
    end

    local function begin(j: any)
        local u = j.uniform
        j.wait = 0
        if u == nil then -- kendi kiyafeti
            if O.own == nil or not load(j, O.own) then
                finish(false, "Eski kıyafetin geri yüklenemedi")
            end
            return
        end
        if u.pieces ~= nil and j.male then
            local r = nat("VISE::_REQUEST_MODEL_OUTFIT", "u64,u32->h", u.hash, u.outfit)
            if type(r) == "string" and #r == 16 and r ~= NONE_H then
                j.request, j.step = r, "request"
                return
            end
        end
        j.step = "ped"
        K.spawn_model(j.model, function(ped)
            if O.job ~= j then
                if ped ~= nil then
                    K.delete_ped(ped)
                end
            elseif ped == nil then
                finish(false, "Üniforma getirilemedi, biraz sonra dene")
            else
                j.model_ped, j.step, j.wait = ped, "copy", 0
            end
        end)
    end

    -- uniform: O.LIST satiri; nil: kendi kiyafetine don.
    function O.wear(uniform: any)
        if O.job ~= nil then
            K.note("Kıyafet zaten değişiyor", "Kıyafet")
            return
        end
        local ped = K.player()
        if O.own ~= nil and O.own_ped ~= ped then -- karakter degisti
            free(O.own)
            O.own, O.wearing = nil, nil
        end
        if uniform == nil and (O.own == nil or O.wearing == nil) then
            K.note("Zaten kendi kıyafetindesin", "Kıyafet")
            return
        end
        if O.wearing == nil then -- ustundeki kendi kiyafeti: kopyayi tazele
            free(O.own)
            O.own, O.own_ped = copy_of(ped), ped
            if O.own == nil then
                K.note("Kıyafetin kopyalanamadı", "Kıyafet", "bad")
                return
            end
            K.save({ c = O.own, items = items_of(O.own) })
        end
        local male = K.is_male(ped)
        local model = if uniform ~= nil then (if male or uniform.swat then uniform[2] else uniform[3]) else nil
        if uniform ~= nil and model == nil then
            K.note("Bu kıyafet bu karaktere uymuyor", "Kıyafet", "bad")
            return
        end
        local j = { uniform = uniform, male = male, model = model, step = "begin", wait = 0 }
        O.job = j
        if uniform ~= nil and O.wearing ~= nil then -- iki uniforma karismasin: once kendi kiyafeti
            j.then_wear = uniform
            j.uniform = nil
        end
        begin(j)
    end

    function O.tick(dt: number)
        local j = O.job
        if j == nil then
            if O.next ~= nil then
                O.next_in -= dt
                if O.next_in <= 0 then
                    local u = O.next
                    O.next = nil
                    O.wear(u)
                end
            end
            return
        end
        j.wait += dt
        if j.wait > 12 then
            finish(false, "Kıyafet zamanında yüklenmedi")
            return
        end
        if j.step == "request" then
            if nat("MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", j.request) == true and not dress(j, j.uniform.pieces) then
                finish(false, "Üniformanın parçaları yüklenemedi")
            end
        elseif j.step == "copy" then
            if j.wait > 1.2 then -- kisinin giysileri yuklensin
                local c = copy_of(j.model_ped)
                local pieces = {}
                if c ~= nil then
                    for _, tag in ipairs(BODY) do
                        local h = vise.joaat(tag)
                        for _ = 1, 20 do
                            if nat("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, h) ~= true then
                                break
                            end
                        end
                    end
                    pieces = items_of(c)
                    free(c)
                end
                if #pieces == 0 or not dress(j, pieces) then
                    finish(false, "Üniformanın parçaları yüklenemedi")
                end
            end
        elseif j.step == "loading" then
            local look = nat("MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION", "i32->h", j.load)
            if type(look) == "string" and #look == 16 and nat("MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", look) == true then
                nat("INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "h,h,b->b", K.player(), look, false)
                if j.uniform == nil then
                    O.wearing = nil
                    local nxt = j.then_wear
                    if nxt == nil then
                        K.dressed(nil)
                    end
                    finish(true, if nxt == nil then "Kendi kıyafetini giydin" else nil)
                    if nxt ~= nil then
                        O.next, O.next_in = nxt, 0.6
                    else
                        free(O.own) -- sonraki sefer guncel kiyafet kopyalanir
                        O.own = nil
                        K.save({})
                    end
                else
                    O.wearing = j.uniform
                    K.dressed(j.uniform)
                    finish(true, j.uniform[1] .. " giyildi")
                end
            end
        end
    end

    -- Betik yeniden yuklenince ustteki uniforma "kendi kiyafetin" sanilmasin.
    -- name: en son giyilen uniforma
    function O.resume(saved: { [string]: any }, name: string)
        if type(saved.c) ~= "number" or type(saved.items) ~= "table" or #saved.items == 0 then
            return
        end
        local items = items_of(saved.c)
        if table.concat(items, ",") == table.concat(saved.items, ",") then
            O.own, O.own_ped, O.wearing = saved.c, K.player(), O.find(name) or O.LIST[1]
        end
    end

    -- Yeniden yuklemede: yarim kalan isi birak, kendi kiyafetinin kopyasi kalsin.
    function O.unload()
        finish(false, nil)
    end
    return O
end
