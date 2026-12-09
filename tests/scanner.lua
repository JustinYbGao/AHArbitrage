local events, timers, requests, itemPrices = {}, {}, {}, {}
local now, ready, scanCalls = 1000, true, 0
local rows, lastIndex

function CreateFrame()
    return {
        RegisterEvent = function() end,
        SetScript = function(_, name, callback) events[name] = callback end,
    }
end

function GetServerTime() return now end
function UnitFullName() return "Me", "MyRealm" end

C_Timer = {
    After = function(delay, callback)
        timers[#timers + 1] = { at = now + delay, callback = callback }
    end,
}

local function advance(seconds)
    local untilTime = now + seconds
    while true do
        local first
        for index, timer in ipairs(timers) do
            if timer.at <= untilTime and (not first or timer.at < timers[first].at) then
                first = index
            end
        end
        if not first then break end
        local timer = table.remove(timers, first)
        now = timer.at
        timer.callback()
    end
    now = untilTime
end

local function event(name, ...)
    events.OnEvent(nil, name, ...)
end

C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return ready end,
    ReplicateItems = function() scanCalls = scanCalls + 1 end,
    GetNumReplicateItems = function() return #rows end,
    GetReplicateItemInfo = function(index)
        local row = assert(rows[index + 1], "invalid zero-based index")
        lastIndex = index
        return row.name, nil, row.count, nil, nil, nil, nil, 5, nil, row.buyout,
            nil, nil, nil, row.seller, row.fullSeller, nil, row.id
    end,
    GetReplicateItemLink = function(index) return rows[index + 1].link end,
}

C_Item = {
    GetItemInfo = function(ref)
        local price = itemPrices[ref]
        if price == nil then return end
        return "Test item", "item:1", nil, nil, nil, nil, nil, nil, nil, nil, price
    end,
    RequestLoadItemDataByID = function(id)
        requests[id] = (requests[id] or 0) + 1
    end,
}

local addon = {}
assert(loadfile("DisenchantData.lua"))("AHArbitrage", addon)
assert(loadfile("Disenchant.lua"))("AHArbitrage", addon)
assert(loadfile("Scanner.lua"))("AHArbitrage", addon)

addon.StartScan()
assert(scanCalls == 0 and not addon.scanning)
event("AUCTION_HOUSE_SHOW")
ready = false
addon.StartScan()
assert(scanCalls == 0 and not addon.scanning)
ready = true
addon.StartScan()
addon.StartScan()
assert(scanCalls == 1 and addon.scanning and AHArbitrageDB.lastRequest == now)

itemPrices[1], itemPrices[4], itemPrices["item:6:variant"] = 100, 0, 560
rows = {
    { id = 1, count = 10, buyout = 600 },
    { id = 2, count = 2, buyout = 100 },
    { id = 2, count = 3, buyout = 50 },
    { id = 1, count = 2, buyout = 200 },
    { id = 1, count = 1, buyout = 120 },
    { id = 1, count = 10, buyout = 0 },
    { id = 1, count = 20, buyout = 1, seller = "Me", fullSeller = "Me-MyRealm" },
    { id = 4, count = 1, buyout = 1 },
    { id = 5, count = 1, buyout = 1 },
    { id = 6, count = 1, buyout = 100, link = "item:6:variant" },
    { id = 7, count = 1, buyout = 1 },
    { id = 0, count = 1, buyout = 1 },
}
for index = #rows + 1, 251 do
    rows[index] = { id = 1, count = 1, buyout = 0 }
end
event("REPLICATE_ITEM_LIST_UPDATE")
advance(0.1)
assert(addon.scanning and requests[2] == 1 and requests[5] == 1 and requests[7] == 1)
assert(lastIndex == #rows - 1)
itemPrices[2] = 200
event("ITEM_DATA_LOAD_RESULT", 2, true)
event("ITEM_DATA_LOAD_RESULT", 5, false)
advance(11)
assert(not addon.scanning and #addon.results == 4 and addon.skipped == 3)

local result = addon.results
addon.SortResults(result, "profit", false)
assert(result[1].quantity == 3 and result[1].profit == 550)
assert(result[2].link == "item:6:variant" and result[2].profit == 460)
assert(result[3].quantity == 10 and result[3].vendorPrice == 100)
assert(result[3].buyout == 600 and result[3].vendorTotal == 1000 and result[3].profit == 400)
assert(result[4].quantity == 2 and result[4].profit == 300)
addon.SortResults(result, "quantity", false)
assert(result[1].quantity == 10 and result[4].quantity == 1)
addon.SortResults(result, "quantity", true)
assert(result[1].quantity == 1 and result[4].quantity == 10)
print("PASS 1 - full-stack costs, buying filters, item loading, batching, sorting")

event("AUCTION_HOUSE_CLOSED")
event("AUCTION_HOUSE_SHOW")
event("ITEM_DATA_LOAD_RESULT", 7, true)
addon.StartScan()
assert(scanCalls == 1 and not addon.scanning)
advance(900)
addon.StartScan()
assert(scanCalls == 2 and addon.scanning)
advance(31)
assert(not addon.scanning and addon.results == result)
event("REPLICATE_ITEM_LIST_UPDATE")
assert(addon.results == result)

advance(900)
addon.StartScan()
assert(scanCalls == 3)
event("AUCTION_HOUSE_CLOSED")
rows = {}
event("REPLICATE_ITEM_LIST_UPDATE")
assert(not addon.scanning and addon.results == result)

event("AUCTION_HOUSE_SHOW")
advance(900)
addon.StartScan()
event("REPLICATE_ITEM_LIST_UPDATE")
assert(not addon.scanning and #addon.results == 0 and addon.skipped == 0)
print("PASS 2 - cooldown, timeout, cancellation, late events, empty snapshot")

advance(900)
rows = {
    { id = 101, name = "Cloth", count = 2, buyout = 200 },
    { id = 101, name = "Cloth", count = 1, buyout = 300 },
    { id = 102, name = "Weapon", count = 1, buyout = 10 },
    { id = 11287, name = "Crafted wand", count = 1, buyout = 40 },
    { id = 103, name = "Unconfirmed rare", count = 1, buyout = 10 },
    { id = 10940, name = "Strange Dust", count = 20, buyout = 4000 },
    { id = 10940, name = "Strange Dust", count = 10, buyout = 1000 },
    { id = 10940, name = "Strange Dust", count = 10, buyout = 100, seller = "Me", fullSeller = "Me-MyRealm" },
    { id = 10938, name = "Lesser Magic Essence", count = 20, buyout = 4000 },
}
local itemData = {
    [101] = { 2, 15, 4 }, [102] = { 2, 23, 2 }, [11287] = { 2, 15, 2 }, [103] = { 3, 15, 4 },
}
C_Item.GetItemInfo = function(id)
    local data = itemData[id] or {}
    if id == 101 and not itemPrices[id] then return end
    return "Test item", "item:" .. id, data[1], data[2], nil, nil, nil, nil, nil, nil, 50, data[3]
end
addon.StartScan()
event("REPLICATE_ITEM_LIST_UPDATE")
assert(addon.scanning and requests[101] == 1)
itemPrices[101] = 50
event("ITEM_DATA_LOAD_RESULT", 101, true)
assert(not addon.scanning and scanCalls == 5)
assert(#addon.disenchantResults == 2 and addon.disenchantMissingPrices == 1)
local disenchant = addon.disenchantResults[1]
assert(disenchant.itemID == 101 and disenchant.quantity == 2)
assert(disenchant.buyout == 200 and disenchant.materialNet == 342 and disenchant.profit == 142)
assert(disenchant.expectedGross == 180 and disenchant.expectedNet == 171)
assert(disenchant.materials[1].name == "Strange Dust" and disenchant.materials[1].expectedQuantity == 1.2)
assert(disenchant.materials[1].expectedValue == 120 and disenchant.materials[2].expectedValue == 60)
assert(addon.disenchantResults[2].profit == -129)
assert(addon.GetDisenchantBracket(102, 2, 2, 23, 50)[3][4] == 10939)
for _, row in ipairs(addon.results) do assert(row.itemID ~= 101) end

advance(900)
rows = { { id = 101, count = 1, buyout = 10 } }
addon.StartScan()
event("REPLICATE_ITEM_LIST_UPDATE")
assert(not addon.scanning and #addon.disenchantResults == 0 and addon.disenchantMissingPrices == 1)
print("PASS - snapshot-only quotes, eligibility, weighted material value and disenchant profit")
