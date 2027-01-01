-- QUETRA FR - Victory Bogdy / VISE icin LSPDFR tarzi polis modu
--
-- Tuslar (CFG tablosundan degisir):
--   B  polis menusu          (kol: LB + D-pad asagi)
--   Alt + B  dogrudan telsiz ve destek ekrani
--   U  durdur / teslim ol    Y  cagriyi kabul et    O  siren
--   E iki kez  onundeki kisiyle etkilesim    E basili + nisan  sesli ikaz, teslim ol
--   T basili  telsize kendi sesinle konus (QUETRA_TELSIZ programi acikken)
--   N basili  karsindaki kisiye kendi sesinle komut ver (ayni program)
--   M  olay yeri sayfasi    Alt + M  trafigi durdur / ac
--   P basili  acil yardim cagrisi    Z  el radari    (uclu ayarlardan degisir)
--   SOL SHIFT  arac kovalarken megafonla seslen
--
-- Yanindaki dosyalar: lib/vd_data.luau (isim, arac, suc listeleri), lib/vd_calls.luau
-- (telsiz cagrilari), lib/vd_raids.luau (baskinlar) ve digerleri. VISE hepsini kendisi yukler.

local UI = require("ui_kit")
local NpcDirector = require("npc_director")
local WorldNav = require("world_nav")
local D = require("vd_data")

local CFG = {
    key_menu = "B",
    pad_menu = { "LB", "DPAD_DOWN" },
    key_radio_with = "ALT", -- bununla birlikte key_menu: dogrudan telsiz ve destek ekrani
    key_stop = "U",
    key_accept = "Y",
    key_siren = "O",
    key_talk = "E", -- iki kez: etkilesim menusu; nisan alirken basili: sesli ikaz
    key_ptt = "T", -- basili tut ve konus; QUETRA_TELSIZ programi da ayni tusu dinler
    key_people = "N", -- basili tut ve karsindaki kisiyle konus; ayni program
    speed_limit = 90, -- km/s; radarda bunun ustu hiz ihlali
    pay = true, -- mesai bitince maas bankaya yatar
    callout_near = 180, -- cagri yeri oyuncudan en az / en cok kac metre
    callout_far = 520,
}

-- Metin -----------------------------------------------------------------------

-- Oyunun fontunda bu harfler yok; "?" cikmasin diye sadelestirilir.
local FOLD = {
    ["ğ"] = "g", ["ş"] = "s", ["ı"] = "i", ["İ"] = "I", ["Ğ"] = "G", ["Ş"] = "S",
    ["Ç"] = "C", ["Ö"] = "O", ["Ü"] = "U", ["â"] = "a",
}
D.lang = require("vd_lang") -- ekrana cikan her yazi T'den gecer; ceviri de orada
local function T(s: any): string
    return (string.gsub(D.lang.tr(tostring(s)), "[\194-\244][\128-\191]*", FOLD))
end
local function TT(s: any): string
    local t = string.gsub(D.lang.tr(tostring(s)), "[\194-\244][\128-\191]*", { ["ç"] = "c", ["ö"] = "o", ["ü"] = "u" })
    return string.upper(T(t))
end

-- Oyun cagrilari ----------------------------------------------------------------

local ZERO = string.rep("\0", 16)
local NO_KEY = "0x0000000000000000"
local NATIVE_SEAT_PED = "0x8F49AC9944BF22DD"
local NATIVE_SEAT_FREE = "0x355B131B1FAD3E4E"
local NATIVE_SPECIAL_LIGHTS = "0x1B9107B9A2DDFF65"
local DRIVE_NORMAL = 0x104083
local DRIVE_WILD = 0x10423C -- isiklarda ve araclarda durmaz, etraflarindan gecer

local failed: { [string]: boolean } = {}
local function nat(name: string, sig: string, ...: any): ...any
    local r = table.pack(pcall(vise.native.call, name, sig, ...))
    if not r[1] then
        if not failed[name] then
            failed[name] = true
            vise.log("quetra_fr: " .. name .. " basarisiz: " .. tostring(r[2]))
        end
        return nil
    end
    return table.unpack(r, 2, r.n)
end

local function valid(h: any): boolean
    return type(h) == "string" and #h == 16 and h ~= ZERO
end
local function exists(h: any): boolean
    return valid(h) and nat("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end
local function dead(h: any): boolean
    return nat("ENTITY::IS_ENTITY_DEAD", "h->b", h) == true
end
local function alive(h: any): boolean
    return exists(h) and not dead(h)
end
local function pos(h: any): (number?, number, number)
    if not exists(h) then
        return nil, 0, 0
    end
    local x, y, z = nat("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    if type(x) ~= "number" then
        return nil, 0, 0
    end
    return x, y, z
end
local function speed(h: any): number
    return if exists(h) then nat("ENTITY::GET_ENTITY_SPEED", "h->f32", h) or 0 else 0
end
local function gap(a: any, b: any): number
    local ax, ay, az = pos(a)
    local bx, by, bz = pos(b)
    if ax == nil or bx == nil then
        return math.huge
    end
    return WorldNav.dist3d(ax, ay, az, bx, by, bz)
end
local function vehicle_of(ped: any): any
    if not exists(ped) or nat("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false) ~= true then
        return nil
    end
    local v = nat("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    return if valid(v) then v else nil
end
local function handle_buf(h: string): buffer
    local b = buffer.create(16)
    buffer.writestring(b, 0, h, 16)
    return b
end
local function claim(h: any)
    nat("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
end
-- Oyuna geri birakir. Dunyadaki araclari silmek oyunu cokertebildigi icin mod hic silmez.
local function release_vehicle(h: any)
    if exists(h) then
        nat("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buf(h))
    end
end
local function siren(veh: any, on: boolean)
    if exists(veh) then
        nat(NATIVE_SPECIAL_LIGHTS, "h,b->", veh, on)
    end
end

local Task = {}
function Task.block(ped: any, on: boolean)
    nat("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, on)
end
function Task.brake(ped: any, veh: any, ms: number)
    nat("TASK::TASK_VEHICLE_TEMP_ACTION", "h,h,i32,i32->", ped, veh, 27, ms)
end
function Task.drive(ped: any, veh: any, mps: number, flags: number)
    nat("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,i32,b->", ped, veh, mps, flags, false)
end
function Task.drive_to(ped: any, veh: any, x: number, y: number, z: number, mps: number, flags: number, stop: number)
    nat("TASK::TASK_VEHICLE_DRIVE_TO_COORD", "h,h,v3,f32,i32,u64,i32,f32,f32->", ped, veh, x, y, z, mps, 0, NO_KEY, flags, stop, 20.0)
end
function Task.hands_up(ped: any, facing: any)
    nat("TASK::TASK_HANDS_UP", "h,i32,h,i32,i32->", ped, 30000, facing, -1, 0)
end
-- off: anahtar alindi, surucu yeniden calistiramaz
function Task.engine(veh: any, on: boolean)
    nat("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", veh, on, on, not on)
end
function Task.stand(ped: any, ms: number)
    local v = vehicle_of(ped)
    if v ~= nil then -- arabadaki kisi gorevsiz kalmasin
        Task.brake(ped, v, ms)
    else
        nat("TASK::TASK_STAND_STILL", "h,i32->", ped, ms)
    end
end
function Task.go_to(ped: any, target: any, dist: number, pace: number)
    nat("TASK::TASK_GO_TO_ENTITY", "h,h,i32,f32,f32->", ped, target, -1, dist, pace)
end
function Task.enter(ped: any, veh: any, seat: number)
    nat("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->", ped, veh, 12000, seat, 1.0, 0)
end
function Task.put_in(ped: any, veh: any, seat: number)
    nat("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", ped, veh, seat)
end
function Task.leave_car(ped: any)
    nat("TASK::TASK_LEAVE_ANY_VEHICLE", "h,i32,i32->", ped, 0, 0)
end
function Task.fight(ped: any, target: any)
    NpcDirector.set_combat_target(ped, target)
end
function Task.flee(ped: any, from: any?)
    NpcDirector.set_flee_from_player(ped, from)
end
function Task.wander(ped: any)
    nat("TASK::TASK_WANDER_STANDARD", "h,f32,i32->", ped, 10.0, 0)
end
function Task.clear(ped: any)
    nat("TASK::CLEAR_PED_TASKS", "h,b->", ped, true)
end
function Task.cuffs(ped: any, on: boolean)
    nat("PED::SET_ENABLE_HANDCUFFS", "h,b,b->", ped, on, false)
end

-- Durum ---------------------------------------------------------------------------

local now = 0.0
local P: { [string]: any } = { x = 0, y = 0, z = 0, fx = 0, fy = 1, index = 0 }

-- Ekiptekiler oyuncunun grubundan sayilir ve kendi basina tepki vermez: oyuncuya cephe almasinlar.
function Task.friend(ped: any)
    local mine = nat("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", P.ped)
    if type(mine) == "number" and mine ~= 0 then
        nat("PED::SET_PED_RELATIONSHIP_GROUP_HASH", "h,u32->", ped, mine)
    end
    Task.block(ped, true)
end

local S: { [string]: any } = {
    duty = false,
    status = "10-8",
    epoch = 0, -- sahne temizlenince artar; gec gelen aracla kisiler atilir
    subs = {}, officers = {}, units = {}, leaving = {}, homebound = {}, cars = {}, loose = {},
    bodies = {}, impound = {},
    ids = {}, car_ids = {}, id_count = 0, hints = {},
    callout = nil, next_callout = 0, next_ambient = 0, recent = {},
    ready = {}, -- telsiz isteklerinin bekleme sureleri
    bolos = {}, subtitles = true,
}

local cast = NpcDirector.Director.new({ default_cleanup_mode = "release" })
local blips = WorldNav.BlipTracker.new()
local Map = require("vd_map")({ nat = nat, blips = blips, pos = pos, exists = exists, colors = WorldNav.COLORS })
-- Rota: haritadaki normal isaret. GPS yuvasini kapatan oyun cagrisi oyunu dondurdugu icin kullanilmaz.
local GPS_CALLOUT, GPS_STATION = "cagri", "karakol"
local Motion = require("vd_motion")({ nat = nat, exists = exists, vehicle_of = vehicle_of, pos = pos, now = function() return now end })
local route_owner: string? = nil
local function route_to(owner: string, x: number, y: number, z: number)
    if blips:set_waypoint(x, y, z) then
        route_owner = owner
    end
end
local function route_off(owner: string)
    if route_owner == owner then
        route_owner = nil
        if nat("MAP::IS_WAYPOINT_ACTIVE", "->b") == true then
            blips:clear_waypoint()
        end
    end
end
local Hud = require("vd_hud")(UI)
local Radar = require("vd_radar")(UI, Hud, CFG.speed_limit)
Hud.T, Radar.T = T, T
local Menu: { [string]: any } = { pages = {}, sel = 1, top = 1, is_open = false }

local ON_AIR = { Merkez = true, Telsiz = true, ["Hava-1"] = true, ["Ekip lideri"] = true, ["Plaka okuyucu"] = true }
local Voice = require("vd_voice")({
    nat = nat, P = P, pos = pos, now = function() return now end,
    -- Konusanin sesi ve kendisi. Kisiler adindan ya da rolunden bulunur.
    voice_of = function(who, ped)
        if who == "Sen" then
            return if nat("PED::IS_PED_MALE", "h->b", P.ped or ZERO) ~= false then "m" else "n", nil
        elseif who == "Megafon" then
            return if nat("PED::IS_PED_MALE", "h->b", P.ped or ZERO) ~= false then "h" else "j", nil
        elseif who == nil or ON_AIR[who] then
            return "t", nil
        end
        for _, s in ipairs(S.subs) do
            if ped == nil and (s.id.name == who or s.role == who) then
                ped = s.ped
            end
        end
        if not exists(ped) then
            return "e", nil
        end
        local n = 0
        for i = 1, #ped do -- ayni kisi hep ayni sesle konussun
            n += string.byte(ped, i)
        end
        local voices = if nat("PED::IS_PED_MALE", "h->b", ped) == false then "klp" else "edf"
        n = n % 3 + 1
        return string.sub(voices, n, n), ped
    end,
    -- Menu acikken altyazi gorunmez; sozler menunun altindaki kutuda yazilir. Kutuyla bildirim birlikte sigmaz.
    show = function(c, secs)
        local who, text = if c.who ~= nil then T(c.who) else nil, T(c.text)
        if not S.subtitles then -- altyazi kapali: yalnizca sorgu sonuclari bildirim olarak kalir
            if c.secs ~= nil and ON_AIR[c.who] then
                Hud.toast(text, who, "radio")
            end
            return nil
        elseif S.tablet ~= nil then -- tablet acik: sozler tabletin altinda yazilir
            S.tablet(if who ~= nil then who .. ": " .. text else text, if ON_AIR[c.who] then "radio" else "info", true)
        elseif not Menu.is_open then
            return Hud.say(who, text, secs)
        elseif #Hud.toasts == 0 then
            S.last_said = { who = who, text = text, at = now }
        end
        return nil
    end,
})
local say = Voice.say
-- kind: info, ok, bad, warn, radio
local function note(text: string, title: string?, kind: string?)
    local k = kind or (if title == "Telsiz" or title == "Takip" then "warn" else "info")
    if Menu.is_open then
        S.last_said = nil
    end
    if S.tablet ~= nil then
        S.tablet(text, k)
        return
    end
    Hud.toast(T(text), if title ~= nil then T(title) else nil, k)
end
local Props = require("vd_props")({ nat = nat, valid = valid, exists = exists, now = function() return now end })
local Hand = require("vd_hand")({ nat = nat, P = P, Motion = Motion, say = say, speed = speed, pos = pos, now = function() return now end })
local Cuffs = require("vd_cuffs")({
    exists = exists, pos = pos, S = S, Props = Props, Attach = require("vd_attach")({ nat = nat, pos = pos }), now = function() return now end,
})
Motion.card = require("vd_card")({
    nat = nat, exists = exists, pos = pos, vehicle_of = vehicle_of, S = S, P = P, Props = Props, Motion = Motion, stand = Task.stand,
    Attach = require("vd_attach")({ nat = nat, pos = pos }), now = function() return now end,
})
local function chance(p: number): boolean
    return math.random() < p
end
local function pick(list: { any }): any
    return list[math.random(#list)]
end
local function dist_to(h: any): number
    local x, y, z = pos(h)
    if x == nil then
        return math.huge
    end
    return WorldNav.dist3d(P.x, P.y, P.z, x, y, z)
end
local function area_name(x: number, y: number): string
    local best, best_d = "Leonida", 2600.0
    for _, a in ipairs(D.AREAS) do
        local d = WorldNav.dist2d(x, y, a[2], a[3])
        if d < best_d then
            best, best_d = a[1], d
        end
    end
    return best
end
local function clock(): string
    local h, m = nat("CLOCK::GET_CLOCK_HOURS", "->i32"), nat("CLOCK::GET_CLOCK_MINUTES", "->i32")
    return if h ~= nil and m ~= nil then string.format("%02d:%02d", h, m) else "--:--"
end

-- Kayit: kariyer, ayarlar, raporlar, davalar -------------------------------------------

local function load_table(key: string): { [string]: any }
    local ok, v = pcall(vise.storage.get, key)
    return if ok and type(v) == "table" then v else {}
end
local function store(key: string, value: any)
    local ok, err = pcall(vise.storage.set, key, value)
    if not ok then
        vise.log("quetra_fr: kayit yazilamadi (" .. key .. "): " .. tostring(err))
    end
end

local stats: { [string]: number } = {}
local OPT: { [string]: any } = { auto = true, rate = 2, level = 2, hud = true, alpr = true, radar = 1, ambient = true, voice = true, dept = 1, division = 1, lang = require("vd_dil").lang,
    cam = false, subs = true, autowear = true, uniform = "", key_scene = "M", key_panic = "P", key_gun = "Z", badge = 0, chase = 1 }
function D.lang.use(lang: string)
    OPT.lang = if lang == "en" then "en" else "tr"
    D.lang.set(OPT.lang == "en")
    Voice.lang = OPT.lang
end
local reports: { string } = {}
local cases: { any } = {}
local medals: { [string]: boolean } = {}
do
    local saved = load_table("kariyer")
    for _, k in ipairs(D.STAT_KEYS) do
        stats[k] = if type(saved[k]) == "number" then saved[k] else 0
    end
    for k, v in pairs(load_table("ayar")) do
        if type(OPT[k]) == type(v) then
            OPT[k] = v
        end
    end
    D.lang.use(OPT.lang)
    OPT.dept = math.clamp(OPT.dept, 1, #D.DEPARTMENTS)
    OPT.division = math.clamp(OPT.division, 1, #D.DIVISIONS)
    OPT.radar = math.clamp(OPT.radar, 1, #Radar.MODELS)
    OPT.rate, OPT.level, OPT.chase = math.clamp(OPT.rate, 1, 3), math.clamp(OPT.level, 1, 3), math.clamp(OPT.chase, 1, 2)
    for _, r in ipairs(load_table("gunluk")) do
        table.insert(reports, tostring(r))
    end
    for _, c in ipairs(load_table("dava")) do
        if type(c) == "table" and type(c.at) == "number" and type(c.p) == "number" then
            table.insert(cases, c)
        end
    end
    for k in pairs(load_table("madalya")) do
        medals[k] = true
    end
end

local RATE = { { "Seyrek", 170, 320 }, { "Normal", 75, 170 }, { "Sık", 30, 70 } }
local LEVEL = { { "Kolay", 0.5 }, { "Normal", 1.0 }, { "Zor", 1.7 } }

local function dept(): any
    return D.DEPARTMENTS[OPT.dept]
end
local function division(): any
    return D.DIVISIONS[OPT.division]
end
local function callsign(): string
    return string.format("1-%s-%d", division().tag, 10 + stats.shifts % 89)
end

local function log_report(text: string)
    table.insert(reports, 1, clock() .. "  " .. text)
    while #reports > 30 do
        table.remove(reports)
    end
    store("gunluk", reports)
end

local function rank(): (string, number, number?)
    local name, from, upto = D.RANKS[1][2], 0, nil
    for i, r in ipairs(D.RANKS) do
        if stats.xp >= r[1] then
            name, from = r[2], r[1]
            upto = if D.RANKS[i + 1] then D.RANKS[i + 1][1] else nil
        end
    end
    return name :: string, from :: number, upto :: number?
end

local function check_medals()
    for _, m in ipairs(D.MEDALS) do
        if not medals[m[1]] and m[4](stats) then
            medals[m[1]] = true
            store("madalya", medals)
            note(m[2] .. ": " .. m[3], "Madalya kazandın", "ok")
        end
    end
end

local function bump(key: string)
    stats[key] += 1
    if S.shift ~= nil then
        S.shift[key] = (S.shift[key] or 0) + 1
    end
end

local function award(xp: number, why: string)
    local before = rank()
    stats.xp = math.max(0, stats.xp + xp)
    if S.shift ~= nil then
        S.shift.xp += xp
    end
    note(why, string.format("%+d puan", xp), if xp >= 0 then "ok" else "bad")
    local after = rank()
    if after ~= before and xp > 0 then
        note("Yeni rütben: " .. after, "Terfi", "ok")
        log_report("Terfi: " .. after)
    end
    check_medals()
    store("kariyer", stats)
end

-- Kimlik ve arac kayitlari -----------------------------------------------------------------

local function remember()
    S.id_count += 1
    if S.id_count > 700 then -- uzun mesailerde tablo sismesin; ilgilendiklerimiz kendi kaydini tutar
        S.ids, S.car_ids, S.hints, S.id_count = {}, {}, {}, 0
    end
end

local function full_name(male: boolean): string
    return pick(if male then D.NAMES.male else D.NAMES.female) .. " " .. pick(D.NAMES.last)
end

local function identity(ped: any, force: { [string]: any }?): { [string]: any }
    local id = S.ids[ped]
    if id == nil then
        remember()
        local lic = math.random()
        id = {
            name = full_name(nat("PED::IS_PED_MALE", "h->b", ped) ~= false),
            born = string.format("%02d.%02d.%d", math.random(28), math.random(12), math.random(1956, 2006)),
            job = pick(D.JOBS),
            licence = if lic < 0.84 then "geçerli" elseif lic < 0.92 then "süresi dolmuş" elseif lic < 0.97 then "askıda" else "yok",
            wanted = if chance(0.06) then pick(D.WANTED) else nil,
            priors = if chance(0.25) then math.random(4) else 0,
            alcohol = if chance(0.1) then math.random(60, 220) / 100 else (if chance(0.1) then 0.2 else 0),
            drugs = chance(0.07),
            illegal = if chance(0.1) then pick(D.ILLEGAL) else nil,
            items = { pick(D.ITEMS), pick(D.ITEMS) },
        }
        S.ids[ped] = id
    end
    for k, v in pairs(force or {}) do
        id[k] = if v == false then nil else v
    end
    id.nervous = id.wanted ~= nil or id.illegal ~= nil or id.drugs or id.alcohol > 0.5
    return id
end

local function random_plate(): string
    local out = ""
    for i = 1, 4 do
        out ..= string.char(math.random(65, 90))
        if i == 3 then
            out ..= " "
        end
    end
    return out .. string.format("%02d", math.random(0, 99))
end

local function car_record(veh: any, owner: string?, force: { [string]: any }?): { [string]: any }
    local rec = S.car_ids[veh]
    if rec == nil then
        remember()
        local stolen = chance(0.004)
        rec = {
            plate = random_plate(),
            owner = if owner ~= nil and not stolen then owner else full_name(chance(0.5)),
            stolen = stolen,
            flagged = chance(0.1), -- sahibi araniyorsa plaka okuyucu bunu biliyor mu
            registration = if chance(0.97) then "geçerli" else "süresi dolmuş",
            insurance = if chance(0.9) then "var" else "yok",
            illegal = if chance(0.06) then pick(D.ILLEGAL) else nil,
            item = pick(D.BOOT),
        }
        -- arananlar listesindeki bir arac trafikte karsina cikabilir
        if #S.bolos > 0 and not stolen and chance(0.003) then
            local b = table.remove(S.bolos, math.random(#S.bolos)) :: any
            rec.plate, rec.owner, rec.bolo = b.plate, b.owner, b.why
        end
        S.car_ids[veh] = rec
    end
    for k, v in pairs(force or {}) do
        rec[k] = v
    end
    return rec
end

local function fill_bolos()
    while #S.bolos < 4 do
        table.insert(S.bolos, { plate = random_plate(), owner = full_name(chance(0.7)), why = pick(D.WANTED) })
    end
end

-- Cevredekiler ---------------------------------------------------------------------------------

-- Oyunun "yakindakiler" listesi: +0x08 adet, +0x10 eleman boyu, +0x28'den sonra tutamaclar.
-- Liste ayni tikte okunur; okunamazsa nil doner ve tek tek arama kullanilir.
local function nearby(kind: string): { string }?
    if vise.memory == nil then
        return nil
    end
    local out = buffer.create(16)
    if kind == "peds" then
        nat("PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", P.ped, out, -1)
    else
        nat("PED::GET_PED_NEARBY_VEHICLES", "h,buf->", P.ped, out)
    end
    local at = buffer.readu32(out, 4) * 4294967296 + buffer.readu32(out, 0)
    if at == 0 then
        return nil
    end
    local ok, head = pcall(vise.memory.read, at, 0x28)
    if not ok or head == nil or buffer.readu32(head, 0x10) ~= 16 then
        return nil
    end
    local n = buffer.readu32(head, 0x08)
    if n > 64 then
        return nil
    end
    local list = {}
    if n == 0 then
        return list
    end
    local ok2, body = pcall(vise.memory.read, at + 0x28, n * 16)
    if not ok2 or body == nil then
        return nil
    end
    for i = 0, n - 1 do
        local h = buffer.readstring(body, i * 16, 16)
        if valid(h) and h ~= P.ped and exists(h) then
            table.insert(list, h)
        end
    end
    return list
end

local function probe_vehicle(x: number, y: number, z: number, radius: number, model: string?): any
    local v = nat("VEHICLE::GET_CLOSEST_VEHICLE", "v3,f32,u64,i32->h", x, y, z, radius, model or NO_KEY, 70)
    return if exists(v) then v else nil
end

local function vehicles_around(): { any }
    local list = nearby("vehicles")
    if list ~= nil then
        return list
    end
    local out = {}
    for _, d in ipairs({ 9, 17, 27 }) do
        local v = probe_vehicle(P.x + P.fx * d, P.y + P.fy * d, P.z, 6.5)
        if v ~= nil and table.find(out, v) == nil then
            table.insert(out, v)
        end
    end
    return out
end

local function peds_around(): { any }
    local list = nearby("peds")
    if list ~= nil then
        return list
    end
    local out = {}
    for _, d in ipairs({ 2.5, 6, 11 }) do
        local b = buffer.create(16)
        local found = nat("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b",
            P.x + P.fx * d, P.y + P.fy * d, P.z, 3.5, true, true, b, false, false, false, false)
        local h = buffer.readstring(b, 0, 16)
        if found == true and valid(h) and h ~= P.ped and table.find(out, h) == nil then
            table.insert(out, h)
        end
    end
    return out
end

local function seat_ped(veh: any, seat: number): any
    local d = nat(NATIVE_SEAT_PED, "h,i32->h", veh, seat)
    return if d ~= P.ped and alive(d) then d else nil
end

-- Bizden biri mi (destek, ekip surucusu, teslim edilen)?
local function is_ours(ped: any): boolean
    if S.k9 ~= nil and S.k9.has(ped) then
        return true
    end
    local function inside(list: any): boolean
        for _, m in ipairs(list or {}) do
            if m.ped == ped then
                return true
            end
        end
        return false
    end
    for _, o in ipairs(S.officers) do
        if o.ped == ped then
            return true
        end
    end
    for _, u in ipairs(S.units) do
        if u.driver == ped or u.mate == ped or u.cargo == ped or u.cargo2 == ped or u.patient == ped or (u.more ~= nil and table.find(u.more, ped) ~= nil) or inside(u.back) then
            return true
        end
    end
    for _, h in ipairs(S.homebound) do
        if h.ped == ped then
            return true
        end
    end
    for _, l in ipairs(S.leaving) do
        if l.officer == ped or l.ped == ped then
            return true
        end
    end
    return false
end

-- Onumuzdeki konide en yakin arac: arac, surucu, mesafe.
local function vehicle_ahead(range: number, cone: number, dir: number?, ax: number?, ay: number?): (any, any, number)
    local fx, fy = (ax or P.fx) * (dir or 1), (ay or P.fy) * (dir or 1)
    local best, best_driver, best_d = nil, nil, range
    for _, v in ipairs(vehicles_around()) do
        if v ~= P.veh then
            local x, y, z = pos(v)
            if x ~= nil and math.abs(z - P.z) < 8 then
                local dx, dy = x - P.x, y - P.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d > 0.5 and d < best_d and (dx * fx + dy * fy) / d > cone then
                    local drv = seat_ped(v, -1)
                    if drv ~= nil and not is_ours(drv) then
                        best, best_driver, best_d = v, drv, d
                    end
                end
            end
        end
    end
    return best, best_driver, best_d
end

local function aiming_at(ped: any): boolean
    return nat("PLAYER::IS_PLAYER_FREE_AIMING_AT_ENTITY", "i32,h->b", P.index, ped) == true
end

-- Nisan alinan ya da hemen onumuzdeki yaya.
local function ped_ahead(): any
    local best, best_d = nil, 9.0
    for _, h in ipairs(peds_around()) do
        if not is_ours(h) and not dead(h) and nat("PED::IS_PED_HUMAN", "h->b", h) == true and vehicle_of(h) == nil then
            local x, y, z = pos(h)
            if x ~= nil then
                local dx, dy = x - P.x, y - P.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d < 30 and aiming_at(h) then
                    return h
                end
                if d < best_d and math.abs(z - P.z) < 3 and (d < 1 or (dx * P.fx + dy * P.fy) / d > 0.6) then
                    best, best_d = h, d
                end
            end
        end
    end
    return best
end

-- Bu noktada su varsa su yuzeyinin yuksekligi.
local function water_at(x: number, y: number, z: number): number?
    local b = buffer.create(16)
    if nat("WATER::GET_WATER_HEIGHT_NO_WAVES", "v3,buf->b", x, y, z, b) ~= true then
        return nil
    end
    local w = buffer.readf32(b, 0)
    return if w == w and math.abs(w) < 3000 then w else nil
end

-- Zeminin gercek yuksekligi; o bolge henuz yuklenmediyse nil.
local function ground_at(x: number, y: number, z: number): number?
    local gz, exact = WorldNav.resolve_ground_z(x, y, z, z, { probe_offsets = { 1.5, 4.0 }, fallback_heights = {}, use_approx_fallback = false })
    return if exact and math.abs(gz - z) < 5 then gz else nil
end

-- Oyunun kendi yol agindaki en yakin nokta ve yolun yonu. Kopru, sahil gibi yerlerde
-- yukseklik haritasi yaniltir (arac denizin ustunde kaliyordu); bu noktalar hep yolun ustunde.
local function road_node(x: number, y: number, z: number): (number?, number, number, number)
    for kind = 0, 1 do
        local p, h = buffer.create(64), buffer.create(64)
        if nat("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b", x, y, z, p, h, kind) == true then
            local nx, ny, nz = buffer.readf32(p, 0), buffer.readf32(p, 4), buffer.readf32(p, 8)
            local hd = buffer.readf32(h, 0)
            if nx == nx and ny == ny and nz == nz and math.abs(nx - x) < 500 and math.abs(ny - y) < 500 and math.abs(nz) < 2000 then
                local w = water_at(nx, ny, nz + 1)
                if w == nil or w < nz - 0.3 then
                    if hd ~= hd or math.abs(hd) > 400 then
                        hd = 0
                    elseif math.abs(hd) > 6.4 then
                        hd = math.rad(hd)
                    end
                    return nx, ny, nz, hd
                end
            end
        end
    end
    return nil, 0, 0, 0
end

-- level: bu yukseklikteki yollar tercih edilir. Yukseklik haritasi koprunun ustunu verdigi icin
-- kopru altina cagrilan arac yukaridaki yola geliyordu. Merkez de verilirse yalniz o kat aranir.
local function road_point(near: number, far: number, cx: number?, cy: number?, level: number?): (number?, number, number, number)
    local ox, oy = cx or P.x, cy or P.y
    for i = 1, if level == nil then 24 elseif cx ~= nil then 16 else 36 do
        local a, r = math.random() * 6.2832, near + math.random() * (far - near)
        local x, y = ox + math.cos(a) * r, oy + math.sin(a) * r
        local same = level ~= nil and i <= 16
        local guess = if same then level else nat("PATH::GET_APPROX_HEIGHT_FOR_POINT", "f32,f32->f32", x, y)
        local nx, ny, nz, hd = road_node(x, y, if type(guess) == "number" then guess else P.z)
        if nx ~= nil then
            local d = WorldNav.dist2d(ox, oy, nx, ny)
            if d >= near * 0.75 and d <= far * 1.2 and not (same and math.abs(nz - level) > 3.5 + d * 0.05) then
                return nx, ny, nz, hd
            end
        end
    end
    return nil, 0, 0, 0
end


-- Kisi ve arac olusturma -------------------------------------------------------------------------

local function valid_model(names: { string }): string
    local left = table.clone(names)
    while #left > 0 do
        local i = math.random(#left)
        if nat("STREAMING::IS_MODEL_VALID", "u64->b", vise.mm3_64(left[i])) == true then
            return left[i]
        end
        table.remove(left, i)
    end
    return D.PEDS.fallback
end

local function spawn_ped(models: { string }, x: number, y: number, z: number, done: (any) -> (), tries: number?)
    local epoch = S.epoch
    cast:spawn_async({
        model = valid_model(models), x = x, y = y, z = z, heading = math.random() * 6.28,
        behavior = "none", block_non_temp_events = true, search_radius = 4, timeout_ms = 5000,
    }, function(ped, err)
        if S.epoch ~= epoch then
            if ped ~= nil then
                cast:release(ped)
            end
        elseif ped ~= nil then
            done(ped)
        elseif (tries or 0) < 2 then
            spawn_ped(models, x + math.random(-6, 6), y + math.random(-6, 6), z, done, (tries or 0) + 1)
        else
            vise.log("quetra_fr: kisi olusturulamadi: " .. tostring(err))
            done(nil)
        end
    end)
end

local function spawn_car(model: string, x: number, y: number, z: number, heading: number, done: (any) -> ())
    nat("STREAMING::REQUEST_MODEL", "u64->", model)
    table.insert(S.cars, { model = model, x = x, y = y, z = z, heading = heading, done = done, since = now, stage = "model" })
end

local function drop_model(c: any)
    nat("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", c.model)
end

local function tick_cars()
    local list = S.cars
    for i = #list, 1, -1 do
        local c = list[i]
        local veh, over = nil, now - c.since > 8
        if c.stage == "model" then
            local gz = if nat("STREAMING::HAS_MODEL_LOADED", "u64->b", c.model) == true then ground_at(c.x, c.y, c.z) else nil
            -- zemin yuklenmeden konan arac havada asili kalir: en fazla dort saniye bekle
            if gz ~= nil or (now - c.since > 4 and nat("STREAMING::HAS_MODEL_LOADED", "u64->b", c.model) == true) then
                c.z = gz or c.z
                -- ayni modelden eski bir arac orada duruyorsa yenisi sanilmasin
                c.old = probe_vehicle(c.x, c.y, c.z, 8, c.model)
                nat("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", c.model, c.x, c.y, c.z + 0.5, c.heading)
                c.stage, c.since = "wait", now
            end
        else
            veh = probe_vehicle(c.x, c.y, c.z, 8, c.model)
            if veh ~= nil and veh == c.old then
                veh = nil
            end
        end
        if veh ~= nil or over then
            table.remove(list, i)
            drop_model(c)
            if veh ~= nil then
                claim(veh)
                S.loose[veh] = true
                nat("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", veh, true, 0, true)
            else
                vise.log("quetra_fr: arac gelmedi: " .. c.model)
            end
            c.done(veh)
        end
    end
end

local function drop_loose(veh: any)
    if veh ~= nil then
        S.loose[veh] = nil
        release_vehicle(veh)
    end
end

-- Supheliler -------------------------------------------------------------------------------------

local Sub, Unit = {}, {} -- Unit: ekip araclari, asagida dolar
Unit.fleet = require("vd_fleet")({ nat = nat, D = D, exists = exists, after = Motion.after })
local Partner: any = nil -- ortaklar ve isi biten memurlar; telsiz hazir olunca kurulur

function Sub.find(ped: any): any
    for _, s in ipairs(S.subs) do
        if s.ped == ped then
            return s
        end
    end
    return nil
end

function Sub.new(ped: any, state: string, opts: { [string]: any }?): any
    local s: { [string]: any } = { ped = ped, state = state, since = now, act = 0, offences = {}, seen = {}, cites = {}, valid = {}, said = 0 }
    for k, v in pairs(S.hints[ped] or {}) do
        s[k] = v
    end
    for k, v in pairs(opts or {}) do
        s[k] = v
    end
    s.id = identity(ped, s.force_id)
    if s.veh ~= nil then
        S.loose[s.veh] = nil
        s.car = car_record(s.veh, s.id.name, s.force_car)
        claim(s.veh)
    end
    claim(ped)
    Task.block(ped, true)
    Map.unhint(ped)
    s.mark = Map.add(ped, if s.extra or s.rider then Map.YELLOW else Map.RED)
    table.insert(S.subs, s)
    return s
end

-- Oyuncu kelepcelemeye yururken is yarim kaldiysa yurumesi de durur.
function Sub.stay(s: any)
    if s.walking then
        s.walking = nil
        if P.ped ~= nil and P.veh == nil then
            Task.clear(P.ped)
        end
    end
end

-- Araci tek emirle durdurup tutar. Yinelenen fren gorevi surucuyu her seferinde bir an gaza bastiriyordu.
function Sub.hold(s: any, v: any)
    local h = s.halt
    if h ~= nil and h.v == v and now < h.till and not (now - h.at > 6 and speed(v) > 1 and nat("VEHICLE::IS_VEHICLE_BEING_BROUGHT_TO_HALT", "h->b", v) ~= true) then
        return
    end
    if h ~= nil and h.v ~= v then
        Sub.unhold(s)
    end
    local mps = speed(v)
    nat("VEHICLE::BRING_VEHICLE_TO_HALT", "h,f32,i32,b,b->", v, math.clamp(mps * mps / 12, 2, 40), 30, false, false)
    if h == nil or h.v ~= v then
        Task.brake(s.ped, v, 600000)
    end
    s.halt = { v = v, at = now, till = now + 22 }
end
function Sub.unhold(s: any)
    local h, off = s.halt, s.motor_off
    s.halt, s.motor_off = nil, nil
    if h ~= nil and exists(h.v) then
        nat("VEHICLE::STOP_BRINGING_VEHICLE_TO_HALT", "h->", h.v)
        if off and not s.keys then
            Task.engine(h.v, true)
        end
    end
end
-- Yolun sag kenarinda, duracagi yer. Bulunamazsa nil: bulundugu seritte durur.
function Sub.kerb(v: any): (number?, number, number)
    local x, y, z = pos(v)
    local fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", v)
    if x == nil or type(fx) ~= "number" then
        return nil, 0, 0
    end
    local ahead = math.clamp(speed(v) * 2.2, 18, 60)
    for side = 0, 1 do
        local b = buffer.create(64)
        if nat("PATH::GET_POSITION_BY_SIDE_OF_ROAD", "v3,i32,buf->b", x + fx * ahead, y + fy * ahead, z, side, b) == true then
            local kx, ky, kz = buffer.readf32(b, 0), buffer.readf32(b, 4), buffer.readf32(b, 8)
            local on, right = (kx - x) * fx + (ky - y) * fy, (kx - x) * fy - (ky - y) * fx
            if on > 12 and on < 90 and right > 0.5 and right < 9 and math.abs(kz - z) < 5 then
                return kx, ky, kz
            end
        end
    end
    return nil, 0, 0
end

function Sub.set(s: any, state: string)
    if s.halt ~= nil and state ~= "pulling" and state ~= "stopped" then
        Sub.unhold(s)
    end
    s.pull = nil
    if s.led ~= nil then
        Unit.lead.let(s)
    end
    if s.state == "hands" and state ~= "hands" and state ~= "cuffing" then
        Motion.stop(s.ped) -- eller iner; kelepcelenirken indirmeden arkaya gider
    end
    if s.running ~= nil then
        Unit.pursuit.walk(s)
    end
    s.state, s.since, s.act, s.timer, s.order = state, now, 0, 0, nil
end

function Sub.offence(s: any, text: string, arrestable: boolean?)
    if s.offences[text] == nil then
        s.offences[text] = arrestable == true
    end
end

-- Tutuklama hakli mi? Gercege bakar: sorgulanmamis bir arama da sayilir.
function Sub.guilty(s: any): boolean
    if s.guilty or s.id.wanted ~= nil or (s.car ~= nil and (s.car.stolen or s.car.bolo ~= nil)) then
        return true
    end
    for _, arrestable in pairs(s.offences) do
        if arrestable then
            return true
        end
    end
    return false
end

function Sub.charges(s: any): { string }
    local out = {}
    if s.guilty and s.crime ~= nil then
        table.insert(out, s.crime)
    end
    if s.id.wanted ~= nil and s.offences["aranıyor: " .. s.id.wanted] == nil then
        table.insert(out, "aranıyor: " .. s.id.wanted)
    end
    for text, arrestable in pairs(s.offences) do
        if arrestable then
            table.insert(out, text)
        end
    end
    table.sort(out)
    return out
end

-- ours: ekipten biri; tepkisiz ve dost kalir, yalnizca yoluna gider
local function let_go(ped: any, veh: any, ours: boolean?)
    if exists(ped) then
        if not dead(ped) then
            Motion.stop(ped)
            if not ours then
                Task.cuffs(ped, false)
            end
            local ride = vehicle_of(ped)
            if ride ~= nil and not ours and (ride == veh or seat_ped(ride, -1) == ped) then -- arabasiyla gider: uzaklasana kadar sahipsiz birakilmaz
                Task.drive(ped, ride, 13.0, DRIVE_NORMAL)
                nat("PED::SET_PED_KEEP_TASK", "h,b->", ped, true)
                S.going = S.going or {}
                table.insert(S.going, { ped = ped, veh = ride, since = now, act = now + 4 })
                if veh ~= nil and veh ~= ride then
                    release_vehicle(veh)
                end
                return
            end
            Task.clear(ped)
            if not ours then
                Task.block(ped, false)
            end
            local v = vehicle_of(ped)
            if v == nil then
                Task.wander(ped)
            elseif v == veh then
                Task.drive(ped, v, 13.0, DRIVE_NORMAL)
            end
        end
        cast:release(ped)
    end
    release_vehicle(veh)
end

-- Listeden cikarir. keep: kisi baska bir yerde (nakil, olay yeri) takip ediliyor.
function Sub.finish(s: any, result: string, keep: boolean?)
    if s.result ~= nil then
        return
    end
    s.result, s.over_at = result, now
    if s.halt ~= nil then
        Sub.unhold(s)
    end
    if s.running ~= nil then
        Unit.pursuit.walk(s)
    end
    vise.log(string.format("quetra_fr: kisi kapandi: %s, durum %s, sonuc %s, uzaklik %.0f", s.crime or s.role or "-", s.state, result, math.min(9999, dist_to(s.ped))))
    if s.led ~= nil then
        Unit.lead.let(s)
    end
    Sub.stay(s)
    if s.keys then
        s.keys = nil
        if exists(s.veh) then
            Task.engine(s.veh, true) -- anahtar geri verilir
        end
    end
    local i = table.find(S.subs, s)
    if i ~= nil then
        table.remove(S.subs, i)
    end
    Map.drop(s.mark)
    if S.pursuit == s then
        S.pursuit = nil
    end
    if result == "dead" or result == "down" then
        Motion.stop(s.ped)
        table.insert(S.bodies, { ped = s.ped, since = now, sub = if result == "down" then s else nil })
        if s.veh ~= nil then
            table.insert(S.impound, { veh = s.veh, since = now })
        end
    elseif result == "arrested" and s.veh ~= nil then
        table.insert(S.impound, { veh = s.veh, since = now })
    elseif keep then
        release_vehicle(s.veh)
    else
        let_go(s.ped, s.veh)
    end
    -- surucu gidince yolcular da serbest
    if s.veh ~= nil then
        for j = #S.subs, 1, -1 do
            local r = S.subs[j]
            if r ~= nil and r.rider == s.veh and r.state == "passenger" then
                Sub.finish(r, "released")
            end
        end
    end
    if s.extra then
        return
    end
    if result == "dead" then
        bump("killed")
        log_report(s.id.name .. " hayatını kaybetti (" .. (if s.state == "hostile" then "silahlı çatışma" else "inceleme açıldı") .. ")")
        if s.state == "hostile" then
            award(10, "Tehdit etkisiz hale getirildi")
        elseif not s.clash and now - (s.shot_at or -99) > 4 then -- catisan ceteler birbirini, destek teslim olani son anda vurabilir
            award(-30, "Şüpheli hayatını kaybetti, iç soruşturma açıldı")
        end
    elseif result == "down" and not s.fell then
        s.fell = true
        log_report(s.id.name .. " yaralı olarak etkisiz hale getirildi")
        if s.state == "hostile" or s.gun then
            award(10, "Tehdit etkisiz hale getirildi")
        end
        if now >= (S.told_down or 0) then
            S.told_down = now + 60
            note("Şüpheli yaralandı ve etkisiz. Ambulans çağırabilirsin.", "Telsiz")
        end
    elseif result == "escaped" then
        bump("escaped")
        log_report(s.id.name .. " kaçtı")
        award(-10, "Şüpheli kaçtı")
    end
end

function Sub.flee(s: any)
    s.guilty, s.ran = true, true
    Sub.offence(s, "polisten kaçma", true)
    s.valid.reckless = true
    if s.keys and vehicle_of(s.ped) ~= nil then -- anahtar memurda: araci birakip kosar
        Sub.order_out(s)
        s.next_state = "fleeing"
        note("Araç çalışmıyor, şüpheli inip kaçıyor!", "Telsiz")
        return
    end
    Sub.set(s, "fleeing")
    if vehicle_of(s.ped) ~= nil then
        S.pursuit, s.chased = s, true
        note(CFG.key_radio_with .. " + " .. CFG.key_menu .. ": ekip, çivili şerit ve barikat iste.", "Araç kaçıyor!", "warn")
    else
        note("Şüpheli yaya kaçıyor!", "Telsiz")
    end
end

function Sub.hostile(s: any)
    s.guilty = true
    Sub.offence(s, "polise saldırı", true)
    if s.armed and not s.gun then
        s.gun = true
        NpcDirector.give_loadout(s.ped, NpcDirector.LOADOUTS.POLICE_OFFICER)
        say("Telsiz", "Silah var! Destek isteyebilirsin.")
    elseif s.club and not s.gun then
        s.gun = true
    end
    Sub.set(s, "hostile")
end

function Sub.surrender(s: any)
    Task.clear(s.ped)
    if s.club then
        Unit.squad.drop_club(s)
    end
    Sub.set(s, "hands")
    s.warned = true -- nasil teslim olursa olsun yanina gidecek kadar sure bekler
    if S.pursuit == s then
        S.pursuit = nil
    end
    say(s.id.name, pick(D.SAY.surrender))
end

function Sub.order_out(s: any)
    Task.clear(s.ped)
    Task.leave_car(s.ped)
    Sub.set(s, "exiting")
end

function Sub.cuff(s: any)
    if P.veh ~= nil then
        note("Kelepçelemek için araçtan in")
        return
    end
    Sub.set(s, "cuffing")
    say("Sen", "Arkanı dön, ellerini arkada birleştir.")
end

-- Tutuklamayi dosyaya isler; dava mesai suresine gore birkac dakika sonra sonuclanir.
function Sub.book(s: any, at_station: boolean)
    local legit = Sub.guilty(s)
    local charges = Sub.charges(s)
    local text = if #charges > 0 then table.concat(charges, ", ") else "suçlama yok"
    local p = if legit then 0.5 else 0.05
    for _, k in ipairs({ "person", "found", "breath_bad", "talked_all" }) do
        if s.seen[k] then
            p += 0.14
        end
    end
    p += (if s.ran then 0.15 else 0) + (if at_station then 0.08 else 0) - (if s.tainted then 0.35 else 0) + S.case_weight(s)
    bump("arrests")
    log_report("Tutuklama: " .. s.id.name .. " (" .. text .. ")")
    if legit then
        table.insert(cases, { n = s.id.name, c = text, p = math.clamp(p, 0.05, 0.96), at = stats.seconds + math.random(180, 480) })
        store("dava", cases)
        award(if at_station then 60 else 35, s.id.name .. (if at_station then " nezarete alındı" else " nakledildi"))
        if s.chased then
            bump("pursuits")
            award(20, "Takip başarıyla bitti")
        end
    else
        bump("wrongful")
        award(-25, "Haksız gözaltı: " .. s.id.name .. " serbest kalacak")
    end
end

-- Karakolda teslim: bir memur gelir ve birlikte iceri yururler. field: sokakta, nakil araci yokken.
function Sub.hand_over(s: any, field: boolean?)
    if vehicle_of(s.ped) ~= nil then
        Task.leave_car(s.ped)
    end
    local l: { [string]: any } = { ped = s.ped, since = now, act = 0 }
    table.insert(S.leaving, l)
    Sub.finish(s, "arrested", true)
    Sub.book(s, not field)
    spawn_ped(D.PEDS[dept().crew or "officer"], P.x - P.fx * 7, P.y - P.fy * 7, P.z, function(ped)
        if ped ~= nil then
            l.officer = ped
            Task.friend(ped)
            Task.go_to(ped, l.ped, 1.5, 1.5)
        end
    end)
end

-- Nakil: supheli artik ekibin elinde; memur ikinci bir kisi var mi diye bakar.
function Sub.aboard(s: any, u: any)
    if u.cargo == nil then
        u.cargo = s.ped
    else
        u.cargo2 = s.ped
    end
    Sub.finish(s, "arrested", true)
    Sub.book(s, false)
end

-- Serbest birakilan suruculer. Hemen sahipsiz kalan surucu, sur emrini unutup arabasindan iniyor ve yuruyordu.
function Sub.tick_going(all: boolean?)
    local list = S.going or {}
    for i = #list, 1, -1 do
        local g = list[i]
        local age = now - g.since
        local again = Sub.find(g.ped)
        if again ~= nil then -- yeniden durduruldu
            table.remove(list, i)
            if again.veh ~= g.veh and again.rider ~= g.veh then
                release_vehicle(g.veh)
            end
        elseif all or not alive(g.ped) or vehicle_of(g.ped) ~= g.veh or age > 90 or (age > 10 and dist_to(g.ped) > 120) then
            table.remove(list, i)
            if exists(g.ped) then
                if alive(g.ped) then
                    if vehicle_of(g.ped) ~= g.veh then
                        vise.log(string.format("quetra_fr: birakilan surucu aractan indi, %.0f sn sonra", age))
                    end
                    Task.block(g.ped, false)
                end
                cast:release(g.ped)
            end
            release_vehicle(g.veh)
        elseif now >= g.act then
            g.act = now + 6
            if speed(g.veh) < 0.5 then -- hala duruyor: motor acilir, emir yinelenir
                Task.engine(g.veh, true)
                Task.drive(g.ped, g.veh, 13.0, DRIVE_NORMAL)
            end
        end
    end
end

local function tick_leaving()
    Sub.tick_going()
    for i = #S.leaving, 1, -1 do
        local l = S.leaving[i]
        local age = now - l.since
        if not alive(l.ped) or age > 90 or (age > 12 and dist_to(l.ped) > 45) then
            table.remove(S.leaving, i)
            if exists(l.ped) then
                cast:release(l.ped)
            end
            Partner.send_off(l.officer)
        elseif now >= l.act then
            l.act = now + 4
            if l.officer ~= nil and exists(l.officer) and vehicle_of(l.ped) == nil then
                if not l.walking and age > 8 then
                    l.walking = true
                    Task.wander(l.officer)
                end
                Task.go_to(l.ped, l.officer, 1.5, if l.walking then 1.0 else 0.8)
            end
        end
    end
    for i = #S.bodies, 1, -1 do
        local b = S.bodies[i]
        if now - b.since > (if b.busy then 400 elseif b.saved then 75 else 180) or not exists(b.ped) then
            table.remove(S.bodies, i)
            if exists(b.ped) then
                if (b.saved or b.sub ~= nil) and not dead(b.ped) then
                    Task.block(b.ped, false)
                    if b.saved then
                        Task.wander(b.ped)
                    end
                end
                cast:release(b.ped)
            end
        end
    end
    for i = #S.impound, 1, -1 do
        local v = S.impound[i]
        if now - v.since > (if v.busy then 400 else 180) or not exists(v.veh) then
            table.remove(S.impound, i)
            release_vehicle(v.veh)
        end
    end
end

-- Her durum icin bir adim; saniyede bes kez calisir.
local STEP: { [string]: (any, number, number) -> () } = {}

-- Tehlikeli surucu arkasindaki sireni duyunca karar verir: kacar ya da kenara ceker. Once yalniz oyuncu
-- durdurursa karar veriyordu; sirenle kovalanan surucu 65 km/sa ile sakin sakin gidiyordu.
function Sub.heard(s: any, dt: number, d: number): boolean
    if s.trigger == nil or not s.valid.reckless or s.wait or s.extra or P.veh == nil or P.veh == s.veh or d > 60 or vehicle_of(s.ped) == nil
        or speed(s.veh) < 5 or nat("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", P.veh) ~= true then
        s.heat = 0
        return false
    end
    s.heat = (s.heat or 0) + dt
    if s.heat < 4 then
        return false
    end
    s.heat = 0
    if s.will_flee or chance(if s.calm then 0.25 else 0.7) then
        Sub.flee(s)
    else
        s.decided, s.react = true, now -- karari verdi, bir daha dusunmez
        Sub.set(s, "pulling")
        note("Sürücü sireni duydu, kenara çekiyor", "Telsiz")
    end
    return true
end

STEP.idle = function(s, dt, d)
    if s.veh ~= nil and Sub.heard(s, dt, d) then
        return
    end
    if s.walkup and P.veh == nil and d < 5 and vehicle_of(s.ped) ~= nil then -- bekleyen araca yuruyerek yaklasildi
        s.approached, s.decided = true, true
        Sub.set(s, "stopped")
        return
    end
    if s.veh ~= nil and now - s.since > 5 then
        s.stuck = if speed(s.veh) < 0.5 and not s.wait then (s.stuck or 0) + dt else 0
        local wet = nat("ENTITY::IS_ENTITY_IN_WATER", "h->b", s.veh) == true
        if wet or s.stuck > 25 then
            if d > 150 then
                Sub.finish(s, "lost")
                say("Merkez", "Araç bölgeden ayrıldı, ihbar düştü.")
                return
            elseif vehicle_of(s.ped) ~= nil then -- oyuncu yakinda: ihbar dusmez, takilan surucu durmus sayilir
                s.stuck = 0
                if wet then
                    note("Araç suya girdi, sürücü iniyor", "Telsiz")
                    Sub.order_out(s)
                    s.next_state = if s.will_flee then "fleeing" else "hands"
                else
                    Sub.set(s, "pulling")
                end
                return
            end
        end
    end
    local ride = if s.veh ~= nil and not s.wait then vehicle_of(s.ped) else nil
    if ride ~= nil and Sub.aim ~= nil then -- onune serit ya da barikat kurulduysa o yoldan gider
        local tx, ty, tz = Sub.aim(s)
        if tx ~= nil and not (s.will_flee and d < 40) then
            Unit.pursuit.steer(s, ride, tx, ty, tz, math.max(s.pace or 18.0, 22.0), DRIVE_WILD)
            return
        end
    end
    if s.trigger ~= nil then
        s.trigger(s, d)
    elseif now >= s.act then
        s.act = now + 20
        Task.wander(s.ped)
    end
end

STEP.pulling = function(s, dt, d)
    local v = vehicle_of(s.ped)
    if v == nil then
        Sub.surrender(s)
        return
    end
    if s.react == nil then
        s.react = now + 1.2 + math.random() * 1.8
    end
    if now < s.react then
        return
    end
    if not s.decided then
        s.decided = true
        local p = 0.04 + (if s.id.wanted then 0.3 else 0) + (if s.car and (s.car.stolen or s.car.bolo) then 0.45 else 0)
            + (if s.id.alcohol > 0.5 then 0.08 else 0)
        if s.will_flee or (not s.calm and chance(p * LEVEL[OPT.level][2])) then
            Sub.flee(s)
            return
        end
    end
    if s.pull == nil then -- bir kez: sag kenara yonelir
        s.pull = { at = now }
        if speed(v) > 6 then
            local kx, ky, kz = Sub.kerb(v)
            if kx ~= nil then
                s.pull.x, s.pull.y = kx, ky
                Task.drive_to(s.ped, v, kx, ky, kz, 11.0, DRIVE_NORMAL, 3.0)
            end
            vise.log("quetra_fr: kenara cekiyor: " .. (if kx ~= nil then "sag kenar bulundu" else "kenar yok, seridinde duruyor"))
        end
    end
    local vx, vy = pos(v)
    if s.pull.x == nil or vx == nil or speed(v) < 3 or now - s.pull.at > 9 or WorldNav.dist2d(vx, vy, s.pull.x, s.pull.y) < 9 then
        s.pull.x = nil
        Sub.hold(s, v)
    end
    s.timer = if speed(v) < 0.6 then (s.timer or 0) + dt else 0
    if s.timer > 0.8 and s.yield then -- ikaz uzerine durdu: elleri havada iner
        s.yield, s.warned = nil, true
        Sub.order_out(s)
        s.next_state = "hands"
    elseif s.timer > 0.8 then
        Sub.set(s, "stopped")
        bump("stops")
        say("Telsiz", "Araç durdu. Yanına yaklaş ve " .. CFG.key_menu .. " ile işlem yap.", nil, { v = "Araç durdu. Yanına yaklaş." })
        for seat = 0, 2 do -- yolcular
            local r = seat_ped(v, seat)
            if r ~= nil and Sub.find(r) == nil and not is_ours(r) then
                Sub.new(r, "passenger", { rider = v, extra = true, role = "Yolcu" })
            end
        end
    elseif d > 160 then
        Sub.finish(s, "lost")
        note("Araçla temas kesildi")
    end
end

STEP.stopped = function(s, dt, d)
    local v = vehicle_of(s.ped)
    if v == nil then
        Sub.set(s, "hands")
        return
    end
    if now >= s.act then
        s.act = now + 1
        Sub.hold(s, v)
        if not s.motor_off then -- arac tutulsa da surucu konusurken gaza dokunuyordu: motoru kapatir
            s.motor_off = true
            Task.engine(v, false)
        end
    end
    if not s.approached and P.veh == nil and d < 6 then
        s.approached = true
        if not s.calm and s.id.wanted ~= nil and chance(0.25 * LEVEL[OPT.level][2]) then
            Sub.flee(s)
            return
        end
        if s.talk == nil then
            say(s.id.name, pick(if s.id.nervous then D.SAY.greet_nervous else D.SAY.greet_calm), nil, { ped = s.ped })
        end
    end
    s.timer = if d > 200 then (s.timer or 0) + dt else 0
    if s.timer > 8 then
        Sub.finish(s, "released")
        note("Durdurulan araçtan uzaklaştın, sürücü yoluna devam etti")
    end
end

STEP.passenger = function(s)
    if vehicle_of(s.ped) == nil then
        Sub.set(s, "hands")
    end
end

-- Aracla pesimizden gelir.
STEP.convoy = function(s, _dt, d)
    local v = vehicle_of(s.ped)
    if s.keys and v ~= nil then
        s.keys = nil
        Task.engine(v, true)
    end
    if v == nil then
        Sub.set(s, "hands")
    elseif d > 250 then
        Sub.finish(s, "lost")
        note(s.id.name .. " seni kaybetti")
    elseif now >= s.act then
        s.act = now + 1.5
        if d > 14 then
            Task.drive_to(s.ped, v, P.x, P.y, P.z, math.clamp(d / 2, 8, 24), DRIVE_NORMAL, 9.0)
        else
            Task.brake(s.ped, v, 2500)
        end
    end
end

STEP.exiting = function(s)
    if vehicle_of(s.ped) == nil then
        local n = s.next_state
        s.next_state = nil
        if n == "hostile" then
            Sub.hostile(s)
        else
            Sub.set(s, n or "hands")
        end
    elseif now - s.since > 40 then -- hicbir yolla inemedi: durmus surucu olur, yanina gidilebilir
        vise.log("quetra_fr: kisi aractan cikarilamadi, durmus sayildi")
        s.next_state, s.approached, s.decided = nil, true, true
        if S.pursuit == s then
            S.pursuit = nil
        end
        Sub.set(s, if s.rider ~= nil then "passenger" else "stopped")
    elseif now - s.since > 5 and now >= s.act then
        s.act = now + 5
        if now - s.since > 14 then
            Unit.pursuit.evict(s.ped, vehicle_of(s.ped), if math.floor((now - s.since) / 5) % 2 == 0 then 1 else -1)
        else
            Task.leave_car(s.ped)
        end
    end
end

STEP.hands = function(s, dt, d)
    if s.act == 0 then
        s.act, s.stand_at, s.raised = now + 25, now + 1, nil
        Task.clear(s.ped)
        Motion.face(s.ped, P.ped)
        Motion.play(s.ped, if nat("PED::IS_PED_MALE", "h->b", s.ped) == false then Motion.HANDS_F else Motion.HANDS)
    elseif s.stand_at ~= nil and now >= s.stand_at then
        s.stand_at = nil
        Task.stand(s.ped, 30000)
    elseif s.raised == nil and now - s.since > 2.5 then
        s.raised = if Motion.active(s.ped) then "clip" else "task"
        if s.raised == "task" then -- klip oynamiyorsa oyunun kendi gorevi
            Task.hands_up(s.ped, P.ped)
        end
    elseif now >= s.act then
        s.act = now + 25
        if s.raised == "task" then
            Task.hands_up(s.ped, P.ped)
        else
            Task.stand(s.ped, 30000)
        end
    end
    -- arananlar bos birakilirsa sansini dener; uzaktan ikazla durana yaklasacak zaman var
    s.timer = if d > 12 and not aiming_at(s.ped) then (s.timer or 0) + dt else 0
    if s.timer > (if s.warned then 14 else 4) and (s.id.wanted ~= nil or s.ran) and not s.fell then
        s.warned = nil
        Sub.flee(s)
    elseif s.timer > 25 then
        Sub.finish(s, "released")
    end
end

-- Ayakustu konusma: yuzu memura donuk bekler.
STEP.talk = function(s, dt, d)
    if s.act == 0 then
        Task.clear(s.ped)
    end
    if s.stand_at ~= nil and now >= s.stand_at then
        s.stand_at = nil
        Task.stand(s.ped, 12000)
    elseif now >= s.act then
        s.act, s.stand_at = now + 6, now + 1
        Motion.face(s.ped, P.ped)
        Sub.life.talk(s)
    end
    s.timer = if d > 10 then (s.timer or 0) + dt else 0
    if s.timer > 6 then
        Sub.finish(s, "released")
    end
end

local Traps: any = nil -- civili serit ve barikat; ekip araclari hazir olunca kurulur

local function air_support(): boolean
    return S.air_until ~= nil and now < S.air_until
end

local function stunned(ped: any): boolean
    return nat("PED::IS_PED_BEING_STUNNED", "h,i32->b", ped, 0) == true
end

-- Arac kac saniyedir ayni 8 metrenin icinde? Patinaj ya da ileri geri oynama sayaci sifirlamaz.
function Sub.rest(s: any, v: any): number
    local x, y = pos(v)
    local r = s.spot
    if x == nil then
        return 0
    elseif r == nil or r.v ~= v or WorldNav.dist2d(x, y, r.x, r.y) > 8 then
        s.spot = { v = v, x = x, y = y, at = now }
        return 0
    end
    return now - r.at
end

STEP.fleeing = function(s, dt, d)
    local v = vehicle_of(s.ped)
    s.far = if d > (if v == nil then 350 elseif air_support() then 1200 else 600) then (s.far or 0) + dt else 0
    if s.far > 12 then
        Sub.finish(s, "escaped")
        return
    end
    if v ~= nil then
        if now >= s.act then
            s.act = now + 0.5
            local tx, ty, tz = Traps.aim(s)
            if tx ~= nil then -- onundeki serit ya da barikat bu yolun ustunde
                Unit.pursuit.steer(s, v, tx, ty, tz, Unit.pursuit.pace(s, v) * 0.9, DRIVE_WILD)
            else
                Unit.pursuit.cruise(s, v, Unit.pursuit.pace(s, v), DRIVE_WILD)
            end
        end
        if s.flat and now - s.flat > 12 and not s.halted then
            s.halted = true
            nat("VEHICLE::BRING_VEHICLE_TO_HALT", "h,f32,i32,b,b->", v, 14.0, 8, false, false)
            s.halt = { v = v, at = now, till = now + 8 } -- inince ya da kapaninca kaldirilsin
            Task.brake(s.ped, v, 9000)
            s.act = now + 9
        end
        local over = nat("ENTITY::IS_ENTITY_UPSIDEDOWN", "h->b", v) == true
        if Sub.rest(s, v) == 0 then -- yerinden ayrildi
            s.timer, s.retried, s.cornered = 0, nil, nil
        elseif speed(v) < 2 and (over or s.cornered or s.halted or d < (if s.flat then 90 else 30)) then
            s.timer = (s.timer or 0) + dt
        end
        s.timer = s.timer or 0
        if s.timer > 2 and not s.retried and not s.flat and not over then -- carpti: once yola devam etmeyi dener
            s.retried, s.order, s.act = true, nil, 0
        end
        if s.timer > (if over then 1.2 elseif s.flat or s.cornered then 4 else 7) then
            s.cornered = nil
            Sub.order_out(s)
            local r = math.random()
            s.next_state = if s.flat and s.fate ~= nil then s.fate elseif s.armed and r < 0.6 then "hostile" elseif r < 0.55 then "hands" else "fleeing"
            if s.next_state == "hostile" then
                s.armed = true
            end
            note("Araç durdu, şüpheli iniyor!", "Telsiz")
        end
        return
    end
    s.order = nil -- aracina geri binerse surus emri yeniden verilsin
    Unit.pursuit.run(s)
    if s.grudge and s.armed and d < 70 then -- silahli soyguncu: kosar, sikistirilirsa ates eder
        if now - (S.shot_at or -99) < 1 and now - s.since > 1 or (aiming_at(s.ped) and chance(0.22 * dt)) then
            Sub.hostile(s)
            return
        end
    end
    local p = 0
    if stunned(s.ped) or (d < 5 and nat("PED::IS_PED_RAGDOLL", "h->b", s.ped) == true) then
        p = 1
    elseif d < 25 and aiming_at(s.ped) then
        p = 0.22 * dt
    elseif d < 2.5 then
        p = 0.4 * dt
    end
    if p > 0 and chance(p) then
        Sub.surrender(s)
    end
end

STEP.hostile = function(s, dt, d)
    if now >= s.act then
        s.act = now + 6
        -- memura saldiran ilk once onunla ugrasir, oyuncu yaklasinca ona doner
        Task.fight(s.ped, if s.foe ~= nil and alive(s.foe) and d > (if s.club then 9 else 35) then s.foe else P.ped)
    end
    if s.club then
        Unit.squad.club(s)
    end
    if s.armed or s.gun and not s.club then
        Unit.squad.suspect(s, OPT.level) -- silahi elinde dursun, yumrukla saldirmasin
    end
    s.far = if d > 450 then (s.far or 0) + dt else 0 -- siper almak icin uzaklasmak kacti saydirmaz
    if stunned(s.ped) or (d < 15 and aiming_at(s.ped) and chance((if s.armed then 0.04 elseif s.club then 0.1 else 0.25) * dt)) then
        Sub.surrender(s)
    elseif s.far > 25 then
        Sub.finish(s, "escaped")
    end
end

-- Son yarim adim: iki kisi carpistigi icin yuruyerek ancak 80-90 cm'ye gelinir, eller bileklere
-- yetismez. Hareket baslamadan memur kayarak 50 cm arkasina gecer. Her karede calisir.
function Sub.step_in()
    local c = Sub.close
    if c == nil then
        return
    end
    if now > c.till or c.s.state ~= "cuffing" or P.veh ~= nil or not exists(c.s.ped) then
        Sub.close = nil
        return
    end
    nat("ENTITY::SET_ENTITY_NO_COLLISION_ENTITY", "h,h,b->", P.ped, c.s.ped, true)
    local x, y = pos(c.s.ped)
    local px, py, pz = pos(P.ped)
    if x == nil or px == nil or now - c.at > 0.7 then
        return
    end
    local tx, ty = x + math.sin(c.s.back) * 0.5, y - math.cos(c.s.back) * 0.5
    local dx, dy = tx - px, ty - py
    local d = math.sqrt(dx * dx + dy * dy)
    if d > 0.02 and d < 1.4 then
        local k = math.min(1, 0.045 / d) -- karede en cok 4,5 cm
        nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", P.ped, px + dx * k, py + dy * k, pz, false, false, false, 0.0)
    end
end
-- Arkasini doner, memur arkasina gecer, kelepceyi takar.
STEP.cuffing = function(s, _dt, d)
    if P.veh ~= nil or d > 9 or now - s.since > 12 then
        Sub.stay(s)
        Motion.stop(P.ped)
        Motion.stop(s.ped)
        Sub.set(s, "hands")
        note("Kelepçelemek için yanında kal")
        return
    end
    if s.act == 0 then
        s.act = 1
        Task.clear(s.ped)
        local x, y = pos(s.ped)
        s.back = if x ~= nil then Motion.bearing(P.x, P.y, x, y) else 0
        Motion.turn(s.ped, s.back)
        if d > 0.85 then
            s.walking = true
            Task.go_to(P.ped, s.ped, 0.5, 1.0)
        end
    elseif s.act == 1 and now - s.since > 0.9 and (d < 0.9 or now - s.since > 2.6) then
        s.act, s.lock_at, s.walking = 2, now, nil
        Sub.close = if d < 1.7 then { s = s, at = now, till = now + 3.4 } else nil
        s.back = Motion.face(P.ped, s.ped)
        Motion.turn(s.ped, s.back)
        Motion.play(s.ped, Motion.BOUND) -- once ellerini arkada birlestirir
    elseif s.act == 2 and now - s.lock_at > 0.8 then
        s.act = 3
        Motion.play(P.ped, Motion.CUFF, 2.6)
        Cuffs.on(s.ped)
    elseif s.act == 3 and now - s.lock_at > 3.4 then
        Task.cuffs(s.ped, true)
        Sub.set(s, "cuffed")
        say("Sen", "Tutuklusun.")
    end
end

STEP.cuffed = function(s, dt, d)
    if now >= s.act then
        s.act = now + 40
        Task.stand(s.ped, 45000)
    end
    s.timer = if d > 90 and s.pickup == nil then (s.timer or 0) + dt else 0
    if s.timer > 10 then
        s.guilty = true
        Motion.stop(s.ped)
        Task.cuffs(s.ped, false)
        Sub.finish(s, "escaped")
    end
end

STEP.follow = function(s, _dt, d)
    if now >= s.act then
        s.act = now + 2.5
        if d > 2.2 then
            Task.go_to(s.ped, P.ped, 1.4, if d > 6 then 2.0 else 1.0)
        end
    end
    if d > 60 then
        Sub.set(s, "cuffed")
    end
end

STEP.boarding = function(s)
    local u = s.pickup
    if not exists(s.ride) or (s.by_unit and u == nil) then
        if s.by_unit then
            note("Nakil yarıda kaldı, tekrar çağırabilirsin", "Nakil", "bad")
        end
        s.pickup, s.by_unit = nil, nil
        Sub.set(s, "cuffed")
        return
    end
    if nat("PED::IS_PED_IN_VEHICLE", "h,h,b,b,b->b", s.ped, s.ride, false, false, false) == true then
        if u ~= nil then
            Sub.aboard(s, u)
        else
            Sub.set(s, "in_car")
            note("Şüpheli araçta. En yakın karakola götür.", s.id.name)
            S.want_station = true
        end
        return
    elseif u ~= nil then
        return -- memur kolundan tutup goturuyor (vd_lead)
    end
    local age = now - s.since
    if s.act == 0 then
        s.walk = 6 + math.min(gap(s.ped, s.ride), 25) * 0.7 -- araca yurume suresi
        s.act = now + 7
        Task.enter(s.ped, s.ride, s.seat)
    elseif age > s.walk + 12 then
        s.pickup, s.by_unit = nil, nil
        Sub.set(s, "cuffed")
        note("Şüpheli araca bindirilemedi, nakil ekibi çağırabilirsin")
    elseif now >= s.act then
        s.act = now + (if age > s.walk - 3 then 3 else 7)
        if age > s.walk then
            if nat(NATIVE_SEAT_FREE, "h,i32->b", s.ride, s.seat) ~= true then
                s.seat = if s.seat == 2 then 1 else 2
            end
            Task.put_in(s.ped, s.ride, s.seat)
        else
            Task.enter(s.ped, s.ride, s.seat)
        end
    end
end
local function near_station(): any
    for _, st in ipairs(D.STATIONS) do
        if WorldNav.dist2d(P.x, P.y, st[2], st[3]) < 45 then
            return st
        end
    end
    return nil
end

STEP.in_car = function(s, dt)
    if vehicle_of(s.ped) == nil then
        s.timer = (s.timer or 0) + dt
        if s.timer > 1.5 then
            Sub.set(s, "cuffed")
        end
        return
    end
    s.timer = 0
    if P.veh ~= nil and speed(P.veh) < 2 and near_station() ~= nil then
        Sub.hand_over(s)
    end
end

local function tick_subs(dt: number)
    for i = #S.subs, 1, -1 do
        local s = S.subs[i]
        if s ~= nil then
            if not exists(s.ped) then
                Sub.finish(s, "lost")
            elseif dead(s.ped) then
                Sub.finish(s, "dead")
            elseif Sub.fallen.check(s) then
                Sub.finish(s, "down")
            elseif s.falling == nil then
                STEP[s.state](s, dt, dist_to(s.ped))
            end
        end
    end
end

-- Ekip araclari -------------------------------------------------------------------------------------------

-- Secili birimin memurlari ve araci (kaplamasi birimine uyar).
function Unit.crew(d: any?): { string }
    return D.PEDS[(d or dept()).crew or "officer"]
end
function Unit.car(d: any?, key: string?): any
    local who = d or dept()
    if key == nil then
        return Unit.fleet.car(who)
    end
    local car, paint = D.CARS[key], who.paint
    return { car[1], car[2], if paint ~= nil and paint[key] ~= nil then paint[key] else car[3], spare = car[3] }
end
-- Tutuklu tasiyan araba: dort kapili, siradan bir devriye araci (minibus, cip ya da iki kapili degil).
function Unit.sedan(): any
    return Unit.fleet.car(dept(), true)
end
-- heavy: ozel harekat, karabinayla
function Unit.arm(ped: any, heavy: boolean?)
    NpcDirector.give_loadout(ped, NpcDirector.LOADOUTS.POLICE_OFFICER)
    if heavy then
        nat("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", ped, D.SWAT_KIT[1], 1)
        nat("WEAPON::_SET_PED_INFINITE_AMMO_ALL", "h,b->", ped, true)
    end
end
-- Icindeki herkes iner ve destek memuru olur; geldigi araci ve koltugu unutmaz.
function Unit.unload(u: any)
    local out = { { u.driver, -1 }, { u.mate, 0 } }
    for i, m in ipairs(u.more or {}) do
        table.insert(out, { m, i })
    end
    u.driver, u.mate, u.more = nil, nil, nil
    for _, m in ipairs(out) do
        if alive(m[1]) then
            Task.leave_car(m[1])
            table.insert(S.officers, { ped = m[1], since = now, act = now + 2.5, unit = u, seat = m[2] })
        end
    end
    u.role, u.since = "empty", now
end
-- Unit.spawn, ama yer bulunamazsa ya da arac gelmezse gittikce genis bir alanda yeniden dener.
function Unit.send(o: { [string]: any }, done: (any) -> ())
    local FAR = { { 60, 170 }, { 40, 280 }, { 25, 480 } }
    local epoch = S.epoch
    local function try(n: number)
        if S.epoch ~= epoch then -- bu arada olay yeri temizlendi
            return
        end
        Unit.spawn(o, function(u)
            if u ~= nil or n > #FAR then
                done(u)
                return
            end
            vise.log("quetra_fr: arac gelemedi, yeniden deneniyor: " .. n)
            o.x, o.y, o.z, o.heading, o.push = nil, nil, nil, nil, nil
            o.near, o.far = FAR[n][1], FAR[n][2]
            Motion.after(0.15, function() try(n + 1) end) -- hepsi ayni karede denenmesin
        end)
    end
    try(1)
end

-- o: car (D.CARS satiri ya da { ad, model, kaplamalar }), role, crew, mate, near, far,
-- x, y, z, heading, siren. Basarisiz olursa done(nil).
function Unit.spawn(o: { [string]: any }, done: (any) -> ())
    local x, y, z, hd = o.x, o.y, o.z, o.heading
    if x == nil then
        x, y, z, hd = road_point(o.near or 90, o.far or 170, nil, nil, P.z)
    end
    if x == nil then
        done(nil)
        return
    end
    spawn_car(o.car[2], x, y, z, hd or 0, function(veh)
        if veh == nil then
            done(nil)
            return
        end
        Unit.fleet.paint(veh, o.car)
        local u: { [string]: any } = { veh = veh, role = o.role, since = now, act = 0, trap = o.trap, crew = o.crew }
        spawn_ped(o.crew or Unit.crew(), x + 4, y + 4, z, function(ped)
            if ped == nil then
                drop_loose(veh)
                done(nil)
                return
            end
            S.loose[veh] = nil
            u.driver, u.since = ped, now
            Task.friend(ped)
            if o.role == "block" then
                Task.stand(ped, 60000)
            else
                Task.put_in(ped, veh, -1)
                nat("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", veh, true, true, false)
                if o.push ~= nil then -- takibe hareket halinde katilir
                    nat("VEHICLE::SET_VEHICLE_FORWARD_SPEED", "h,f32->", veh, o.push)
                else
                    Task.brake(ped, veh, 1500)
                end
            end
            if o.armed then
                Unit.arm(ped, o.heavy)
            end
            siren(veh, o.siren == true)
            table.insert(S.units, u)
            if o.mate then
                spawn_ped(if type(o.mate) == "table" then o.mate else (o.crew or Unit.crew()), x - 4, y - 4, z, function(m)
                    if m == nil then
                        return
                    end
                    Task.friend(m)
                    if u.gone then
                        Partner.send_off(m)
                        return
                    end
                    u.mate = m
                    if u.role == "empty" then -- arac coktan vardi
                        table.insert(S.officers, { ped = m, since = now, act = now, unit = u, seat = 0 })
                        u.mate = nil
                    elseif o.role ~= "block" and (u.stage == nil or u.stage == "drive" or u.stage == "back") then
                        Task.put_in(m, veh, 0)
                    end
                    if o.armed then
                        Unit.arm(m, o.heavy)
                    end
                end)
            end
            for seat = 1, o.more or 0 do -- arka koltuklar
                spawn_ped(o.crew or Unit.crew(), x + (if seat == 1 then 6 else -6), y - 6, z, function(m)
                    if m == nil then
                        return
                    end
                    Task.friend(m)
                    if u.gone then
                        Partner.send_off(m)
                        return
                    end
                    if o.armed then
                        Unit.arm(m, o.heavy)
                    end
                    if u.role == "empty" then -- arac coktan vardi
                        table.insert(S.officers, { ped = m, since = now, act = now, unit = u, seat = seat })
                        return
                    end
                    u.more = u.more or {}
                    table.insert(u.more, m)
                    Task.put_in(m, veh, seat)
                end)
            end
            done(u)
        end)
    end)
end

function Unit.drop(u: any)
    u.gone = true
    if u.kind == "ems" then
        Unit.medic.drop(u)
    end
    local i = table.find(S.units, u)
    if i ~= nil then
        table.remove(S.units, i)
    end
    for _, m in ipairs(u.back or {}) do
        if exists(m.ped) then
            if vehicle_of(m.ped) == nil then
                Partner.send_off(m.ped)
            else
                cast:release(m.ped)
            end
        end
    end
    u.back = nil
    for _, k in ipairs({ "driver", "mate", "cargo", "cargo2" }) do
        local h = u[k]
        if exists(h) then
            if k ~= "cargo" and k ~= "cargo2" and vehicle_of(h) == nil then
                Partner.send_off(h)
            else
                cast:release(h)
            end
        end
    end
    for _, h in ipairs(u.more or {}) do
        if exists(h) then
            if vehicle_of(h) == nil then
                Partner.send_off(h)
            else
                cast:release(h)
            end
        end
    end
    release_vehicle(u.veh)
    release_vehicle(u.towed)
end

function Unit.leave(u: any)
    u.role, u.since, u.act = "leave", now, 0
    siren(u.veh, false)
end

-- Lastikleri patlatir; supheli yavaslar ve sonunda durur. Traps bunu kullanir.
local function burst(s: any, v: any)
    Unit.pop(v)
    s.flat, s.act = now, 0
    if s.fate == nil then -- arac durunca ne yapacagi bastan belli olur: teslim, kacis ya da silah
        local r = math.random()
        s.fate = if s.calm or r < 0.4 then "hands" elseif r < 0.72 then "fleeing" else "hostile"
        vise.log("quetra_fr: lastikler patladi, surucunun karari: " .. s.fate)
    end
    if s.state == "idle" and s.fate == "hands" then
        s.decided = true
        Sub.set(s, "pulling")
    elseif s.state == "idle" then -- patlak lastikle kacmaya calisir
        Sub.flee(s)
    end
end
function Unit.pop(v: any)
    for wheel = 0, 3 do
        nat("VEHICLE::SET_VEHICLE_TYRE_BURST", "h,i32,b,f32->", v, wheel, true, 1000.0)
    end
end

Traps = require("vd_traps")({
    nat = nat, exists = exists, pos = pos, speed = speed, vehicle_of = vehicle_of, road_node = road_node, ground_at = ground_at,
    Map = Map, Props = Props, note = note, chance = chance, burst = burst, pop = Unit.pop, P = P, now = function() return now end,
    unit = function(t, x, y, z, h)
        Unit.spawn({ car = Unit.car(), role = "block", armed = true, siren = true, x = x, y = y, z = z, heading = h, trap = t }, function() end)
    end,
})

Sub.aim = Traps.aim

local ROLE: { [string]: (any) -> () } = {}
local on_foot_backup: ({ string }, number) -> ()

-- Takip ekibi: arac kovalar, supheli inince ekip de iner.
ROLE.chase = function(u)
    local job, job_d = nil, math.huge
    for _, s in ipairs(S.subs) do
        if s.state == "fleeing" or s.state == "hostile" then
            local d = gap(u.veh, s.ped)
            if d < job_d then
                job, job_d = s, d
            end
        end
    end
    local prey = u.prey -- bunun icin araca donduler: yakindaki yaya icin yeniden inmesinler
    if prey ~= nil and prey.result == nil and prey.state == "fleeing" and vehicle_of(prey.ped) ~= nil then
        job, job_d = prey, gap(u.veh, prey.ped)
    else
        u.prey = nil
    end
    if job == nil then -- henuz kacmayan ama takip edilen surucu
        job = Unit.pursuit.target(false)
        job_d = if job ~= nil then gap(u.veh, job.ped) else job_d
    end
    if job == nil then
        local c = S.callout
        if S.pursuit == nil and (#S.subs > 0 or (c ~= nil and c.state == "active")) then -- kovalanan yok: olay yerine gelip inerler
            u.role, u.since, u.act, u.slow, u.fast, u.order = "assist", now, 0, 0, true, nil
            u.gx, u.gy, u.gz = P.x - P.fx * 8, P.y - P.fy * 8, P.z
        elseif now - (u.busy_at or u.since) > 10 then
            Unit.leave(u)
        elseif now >= u.act then
            u.act, u.track = now + 4, nil
            Task.brake(u.driver, u.veh, 5000)
        end
        return
    end
    u.busy_at = now
    -- supheli yayaysa ya da araci durmussa (kaza, takla) ekip iner; durmaya baslayan ekip vazgecmez
    local ride = vehicle_of(job.ped)
    local parked = ride ~= nil and Sub.rest(job, ride) > 3 and (job.state == "fleeing" or job.state == "hostile")
    local halting = u.halt_at ~= nil
    if (ride == nil and job_d < (if halting then 100 elseif (u.still or 0) > 2 then 90 else 45)) or (parked and job_d < (if halting then 45 else 30)) then
        job.cornered = if parked then true else nil
        u.track = nil
        -- once durur: hareket halinde inilirse arac supheliyi eziyordu
        if u.halt_at == nil then
            u.halt_at = now
            Task.brake(u.driver, u.veh, 6000)
        elseif speed(u.veh) < 2 or now - u.halt_at > 3 then
            u.halt_at = nil
            Task.brake(u.driver, u.veh, 60000)
            Unit.unload(u)
        end
        return
    end
    u.halt_at = nil
    if now >= u.act then
        u.act = now + 0.6
        if not u.trained then
            u.trained = true
            nat("PED::SET_DRIVER_ABILITY", "h,f32->", u.driver, 1.0)
        end
        nat("VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE", "h,f32->", u.veh, if job_d > 60 then 1.8 else 1.4)
        local still = Unit.pursuit.follow(u, job, job_d, math.clamp(math.max(18, speed(job.ped) + 2) + job_d / 5, 18, if ride == nil then 24 else 60))
        u.still = still
        local stuck = still > 10
        if stuck and (still > 30 or (u.fetched or 0) >= 3) then -- kurtarilamiyor: gorevden cekilir
            vise.log("quetra_fr: takip ekibi kurtarilamadi, birakildi")
            note("Takip ekiplerinden biri yolda kaldı", "Telsiz")
            Unit.leave(u)
        elseif (stuck or job_d > 220) and now - (u.caught or u.since) > (if stuck then 4 else 12) and nat("ENTITY::IS_ENTITY_ON_SCREEN", "h->b", u.veh) ~= true then
            u.caught = now -- takildi ya da cok geride kaldi ve gorunmuyor: takibin arkasina alinir
            if Unit.fetch(u, job) then
                u.track, u.act = nil, 0
                u.fetched = (u.fetched or 0) + (if stuck then 1 else 0)
            end
        end
    end
end
-- Ekibi kovalananin arkasindaki gorunmeyen bir yol noktasina alir. Uygun yer yoksa false.
function Unit.fetch(u: any, job: any): boolean
    local from, push = Unit.behind(job)
    if from == nil and vehicle_of(job.ped) == nil then -- yaya kovalaniyor
        local x, y, z = pos(job.ped)
        local L = if x ~= nil then Unit.lane(x, y, z, 45) else nil
        from, push = if L ~= nil and L.hidden then L.from else nil, 8
    end
    if from == nil then
        return false
    end
    for _, o in ipairs(S.units) do -- iki ekip ust uste konmasin
        local ox, oy = pos(o.veh)
        if o ~= u and ox ~= nil and WorldNav.dist2d(ox, oy, from[1], from[2]) < 14 then
            return false
        end
    end
    nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", u.veh, from[1], from[2], from[3] + 0.7, false, false, false, 0.0)
    nat("ENTITY::SET_ENTITY_HEADING", "h,f32->", u.veh, from[4])
    nat("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", u.veh, true, 0, true)
    nat("VEHICLE::SET_VEHICLE_FORWARD_SPEED", "h,f32->", u.veh, push)
    return true
end
-- Kacan aracin arkasinda, ayni seritte, gorunmeyen bir baslangic noktasi ve hizi.
function Unit.behind(job: any): (any, number)
    local v = vehicle_of(job.ped)
    local x, y, z = pos(v)
    if x == nil then
        return nil, 0
    end
    local fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", v)
    local L = Unit.lane(x, y, z, 55)
    if L == nil or L.from == nil or type(fx) ~= "number" or not L.hidden or L.dx * fx + L.dy * fy < 0.4 then
        return nil, 0
    end
    return L.from, math.clamp(speed(v), 10, 28)
end

-- Yanina gelen destek: aracini arkaya park eder, memurlar inip oyuncunun yanina gelir.
ROLE.assist = function(u)
    for _, s in ipairs(S.subs) do
        if s.state == "fleeing" and vehicle_of(s.ped) ~= nil then -- bu arada kovalamaca basladi
            u.role, u.since, u.act, u.track = "chase", now, 0, nil
            siren(u.veh, true)
            return
        end
    end
    local vx, vy = pos(u.veh)
    local d = if vx ~= nil then WorldNav.dist2d(u.gx, u.gy, vx, vy) else 0
    local age = now - u.since
    u.slow = if d < 35 and age > 5 and speed(u.veh) < 1 then (u.slow or 0) + 0.2 else 0
    if d < 7 or u.slow > 2 or (age > 40 and dist_to(u.veh) < 80) then
        Task.brake(u.driver, u.veh, 60000)
        Unit.unload(u)
    elseif age > 32 then -- yolda takildi: arac yakina alinir, ekip yine aracla gelir
        u.tries = (u.tries or 0) + 1
        if u.tries > 2 or not Unit.closer(u, u.gx, u.gy, u.gz, true) then
            Task.brake(u.driver, u.veh, 60000)
            Unit.unload(u)
            return
        end
        u.since, u.act, u.order = now, 0, nil
    elseif now >= u.act then
        u.act = now + 0.6
        Unit.pursuit.go(u, u.gx, u.gy, u.gz, if d < 40 then 8.0 elseif u.fast then 28.0 else 18.0, DRIVE_WILD)
    end
end

ROLE.leave = function(u)
    if now >= u.act then
        u.act = now + 15
        if vehicle_of(u.driver) == u.veh then
            if u.patient ~= nil then -- yaraliyla: isiklar acik, hizli
                siren(u.veh, true)
                Task.drive(u.driver, u.veh, 18.0, DRIVE_WILD)
            else
                Task.drive(u.driver, u.veh, 14.0, DRIVE_NORMAL)
            end
        end
    end
    -- icinde tutuklu ya da yarali varsa gozden kaybolana kadar birakilmaz
    local full = u.cargo ~= nil or u.cargo2 ~= nil or u.patient ~= nil
    if now - u.since > (if full then 150 else 45) or (now - u.since > 5 and dist_to(u.veh) > (if full then 180 else 120)) then
        Unit.drop(u)
    end
end

-- Serit ya da barikatin basindaki ekip: tuzak kalkinca gider.
ROLE.block = function(u)
    if u.trap.over or now - u.since > 95 then
        if alive(u.driver) and vehicle_of(u.driver) == nil and u.boarded == nil then
            u.boarded = now
            Task.enter(u.driver, u.veh, -1)
        elseif u.boarded == nil or now - u.boarded > 7 or vehicle_of(u.driver) == u.veh then
            if vehicle_of(u.driver) == nil then
                Task.put_in(u.driver, u.veh, -1)
            end
            Unit.leave(u)
        end
    end
end

-- Yolda takilan nakil aracini suphelinin yakinindaki, ayni yukseklikteki bir yola tasir.
local function bring_closer(u: any, x: number, y: number, z: number): boolean
    local best, best_dot = nil, 2.0
    for _ = 1, 4 do
        local nx, ny, nz, h = road_point(16, 38, x, y, z)
        if nx ~= nil then
            local d = math.max(1, WorldNav.dist2d(P.x, P.y, nx, ny))
            local dot = ((nx - P.x) * P.fx + (ny - P.y) * P.fy) / d
            if dot < best_dot then -- tercihen oyuncunun arkasinda
                best, best_dot = { nx, ny, nz, h }, dot
            end
        end
    end
    if best == nil then
        return false
    end
    nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", u.veh, best[1], best[2], best[3] + 0.7, false, false, false, 0.0)
    nat("ENTITY::SET_ENTITY_HEADING", "h,f32->", u.veh, best[4])
    nat("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", u.veh, true, 0, true)
    return true
end

-- Yerde yatan biri mi (olu ya da agir yarali)?
function Unit.down(ped: any): boolean
    return Unit.state(ped) ~= nil
end
-- Oyun yaralilari ayri ayri tutuyor: can cekisen, bayilan, yere dusen (nisangahta sari) ve olen (kirmizi).
function Unit.state(ped: any): string?
    if dead(ped) then
        return "olu"
    end
    for _, q in ipairs({
        { "PED::IS_PED_FATALLY_INJURED", "agir" }, { "PED::IS_PED_INCAPACITATED", "yerde" }, { "PED::_IS_PED_DYING", "can cekisiyor" },
        { "PED::WAS_PED_KNOCKED_OUT", "baygin" },
    }) do
        if nat(q[1], "h->b", ped) == true then
            return q[2]
        end
    end
    return nil -- TASK::IS_PED_IN_WRITHE ve gorev agacina bakan benzerleri oyunu cokertiyor: kullanilmaz
end
-- Cevredeki herkes, olenler dahil. Oyunun "yakindakiler" listesinde yalniz yasayanlar var.
function Unit.everyone(): { any }
    local n = nat("VISE::_POOL_SNAPSHOT", "i32->i32", 0)
    if type(n) ~= "number" or n <= 0 then
        return peds_around()
    end
    local out = {}
    for i = 0, math.min(n, 512) - 1 do
        local h = nat("VISE::_POOL_SNAPSHOT_AT", "i32,i32->h", 0, i)
        if h ~= P.ped and dist_to(h) < 45 then
            table.insert(out, h)
        end
    end
    return out
end
-- Kalan canin orani; okunamazsa 1.
function Unit.health(ped: any): number
    local h, m = nat("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped), nat("PED::GET_PED_MAX_HEALTH", "h->i32", ped)
    return if type(h) == "number" and type(m) == "number" and h > 0 and m > 0 and h <= m and m < 100000 then h / m else 1
end
-- Ambulansin alacagi en yakin kisi: olen supheliler, cagridaki yarali ya da yakinda yatan herhangi biri.
function Unit.find_hurt(quiet: boolean?): any
    local best, best_d = nil, 80.0
    local function try(ped: any, range: number)
        for _, u in ipairs(S.units) do -- baska bir ambulans zaten onun icin geliyor
            if u.role == "medic" and u.goal_ent == ped then
                return
            end
        end
        local d = dist_to(ped)
        if d < best_d and d < range then
            best, best_d = ped, d
        end
    end
    for _, b in ipairs(S.bodies) do
        if not b.busy then
            try(b.ped, 80)
        end
    end
    for _, s in ipairs(S.subs) do
        if s.result == nil and ((s.hurt and (s.state == "idle" or s.state == "stopped")) or (alive(s.ped) and Unit.down(s.ped))) then
            try(s.ped, 80)
        end
    end
    local seen, walking = {}, nil
    for _, h in ipairs(Unit.everyone()) do
        local taken = is_ours(h) or Sub.find(h) ~= nil
        for _, b in ipairs(S.bodies) do
            taken = taken or b.ped == h
        end
        local d = dist_to(h)
        if not taken and d < 45 and nat("PED::IS_PED_HUMAN", "h->b", h) == true then
            local state, left = Unit.state(h), Unit.health(h)
            if state ~= nil then
                try(h, 45)
            elseif left < 0.75 and d < (if left < 0.5 then 45 else 30) and vehicle_of(h) == nil and (walking == nil or d < dist_to(walking)) then
                walking = h
            end
            if #seen < 6 or state ~= nil then
                table.insert(seen, string.format("%.0f m %s can %.2f", d, state or "saglam", left))
            end
        end
    end
    if best == nil and walking ~= nil then -- ayakta ama yarali
        try(walking, 45)
    end
    if not quiet then
        vise.log("quetra_fr: yarali aramasi: " .. (if best == nil then "bulunamadi; " elseif best == walking then "ayakta yarali; " else "bulundu; ") .. table.concat(seen, ", "))
    end
    return best
end
-- Yaraliya yakin bir yol; olabiliyorsa oyuncunun bakmadigi tarafta. Ambulans uzaktan gelmesin.
function Unit.near_road(x: number, y: number, z: number): (number?, number, number, number)
    local best, best_dot = nil, 3.0
    for _ = 1, 6 do
        local nx, ny, nz, h = road_point(34, 62, x, y, z)
        if nx ~= nil then
            local d = WorldNav.dist2d(P.x, P.y, nx, ny)
            local dot = ((nx - P.x) * P.fx + (ny - P.y) * P.fy) / math.max(1, d)
            if d > 26 and dot < best_dot then
                best, best_dot = { nx, ny, nz, h }, dot
            end
        end
    end
    if best == nil then
        return road_point(45, 95, nil, nil, P.z)
    end
    return best[1], best[2], best[3], best[4]
end
-- Bu nokta su an ekranda mi?
function Unit.in_view(x: number, y: number, z: number): boolean
    local on = nat("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", x, y, z + 1.2, buffer.create(8), buffer.create(8))
    if type(on) == "boolean" then
        return on
    end
    return (x - P.x) * P.fx + (y - P.y) * P.fy > 0
end
-- Yaralinin yanindaki serit: arac nerede durmali (x, y, z) ve ayni seritte, trafigin geldigi yonde
-- nereden baslamali (from). Boylece bolunmus yolda karsi seritten gelip takilmaz. least: en az uzaklik.
function Unit.lane(x: number, y: number, z: number, least: number): any
    local nx, ny, nz, hd = road_node(x, y, z)
    if nx == nil or WorldNav.dist2d(x, y, nx, ny) > 60 or math.abs(nz - z) > 6 then
        return nil
    end
    local dx, dy = -math.sin(hd), math.cos(hd)
    local along, side = (x - nx) * dx + (y - ny) * dy, math.abs((x - nx) * dy - (y - ny) * dx)
    -- yarali yolun kenarindaysa arka kapilar hizasina gelsin, yolun ustundeyse onunde dursun
    along = math.clamp(along, -20, 20) + (if side >= 3.5 then 4 else -9)
    local L: { [string]: any } = { x = nx + dx * along, y = ny + dy * along, z = nz, dx = dx, dy = dy, px = x, py = y }
    local cx, cy, cz, ux, uy, step = nx, ny, nz, dx, dy, 12
    for _ = 1, 16 do
        local mx, my, mz, mh = road_node(cx - ux * step, cy - uy * step, cz)
        if mx == nil then
            break
        end
        local sx, sy = cx - mx, cy - my
        local len = math.sqrt(sx * sx + sy * sy)
        if len < 4 then -- noktalar seyrek: daha uzaga bakilir
            step += 12
            if step > 50 then
                break
            end
            continue
        end
        sx, sy = sx / len, sy / len
        -- yan yola ya da karsi seride sapmasin
        if len > step + 16 or sx * ux + sy * uy < 0.8 or math.abs(sy * math.cos(mh) - sx * math.sin(mh)) < 0.7 or math.abs(mz - cz) > 2 + len * 0.2 then
            break
        end
        cx, cy, cz, ux, uy, step = mx, my, mz, sx, sy, 12
        local d = WorldNav.dist2d(x, y, cx, cy)
        if d > 105 then
            break
        elseif d >= least and WorldNav.dist2d(P.x, P.y, cx, cy) > 18 then
            L.from, L.hidden = { cx, cy, cz, math.atan2(-ux, uy) }, not Unit.in_view(cx, cy, cz)
            if L.hidden then
                break
            end
        end
    end
    return L
end
-- Takilan ambulansi yaralinin seridine, daha yakina alir. Gorunuyorsa almaz (force: yine de alir).
function Unit.closer(u: any, x: number, y: number, z: number, force: boolean): boolean
    if not force and nat("ENTITY::IS_ENTITY_ON_SCREEN", "h->b", u.veh) == true then
        return false
    end
    local L = Unit.lane(x, y, z, 20)
    if L == nil or L.from == nil then
        u.lane = nil
        bring_closer(u, x, y, z)
        return true
    elseif not L.hidden and not force then
        return false
    end
    local f = L.from
    u.lane = L
    nat("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", u.veh, f[1], f[2], f[3] + 0.7, false, false, false, 0.0)
    nat("ENTITY::SET_ENTITY_HEADING", "h,f32->", u.veh, f[4])
    nat("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", u.veh, true, 0, true)
    return true
end
Unit.medic = require("vd_medic")({
    nat = nat, exists = exists, alive = alive, dead = dead, pos = pos, gap = gap, vehicle_of = vehicle_of, speed = speed, P = P,
    Task = Task, Props = Props, Motion = Motion, WILD = DRIVE_WILD, ground_at = ground_at, lane = Unit.lane, closer = Unit.closer, state = Unit.state,
    hold = function(ped)
        if alive(ped) and ped ~= P.ped and Sub.find(ped) == nil and vehicle_of(ped) == nil and not Unit.down(ped) then
            Task.block(ped, true)
            Task.stand(ped, 7000)
        end
    end,
    say = say, note = note, now = function() return now end, leave = Unit.leave, find = function() return Unit.find_hurt(true) end,
    -- ekip gelene kadar beden ortadan kaybolmasin
    reserve = function(ped)
        for _, b in ipairs(S.bodies) do
            if b.ped == ped then
                b.busy = true
                return true
            end
        end
        if Sub.find(ped) == nil then
            claim(ped)
            table.insert(S.bodies, { ped = ped, since = now, busy = true })
            return false
        end
        return true
    end,
    -- kisi artik saglik ekibinin
    take = function(u, ped)
        for i = #S.bodies, 1, -1 do
            if S.bodies[i].ped == ped then
                if S.bodies[i].sub ~= nil then
                    log_report(S.bodies[i].sub.id.name .. " hastaneye kaldırıldı")
                end
                table.remove(S.bodies, i)
            end
        end
        local s = Sub.find(ped)
        if s ~= nil then
            log_report(s.id.name .. " hastaneye kaldırıldı")
            Sub.finish(s, "hospital", true)
        end
        u.patient = ped
    end,
    delete = function(ped) cast:delete(ped) end,
    release = function(ped)
        if not dead(ped) then
            Task.block(ped, false)
            if vehicle_of(ped) == nil then
                Task.wander(ped)
            end
        end
        cast:release(ped)
    end,
})
ROLE.medic = Unit.medic.tick
Unit.lead = require("vd_lead")({
    nat = nat, S = S, P = P, Sub = Sub, Task = Task, Motion = Motion, Unit = Unit, Map = Map, say = say, note = note, siren = siren, WILD = DRIVE_WILD,
    exists = exists, alive = alive, pos = pos, speed = speed, gap = gap, dist_to = dist_to, vehicle_of = vehicle_of, road_node = road_node, ground_at = ground_at,
    now = function() return now end, release = function(ped) cast:release(ped) end, send_off = function(ped) Partner.send_off(ped) end,
    seat_free = function(veh, seat) return nat(NATIVE_SEAT_FREE, "h,i32->b", veh, seat) == true end,
})
ROLE.transport, ROLE.empty = Unit.lead.transport, Unit.lead.empty
Unit.pursuit = require("vd_pursuit")({
    nat = nat, S = S, P = P, Sub = Sub, Map = Map, say = say, note = note, chance = chance, speed = speed, dist_to = dist_to, vehicle_of = vehicle_of, seat_ped = seat_ped,
    Task = Task, exists = exists, pos = pos, ground_at = ground_at, road_node = road_node, probe = probe_vehicle, WILD = DRIVE_WILD, after = Motion.after, now = function() return now end, level = function() return OPT.level end,
    driving = function(s, d) Unit.drift(s, d) end, chase = function() return OPT.chase end,
})

-- Cekici: gelir, bir kisi iner, isini yapar, gider.
ROLE.service = function(u)
    local worker = if alive(u.mate) then u.mate else u.driver
    local age = now - u.since
    local goal = u.goal_ent
    if u.stage == nil then
        local vx, vy = pos(u.veh)
        if age > 55 or (vx ~= nil and WorldNav.dist2d(u.gx, u.gy, vx, vy) < 17) then
            Task.brake(u.driver, u.veh, 60000)
            Task.leave_car(worker)
            u.worker, u.stage, u.since, u.act = worker, "walk", now, now + 1.5
            local inside = if exists(goal) then seat_ped(goal, -1) else nil
            if inside ~= nil then
                Task.leave_car(inside)
            end
        elseif now >= u.act then
            u.act = now + 1.5
            Task.drive_to(u.driver, u.veh, u.gx, u.gy, u.gz, 17.0, DRIVE_NORMAL, 9.0)
        end
        return
    end
    if not alive(u.worker) then
        Unit.leave(u)
        return
    end
    if u.stage == "walk" then
        if not exists(goal) or gap(u.worker, goal) < 3.5 or age > 25 then
            u.stage, u.since = "work", now
            Task.stand(u.worker, 20000)
        elseif now >= u.act then
            u.act = now + 3
            Task.go_to(u.worker, goal, 1.3, 2.0)
        end
    elseif u.stage == "work" and age > 4 then
        u.stage, u.since = "back", now
        local ride, seat = u.veh, if u.worker == u.driver then -1 else 0
        if exists(goal) then
            ride, seat = goal, -1
        end
        u.back_ride, u.back_seat = ride, seat
        Task.enter(u.worker, ride, seat)
        u.done(u)
    elseif u.stage == "back" then
        local inside = vehicle_of(u.worker) == u.back_ride
        if not inside and age > 9 then
            Task.put_in(u.worker, u.back_ride, u.back_seat)
            inside = age > 11
        end
        if inside then
            if u.back_ride ~= u.veh and exists(u.back_ride) then
                u.towed = u.back_ride
                Task.drive(u.worker, u.back_ride, 13.0, DRIVE_NORMAL)
            end
            Unit.leave(u)
        end
    end
end

local function tick_units()
    Unit.lead.send_home()
    for i = #S.units, 1, -1 do
        local u = S.units[i]
        if u ~= nil then
            if not exists(u.veh) or (u.role ~= "empty" and not alive(u.driver)) then
                Unit.lead.lost(u)
                Unit.drop(u)
            else
                ROLE[u.role](u)
            end
        end
    end
end


-- Telsiz istekleri ---------------------------------------------------------------------------------------

local Radio = {}

-- Ayni istek arka arkaya yapilamaz; kalan sureyi soyler.
local function ready(key: string, wait: number): boolean
    local at = S.ready[key] or 0
    if now < at then
        say("Merkez", string.format("Ekipler meşgul, %d sn sonra tekrar dene.", math.ceil(at - now)), nil, { v = "Ekipler meşgul, biraz sonra tekrar dene." })
        return false
    end
    S.ready[key] = now + wait
    return true
end

function on_foot_backup(models: { string }, count: number)
    for i = 1, count do
        local side = (i - (count + 1) / 2) * 4
        spawn_ped(models, P.x - P.fx * 22 + P.fy * side, P.y - P.fy * 22 - P.fx * side, P.z, function(ped)
            if ped ~= nil then
                Task.friend(ped)
                Unit.arm(ped, models == D.PEDS.swat or models == D.PEDS.heavy)
                table.insert(S.officers, { ped = ped, since = now, act = 0 })
            end
        end)
    end
end

function Radio.busy_units(): number
    local units = 0
    for _, u in ipairs(S.units) do
        units += if u.role == "chase" or u.role == "assist" then 1 else 0
    end
    return units
end
function Radio.patrol()
    if Radio.busy_units() >= 4 then
        say("Merkez", "Bölgedeki bütün ekipler zaten sende.")
        return
    end
    if not ready("patrol", 20) then
        return
    end
    if Unit.pursuit.target(false) ~= nil then
        say("Merkez", "Anlaşıldı, kovalamaca ekipleri yönlendirildi.")
        Radio.join_chase()
    else
        say("Merkez", callsign() .. ", anlaşıldı. Devriye aracı yolda, kod 3.", nil, { v = "Anlaşıldı. Devriye aracı yolda, kod 3." })
        Radio.assist(true)
    end
end
-- Kovalamacaya arkadan katilan ekip.
function Radio.join_chase()
    local job = Unit.pursuit.target(false)
    local o: { [string]: any } = { car = Unit.car(), role = "chase", mate = true, armed = true, siren = true, near = 70, far = 170 }
    local from, push = nil, 0
    if job ~= nil then
        from, push = Unit.behind(job)
    end
    if from ~= nil then
        o.x, o.y, o.z, o.heading, o.push = from[1], from[2], from[3], from[4], push
    end
    Unit.send(o, function(u)
        if u == nil then
            say("Merkez", "Bölgedeki bütün ekipler zaten sende.")
        end
    end)
end
function Radio.pursuit()
    if Unit.pursuit.target(true) == nil then
        say("Merkez", "Takip edilen bir araç yok.")
    elseif Radio.busy_units() >= 4 then
        say("Merkez", "Bölgedeki bütün ekipler zaten sende.")
    elseif ready("chase", 20) then
        say("Merkez", "Anlaşıldı, kovalamaca ekipleri yönlendirildi.")
        local prey = Unit.pursuit.target(false)
        if prey ~= nil and prey.state == "idle" and vehicle_of(prey.ped) ~= nil then -- takip istendi: artik kovalamacadir
            Sub.flee(prey)
        end
        Radio.join_chase()
        Motion.after(4, function()
            if Unit.pursuit.target(false) ~= nil and Radio.busy_units() < 4 then
                Radio.join_chase()
            end
        end)
    end
end
-- Sahadaki destek araclarina binip doner.
function Radio.release()
    if Unit.lead.dismiss() > 0 then
        say("Merkez", "Anlaşıldı, destek ekipleri dönüyor.")
    else
        say("Merkez", "Açık bir çağrın yok.")
    end
end

function Radio.foot()
    if ready("foot", 45) then
        say("Merkez", "Anlaşıldı, iki memur bulunduğun yere geliyor.")
        on_foot_backup(Unit.crew(), 2)
    end
end

-- Oyuncunun yanina gelip park edecek arac. fast: siren ve yuksek hiz
-- o: car, crew, more (arka koltuktakiler), heavy (ozel harekat), back (arkadaki sira, metre)
function Radio.assist(fast: boolean, o: any?)
    local w = o or {}
    local crew = w.crew or Unit.crew()
    local ax, ay, az = P.x, P.y, P.z
    if P.last_veh ~= nil and dist_to(P.last_veh) < 30 then
        ax, ay, az = pos(P.last_veh)
        if ax == nil then
            ax, ay, az = P.x, P.y, P.z
        end
    end
    local L = Unit.lane(ax, ay, az, 60)
    local x, y, z, h
    if L ~= nil and L.from ~= nil then
        x, y, z, h = L.from[1], L.from[2], L.from[3], L.from[4]
    end
    Unit.send({ car = w.car or Unit.car(), role = "assist", crew = crew, mate = true, more = w.more, heavy = w.heavy, armed = true, siren = true, near = 80, far = 160, x = x, y = y, z = z, heading = h }, function(u)
        if u == nil then
            on_foot_backup(crew, 2 + (w.more or 0))
            return
        end
        u.fast, u.crew = fast, crew
        u.gx, u.gy, u.gz = ax, ay, az
        if L ~= nil then -- oyuncunun aracinin arkasi
            local back = w.back or 9
            u.gx, u.gy = ax - L.dx * back, ay - L.dy * back
        end
    end)
end
function Radio.stop_backup()
    if ready("assist", 40) then
        say("Merkez", "Anlaşıldı, durdurma için bir ekip arkana geliyor.")
        Radio.assist(false)
    end
end
function Radio.panic()
    if not ready("panic", 90) then
        return
    end
    say("Merkez", "Dikkat! Memur yardım istiyor! Bütün birimler, kod 3!", 5)
    log_report("Acil yardım çağrısı: " .. (S.area or "Leonida"))
    -- Granger ile dort kisilik tam techizatli ozel harekat, arkasindan Vice City polisi
    local vcpd = D.DEPARTMENTS[1]
    Radio.assist(true, { car = D.CARS.granger, crew = D.PEDS.heavy, more = 2, heavy = true })
    Motion.after(2.5, function()
        Radio.assist(true, { car = Unit.car(vcpd, "stanier"), crew = Unit.crew(vcpd), back = 18 })
    end)
end

function Radio.swat()
    if ready("swat", 150) then
        say("Merkez", "Özel harekat görevlendirildi. Şüpheliyi oyala.")
        Radio.assist(true, { car = D.CARS.granger, crew = D.PEDS.swat, more = 2, heavy = true })
    end
end

function Radio.air()
    if ready("air", 200) then
        S.air_until = now + 120
        say("Hava-1", "Hava-1 bölgede. İki dakika boyunca hedefi telsizden bildiriyorum.")
    end
end

-- kind: spike (civili serit) ya da block (barikat)
local function lay_trap(kind: string)
    local s = Unit.pursuit.target(true)
    if s == nil then
        say("Merkez", "Takip edilen bir araç yok.")
    elseif Traps.active(kind) ~= nil then
        note("Zaten kurulu, turuncu işarete doğru sür")
    elseif ready(kind, 40) then
        Traps.lay(kind, s, function(t) -- yol birkac karede aranir
            if t == nil then
                S.ready[kind] = now + 4
                say("Merkez", "Önünde uygun yol yok, birkaç saniye sonra tekrar iste.")
                return
            end
            if kind == "spike" then
                say("Merkez", "Çivili şerit yola seriliyor. Takipte kal.")
            else
                say("Merkez", "Barikat kuruluyor, şüpheliyi o yöne sür.")
            end
            note(string.format("%d m ileride, haritada turuncu işaretli", WorldNav.dist2d(P.x, P.y, t.x, t.y)), if kind == "spike" then "Çivili şerit" else "Barikat", "warn")
        end)
    end
end
function Radio.spikes()
    lay_trap("spike")
end
function Radio.roadblock()
    lay_trap("block")
end
function Radio.end_pursuit()
    local s = S.pursuit
    if s ~= nil then
        log_report("Takip sonlandırıldı: " .. s.id.name)
        Sub.finish(s, "released")
        say("Merkez", callsign() .. ", takip sonlandırıldı. Güvenliğin için iyi karar.", nil, { v = "Takip sonlandırıldı. Güvenliğin için iyi karar." })
    else
        say("Merkez", "Takip edilen bir araç yok.")
    end
end

local function call_service(car: any, crew: { string }, goal: any, done: (any) -> ())
    local x, y, z = pos(goal)
    if x == nil then
        x, y, z = P.x, P.y, P.z
    end
    Unit.spawn({ car = car, role = "service", crew = crew, mate = true, near = 70, far = 150 }, function(u)
        if u == nil then -- arac gelemedi: is uzaktan halledilmis sayilir
            done(nil)
            return
        end
        u.kind, u.goal_ent, u.gx, u.gy, u.gz, u.done = "tow", goal, x, y, z, done
    end)
end

function Radio.ambulance()
    local goal = Unit.find_hurt()
    if goal == nil then -- yarali zaten alinmis: bos yere ikinci ambulans gelmesin
        for _, u in ipairs(S.units) do
            if u.role == "medic" then
                note("Ambulans zaten görevde", "Sağlık ekibi", "radio")
                return
            end
        end
    end
    if not ready("ems", 30) then
        return
    end
    if S.callout ~= nil then
        S.callout.medic = true
    end
    local known = goal ~= nil and Unit.medic.reserve(goal)
    local gx, gy, gz = pos(goal)
    if gx == nil then
        gx, gy, gz = P.x, P.y, P.z
    end
    say("Merkez", "Ambulans yönlendirildi.")
    local L = Unit.lane(gx, gy, gz, 36)
    local x, y, z, h
    if L ~= nil and L.from ~= nil then
        x, y, z, h = L.from[1], L.from[2], L.from[3], L.from[4]
    else
        x, y, z, h = Unit.near_road(gx, gy, gz)
    end
    Unit.spawn({ car = { "Ambulans", vise.mm3_64("ambulance2"), { 0xFA358EC9 } }, role = "medic", crew = D.PEDS.medic, mate = true, siren = true, near = 70, far = 150, x = x, y = y, z = z, heading = h }, function(u)
        local function over(_: any, ok: boolean)
            if ok and known then
                award(5, "Sağlık ekibi olay yerini devraldı")
            end
            for _, b in ipairs(S.bodies) do -- alinamadi: baska bir ambulans cagrilabilsin
                if u == nil and b.ped == goal or u ~= nil and b.ped == u.goal_ent then
                    b.busy, b.since = false, now
                end
            end
        end
        if u == nil then
            S.ready.ems = now + 4
            over(nil, false)
            return
        end
        u.kind, u.goal_ent, u.gx, u.gy, u.gz, u.done = "ems", goal, gx, gy, gz, over
        u.lane = L
        vise.log(string.format("quetra_fr: ambulans yola cikti, %s, yaraliya %.0f m, yarali %s", if L == nil or L.from == nil then "serit bulunamadi" elseif L.hidden then "ayni serit, gorunmeden" else "ayni serit, gorunur", if x ~= nil then WorldNav.dist2d(x, y, gx, gy) else -1, if goal ~= nil then "bulundu" else "yok"))
    end)
end
-- want: cekilecek belirli arac (yoksa bekleyenlerden biri)
function Radio.tow(want: any)
    local goal, entry = nil, nil
    if want ~= nil then
        if not exists(want) or now < (S.ready.tow or 0) then
            ready("tow", 30)
            return
        end
        claim(want)
        table.insert(S.impound, { veh = want, since = now })
    end
    for _, v in ipairs(S.impound) do
        if not v.busy and dist_to(v.veh) < 80 then
            goal, entry = v.veh, v
        end
    end
    local c = S.callout
    if goal == nil and c ~= nil and c.def.name == "Yolda kalan araç" and c.subs[1] ~= nil and exists(c.subs[1].veh) then
        goal = c.subs[1].veh
    end
    if goal == nil then
        say("Merkez", "Yakında çekilecek araç yok. Önce sürücüyü tutukla.")
        return
    end
    if not ready("tow", 30) then
        return
    end
    if entry ~= nil then
        entry.busy = true
    end
    say("Merkez", "Çekici yola çıktı.")
    call_service({ "Çekici", vise.mm3_64("towtruck"), {} }, D.PEDS.civil, goal, function(u)
        if entry ~= nil then
            local i = table.find(S.impound, entry)
            if i ~= nil then
                table.remove(S.impound, i)
            end
            if u == nil then
                release_vehicle(entry.veh)
            end
            award(8, "Araç otoparka çekildi")
        elseif S.callout == c and c ~= nil then
            say("Çekici", "Araç bende, sürücüyü de bırakırım.")
            c.done = true
        end
    end)
end

Radio.transport = Unit.lead.call

-- Yaya memurlar ve ortak ----------------------------------------------------------------------------------

local function row(label: string, fn: (() -> ())?, value: any, keep: boolean?): { [string]: any }
    return { label = T(label), fn = fn, value = if value ~= nil then T(value) else nil, keep = keep }
end

Partner = require("vd_partner")({
    nat = nat, S = S, P = P, row = row, note = note, Task = Task, is_ours = is_ours, alive = alive, exists = exists, vehicle_of = vehicle_of,
    speed = speed, release = function(ped)
        if exists(ped) then
            cast:release(ped)
        end
    end,
    peds_around = peds_around, dist_to = dist_to, claim = claim, spawn = spawn_ped, is_subject = function(ped) return Sub.find(ped) ~= nil end,
    now = function() return now end, carbine = D.SWAT_KIT[1],
    arm = function(ped) NpcDirector.give_loadout(ped, NpcDirector.LOADOUTS.POLICE_OFFICER) end,
    greet = function(ped) say(identity(ped).name, "Hazırım ortak, gidelim.", nil, { ped = ped }) end,
    say = say, radio = Hand.radio,
    T = T, seat_ped = seat_ped, ground_at = ground_at,
    suspect_aboard = function()
        for _, s in ipairs(S.subs) do
            if s.pickup == nil and (s.state == "boarding" or s.state == "in_car" or s.state == "cuffed" or s.state == "follow") then
                return true
            end
        end
        return false
    end,
})

Sub.fallen = require("vd_fallen")({
    nat = nat, S = S, alive = alive, pos = pos, vehicle_of = vehicle_of, state = Unit.state, health = Unit.health, note = note,
    stunned = function(ped) return nat("PED::IS_PED_BEING_STUNNED", "h,i32->b", ped, 0) == true end,
    now = function() return now end,
    held = function(state) return state == "cuffing" or state == "cuffed" or state == "follow" or state == "boarding" or state == "in_car" or state == "convoy" end,
    back = function(s)
        s.result, s.veh, s.rider, s.pickup = nil, nil, nil, nil
        s.mark = Map.add(s.ped, Map.RED)
        table.insert(S.subs, s)
        Task.block(s.ped, true)
        Sub.surrender(s)
    end,
})
Sub.life = require("vd_life")({
    nat = nat, S = S, P = P, Task = Task, Motion = Motion, pos = pos, gap = gap, vehicle_of = vehicle_of, now = function() return now end,
})
Unit.squad = require("vd_squad")({
    nat = nat, S = S, P = P, Task = Task, Partner = Partner, alive = alive, exists = exists, vehicle_of = vehicle_of, speed = speed, gap = gap,
    dist_to = dist_to, chance = chance, say = say, note = note, surrender = Sub.surrender, face = Motion.face, now = function() return now end,
    release = function(ped) cast:release(ped) end, go_back = Unit.lead.go_back,
})

-- Karakol rotasi ----------------------------------------------------------------------------------------------

local function clear_station()
    if S.station ~= nil then
        route_off(GPS_STATION)
        Map.drop(S.station.blip)
        S.station = nil
    end
end

local function route_station()
    clear_station()
    local best, best_d = nil, math.huge
    for _, st in ipairs(D.STATIONS) do
        local d = WorldNav.dist2d(P.x, P.y, st[2], st[3])
        if d < best_d then
            best, best_d = st, d
        end
    end
    local x, y = best[2], best[3]
    local z = nat("PATH::GET_APPROX_HEIGHT_FOR_POINT", "f32,f32->f32", x, y) or P.z
    S.station = { name = best[1], x = x, y = y }
    S.station.blip = Map.place(x, y, z)
    route_to(GPS_STATION, x, y, z)
    note(string.format("%s, %.1f km. Vardığında aracı durdur.", best[1], best_d / 1000), "Rota çizildi")
end

-- Arac ve ekipman ------------------------------------------------------------------------------------------------

local function page_row(label: string, build: () -> (string, { any }), value: any): { [string]: any }
    return { label = T(label), page = build, value = if value ~= nil then T(value) else ">" }
end

local Garage = require("vd_garage")({
    nat = nat, note = note, row = row, page_row = page_row, exists = exists, load = load_table, store = store,
    vehicle = function()
        if P.veh ~= nil then
            return P.veh
        end
        return if S.patrol ~= nil and dist_to(S.patrol) < 20 then S.patrol else nil
    end,
    police = function(model)
        for _, car in pairs(D.CARS) do
            if car[2] == model then
                return car[3]
            end
        end
        return {}
    end,
})

-- look: hazir gorunumun numarasi, "saved" (kayitli gorunum) ya da nil (sivil)
local function patrol_car(car: any, look: any)
    if P.veh ~= nil then
        note("Önce araçtan in")
        return
    end
    note("Araç yolda...")
    local h = nat("ENTITY::GET_ENTITY_HEADING", "h->f32", P.ped) or 0
    local x, y, z, hd = road_node(P.x + P.fx * 7, P.y + P.fy * 7, P.z)
    local d = if x ~= nil then WorldNav.dist3d(P.x, P.y, P.z, x, y, z) else 0
    if x == nil or d < 3.5 or d > 35 or math.abs(z - P.z) > 5 then -- yakinda yol yok: hemen onune, ama zemin varsa
        x, y, z, hd = P.x + P.fx * 6, P.y + P.fy * 6, P.z, h + math.pi / 2
        if ground_at(x, y, z) == nil then
            note("Burada araç için yer yok, yola yaklaş", "Devriye aracı", "bad")
            return
        end
    end
    spawn_car(car[2], x, y, z, hd, function(veh)
        if veh == nil then
            note("Araç getirilemedi, daha açık bir yerde dene")
            return
        end
        S.loose[veh] = nil
        Garage.arrive(veh, car[2], look)
        if S.patrol ~= nil and S.patrol ~= veh and S.patrol ~= P.veh then
            release_vehicle(S.patrol)
        end
        S.patrol = veh
        note("Değiştirmek için: Ekipman ve araç > Araç düzenle", car[1] .. " hazır")
    end)
end

local function toggle_siren()
    if P.veh == nil then
        note("Siren için araçta olmalısın")
        return
    end
    siren(P.veh, nat("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", P.veh) ~= true)
end

-- Cagrilar ---------------------------------------------------------------------------------------------------------

local K: { [string]: any } = {
    D = D, S = S, Sub = Sub, Task = Task, say = say, note = note, chance = chance, pick = pick,
    vehicle_of = vehicle_of, DRIVE_WILD = DRIVE_WILD, life = Sub.life, cruise = Unit.pursuit.cruise, squad = Unit.squad,
    health = function(ped) return Unit.health(ped) end, aiming_at = aiming_at,
    now = function()
        return now
    end,
}

-- Yayalar yolun ortasinda degil kenarinda dursun; kenar bos (deniz, ucurum) ise yolda kalir.
local function place(c: any, dx: number, dy: number): (number, number, number)
    if c.side == nil then
        c.side = 0
        for _, r in ipairs({ 7.5, -7.5, 5.5, -5.5 }) do
            local x, y = WorldNav.offset_from_heading(c.x, c.y, c.z, c.h, 0, r)
            local g = ground_at(x, y, c.z)
            local w = water_at(x, y, c.z + 1)
            if g ~= nil and math.abs(g - c.z) < 1.3 and (w == nil or w < g) then
                c.side = r
                break
            end
        end
    end
    local lane = if c.side == 0 then 0 else c.side + math.clamp(dy, -2, 2) * 0.5
    local x, y = WorldNav.offset_from_heading(c.x, c.y, c.z, c.h, dx + dy * 0.6, lane)
    return x, y, ground_at(x, y, c.z) or c.z
end

function K.ped(c: any, models: { string }, opts: { [string]: any }, dx: number?, dy: number?)
    c.pending += 1
    local x, y, z = place(c, dx or 0, dy or 0)
    spawn_ped(models, x, y, z, function(ped)
        c.pending -= 1
        if ped == nil then
            return
        end
        if S.callout ~= c then
            cast:release(ped)
            return
        end
        table.insert(c.subs, Sub.new(ped, "idle", opts))
    end)
end

-- Yol boyunca dx metre ileride, gercekten yol olan bir nokta.
local function along(c: any, dx: number): (number?, number, number, number)
    if dx == 0 then
        return c.x, c.y, c.z, c.h
    end
    for _, d in ipairs({ dx, -dx }) do
        local x, y = WorldNav.offset_from_heading(c.x, c.y, c.z, c.h, d, 0)
        local g = ground_at(x, y, c.z)
        local w = water_at(x, y, c.z + 1)
        if g ~= nil and math.abs(g - c.z) < 2 and (w == nil or w < g) then
            return x, y, g, c.h
        end
    end
    for _, d in ipairs({ 14, -14, 26, -26 }) do
        local x, y, z, h = road_node(c.x + d, c.y + d * 0.4, c.z)
        if x ~= nil and WorldNav.dist2d(c.x, c.y, x, y) > 5.5 + math.abs(dx) * 0.3 then
            return x, y, z, h
        end
    end
    return nil, 0, 0, 0
end

function K.driver(c: any, model: string, opts: { [string]: any }, dx: number?, dy: number?)
    local x, y, z, h = along(c, dx or 0)
    if x == nil then
        return
    end
    c.pending += 1
    spawn_car(model, x, y, z, h, function(veh)
        if veh == nil or S.callout ~= c then
            c.pending -= 1
            drop_loose(veh)
            return
        end
        spawn_ped(if opts.parked then D.PEDS.civil else D.PEDS.thug, x + 2, y + 2, z, function(ped)
            c.pending -= 1
            if ped == nil or S.callout ~= c then
                if ped ~= nil then
                    cast:release(ped)
                end
                drop_loose(veh)
                return
            end
            Task.put_in(ped, veh, -1)
            nat("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", veh, true, true, false)
            opts.veh = veh
            if opts.paint ~= nil then -- calinan polis araci
                Unit.fleet.paint(veh, opts.paint)
                siren(veh, true)
            end
            if opts.hostage ~= nil then
                c.pending += 1
                spawn_ped(D.PEDS.civil, x - 2, y - 2, z, function(h)
                    c.pending -= 1
                    if h ~= nil and S.callout == c and exists(veh) then
                        Task.put_in(h, veh, 1)
                        table.insert(c.subs, Sub.new(h, "passenger", { rider = veh, extra = true, role = opts.hostage.role, talk = opts.hostage.talk }))
                    elseif h ~= nil then
                        cast:release(h)
                    end
                end)
            end
            if opts.parked then
                opts.calm, opts.approached, opts.decided = true, true, true
                Task.brake(ped, veh, 4000)
            elseif opts.wait then
                Task.brake(ped, veh, 30000)
            else
                Task.drive(ped, veh, opts.pace or 18.0, opts.flags or DRIVE_WILD)
            end
            table.insert(c.subs, Sub.new(ped, if opts.parked then "stopped" else "idle", opts))
        end)
    end)
end

-- Olay yerinde bulunan ceset. Oyuncu incelemeye zaman bulsun diye uzun kalir.
function K.body(c: any, models: { string }, dx: number, dy: number)
    c.pending += 1
    local x, y, z = place(c, dx, dy)
    spawn_ped(models, x, y, z, function(ped)
        c.pending -= 1
        if ped == nil then
            return
        elseif S.callout ~= c then
            cast:release(ped)
            return
        end
        claim(ped)
        nat("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", ped, 0, NO_KEY, NO_KEY, false, false)
        table.insert(S.bodies, { ped = ped, since = now + 240 })
    end)
end

function K.give_gun(s: any)
    if not s.gun then
        s.gun = true
        NpcDirector.give_loadout(s.ped, NpcDirector.LOADOUTS.POLICE_OFFICER)
    end
end

-- Olay yerindeki memur. Gelmezse baska modelle yeniden denenir; oyuncu yaklasana kadar yerinde kalir
-- ve olmez (oyuncu yetisene kadar sahne bitmesin).
function K.officer(c: any, dx: number, dy: number, tries: number?)
    local n = tries or 1
    local x, y, z = place(c, dx, dy)
    c.pending += 1
    spawn_ped(if n == 1 then Unit.crew() else D.PEDS.officer, x, y, z, function(ped)
        c.pending -= 1
        if S.callout ~= c then
            if ped ~= nil then
                cast:release(ped)
            end
        elseif ped ~= nil then
            Task.friend(ped)
            NpcDirector.give_loadout(ped, NpcDirector.LOADOUTS.POLICE_OFFICER)
            nat("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, true)
            c.cops = c.cops or {}
            table.insert(c.cops, ped)
            table.insert(S.officers, { ped = ped, since = now, act = 0, post = c, safe = true })
            vise.log(string.format("quetra_fr: olay yerindeki memur geldi, uzaklik %.0f", dist_to(ped)))
        elseif n < 3 then
            K.officer(c, dx + 3, dy, n + 1)
        else
            vise.log("quetra_fr: olay yerindeki memur gelemedi")
        end
    end)
end

-- Cete catismasi: silahi eline aldirir. Silah eldeyse true.
function K.arm(s: any): boolean
    K.give_gun(s)
    return Unit.squad.suspect(s, OPT.level)
end
K.gap = gap

-- Baskin yerinin cevresinde, yerde ve kuru bir nokta. Uygun yer yoksa yol kenari.
function K.at(c: any, models: { string }, opts: { [string]: any })
    c.placed = (c.placed or 0) + 1
    for _ = 1, 14 do
        local a, r, k = math.random() * 6.2832, 2 + math.random() * 11, math.random() * 0.6
        local x = c.site[2] + (c.x - c.site[2]) * k + math.cos(a) * r
        local y = c.site[3] + (c.y - c.site[3]) * k + math.sin(a) * r
        local g = ground_at(x, y, c.z)
        local w = water_at(x, y, c.z + 1)
        if g ~= nil and math.abs(g - c.z) < 2.5 and (w == nil or w < g) then
            c.pending += 1
            spawn_ped(models, x, y, g, function(ped)
                c.pending -= 1
                if ped ~= nil and S.callout == c then
                    table.insert(c.subs, Sub.new(ped, "idle", opts))
                elseif ped ~= nil then
                    cast:release(ped)
                end
            end)
            return
        end
    end
    K.ped(c, models, opts, (c.placed % 5 - 2) * 2.5, c.placed % 3 - 1)
end

-- Ozel harekat: oyuncuyla birlikte girer, baskin bitene kadar kalir.
function K.swat(c: any, count: number, back: number?)
    for i = 1, count do
        local r = back or 42
        local x, y = P.x + P.fx * 4 + P.fy * (i - (count + 1) / 2) * 2.5, P.y + P.fy * 4 - P.fx * (i - (count + 1) / 2) * 2.5
        local far = WorldNav.dist2d(P.x, P.y, c.x, c.y)
        if far > r + 10 then -- oyuncuyla olay yeri arasinda bekler
            x, y = c.x + (P.x - c.x) / far * r + i * 1.6, c.y + (P.y - c.y) / far * r
        end
        local z = ground_at(x, y, c.z)
        if z == nil then
            x, y, z = c.x + i * 1.8, c.y, c.z
        end
        spawn_ped(D.PEDS.swat, x, y, z, function(ped)
            if ped == nil then
                return
            end
            Task.friend(ped)
            if S.callout ~= c then
                Partner.send_off(ped)
                return
            end
            Unit.arm(ped, true)
            table.insert(S.officers, { ped = ped, since = now, act = now + 3, team = c })
        end)
    end
end
function K.level(): number
    return OPT.level + 1
end
-- Oyunda olan modeller; hicbiri yoksa yedek liste.
function K.usable(models: { string }, other: { string }): { string }
    for _, m in ipairs(models) do
        if nat("STREAMING::IS_MODEL_VALID", "u64->b", vise.mm3_64(m)) == true then
            return models
        end
    end
    return other
end

local CALLS = require("vd_calls")(K)
Unit.drift = K.tools.driving(nil)
for _, def in ipairs(require("vd_calls2")(K)) do
    table.insert(CALLS, def)
end
local raids, raid_site = require("vd_raids")(K)
for _, def in ipairs(raids) do
    table.insert(CALLS, def)
end

Unit.gear = require("vd_gear")({ nat = nat, P = P, note = note, now = function() return now end })
local Outfit = require("vd_outfit")({
    dressed = function(u)
        Unit.scene.put_away() -- radar elde kalmasin
        Unit.gear.wear(u)
        if u ~= nil and OPT.uniform ~= u[1] then -- sonraki mesaide kendiliginden giyilir
            OPT.uniform = u[1]
            store("ayar", OPT)
        end
    end,
    nat = nat,
    note = note,
    player = function()
        return P.ped
    end,
    is_male = function(ped)
        return nat("PED::IS_PED_MALE", "h->b", ped) ~= false
    end,
    delete_ped = function(ped)
        cast:delete(ped)
    end,
    save = function(v)
        store("kiyafet", v)
    end,
    spawn_model = function(model, done)
        if nat("STREAMING::IS_MODEL_VALID", "u64->b", vise.mm3_64(model)) ~= true then
            done(nil)
            return
        end
        spawn_ped({ model }, P.x - P.fx * 4, P.y - P.fy * 4, P.z, done)
    end,
})

local function schedule_callout()
    local r = RATE[OPT.rate]
    S.next_callout = now + math.random(r[2], r[3])
end

local function end_callout()
    local c = S.callout
    if c == nil then
        return
    end
    if c.state == "active" then -- kod 4 verilmese de destek doner
        S.send_home = now + 4
    end
    S.callout = nil
    route_off(GPS_CALLOUT)
    Map.drop(c.blip)
    -- tanik ve magdurlar yoluna gider
    for _, s in ipairs(c.subs) do
        if s.extra and s.result == nil and s.state == "idle" then
            Sub.finish(s, "released")
        end
    end
    schedule_callout()
end

-- raid: yalnizca baskinlar arasindan
local function choose_call(raid: boolean?): (any, any)
    local w, total, sites = {}, 0, {}
    for i, def in ipairs(CALLS) do
        w[i] = if def == S.last_call or (not raid and table.find(S.recent, def) ~= nil) or (raid and def.site == nil) then 0 elseif raid then 1 else (division().weight[def.kind] or 1)
        if def.site ~= nil and w[i] > 0 then
            sites[i] = raid_site(def.site, P.x, P.y, S.last_site)
            w[i] = if sites[i] == nil then 0 else w[i]
        end
        total += w[i]
    end
    local r = math.random() * total
    for i, def in ipairs(CALLS) do
        r -= w[i]
        if r <= 0 and w[i] > 0 then
            return def, sites[i]
        end
    end
    return if raid then nil else CALLS[1], nil
end

-- want: oyuncunun listeden sectigi ihbar
local function offer_callout(raid: boolean?, want: any?): boolean
    local def, site
    if want ~= nil then
        def, site = want, if want.site ~= nil then raid_site(want.site, P.x, P.y, S.last_site) else nil
    else
        def, site = choose_call(raid)
    end
    if def == nil or (want ~= nil and want.site ~= nil and site == nil) then
        return false
    end
    local c: { [string]: any } = { def = def, site = site, text = def.text, state = "offered", since = now, subs = {}, pending = 0 }
    if site ~= nil then
        local guess = nat("PATH::GET_APPROX_HEIGHT_FOR_POINT", "f32,f32->f32", site[2], site[3])
        local z = if type(guess) == "number" then guess else P.z
        local nx, ny, nz, h = road_node(site[2], site[3], z)
        if nx ~= nil and WorldNav.dist2d(nx, ny, site[2], site[3]) < 90 then
            c.x, c.y, c.z, c.h = nx, ny, nz, h
        else
            c.x, c.y, c.z, c.h = site[2], site[3], z, 0
        end
        c.area, c.text = site[1], K.describe(def, site)
        S.last_site = site
    else
        local x, y, z, h = road_point(CFG.callout_near, CFG.callout_far)
        if x == nil then
            x, y, z, h = road_point(90, CFG.callout_near)
        end
        if x == nil then
            S.next_callout = now + 20
            return false
        end
        c.x, c.y, c.z, c.h, c.area = x, y, z, h, area_name(x, y)
    end
    S.last_call, S.callout = def, c
    if site == nil then -- son gelenler bir sure yeniden gelmez
        table.insert(S.recent, def)
    end
    if #S.recent > 12 then
        table.remove(S.recent, 1)
    end
    c.voice = { "Bütün birimler.", def.name .. ".", def.voice or c.text }
    say("Merkez", c.text, nil, { v = c.voice, low = true, quiet = true }) -- yazisi cagri kartinda
    return true
end
-- spoken: istegi oyuncu telsize kendi sesiyle soyledi
local function accept_callout(spoken: boolean?)
    local c = S.callout
    if c == nil or c.state ~= "offered" then
        return
    end
    Hand.radio()
    c.state, c.since = "enroute", now
    c.blip = Map.place(c.x, c.y, c.z)
    route_to(GPS_CALLOUT, c.x, c.y, c.z)
    if spoken then
        say("Merkez", "Anlaşıldı, konum haritanda.")
    else
        say("Sen", callsign() .. ", anlaşıldı. 10-76, yoldayım.", nil, { v = "Anlaşıldı merkez, yoldayım." })
    end
    if c.site ~= nil then
        note("Özel harekat timi seni orada bekliyor", c.def.name, "radio")
    end
end

local HELD = { cuffing = true, cuffed = true, follow = true, boarding = true, in_car = true }

local function drop_callout(text: string, voice: string?)
    local c = S.callout
    if c == nil then
        return
    end
    end_callout()
    for _, s in ipairs(c.subs) do
        if s.result == nil and not HELD[s.state] then
            Sub.finish(s, "released")
        end
    end
    say("Merkez", text, nil, { v = voice })
end

local GOOD = { arrested = true, dead = true, released = true, ticketed = true, hospital = true, down = true }

local function close_callout(c: any, good: boolean)
    end_callout()
    local ends = {}
    for _, s in ipairs(c.subs) do
        table.insert(ends, (if s.extra then "tanik " else "") .. s.state .. "=" .. tostring(s.result))
    end
    vise.log("quetra_fr: cagri kapandi: " .. c.def.name .. ": " .. table.concat(ends, ", "))
    if good then
        bump("callouts")
        log_report("Çağrı kapandı: " .. c.def.name .. ", " .. c.area)
        award(c.def.xp, "Çağrı tamamlandı: " .. c.def.name)
        say("Merkez", "Anlaşıldı, çağrı kapandı. İyi iş çıkardın.")
    else
        note("Çağrı sonuçsuz kapandı: " .. c.def.name)
    end
end

-- Oyuncu cagriyi istedigi an bitirebilir. Yakalanan biri varsa cagri tamamlanmis sayilir.
local function code_four(spoken: boolean?)
    local c = S.callout
    if c == nil then
        return
    end
    Hand.radio()
    if not spoken then
        say("Sen", "Merkez, durum kontrol altında. Kod 4.")
    end
    S.code4_at = nil
    if Unit.lead.dismiss() > 0 then
        note("Destek ekipleri araçlarına dönüyor", "Destek", "radio")
    end
    local good = false
    for _, s in ipairs(c.subs) do
        good = good or (not s.extra and GOOD[s.result] == true)
    end
    if not good then
        drop_callout(callsign() .. " kod 4. Çağrı kapatıldı.", "Anlaşıldı, kod 4. Çağrı kapatıldı.")
        return
    end
    for _, s in ipairs(c.subs) do
        if s.result == nil and not HELD[s.state] then
            Sub.finish(s, "released")
        end
    end
    close_callout(c, true)
end

local function press_accept()
    local c = S.callout
    if c == nil then
        return
    elseif c.state == "offered" then
        accept_callout()
    elseif S.code4_at ~= nil and now - S.code4_at < 4 then
        code_four()
    else
        S.code4_at = now
        note("Bitirmek için " .. CFG.key_accept .. " tuşuna bir daha bas", "Çağrıyı sonlandır?", "warn")
    end
end

local function tick_callout()
    local c = S.callout
    if c == nil then
        if OPT.auto and S.status == "10-8" and now >= S.next_callout and #S.subs == 0 then
            offer_callout()
        end
        return
    end
    local d = WorldNav.dist2d(P.x, P.y, c.x, c.y)
    if c.state == "offered" then
        if now - c.since > 25 then
            drop_callout("Cevap yok, çağrı başka ekibe verildi.")
        end
        return
    elseif c.state == "enroute" then
        if d < 110 then
            c.state, c.since = "active", now
            c.def.spawn(c)
        elseif now - c.since > 600 then
            drop_callout("Çağrı zaman aşımına uğradı.")
        end
        return
    end
    if c.blip ~= nil and (d < 40 or #c.subs > 0) then
        route_off(GPS_CALLOUT)
        Map.drop(c.blip)
        c.blip = nil
    end
    if c.pending > 0 then
        return
    end
    if c.done then
        for _, s in ipairs(c.subs) do
            if s.result == nil and not HELD[s.state] and s.state ~= "hostile" and s.state ~= "fleeing" then
                Sub.finish(s, "released")
            end
        end
        close_callout(c, true)
        return
    end
    if c.site ~= nil then -- binada kalip gorunmeyen son kisiler baskini sonsuza dek acik tutmasin
        local left, held, any = {}, false, false
        for _, s in ipairs(c.subs) do
            any = any or (not s.extra and GOOD[s.result] == true)
            if not s.extra and s.result == nil then
                held = held or HELD[s.state] or s.state == "hands" or s == S.pursuit or dist_to(s.ped) < 12
                table.insert(left, s)
            end
        end
        if #left ~= c.left_n or held then
            c.left_n, c.left_at = #left, now
        elseif any and #left > 0 and now - c.left_at > 100 then
            for _, s in ipairs(left) do
                Sub.finish(s, "lost")
            end
            say("Ekip lideri", "Bina temiz, kalanlar kaçmış.")
        end
    end
    local mains, open, good, one_done = 0, false, false, false
    for _, s in ipairs(c.subs) do
        if not s.extra then
            mains += 1
            if s.result == nil then
                if s.state == "idle" and dist_to(s.ped) > 600 then
                    Sub.finish(s, "lost")
                else
                    open = open or not s.optional
                end
            elseif GOOD[s.result] then
                good, one_done = true, one_done or s.optional == true
            end
        end
    end
    if mains == 0 and #c.subs == 0 then
        drop_callout("Asılsız ihbar, devriyeye devam et.")
        return
    end
    for _, s in ipairs(c.subs) do -- "en az biri yeter" cagrilari
        if s.optional and s.result == nil then
            if one_done and not HELD[s.state] then
                Sub.finish(s, "released")
            else
                open = true
            end
        end
    end
    for _, s in ipairs(c.subs) do -- yaralanan ayaga kalkip teslim olabilir: cagri hemen kapanmaz
        open = open or (s.result == "down" and now - (s.over_at or 0) < 8)
    end
    if mains > 0 and not open then
        close_callout(c, good)
    end
end

-- Devriyede kendiliginden olan seyler: yakinda biri tehlikeli surmeye baslar.
local function tick_ambient()
    if now < S.next_ambient then
        return
    end
    S.next_ambient = now + math.random(100, 220)
    if not OPT.ambient or S.status ~= "10-8" or P.veh == nil or #S.subs > 0 or S.callout ~= nil then
        return
    end
    for _, v in ipairs(vehicles_around()) do
        local drv = if v ~= P.veh then seat_ped(v, -1) else nil
        if drv ~= nil and not is_ours(drv) and speed(v) > 3 then
            S.hints[drv] = { valid = { reckless = true, speed = true } }
            Task.drive(drv, v, 30.0, DRIVE_WILD)
            Map.hint(drv, 90)
            say("Telsiz", "Yakınındaki bir araç tehlikeli sürüyor. Haritada sarı işaretli.")
            return
        end
    end
end

-- Durdurma tusu --------------------------------------------------------------------------------------------------

local function stop_vehicle(veh: any, drv: any, clocked: number?)
    local s = Sub.find(drv)
    if s ~= nil then
        if s.state == "idle" then
            Sub.set(s, "pulling")
        elseif s.state == "fleeing" then
            say("Sen", "Polis! Aracı hemen durdur!")
        end
        return
    end
    local kmh = math.max(speed(veh) * 3.6, clocked or 0)
    s = Sub.new(drv, "pulling", { veh = veh })
    if kmh > CFG.speed_limit then
        s.speeding = math.floor(kmh)
        s.valid.speed = true
    end
    say("Sen", pick(D.SAY.stop))
end

local function press_stop()
    if P.veh ~= nil then
        local veh, drv = vehicle_ahead(38, 0.86)
        if veh ~= nil then
            stop_vehicle(veh, drv)
        else
            note("Önünde durdurulacak araç yok")
        end
        return
    end
    local fast, fast_drv, kmh = Unit.scene.clocked()
    if fast ~= nil and Sub.find(fast_drv) == nil then -- el radarina takilan
        Motion.play(P.ped, Motion.HALT, 2.4)
        stop_vehicle(fast, fast_drv, kmh)
        return
    end
    -- once zaten ilgilendigimiz biri
    local near, near_d = nil, 30
    for _, s in ipairs(S.subs) do
        local d = dist_to(s.ped)
        if d < near_d and not s.extra and (s.state == "idle" or s.state == "fleeing" or s.state == "hostile") and vehicle_of(s.ped) == nil then
            near, near_d = s, d
        end
    end
    if near ~= nil then
        local aimed = aiming_at(near.ped)
        if now >= (near.shout or 0) then
            Hand.shout()
            if not aimed then
                Motion.play(P.ped, Motion.HALT, 2.4)
            end
        end
        local p = if near.state == "idle" then 0.9
            elseif near.state == "fleeing" then (if near_d < 4 then 0.7 elseif aimed then 0.35 else 0.08)
            else (if aimed then 0.2 else 0.05)
        if now >= (near.shout or 0) then
            near.shout = now + 1.5 -- tusa art arda basmak sansi artirmasin
            if chance(p) then
                Sub.surrender(near)
            elseif near.grudge and near.state == "fleeing" and chance(0.5) then
                Sub.hostile(near)
            elseif near.state == "idle" then
                Sub.flee(near)
            end
        end
        return
    end
    local ped = ped_ahead()
    if ped ~= nil then
        if Sub.find(ped) == nil then -- silah dogrultulmadiysa yalnizca durup bekler; ikinci basista eller yukari
            local s = Sub.new(ped, if aiming_at(ped) then "hands" else "talk")
            say("Sen", "Polis, bir dakika bekler misin?")
            if s.id.wanted ~= nil and chance(0.4 * LEVEL[OPT.level][2]) then
                Sub.flee(s)
            end
        elseif Sub.find(ped).state == "talk" then
            say("Sen", "Ellerini kaldır, görebileceğim yerde dursun.")
            Sub.surrender(Sub.find(ped))
        end
        return
    end
    local veh, drv = vehicle_ahead(16, 0.7)
    if veh ~= nil then
        stop_vehicle(veh, drv)
    else
        note("Durdurulacak kimse yok. Birine yaklaş ya da nişan al.")
    end
end

-- Suphelilere uygulanan islemler ------------------------------------------------------------------------------------

local Act = {}

function Act.papers(s: any)
    s.seen.papers = true
    local id = s.id
    Motion.card.show(s)
    say("Sen", "Kimliğini görebilir miyim?")
    say(id.name, pick(D.SAY.papers), nil, { ped = s.ped })
    Unit.licence.show(id, nat("PED::IS_PED_MALE", "h->b", s.ped) ~= false)
    if s.veh ~= nil and (id.licence == "askıda" or id.licence == "yok") then
        Sub.offence(s, "ehliyetsiz araç kullanma", id.licence == "askıda")
    end
end

-- spoken: soruyu oyuncu telsize kendi sesiyle sordu
function Act.check_person(s: any, spoken: boolean?, quiet: boolean?)
    s.seen.person = true
    if quiet then -- tabletten: telsizsiz
        if s.id.wanted ~= nil then
            Sub.offence(s, "aranıyor: " .. s.id.wanted, true)
        end
        return
    end
    Hand.radio()
    if not spoken then
        say("Sen", "Merkez, bir kişi sorgusu istiyorum.")
    end
    local id = s.id
    local first, last = string.match(id.name, "^(%S+) (.+)$")
    if id.wanted ~= nil then
        Sub.offence(s, "aranıyor: " .. id.wanted, true)
        say("Merkez", "Dikkat! " .. id.name .. " aranıyor. Suç: " .. id.wanted .. ".", 6, { v = { "Dikkat!", first, last, "Bu kişi aranıyor. Suçu:", id.wanted } })
    elseif id.priors > 0 then
        say("Merkez", string.format("%s: aktif arama yok, %d eski sabıka kaydı var.", id.name, id.priors), 5,
            { v = { first, last, "Aktif arama yok, eski sabıka kaydı var." } })
    else
        say("Merkez", id.name .. " temiz, kayıt yok.", 4, { v = { first, last, "Temiz, kayıt yok." } })
    end
end

-- Plakayi harf harf okuyan parcalar.
function Act.spell(before: string?, plate: string, after: { string }): { string }
    local v = if before ~= nil then { before } else {}
    for ch in string.gmatch(plate, "%w") do
        table.insert(v, ch)
    end
    for _, a in ipairs(after) do
        table.insert(v, a)
    end
    return v
end
function Act.tell_plate(r: any)
    if r.stolen then
        say("Merkez", "Dikkat! " .. r.plate .. " plakalı araç ÇALINTI. Sahibi " .. r.owner .. ".", 6, { v = Act.spell("Dikkat!", r.plate, { "Bu araç çalıntı." }) })
    elseif r.bolo ~= nil then
        say("Merkez", "Dikkat! " .. r.plate .. " arananlar listesinde. Suç: " .. r.bolo .. ".", 6,
            { v = Act.spell("Dikkat!", r.plate, { "Bu araç arananlar listesinde. Suçu:", r.bolo }) })
    else
        say("Merkez", string.format("%s: sahibi %s, ruhsat %s, sigorta %s.", r.plate, r.owner, r.registration, r.insurance), 6, { v = Act.spell(nil, r.plate, {
            if r.registration == "geçerli" then "Ruhsatı geçerli." else "Ruhsat süresi dolmuş.", if r.insurance == "var" then "Sigortası var." else "Sigortası yok.",
        }) })
    end
end

function Act.check_plate(s: any, spoken: boolean?, quiet: boolean?)
    s.seen.plate = true
    if not quiet then
        Hand.radio()
    end
    if not spoken and not quiet then
        say("Sen", "Merkez, bir plaka sorgusu istiyorum.")
    end
    local r = s.car
    if r.stolen then
        Sub.offence(s, "çalıntı araç", true)
    elseif r.bolo ~= nil then
        Sub.offence(s, "arama kararı: " .. r.bolo, true)
    end
    if not quiet then
        Act.tell_plate(r)
    end
end

function Act.breath(s: any)
    if s.blowing then
        return
    end
    s.blowing = true
    say("Sen", "Cihaza üfle, dur diyene kadar devam et.")
    Act.busy(3.6, s.ped, function()
        s.blowing, s.seen.breath = nil, true
        local a = s.id.alcohol
        note(string.format("Sonuç: %.2f promil", a), "Alkol testi")
        if a > 0.5 and (s.veh ~= nil or a > 1.5) then
            s.seen.breath_bad = true
            Sub.offence(s, if s.veh ~= nil then "alkollü araç kullanma" else "aşırı alkol", true)
        end
    end, Motion.BREATH)
end

function Act.drug_test(s: any)
    s.seen.drug = true
    say("Sen", "Ağzını aç, hızlı bir test yapacağım.")
    if s.id.drugs then
        s.seen.breath_bad = true
        Sub.offence(s, if s.veh ~= nil then "uyuşturucu etkisinde sürüş" else "uyuşturucu kullanımı", true)
        note("Sonuç: POZİTİF", "Uyuşturucu testi")
    else
        note("Sonuç: negatif", "Uyuşturucu testi")
    end
end

function Act.balance_test(s: any)
    s.seen.balance = true
    say("Sen", "Çizginin üstünde dokuz adım yürü.")
    local bad = s.id.alcohol > 0.5 or s.id.drugs
    if bad then
        s.cause = true
        note("Dengesini kaybetti, komutları karıştırdı. Test yapmak için gerekçen var.", "Denge testi")
    else
        note("Düz çizgide sorunsuz yürüdü.", "Denge testi")
    end
end

local ASK = {
    { "from", "Nereden geliyorsun?", function(s) return if s.id.nervous then D.SAY.from_bad else D.SAY.from_ok end },
    { "drink", "Alkol aldın mı?", function(s) return if s.id.alcohol > 0.1 then D.SAY.drink_bad else D.SAY.drink_ok end },
    { "hide", "Üstünde yasadışı bir şey var mı?", function(s)
        return if s.id.illegal ~= nil or (s.car ~= nil and s.car.illegal ~= nil) then D.SAY.hide_bad else D.SAY.hide_ok
    end },
}

function Act.ask(s: any, q: any)
    s.seen[q[1]] = true
    say("Sen", q[2])
    say(s.id.name, pick(q[3](s)), nil, { ped = s.ped })
    if q[1] == "drink" and s.id.alcohol > 0.5 then
        s.cause = true
    end
end

function Act.consent(s: any)
    s.seen.consent = true
    local hiding = s.car.illegal ~= nil or s.id.illegal ~= nil
    s.consent = chance(if hiding then 0.3 else 0.85)
    say("Sen", "Aracını arayabilir miyim?")
    say(s.id.name, pick(if s.consent then D.SAY.consent_yes else D.SAY.consent_no), nil, { ped = s.ped })
end

-- Once hareket oynar, sonuc bitince gorunur. gesture: Motion listesi.
function Act.busy(secs: number, face: any, fn: (() -> ())?, gesture: any)
    local writing = gesture == Motion.TICKET and Unit.tablet.held ~= nil -- ceza tabletten: durusu bozulmaz
    if not writing then
        Unit.tablet.put_away()
    end
    if P.veh == nil and not writing then
        if face ~= nil and exists(face) then
            Motion.face(P.ped, face)
        end
        Motion.after(0.5, function()
            if P.ped ~= nil then
                Motion.play(P.ped, gesture, secs - 0.4)
            end
        end)
    end
    if fn ~= nil then
        Motion.after(secs, fn)
    end
end

function Act.search(s: any)
    s.seen.search = true
    say("Sen", "Üstünü arayacağım, kıpırdama.")
    local found = table.concat(s.id.items, ", ")
    if s.id.illegal ~= nil then
        s.seen.found, s.cause = true, true
        Sub.offence(s, s.id.illegal, true)
    end
    Act.busy(4.2, s.ped, function()
        if s.id.illegal ~= nil then
            note(found .. " ve " .. TT(s.id.illegal), "Üst araması")
        else
            note("Bulunan: " .. found .. ". Suç unsuru yok.", "Üst araması")
        end
    end, Motion.SEARCH)
end

-- Riza, gerekce ya da tutuklama olmadan yapilan arama davayi zayiflatir.
function Act.search_car(s: any)
    s.seen.search_car = true
    say("Sen", "Aracını arıyorum, burada bekle.")
    local legal = s.consent or s.cause or s.ran or HELD[s.state] or #Sub.charges(s) > 0
    if s.car.illegal ~= nil then
        s.tainted = not legal
        s.seen.found = true
        Sub.offence(s, "araçta " .. s.car.illegal, true)
    end
    Act.busy(4, s.veh, function()
        if s.car.illegal ~= nil then
            note(s.car.item .. " ve " .. TT(s.car.illegal), "Araç araması")
        else
            note("Bulunan: " .. s.car.item .. ". Suç unsuru yok.", "Araç araması")
        end
        if not legal then
            note("İzinsiz ve gerekçesiz arama: mahkemede sorun olabilir")
        end
    end, Motion.CAR)
end

function Act.talk(s: any)
    s.said += 1
    if s.said > 1 then
        say("Sen", "Başka ne söyleyebilirsin?")
    elseif s.extra then
        say("Sen", "Sakin ol ve anlat, ne oldu?")
    else
        say("Sen", "Neler oluyor burada?")
    end
    say(if s.seen.papers or s.role == nil then s.id.name else s.role, s.talk[s.said], nil, { ped = s.ped })
    if s.said >= #s.talk then
        s.talked, s.seen.talked_all = true, true
        if s.on_talk ~= nil then
            s.on_talk(s)
        end
        local c = S.callout
        if s.extra and c ~= nil then -- tanik ifadesi dosyayi guclendirir
            for _, o in ipairs(c.subs) do
                o.seen.talked_all = true
            end
        end
    end
end

function Act.warn(s: any)
    bump("warnings")
    say("Sen", "Bu seferlik uyarıyorum. Dikkatli ol.")
    Sub.finish(s, "released")
    if Sub.guilty(s) and not s.extra then
        log_report("Uyarıyla bırakıldı: " .. s.id.name)
        note("Bıraktığın kişinin bir suçu vardı...")
    else
        award(5, "Uyarı verildi")
    end
end

-- Ceza kalemi gercekten dogru mu?
local function cite_valid(s: any, key: string): boolean
    if key == "licence" then
        return s.car ~= nil and s.id.licence ~= "geçerli"
    elseif key == "registration" then
        return s.car ~= nil and s.car.registration ~= "geçerli"
    elseif key == "insurance" then
        return s.car ~= nil and s.car.insurance ~= "var"
    end
    return s.valid[key] == true
end

-- Oyuncunun simdiye kadar gordugu kanit.
local function cite_hint(s: any, key: string): string?
    if key == "speed" then
        return if s.speeding ~= nil then s.speeding .. " km/s" else nil
    elseif key == "licence" then
        return if s.seen.papers and cite_valid(s, key) then s.id.licence else nil
    elseif key == "registration" or key == "insurance" then
        return if s.seen.plate and cite_valid(s, key) then "tespit edildi" else nil
    end
    return if s.valid[key] then "görüldü" else nil
end

function Act.ticket(s: any)
    local right, wrong, total, names = 0, 0, 0, {}
    for _, c in ipairs(D.CITES) do
        if s.cites[c[1]] then
            table.insert(names, c[2])
            if cite_valid(s, c[1]) then
                right += 1
                total += c[3]
            else
                wrong += 1
            end
        end
    end
    if #names == 0 then
        note("Önce en az bir ceza kalemi işaretle")
        return
    elseif s.writing then
        return
    end
    s.writing = true
    Act.busy(4, s.ped, function()
        s.writing = nil
        if s.result ~= nil or s.state == "fleeing" or s.state == "hostile" or HELD[s.state] then -- bu arada kelepcelendiyse gozalti surer
            return
        end
        say("Sen", "Ceza makbuzun burada. İyi günler.")
        Sub.finish(s, "ticketed")
        if right > 0 then
            bump("tickets")
            log_report(string.format("Ceza: %s, $%d (%s)", s.id.name, total, table.concat(names, ", ")))
            award(8 + 6 * right, string.format("Ceza kesildi, $%d", total))
        end
        if wrong > 0 then
            award(-7 * wrong, wrong .. " kalem dayanaksız, itiraz kabul edildi")
        end
    end, Motion.TICKET)
end

function Act.uncuff(s: any)
    say("Sen", "Kelepçeni çözüyorum, gidebilirsin.")
    Act.busy(2.6, s.ped, function()
        if s.result == nil and (s.state == "cuffed" or s.state == "follow") then
            Sub.finish(s, "released")
            note(s.id.name .. " serbest bırakıldı")
        end
    end, Motion.CUFF)
end

function Act.board(s: any)
    local ride = P.veh or P.last_veh
    if not exists(ride) or dist_to(ride) > 14 then
        ride = S.patrol
    end
    if not exists(ride) or dist_to(ride) > 14 then
        note("Devriye aracın yakında değil. Aracı yaklaştır ya da nakil çağır.")
        return
    end
    for _, seat in ipairs(if #Partner.list() > 0 then { 2, 1 } else { 2, 1, 0 }) do
        if nat(NATIVE_SEAT_FREE, "h,i32->b", ride, seat) == true then
            say("Sen", "Araca bin.")
            s.ride, s.seat, s.pickup, s.by_unit = ride, seat, nil, nil
            Sub.set(s, "boarding")
            return
        end
    end
    local freed = Partner.make_room(ride) -- arkadaki ortak inip yer acar
    if freed == nil then
        note("Araçta boş koltuk yok")
        return
    end
    note("Ortağın yer açmak için iniyor")
    Motion.after(2.2, function()
        if s.result == nil and s.pickup == nil and (s.state == "cuffed" or s.state == "follow") and exists(ride) then
            s.ride, s.seat, s.by_unit = ride, freed, nil
            Sub.set(s, "boarding")
        end
    end)
end

-- 3.3.0: ek islemler, K-9 ve olay yeri
Act.more = require("vd_acts")({
    S = S, P = P, Sub = Sub, Act = Act, Motion = Motion, Task = Task, D = D, say = say, note = note, chance = chance, pick = pick, row = row,
    vehicle_of = vehicle_of, radio = Hand.radio, nerve = function() return LEVEL[OPT.level][2] end,
    cloned = function(rec)
        if rec.cloned == nil then
            rec.cloned = not rec.stolen and chance(0.04)
        end
        return rec.cloned
    end,
    court = function(s, charges)
        local text = table.concat(charges, ", ")
        bump("tickets")
        table.insert(cases, { n = s.id.name, c = text, p = math.clamp(0.45 + (if s.seen.found or s.seen.breath_bad then 0.2 else 0) + (if s.seen.talked_all then 0.1 else 0)
            - (if s.tainted then 0.35 else 0), 0.05, 0.9), at = stats.seconds + math.random(180, 480) })
        store("dava", cases)
        log_report("Mahkeme celbi: " .. s.id.name .. " (" .. text .. ")")
        award(18, s.id.name .. " mahkemeye çağrıldı")
        if s.id.wanted ~= nil then
            note("Bıraktığın kişinin bir suçu vardı...")
        end
    end,
})
S.case_weight = Act.more.weight
S.k9 = require("vd_k9")({
    nat = nat, S = S, P = P, D = D, Sub = Sub, Task = Task, Motion = Motion, say = say, note = note, chance = chance, spawn = spawn_ped, ready = ready,
    exists = exists, alive = alive, vehicle_of = vehicle_of, gap = gap, dist_to = dist_to, now = function() return now end,
    send_off = Partner.send_off, arm = function(ped) NpcDirector.give_loadout(ped, NpcDirector.LOADOUTS.POLICE_OFFICER) end,
    release = function(ped) cast:release(ped) end,
})
Unit.scene = require("vd_scene")({
    nat = nat, exists = exists, alive = alive, dead = dead, pos = pos, speed = speed, P = P, S = S, Task = Task, Props = Props, Motion = Motion, UI = UI, Hud = Hud, T = T, Map = Map,
    Attach = require("vd_attach")({ nat = nat, pos = pos }), empty_hands = Unit.gear.empty_hands,
    say = say, note = note, chance = chance, row = row, page_row = page_row, now = function() return now end, NORMAL = DRIVE_NORMAL, limit = CFG.speed_limit,
    key_stop = CFG.key_stop, vehicle_of = vehicle_of, vehicles_around = vehicles_around, vehicle_ahead = vehicle_ahead, seat_ped = seat_ped, dist_to = dist_to,
    is_ours = is_ours, is_cop = Partner.is_cop, subject = Sub.find, ground_at = ground_at, everyone = Unit.everyone, state = Unit.state, health = Unit.health,
    identity = identity, car_record = car_record, tell_plate = Act.tell_plate, busy = Act.busy, radio = Hand.radio, k9 = S.k9, report = log_report, award = award,
    tow = function(v) Radio.tow(v) end, panic = function() Unit.scene.call_panic() end,
    key_of = function(k) return if OPT[k] == "-" then "kapalı" else OPT[k] end,
    cam = function() return S.duty and OPT.cam end,
    cam_text = function() return Unit.cam.stamp() end,
    unit_car = function(v)
        for _, u in ipairs(S.units) do
            if u.veh == v then
                return true
            end
        end
        return S.loose[v] ~= nil
    end,
    -- saglik ekibinin isi ya da hala tehlikeli olan biri
    with_medics = function(ped)
        for _, u in ipairs(S.units) do
            if u.patient == ped or (u.role == "medic" and u.goal_ent == ped and u.stage ~= nil and u.stage ~= "drive") then
                return true
            end
        end
        local s = Sub.find(ped)
        return s ~= nil and (s.state == "hostile" or s.state == "fleeing")
    end,
    heal = function(ped, was_dead)
        Unit.medic.aid(ped, if was_dead then 0.6 else 1)
        local b = Sub.fallen.of(ped)
        if b ~= nil then -- yarali supheli: kalkinca teslim olur, kelepcelenebilir
            Sub.fallen.rise(b)
            return
        end
        if is_ours(ped) or Sub.find(ped) ~= nil then
            return
        elseif not was_dead then
            Task.block(ped, false)
            Task.wander(ped)
            return
        end
        claim(ped)
        Task.block(ped, true)
        Task.stand(ped, 70000)
        for _, b in ipairs(S.bodies) do
            if b.ped == ped then
                b.saved, b.since = true, now
                return
            end
        end
        table.insert(S.bodies, { ped = ped, since = now, saved = true })
    end,
    ticketed = function(r)
        bump("tickets")
        log_report("Park cezası: " .. r.plate .. ", $60")
        award(5, "Park cezası yazıldı")
    end,
})
Unit.licence = require("vd_licence")({ UI = UI, Hud = Hud, T = T, DIR = "quetra_fr_resim/" })
Unit.cam = require("vd_cam")({
    nat = nat, pos = pos, P = P, Props = Props, exists = exists, Attach = require("vd_attach")({ nat = nat, pos = pos }), now = function() return now end, click = Voice.click,
    badge = function()
        if OPT.badge == 0 then -- cihaz numarasi kariyer boyunca ayni kalir
            OPT.badge = math.random(1, 9000)
            store("ayar", OPT)
        end
        return OPT.badge
    end,
    thick = function() -- celik yelekli takimlarda gogus daha onde
        local u = Outfit.find(OPT.uniform)
        return u ~= nil and u.swat == true
    end,
})
function Unit.scene.call_panic()
    say("Sen", "Acil yardım! Memur yardım istiyor!", nil, { now = true })
    Hand.radio()
    Radio.panic()
end
Hud.extra = function()
    Radar.draw()
    Unit.scene.draw()
end

-- Plaka okuyucu -----------------------------------------------------------------------------------------------------------

local function scan_traffic(dt: number)
    if P.veh == nil then
        Radar.reset()
        Radar.behind = nil
        return
    end
    Radar.model, Radar.plate_on = OPT.radar, OPT.alpr
    local v, drv = vehicle_ahead(60, 0.93)
    Radar.odd = not Radar.odd -- arkasi iki turda bir taranir, hizi her tur okunur
    if not Radar.wants_rear() then
        Radar.behind = nil
    elseif Radar.odd or not exists(Radar.behind) then
        Radar.behind = vehicle_ahead(60, 0.93, -1)
    end
    local rear = Radar.behind
    Radar.read(speed(P.veh) * 3.6, v, if v ~= nil then speed(v) * 3.6 else nil, rear, if rear ~= nil then speed(rear) * 3.6 else nil, dt)
    if v == nil or not OPT.alpr then
        return
    end
    local fresh = S.car_ids[v] == nil
    local id = identity(drv)
    local rec = car_record(v, id.name)
    if fresh and now < (S.next_hit or 0) then -- isabetler arka arkaya gelmesin
        rec.owner = if rec.stolen then id.name else rec.owner
        rec.stolen, rec.bolo, rec.flagged = false, nil, false
    end
    local hit = if rec.stolen then "ÇALINTI" elseif rec.bolo ~= nil then "ARANIYOR" elseif rec.flagged and id.wanted ~= nil and rec.owner == id.name then "SAHİBİ ARANIYOR" else nil
    local extra = hit or (if rec.registration ~= "geçerli" then "ruhsat dolmuş" else nil)
    Radar.plate, Radar.hot = TT(rec.plate .. (if extra ~= nil then "  " .. extra else "")), hit ~= nil
    if fresh and hit ~= nil and Sub.find(drv) == nil then
        S.next_hit = now + math.random(300, 540)
        bump("alpr")
        check_medals()
        Map.hint(drv, 90)
        say("Plaka okuyucu", "İsabet! " .. rec.plate .. ": " .. hit .. ". Durdurmak için " .. CFG.key_stop .. ".", 5, { v = Act.spell("Plaka isabeti.", rec.plate, {
            if rec.stolen then "Bu araç çalıntı." elseif rec.bolo ~= nil then "Bu araç aranıyor." else "Aracın sahibi aranıyor.",
        }) })
    end
end

-- Mahkeme --------------------------------------------------------------------------------------------------------------------

local SENTENCES = { "18 ay hapis", "3 yıl hapis", "5 yıl hapis", "6 ay hapis ve para cezası", "2 yıl denetimli serbestlik" }

local function tick_court()
    for i = #cases, 1, -1 do
        local c = cases[i]
        if c.r == nil and stats.seconds >= c.at then
            if chance(c.p) then
                c.r = "SUÇLU: " .. pick(SENTENCES)
                bump("convictions")
                award(15, c.n .. " suçlu bulundu")
            else
                c.r = "Beraat: delil yetersiz"
                note(c.n .. " beraat etti, delil yetersiz bulundu", "Mahkeme")
            end
            log_report("Mahkeme: " .. c.n .. ", " .. c.r)
            store("dava", cases)
        end
    end
    while #cases > 25 do
        table.remove(cases, 1)
    end
end

-- Mesai ------------------------------------------------------------------------------------------------------------------

local function police_mode(on: boolean)
    nat("PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", P.ped, on)
    Partner.peace(on)
    nat("PLAYER::SET_MAX_WANTED_LEVEL", "i32->", if on then 0 else 6)
    if on then
        nat("PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", P.ped)
    end
end

local function clear_scene()
    S.epoch += 1
    Voice.cut(true)
    if S.end_chat ~= nil then
        S.end_chat()
    end
    Map.unhint(nil)
    end_callout()
    clear_station()
    while #S.subs > 0 do
        Sub.finish(S.subs[#S.subs], "released")
    end
    while #S.units > 0 do
        Unit.drop(S.units[#S.units])
    end
    Sub.tick_going(true)
    for _, l in ipairs(S.leaving) do
        cast:release(l.ped)
        Partner.send_off(l.officer)
    end
    for _, list in ipairs({ S.officers, S.homebound }) do
        for _, o in ipairs(list) do
            let_go(o.ped, nil, true)
        end
    end
    for _, b in ipairs(S.bodies) do
        cast:release(b.ped)
    end
    for _, v in ipairs(S.impound) do
        release_vehicle(v.veh)
    end
    for _, c in ipairs(S.cars) do
        drop_model(c)
    end
    for veh in pairs(S.loose) do
        release_vehicle(veh)
    end
    S.officers, S.leaving, S.homebound, S.cars, S.bodies, S.impound, S.loose = {}, {}, {}, {}, {}, {}, {}
    S.pursuit, S.air_until, S.partner_wait, S.send_home = nil, nil, nil, nil
    Traps.clear()
    S.k9.clear()
    Unit.scene.clear()
    Unit.lead.marks(true)
    Unit.licence.hide()
    Unit.tablet.clear()
    Unit.cam.clear()
    Motion.clear()
    Hand.clear()
    Radar.reset()
    cast:cleanup("release")
end

local function go_on_duty()
    if S.duty then
        return
    end
    S.duty, S.status, S.ready = true, "10-8", {}
    S.next_hit = now + 120 -- plaka okuyucunun ilk isabeti
    S.shift = { since = now, xp = 0 }
    police_mode(true)
    fill_bolos()
    local last = Outfit.find(OPT.uniform)
    if OPT.autowear and last ~= nil and Outfit.wearing == nil and Outfit.job == nil then
        Outfit.wear(last)
    end
    S.next_callout, S.next_ambient = now + 35, now + 60
    log_report("Mesai başladı: " .. dept().short .. " " .. callsign())
    note(string.format("%s, %s. %s menü, %s durdur, %s iki kez: konuş.", rank(), callsign(), CFG.key_menu, CFG.key_stop, CFG.key_talk), dept().name)
    note(CFG.key_menu .. " tuşunu basılı tut: tekerlek menü")
    Unit.wheel.pictures() -- ilk acilista takilmasin
    Unit.tablet.pictures()
    Motion.load(Motion.TABLET)
    Hud.pictures()
    say("Sen", "Merkez, göreve başlıyorum.")
    say("Merkez", callsign() .. ", anlaşıldı. İyi görevler.", nil, { v = "Anlaşıldı. İyi görevler." })
end

local function go_off_duty()
    if not S.duty then
        return
    end
    clear_scene()
    S.duty = false
    police_mode(false)
    release_vehicle(S.patrol)
    S.patrol = nil
    local sh = S.shift
    S.shift = nil
    bump("shifts")
    store("kariyer", stats)
    local mins = (now - sh.since) / 60
    local text = string.format("%d dk, %d çağrı, %d tutuklama, %d ceza, %+d puan", mins, sh.callouts or 0, sh.arrests or 0, sh.tickets or 0, sh.xp)
    if CFG.pay then
        local pay = math.floor(math.min(mins, 120) * 12 + math.max(0, sh.xp) * 4)
        if pay > 0 then
            local paid = nat("VISE::_BANK_CREDIT", "i64->i64", pay)
            if type(paid) == "number" and paid > 0 then
                text ..= string.format(", maaş $%d", paid)
            end
        end
    end
    log_report("Mesai bitti: " .. text)
    note(text, "Mesai bitti")
    say("Sen", "Merkez, mesaim bitti.")
    say("Merkez", "Anlaşıldı. İyi dinlenmeler.")
end

-- Ekip bilgisayari ---------------------------------------------------------------------------------------------------------

local function open_computer()
    Unit.tablet.open()
end

-- Menu ---------------------------------------------------------------------------------------------------------------------

-- Satirlar row() ile yapilir; keep = true ise secince menu acik kalir (soru-cevap, ayar).
local ROWS_SHOWN = 9

local function ticket_page(): (string, { any })
    local s, rows = Menu.subject, {}
    for _, c in ipairs(D.CITES) do
        local hint = cite_hint(s, c[1])
        table.insert(rows, row((if s.cites[c[1]] then "[x] " else "[  ] ") .. c[2], function()
            s.cites[c[1]] = not s.cites[c[1]]
        end, (if hint ~= nil then hint .. "  " else "") .. "$" .. c[3], true))
    end
    table.insert(rows, row("Cezayı kes", function() Act.ticket(s) end))
    return "Ceza yaz", rows
end

local function subject_page(): (string, { any })
    local s = Menu.subject
    local rows: { any } = {}
    local function add(label: string, fn: (() -> ())?, value: any, keep: boolean?)
        table.insert(rows, row(label, fn, value, keep))
    end
    local function test(label: string, key: string, fn: (any) -> (), value: any)
        add(label, function() fn(s) end, if s.seen[key] then value or "tamam" else nil, true)
    end
    if s == nil or s.result ~= nil then
        return "Kişi", { row("Bu kişiyle işin bitti", function() end) }
    end
    local title = if s.seen.papers then s.id.name else (s.role or "Şüpheli")
    local st = s.state
    if s.talk ~= nil and s.said < #s.talk and st ~= "fleeing" and st ~= "hostile" then
        add("Konuş", function() Act.talk(s) end, string.format("%d/%d", s.said, #s.talk), true)
    end
    if s.options ~= nil and st ~= "fleeing" and st ~= "hostile" and not HELD[st] then
        for _, o in ipairs(s.options(s)) do
            add(o[1], o[2])
        end
    end
    local on_foot, by_car = st == "hands" or st == "talk", st == "stopped" or st == "passenger"
    local calm = by_car or on_foot or (st == "idle" and vehicle_of(s.ped) == nil)
    if calm then
        test("Kimlik iste", "papers", Act.papers)
        if s.seen.papers then
            test("Kişiyi merkeze sor", "person", Act.check_person, if s.id.wanted ~= nil then "ARANIYOR" else "temiz")
        end
        if s.car ~= nil then
            add("Plakayı sorgula", function() Act.check_plate(s) end, s.car.plate, true)
        end
        if not s.extra or s.rider ~= nil then
            table.insert(rows, page_row("Soru sor", function()
                local q = {}
                for _, a in ipairs(ASK) do
                    table.insert(q, row(a[2], function() Act.ask(s, a) end, if s.seen[a[1]] then "soruldu" else nil, true))
                end
                if s.car ~= nil then
                    table.insert(q, row("Aracını arayabilir miyim?", function()
                        if s.seen.consent then
                            say(s.id.name, "Cevabımı verdim.", nil, { ped = s.ped })
                        else
                            Act.consent(s)
                        end
                    end, if s.seen.consent then (if s.consent then "izin var" else "izin yok") else nil, true))
                end
                table.insert(q, 4, row("Silah ruhsatın var mı?", function() Act.more.permit(s) end, if s.seen.permit then "soruldu" else nil, true))
                return "Soru sor", q
            end))
            table.insert(rows, page_row("Testler", function()
                return "Testler", {
                    row("Alkolmetre", function() Act.breath(s) end, if s.seen.breath then string.format("%.2f", s.id.alcohol) else nil, true),
                    row("Uyuşturucu testi", function() Act.drug_test(s) end, if s.seen.drug then (if s.id.drugs then "POZİTİF" else "negatif") else nil, true),
                    row("Denge testi", function() Act.balance_test(s) end, if s.seen.balance then "yapıldı" else nil, true),
                }
            end))
        end
    end
    if calm and not on_foot and not by_car and not s.extra then
        add("Ellerini kaldırt", press_stop, CFG.key_stop)
    elseif st == "talk" then
        add("Ellerini kaldırt", function()
            say("Sen", "Ellerini kaldır, görebileceğim yerde dursun.")
            Sub.surrender(s)
        end, CFG.key_stop)
    end
    if by_car then
        add("Araçtan indir", function()
            say("Sen", "Araçtan in, ellerini göreyim.")
            Sub.order_out(s)
        end)
        if st == "stopped" then
            add("Aracıyla beni takip etsin", function()
                say("Sen", "Beni takip et.")
                Sub.set(s, "convoy")
            end)
        end
    end
    if by_car and s.car ~= nil then
        table.insert(rows, page_row("Araç kontrolü", Act.more.car_page(s)))
    end
    if on_foot or HELD[st] and st ~= "in_car" then
        test("Üstünü ara", "search", Act.search)
        if s.seen.search == nil then
            test("Silah yoklaması yap", "frisk", Act.more.frisk)
        end
    end
    if HELD[st] and st ~= "cuffing" then
        test("Haklarını oku", "rights", Act.more.rights, "okundu")
        test("Sorguya çek", "confess", Act.more.interrogate, "itiraf etti")
    end
    if S.k9.active() then
        if on_foot or st == "cuffed" or st == "follow" then
            test("Köpek kişiyi koklasın", "k9", S.k9.sniff_person)
        end
        if s.car ~= nil and exists(s.veh) then
            test("Köpek aracı koklasın", "k9_car", function() S.k9.sniff_car(s.veh, s.car, s) end)
        end
    end
    if s.car ~= nil and (on_foot or st == "cuffed" or st == "follow") then
        test("Aracı ara", "search_car", Act.search_car)
    end
    if (on_foot or by_car) and not s.extra then
        table.insert(rows, page_row("Ceza yaz", ticket_page))
        add("Mahkeme celbi yaz", function() Act.more.summons(s) end)
    end
    if on_foot or by_car then
        add(if s.extra then "Gönder" else "Uyar ve gönder", function()
            if s.extra then
                say("Sen", "Teşekkürler, gidebilirsin.")
                Sub.finish(s, "released")
            else
                Act.warn(s)
            end
        end)
    end
    if on_foot then
        add("Kelepçele", function()
            s.extra = nil -- artik gozalti islemi var
            Sub.cuff(s)
        end)
    elseif st == "cuffed" or st == "follow" then
        if st == "cuffed" then
            add("Beni takip et", function()
                say("Sen", "Beni takip et.")
                Sub.set(s, "follow")
            end)
        else
            add("Burada bekle", function()
                say("Sen", "Burada bekle.")
                Task.clear(s.ped)
                Sub.set(s, "cuffed")
            end)
        end
        add("Devriye aracına bindir", function() Act.board(s) end)
        if s.pickup == nil then
            add("Nakil aracı çağır", function()
                say("Sen", "Merkez, nakil aracı istiyorum.")
                Radio.transport(s)
                Hand.radio()
            end)
        else
            add("Nakil aracı yolda")
        end
        add("Kelepçeyi çöz ve bırak", function() Act.uncuff(s) end)
    elseif st == "in_car" then
        add("Karakola rota çiz", route_station)
        add("Araçtan indir", function()
            say("Sen", "Araçtan in.")
            Task.leave_car(s.ped)
        end)
    elseif st == "convoy" then
        add("Burada dursun", function()
            say("Sen", "Burada dur.")
            Sub.set(s, "stopped")
        end)
    elseif st == "fleeing" or st == "hostile" then
        add("Teslim olmasını söyle", press_stop, "nişan + " .. CFG.key_talk)
    end
    if S.callout ~= nil and S.callout.state == "active" then
        add("Çağrıyı sonlandır (kod 4)", function() code_four() end, CFG.key_accept .. " x2")
    end
    if #rows == 0 then
        add("Bekleniyor...")
    end
    if #S.subs > 1 then
        add("Sonraki kişi", function()
            local i = table.find(S.subs, s) or 0
            for step = 1, #S.subs do
                local o = S.subs[(i - 1 + step) % #S.subs + 1]
                if o ~= s and dist_to(o.ped) < 15 then
                    Menu.subject, Menu.sel, Menu.top = o, 1, 1
                    return
                end
            end
        end, nil, true)
    end
    return title, rows
end

-- Menunun konusu: en yakin kisi; yan yana duranlardan bakilan ve isi bitmemis olan once gelir.
local function target(): any
    local best, best_d = nil, math.huge
    for _, s in ipairs(S.subs) do
        local d = dist_to(s.ped)
        local x, y = pos(s.ped)
        if d < 7.0 and x ~= nil then
            d += 1.2 - 1.2 * ((x - P.x) * P.fx + (y - P.y) * P.fy) / math.max(d, 0.5)
            d += if s.extra then (if s.talked then 2.0 else 0.8) else 0
        end
        if d < best_d and dist_to(s.ped) < 7.0 then
            best, best_d = s, d
        end
    end
    return best
end

function Radio.callout()
    if S.callout ~= nil then
        say("Merkez", "Önce elindeki çağrıyı bitir.")
    elseif not offer_callout() then
        say("Merkez", "Yakında uygun çağrı yok.")
    end
end
-- Listeden secilen ihbar beklemeden kabul edilir.
function Radio.start(def: any)
    if S.callout ~= nil and S.callout.state ~= "offered" then
        say("Merkez", "Önce elindeki çağrıyı bitir.")
        return
    end
    end_callout()
    if offer_callout(false, def) then
        note(S.callout.text, def.name, "radio")
        accept_callout()
    elseif def.site ~= nil then
        say("Merkez", "Bu bölgede baskın yapılacak yer yok.")
    else
        say("Merkez", "Yakında uygun çağrı yok.")
    end
end
function Radio.pick_page(): (string, { any })
    local rows = {}
    for _, k in ipairs({ { "siddet", "Silahlı olaylar" }, { "asayis", "Asayiş olayları" }, { "trafik", "Trafik olayları" }, { "dedektif", "Dedektif işleri" }, { "baskin", "Baskınlar" } }) do
        local n = 0
        for _, def in ipairs(CALLS) do
            n += if def.kind == k[1] then 1 else 0
        end
        table.insert(rows, page_row(k[2], function()
            local list = {}
            for _, def in ipairs(CALLS) do
                if def.kind == k[1] then
                    table.insert(list, row(def.name, function() Radio.start(def) end, def.xp .. " puan"))
                end
            end
            return k[2], list
        end, n))
    end
    return "İhbar seç", rows
end
function Radio.raid()
    if S.callout ~= nil then
        say("Merkez", "Önce elindeki çağrıyı bitir.")
    elseif not offer_callout(true) then
        say("Merkez", "Bu bölgede baskın yapılacak yer yok.")
    end
end
function Radio.status(code: string)
    S.status = code
    if code == "10-8" then
        say("Merkez", callsign() .. ", 10-8 olarak işaretlendi.", nil, { v = "Anlaşıldı, müsait olarak işaretlendin." })
        schedule_callout()
    elseif code == "10-6" then
        say("Merkez", callsign() .. ", 10-6 olarak işaretlendi.", nil, { v = "Anlaşıldı, meşgul olarak işaretlendin." })
    else
        say("Merkez", callsign() .. ", 10-7 olarak işaretlendi.", nil, { v = "Anlaşıldı, mola olarak işaretlendin." })
    end
end

local function radio_page(): (string, { any })
    local rows = {}
    -- her telsiz istegi hareketle ve sesli yapilir
    local function call(label: string, line: string, fn: () -> (), value: any, keep: boolean?)
        table.insert(rows, row(label, function()
            say("Sen", line)
            fn()
            Hand.radio()
        end, value, keep))
    end
    if Unit.pursuit.any() then
        table.insert(rows, row("Takip", nil, "KAÇAN ARAÇ"))
        call("Kovalamaca desteği", "Merkez, kovalamaca için destek istiyorum.", Radio.pursuit)
        call("Çivili şerit", "Merkez, yola çivili şerit istiyorum.", Radio.spikes, if Traps.active("spike") ~= nil then "kurulu" else nil)
        call("Barikat kur", "Merkez, önünü kesin. Barikat istiyorum.", Radio.roadblock, if Traps.active("block") ~= nil then "kurulu" else nil)
        call("Hava desteği", "Merkez, hava desteği istiyorum.", Radio.air, if air_support() then "aktif" else nil)
        if S.pursuit ~= nil then
            call("Takibi sonlandır", "Merkez, takibi sonlandırıyorum.", Radio.end_pursuit)
        end
    end
    table.insert(rows, row("Destek", nil, "EKİPLER"))
    call("Devriye aracı (kod 3)", "Merkez, devriye desteği istiyorum.", Radio.patrol)
    call("Durdurma desteği", "Merkez, trafik durdurması için destek istiyorum.", Radio.stop_backup)
    call("Yaya destek", "Merkez, bana yaya destek gönderin.", Radio.foot)
    if not S.k9.active() then
        call("K-9 ekibi", "Merkez, K-9 ekibi istiyorum.", S.k9.call)
    end
    call("Özel harekat", "Merkez, özel harekat istiyorum.", Radio.swat)
    if not Unit.pursuit.any() then
        call("Hava desteği", "Merkez, hava desteği istiyorum.", Radio.air, if air_support() then "aktif" else nil)
    end
    call("Ambulans / adli tıp", "Merkez, bulunduğum yere ambulans gönderin.", Radio.ambulance)
    call("Çekici", "Merkez, bir çekiciye ihtiyacım var.", function() Radio.tow() end)
    if Unit.lead.out() then
        call("Desteği geri gönder", "Merkez, destek ekipleri dönebilir.", Radio.release)
    end
    table.insert(rows, row("Çağrı", nil, "MERKEZ"))
    if S.callout == nil then
        call("Yeni çağrı iste", "Merkez, müsaitim. Yeni çağrı var mı?", Radio.callout)
        table.insert(rows, page_row("İhbar seç", Radio.pick_page))
        call("Baskın görevi iste", "Merkez, baskın görevi için hazırım.", Radio.raid)
    end
    if S.status == "10-8" then
        call("Durumum", "Merkez, şu an meşgulüm.", function() Radio.status("10-6") end, "10-8 müsait", true)
    elseif S.status == "10-6" then
        call("Durumum", "Merkez, mola veriyorum.", function() Radio.status("10-7") end, "10-6 meşgul", true)
    else
        call("Durumum", "Merkez, tekrar müsaitim.", function() Radio.status("10-8") end, "10-7 molada", true)
    end
    return "Telsiz", rows
end

-- Oyuncunun telsize kendi sesiyle soyledigi istekler; numaralar QUETRA_TELSIZ ile ortaktir.
local Mic
do
    local function nearest(range: number, fits: (any) -> boolean): any
        local best, best_d = nil, range
        for _, s in ipairs(S.subs) do
            local d = dist_to(s.ped)
            if d < best_d and s.result == nil and fits(s) then
                best, best_d = s, d
            end
        end
        return best
    end
    local ORDERS: { () -> () } = {
        Radio.patrol, Radio.foot, Radio.swat, Radio.air, Radio.ambulance, function() Radio.tow() end, -- 1-6
        function() -- 7: nakil
            local s = nearest(40, function(s) return (s.state == "cuffed" or s.state == "follow") and s.pickup == nil end)
            if s ~= nil then
                Radio.transport(s)
            else
                say("Merkez", "Yanında nakledilecek biri yok.")
            end
        end,
        Radio.spikes, Radio.roadblock, Radio.end_pursuit, Radio.callout, Radio.raid, -- 8-12
        function() -- 13: cagriyi kabul et
            if S.callout ~= nil and S.callout.state == "offered" then
                accept_callout(true)
            else
                say("Merkez", "Bekleyen çağrı yok.")
            end
        end,
        function() -- 14: reddet
            if S.callout ~= nil and S.callout.state == "offered" then
                drop_callout("Anlaşıldı, başka ekip gidiyor.")
            else
                say("Merkez", "Bekleyen çağrı yok.")
            end
        end,
        function() -- 15: kod 4
            -- "kovalamaca" sozu "kod dort" sanilabiliyor: kovalamaca surerken bir kez daha soylenmesi istenir
            local p = S.pursuit
            if p ~= nil and p.result == nil and p.state == "fleeing" and (Radio.four_for ~= p or now - Radio.four_at > 12) then
                Radio.four_at, Radio.four_for = now, p
                note("Kovalamaca sürüyor. Bitirmek için tekrar kod 4 de.", "Telsiz", "warn")
                return
            end
            Radio.four_for = nil
            if S.callout ~= nil then
                code_four(true)
            elseif p ~= nil and p.result == nil and p.state == "fleeing" then -- cagrisiz kovalamaca
                Radio.end_pursuit()
            else
                Radio.release()
            end
        end,
        function() Radio.status("10-8") end, function() Radio.status("10-6") end, function() Radio.status("10-7") end, -- 16-18
        function() -- 19: kisi sorgula
            local s = nearest(15, function(s) return s.seen.papers == true end)
            if s ~= nil then
                Act.check_person(s, true)
            else
                say("Merkez", "Önce kişinin kimliğini al.")
            end
        end,
        function() -- 20: plaka sorgula
            local s = nearest(15, function(s) return s.car ~= nil end)
            if s ~= nil then
                Act.check_plate(s, true)
                return
            end
            local v, drv = vehicle_ahead(40, 0.86)
            if v ~= nil then
                Act.tell_plate(car_record(v, identity(drv).name))
            else
                say("Merkez", "Önünde plakası okunacak araç yok.")
            end
        end,
        function() -- 21: karakol
            route_station()
            say("Merkez", "En yakın karakol haritanda işaretli.")
        end,
        function() Partner.call(Partner.TYPES[math.random(2, 9)]) end, -- 22: ortak
        function() -- 23: tekrar et
            local c = S.callout
            if c ~= nil then
                say("Merkez", c.text, nil, { v = c.voice })
            else
                say("Merkez", "Açık bir çağrın yok.")
            end
        end,
        go_off_duty, -- 24
    }
    ORDERS[25], ORDERS[26], ORDERS[27] = S.k9.call, Radio.stop_backup, Radio.panic
    ORDERS[28] = function() Unit.scene.traffic("stop") end
    ORDERS[29] = function() Unit.scene.traffic("slow") end
    ORDERS[30] = function() Unit.scene.traffic(nil) end
    ORDERS[32] = Radio.pursuit
    Radio.orders = ORDERS -- tekerlek menu de kullanir
    Mic = require("vd_mic")({
        key = CFG.key_ptt, people_key = CFG.key_people, Hand = Hand, Voice = Voice, now = function() return now end,
        command = function(code)
            local fn = ORDERS[code]
            if fn ~= nil then
                fn()
            end
        end,
        unknown = function() say("Merkez", "Anlaşılmadı, tekrar et.") end,
        silent = function() note("Kendi sesinle konuşmak için QUETRA_TELSIZ programını aç", "Telsiz") end,
    })
end

-- Ozel harekat: her ilcenin hafif ve agir takimi, istenirse silahlariyla.
local function swat_page(): (string, { any })
    local list, male = {}, nat("PED::IS_PED_MALE", "h->b", P.ped) ~= false
    if not male then
        table.insert(list, row("Oyunda yalnızca erkek modeli var", nil, nil))
    end
    table.insert(list, row("Tam set: ağır zırh + silahlar", function()
        Outfit.wear(Outfit.SWAT[1]) -- silahlari vd_gear verir
    end))
    for _, u in ipairs(Outfit.SWAT) do
        if u.ok == nil then
            u.ok = nat("STREAMING::IS_MODEL_VALID", "u64->b", vise.mm3_64(u[2])) == true
        end
        if u.ok then
            table.insert(list, row(u[1], function() Outfit.wear(u) end, if Outfit.wearing == u then "üstünde" else nil))
        end
    end
    return "SWAT", list
end

local function outfit_page(): (string, { any })
    local list, male = {}, nat("PED::IS_PED_MALE", "h->b", P.ped) ~= false
    table.insert(list, row("Kendi kıyafetim", function() Outfit.wear(nil) end, if Outfit.wearing == nil then "üstünde" else nil))
    table.insert(list, page_row("SWAT üniformaları", swat_page))
    table.insert(list, row("Asıl vücut şeklime dön", Outfit.reset_body, nil))
    for _, u in ipairs(Outfit.LIST) do
        if (if male then u[2] else u[3]) ~= nil then
            table.insert(list, row(u[1], function() Outfit.wear(u) end, if Outfit.wearing == u then "üstünde" else nil))
        end
    end
    return "Kıyafet", list
end

local function gear_page(): (string, { any })
    local rows = {}
    if P.veh ~= nil then
        table.insert(rows, row("Siren", toggle_siren, CFG.key_siren))
        table.insert(rows, row("Aracı onar", function()
            nat("VEHICLE::SET_VEHICLE_FIXED", "h->", P.veh)
            note("Araç onarıldı")
        end))
    else
        table.insert(rows, page_row("Devriye aracı getir", function()
            local cars = {}
            for _, key in ipairs(division().cars or dept().cars) do
                local car = D.CARS[key]
                table.insert(cars, page_row(car[1], function()
                    return Garage.order_page(car, function(look) patrol_car(car, look) end)
                end))
            end
            return dept().short .. " garajı", cars
        end))
    end
    if Garage.target() ~= nil then
        table.insert(rows, page_row("Araç düzenle", Garage.page))
    end
    table.insert(rows, page_row("Silah dolabı", function()
        local list = {}
        local swat = Outfit.wearing ~= nil and Outfit.wearing.swat == true
        for _, w in ipairs(D.WEAPONS) do
            if swat or not Unit.gear.heavy(w[2]) then
                table.insert(list, row(w[1], function()
                    Unit.gear.hand(w[2])
                    note(w[1] .. " verildi")
                end, nil, true))
            end
        end
        if not swat then
            table.insert(list, row("Uzun namlulular SWAT üniformasıyla gelir", nil, nil))
        end
        return "Silah dolabı", list
    end))
    table.insert(rows, page_row("Kıyafet", outfit_page))
    table.insert(rows, page_row("Ortaklar", Partner.page, Partner.summary()))
    return "Ekipman", rows
end

local function settings_page(): (string, { any })
    local function flip(label: string, key: string): any
        return row(label, function()
            OPT[key] = not OPT[key]
            store("ayar", OPT)
        end, if OPT[key] then "açık" else "kapalı", true)
    end
    local function cycle(label: string, key: string, list: { any }, name: (any) -> string): any
        return row(label, function()
            OPT[key] = OPT[key] % #list + 1
            store("ayar", OPT)
        end, name(list[OPT[key]]), true)
    end
    local function first(v: any): string
        return v[1]
    end
    local function named(v: any): string
        return v.name
    end
    -- 60% klavyede de olan ve oyunun kullanmadigi tuslar; ayni tus iki isde olursa yer degistirirler
    local function key(label: string, name: string): any
        return row(label, function()
            local list, all = { "M", "P", "Z", "-" }, { "key_scene", "key_panic", "key_gun" }
            local old = OPT[name]
            local new = list[(table.find(list, old) or 0) % #list + 1]
            for _, other in ipairs(all) do
                if other ~= name and new ~= "-" and OPT[other] == new then
                    OPT[other] = old
                end
            end
            OPT[name] = new
            store("ayar", OPT)
        end, if OPT[name] == "-" then "kapalı" else OPT[name], true)
    end
    return "Ayarlar", {
        page_row("Tuşlar", function()
            return "Tuşlar", {
                row("Seçilebilir tuşlar", nil, "DEĞİŞTİR"),
                key("Olay yeri sayfası", "key_scene"), key("Acil yardım (basılı tut)", "key_panic"), key("El radarı aç / kapat", "key_gun"),
                row("Sabit tuşlar", nil, "BİLGİ"),
                row("Trafiği durdur / aç", nil, "ALT + " .. (if OPT.key_scene == "-" then "M" else OPT.key_scene)),
                row("Polis menüsü", nil, CFG.key_menu), row("Tekerlek menü", nil, CFG.key_menu .. " basılı"), row("Telsiz ve destek", nil, CFG.key_radio_with .. " + " .. CFG.key_menu),
                row("Durdur / teslim ol", nil, CFG.key_stop), row("Çağrıyı kabul et", nil, CFG.key_accept), row("Siren", nil, CFG.key_siren),
                row("Kişiyle etkileşim", nil, CFG.key_talk .. " x2"), row("Sesli ikaz", nil, "nişan + " .. CFG.key_talk), row("Megafon (kovalarken)", nil, "SHIFT"),
                row("Kendi sesinle telsiz", nil, CFG.key_ptt .. " basılı"), row("Kendi sesinle kişiye komut", nil, CFG.key_people .. " basılı"),
            }
        end),
        row("Dil / Language", function()
            D.lang.use(if OPT.lang == "en" then "tr" else "en")
            store("ayar", OPT)
        end, if OPT.lang == "en" then "English" else "Türkçe", true),
        cycle("Teşkilat", "dept", D.DEPARTMENTS, named), cycle("Birim", "division", D.DIVISIONS, named),
        flip("Otomatik çağrılar", "auto"), cycle("Çağrı sıklığı", "rate", RATE, first), cycle("Zorluk", "level", LEVEL, first),
        cycle("Kaçan sürücü", "chase", { "Mod ayarları", "Oyunun kendisi" }, function(v) return v end),
        cycle("Radar modeli", "radar", Radar.MODELS, function(v) return v end), flip("Plaka okuyucu", "alpr"), flip("Trafik olayları", "ambient"), flip("Ekran paneli", "hud"), flip("Vücut kamerası", "cam"),
        flip("Konuşma sesleri", "voice"), flip("Altyazılar", "subs"), flip("Göreve başlarken üniforma giy", "autowear"), row("Kendi sesinle telsiz", nil, CFG.key_ptt .. " basılı" .. (if Mic.works then ", açık" else "")),
        row("Kendi sesinle kişiye komut", nil, CFG.key_people .. " basılı" .. (if Mic.works then ", açık" else "")),
    }
end

local function main_page(): (string, { any })
    local rows = {}
    if not S.duty then
        table.insert(rows, row("Göreve başla", go_on_duty, dept().short))
        table.insert(rows, page_row("Kıyafet", outfit_page))
        table.insert(rows, page_row("Teşkilat ve ayarlar", settings_page, "Dil / Language"))
        table.insert(rows, row("Bilgisayar ve sicil", open_computer))
        return "Quetra FR", rows
    end
    local c = S.callout
    if c ~= nil then
        table.insert(rows, row(c.def.name, nil, "ÇAĞRI"))
        if c.state == "offered" then
            table.insert(rows, row("Çağrıyı kabul et", function() accept_callout() end, CFG.key_accept))
            table.insert(rows, row("Çağrıyı reddet", function()
                say("Sen", "Merkez, müsait değilim.")
                Hand.radio()
                drop_callout("Anlaşıldı, başka ekip gidiyor.")
            end))
        else
            table.insert(rows, row("Çağrıyı sonlandır (kod 4)", function() code_four() end, CFG.key_accept .. " x2"))
        end
    end
    if c == nil or c.state == "offered" then
        table.insert(rows, page_row("İhbar seç", Radio.pick_page))
    end
    local s = target()
    if s ~= nil then
        table.insert(rows, row("Yakındaki kişi", function()
            Menu.subject = s
            table.insert(Menu.pages, subject_page)
            Menu.sel, Menu.top = 1, 1
        end, ">", true))
    end
    table.insert(rows, page_row("Olay yeri", Unit.scene.page, if OPT.key_scene == "-" then nil else OPT.key_scene))
    table.insert(rows, page_row("Telsiz", radio_page, CFG.key_radio_with .. "+" .. CFG.key_menu))
    table.insert(rows, page_row("Ekipman ve araç", gear_page))
    table.insert(rows, row("Bilgisayar", open_computer))
    table.insert(rows, row("En yakın karakol", route_station))
    table.insert(rows, page_row("Ayarlar", settings_page))
    table.insert(rows, row("Mesaiyi bitir", go_off_duty))
    return "Quetra FR", rows
end

function Menu.selectable(r: any): boolean
    return r.fn ~= nil or r.page ~= nil
end

function Menu.refresh(self: any)
    self.title, self.rows = self.pages[#self.pages]()
    self.sel = math.clamp(self.sel, 1, #self.rows)
    if not Menu.selectable(self.rows[self.sel]) then
        self:move(1)
    end
    self.top = math.clamp(self.top, math.max(1, self.sel - ROWS_SHOWN + 1), self.sel)
    if self.sel == 2 then
        self.top = 1 -- ilk basligi da goster
    end
end

function Menu.move(self: any, step: number)
    for i = 1, #self.rows do
        local n = (self.sel - 1 + step * i) % #self.rows + 1
        if Menu.selectable(self.rows[n]) then
            self.sel = n
            return
        end
    end
end

-- page: ana menu yerine dogrudan acilacak sayfa
function Menu.show(self: any, page: any)
    self.pages, self.sel, self.top, self.is_open = { main_page }, 1, 1, true
    Hud.menu_open = true
    S.last_said = nil
    -- yaninda biri varsa dogrudan onun sayfasi acilir
    self.subject = if S.duty then target() else nil
    if page ~= nil then
        table.insert(self.pages, page)
    elseif self.subject ~= nil and not (S.callout ~= nil and S.callout.state == "offered") then
        table.insert(self.pages, subject_page)
    end
    UI.focus(self)
end

function Menu._closed(self: any)
    self.is_open = false
    Hud.menu_open = false
end

function Menu.update(self: any, _dt: number): boolean
    if P.ped == nil then
        return false
    end
    self:refresh()
    if UI.input.pressed("back") then
        if #self.pages == 1 then
            return false
        end
        table.remove(self.pages)
        self.sel, self.top = 1, 1
        self:refresh()
        return true
    end
    if UI.input.pressed("down") then
        self:move(1)
    elseif UI.input.pressed("up") then
        self:move(-1)
    elseif UI.input.pressed("accept") then
        local r = self.rows[self.sel]
        if r.page ~= nil then
            table.insert(self.pages, r.page)
            self.sel, self.top = 1, 1
        elseif r.fn ~= nil then
            if not r.keep then
                self.is_open = false -- sozler altyaziya dussun
                r.fn()
                return false
            end
            r.fn()
        end
    end
    self:refresh()
    return true
end

-- Kare basina 360 parca cizilir: sigmayan satirlar kaydirmaya kalir. (ilk satir, satir sayisi, konusma, maliyet)
function Menu.layout(self: any): (number, number, any, number)
    local said = S.last_said
    if said ~= nil and now - said.at >= 9 then
        said = nil
    end
    local base = 60 + #self.title + (if said ~= nil then 25 + #said.text + #(said.who or "") else 0)
    local top, last = self.top, math.min(#self.rows, self.top + ROWS_SHOWN - 1)
    local cost = base
    for i = top, last do
        cost += #self.rows[i].label + #(self.rows[i].value or "")
    end
    local most = 345 - Unit.licence.cost() -- kimlik karti acikken menu kisalir
    while cost > most and last > top do
        local drop = if last > self.sel then last else top
        cost -= #self.rows[drop].label + #(self.rows[drop].value or "")
        if drop == last then
            last -= 1
        else
            top += 1
        end
    end
    return top, last - top + 1, said, cost
end

function Hud.menu_cost(): number
    if not Menu.is_open or Menu.rows == nil then
        return 0
    end
    local _, _, _, cost = Menu:layout()
    return cost
end

function Menu.draw(self: any, _on_top: boolean)
    if self.rows == nil then
        return
    end
    local Draw, HC = UI.draw, Hud.colors
    local x, y, w, h = 56, 110, 440, 38
    local top, shown, said = self:layout()
    Hud.card(x, y, w, 68 + shown * h + 10)
    local lw = Hud.logo(x + 14, y - 26, 84) -- kartin ust kenarindan tasar
    local tx = if lw > 0 then x + 14 + lw + 14 else x + 20
    UI.text(TT(self.title), tx, y + 24, { size = Draw.cap_size(17, "bold"), face = "bold", capline = true, color = HC.text, max_width = x + w - 62 - tx })
    if #self.rows > shown then
        UI.text(self.sel .. "/" .. #self.rows, x + w - 20, y + 24, { size = Draw.cap_size(11, "plain"), capline = true, align = "right", color = HC.muted })
    end
    local size = Draw.cap_size(12, "plain")
    for i = 1, shown do
        local r = self.rows[top + i - 1]
        if r ~= nil then
            local ry = y + 66 + (i - 1) * h
            local live = Menu.selectable(r)
            local picked = live and top + i - 1 == self.sel
            if picked then
                Hud.ribbon(x + 8, ry, w - 16, h)
            end
            UI.text(r.label, x + 20, ry + 13, { size = size, capline = true, max_width = w - 40 - (if r.value ~= nil then 140 else 0),
                color = if picked then HC.ink elseif not live then HC.kind.info else HC.text })
            if r.value ~= nil then
                UI.text(r.value, x + w - 22, ry + 13, { size = size, capline = true, align = "right", max_width = 190, color = if picked then HC.ink else HC.muted })
            end
        end
    end
    if said ~= nil then
        local by = y + 68 + shown * h + 24
        Hud.card(x, by, w, 104)
        if said.who ~= nil then
            UI.text(said.who, x + 20, by + 17, { size = Draw.cap_size(11, "bold"), face = "bold", capline = true, color = HC.kind.radio })
        end
        UI.text(said.text, x + 20, by + 42, { size = size, capline = true, wrap = w - 40 })
    end
end


-- Ekran paneli ----------------------------------------------------------------------------------------------------------------

local STATE_TEXT = {
    talk = "Seninle konuşuyor", pulling = "Araç durduruluyor", stopped = "Araç durdu, yanına git", exiting = "Araçtan iniyor", hands = "Eller havada", cuffing = "Kelepçeleniyor",
    fleeing = "KAÇIYOR", hostile = "SALDIRGAN", cuffed = "Kelepçeli", follow = "Seni takip ediyor",
    boarding = "Araca biniyor", in_car = "Araçta, karakola götür", idle = "Şüpheli yakında", convoy = "Aracıyla takip ediyor",
}

local function refresh_panel()
    Hud.menu_open = Menu.is_open
    Hud.hidden = UI.busy() and not Menu.is_open -- bilgisayar gibi tam sayfalarda
    local c = S.callout
    if S.duty and c ~= nil and c.state == "offered" then
        Hud.offer = {
            name = T(c.def.name), text = T(c.text), key = CFG.key_accept, menu_key = CFG.key_menu,
            place = T(string.format("%s · %d m", c.area, WorldNav.dist2d(P.x, P.y, c.x, c.y))),
            left = math.clamp(1 - (now - c.since) / 25, 0, 1),
        }
    else
        Hud.offer = nil
    end
    Hud.status_on = S.duty and OPT.hud
    if not (S.duty and OPT.hud) then
        Hud.status = nil
        return
    end
    local lines: { any } = {}
    local function line(text: string, kind: string?)
        table.insert(lines, { text = T(text), kind = kind })
    end
    if c ~= nil and c.state ~= "offered" then
        line(c.def.name .. (if c.state == "enroute" then string.format("  %d m", WorldNav.dist2d(P.x, P.y, c.x, c.y)) else ""), "radio")
    end
    if S.pursuit ~= nil then
        line(string.format("Takip %d sn%s", now - S.pursuit.since, if air_support() then ", Hava-1 üstünde" else ""), "bad")
    end
    local shown = 0
    for _, s in ipairs(S.subs) do
        if shown < 3 and not s.extra then
            shown += 1
            line(string.format("%s  %d m", STATE_TEXT[s.state] or "", math.min(999, dist_to(s.ped))),
                if s.state == "fleeing" or s.state == "hostile" then "bad" elseif HELD[s.state] then "ok" else nil)
        end
    end
    local name, from, upto = rank()
    Hud.status = {
        rank = T(name), code = S.status, free = S.status == "10-8", sub = T(callsign() .. "  " .. (S.area or "") .. "  " .. stats.xp .. " puan"),
        lines = lines, frac = if upto ~= nil then (stats.xp - from) / (upto - from) else 1,
    }
end


-- Ana dongu ------------------------------------------------------------------------------------------------------------------------

local Contact = require("vd_contact")({
    nat = nat, S = S, P = P, Sub = Sub, Motion = Motion, Hand = Hand, key = CFG.key_talk, say = say, pos = pos, alive = alive, vehicle_of = vehicle_of,
    ped_ahead = ped_ahead, dist_to = dist_to, aiming_at = aiming_at, peds_around = peds_around, is_ours = is_ours, is_cop = Partner.is_cop,
    vehicles_around = vehicles_around, seat_ped = seat_ped, speed = speed, SURRENDER = D.SAY.surrender,
    chance = chance, pick = pick, now = function() return now end, nerve = function() return LEVEL[OPT.level][2] end,
    show = function(s)
        Menu:show(subject_page)
        Menu.subject = s
    end,
    show_partners = function() Menu:show(Partner.page) end,
})
S.k9.facing = function() return Contact.facing(12, true) end
local Orders = require("vd_orders")({
    S = S, P = P, Sub = Sub, Act = Act, Motion = Motion, Task = Task, Voice = Voice, D = D, Contact = Contact, ASK = ASK,
    say = say, note = note, pick = pick, dist_to = dist_to, vehicle_of = vehicle_of, cite_hint = cite_hint, press_stop = press_stop,
})
Mic.people.to = require("vd_chat")({
    nat = nat, S = S, P = P, Sub = Sub, Task = Task, Voice = Voice, D = D, Contact = Contact, Partner = Partner, Orders = Orders, after = Motion.after,
    say = say, note = note, pick = pick, pos = pos, dist_to = dist_to, vehicle_of = vehicle_of, alive = alive, is_ours = is_ours, is_cop = Partner.is_cop,
    ped_ahead = ped_ahead, claim = claim, let_go = let_go, identity = identity, area_name = area_name, clock = clock, now = function() return now end,
    voice_of = Voice.who, show = Voice.show, ai = false, -- yapay zeka sohbeti simdilik kapali
})
S.end_chat = Mic.people.to.stop
local police_at, second, was_dead = 0.0, 0.0, false

local function refresh_player(): boolean
    local ped = nat("PLAYER::PLAYER_PED_ID", "->h")
    if not exists(ped) then
        P.ped = nil
        return false
    end
    P.ped = ped
    P.index = nat("PLAYER::GET_PLAYER_INDEX", "->i32") or 0
    local x, y, z = pos(ped)
    if x == nil then
        return false
    end
    P.x, P.y, P.z = x, y, z
    P.veh = vehicle_of(ped)
    if P.veh ~= nil then
        P.last_veh = P.veh
    end
    local fx, fy = nat("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", P.veh or ped)
    if type(fx) == "number" then
        local n = math.sqrt(fx * fx + fy * fy)
        if n > 0.01 then
            P.fx, P.fy = fx / n, fy / n
        end
    end
    return true
end

-- Secilebilir tuslar: olay yeri, el radari, acil yardim (basili tutulur)
function Unit.scene.keys(dt: number)
    Unit.scene.aim(dt, OPT.key_gun ~= "-" and vise.input.is_down(OPT.key_gun) == true, Menu.is_open or UI.busy())
    local function hit(name: string): boolean
        return OPT[name] ~= "-" and vise.input.just_pressed(OPT[name]) == true
    end
    if Menu.is_open then
        if hit("key_scene") and Menu.pages[#Menu.pages] == Unit.scene.page then
            UI.unfocus(Menu)
        end
        return
    elseif UI.busy() then
        S.panic_held = 0
        return
    end
    if vise.input.is_down(CFG.key_radio_with) == true then
        if vise.input.just_pressed(if OPT.key_scene == "-" then "M" else OPT.key_scene) == true then
            Unit.scene.toggle_traffic()
            Hand.radio()
        end
    elseif hit("key_scene") then
        Menu:show(Unit.scene.page)
    elseif hit("key_gun") then
        Unit.scene.toggle_gun()
    end
    Unit.pursuit.megaphone()
    if OPT.key_panic ~= "-" and vise.input.is_down(OPT.key_panic) == true then
        S.panic_held = (S.panic_held or 0) + dt
        if S.panic_held >= 0.9 and S.panic_held - dt < 0.9 then
            Unit.scene.call_panic()
        end
    else
        S.panic_held = 0
    end
end

local Pace = require("vd_pace")({})
local function tidy(dt: number)
    second += dt
    if second >= 1 then
        stats.seconds += second
        second = 0
        S.area = area_name(P.x, P.y)
        fill_bolos()
        tick_court()
    end
    if S.want_station then
        S.want_station = nil
        route_station()
    end
    if S.station ~= nil and WorldNav.dist2d(P.x, P.y, S.station.x, S.station.y) < 40 then
        local waiting = false
        for _, s in ipairs(S.subs) do
            waiting = waiting or s.state == "in_car"
        end
        if not waiting then
            clear_station()
        end
    end
end

-- Her karede biri: hepsi ayni karede olunca takiliyordu.
local slow_tick = Pace.turns(0.2, {
    { "kisiler", function(dt)
        tick_subs(dt)
        for _, s in ipairs(S.subs) do -- kirmizi: supheli, beyaz: yakalandi, sari: tanik ve yolcu
            Map.paint(s.mark, if s.extra or s.rider then Map.YELLOW elseif HELD[s.state] then Map.WHITE else Map.RED)
        end
        tick_leaving()
    end },
    { "ekipler", function()
        Unit.squad.tick()
        Sub.fallen.tick()
        Partner.tick_home()
        tick_units()
        Unit.lead.marks()
        S.k9.tick()
    end },
    { "cagri", function()
        Traps.tick()
        tick_callout()
        tick_ambient()
    end },
    { "trafik", function(dt) scan_traffic(dt) end },
    { "olay yeri", function(dt)
        Unit.scene.tick(dt)
        Unit.cam.tick(OPT.cam)
    end },
    { "polisler", function() Partner.calm() end },
    { "kayitlar", tidy },
})

local function on_tick(dt: number)
    local d = math.clamp(dt or (1 / 30), 0, 0.25)
    now += d
    if not vise.native.available() then
        return
    end
    if refresh_player() then
        if S.want_off then
            S.want_off = nil
            go_off_duty()
        end
        cast:tick(d)
        if not S.resumed then
            S.resumed = true
            Outfit.resume(load_table("kiyafet"), OPT.uniform)
        end
        Pace.run("kiyafet", Outfit.tick, d)
        Unit.gear.tick()
        Pace.run("araclar", tick_cars)
        Pace.run("hareket", Motion.tick)
        Props.tick()
        Pace.run("serit", Traps.frame)
        Unit.medic.frame()
        Cuffs.tick()
        Sub.step_in()
        Motion.card.tick()
        Hand.full = Unit.scene.gun ~= nil -- sag elde el radari
        Unit.tablet.tick(d)
        Hand.blocked = Unit.tablet.held ~= nil
        Hand.tick(d)
        Voice.on, S.subtitles = OPT.voice, OPT.subs
        Pace.run("ses", Voice.tick, d)
        Mic.tick(d, S.duty and not was_dead and not UI.busy())
        if S.duty then
            local is_dead = nat("PLAYER::IS_PLAYER_DEAD", "i32->b", P.index) == true
            if is_dead and not was_dead then
                clear_scene()
                log_report("Görev başında yaralandın")
                say("Merkez", "Memur vuruldu! Bütün birimler!")
            end
            was_dead = is_dead
            if now >= police_at then -- oyun bu ayari yeniden dogunca sifirlayabilir
                police_at = now + 2
                police_mode(true)
            end
            if nat("PED::IS_PED_SHOOTING", "h->b", P.ped) == true then
                S.shot_at = now
            end
            if not is_dead then
                Mic.people.to.tick()
                Pace.run("temas", Contact.tick, d, UI.busy())
                Unit.scene.keys(d)
                if not UI.busy() then
                    if vise.input.just_pressed(CFG.key_stop) then
                        press_stop()
                    end
                    if vise.input.just_pressed(CFG.key_accept) then
                        press_accept()
                    end
                    if vise.input.just_pressed(CFG.key_siren) then
                        toggle_siren()
                    end
                end
                slow_tick(d)
            end
        end
        Garage.tick(d)
        Pace.run("harita", Map.tick, d)
        blips:tick()
        Pace.run("panel", refresh_panel)
    end
    Unit.wheel.tick(d, Unit.wheel.pick, Unit.wheel.tap)
    Pace.run("ekran", UI.tick, d)
end

-- alt: telsiz sayfasi istendi mi (verilmezse tusa bakilir)
local function toggle_menu(alt: boolean?)
    if alt == nil then
        alt = vise.input.is_down(CFG.key_radio_with) == true
    end
    if S.duty and P.ped ~= nil and alt then
        if Menu.is_open then
            Menu.pages, Menu.sel, Menu.top = { main_page, radio_page }, 1, 1
        elseif not UI.busy() then
            Menu:show(radio_page)
        end
        return
    end
    if Menu.is_open then
        UI.unfocus(Menu)
    elseif P.ped ~= nil and not UI.busy() then
        Menu:show()
    end
end

-- Tekerlek menu: soluk (false) gorunen is de secilebilir, neden olmadigini merkez ya da bildirim soyler.
do
    local function ask(line: string, fn: () -> ()): () -> ()
        return function()
            say("Sen", line)
            fn()
            Hand.radio()
        end
    end
    local function held_near(): boolean
        for _, s in ipairs(S.subs) do
            if s.result == nil and s.pickup == nil and (s.state == "cuffed" or s.state == "follow") and dist_to(s.ped) < 40 then
                return true
            end
        end
        return false
    end
    local function free(key: string): boolean
        return now >= (S.ready[key] or 0)
    end
    local function air(): any
        return { "Hava desteği", "air", ask("Merkez, hava desteği istiyorum.", Radio.air), free("air") }
    end
    local function support(): (string, { any })
        return "Destek", {
            { "Devriye", "patrol", ask("Merkez, devriye desteği istiyorum.", Radio.patrol), free("patrol") and Radio.busy_units() < 4 },
            { "K-9", "dog", ask("Merkez, K-9 ekibi istiyorum.", S.k9.call), not S.k9.active() },
            { "Özel harekat", "swat", ask("Merkez, özel harekat istiyorum.", Radio.swat), free("swat") },
            { "Ambulans", "medic", ask("Merkez, bulunduğum yere ambulans gönderin.", Radio.ambulance), free("ems") },
            { "Çekici", "tow", ask("Merkez, bir çekiciye ihtiyacım var.", function() Radio.tow() end) },
            { "Nakil", "van", function()
                if held_near() then
                    say("Sen", "Merkez, nakil aracı istiyorum.")
                    Hand.radio()
                end
                Radio.orders[7]()
            end, held_near() },
        }
    end
    local function more(): any
        return { "Destek", "patrol", function() Unit.wheel.open(support, true) end }
    end
    local function radar()
        if P.veh == nil then
            Unit.scene.toggle_gun()
            return
        end
        local off = #Radar.MODELS
        if OPT.radar ~= off then
            S.radar_was, OPT.radar = OPT.radar, off
        else
            OPT.radar = S.radar_was or 1
        end
        store("ayar", OPT)
    end
    local function patrol(): (string, { any })
        return "Devriye", {
            { "Kenara çek", "stop", press_stop, P.veh == nil or vehicle_ahead(38, 0.86) ~= nil },
            { "Radar", "radar", radar },
            air(),
            { "MDT", "mdt", open_computer },
            more(),
            { "Plaka sorgula", "plate", function()
                say("Sen", "Merkez, bir plaka sorgusu istiyorum.")
                Hand.radio()
                Radio.orders[20]()
            end, #S.subs > 0 or vehicle_ahead(40, 0.86) ~= nil },
        }
    end
    local function chase(): (string, { any })
        return "Takip", {
            { "Kovalamaca desteği", "chase", ask("Merkez, kovalamaca için destek istiyorum.", Radio.pursuit), free("chase") and Radio.busy_units() < 4 },
            { "Çivili şerit", "spike", ask("Merkez, yola çivili şerit istiyorum.", Radio.spikes), free("spike") and Traps.active("spike") == nil },
            air(),
            { "Takibi sonlandır", "over", ask("Merkez, takibi sonlandırıyorum.", Radio.end_pursuit), S.pursuit ~= nil },
            more(),
            { "Barikat", "block", ask("Merkez, önünü kesin. Barikat istiyorum.", Radio.roadblock), free("block") and Traps.active("block") == nil },
        }
    end
    Unit.wheel = require("vd_wheel")({
        UI = UI, Hud = Hud, nat = nat, P = P, T = T, key = CFG.key_menu, with = CFG.key_radio_with,
        able = function() return S.duty and P.ped ~= nil and not was_dead end,
    })
    Unit.wheel.tap = toggle_menu
    Unit.wheel.pick = function() return if Unit.pursuit.any() then chase else patrol end
end

Unit.tablet = require("vd_tablet")({
    UI = UI, Hud = Hud, nat = nat, P = P, S = S, T = T, Props = Props, Motion = Motion, Attach = require("vd_attach")({ nat = nat, pos = pos }),
    key = CFG.key_menu, lang = function() return OPT.lang end, clock = clock, unit = function() return dept().short .. "  " .. callsign() end,
    able = function() return P.ped ~= nil and nat("PLAYER::IS_PLAYER_DEAD", "i32->b", P.index) ~= true end, wheel = function() return Unit.wheel end,
    free_hands = function()
        Unit.scene.put_away()
        Unit.gear.empty_hands()
    end,
    closed = function() Unit.licence.hide() end, -- kimlik tablette goruldu
    target = target, dist_to = dist_to, find = Sub.find, vehicle_ahead = vehicle_ahead,
    car_record = function(v, drv) return car_record(v, identity(drv).name) end,
    papers = Act.papers, check_person = function(s) Act.check_person(s, nil, true) end, check_plate = function(s) Act.check_plate(s, nil, true) end,
    cites = D.CITES, hint = cite_hint, ticket = Act.ticket, summons = function(s) Act.more.summons(s) end,
    reports = function() return reports end, cases = function() return cases end, medals = D.MEDALS, won = function(k) return medals[k] == true end,
    record = function()
        local name, _, upto = rank()
        return {
            { "Rütbe", name }, { "Puan", if upto ~= nil then stats.xp .. " / " .. upto else stats.xp },
            { "Tutuklama", stats.arrests }, { "Mahkumiyet", stats.convictions }, { "Haksız gözaltı", stats.wrongful },
            { "Trafik durdurma", stats.stops }, { "Ceza", stats.tickets }, { "Kazanılan takip", stats.pursuits },
            { "Tamamlanan çağrı", stats.callouts }, { "Kaçan", stats.escaped }, { "Ölen şüpheli", stats.killed },
            { "Görev süresi", string.format("%d dk", stats.seconds / 60) }, { "Mesai", stats.shifts },
        }
    end,
})

UI.open_with(toggle_menu, { pad = CFG.pad_menu }) -- klavye tusunu tekerlek okur (kisa basis: toggle_menu)
UI.register("Quetra FR", toggle_menu, { desc = "Polis modu: devriye, trafik durdurma, takip, cagrilar" })

vise.events.on("vise.mods.restore_all", function()
    S.want_off = true
end)

vise.on_unload(function(reason)
    pcall(Voice.cut, true)
    if reason ~= "shutdown" then
        pcall(Unit.wheel.stop)
        pcall(Unit.tablet.put_away)
        pcall(Mic.stop)
        pcall(Outfit.unload)
    end
    if reason == "shutdown" then
        return
    elseif not S.duty then
        pcall(Props.close)
        pcall(Map.close)
        return
    end
    -- dosya kaydedilip yeniden yuklenirken oyunun polis ayarlari geri gelsin
    local ok, err = pcall(function()
        clear_scene()
        Props.close()
        police_mode(false)
        release_vehicle(S.patrol)
        store("kariyer", stats)
        Map.close()
    end)
    if not ok then
        vise.log("quetra_fr: kapanis temizligi eksik: " .. tostring(err))
    end
end)

local last_error, error_count = "", 0
vise.on_tick(function(dt)
    local ok, err = pcall(on_tick, dt)
    if not ok then
        error_count += 1
        if tostring(err) ~= last_error or error_count % 300 == 0 then
            last_error = tostring(err)
            vise.log("quetra_fr HATA: " .. last_error)
        end
    end
end)

vise.log("quetra_fr 3.7.0 yuklendi: " .. #CALLS .. " cagri, menu " .. CFG.key_menu .. ", durdur " .. CFG.key_stop)
