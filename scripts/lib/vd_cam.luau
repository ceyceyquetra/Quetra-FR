-- Quetra FR: vucut kamerasi (Axon Body tarzi)
--
-- Goguste gercek bir kamera nesnesi durur, ekranda kaydin damgasi gorunur: tarih, saat, saat dilimi
-- ve cihaz numarasi. Kayit baslarken cift bip, iki dakikada bir de kisa hatirlatma bipi calar.

return function(K: any): any
    local nat, P, Props = K.nat, K.P, K.Props
    local M: { [string]: any } = { on = false, beep_at = 0 }

    local MODELS = { "prop_am_camera_action_01a" }
    -- Gogsun ortasinda dik durur, mercek ileri bakar. Modelin mercegi +x yuzunde (cizdirilerek bakildi;
    -- once -y sanilmisti, kamera bu yuzden yan duruyordu). Ilk ikisi ayni durus: ince ve zirhli kiyafet.
    -- Oyundaki fotograftan ayarlandi: 2 cm geri, ustu gogse dogru 12 derece yatik.
    -- Digerleri kemik baska yone bakarsa denenir: takilinca olculur, onde duran kalir.
    local BODY = { { 0.0, 0.17, 0.36 }, { 0.0, 0.0, 1.5708 } }
    local FITS = {
        { name = "vucut kamerasi", { "SKEL_Spine3", { 0.076, 0.195, -0.018 }, { 1.534, 2.286, -0.633 } }, body = BODY },
        { name = "vucut kamerasi", { "SKEL_Spine3", { 0.046, -0.008, -0.228 }, { 1.277, 3.04, -1.495 } }, body = BODY },
        { name = "vucut kamerasi", { "SKEL_Spine3", { 0.046, -0.228, 0.008 }, { -0.022, 1.542, -0.293 } }, body = BODY },
        { name = "vucut kamerasi", { "SKEL_Spine3", { 0.046, 0.008, 0.228 }, { -1.277, -0.102, -1.647 } }, body = BODY },
        { name = "vucut kamerasi (govde)", body = BODY },
    }
    local THICK = { name = "vucut kamerasi", { "SKEL_Spine3", { 0.063, 0.241, -0.019 }, { 1.534, 2.286, -0.633 } }, body = { { 0.0, 0.215, 0.36 }, BODY[2] } }
    M.fit = 1
    local function fit(): any
        return if M.fit == 1 and M.thick then THICK else FITS[M.fit]
    end
    -- Kamera govdenin onunde mi? Sag ve ileri uzakligi olcer.
    local function measure(): (boolean, number, number)
        local x, y = K.pos(M.obj)
        local px, py = K.pos(P.ped)
        local fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", P.ped)
        if x == nil or px == nil or type(fx) ~= "number" then
            return true, 0, 0
        end
        local dx, dy = x - px, y - py
        local ahead, right = dx * fx + dy * fy, dx * fy - dy * fx
        return ahead > 0.06 and math.abs(right) < 0.15, ahead, right
    end
    -- Kosarken nesnenin yeri bir kare geriden okunuyor: olcum "yanlis" cikip kamerayi kemik yerine
    -- govdeye bagliyordu, o da yururken ustte kayiyordu. Yalniz bir saniyedir duran kisi olculur.
    local function settled(now: number): boolean
        local v = nat("ENTITY::GET_ENTITY_SPEED", "h->f32", P.ped)
        if type(v) == "number" and v > 0.15 then
            M.moving_at = now
        end
        return now - (M.moving_at or 0) > 1
    end
    local BEEP = 120 -- saniye

    local function take_off()
        if M.job ~= nil then
            M.job.cancelled = true
        end
        Props.drop(M.obj)
        M.job, M.obj, M.ped = nil, nil, nil
    end
    local function put_on()
        local model = Props.model(MODELS)
        if model == nil then
            return
        end
        local ped = P.ped
        M.ped, M.look, M.thick, M.fit = ped, K.now() + 6, K.thick(), 1
        M.job = Props.make(model, P.x, P.y, P.z, function(h)
            M.job, M.obj = nil, h
            K.Attach.pin(h, ped, fit())
            M.check_at = K.now() + 0.7
        end)
    end

    function M.number(): string
        return string.format("X60A%05d", 10000 + K.badge() * 7919 % 89999)
    end
    -- Ekrandaki iki satir
    function M.stamp(): (string, string)
        local function n(name: string, other: number): number
            local v = nat("CLOCK::" .. name, "->i32")
            return if type(v) == "number" then v else other
        end
        local s = nat("CLOCK::GET_CLOCK_SECONDS", "->i32")
        return string.format("%04d-%02d-%02d  %02d:%02d:%02d -0500", n("GET_CLOCK_YEAR", 2026), n("GET_CLOCK_MONTH", 0) + 1, n("GET_CLOCK_DAY_OF_MONTH", 1),
            n("GET_CLOCK_HOURS", 0), n("GET_CLOCK_MINUTES", 0), if type(s) == "number" then s else math.floor(K.now()) % 60), "AXON BODY 4  " .. M.number()
    end

    -- Saniyede birkac kez. want: gorevde ve ayarlarda acik
    function M.tick(want: boolean)
        local now = K.now()
        if want ~= M.on then
            M.on = want
            if want then
                M.beep_at = now + BEEP
                K.click("kamera")
            else
                take_off()
            end
        end
        if not want or P.ped == nil then
            return
        end
        if now >= M.beep_at then
            M.beep_at = now + BEEP
            K.click("kamera")
        end
        if M.ped ~= P.ped or M.thick ~= K.thick() then -- ilk kez ya da karakter / kiyafet degisti
            take_off()
            put_on()
        elseif M.obj ~= nil and M.check_at ~= nil and now >= M.check_at and P.veh == nil and settled(now) then
            M.check_at = nil
            if K.exists(M.obj) then
                local ok, ahead, right = measure()
                vise.log(string.format("quetra_fr: vucut kamerasi yonu %d: ileri %.2f, sag %.2f %s", M.fit, ahead, right, if ok then "tamam" else "yanlis"))
                if not ok and M.fit < #FITS then
                    M.fit += 1
                    K.Attach.pin(M.obj, P.ped, fit())
                    M.check_at = now + 0.7
                end
            end
        elseif M.job == nil and now >= (M.look or 0) then
            M.look = now + 5
            if M.obj == nil or not K.exists(M.obj) or not K.Attach.held(M.obj, P.ped) then
                M.tries = (M.tries or 0) + 1
                take_off()
                if M.tries <= 5 then
                    put_on()
                else
                    M.ped = P.ped -- olmuyor: yalniz ekran yazisi kalir
                    M.look = math.huge
                end
            end
        end
    end
    function M.clear()
        M.on = false
        take_off()
    end
    return M
end
