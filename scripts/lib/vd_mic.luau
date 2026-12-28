-- Quetra FR: telsize kendi sesinle konusma
--
-- Mod mikrofonu dinleyemez; bunu yanindaki QUETRA_TELSIZ programi yapar. Konusma tusu
-- basiliyken soyleneni bilgisayarda (internetsiz) yaziya cevirir ve anladigi istegin
-- numarasini klavyelerde bulunmayan F13-F18 tuslariyla buraya bildirir.
--   F13..F17: numaranin bitleri   F18: numara hazir
-- 31: soylenen anlasilmadi.

return function(K: any): any
    local M: { [string]: any } = { down = 0, warned = -999, warnings = 0 }
    local BITS, READY = { "F13", "F14", "F15", "F16", "F17" }, "F18"
    local UNKNOWN = 31
    local ANSWER = 5 -- saniye: tusu birakinca program bu surede cevap verir

    local function is_down(key: string): boolean
        local ok, on = pcall(vise.input.is_down, key)
        return ok and on == true
    end

    local function release()
        if M.on_air then
            M.on_air = nil
            K.Hand.talk(false)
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
            local code = 0
            for i, key in ipairs(BITS) do
                code += if is_down(key) then 2 ^ (i - 1) else 0
            end
            if code > 0 and M.until_at ~= nil and K.now() < M.until_at then
                M.until_at, M.works = nil, true
                release()
                if code == UNKNOWN then
                    K.unknown()
                else
                    vise.log("quetra_fr: sesli telsiz istegi " .. code)
                    K.command(code)
                end
            end
        end
    end

    -- ready: gorevde ve acik menu yok
    function M.tick(dt: number, ready: boolean)
        local now = K.now()
        if ready and is_down(K.key) then
            M.down += dt
            if M.down > 0.12 and not M.on_air then
                M.on_air = true
                K.Voice.cut(true)
                K.Voice.hold = true
                K.Hand.talk(true)
            end
            if M.on_air then
                M.until_at = now + ANSWER
            end
        else
            M.down = 0
            release()
        end
        listen()
        if M.until_at ~= nil and now >= M.until_at then
            M.until_at = nil
            if now - M.warned > 45 and M.warnings < 3 then
                M.warned, M.warnings = now, M.warnings + 1
                K.silent()
            end
        end
    end

    function M.stop()
        release()
        M.until_at = nil
    end
    return M
end
