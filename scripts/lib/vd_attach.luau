-- Quetra FR: bir nesneyi kisinin eline tutturma (kelepce)
--
-- Kemik numaralari bu oyunda farkli oldugu icin kemik adiyla aranir. Hicbir ad bulunmazsa
-- nesne govdeye gore yerlestirilir; boylece her durumda gorunur.
-- fit: { name =, { kemik, konum, donus }, ..., body = { konum, donus } }; metre ve radyan.

return function(K: any): any
    local nat, pos = K.nat, K.pos
    local M: { [string]: any } = {}

    local told: { [string]: boolean } = {}
    local function tell(text: string)
        if not told[text] then
            told[text] = true
            vise.log("quetra_fr: tutturma " .. text)
        end
    end

    local function bone(ped: any, name: string): number?
        local key = vise.joaat(name)
        local i = nat("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", ped, if key < 0 then key + 4294967296 else key)
        if type(i) ~= "number" or i < 0 then
            return nil
        end
        local bx, by, bz = nat("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", ped, i)
        local x, y, z = pos(ped)
        if type(bx) ~= "number" or x == nil then
            return nil
        end
        local d = math.sqrt((bx - x) ^ 2 + (by - y) ^ 2 + (bz - z) ^ 2)
        return if d > 0.02 and d < 2.2 then i else nil -- el, kisinin kendisinden uzakta olamaz
    end

    function M.pin(h: any, ped: any, fit: any)
        if pos(ped) == nil then -- nesne gelene kadar kisi gitmis olabilir
            return
        end
        nat("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
        local at, off, rot, how = -1, fit.body[1], fit.body[2], "govde"
        for _, b in ipairs(fit) do
            local i = bone(ped, b[1])
            if i ~= nil then
                at, off, rot, how = i, b[2], b[3], b[1]
                break
            end
        end
        nat("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", h, ped, at,
            off[1], off[2], off[3], rot[1], rot[2], rot[3], false, false, false, false, 2)
        tell(fit.name .. ": " .. how)
    end

    function M.held(h: any, ped: any): boolean
        return nat("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", "h,h->b", h, ped) == true
    end
    return M
end
