-- Quetra FR: kimlik gosterme
--
-- Kimlik istenince kisi oyuncuya doner, karti eline alir, uzatip gosterir, sonra kaldirir.
-- Kart once olusturulur, ele baglaninca hareket baslar; kart gelmezse hareket kartsiz oynar.

return function(K: any): any
    local nat, exists, S, P, Props, Attach, Motion = K.nat, K.exists, K.S, K.P, K.Props, K.Attach, K.Motion
    local M: { [string]: any } = { list = {} }

    local MODELS = { "prop_am_ped_id_driver_01a" }
    local SHOW = { { "scripted@non_interactive_events@hangouts@show_phone@stand@head-nod@1m_1f", "action_ped_00", once = true, free = true } }
    local LONG = 4.9 -- saniye
    local WAIT = 1.5 -- karti en cok bu kadar bekler
    -- Klipteki parmak konumlarindan hesaplandi: kart bas parmakla isaret parmagi arasinda, yuzu karsidakine.
    local FIT = {
        name = "kimlik",
        { "SKEL_R_Hand", { 0.134, 0.061, -0.042 }, { 0.105, 0.282, 0.397 } },
        body = { { -0.264, 0.564, 0.234 }, { 1.049, -2.125, -1.784 } },
    }
    local CALM = { talk = true, hands = true, idle = true }

    local function job_of(ped: any): any
        for _, j in ipairs(Motion.jobs) do
            if j.ped == ped and j.dict == SHOW[1][1] then
                return j
            end
        end
        return nil
    end

    local function off(c: any)
        M.list[c.ped] = nil
        if c.job ~= nil then
            c.job.cancelled = true
        end
        Props.drop(c.obj)
        if job_of(c.ped) ~= nil then
            Motion.stop(c.ped)
        end
    end

    -- Aractaki ya da kelepceli kisi gosteremez; o yalnizca soyler.
    function M.show(s: any)
        local ped = s.ped
        if M.list[ped] ~= nil or not CALM[s.state] or not exists(ped) or K.vehicle_of(ped) ~= nil then
            return
        end
        local c = { ped = ped, s = s, state = s.state, since = K.now() }
        M.list[ped] = c
        if s.state ~= "hands" and s.act ~= 0 then -- act 0: durumun ilk karesi, donmeyi o yapar
            Motion.face(ped, P.ped)
            c.stand_at = K.now() + 1
            if s.state == "talk" then
                s.act, s.stand_at = K.now() + 8, nil
            end
        end
        M.key = M.key or Props.model(MODELS)
        local x, y, z = K.pos(ped)
        if M.key ~= nil and x ~= nil then
            c.job = Props.make(M.key, x, y, z, function(h)
                c.job, c.obj = nil, h
                Attach.pin(h, ped, FIT)
            end)
        end
    end

    -- Her karede; mesai bittikten sonra da calisir ki ortada bir sey kalmasin.
    function M.tick()
        if next(M.list) == nil then
            return
        end
        local now = K.now()
        for ped, c in pairs(table.clone(M.list)) do
            local s = c.s
            if not exists(ped) or not table.find(S.subs, s) or s.state ~= c.state or P.ped == nil then
                off(c)
                continue
            end
            if c.stand_at ~= nil and now >= c.stand_at then
                c.stand_at = nil
                K.stand(ped, 8000)
            end
            if c.shown == nil then
                if c.obj ~= nil or now - c.since > WAIT then
                    c.shown = now
                    Motion.play(ped, SHOW, LONG)
                end
            elseif job_of(ped) == nil then -- bitti, yuklenmedi ya da baska bir hareket basladi
                c.gone = c.gone or now + 0.2
                if now >= c.gone then
                    off(c)
                    if s.state == "hands" and s.raised ~= "task" then
                        local free = true
                        for _, j in ipairs(Motion.jobs) do
                            free = free and j.ped ~= ped
                        end
                        if free then -- ellerini yeniden kaldirir
                            Motion.play(ped, if nat("PED::IS_PED_MALE", "h->b", ped) == false then Motion.HANDS_F else Motion.HANDS)
                        end
                    end
                end
            end
        end
    end
    return M
end