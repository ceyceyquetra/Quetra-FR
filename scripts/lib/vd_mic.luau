-- Quetra FR: kendi sesinle konusma (telsiz ve karsidaki kisi)
--
-- Mod mikrofonu dinleyemez; bunu yanindaki QUETRA_TELSIZ programi yapar. Konusma tusu
-- basiliyken soyleneni bilgisayarda (internetsiz) yaziya cevirir ve anladigi istegin
-- numarasini klavyelerde bulunmayan F13-F20 tuslariyla buraya bildirir.
--   F13..F17 ve F20: numaranin bitleri   F18: numara hazir   F19: soz telsize degil, kisiye
-- 31: soylenen anlasilmadi. Kisiyle konusurken 30: cevap hazirlaniyor (bekle), 29: cevap hazir (vd_chat).

return function(K: any): any
    local M: { [string]: any } = { warned = -999, warnings = 0 }
    local BITS, READY, PEOPLE = { "F13", "F14", "F15", "F16", "F17", "F20" }, "F18", "F19"
    local UNKNOWN = 31
    local ANSWER = 5 -- saniye: tusu birakinca program bu surede cevap verir
    local THINKING, PATIENCE = 30, 25

    -- Telsize konusurken el yakaya gider; kisiyle konusurken gitmez.
    local radio: any = { key = K.key, air = true, log = "sesli telsiz istegi ", down = 0, to = K }
    M.people = { key = K.people_key, log = "kisiye sesli komut ", down = 0 } -- to: vd_orders

    local function is_down(key: string): boolean
        local ok, on = pcall(vise.input.is_down, key)
        return ok and on == true
    end

    local function release()
        if M.on_air ~= nil then
            if M.on_air.air then
                K.Hand.talk(false)
                K.Voice.click("birak")
            end
            M.on_air = nil
            K.Voice.hold = false
        end
    end

    local function listen()
        if not is_down(READY) then
            M.seen = nil
            return
        end
        if M.seen == nil then
            M.seen = 1 -- tuslarin hepsi basilmis olsun diye bir kare beklenir
        elseif M.seen == 1 then
            M.seen = 2
            local c = if is_down(PEOPLE) then M.people else radio
            local code = 0
            for i, key in ipairs(BITS) do
                code += if is_down(key) then 2 ^ (i - 1) else 0
            end
            if code > 0 and c.until_at ~= nil and K.now() < c.until_at then
                M.works = true
                c.until_at = if c == M.people and code == THINKING then K.now() + PATIENCE else nil
                c.wait = c.until_at -- cevap gelene kadar yeni soz alinmaz, yoksa beklenen cevap kaybolur
                if M.on_air == c then
                    release()
                end
                if code == UNKNOWN then
                    c.to.unknown()
                else
                    vise.log("quetra_fr: " .. c.log .. code)
                    c.to.command(code)
                end
            end
        end
    end

    local function hold(c: any, dt: number, ready: boolean)
        local now = K.now()
        if ready and c.to ~= nil and is_down(c.key) and (M.on_air == nil or M.on_air == c) and (c.wait == nil or now >= c.wait) then
            c.down += dt
            if c.down > 0.12 and M.on_air == nil then
                M.on_air = c
                K.Voice.cut(true)
                K.Voice.hold = true
                if c.air then
                    K.Hand.talk(true)
                    K.Voice.click("bas")
                elseif c.to.begin ~= nil then
                    c.to.begin()
                end
            end
            if M.on_air == c then
                c.until_at = now + ANSWER
            end
        else
            c.down = 0
            if M.on_air == c then
                release()
            end
        end
    end

    -- ready: gorevde ve acik menu yok
    function M.tick(dt: number, ready: boolean)
        hold(radio, dt, ready)
        hold(M.people, dt, ready)
        listen()
        local now = K.now()
        for _, c in ipairs({ radio, M.people }) do
            if c.until_at ~= nil and now >= c.until_at then
                c.until_at = nil
                if now - M.warned > 45 and M.warnings < 3 then
                    M.warned, M.warnings = now, M.warnings + 1
                    K.silent()
                end
            end
        end
    end

    function M.stop()
        release()
        radio.until_at, M.people.until_at, M.people.wait = nil, nil, nil
    end
    return M
end
