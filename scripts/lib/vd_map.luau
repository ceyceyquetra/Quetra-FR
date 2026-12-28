-- Quetra FR: haritadaki kisi ve arac isaretleri
--
-- Isaret, varliga bagli blip yerine haritaya konan ve saniyede on kez tasinan bir
-- noktadir: oyunda cizildigi bilinen tur budur. Tasima bir sure tutmazsa yeniden konur.

return function(K: any): any
    local nat, blips, pos, exists = K.nat, K.blips, K.pos, K.exists
    local M: { [string]: any } = { marks = {}, tip = nil, wait = 0 }
    M.RED, M.WHITE, M.YELLOW = K.colors.RED, K.colors.WHITE, K.colors.YELLOW

    local function drop_blip(m: any)
        if m.id ~= nil then
            blips:remove_blip(m.id)
            m.id = nil
        end
    end

    function M.add(entity: any, color: number, scale: number?): any
        local m = { e = entity, color = color, scale = scale or 1.0, id = nil, miss = 0 }
        table.insert(M.marks, m)
        return m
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

    function M.paint(m: any, color: number)
        if m ~= nil and m.color ~= color then
            m.color = color
            if m.id ~= nil then
                nat("MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", m.id, true, color)
            end
        end
    end

    -- Henuz ilgilenmedigimiz ama isaret edilen biri (tehlikeli surucu, aranan plaka).
    function M.hint(entity: any, secs: number)
        M.unhint(nil)
        M.tip = { e = entity, left = secs, mark = M.add(entity, M.YELLOW, 1.1) }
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
        for _, m in ipairs(M.marks) do
            local x, y, z = pos(m.e)
            if x == nil then
                drop_blip(m)
            elseif m.id == nil then
                m.id = blips:add_coord_blip(x, y, z, { color = m.color, scale = m.scale })
                m.miss = 0
                if not M.logged then
                    M.logged = true
                    local bx, by = nil, nil
                    if m.id ~= nil then
                        bx, by = nat("MAP::GET_BLIP_COORDS", "i32->v3", m.id)
                    end
                    vise.log(string.format("quetra_fr: ilk isaret %s, istenen %.0f %.0f, haritada %s %s", tostring(m.id), x, y, tostring(bx), tostring(by)))
                end
            elseif blips:set_blip_coords(m.id, x, y, z) then
                m.miss = 0
            else
                m.miss += 1
                if m.miss >= 15 then
                    drop_blip(m)
                end
            end
        end
    end

    function M.clear()
        M.unhint(nil)
        for i = #M.marks, 1, -1 do
            M.drop(M.marks[i])
        end
    end
    return M
end
