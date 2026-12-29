-- Quetra FR: K-9 ekibi
--
-- Bir egitmen ve kopegi yaya gelir. Egitmen diger destek memurlari gibi oyuncuyu izler
-- (S.officers); kopek egitmenin yaninda durur, istenince kisiyi ya da araci koklar,
-- yaya kacan supheliyi kovalar ve durdurur. Oyuncunun komutlari: otur, yat, bekle, takip et,
-- yakala, havla (olay yeri sayfasi ya da N ile sesli). Otur, yat ya da bekle denen kopek
-- yeni bir komuta kadar yerinden ayrilmaz, kovalamaya da kendiliginden kalkmaz.

return function(K: any): any
    local nat, S, P, Sub, Task, Motion = K.nat, K.S, K.P, K.Sub, K.Task, K.Motion
    local say, note, chance = K.say, K.note, K.chance
    local M: { [string]: any } = { team = nil, going = {} }

    local DOGS = { "crm_dog_shepherdgerman_m_00", "crm_dog_malinoisbelgian_m_00", "crm_dog_shepherdaustralian_m_00" }
    -- kopegin tanidigi kokular
    local SCENT = { ["paketlenmiş uyuşturucu"] = true, ["ruhsatsız tabanca"] = true, ["yüklü miktarda nakit ve hassas terazi"] = true }
    local STAY, FAR, CHASE = 900, 140, 70 -- saniye, metre, metre

    -- Oyunun kendi kopek hareketleri: once orta boy, yoksa iri kopek
    local CLIPS = "ambient@scenarios@creatures@land@mammal@dog@"
    local function clips(name: string, part: string, clip: string, once: boolean?): any
        return { { CLIPS .. "medium@" .. name .. "@" .. part, clip, once = once }, { CLIPS .. "x-large@" .. name .. "@" .. part, clip, once = once } }
    end
    local POSE = {
        sit = { down = clips("sitting", "stand_enter", "enter", true), base = clips("sitting", "base", "base"), up = clips("sitting", "stand_exit", "exit", true), down_secs = 2.85, up_secs = 1.7 },
        lie = { down = clips("resting", "stand_enter", "enter", true), base = clips("resting", "base", "base"), up = clips("resting", "stand_exit", "exit", true), down_secs = 1.55, up_secs = 1.55 },
    }
    local function moving(dog: any): boolean
        for _, j in ipairs(Motion.jobs) do
            if j.ped == dog then
                return true
            end
        end
        return false
    end
    -- Oturan ya da yatan kopegi kaldirir. fast: kalkma hareketini beklemeden
    local function rise(t: any, fast: boolean?)
        local p = POSE[t.pose]
        t.pose, t.based = nil, nil
        if p ~= nil and K.exists(t.dog) then
            Motion.stop(t.dog)
            if not fast then
                Motion.play(t.dog, p.up, p.up_secs)
                t.up_at = K.now() + p.up_secs + 0.2
            end
        end
    end
    local function settle(t: any, pose: string)
        local p = POSE[pose]
        t.pose, t.based = pose, nil
        Task.stand(t.dog, 1200000)
        Motion.load(p.base)
        Motion.play(t.dog, p.down, p.down_secs)
    end

    local function valid_dogs(): { string }
        local out = {}
        for _, name in ipairs(DOGS) do
            if nat("STREAMING::IS_MODEL_VALID", "u64->b", vise.mm3_64(name)) == true then
                table.insert(out, name)
            end
        end
        return out
    end

    function M.active(): boolean
        local t = M.team
        return t ~= nil and K.alive(t.dog)
    end
    -- Bizim kopek mi?
    function M.has(ped: any): boolean
        local t = M.team
        if t ~= nil and t.dog == ped then
            return true
        end
        for _, g in ipairs(M.going) do
            if g.dog == ped then
                return true
            end
        end
        return false
    end

    local function handler_alive(t: any): boolean
        return t.man ~= nil and K.alive(t.man.ped)
    end
    local function speak(t: any, text: string)
        say("K-9 eğitmeni", text, nil, { ped = if handler_alive(t) then t.man.ped else nil })
    end

    function M.call()
        if M.team ~= nil or M.wait ~= nil then
            note("K-9 ekibi zaten seninle", "K-9")
            return
        end
        local models = valid_dogs()
        if #models == 0 then
            say("Merkez", "K-9 ekibi şu an müsait değil.")
            return
        elseif not K.ready("k9", 60) then
            return
        end
        say("Merkez", "Anlaşıldı, K-9 ekibi yolda.")
        local mine = {}
        M.wait = mine
        local x, y, z = P.x - P.fx * 18, P.y - P.fy * 18, P.z
        K.spawn(models, x, y, z, function(dog)
            if M.wait ~= mine then
                if dog ~= nil then
                    K.release(dog)
                end
                return
            elseif dog == nil then
                M.wait = nil
                S.ready.k9 = K.now() + 5
                say("Merkez", "K-9 ekibi şu an müsait değil.")
                return
            end
            Task.friend(dog)
            Task.stand(dog, 6000)
            M.wait = nil
            local t: { [string]: any } = { dog = dog, since = K.now(), act = 0, mode = "heel" }
            M.team = t
            K.spawn(K.D.PEDS.officer, x + 1.5, y, z, function(ped)
                if ped == nil then
                    return -- kopek yalniz da calisir: oyuncuyu izler
                elseif M.team ~= t then
                    K.send_off(ped)
                    return
                end
                Task.friend(ped)
                K.arm(ped)
                t.man = { ped = ped, since = K.now(), act = 0, k9 = true }
                table.insert(S.officers, t.man)
                speak(t, "K-9 ekibi geldi. Köpek emrinde.")
            end)
        end)
    end

    -- Kopek gozden uzaklasinca birakilir.
    local function leave(t: any)
        rise(t, true)
        M.team = nil
        if t.man ~= nil then
            t.man.off = true
        end
        if K.exists(t.dog) then
            table.insert(M.going, { dog = t.dog, man = t.man, since = K.now(), act = 0 })
        end
    end
    function M.dismiss()
        local t = M.team
        if t ~= nil then
            say("Sen", "Teşekkürler, köpeği götürebilirsin.")
            leave(t)
        end
    end

    -- goal: { ped = , s = } ya da { veh = , s = , car = }
    local function sniff(goal: any): boolean
        local t = M.team
        if t == nil or not K.alive(t.dog) then
            note("Yanında K-9 ekibi yok, telsizden çağırabilirsin", "K-9")
            return false
        elseif t.mode ~= "heel" then
            note("Köpek şu an meşgul", "K-9")
            return false
        end
        rise(t, true)
        t.order = nil
        t.mode, t.goal, t.mode_at, t.act = "sniff", goal, K.now(), 0
        say("Sen", "Köpek burayı koklasın.")
        return true
    end
    function M.sniff_person(s: any)
        if sniff({ e = s.ped, s = s, reach = 2.2 }) then
            s.seen.k9 = true
        end
    end
    function M.sniff_car(veh: any, rec: any, s: any)
        if sniff({ e = veh, s = s, car = rec, reach = 4.2 }) and s ~= nil then
            s.seen.k9_car = true
        end
    end

    local function smells(g: any): boolean
        if g.car ~= nil then
            return g.car.illegal ~= nil and SCENT[g.car.illegal] == true
        end
        return g.s.id.drugs or (g.s.id.illegal ~= nil and SCENT[g.s.id.illegal] == true)
    end

    local function verdict(t: any)
        local g = t.goal
        if not K.exists(g.e) or (g.s ~= nil and g.s.result ~= nil) then
            return
        end
        if smells(g) then
            nat("TASK::TASK_BARK", "h,h,b->", t.dog, g.e, true)
            if g.s ~= nil then
                g.s.cause = true
            end
            if g.car ~= nil then
                g.car.scent = true
            end
            speak(t, "Köpek tepki verdi, burada bir şey var!")
            note("Arama yapmak için gerekçen var", "K-9", "warn")
        else
            speak(t, "Köpek tepki vermedi, temiz görünüyor.")
        end
    end

    -- Yaya kacan ya da saldiran en yakin supheli.
    local function runner(t: any): any
        local best, best_d = nil, CHASE
        for _, s in ipairs(S.subs) do
            if (s.state == "fleeing" or s.state == "hostile") and K.alive(s.ped) and K.vehicle_of(s.ped) == nil then
                local d = K.gap(t.dog, s.ped)
                if d < best_d then
                    best, best_d = s, d
                end
            end
        end
        return best, best_d
    end

    -- kind: sit, lie, stay, heel, catch, bark
    function M.order(kind: string)
        local t = M.team
        if t == nil or not K.alive(t.dog) then
            note("Yanında K-9 ekibi yok, telsizden çağırabilirsin", "K-9")
            return
        elseif t.mode == "chase" and kind ~= "heel" then
            note("Köpek şu an meşgul", "K-9")
            return
        end
        if kind == "catch" then
            say("Sen", "Yakala!")
            if runner(t) == nil then
                note("Köpek yalnızca kaçan ya da saldıran kişiyi yakalar", "K-9")
                return
            end
            rise(t, true)
            t.order, t.mode, t.act = nil, "heel", 0
            return
        end
        t.mode, t.goal, t.near, t.act = "heel", nil, nil, 0
        if kind == "bark" then
            say("Sen", "Havla!")
            rise(t, true)
            t.order = "stay"
            t.act = K.now() + 5
            local s = if M.facing ~= nil then M.facing() else nil
            nat("TASK::TASK_BARK", "h,h,b->", t.dog, if s ~= nil then s.ped else P.ped, true)
        elseif kind == "heel" then
            say("Sen", "Yanıma gel!")
            rise(t)
            t.order, t.mine = nil, true
        else
            if kind == "sit" then
                say("Sen", "Otur!")
            elseif kind == "lie" then
                say("Sen", "Yat!")
            else
                say("Sen", "Bekle!")
            end
            if t.pose ~= nil and t.pose ~= kind and kind ~= "stay" then
                rise(t, true)
            end
            t.order = kind -- bekle denince oturuyorsa oturmaya devam eder
        end
    end

    -- Otur, yat, bekle: yerinde tutar.
    local function keep(t: any, now: number)
        if t.pose ~= nil then
            if not t.based and not moving(t.dog) then
                t.based = true
                Motion.play(t.dog, POSE[t.pose].base)
            end
        elseif POSE[t.order] ~= nil then
            settle(t, t.order)
        elseif now >= t.act then
            t.act = now + 60
            Task.stand(t.dog, 120000)
        end
    end

    function M.tick()
        local now = K.now()
        for i = #M.going, 1, -1 do
            local g = M.going[i]
            if not K.exists(g.dog) then
                table.remove(M.going, i)
            elseif K.dist_to(g.dog) > 45 or now - g.since > 60 or not K.alive(g.dog) then
                table.remove(M.going, i)
                K.release(g.dog)
            elseif now >= g.act then
                g.act = now + 4
                if g.man ~= nil and K.alive(g.man.ped) then
                    Task.go_to(g.dog, g.man.ped, 1.5, 1.5)
                else
                    Task.wander(g.dog)
                end
            end
        end
        local t = M.team
        if t == nil then
            return
        elseif not K.alive(t.dog) then
            say("Merkez", "K-9 köpeği yaralandı! Bölgeye veteriner gönderiliyor.")
            leave(t)
            return
        end
        local lead = if handler_alive(t) and not t.mine then t.man.ped else P.ped
        if t.man ~= nil then
            t.man.since = now -- calistigi surece egitmen gitmez
        end
        if t.mode == "heel" and (now - t.since > STAY or K.dist_to(t.dog) > FAR) then
            note("K-9 ekibi bölgeden ayrılıyor", "K-9", "radio")
            leave(t)
            return
        end
        local prey, prey_d = nil, 0
        if t.order == nil then
            prey, prey_d = runner(t)
        end
        if prey ~= nil then
            t.mode = "chase"
            if t.up_at ~= nil then
                t.up_at = nil
                Motion.stop(t.dog)
            end
            if prey_d < 2.4 then
                if now >= (t.bite or 0) then
                    t.bite = now + 1.5
                    if chance(if prey.armed and prey.state == "hostile" then 0.45 else 0.8) then
                        Sub.surrender(prey)
                        speak(t, "Köpek şüpheliyi durdurdu!")
                        t.mode, t.act = "heel", 0
                    end
                end
            elseif now >= t.act then
                t.act = now + 1
                Task.go_to(t.dog, prey.ped, 0.6, 3.0)
            end
            return
        elseif t.mode == "chase" then
            t.mode, t.act = "heel", 0
        end
        if t.mode == "sniff" then
            local g = t.goal
            local age = now - t.mode_at
            if not K.exists(g.e) then
                t.mode, t.act = "heel", 0
            elseif t.near == nil then
                if K.gap(t.dog, g.e) < g.reach or age > 14 then
                    t.near = now
                    Task.stand(t.dog, 5000)
                    Motion.face(t.dog, g.e)
                elseif now >= t.act then
                    t.act = now + 1.5
                    Task.go_to(t.dog, g.e, if g.car ~= nil then 2.6 else 1.0, 2.0)
                end
            elseif now - t.near > 3 then
                t.near, t.mode, t.act = nil, "heel", now + 2.5
                verdict(t)
            end
        elseif t.order ~= nil then
            keep(t, now)
        elseif t.up_at ~= nil and now < t.up_at then
            return -- kalkiyor
        elseif now >= t.act then
            t.up_at = nil
            t.act = now + 2
            local d = K.gap(t.dog, lead)
            if d > 3 then
                Task.go_to(t.dog, lead, 1.6, if d > 9 then 3.0 else 1.5)
            end
        end
    end

    function M.clear()
        M.wait = nil
        local t = M.team
        M.team = nil
        if t ~= nil and K.exists(t.dog) then
            K.release(t.dog)
        end
        for _, g in ipairs(M.going) do
            if K.exists(g.dog) then
                K.release(g.dog)
            end
        end
        table.clear(M.going)
    end
    return M
end
