-- Quetra FR: karsidaki kisiye kendi sesinle komut (N tusu)
--
-- Numaralar quetra_fr_telsiz/komutlar_kisi.txt ile ortaktir. Sozu oyuncu kendisi soyledigi
-- icin onun replikleri bir daha seslendirilmez; yalniz karsidaki cevap verir.

return function(K: any): any
    local S, P, Sub, Act, Motion, Task, Voice, D = K.S, K.P, K.Sub, K.Act, K.Motion, K.Task, K.Voice, K.D
    local M: { [string]: any } = {}

    local REACH = 9 -- metre
    local ON_FOOT = { hands = true, talk = true }
    local BY_CAR = { stopped = true, passenger = true }
    local LED = { cuffed = true, follow = true }
    local WILD = { fleeing = true, hostile = true }

    local function answer(s: any, list: any)
        K.say(s.id.name, K.pick(list), nil, { ped = s.ped })
    end
    local function calm(s: any): boolean
        return ON_FOOT[s.state] or BY_CAR[s.state] or (s.state == "idle" and K.vehicle_of(s.ped) == nil)
    end
    local function no(text: string)
        K.note(text, "Konuşma")
    end

    -- Kisi oyuncuya yakinken teslim olduysa fn calisir.
    local function when_up(s: any, fn: () -> ())
        local tries = 0
        local function look()
            tries += 1
            if s.result ~= nil or P.ped == nil then
                return
            elseif s.state == "hands" and K.dist_to(s.ped) < 5 then
                fn()
            elseif tries < 12 and s.state ~= "cuffing" then
                Motion.after(0.5, look)
            end
        end
        Motion.after(0.5, look)
    end

    local function hands_up(s: any)
        if s.state == "talk" then
            Sub.surrender(s)
        elseif BY_CAR[s.state] then
            Sub.order_out(s)
        elseif s.state == "idle" or WILD[s.state] then
            K.Contact.warn(s.ped, true)
        elseif s.state ~= "hands" then
            no("Bu kişi zaten gözaltında")
        end
    end

    local function arrest(s: any)
        s.extra = nil
        if s.state == "hands" or s.state == "talk" then
            Sub.cuff(s)
            answer(s, D.SAY.arrest)
        elseif calm(s) or WILD[s.state] or s.state == "exiting" then
            if s.state ~= "exiting" then
                hands_up(s)
            end
            when_up(s, function()
                Sub.cuff(s)
            end)
        else
            no("Bu kişi zaten gözaltında")
        end
    end

    local function release(s: any)
        if LED[s.state] then
            Act.uncuff(s)
            answer(s, D.SAY.free)
        elseif ON_FOOT[s.state] or BY_CAR[s.state] then
            answer(s, D.SAY.free)
            if s.extra then
                Sub.finish(s, "released")
            else
                Act.warn(s)
            end
        else
            no("Bu kişiyi şimdi bırakamazsın")
        end
    end

    local function if_calm(s: any, fn: (any) -> ())
        if calm(s) then
            fn(s)
        else
            no("Önce kişiyi durdur")
        end
    end
    local function ask(i: number): (any) -> ()
        return function(s)
            if_calm(s, function()
                Act.ask(s, K.ASK[i])
            end)
        end
    end
    local function with_car(s: any, fn: (any) -> ())
        if s.car == nil then
            no("Bu kişinin yanında aracı yok")
        else
            fn(s)
        end
    end

    -- Cagriya ozel satirlar (vd_calls): { ad, islem, numara }
    local function option(s: any, code: number): (() -> ())?
        if s.options ~= nil and (calm(s) or s.state == "exiting") then
            for _, o in ipairs(s.options(s)) do
                if o[3] == code then
                    return o[2]
                end
            end
        end
        return nil
    end
    local function special(code: number): (any) -> ()
        return function(s)
            local fn = option(s, code)
            if fn ~= nil then
                fn()
            elseif WILD[s.state] then
                no("Önce kişiyi durdur")
            else
                no(if s.options ~= nil then "Önce herkesi dinle" else "Bu kişi için buna gerek yok")
            end
        end
    end
    local function leave(s: any)
        local fn = option(s, 20)
        if fn ~= nil then
            fn()
        elseif calm(s) then
            answer(s, D.SAY.obey)
            if s.extra then
                Sub.finish(s, "released")
            else
                Act.warn(s)
            end
        else
            no(if WILD[s.state] then "Önce kişiyi durdur" else "Bu kişiyi şimdi bırakamazsın")
        end
    end
    local function calm_down(s: any)
        local fn = option(s, 21)
        if fn ~= nil then
            fn()
        elseif WILD[s.state] then
            K.Contact.warn(s.ped, true)
        elseif s.options ~= nil then
            no("Önce herkesi dinle")
        else
            answer(s, D.SAY.obey)
        end
    end

    local ORDERS: { (any) -> () } = {
        function(s) if_calm(s, Act.papers) end, -- 1: kimlik
        arrest, -- 2
        hands_up, -- 3
        function(s) -- 4: ustunu ara
            if ON_FOOT[s.state] or LED[s.state] then
                answer(s, D.SAY.obey)
                Act.search(s)
            else
                no(if BY_CAR[s.state] then "Önce araçtan indir" else "Önce kişiyi durdur")
            end
        end,
        function(s) -- 5: aracini ara
            with_car(s, function()
                if ON_FOOT[s.state] or LED[s.state] then
                    Act.search_car(s)
                else
                    no("Önce araçtan indir")
                end
            end)
        end,
        function(s) -- 6: aracini arayabilir miyim
            with_car(s, function()
                if s.seen.consent then
                    K.say(s.id.name, "Cevabımı verdim.", nil, { ped = s.ped })
                else
                    if_calm(s, Act.consent)
                end
            end)
        end,
        function(s) -- 7: aractan in
            if BY_CAR[s.state] then
                answer(s, D.SAY.obey)
                Sub.order_out(s)
            elseif s.state == "in_car" then
                Task.leave_car(s.ped)
            else
                no("Bu kişi araçta değil")
            end
        end,
        function(s) -- 8: beni takip et
            if s.state == "cuffed" then
                answer(s, D.SAY.obey)
                Sub.set(s, "follow")
            elseif s.state == "stopped" then
                answer(s, D.SAY.obey)
                Sub.set(s, "convoy")
            elseif s.state ~= "follow" and s.state ~= "convoy" then
                no("Kelepçeli ya da aracında olan biri seni takip edebilir")
            end
        end,
        function(s) -- 9: bekle, dur
            if s.state == "follow" then
                Task.clear(s.ped)
                Sub.set(s, "cuffed")
            elseif s.state == "convoy" then
                Sub.set(s, "stopped")
            elseif WILD[s.state] then
                K.Contact.warn(s.ped, true)
            elseif s.state == "idle" and K.vehicle_of(s.ped) == nil and s.options == nil then
                Sub.set(s, "talk")
            end
            if s.state == "talk" and not s.seen.greeted then
                s.seen.greeted = true
                answer(s, D.SAY.greet_calm)
            end
        end,
        function(s) -- 10: araca bin
            if LED[s.state] then
                Act.board(s)
            else
                no("Önce kelepçele")
            end
        end,
        release, -- 11
        function(s) if_calm(s, Act.breath) end, -- 12
        function(s) if_calm(s, Act.drug_test) end, -- 13
        function(s) if_calm(s, Act.balance_test) end, -- 14
        function(s) -- 15: anlat
            if WILD[s.state] then
                no("Önce kişiyi durdur")
            elseif s.talk ~= nil and s.said < #s.talk then
                Act.talk(s)
            else
                answer(s, D.SAY.nothing)
            end
        end,
        ask(1), ask(2), ask(3), -- 16-18
        function(s) -- 19: ceza; isaretli kalem yoksa simdiye kadar gorulenler yazilir
            if s.extra or not (ON_FOOT[s.state] or BY_CAR[s.state]) then
                no("Bu kişiye şimdi ceza yazılamaz")
                return
            end
            if next(s.cites) == nil then
                for _, c in ipairs(D.CITES) do
                    s.cites[c[1]] = K.cite_hint(s, c[1]) ~= nil or nil
                end
            end
            if next(s.cites) == nil then
                no("Gördüğün bir ihlal yok. Kalemi menüden seçebilirsin.")
            else
                Act.ticket(s)
            end
        end,
        leave, -- 20: burayi terk et
        calm_down, -- 21: sakin olun
        special(22), -- kaza tutanagi
        special(23), -- kontagi cevir
        special(24), -- ailesine haber ver
    }
    -- 25-28 ve 32-34; 29-31 vd_mic'in kendi numaralaridir
    ORDERS[25] = function(s) -- silah yoklamasi
        if ON_FOOT[s.state] or LED[s.state] then
            answer(s, D.SAY.obey)
            Act.more.frisk(s)
        else
            no(if BY_CAR[s.state] then "Önce araçtan indir" else "Önce kişiyi durdur")
        end
    end
    ORDERS[26] = function(s) -- haklarini oku
        if LED[s.state] or s.state == "in_car" then
            Act.more.rights(s)
        else
            no("Önce kelepçele")
        end
    end
    ORDERS[27] = function(s) -- sorgu
        if LED[s.state] or s.state == "in_car" then
            Act.more.interrogate(s)
        else
            no("Önce kelepçele")
        end
    end
    ORDERS[28] = function(s) -- kontagi kapat
        if s.state == "stopped" then
            Act.more.keys(s)
        else
            no("Bu kişi araçta değil")
        end
    end
    ORDERS[32] = function(s) if_calm(s, Act.more.permit) end
    ORDERS[33] = function(s) -- mahkeme celbi
        if s.extra or not (ON_FOOT[s.state] or BY_CAR[s.state]) then
            no("Bu kişiye şimdi ceza yazılamaz")
        else
            Act.more.summons(s)
        end
    end
    ORDERS[34] = function(s) -- kopek koklasin
        if s.state == "stopped" and s.car ~= nil then
            S.k9.sniff_car(s.veh, s.car, s)
        elseif ON_FOOT[s.state] or LED[s.state] then
            S.k9.sniff_person(s)
        else
            no("Önce kişiyi durdur")
        end
    end
    local STOP = { [2] = true, [3] = true, [9] = true, [21] = true } -- uzaktaki kacana da soylenebilir

    -- Konusulan kisi: kacana seslenis, yoksa oyuncunun onundeki.
    local function listener(code: number): any
        if STOP[code] then
            local s = K.Contact.runner()
            if s ~= nil then
                return s
            end
        end
        return K.Contact.facing(REACH)
    end

    local function quietly(fn: () -> ())
        Voice.hush = true
        local ok, err = pcall(fn)
        Voice.hush = nil
        if not ok then
            error(err, 0)
        end
    end

    local DOG = { [35] = "sit", [36] = "lie", [37] = "stay", [38] = "heel", [39] = "catch", [40] = "bark" }

    function M.command(code: number)
        if DOG[code] ~= nil then
            quietly(function() S.k9.order(DOG[code]) end)
            return
        end
        local fn = ORDERS[code]
        if fn == nil then
            return
        end
        quietly(function()
            if P.veh ~= nil and code == 9 then
                K.press_stop() -- aractan: onundeki araci durdur
                return
            end
            local s = listener(code)
            if s == nil and (code == 8 or code == 9) and S.k9.active() then
                S.k9.order(if code == 8 then "heel" else "stay") -- onunde kimse yokken soz kopegedir
            elseif s == nil then
                no("Önünde konuşacak kimse yok")
            elseif s.result == nil then
                fn(s)
            end
        end)
    end

    function M.unknown()
        local s = K.Contact.facing(REACH, true)
        if s ~= nil and not WILD[s.state] then
            answer(s, D.SAY.what)
        else
            no("Anlaşılmadı, tekrar söyle")
        end
    end
    M.count = #ORDERS
    return M
end
