-- Hyprland 0.56 returns an integer; 0.57 returns the same ID as hex text.
local identity = {}

function identity.hex(value)
    if type(value) == "number" then
        local integer = math.tointeger(value)
        if not integer or integer < 0 then return nil end
        return string.format("%x", integer)
    end
    if type(value) ~= "string" then return nil end
    local text = value:lower():gsub("^0x", "")
    if not text:match("^[0-9a-f]+$") then return nil end
    text = text:gsub("^0+", "")
    return text == "" and "0" or text
end

function identity.same(a, b)
    local left, right = identity.hex(a), identity.hex(b)
    return left ~= nil and right ~= nil and left == right
end

function identity.less(a, b)
    local left, right = identity.hex(a), identity.hex(b)
    if not left then return right ~= nil end
    if not right then return false end
    if #left ~= #right then return #left < #right end
    return left < right
end

function identity.order(value)
    local hex = identity.hex(value)
    return hex and tonumber(hex, 16) or 0
end

return identity
