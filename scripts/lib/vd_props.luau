-- Quetra FR: nesne olusturma (kelepce, civili serit, barikat)
--
-- VISE nesneyi yalnizca siraya alir ve tutamagini vermez; bu yuzden nesne once bos havada
-- olusturulur, sonraki karelerde ayni yerde aranip bulunur ve sahibine verilir.

return function(K: any): any
    local nat, valid, exists = K.nat, K.valid, K.exists
    local M: { [string]: any } = { jobs = {}, trash = {}, mine = {} }

    local NO_KEY = "0x0000000000000000"
    local LIFT, REACH = 3.2, 0.6 -- metre: havadaki yer, arama yaricapi
    local WAIT_MODEL, WAIT_FIND = 12, 4 -- saniye

    local told: { [string]: boolean } = {}
    local function tell(text: string)
        if not told[text] then
            told[text] = true
            vise.log("quetra_fr: nesne " .. text)
        end
    end

    -- Listedeki ilk var olan model.
    function M.model(names: { string }): string?
        for _, n in ipairs(names) do
            local key = vise.mm3_64(n)
            if nat("STREAMING::IS_MODEL_VALID", "u64->b", key) == true then
                return key
            end
        end
        return nil
    end

    -- done(h) nesne bulununca bir kez cagrilir. Vazgecmek icin: job.cancelled = true
    function M.make(model: string, x: number, y: number, z: number, done: (any) -> ()): any
        nat("STREAMING::REQUEST_MODEL", "u64->", model)
        local job = { model = model, x = x, y = y, z = z + LIFT, done = done, since = K.now() }
        table.insert(M.jobs, job)
        return job
    end

    function M.drop(h: any)
        if h ~= nil then
            table.insert(M.trash, h)
        end
    end

    local function look(j: any): any
        for _, mission in ipairs({ true, false }) do
            local h = nat("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", j.x, j.y, j.z, REACH, j.model, NO_KEY, mission)
            if valid(h) and not M.mine[h] and exists(h) then
                return h
            end
        end
        return nil
    end
    local function let_model(j: any)
        nat("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", j.model)
    end
    local function delete(h: any)
        M.mine[h] = nil
        if exists(h) then
            nat("OBJECT::DELETE_OBJECT", "buf->", buffer.fromstring(h))
        end
    end

    -- Her karede; mesai bittikten sonra da calisir ki ortada bir sey kalmasin.
    function M.tick()
        local now, list, busy = K.now(), M.jobs, {}
        if #list > 0 then
            M.jobs = {}
            for _, j in ipairs(list) do
                busy[j.model] = busy[j.model] or j.asked
            end
            for _, j in ipairs(list) do
                local over = false
                if j.asked then
                    local h = look(j)
                    if h ~= nil then
                        M.mine[h], over = true, true
                        nat("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, true)
                        tell("olustu")
                        if j.cancelled then
                            M.drop(h)
                        else
                            j.done(h)
                        end
                    elseif now - j.since > WAIT_FIND then
                        over = true
                        tell("bulunamadi: " .. j.model)
                    end
                elseif j.cancelled or now - j.since > WAIT_MODEL then
                    over = true
                    if not j.cancelled then
                        tell("olusturulamadi: " .. j.model)
                    end
                elseif not busy[j.model] and nat("STREAMING::HAS_MODEL_LOADED", "u64->b", j.model) == true then
                    -- ayni modelden bir seferde bir tane: hangisinin hangisi oldugu karismasin
                    if nat("VISE::_CREATE_OBJECT", "u64,v3,b->i32", j.model, j.x, j.y, j.z, false) == 1 then
                        j.asked, j.since, busy[j.model] = true, now, true
                    end
                end
                if over then
                    let_model(j)
                else
                    table.insert(M.jobs, j)
                end
            end
        end
        for _ = 1, 4 do -- azar azar sil: takilma olmasin
            local h = table.remove(M.trash)
            if h == nil then
                break
            end
            delete(h)
        end
    end

    -- Dosya yeniden yuklenirken: bekleyecek kare yok.
    function M.close()
        for _, j in ipairs(M.jobs) do
            if j.asked then
                local h = look(j)
                if h ~= nil then
                    M.mine[h] = true
                end
            end
            let_model(j)
        end
        table.clear(M.jobs)
        table.clear(M.trash)
        for h in pairs(table.clone(M.mine)) do
            delete(h)
        end
    end
    return M
end
