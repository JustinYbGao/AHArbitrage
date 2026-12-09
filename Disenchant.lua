local _, addon = ...
local data = addon.disenchantData

function addon.GetDisenchantBracket(itemID, classID, quality, level, vendorPrice)
    if vendorPrice <= 0 or data.excluded[itemID] then return end
    return data.Find(classID, quality, level)
end

local function valueBracket(bracket, quotes)
    local weightedPrice, materials = 0, {}
    for index = 3, #bracket do
        local chance, minimum, maximum, itemID = unpack(bracket[index])
        local quote = quotes[itemID]
        if not quote then return false end
        local weight = chance * (minimum + maximum)
        local contribution = quote.price * weight
        weightedPrice = weightedPrice + contribution
        materials[#materials + 1] = {
            name = quote.name or data.names[itemID],
            chance = chance,
            low = minimum,
            high = maximum,
            expectedQuantity = weight / 200,
            expectedValue = contribution / 200,
        }
    end
    -- Divide by 200 for the chance and midpoint, then apply the 5% faction AH cut.
    return { gross = weightedPrice / 200, netNumerator = weightedPrice * 95, materials = materials }
end

function addon.PriceDisenchants(candidates, quotes)
    local estimates, results, missing = {}, {}, 0
    for _, row in ipairs(candidates) do
        local bracket = row.disenchantBracket
        local estimate = estimates[bracket]
        if estimate == nil then
            estimate = valueBracket(bracket, quotes)
            estimates[bracket] = estimate
        end
        if estimate == false then
            missing = missing + 1
        else
            local materialNet = math.floor(estimate.netNumerator * row.quantity / 20000)
            results[#results + 1] = {
                index = row.index,
                itemID = row.itemID,
                name = row.name,
                link = row.link,
                seller = row.seller,
                quantity = row.quantity,
                buyout = row.buyout,
                expectedGross = estimate.gross,
                expectedNet = estimate.netNumerator / 20000,
                materialNet = materialNet,
                profit = materialNet - row.buyout,
                materials = estimate.materials,
            }
        end
    end
    return results, missing
end
