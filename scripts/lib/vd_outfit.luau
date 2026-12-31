-- Quetra FR: uniformalar
--
-- Kiyafet, oyunun "outfit collection" kayitlariyla giyilir: oyuncunun kopyasi alinir,
-- uzerine uniforma parcalari eklenir, oyun yukleyince oyuncuya giydirilir. Ilk
-- uniformanin parcalari sabittir; digerleri o modelden kisa sureligine cagrilan bir
-- kisiden kopyalanir. Eski kiyafet her zaman geri giyilebilir.
--
-- Beden oyuncunundur: oyun bedeni (bas, el, sac, vucut sekli) olusturan parcalari kendisi ayirir
-- (_IS_KIT_MANAGED). Kopyalanan kisiden yalniz giysi alinir; yoksa oyuncu onun kilosunu da aliyordu.
-- Uniforma eski giysinin yerine gecer: ustune eklenince SWAT yazisi devriye uniformasinda kaliyordu.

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

    -- Parcanin alt 32 biti kit, ust 32 biti durumudur: "0x<durum><kit>"
    local function kit_of(item: string): number
        return tonumber(string.sub(item, -8), 16) or 0
    end
    local function category(item: string): number
        local c = nat("MISC::_GET_KIT_CATEGORY", "u32->u32", kit_of(item))
        return if type(c) == "number" then c else 0
    end
    local SHAPE = { [vise.joaat("bodyshapeoverride")] = true, [vise.joaat("bodyshape")] = true }
    -- Beden ve giysi parcalari ayri ayri.
    local function split(items: { string }): ({ string }, { string })
        local body, clothes = {}, {}
        for _, item in ipairs(items) do
            local own = nat("MISC::_IS_KIT_MANAGED", "u32->b", kit_of(item)) == true or SHAPE[category(item)] == true
            table.insert(if own then body else clothes, item)
        end
        return body, clothes
    end
    local function names(items: { string }): string
        local out = {}
        for i = 1, math.min(#items, 14) do
            out[i] = string.format("%08X/%08X", kit_of(items[i]), category(items[i]))
        end
        return table.concat(out, " ")
    end
    -- Uniformada eksikse oyuncuda kalmasi gereken giysiler (ciplak bacak ya da ayak olmasin).
    local NEED = {}
    for i, list in ipairs({ { "pants", "trousers", "jeans", "shorts", "skirts", "leggings" }, { "shoes", "boots", "sneakers", "sandals", "heels" } }) do
        NEED[i] = {}
        for _, name in ipairs(list) do
            NEED[i][vise.joaat(name)] = true
        end
    end
    local function has(items: { string }, set: { [number]: boolean }): boolean
        for _, item in ipairs(items) do
            if set[category(item)] then
                return true
            end
        end
        return false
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

    -- Oyuncunun bedenine parcalari giydirir; eski giysisi cikar.
    local function dress(j: any, pieces: { string }): boolean
        local c = copy_of(K.player())
        if c == nil then
            return false
        end
        j.coll = c
        local put = 0
        local body, clothes = split(items_of(c))
        if #body >= 8 then -- azsa oyun ayrimi yapamadi: eskisi gibi yalniz ustune eklenir
            for _, item in ipairs(clothes) do
                nat("MISC::_REMOVE_OUTFIT_COLLECTION_ITEM", "i32,u32->b", c, kit_of(item))
            end
        else
            vise.log("quetra_fr: kiyafet: beden parcalari ayrilamadi, " .. #body)
        end
        j.pieces = pieces
        for _, p in ipairs(pieces) do
            if nat("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "i32,u64->b", c, p) == true then
                put += 1
            end
        end
        if #body >= 8 then
            local got, kept = items_of(c), 0
            for _, set in ipairs(NEED) do
                if not has(got, set) then
                    for _, item in ipairs(clothes) do
                        if set[category(item)] and nat("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "i32,u64->b", c, item) == true then
                            kept += 1
                        end
                    end
                end
            end
            vise.log(string.format("quetra_fr: kiyafet %s: beden %d, cikan %d, kalan %d, giyilen %d/%d %s", j.uniform[1], #body, #clothes - kept, kept, put, #pieces, names(pieces)))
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

    -- Listeden koleksiyon kurar; tek parca bile eksik kalirsa nil (bedenin bir parcasi olabilir).
    local function build(items: { string }): number?
        local c = new_coll()
        if c == nil then
            return nil
        end
        for _, item in ipairs(items) do
            nat("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "i32,u64->b", c, item)
        end
        local on = {}
        for _, item in ipairs(items_of(c)) do
            on[kit_of(item)] = true
        end
        for _, item in ipairs(items) do
            if not on[kit_of(item)] then
                vise.log(string.format("quetra_fr: kiyafet kurulamadi, eksik parca %08X", kit_of(item)))
                free(c)
                return nil
            end
        end
        return c
    end
    -- Oyun uniformayla kapatildiysa: oyuncunun ustunde hala o uniforma var mi? Varsa kendi giysisi kayittan kurulur.
    local function recover(ped: any)
        local saved = O.saved
        if saved == nil or type(saved.items) ~= "table" or type(saved.worn) ~= "table" or #saved.items == 0 or #saved.worn == 0
            or saved.male ~= K.is_male(ped) then -- kayit obur karakterin
            return
        end
        local now_c = copy_of(ped)
        if now_c == nil then
            return
        end
        local on, same = {}, 0
        for _, item in ipairs(items_of(now_c)) do
            on[kit_of(item)] = true
        end
        free(now_c)
        for _, item in ipairs(saved.worn) do
            same += if on[kit_of(item)] then 1 else 0
        end
        if same < #saved.worn * 0.6 then
            return
        end
        local c = build(saved.items)
        if c == nil then
            return
        end
        O.own, O.own_ped, O.wearing = c, ped, O.find(saved.name or "") or O.LIST[1]
        vise.log(string.format("quetra_fr: kiyafet: oyun %s ile acildi, kendi giysin kayittan kuruldu", O.wearing[1]))
    end

    -- Karakterin vucut sekli parcalari: once oyunun sakladigi, o da simdikiyle ayniysa ilk hali.
    local function true_shape(ped: any, current: string): { string }
        local who = vise.joaat(if K.is_male(ped) then "player_jason" else "player_lucia")
        for _, how in ipairs({ "sakli", "ilk" }) do
            local c = if how == "sakli" then nat("PERSCHAR::_GET_HANDLE_OF_PERSCHAR_OUTFIT", "u32,u32->i32", who, 0x3DB5F65A)
                else nat("MISC::_GET_DEFAULT_OUTFIT_COLLECTION_FOR_PERSCHAR", "u32,u32,buf->i32", who, 0x3DB5F65A, buffer.create(16))
            if type(c) == "number" and c % 65536 ~= 65535 then
                local shape = {}
                for _, item in ipairs(items_of(c)) do
                    if SHAPE[category(item)] then
                        table.insert(shape, item)
                    end
                end
                if how == "ilk" then
                    free(c)
                end
                vise.log(string.format("quetra_fr: vucut sekli %s: %s, ustteki: %s", how, names(shape), current))
                if #shape > 0 and names(shape) ~= current then
                    return shape
                end
            end
        end
        return {}
    end
    -- Eski surumde kopyalanan kisinin kilosu karakterde kalmis olabilir: asil vucut sekline doner.
    function O.reset_body()
        if O.job ~= nil or O.next ~= nil then
            K.note("Kıyafet zaten değişiyor", "Kıyafet")
            return
        end
        local ped = K.player()
        if O.own == nil then
            recover(ped)
        end
        local on = O.own ~= nil and O.own_ped == ped and O.wearing ~= nil
        local c = if on then O.own else copy_of(ped)
        if c == nil then
            K.note("Kıyafetin kopyalanamadı", "Kıyafet", "bad")
            return
        end
        local old, list = {}, {}
        for _, item in ipairs(items_of(c)) do
            table.insert(if SHAPE[category(item)] then old else list, item)
        end
        if not on then
            free(c)
        end
        local shape = true_shape(ped, names(old))
        if #shape == 0 then
            K.note("Vücudun zaten asıl hâlinde", "Kıyafet")
            return
        end
        table.move(shape, 1, #shape, #list + 1, list)
        local fixed = build(list)
        if fixed == nil then
            K.note("Kıyafetin kopyalanamadı", "Kıyafet", "bad")
            return
        end
        free(O.own)
        O.own, O.own_ped = fixed, ped
        if on then
            O.wear(O.wearing) -- kendi kiyafetinden gecip uniformayi yeniden giyer
        else
            O.job = { ped = ped, male = K.is_male(ped), step = "begin", wait = 0 }
            begin(O.job)
        end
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
        if O.own == nil then
            recover(ped)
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
        end
        local male = K.is_male(ped)
        local model = if uniform ~= nil then (if male or uniform.swat then uniform[2] else uniform[3]) else nil
        if uniform ~= nil and model == nil then
            K.note("Bu kıyafet bu karaktere uymuyor", "Kıyafet", "bad")
            return
        end
        local j = { ped = ped, uniform = uniform, male = male, model = model, step = "begin", wait = 0 }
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
        if K.player() ~= j.ped then -- karakter degisti: kiyafet yanlis kisiye gitmesin
            finish(false, nil)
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
                    local body
                    body, pieces = split(items_of(c))
                    free(c)
                    if #body > 0 then
                        vise.log("quetra_fr: kiyafet: modelin bedeninden alinmayan " .. names(body))
                    end
                end
                if #pieces == 0 or not dress(j, pieces) then
                    finish(false, "Üniformanın parçaları yüklenemedi")
                end
            end
        elseif j.step == "loading" then
            local look = nat("MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION", "i32->h", j.load)
            if type(look) == "string" and #look == 16 and nat("MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", look) == true then
                if nat("INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "h,h,b->b", K.player(), look, false) == false then
                    finish(false, "Kıyafet giyilemedi, biraz sonra dene")
                    return
                end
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
                        O.saved = nil
                        K.save({})
                    end
                else
                    O.wearing = j.uniform
                    O.saved = { c = O.own, items = items_of(O.own), worn = j.pieces, name = j.uniform[1], male = j.male }
                    K.save(O.saved)
                    K.dressed(j.uniform)
                    finish(true, j.uniform[1] .. " giyildi")
                end
            end
        end
    end

    -- Betik yeniden yuklenince ustteki uniforma "kendi kiyafetin" sanilmasin.
    -- name: en son giyilen uniforma. Oyun yeniden acildiysa kopya yoktur; ilk kiyafet degisiminde recover bakar.
    function O.resume(saved: { [string]: any }, name: string)
        if type(saved.c) ~= "number" or type(saved.items) ~= "table" or #saved.items == 0 then
            return
        end
        O.saved = if type(saved.worn) == "table" then saved else nil
        local items = items_of(saved.c)
        if table.concat(items, ",") == table.concat(saved.items, ",") then
            O.own, O.own_ped, O.wearing = saved.c, K.player(), O.find(saved.name or name) or O.LIST[1]
        end
    end

    -- Yeniden yuklemede: yarim kalan isi birak, kendi kiyafetinin kopyasi kalsin.
    function O.unload()
        finish(false, nil)
    end
    return O
end
