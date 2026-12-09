local _, addon = ...

local AH = C_AuctionHouse
local Items = C_Item
local cooldown = 15 * 60
local addonEvent = CreateFrame("Frame")

addon.results = {}
addon.disenchantResults = {}
addon.status = "打开拍卖行后点击扫描。"

local function setStatus(text)
    addon.status = text
    if addon.OnUpdate then
        addon.OnUpdate()
    end
end

function addon.SortResults(rows, field, ascending)
    table.sort(rows, function(a, b)
        if a[field] ~= b[field] then
            if ascending then return a[field] < b[field] end
            return a[field] > b[field]
        end
        if a.profit ~= b.profit then return a.profit > b.profit end
        return a.index < b.index
    end)
end

local function finish(scan)
    addon.scanning = nil
    addon.results = scan.results
    addon.disenchantResults, addon.disenchantMissingPrices =
        addon.PriceDisenchants(scan.disenchantCandidates, scan.materialQuotes)
    addon.snapshotAt = scan.snapshotAt
    addon.skipped = scan.skipped
    setStatus(("已读取 %d 条快照记录，%d 条缺少挂单或售价数据。"):format(scan.total, scan.skipped))
end

local function addPricedRow(scan, row)
    local name, link, quality, level, _, _, _, _, _, _, vendorPrice, classID =
        Items.GetItemInfo(row.link or row.itemID)
    if type(vendorPrice) ~= "number" then return false end

    row.name = row.name or name
    row.link = row.link or link
    local vendorTotal = vendorPrice * row.quantity
    if vendorTotal > row.buyout then
        row.vendorPrice = vendorPrice
        row.vendorTotal = vendorTotal
        row.profit = vendorTotal - row.buyout
        scan.results[#scan.results + 1] = row
    end
    row.disenchantBracket = addon.GetDisenchantBracket(row.itemID, classID, quality, level, vendorPrice)
    if row.disenchantBracket then
        scan.disenchantCandidates[#scan.disenchantCandidates + 1] = row
    end
    return true
end

local function readRow(scan, index)
    local name, _, quantity, _, _, _, _, _, _, buyout, _, _, _, seller, fullSeller, _, itemID =
        AH.GetReplicateItemInfo(index)

    if buyout == 0 then return end
    if type(buyout) ~= "number" or buyout < 0 or type(quantity) ~= "number" or quantity <= 0
        or type(itemID) ~= "number" or itemID <= 0 then
        scan.skipped = scan.skipped + 1
        return
    end
    if (fullSeller and fullSeller ~= "" and fullSeller == scan.playerFullName)
        or ((not fullSeller or fullSeller == "") and seller and seller == scan.playerName) then
        return
    end

    if addon.disenchantData.names[itemID] then
        local price = math.floor(buyout / quantity)
        local oldQuote = scan.materialQuotes[itemID]
        if price > 0 and (not oldQuote or price < oldQuote.price) then
            scan.materialQuotes[itemID] = { price = price, name = name }
        end
    end

    local row = {
        index = index,
        itemID = itemID,
        link = AH.GetReplicateItemLink(index),
        name = name,
        seller = fullSeller and fullSeller ~= "" and fullSeller or seller,
        quantity = quantity,
        buyout = buyout,
    }
    if addPricedRow(scan, row) then return end

    local waiting = scan.pending[itemID]
    if not waiting then
        if scan.requested[itemID] or (Items.DoesItemExistByID and not Items.DoesItemExistByID(itemID)) then
            scan.skipped = scan.skipped + 1
            return
        end
        scan.pending[itemID] = { row }
        scan.pendingCount = scan.pendingCount + 1
        scan.requested[itemID] = true
        Items.RequestLoadItemDataByID(itemID)
    else
        waiting[#waiting + 1] = row
        scan.pendingCount = scan.pendingCount + 1
    end
end

local function readBatch(scan, offset)
    if addon.scanning ~= scan then return end
    local nextOffset = math.min(offset + 250, scan.total)
    for index = offset, nextOffset - 1 do
        readRow(scan, index)
    end

    if nextOffset < scan.total then
        setStatus(("读取拍卖行快照 %d / %d…"):format(nextOffset, scan.total))
        C_Timer.After(0.01, function() readBatch(scan, nextOffset) end)
    else
        scan.captured = true
        if scan.pendingCount == 0 then
            finish(scan)
            return
        end
        setStatus("正在读取物品资料与 NPC 售价…")
        C_Timer.After(10, function()
            if addon.scanning == scan then
                scan.skipped = scan.skipped + scan.pendingCount
                finish(scan)
            end
        end)
    end
end

function addon.StartScan()
    if addon.scanning then return end
    if not addon.auctionOpen then
        setStatus("请先打开拍卖行。")
        return
    end
    if not (AH and AH.ReplicateItems and AH.GetNumReplicateItems and AH.GetReplicateItemInfo
        and AH.GetReplicateItemLink and AH.IsThrottledMessageSystemReady
        and Items and Items.GetItemInfo and Items.RequestLoadItemDataByID) then
        setStatus("当前客户端缺少永恒服拍卖行或物品接口。")
        return
    end

    if type(AHArbitrageDB) ~= "table" then AHArbitrageDB = {} end
    local now = GetServerTime()
    local lastRequest = tonumber(AHArbitrageDB.lastRequest) or 0
    local remaining = cooldown - (now - lastRequest)
    if lastRequest > 0 and remaining > 0 then
        setStatus(("全量扫描冷却中，还需 %d 分 %02d 秒。"):format(math.floor(remaining / 60), remaining % 60))
        return
    end
    if not AH.IsThrottledMessageSystemReady() then
        setStatus("拍卖行正在限流，请稍后手动扫描。")
        return
    end

    local player, realm = UnitFullName("player")
    if not realm or realm == "" then realm = GetNormalizedRealmName() end
    local scan = {
        playerName = player,
        playerFullName = player and realm and player .. "-" .. realm,
        results = {},
        disenchantCandidates = {},
        materialQuotes = {},
        pending = {},
        requested = {},
        pendingCount = 0,
        skipped = 0,
    }
    addon.scanning = scan
    AHArbitrageDB.lastRequest = now
    setStatus("等待拍卖行返回全量快照…")
    if not pcall(AH.ReplicateItems) then
        addon.scanning = nil
        setStatus("客户端拒绝了扫描请求。请在冷却结束后手动重试。")
        return
    end
    C_Timer.After(30, function()
        if addon.scanning == scan and not scan.snapshotAt then
            addon.scanning = nil
            setStatus("拍卖行未返回快照。若刚用其他插件扫描过，请等待服务端冷却。")
        end
    end)
end

addonEvent:RegisterEvent("AUCTION_HOUSE_SHOW")
addonEvent:RegisterEvent("AUCTION_HOUSE_CLOSED")
addonEvent:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
addonEvent:RegisterEvent("ITEM_DATA_LOAD_RESULT")
addonEvent:SetScript("OnEvent", function(_, event, itemID, success)
    local scan = addon.scanning
    if event == "AUCTION_HOUSE_SHOW" then
        addon.auctionOpen = true
        setStatus("可以扫描。服务器对全量快照设有冷却。")
    elseif event == "AUCTION_HOUSE_CLOSED" then
        addon.auctionOpen = false
        addon.scanning = nil
        setStatus(scan and "拍卖行已关闭，扫描已结束。" or "拍卖行已关闭。")
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" and scan and not scan.snapshotAt then
        scan.snapshotAt = GetServerTime()
        scan.total = AH.GetNumReplicateItems()
        readBatch(scan, 0)
    elseif event == "ITEM_DATA_LOAD_RESULT" and scan and scan.pending[itemID] then
        local waiting = scan.pending[itemID]
        scan.pending[itemID] = nil
        scan.pendingCount = scan.pendingCount - #waiting
        for _, row in ipairs(waiting) do
            if not success or not addPricedRow(scan, row) then
                scan.skipped = scan.skipped + 1
            end
        end
        if scan.captured and scan.pendingCount == 0 then finish(scan) end
    end
end)
