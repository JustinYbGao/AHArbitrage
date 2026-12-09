local _, addon = ...

local WIDTH, HEIGHT = 946, 518
local PAGE_SIZE = 12
local fontPath = "Interface\\AddOns\\AHArbitrage\\Fonts\\AHArbitrageCN.ttf"

local panel = CreateFrame("Frame", "AHArbitragePanel", UIParent, "BackdropTemplate")
panel:SetSize(WIDTH, HEIGHT)
panel:SetPoint("CENTER")
panel:SetFrameStrata("DIALOG")
panel:SetClampedToScreen(true)
panel:EnableMouse(true)
panel:SetMovable(true)
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", panel.StartMoving)
panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
panel:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
})
panel:SetBackdropColor(0.055, 0.066, 0.084, 0.98)
panel:SetBackdropBorderColor(0.36, 0.40, 0.47, 1)
panel:Hide()
tinsert(UISpecialFrames, panel:GetName())

local function label(parent, x, y, text, width, size, nativeFont)
    local line = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    line:SetPoint("TOPLEFT", x, -y)
    if width then
        line:SetWidth(width)
        line:SetWordWrap(false)
    end
    line:SetJustifyH("LEFT")
    if not nativeFont then
        line:SetFont(fontPath, size or 13, "")
    end
    line:SetText(text)
    return line
end

local function button(x, y, width, text, onClick)
    local control = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    control:SetPoint("TOPLEFT", x, -y)
    control:SetSize(width, 24)
    local caption = label(control, 0, 0, text)
    caption:ClearAllPoints()
    caption:SetPoint("CENTER")
    control:SetScript("OnClick", onClick)
    return control, caption
end

local function editBox(x, y, width)
    local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    box:SetSize(width, 24)
    box:SetPoint("TOPLEFT", x, -y)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    return box
end

local function money(copper, tooltip)
    copper = math.floor(copper + 0.5)
    local sign = copper < 0 and "-" or ""
    copper = math.abs(copper)
    local format = tooltip and "%dg %02ds %02dc" or "%d金%02d银%02d铜"
    return sign .. format:format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local title = label(panel, 20, 15, "拍卖行 · 套利扫描", nil, 20)
title:SetTextColor(1, 0.83, 0.43)
CreateFrame("Button", nil, panel, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -4, -4)

local scanButton = button(20, 45, 106, "扫描拍卖行", addon.StartScan)
label(panel, 146, 49, "最低利润（铜）")
local minProfitBox = editBox(249, 45, 105)
minProfitBox:SetNumeric(true)
minProfitBox:SetMaxLetters(10)
minProfitBox:SetNumber(0)
label(panel, 370, 49, "回车筛选")
local status = label(panel, 20, 81, "", WIDTH - 40)
local summary = label(panel, 20, 104, "", WIDTH - 40)

local columns = {
    { name = "物品", x = 20, width = 225 },
    { name = "数量", x = 252, width = 68, field = "quantity" },
    { name = "AH均价", x = 324, width = 99 },
    { name = "NPC单价", x = 430, width = 99 },
    { name = "整组买入", x = 536, width = 99 },
    { name = "整组卖出", x = 642, width = 99 },
    { name = "总利润", x = 748, width = 103, field = "profit" },
    { name = "利润率", x = 858, width = 68 },
}

local page, minProfit = 1, 0
local sortKey, ascending = "profit", false
local view, rows = {}, {}
local showDisenchant, allEstimates = false, false
local source
local refresh, rebuild

local estimatesButton
local estimatesCaption
estimatesButton, estimatesCaption = button(490, 45, 135, "显示全部估算", function()
    allEstimates = not allEstimates
    estimatesCaption:SetText(allEstimates and "只看盈利" or "显示全部估算")
    page = 1
    rebuild()
end)
local vendorTab = button(645, 45, 116, "商人套利", function()
    showDisenchant = false
    addon.OnUpdate()
end)
local disenchantTab = button(769, 45, 116, "分解套利", function()
    showDisenchant = true
    addon.OnUpdate()
end)

for _, column in ipairs(columns) do
    if column.field then
        local _, caption = button(column.x - 5, 128, column.width - 3, column.name, function()
            if sortKey == column.field then
                ascending = not ascending
            else
                sortKey, ascending = column.field, false
            end
            page = 1
            rebuild()
        end)
        column.caption = caption
    else
        local header = label(panel, column.x, 133, column.name)
        header:SetTextColor(0.71, 0.78, 0.87)
        column.header = header
    end
end

local previous = button(20, 419, 70, "上一页", function()
    page = page - 1
    refresh()
end)
local nextPage = button(96, 419, 70, "下一页", function()
    page = page + 1
    refresh()
end)
local pageLabel = label(panel, 181, 424, "")
label(panel, 293, 424, "物品名")
local search = editBox(349, 419, 280)
search:SetScript("OnEnterPressed", search.ClearFocus)
local seller = label(panel, 641, 424, "", 285, 12)
label(panel, 20, 452, "点击物品名后复制，到原生拍卖行搜索。成交前核对数量、价格和卖家。")
local disenchantNote = label(panel, 20, 473, "", WIDTH - 40)
disenchantNote:SetTextColor(1, 0.83, 0.43)
local simulation = label(panel, 20, 494, "", WIDTH - 40)

for index = 1, PAGE_SIZE do
    local line = CreateFrame("Button", nil, panel)
    line:SetSize(WIDTH - 32, 21)
    line:SetPoint("TOPLEFT", 16, -(154 + (index - 1) * 22))
    if index % 2 == 0 then
        local stripe = line:CreateTexture(nil, "BACKGROUND")
        stripe:SetAllPoints()
        stripe:SetColorTexture(1, 1, 1, 0.035)
    end
    line:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    line.cells = {}
    for columnIndex, column in ipairs(columns) do
        line.cells[columnIndex] = label(line, column.x - 16, 3, "", column.width, 12, columnIndex == 1)
    end
    line.cells[7]:SetTextColor(0.51, 0.88, 0.65)
    line:SetScript("OnEnter", function(self)
        local row = self.row
        if row and row.link then
            GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
            GameTooltip:SetHyperlink(row.link)
            if row.materials then
                for _, material in ipairs(row.materials) do
                    local count = material.low == material.high and tostring(material.low)
                        or ("%d-%d"):format(material.low, material.high)
                    GameTooltip:AddDoubleLine(
                        ("%s   %d%%   x%s"):format(material.name, material.chance, count),
                        ("E[qty] %.2f   %s"):format(material.expectedQuantity, money(material.expectedValue, true)))
                end
            end
            GameTooltip:Show()
        end
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide() end)
    line:SetScript("OnClick", function(self)
        local row = self.row
        search:SetText(row.name)
        search:SetFocus()
        search:HighlightText()
        seller:SetText("卖家 " .. ((row.seller and row.seller ~= "") and row.seller or "未返回"))
        if showDisenchant then
            simulation:SetText(("单件分解期望    税前 %s    税后 %s"):format(
                money(row.expectedGross), money(row.expectedNet)))
        end
    end)
    rows[index] = line
end

refresh = function()
    local pageCount = math.max(1, math.ceil(#view / PAGE_SIZE))
    page = math.max(1, math.min(page, pageCount))
    pageLabel:SetText(("%d / %d 页"):format(page, pageCount))
    previous:SetEnabled(page > 1)
    nextPage:SetEnabled(page < pageCount)
    simulation:SetText("点击装备查看单件分解期望。")
    for index, line in ipairs(rows) do
        local row = view[(page - 1) * PAGE_SIZE + index]
        line.row = row
        line:SetShown(row ~= nil)
        if row then
            local unitValue, totalValue = row.vendorPrice, row.vendorTotal
            if showDisenchant then
                totalValue = row.materialNet
                unitValue = row.expectedNet
            end
            line.cells[1]:SetText(row.name)
            line.cells[2]:SetText(row.quantity)
            line.cells[3]:SetText(money(row.buyout / row.quantity))
            line.cells[4]:SetText(money(unitValue))
            line.cells[5]:SetText(money(row.buyout))
            line.cells[6]:SetText(money(totalValue))
            line.cells[7]:SetText(money(row.profit))
            line.cells[8]:SetText(("%.1f%%"):format(100 * row.profit / row.buyout))
        end
    end
end

rebuild = function()
    view = {}
    local quantity, cost, profit = 0, 0, 0
    local cutoff = math.max(1, minProfit)
    if showDisenchant and allEstimates and minProfit == 0 then cutoff = -math.huge end
    for _, row in ipairs(source) do
        if row.profit >= cutoff then
            view[#view + 1] = row
            quantity = quantity + row.quantity
            cost = cost + row.buyout
            profit = profit + row.profit
        end
    end
    addon.SortResults(view, sortKey, ascending)
    for _, column in ipairs(columns) do
        if column.caption then
            local arrow = column.field == sortKey and (ascending and " ↑" or " ↓") or ""
            column.caption:SetText(column.name .. arrow)
        end
    end
    if addon.snapshotAt then
        summary:SetText(("快照 %s    %d 条 / %d 件    买入 %s    预计净利 %s"):format(
            date("%m-%d %H:%M:%S", addon.snapshotAt), #view, quantity, money(cost), money(profit)))
    else
        summary:SetText("暂无拍卖行快照")
    end
    refresh()
end

minProfitBox:SetScript("OnEnterPressed", function(self)
    minProfit = self:GetNumber()
    self:ClearFocus()
    page = 1
    rebuild()
end)

addon.OnUpdate = function()
    if not panel:IsShown() then return end
    status:SetText(addon.status)
    scanButton:SetEnabled(addon.auctionOpen and not addon.scanning)
    vendorTab:SetEnabled(showDisenchant)
    disenchantTab:SetEnabled(not showDisenchant)
    estimatesButton:SetShown(showDisenchant)
    disenchantNote:SetShown(showDisenchant)
    simulation:SetShown(showDisenchant)
    local results = showDisenchant and addon.disenchantResults or addon.results
    if source ~= results then
        source = results
        columns[4].header:SetText(showDisenchant and "单件材料净值" or columns[4].name)
        columns[6].header:SetText(showDisenchant and "整组材料净值" or columns[6].name)
        if showDisenchant then
            disenchantNote:SetText(("经典掉率估算 · 扣 5%% 阵营成交费 · %d 条因缺材料报价略过"):format(
                addon.disenchantMissingPrices or 0))
        end
        page = 1
        search:SetText("")
        seller:SetText("")
        rebuild()
    end
end

panel:SetScript("OnShow", function()
    panel:SetScale(math.min(1, (UIParent:GetWidth() - 24) / WIDTH, (UIParent:GetHeight() - 24) / HEIGHT))
    addon.OnUpdate()
end)

SLASH_AHARBITRAGE1 = "/aharbitrage"
SLASH_AHARBITRAGE2 = "/aha"
SlashCmdList.AHARBITRAGE = function()
    panel:SetShown(not panel:IsShown())
end
