-- Quetra FR: tekerlek menu (menu tusu basili tutulunca)
--
-- Fareyle yon secilir, tus birakilinca secilen is yapilir; ortada birakmak vazgecmektir.
-- Ikinci tekerlek (destek) tus birakilmis halde acilir: menu tusu ya da sol tik secer.
-- Yayayken WASD, aractayken 1-6 tuslari da yon secer. Tusa kisa basinca eski menu acilir.
-- Dilimler ve simgeler hazir resimdir (kur/tekerlek37.py cizer, PARTS oradan gelir).

return function(K: any): any
    local UI, Hud, nat, P = K.UI, K.Hud, K.nat, K.P
    local Draw = UI.draw
    local M: { [string]: any } = { held = 0, down = false, armed = false }

    local HOLD = 0.22 -- saniye: bundan kisa basis eski menuyu acar
    local N, ICON = 6, 74
    -- { resimdeki yer }, { merkeze gore ekrandaki yer }: ustten baslar, saat yonunde
    local PARTS = {
        { { 2, 2, 418, 257 }, { -139.3, -282.0, 278.7, 171.3 } },
        { { 2, 263, 326, 363 }, { 64.7, -242.7, 217.3, 242.0 } },
        { { 332, 263, 326, 363 }, { 64.7, 0.7, 217.3, 242.0 } },
        { { 424, 2, 418, 257 }, { -139.3, 110.7, 278.7, 171.3 } },
        { { 662, 263, 326, 363 }, { -282.0, 0.7, 217.3, 242.0 } },
        { { 2, 630, 326, 363 }, { -282.0, -242.7, 217.3, 242.0 } },
    }
    local DISC, RING = { 332, 630, 300, 300 }, { 636, 630, 302, 302 }
    local ICONS = { stop = 0, radar = 1, air = 2, mdt = 3, patrol = 4, plate = 5, dog = 6, swat = 7, medic = 8, tow = 9, van = 10, chase = 11, spike = 12, block = 13, over = 14 }
    local C = Hud.colors -- renkler menuyle ayni
    local NAVY, PICKED, GOLD = C.card, C.accent, C.ring

    -- Girdi -------------------------------------------------------------------------------

    local function key_of(name: string): number
        local h = vise.joaat(name)
        return if h < 0 then h + 4294967296 else h
    end
    local function down(key: string): boolean
        local ok, on = pcall(vise.input.is_down, key)
        return ok and on == true
    end
    local function pressed(key: number): boolean
        return nat("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, key) == true
    end
    local function off(key: number)
        nat("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, key, true)
    end
    local ATTACK, VEH_ATTACK, ACCEPT = key_of("INPUT_ATTACK"), key_of("INPUT_VEH_ATTACK"), key_of("INPUT_CURSOR_ACCEPT")
    local MELEE = 0xB2F377E8 -- arayuz kutuphanesinin de kapattigi
    local WALK = {
        key_of("INPUT_MOVE_LR"), key_of("INPUT_MOVE_UD"), key_of("INPUT_MOVE_UP_ONLY"), key_of("INPUT_MOVE_DOWN_ONLY"),
        key_of("INPUT_MOVE_LEFT_ONLY"), key_of("INPUT_MOVE_RIGHT_ONLY"), key_of("INPUT_SPRINT"), key_of("INPUT_JUMP"),
    }

    -- Fare: oyun fare hareketini bakis girdisi olarak vermiyor (hep 0), ama kamerayi donduruyor.
    -- Bu yuzden hareket kameranin donusunden okunur, sonra kamera acilistaki yerine geri konur.
    -- Geri koymak ekranda titreme yapiyordu (her kare donup geri geliyordu): goruntu bu sirada duran
    -- ikinci bir kameradan verilir, oyunun kamerasi onun arkasinda doner. Ikinci kamera olmazsa geri de
    -- konmaz; kamera fareyle doner ama titremez.
    -- Iki kamera arasindaki gecis yumusaktir (EASE). Acilis gecisi surerken geri konmaz: o sirada oyunun
    -- kamerasi hala goruntudedir, titrerdi.
    local EASE = 0.2 -- saniye
    local cam: { [string]: any } = { degrees = false, hold = true, bad = 0, fails = 0, fixed = true, silent = 0, time = 0, shut = 0 }
    local function wrap(a: number): number
        return (a + math.pi) % (2 * math.pi) - math.pi
    end
    local function good(v: any): boolean
        return type(v) == "number" and v == v and math.abs(v) < 1000
    end
    local function look(): (number?, number)
        local rx, _, rz = nat("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
        if not good(rx) or not good(rz) then
            return nil, 0
        end
        if not cam.degrees and (math.abs(rz) > 3.2 or math.abs(rx) > 3.2) then
            cam.degrees, cam.yaw, cam.remake = true, nil, true
        end
        local k = if cam.degrees then math.pi / 180 else 1
        return rz * k, rx * k
    end
    local function body(): number
        return math.atan2(-P.fx, P.fy)
    end
    local function drop()
        if cam.id ~= nil then
            nat("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
            nat("CAMERA::SET_CAM_ACTIVE", "i32,b->", cam.id, false)
            nat("CAMERA::DESTROY_CAM", "i32,b->", cam.id, false)
            cam.id, cam.left, cam.easing = nil, nil, nil
        end
    end
    local function give_up(why: string)
        cam.fixed, cam.h, cam.cut, cam.astray = false, nil, false, false
        drop()
        vise.log("quetra_fr: tekerlek: sabit kamera birakildi, " .. why)
    end
    local function aim_cam()
        nat("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam.id, cam.still_pitch, 0, wrap(cam.still_yaw + (if P.veh ~= nil then body() - cam.still_body else 0)), 2, true)
    end
    -- Oyunun kamerasinin oldugu yere duran bir kamera koyar; aractayken arabaya baglanir.
    local function still(yaw: number, pitch: number)
        local x, y, z = nat("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
        local fov = nat("CAMERA::GET_GAMEPLAY_CAM_FOV", "->f32")
        if not good(fov) or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" or fov < 5 or fov > 120 then
            give_up("kameranin yeri okunamadi")
            return
        elseif (x - P.x) ^ 2 + (y - P.y) ^ 2 < (if P.veh ~= nil then 2.2 else 0.25) then
            return -- birinci sahis gorusu: kafa ve torpido goruntuye girerdi
        end
        if not cam.degrees then
            local to = math.atan2(x - P.x, P.y - y)
            if math.abs(wrap(math.rad(yaw) - to)) + 0.3 < math.abs(wrap(yaw - to)) then
                cam.degrees, yaw, pitch = true, math.rad(yaw), math.rad(pitch)
            end
        end
        local id = nat("CAMERA::CREATE_CAMERA", "u32,b->i32", key_of("DEFAULT_SCRIPTED_CAMERA"), true)
        if type(id) ~= "number" or id == 0 or id == -1 then
            give_up("kamera olusmadi")
            return
        end
        cam.id, cam.left, cam.easing, cam.age, cam.seen, cam.time = id, nil, nil, 0, false, 0
        cam.x, cam.y, cam.z = x, y, z
        cam.still_yaw, cam.still_pitch, cam.still_body = yaw, pitch, body()
        nat("CAMERA::SET_CAM_COORD", "i32,v3,b->", id, x, y, z, true)
        if P.veh ~= nil then
            local ox, oy, oz = nat("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", P.veh, x, y, z)
            if type(ox) ~= "number" then
                give_up("arabaya baglanamadi")
                return
            end
            cam.x, cam.y, cam.z = ox, oy, oz -- arabaya gore
            nat("CAMERA::ATTACH_CAM_TO_ENTITY", "i32,h,v3,b->", id, P.veh, ox, oy, oz, true)
        end
        aim_cam()
        nat("CAMERA::SET_CAM_FOV", "i32,f32->", id, fov)
        nat("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, true, math.floor(EASE * 1000), true, false, 0)
    end
    -- Duran kamera gercekten gorunuyor mu? Baska yeri gosteriyorsa hemen birakilir.
    local function watch_cam()
        cam.age += 1
        aim_cam()
        if cam.age >= 3 and cam.time > EASE + 0.1 and (not cam.seen or cam.age % 20 == 0) then
            local x, y, z = nat("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
            if type(x) == "number" and type(y) == "number" and type(z) == "number" then
                cam.seen = true
                local tx, ty, tz, most = cam.x, cam.y, cam.z, 1
                if P.veh ~= nil then
                    tx, ty, tz = nat("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", P.veh, cam.x, cam.y, cam.z)
                    most = 5 -- hizli giderken olcum bir kare geriden gelir
                    if type(tx) ~= "number" then
                        return
                    end
                end
                local d = math.sqrt((x - tx) ^ 2 + (y - ty) ^ 2 + (z - tz) ^ 2)
                if d > most then
                    give_up(string.format("goruntu %.0f m oteden geldi", d))
                elseif not cam.told then
                    cam.told = true
                    vise.log(string.format("quetra_fr: tekerlek: sabit kamera gorunuyor (%.2f m)", d))
                end
            end
        end
    end
    -- Oyunun kamerasinin donecegi yon: acilistaki. Yayayken oyuncu arada donduyse fark dusulur.
    local function home(): number
        if P.veh == nil and cam.sure then
            return wrap(cam.h / cam.unit + cam.base_body - body()) * cam.unit
        end
        return cam.h
    end
    local function cut_home()
        nat("CAMERA::_CUT_GAMEPLAY_CAM_TO_RELATIVE_HEADING_AND_PITCH", "f32,f32->", home(), cam.p)
    end
    -- Ilk kapanislarda iki goruntunun farki gunluge yazilir (sicrama kalirsa nedeni gorulsun).
    local function tell_gap()
        cam.shut += 1
        if cam.shut > 4 or P.veh ~= nil then
            return
        end
        local x, y, z = nat("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
        local yaw, pitch = look()
        if type(x) == "number" and type(y) == "number" and type(z) == "number" and yaw ~= nil then
            vise.log(string.format("quetra_fr: tekerlek kapandi: kamera farki %.2f m, %.1f / %.1f derece", math.sqrt((x - cam.x) ^ 2 + (y - cam.y) ^ 2 + (z - cam.z) ^ 2),
                math.deg(wrap(yaw - cam.still_yaw)), math.deg(pitch - cam.still_pitch)))
        end
    end
    -- Kapaninca: oyunun kamerasi once eski yerine konur, sonra goruntu yumusakca ona gecer.
    local function leave_cam(dt: number)
        if cam.id == nil then
            return
        end
        if P.veh == cam.veh then
            aim_cam()
        end
        if cam.easing ~= nil then
            cam.easing -= dt
            if cam.easing <= 0 then
                drop()
            end
            return
        end
        cam.left = (cam.left or 3) - 1
        if cam.left > 0 then
            if cam.h ~= nil and P.veh == cam.veh then
                cut_home()
            end
        else
            tell_gap()
            cam.easing = EASE + 0.1
            nat("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, true, math.floor(EASE * 1000), true, false, 0)
        end
    end
    local function follow(yaw: number, pitch: number)
        cam.yaw, cam.pitch, cam.body, cam.cut = yaw, pitch, body(), false
    end
    -- Kameranin su anki yeri korunacak yer olur.
    local function rebase(yaw: number, pitch: number)
        follow(yaw, pitch)
        cam.h, cam.p, cam.sure, cam.astray = nil, nil, false, false
        cam.base_yaw, cam.base_pitch, cam.base_body = yaw, pitch, cam.body
        if cam.id ~= nil then
            local h = nat("CAMERA::GET_GAMEPLAY_CAM_RELATIVE_HEADING", "->f32")
            local p = nat("CAMERA::GET_GAMEPLAY_CAM_RELATIVE_PITCH", "->f32")
            if good(h) and good(p) then
                cam.h, cam.p = h, p
                local rel = wrap(yaw - cam.body) -- oyuncuya gore yon; birimi (radyan / derece) karsilastirarak bulunur
                if cam.unit == nil and math.abs(rel) > 0.3 then
                    cam.unit = if math.abs(wrap(h - rel)) < 0.1 then 1 elseif math.abs(wrap(math.rad(h) - rel)) < 0.1 then 180 / math.pi else nil
                end
                cam.sure = cam.unit ~= nil and math.abs(wrap(h / cam.unit - rel)) < 0.1
            end
        end
    end
    -- Bu karede fare ne kadar oynadi (radyan; saga ve asagi arti)
    local function mouse(dt: number): (number, number)
        if cam.veh ~= P.veh or cam.easing ~= nil then -- eski arabanin ya da kapanmakta olan tekerlegin kamerasi kalmasin
            drop()
            cam.yaw = nil
        end
        local yaw, pitch = look()
        if yaw == nil then
            return 0, 0
        elseif cam.yaw == nil then
            if cam.remake then
                drop()
            end
            cam.veh, cam.same, cam.remake = P.veh, 0, nil
            if cam.id == nil and cam.fixed then
                still(yaw, pitch)
                yaw, pitch = look() -- birim bu arada anlasilmis olabilir
            end
            rebase(yaw or 0, pitch)
            return 0, 0
        end
        cam.time += dt
        if cam.id ~= nil then
            watch_cam()
        end
        local turned = wrap(body() - cam.body)
        if P.veh == nil and math.abs(turned) > 0.02 then -- durmakta olan oyuncu donuyor: bu kare fare sayilmaz
            if cam.sure or not cam.hold then
                follow(yaw, pitch)
                cam.astray = true
            else
                rebase(yaw, pitch)
            end
            return 0, 0
        elseif P.veh == nil and cam.sure then
            turned = 0 -- kamera dunyada ayni yone bakiyor
        end
        local world, dy = wrap(yaw - cam.yaw), pitch - cam.pitch
        local near = wrap(world - turned) -- araca gore donus
        -- Geri koyma tutmadiysa fark ya buyur ya da fare durunca hep ayni kalir.
        cam.same = if cam.cut and math.abs(turned) < 0.0005 and math.abs(near - cam.near) < 0.00001 and math.abs(dy - cam.dy) < 0.00001 then cam.same + 1 else 0
        cam.near, cam.dy = near, dy
        if cam.same >= 4 or cam.cut and math.max(math.abs(near), math.abs(dy)) > 0.35 then
            cam.bad += if cam.same >= 4 then 2 else 1
            cam.same = 0
            if cam.bad >= 2 then
                cam.hold = false -- yalniz bu acilista; kapanirken yine eski yerine konur
                cam.fails += 1
                vise.log("quetra_fr: tekerlek acikken kamera geri konamiyor")
            end
            follow(yaw, pitch)
            cam.astray = true
            return 0, 0
        end
        local dx = world
        if P.veh ~= nil then -- virajda kamerayi araba dondurur: iki olcum de ayni yonu gostermeli, kucugu alinir
            dx = if world * near <= 0 then 0 elseif math.abs(near) < math.abs(world) then near else world
        end
        local moved = math.sqrt(near * near + dy * dy)
        local least = (if P.veh ~= nil then 0.12 else 0.03) * math.clamp(dt, 0.004, 0.05) -- yol titremesi fare sayilmasin
        if cam.h ~= nil and cam.hold and cam.time > EASE and (cam.astray or moved > math.min(0.0005, least)) then
            cut_home()
            cam.cut, cam.cuts, cam.astray = true, (cam.cuts or 0) + 1, false
            cam.body = body()
            cam.yaw, cam.pitch = wrap(cam.base_yaw + (if P.veh ~= nil or not cam.sure then wrap(cam.body - cam.base_body) else 0)), cam.base_pitch
            if cam.cuts == 30 then
                vise.log("quetra_fr: tekerlek acikken kamera geri konuyor")
            end
        elseif cam.h == nil or not cam.hold or cam.time <= EASE then
            follow(yaw, pitch)
            cam.astray = cam.h ~= nil
        else
            cam.cut = false
        end
        if math.sqrt(dx * dx + dy * dy) < least then
            return 0, 0
        end
        return -dx, if nat("PAD::IS_LOOK_INVERTED", "->b") == true then dy else -dy
    end

    -- Yayayken karakter durur. Tuslari kapatmak yetmezse kontrol kapatilir (256: kamera acik kalir), kapaninca geri verilir.
    local function stand(w: any, dt: number)
        if P.veh ~= nil then
            M.release()
            return
        end
        for _, k in ipairs(WALK) do
            off(k)
        end
        w.walk = if not M.frozen and w.t > 0.6 and (nat("ENTITY::GET_ENTITY_SPEED", "h->f32", P.ped) or 0) > 0.6 then (w.walk or 0) + dt else 0
        if w.walk > 0.25 then
            M.frozen = true
            nat("PLAYER::SET_PLAYER_CONTROL", "i32,i32,i32->", P.index or 0, 0, 256)
            if not M.told_walk then
                M.told_walk = true
                vise.log("quetra_fr: tekerlek acikken yuruyordu, kontrol kapatildi")
            end
        end
    end
    function M.release()
        if M.frozen then
            M.frozen = nil
            nat("PLAYER::SET_PLAYER_CONTROL", "i32,i32,i32->", P.index or 0, 1, 0)
        end
    end

    local function push(w: any, x: number, y: number)
        w.x, w.y = w.x + x, w.y + y
        local n = math.sqrt(w.x * w.x + w.y * w.y)
        if n > 1 then
            w.x, w.y = w.x / n, w.y / n
        end
    end
    local REACH = 0.24 -- radyan: fareyle ortadan kenara
    local function point(w: any, dt: number)
        local mx, my = mouse(dt)
        local size = math.sqrt(mx * mx + my * my)
        if size > 0 then
            w.moved = true
            if cam.id ~= nil then
                cam.proven = true -- oyunun kamerasi arkada da fareyle donuyor
            end
            if not M.told then
                M.told = true
                vise.log(string.format("quetra_fr: tekerlek fareyle calisiyor (%.4f, %s)", size, if P.veh ~= nil then "aracta" else "yaya"))
            end
            local step = math.min(size / REACH, 0.35) / size -- cok hizli fare tek karede karsiya atlamasin
            push(w, mx * step, my * step)
        end
        local dx, dy = 0, 0
        if P.veh == nil then
            dx = (if down("D") then 1 else 0) - (if down("A") then 1 else 0)
            dy = (if down("S") then 1 else 0) - (if down("W") then 1 else 0)
        else
            for i = 1, N do
                if down(tostring(i)) then
                    local a = math.rad((i - 1) * 360 / N)
                    dx, dy = math.sin(a), -math.cos(a)
                end
            end
        end
        if dx == 0 and dy == 0 then
            local ok, lx, ly = pcall(function()
                return vise.input.pad_axis("LX"), vise.input.pad_axis("LY")
            end)
            if ok and type(lx) == "number" and type(ly) == "number" and lx * lx + ly * ly > 0.25 then
                dx, dy = lx, -ly
            end
        end
        if w.stale then -- tekerlek acilirken basili olan yon (yurume tusu) birakilana kadar sayilmaz
            w.stale = dx ~= 0 or dy ~= 0
        elseif dx ~= 0 or dy ~= 0 then
            w.moved = true
            local n = math.sqrt(dx * dx + dy * dy)
            w.x, w.y = dx / n, dy / n + (if dy == 0 then 0.01 else 0) -- tam yan: iki dilimin sinirinda kalmasin
        end
        w.sel = if w.x * w.x + w.y * w.y < 0.12 then nil
            else math.floor(math.deg(math.atan2(w.x, -w.y)) / (360 / N) + 0.5) % N + 1
    end

    -- Tekerlek ----------------------------------------------------------------------------

    -- page() -> baslik, 6 is: { metin, simge, is, acik mi (false: soluk) }
    local wheel: { [string]: any } = { x = 0, y = 0, t = 0 }
    function wheel.update(w: any, dt: number): boolean
        if w.lost or P.ped == nil or not K.able() then
            return false
        end
        w.t += dt
        if w.items == nil or w.t >= w.again then -- hangi is acik: arada bir bakilir
            w.title, w.items = w.page()
            w.again = w.t + 0.2
        end
        stand(w, dt)
        point(w, dt)
        if UI.input.pressed("back") then
            return false
        end
        local key, click = down(K.key), M.click == true
        if w.sticky then -- sol tik birakilinca ya da menu tusuna basilinca
            local pick = (w.click and not click) or (w.key == false and key)
            w.key, w.click = key, click and not w.old_click
            w.old_click = w.old_click and click
            if not pick then
                return true
            end
        elseif key then
            return true
        end
        local it = if w.sel ~= nil then w.items[w.sel] else nil
        if it ~= nil then
            M.todo = it[3]
        end
        return false
    end
    function wheel._closed(_w: any)
        Hud.wheel = nil
        M.release()
        if cam.id ~= nil and not cam.proven and wheel.t > 1.5 and not wheel.moved then
            cam.silent += 1
            if cam.silent >= 3 then -- arkadaki kamera fareyi almiyor olabilir
                give_up("fare okunmuyor")
            end
        end
        M.hush = true
    end

    local function label(s: string, x: number, y: number, cap: number, o: { [string]: any })
        o.size, o.capline, o.align = Draw.cap_size(cap, o.face or "plain"), true, "center"
        UI.text(K.T(s), x, y, o)
    end
    local function part(pic: any, at: { number }, x: number, y: number, w: number, h: number, c: any)
        Draw.image(pic, x, y, w, h, c, { at[1] / 1024, at[2] / 1024, (at[1] + at[3]) / 1024, (at[2] + at[4]) / 1024 })
    end
    function wheel.draw(w: any, on_top: boolean)
        w.lost = w.lost or not on_top -- ustune baska ekran acildi: secim yapmadan kapanir
        if w.items == nil or w.lost then
            return
        end
        local cx, cy = math.floor(Draw.width() / 2), 540
        local show = math.min(1, w.t / 0.12)
        local base, icons = M.pictures()
        local text = Hud.colors.text
        Draw.set_alpha(show)
        for i, p in ipairs(PARTS) do
            local it, b = w.items[i], p[2]
            local picked, live = i == w.sel, it[4] ~= false
            local a = math.rad((i - 1) * 360 / N)
            local x, y = cx + math.sin(a) * 206, cy - math.cos(a) * 206
            local c = if picked then PICKED else NAVY
            local tint = { c[1], c[2], c[3], if live then 0.9 elseif picked then 0.6 else 0.5 }
            if base ~= nil then
                part(base, p[1], cx + b[1], cy + b[2], b[3], b[4], tint)
            else -- resim yuklenemedi: sade kutu
                Draw.round_rect(x - 76, y - 54, 152, 108, 14, tint)
            end
            if icons ~= nil then
                local n = ICONS[it[2]]
                local u, v = n % 4 / 4, n // 4 / 4
                Draw.image(icons, x - ICON / 2, y - 52, ICON, ICON, { 255, 255, 255, if live then 1 else 0.35 }, { u, v, u + 0.25, v + 0.25 })
            end
            label(it[1], x, y + 29, 11, { face = "bold", max_width = 156, color = { text[1], text[2], text[3], if live then 1 else 0.45 } })
        end
        if base ~= nil then
            part(base, DISC, cx - 120, cy - 120, 240, 240, { NAVY[1], NAVY[2], NAVY[3], 0.94 })
            part(base, RING, cx - 121, cy - 121, 242, 242, GOLD)
        else
            Draw.shape("circle", cx - 120, cy - 120, 240, 240, { NAVY[1], NAVY[2], NAVY[3], 0.94 })
        end
        label(w.title, cx, cy - 42, 11, { max_width = 180, color = GOLD })
        label(if w.sel ~= nil then w.items[w.sel][1] else "Bir işlem seç", cx, cy - 8, 15, { face = "bold", max_width = 212, color = text })
        if w.sticky then
            label(K.key .. ": seç", cx, cy + 32, 10, { max_width = 180, color = Hud.colors.muted })
        end
        local n = math.max(0.35, math.sqrt(w.x * w.x + w.y * w.y))
        if w.sel ~= nil then -- gosterilen yon
            local r = 104 / n * math.min(1, n)
            Draw.shape("circle", cx + w.x * r - 6, cy + w.y * r - 6, 12, 12, GOLD)
        end
        Draw.set_alpha(1)
    end

    -- Resimler ilk acilista takilmasin diye goreve baslayinca yuklenir.
    function M.pictures(): (any, any)
        return Draw.picture("quetra_fr_resim/tekerlek.png"), Draw.picture("quetra_fr_resim/tekerlek_simge.png")
    end

    -- Tablet acikken: karakter durur, tik ates etmez; kamera serbesttir. lend ile baslar, her karede hold, give_back ile biter.
    function M.lend()
        M.guest = { t = 0, walk = 0 }
    end
    function M.hold(dt: number)
        local g = M.guest
        if g ~= nil then
            g.t += dt
            stand(g, dt)
        end
    end
    function M.give_back()
        M.guest = nil
        M.release()
        M.hush = true
    end

    -- Betik kapanirken: kamera ve kontrol oyuna geri verilir.
    function M.stop()
        M.guest = nil
        drop()
        M.release()
    end

    function M.is_open(): boolean
        return Hud.wheel == true
    end
    function M.open(page: any, sticky: boolean?)
        wheel.page, wheel.sticky = page, sticky == true
        wheel.x, wheel.y, wheel.t, wheel.sel, wheel.items = 0, 0, 0, nil, nil
        wheel.key, wheel.click, wheel.lost = M.down, false, false -- basili duran tus yeni tekerlekte secim sayilmaz
        wheel.walk, wheel.stale, wheel.old_click, cam.yaw = 0, true, M.click == true, if cam.id ~= nil then cam.yaw else nil
        wheel.moved, cam.left = false, nil -- ikinci tekerlekte ayni duran kamera surer
        cam.hold, cam.bad = cam.fails < 3, 0 -- bir kez yanilmak (cok hizli fare) butun oturumu bozmasin
        Hud.wheel = true
        UI.focus(wheel)
    end

    -- Her karede, arayuzden once. tap(alt): eski menu (kisa basis ya da tekerlegin acilmadigi yer)
    function M.tick(dt: number, page: any, tap: (boolean) -> ())
        local todo = M.todo
        if todo ~= nil then
            M.todo = nil
            if P.ped ~= nil and K.able() and not UI.busy() then
                local ok, err = pcall(todo)
                if not ok then
                    vise.log("quetra_fr HATA (tekerlek): " .. tostring(err))
                    if not UI.busy() then
                        Hud.wheel = nil
                        M.stop()
                    end
                end
            end
        end
        if M.is_open() or M.guest ~= nil or M.hush then -- arayuz bu tuslari kapatmadan once okunur
            M.click = pressed(ATTACK) or pressed(VEH_ATTACK) or pressed(ACCEPT)
        end
        if M.is_open() or M.guest ~= nil then
            off(ATTACK)
            off(VEH_ATTACK)
        end
        if wheel.lost or not M.is_open() then
            leave_cam(dt)
            if M.guest == nil then
                M.release()
            end -- her ihtimale karsi: tekerlek yokken ya da ustu kapaliyken kontrol hep oyuncuda
        end
        if M.hush and not M.is_open() and M.guest == nil then -- kapanirken basili kalan sol tik ates etmesin
            if M.click then
                off(ATTACK)
                off(VEH_ATTACK)
                off(MELEE)
            else
                M.hush = nil
            end
        end
        local on = down(K.key)
        local fresh = on and not M.down
        M.down = on
        if fresh then
            M.armed, M.held = false, 0
            UI.input.set_device("keyboard")
            if M.is_open() then
                return -- tekerlek kendisi okur
            elseif UI.busy() or not K.able() or down(K.with) then
                tap(down(K.with))
            else
                M.armed = true
            end
        elseif M.armed then
            if UI.busy() then -- bu arada baska bir sey acildi
                M.armed = false
            elseif not on then
                M.armed = false
                tap(false) -- ALT basisin basinda yoktu
            else
                M.held += dt
                if M.held >= HOLD then
                    M.armed = false
                    if K.able() then
                        off(ATTACK)
                        off(VEH_ATTACK)
                        M.open(page()) -- devriye mi takip mi: acilirken bir kez secilir
                    end
                end
            end
        end
    end
    return M
end
