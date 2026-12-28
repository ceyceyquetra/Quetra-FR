-- Quetra FR: eldeki telsiz ve sesli ikaz

return function(K: any): any
    local nat, exists, P, Motion, Props = K.nat, K.exists, K.P, K.Motion, K.Props
    local M: { [string]: any } = { until_at = 0 }

    local MODEL = "prop_am_walkie_talkie_01a"
    local BONE = 60309 -- sol avuc; telsiz jestlerinde bu el gogsun ustunde durur
    -- Jestteki el kemiginin eksenlerinden hesaplandi: telsiz dik, yuzu memura donuk. Radyan.
    local OFF, ROT = { 0.018, -0.022, -0.009 }, { 1.194, 0.525, -3.032 }
    local HOLD = 2.9

    local told: { [string]: boolean } = {}
    local function tell(text: string)
        if not told[text] then
            told[text] = true
            vise.log("quetra_fr: telsiz " .. text)
        end
    end

    local function pin(h: any)
        nat("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
        local bone = nat("PED::GET_PED_BONE_INDEX", "h,i32->i32", M.ped, BONE)
        if type(bone) ~= "number" or bone < 0 then
            tell("el kemigi bulunamadi")
            M.bad = true
            return
        end
        nat("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", h, M.ped, bone,
            OFF[1], OFF[2], OFF[3], ROT[1], ROT[2], ROT[3], false, false, false, false, 2)
        M.look = K.now() + 0.3
    end

    local function able(): boolean
        return P.ped ~= nil and P.veh == nil and nat("PED::_IS_PED_AIMING", "h->b", P.ped) ~= true
    end
    local function take()
        if M.obj ~= nil or M.job ~= nil or M.bad then
            return
        end
        M.key = M.key or Props.model({ MODEL })
        if M.key == nil then
            M.bad = true
            tell("modeli yok")
            return
        end
        M.ped = P.ped
        M.job = Props.make(M.key, P.x, P.y, P.z, function(h)
            M.job, M.obj = nil, h
            pin(h)
        end)
    end

    -- Telsizle konusma: jest baslar, telsiz ele gelir, sonra kaybolur.
    function M.radio()
        if not able() then
            return
        end
        M.until_at = K.now() + HOLD
        Motion.play(P.ped, Motion.RADIO, HOLD - 0.2)
        take()
    end
    -- Konusma tusu basili oldugu surece.
    function M.talk(on: boolean)
        if on and able() then
            M.until_at, M.talking = math.huge, true
            Motion.play(P.ped, Motion.RADIO)
            take()
        elseif not on and M.talking then
            M.until_at, M.talking = K.now() + 0.4, nil
            Motion.stop(P.ped)
        end
    end

    -- Her karede; mesai bittikten sonra da calisir ki elde bir sey kalmasin.
    function M.tick()
        if M.obj == nil and M.job == nil then
            return
        end
        local over = K.now() >= M.until_at or P.ped ~= M.ped or P.veh ~= nil
        if M.job ~= nil then
            if over or not table.find(Props.jobs, M.job) then
                M.job.cancelled = true
                M.job = nil
            end
            return
        end
        if not exists(M.obj) then
            M.obj = nil
            return
        end
        if not over and M.look ~= nil and K.now() >= M.look then
            M.look = nil
            if nat("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", "h,h->b", M.obj, M.ped) == true then
                tell("elde")
            else
                tell("ele tutturulamadi")
                M.bad, over = true, true
            end
        end
        if over then
            Props.drop(M.obj)
            M.obj = nil
        end
    end

    function M.clear()
        M.until_at, M.talking = 0, nil
    end

    -- Sesli ikaz -------------------------------------------------------------------

    M.WARN = { "Polis! Dur! Ellerini kaldır!", "Dur! Polis! Eller yukarı!", "Kaçma! Teslim ol! Ellerini kaldır!" }

    function M.shout()
        K.say("Sen", M.WARN[math.random(#M.WARN)], nil, { now = true, loud = true })
    end
    return M
end
