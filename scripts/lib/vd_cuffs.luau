-- Quetra FR: gorunen kelepce
--
-- Kelepce takilinca nesne kisinin arkada birlesen bileklerine baglanir. Kisi gozalti disina
-- cikinca (birakildi, kacti, nakil uzaklasti) kendiliginden kaldirilir.

return function(K: any): any
    local exists, S, Props, Attach = K.exists, K.S, K.Props, K.Attach
    local M: { [string]: any } = { list = {}, at = 0 }

    local MODELS = { "prop_am_ped_handcuffs_01a" }
    -- Elleri arkada tutan klipteki bilek konumlarindan hesaplandi.
    local FIT = {
        name = "kelepce",
        { "SKEL_R_Hand", { 0.032, 0.025, -0.012 }, { 1.285, -1.011, -1.805 } },
        body = { { -0.030, -0.136, -0.079 }, { 0.154, -0.100, 0.224 } },
    }
    local HELD = { cuffing = true, cuffed = true, follow = true, boarding = true, in_car = true }

    local function wanted(ped: any): boolean
        for _, s in ipairs(S.subs) do
            if s.ped == ped then
                return HELD[s.state] == true
            end
        end
        for _, u in ipairs(S.units) do
            if u.cargo == ped then
                return true
            end
        end
        for _, list in ipairs({ S.leaving, S.bodies }) do
            for _, l in ipairs(list) do
                if l.ped == ped then
                    return true
                end
            end
        end
        return false
    end

    local function make(ped: any, c: any)
        local x, y, z = K.pos(ped)
        if x == nil then
            return
        end
        c.tries += 1
        c.job = Props.make(M.key, x, y, z, function(h)
            c.job, c.obj, c.look = nil, h, K.now() + 1.5
            Attach.pin(h, ped, FIT)
        end)
    end

    function M.on(ped: any)
        if M.list[ped] ~= nil or not exists(ped) then
            return
        end
        M.key = M.key or Props.model(MODELS)
        if M.key == nil then
            if not M.told then
                M.told = true
                vise.log("quetra_fr: kelepce modeli yok")
            end
            return
        end
        local c = { tries = 0 }
        M.list[ped] = c
        make(ped, c)
    end

    local function off(ped: any, c: any)
        M.list[ped] = nil
        if c.job ~= nil then
            c.job.cancelled = true
        end
        Props.drop(c.obj)
    end

    -- Her karede; mesai bittikten sonra da calisir ki ortada bir sey kalmasin.
    function M.tick()
        if K.now() < M.at or next(M.list) == nil then
            return
        end
        M.at = K.now() + 0.25
        for ped, c in pairs(table.clone(M.list)) do
            if not exists(ped) or not wanted(ped) then
                off(ped, c)
            elseif c.job ~= nil then
                if not table.find(Props.jobs, c.job) then
                    c.job = nil -- olusmadi
                end
            elseif c.obj == nil or not exists(c.obj) then
                c.obj = nil
                if c.tries < 4 then
                    make(ped, c)
                end
            elseif K.now() >= c.look then
                c.look = K.now() + 4
                if not Attach.held(c.obj, ped) then
                    Attach.pin(c.obj, ped, FIT)
                end
            end
        end
    end
    return M
end
