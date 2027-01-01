-- Quetra FR: kisiye uygulanan ek islemler
--
-- Silah yoklamasi, haklarini okuma, sorgu, kontak kapatma, silah ruhsati, mahkeme celbi,
-- camdan bakma ve sasi numarasi. Hepsi menuden ya da N tusuyla sesli yapilir.

return function(K: any): any
    local S, P, Sub, Act, Motion, Task, D = K.S, K.P, K.Sub, K.Act, K.Motion, K.Task, K.D
    local say, note, chance, pick = K.say, K.note, K.chance, K.pick
    local M: { [string]: any } = {}

    local GUN = "ruhsatsız tabanca"

    local function reply(s: any, list: any)
        say(s.id.name, pick(list), nil, { ped = s.ped })
    end
    -- Is bitene kadar kisi kacmis ya da gitmis olabilir.
    local function gone(s: any): boolean
        return s.result ~= nil or s.state == "fleeing" or s.state == "hostile"
    end

    -- Kisinin silahi: "kacak", "ruhsatli" ya da false. Ilk sorulunca belli olur.
    local function gun_of(s: any): any
        local id = s.id
        if id.gun == nil then
            id.gun = if id.illegal == GUN or s.armed then "kacak" elseif chance(0.12) then "ruhsatli" else false
        end
        return id.gun
    end

    -- Silah yoklamasi: gerekce istemez, yalniz silah bulunur. Bulunan silah alinir.
    function M.frisk(s: any)
        if s.frisking then
            return
        end
        s.frisking, s.seen.frisk = true, true
        say("Sen", "Güvenliğin için üstünde silah var mı diye yokluyorum.")
        Act.busy(3.2, s.ped, function()
            s.frisking = nil
            if gone(s) then
                return
            end
            local gun = gun_of(s)
            if gun == "kacak" then
                s.armed, s.cause, s.seen.found = false, true, true
                Sub.offence(s, GUN, true)
                note("Ruhsatsız tabanca bulundu ve alındı", "Silah yoklaması", "warn")
            elseif gun == "ruhsatli" then
                note("Ruhsatlı tabanca bulundu, işlem bitene kadar sende", "Silah yoklaması", "warn")
            else
                note("Silah yok", "Silah yoklaması", "ok")
            end
        end, Motion.SEARCH)
    end

    function M.rights(s: any)
        s.seen.rights = true
        say("Sen", "Sessiz kalma hakkın var. Söylediklerin mahkemede aleyhine kullanılabilir. Avukat tutma hakkın var.")
        reply(s, D.SAY.rights)
    end

    -- Kelepceli kisinin ifadesi. Haklari okunmadan alinan itiraf davayi zayiflatir.
    function M.interrogate(s: any)
        local n = (s.grilled or 0) + 1
        if s.seen.confess or n > 3 then
            reply(s, D.SAY.lawyer)
            return
        end
        s.grilled = n
        say("Sen", if n == 1 then "Bunu neden yaptın?" else "Bildiklerini anlat, senin için daha iyi olur.")
        if not Sub.guilty(s) then
            reply(s, D.SAY.innocent)
            if n == 1 then
                note("Anlattıkları tutarlı görünüyor", "İfade")
            end
        elseif chance(0.22 + 0.13 * n + (if s.seen.found or s.seen.breath_bad then 0.15 else 0)) then
            s.seen.confess = true
            reply(s, D.SAY.confess)
            if s.seen.rights then
                note("Suçunu itiraf etti, ifade dosyaya eklendi", "İfade", "ok")
            else
                s.unread = true
                note("İtiraf etti ama hakları okunmamıştı: mahkeme bunu saymaz", "İfade", "warn")
            end
        else
            reply(s, if n >= 3 then D.SAY.lawyer else D.SAY.deny)
        end
    end

    -- Dosyanin bu islemlerden gelen agirligi (Sub.book ekler).
    function M.weight(s: any): number
        return (if s.seen.rights then 0.08 else 0) + (if s.seen.confess and not s.unread then 0.25 else 0)
    end

    -- Kontak kapali: aracla kacamaz.
    function M.keys(s: any)
        local v = K.vehicle_of(s.ped)
        if v == nil or s.keys then
            return
        end
        say("Sen", "Kontağı kapat ve anahtarı bana ver.")
        if s.id.wanted ~= nil and not s.calm and chance(0.2 * K.nerve()) then
            Sub.flee(s) -- son sansini dener
            return
        end
        s.keys, s.calm = true, true
        Task.engine(v, false)
        reply(s, D.SAY.obey)
        note("Anahtar sende, araçla kaçamaz", "Kontak", "ok")
    end

    function M.permit(s: any)
        s.seen.permit = true
        say("Sen", "Üstünde silah ya da silah ruhsatı var mı?")
        local gun = gun_of(s)
        if gun == "ruhsatli" then
            reply(s, D.SAY.permit_yes)
            note("Ruhsat geçerli, silah kayıtlı", "Silah ruhsatı", "ok")
        elseif gun == "kacak" then
            reply(s, D.SAY.permit_bad)
            s.cause = true
            note("Tedirgin oldu ve elini beline götürdü. Arama yapmak için gerekçen var.", "Silah ruhsatı", "warn")
        else
            reply(s, D.SAY.permit_no)
        end
    end

    -- Tutuklamak yerine mahkemeye cagirir; aranan kisi celple birakilamaz.
    function M.summons(s: any)
        if s.writing then
            return
        elseif s.id.wanted ~= nil and s.seen.person then
            note("Aranan kişi celple bırakılamaz, tutukla", "Mahkeme celbi", "bad")
            return
        end
        local charges = {}
        for _, c in ipairs(Sub.charges(s)) do
            if string.find(c, "aranıyor: ", 1, true) ~= 1 then -- sorgulanmamis arama kaydini ele vermez
                table.insert(charges, c)
            end
        end
        if #charges == 0 then
            note("Önce bir suç tespit et", "Mahkeme celbi")
            return
        end
        s.writing = true
        Act.busy(4, s.ped, function()
            s.writing = nil
            if gone(s) or s.state == "cuffing" or s.state == "cuffed" or s.state == "follow" then
                return
            end
            say("Sen", "Bu bir mahkeme celbi. Belirtilen günde mahkemede ol.")
            K.court(s, charges)
            reply(s, D.SAY.obey)
            Sub.finish(s, "ticketed")
        end, Motion.TICKET)
    end

    -- Camdan iceri bakar: acikta gorunen ya da koklanan sey arama gerekcesidir.
    function M.window(s: any)
        if s.car == nil or s.peeking then
            return
        end
        s.peeking, s.seen.window = true, true
        Act.busy(3, s.veh, function()
            s.peeking = nil
            if gone(s) then
                return
            end
            local found = if s.id.alcohol > 0.5 then "İçeriden alkol kokusu geliyor" elseif s.id.drugs then "İçeriden uyuşturucu kokusu geliyor"
                elseif s.car.illegal ~= nil and chance(0.6) then "Koltuğun altında şüpheli bir paket var" else nil
            if found ~= nil then
                s.cause = true
                note(found .. ". Arama yapmak için gerekçen var.", "Araç içi", "warn")
            else
                note("Şüpheli bir şey görünmüyor", "Araç içi")
            end
        end, Motion.CAR)
    end

    -- Sasi numarasi plakayla uyusuyor mu? Calinti araclarin bir kismi temiz plaka tasir.
    function M.vin(s: any)
        if s.car == nil then
            return
        end
        s.seen.vin = true
        K.radio()
        say("Sen", "Merkez, şasi numarası sorgusu istiyorum.")
        if K.cloned(s.car) then
            Sub.offence(s, "sahte plaka", true)
            say("Merkez", "Dikkat! Şasi numarası plakayla uyuşmuyor, plaka sahte.")
        elseif s.car.stolen then
            Sub.offence(s, "çalıntı araç", true)
            say("Merkez", "Dikkat! Şasi numarası çalıntı bir araca ait.")
        else
            say("Merkez", "Şasi numarası plakayla uyuşuyor.")
        end
    end

    -- Menu satirlari --------------------------------------------------------------------

    function M.car_page(s: any): () -> (string, { any })
        return function()
            local rows = {
                K.row("Camdan içeri bak", function() M.window(s) end, if s.seen.window then "bakıldı" else nil, true),
                K.row("Şasi numarasını sorgula", function() M.vin(s) end, if s.seen.vin then "soruldu" else nil, true),
            }
            if s.state == "stopped" then
                table.insert(rows, 1, if s.keys then K.row("Anahtar sende", nil, "kontak kapalı")
                    else K.row("Kontağı kapattır", function() M.keys(s) end, nil, true))
            end
            return "Araç kontrolü", rows
        end
    end
    return M
end
