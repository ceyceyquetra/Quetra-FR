-- Quetra FR: destek araclarinin secimi ve kaplamasi
--
-- Destege yalniz kaplamali devriye modelleri gelir. Kaplama arac geldikten sonra denetlenir:
-- desen yuvasi bossa siradaki hazir kaplama denenir, desenli cikan kaplama bir daha one alinir.

return function(K: any): any
    local nat, D = K.nat, K.D
    local M: { [string]: any } = { good = {}, told = {} }

    local MARKED = { "stanier", "buffalo", "granger" }
    local SLOTS = { 0x805D8F10, 0x46268FEE } -- desen / kaplama, ikinci kat

    -- Birimin kaplamali araci. sedan: tutuklu tasiyacak, dort kapili ve alcak olan
    function M.car(d: any, sedan: boolean?): any
        local fit = {}
        for _, key in ipairs(MARKED) do
            if table.find(d.cars, key) ~= nil and not (sedan and key == "granger") then
                table.insert(fit, key)
            end
        end
        local key = if #fit > 0 then fit[math.random(#fit)] else "stanier"
        local car, own = D.CARS[key], if d.paint ~= nil then d.paint[key] else nil
        return { car[1], car[2], own or car[3], spare = car[3] }
    end

    local function has_design(veh: any): boolean
        for _, slot in ipairs(SLOTS) do
            local item = nat("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", veh, slot)
            if type(item) == "number" and item ~= 0 then
                return true
            end
        end
        return false
    end
    local function apply(veh: any, preset: number)
        nat("VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH", "h,u32->", veh, preset)
    end

    -- car: { ad, model, kaplamalar, spare = birimininki tutmazsa denenecekler }
    function M.paint(veh: any, car: any)
        local order, seen = {}, {}
        for _, list in ipairs({ car[3] or {}, car.spare or {} }) do
            local from = #order
            for _, p in ipairs(list) do
                if not seen[p] then
                    seen[p] = true
                    -- desensiz cikan sona, digerleri kendi arasinda karisik
                    table.insert(order, if M.good[p] == false then #order + 1 else math.random(from + 1, #order + 1), p)
                end
            end
        end
        if #order == 0 then
            return
        end
        apply(veh, order[1])
        local function look(i: number)
            if not K.exists(veh) then
                return
            end
            local ok = has_design(veh)
            local p = order[i]
            M.good[p] = ok
            if not M.told[p] then
                M.told[p] = true
                vise.log(string.format("quetra_fr: kaplama %s %08X: desen %s", car[1], p, if ok then "var" else "yok"))
            end
            if not ok and #order > 1 then
                apply(veh, order[i + 1] or order[1]) -- hicbiri desenli degilse ilki kalir
                if order[i + 1] ~= nil then
                    K.after(0.8, function() look(i + 1) end)
                end
            end
        end
        K.after(0.8, function() look(1) end)
    end
    return M
end
