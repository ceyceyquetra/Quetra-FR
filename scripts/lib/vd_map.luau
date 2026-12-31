-- Quetra FR: haritadaki kisi, arac ve yer isaretleri
--
-- Isaret haritaya konan ve saniyede on kez tasinan bir noktadir. Oyunun rota isareti
-- turu dunyada da (insanlarin ustunde) cizildigi icin modun kendi harita turu kullanilir.

return function(K: any): any
    local nat, blips, pos, exists = K.nat, K.blips, K.pos, K.exists
    local M: { [string]: any } = { marks = {}, tip = nil, wait = 0, tries = 0, retry = 0 }
    M.RED, M.WHITE, M.YELLOW, M.PLACE = "kirmizi", "beyaz", "sari", "yer"
    local LOOK = {
        kirmizi = { 0xFF2A2A, 0.8 }, beyaz = { 0xF4F5FA, 0.7 }, sari = { 0xFFC83C, 0.7 }, yer = { 0xFF9A1F, 1.1 },
        mavi = { 0x3B8CFF, 0.75 }, -- destek ekipleri
        halka_dur = { 0xFF2A2A, 0.5 }, halka_yavas = { 0xFFC83C, 0.5 }, -- trafik bolgesinin cevresi
    }
    local STOCK = vise.joaat("BLIP_STYLE_SAFEHOUSE") -- kendi turumuz kurulamazsa: yalnizca haritada cizilen hazir tur
    local STOCK_COLOR = { mavi = K.colors.BLUE or K.colors.WHITE, kirmizi = K.colors.RED, beyaz = K.colors.WHITE, sari = K.colors.YELLOW, yer = K.colors.YELLOW, halka_dur = K.colors.RED, halka_yavas = K.colors.YELLOW }
    local ok_ui, GameUI = pcall(require, "game_ui")
    local styles: { [string]: number }? = nil

    local function build(): string?
        if not ok_ui then
            return "game_ui yok"
        end
        local map = GameUI.map
        local white = string.rep("\255", 64 * 64 * 4)
        local sprite, err = map.sprite("quetra_nokta", { rgba = white, width = 64, height = 64, shape = "circle", rim = 5, rim_color = 0x14161E })
        if sprite == nil then
            return tostring(err)
        end
        local made = {}
        for name, look in pairs(LOOK) do
            local style, why = map.style("quetra_" .. name, { sprite = sprite, sprite_color = look[1], frame_color = look[1], size = look[2] })
            if style == nil then
                return tostring(why)
            end
            made[name] = style
        end
        styles = made
        return nil
    end

    -- Turler hazir mi? Oyun arayuzu gec acilabildigi icin birkac kez denenir.
    local function prepared(passed: number): boolean
        if styles ~= nil or M.tries >= 10 then
            return true
        end
        M.retry -= passed
        if M.retry > 0 then
            return false
        end
        M.retry = 0.5
        M.tries += 1
        local ok, why = pcall(build)
        if not ok or why ~= nil then
            if M.tries >= 10 then
                vise.log("quetra_fr: kendi harita isareti kurulamadi, hazir isaret kullaniliyor: " .. tostring(why))
            end
            return M.tries >= 10
        end
        vise.log("quetra_fr: harita isaretleri hazir")
        return true
    end

    local function put(kind: string, x: number, y: number, z: number): number?
        if styles ~= nil then
            return blips:add_coord_blip(x, y, z, { style = styles[kind] })
        end
        return blips:add_coord_blip(x, y, z, { style = STOCK, color = STOCK_COLOR[kind] })
    end

    local function drop_blip(m: any)
        if m.id ~= nil then
            blips:remove_blip(m.id)
            m.id = nil
        end
    end

    function M.add(entity: any, kind: string): any
        local m = { e = entity, kind = kind, id = nil, miss = 0 }
        table.insert(M.marks, m)
        return m
    end

    -- Sabit bir yer (cagri, karakol)
    function M.place(x: number, y: number, z: number): any
        local m = { at = { x, y, z }, kind = M.PLACE, id = nil, miss = 0 }
        table.insert(M.marks, m)
        return m
    end

    -- Bir alani cevreleyen noktalar. Geri donen liste M.unring ile kaldirilir.
    function M.ring(x: number, y: number, z: number, r: number, kind: string): { any }
        local out, n = {}, 18
        for i = 1, n do
            local a = i / n * math.pi * 2
            local m = { at = { x + math.cos(a) * r, y + math.sin(a) * r, z }, kind = kind, id = nil, miss = 0 }
            table.insert(M.marks, m)
            table.insert(out, m)
        end
        return out
    end

    function M.drop(m: any)
        if m ~= nil then
            drop_blip(m)
            local i = table.find(M.marks, m)
            if i ~= nil then
                table.remove(M.marks, i)
            end
        end
    end

    function M.unring(list: any)
        for _, m in ipairs(list or {}) do
            M.drop(m)
        end
    end

    function M.paint(m: any, kind: string)
        if m ~= nil and m.kind ~= kind then
            m.kind = kind
            drop_blip(m) -- renk ture bagli: siradaki turda yenisi konur
        end
    end

    -- Henuz ilgilenmedigimiz ama isaret edilen biri (tehlikeli surucu, aranan plaka).
    function M.hint(entity: any, secs: number)
        M.unhint(nil)
        M.tip = { e = entity, left = secs, mark = M.add(entity, M.YELLOW) }
    end

    -- entity nil ise her ipucunu, degilse yalnizca o kisininkini kaldirir.
    function M.unhint(entity: any)
        local t = M.tip
        if t ~= nil and (entity == nil or t.e == entity) then
            M.drop(t.mark)
            M.tip = nil
        end
    end

    function M.tick(dt: number)
        M.wait -= dt
        if M.wait > 0 then
            return
        end
        local passed = 0.1 - M.wait
        M.wait = 0.1
        local t = M.tip
        if t ~= nil then
            t.left -= passed
            if t.left <= 0 or not exists(t.e) then
                M.unhint(nil)
            end
        end
        if #M.marks == 0 or not prepared(passed) then
            return
        end
        for _, m in ipairs(M.marks) do
            local x, y, z
            if m.at ~= nil then
                x, y, z = m.at[1], m.at[2], m.at[3]
            else
                x, y, z = pos(m.e)
            end
            if x == nil then
                drop_blip(m)
            elseif m.id == nil then
                m.id = put(m.kind, x, y, z)
                m.miss = 0
                if not M.logged then
                    M.logged = true
                    local bx, by = nil, nil
                    if m.id ~= nil then
                        bx, by = nat("MAP::GET_BLIP_COORDS", "i32->v3", m.id)
                    end
                    vise.log(string.format("quetra_fr: ilk isaret %s, istenen %.0f %.0f, haritada %s %s", tostring(m.id), x, y, tostring(bx), tostring(by)))
                end
            elseif m.at == nil then
                if blips:set_blip_coords(m.id, x, y, z) then
                    m.miss = 0
                else
                    m.miss += 1
                    if m.miss >= 15 then
                        drop_blip(m)
                    end
                end
            end
        end
    end

    -- Mod kapanirken: once isaretler, sonra turler.
    function M.close()
        M.unhint(nil)
        for i = #M.marks, 1, -1 do
            M.drop(M.marks[i])
        end
        if styles ~= nil then
            for name in pairs(LOOK) do
                pcall(GameUI.map.remove_style, "quetra_" .. name)
            end
            pcall(GameUI.map.remove_sprite, "quetra_nokta")
            styles = nil
        end
    end
    return M
end