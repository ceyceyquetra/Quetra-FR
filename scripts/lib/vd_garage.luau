-- Quetra FR: arac duzenleme (kaplama, renk, parca) ve kayitli gorunumler
--
-- Parca listeleri vd_parts.luau'da. Hangi parcanin hangi yuvaya girdigi oyuna sorulur;
-- listeyi hazirlamak birkac kareye bolunur ki oyun takilmasin.

return function(K: any): any
    local nat, note, row, page_row = K.nat, K.note, K.row, K.page_row
    local PARTS = require("vd_parts")
    local G: { [string]: any } = { slot_of = {}, lists = {}, now = nil, jobs = {}, looks = nil }

    -- Menude gosterilen yuvalar, sirasiyla: { yuva, baslik }
    local SLOTS = {
        { 0x805D8F10, "Desen / kaplama" }, { 0x46268FEE, "Desen (ikinci kat)" }, { 0xFDB508CB, "Ana renk" }, { 0x96853611, "İkinci renk" },
        { 0x5A3D8325, "Sedef / üçüncü renk" }, { 0x3DF45510, "Tepe lambası" }, { 0x290F4879, "Çakarlar" }, { 0x89FF4ACF, "İç çakarlar" },
        { 0x6BB95519, "Siren sesi" }, { 0xA3F3538A, "Arama ışığı" }, { 0x253270AB, "Tavan ışıkları" }, { 0x0DE015EA, "Araç numarası" },
        { 0x7057084C, "Ön koruma demiri" }, { 0xE7A4B1F5, "Ön tampon" }, { 0x8D48FD33, "Arka tampon" }, { 0x659DA09B, "Kaput" },
        { 0xBC96A7E5, "Tavan" }, { 0xA0E3AB7F, "Yan etekler" }, { 0x8CB81681, "Rüzgarlık" }, { 0x80116E55, "Egzoz" },
        { 0x232D2B5F, "Dış aksesuar" }, { 0x975AC445, "Jantlar" }, { 0x1E614435, "Farlar" }, { 0x5F2AC772, "Plaka stili" },
        { 0xA008B82C, "Cam filmi" }, { 0x8ECA95B0, "Cam filmi 2" }, { 0xA6C3459D, "Cam filmi 3" }, { 0x6AE72F96, "Güneş şeridi" },
        { 0x1324C9DA, "Motor" }, { 0xFB1F80FF, "Motor ayarı" }, { 0x3A25339A, "Frenler" }, { 0x03BC4FB4, "Şanzıman" }, { 0xE6DE018F, "Süspansiyon" },
    }
    local MODEL_KEYS = {}
    for k in pairs(PARTS.cars) do
        MODEL_KEYS[string.upper(k)] = k
    end

    local function parse(text: string): { any }
        local out = {}
        for hash, name in string.gmatch(text, "(%x+),([^;]+)") do
            table.insert(out, { hash = tonumber(hash, 16), name = name })
        end
        return out
    end

    -- "Livery 95", "Light 36" gibi adlar bir sey anlatmaz.
    local function plain_name(name: string): boolean
        return string.find(name, "^[%a%s]+%d*%s?%d+$") ~= nil and string.find(name, "Fill") == nil
    end

    local function model_of(veh: any): string?
        local m = nat("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
        return if type(m) == "string" then MODEL_KEYS[string.upper(m)] else nil
    end

    -- Duzenlenebilecek arac: icindeki ya da yakindaki devriye araci.
    function G.target(): (any, string?)
        local veh = K.vehicle()
        local model = if veh ~= nil then model_of(veh) else nil
        return if model ~= nil then veh else nil, model
    end

    local function looks(): { [string]: any }
        if G.looks == nil then
            G.looks = K.load("garaj")
        end
        return G.looks
    end
    local function save_looks()
        K.store("garaj", looks())
    end

    -- Aracin su anki hali (hangi hazir gorunum, hangi parcalar).
    local function state(veh: any, model: string): any
        if G.now == nil or G.now.veh ~= veh then
            G.now = { veh = veh, model = model, preset = nil, mods = {}, fitted = {} }
        end
        return G.now
    end

    local function set_preset(veh: any, model: string, hash: number)
        local st = state(veh, model)
        nat("VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH", "h,u32->", veh, hash)
        st.preset, st.mods, st.fitted = hash, {}, {}
    end

    local function set_part(veh: any, model: string, slot: number, hash: number)
        local st = state(veh, model)
        nat("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32->", veh, hash)
        st.mods[slot], st.fitted[slot] = hash, hash
    end

    local function fitted(veh: any, model: string, slot: number): number
        local st = state(veh, model)
        if st.fitted[slot] == nil then
            st.fitted[slot] = nat("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", veh, slot) or 0
        end
        return st.fitted[slot]
    end

    -- Oyun parcayi takmadiysa soyle.
    local function check_later(veh: any, slot: number, hash: number)
        table.insert(G.jobs, { left = 1.2, fn = function()
            local st = G.now
            if st == nil or st.veh ~= veh or st.mods[slot] ~= hash or not K.exists(veh) then
                return
            end
            local real = nat("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", veh, slot) or 0
            if real ~= 0 and real ~= hash then
                st.mods[slot], st.fitted[slot] = nil, real
                note("Bu parça bu araca uymadı", "Araç düzenleme", "warn")
            end
        end })
    end

    local function dress(veh: any, model: string, look: any)
        if look.p ~= nil then
            set_preset(veh, model, look.p)
        end
        for i, m in ipairs(look.m or {}) do -- hazir gorunum yerlessin, sonra parcalar
            table.insert(G.jobs, { left = 0.8 + i * 0.1, fn = function()
                if K.exists(veh) then
                    set_part(veh, model, m[1], m[2])
                end
            end })
        end
    end

    -- Yeni gelen araca gorunum verir. choice: hazir gorunum, "saved" ya da nil (sivil kalir).
    function G.arrive(veh: any, key: string, choice: any)
        local model = MODEL_KEYS[string.upper(key)]
        if model == nil then
            if type(choice) == "number" then
                nat("VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH", "h,u32->", veh, choice)
            end
            return
        end
        if choice == "saved" then
            dress(veh, model, looks()[model] or {})
        elseif type(choice) == "number" then
            set_preset(veh, model, choice)
        end
    end

    -- Araci cagirmadan once gorunum secme sayfasi.
    function G.order_page(car: any, call: (any) -> ()): (string, { any })
        local model = MODEL_KEYS[string.upper(car[2])]
        local rows = {}
        if model ~= nil and looks()[model] ~= nil then
            table.insert(rows, row("Kayıtlı görünümüm", function() call("saved") end))
        end
        table.insert(rows, row("Rastgele polis kaplaması", function() call(car[3][math.random(#car[3])]) end))
        for i, p in ipairs(car[3]) do
            table.insert(rows, row("Polis kaplaması " .. i, function() call(p) end))
        end
        table.insert(rows, row("Sivil görünüm", function() call(nil) end))
        return car[1], rows
    end

    -- Parca listeleri ---------------------------------------------------------------------

    local function groups_of(model: string): any
        local g = G.lists[model]
        if g == nil then
            g = { items = parse(PARTS.cars[model].parts), at = 0, by = {}, ready = false }
            for _, c in ipairs(G.colours or {}) do
                table.insert(g.items, c)
            end
            if G.colours == nil then
                G.colours = parse(PARTS.colours)
                for _, c in ipairs(G.colours) do
                    c.colour = true
                    table.insert(g.items, c)
                end
            end
            G.lists[model] = g
        end
        return g
    end

    local function sort_items(g: any)
        for _ = 1, 40 do
            g.at += 1
            local it = g.items[g.at]
            if it == nil then
                g.ready = true
                return
            end
            local slot = G.slot_of[it.hash]
            if slot == nil then
                slot = nat("VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT", "u32->u32", it.hash) or 0
                G.slot_of[it.hash] = slot
            end
            local list = g.by[slot]
            if list == nil then
                list = { names = {}, count = 0 }
                g.by[slot] = list
            end
            local name = it.name
            if not it.colour and plain_name(name) then
                list.count += 1
                name = "Seçenek " .. list.count
            elseif list.names[name] then
                if it.colour then
                    continue -- ayni rengin ikinci kaydi
                end
                list.names[name] += 1
                name ..= " (" .. list.names[name] .. ")"
            end
            list.names[it.name] = list.names[it.name] or 1
            table.insert(list, { hash = it.hash, name = name })
        end
    end

    local function presets_page(): (string, { any })
        local veh, model = G.target()
        if veh == nil or model == nil then
            return "Kaplama", { row("Araç uzaklaştı", nil, nil) }
        end
        local st, rows = state(veh, model), {}
        local function add(name: string, hash: number)
            table.insert(rows, row(name, function() set_preset(veh, model, hash) end, if st.preset == hash then "takılı" else nil, true))
        end
        for i, p in ipairs(K.police(model)) do
            add("Polis kaplaması " .. i, p)
        end
        for i, p in ipairs(PARTS.cars[model].civ) do
            add("Sivil görünüm " .. i, p)
        end
        return "Kaplama", rows
    end

    local function slot_page(slot: number, title: string): () -> (string, { any })
        return function()
            local veh, model = G.target()
            if veh == nil or model == nil then
                return title, { row("Araç uzaklaştı", nil, nil) }
            end
            local on, rows = fitted(veh, model, slot), {}
            table.insert(rows, row("Bu parçayı çıkar", function()
                local cur = fitted(veh, model, slot)
                if cur == 0 then
                    note("Burada takılı parça yok", "Araç düzenleme")
                    return
                end
                nat("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", veh, cur)
                local st = state(veh, model)
                st.mods[slot], st.fitted[slot] = nil, nil
            end, nil, true))
            for _, it in ipairs(groups_of(model).by[slot] or {}) do
                table.insert(rows, row(it.name, function()
                    set_part(veh, model, slot, it.hash)
                    check_later(veh, slot, it.hash)
                end, if on == it.hash then "takılı" else nil, true))
            end
            return title, rows
        end
    end

    function G.page(): (string, { any })
        local veh, model = G.target()
        if veh == nil or model == nil then
            return "Araç düzenle", { row("Araç uzaklaştı", nil, nil) }
        end
        local g, rows = groups_of(model), {}
        table.insert(rows, page_row("Hazır kaplamalar", presets_page))
        if g.ready then
            for _, s in ipairs(SLOTS) do
                local list = g.by[s[1]]
                if list ~= nil and #list > 0 then
                    table.insert(rows, page_row(s[2], slot_page(s[1], s[2]), #list .. " >"))
                end
            end
        else
            G.sorting = g
            table.insert(rows, row("Parçalar hazırlanıyor...", nil, nil))
        end
        table.insert(rows, row("Yıka ve onar", function()
            nat("VEHICLE::SET_VEHICLE_FIXED", "h->", veh)
            nat("VEHICLE::SET_VEHICLE_DIRT_LEVEL", "h,f32->", veh, 0.0)
            note("Araç tertemiz", "Araç düzenleme", "ok")
        end, nil, true))
        table.insert(rows, row("Bu görünümü kaydet", function()
            local st, look = state(veh, model), { m = {} }
            look.p = st.preset
            for slot, hash in pairs(st.mods) do
                table.insert(look.m, { slot, hash })
            end
            looks()[model] = look
            save_looks()
            note("Bu modeli çağırınca \"Kayıtlı görünümüm\" ile gelir", "Görünüm kaydedildi", "ok")
        end, nil, true))
        if looks()[model] ~= nil then
            table.insert(rows, row("Kayıtlı görünümü sil", function()
                looks()[model] = nil
                save_looks()
                note("Kayıtlı görünüm silindi", "Araç düzenleme")
            end, nil, true))
        end
        return "Araç düzenle", rows
    end

    function G.tick(dt: number)
        if G.sorting ~= nil then
            sort_items(G.sorting)
            if G.sorting.ready then
                G.sorting = nil
            end
        end
        for i = #G.jobs, 1, -1 do
            local j = G.jobs[i]
            j.left -= dt
            if j.left <= 0 then
                table.remove(G.jobs, i)
                j.fn()
            end
        end
    end
    return G
end
