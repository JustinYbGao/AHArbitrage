local frames = {}
local methods = {}

function methods:SetScript(event, handler) self.scripts[event] = handler end
function methods:SetText(text) self.text = text end
function methods:SetNumber(number) self.number = number end
function methods:GetNumber() return self.number end
function methods:GetName() return self.name end
function methods:SetEnabled(enabled) self.enabled = enabled end
function methods:GetWidth() return 1600 end
function methods:GetHeight() return 900 end
function methods:SetFocus() self.focused = true end
function methods:HighlightText() self.highlighted = true end
function methods:IsShown() return self.shown end
function methods:Hide() self:SetShown(false) end
function methods:SetShown(shown)
    local wasShown = self.shown
    self.shown = shown
    if shown and not wasShown and self.scripts.OnShow then self.scripts.OnShow() end
end

local function noop() end
local function object(fields)
    fields.scripts = {}
    return setmetatable(fields, { __index = function(_, key) return methods[key] or noop end })
end

function methods:CreateFontString()
    local fontString = object({})
    self.labels[#self.labels + 1] = fontString
    return fontString
end

function methods:CreateTexture() return object({}) end

function CreateFrame(kind, name, parent, template)
    local frame = object({ kind = kind, name = name, parent = parent, template = template, shown = true, labels = {} })
    frames[#frames + 1] = frame
    return frame
end

UIParent = object({})
UISpecialFrames, SlashCmdList = {}, {}
tinsert, date = table.insert, os.date

local addon = {}
assert(loadfile("Scanner.lua"))("AHArbitrage", addon)
local clicks = 0
addon.StartScan = function() clicks = clicks + 1 end
addon.auctionOpen, addon.snapshotAt = true, 1000
for index = 1, 13 do
    addon.results[index] = {
        index = index, name = "Item " .. index, seller = "Seller " .. index, quantity = 14 - index,
        buyout = 100, vendorPrice = 100 + index * 10, vendorTotal = 100 + index * 10, profit = index * 10,
    }
end
addon.disenchantResults = {
    {
        index = 14, name = "Disenchant item", link = "item:14", quantity = 2, buyout = 100,
        expectedGross = 132, expectedNet = 125.4, materialNet = 250, profit = 150,
        materials = { { name = "Dust", chance = 80, low = 1, high = 2, expectedQuantity = 1.2, expectedValue = 132 } },
    },
    {
        index = 15, name = "Costlier item", quantity = 2, buyout = 350,
        expectedGross = 132, expectedNet = 125.4, materialNet = 250, profit = -100,
    },
}
addon.disenchantMissingPrices = 2
assert(loadfile("Panel.lua"))("AHArbitrage", addon)

local function buttonNamed(caption)
    for _, frame in ipairs(frames) do
        if frame.kind == "Button" and frame.template == "UIPanelButtonTemplate"
            and frame.labels[1].text:find(caption, 1, true) == 1 then
            return frame
        end
    end
    error("button missing: " .. caption)
end

local lines, edits = {}, {}
for _, frame in ipairs(frames) do
    if frame.kind == "Button" and rawget(frame, "parent") and not rawget(frame, "template") then
        lines[#lines + 1] = frame
    elseif frame.kind == "EditBox" then
        edits[#edits + 1] = frame
    end
end

SlashCmdList.AHARBITRAGE()
assert(lines[1].row.name == "Item 13" and lines[12].row.name == "Item 2")
buttonNamed("下一页").scripts.OnClick()
assert(lines[1].row.name == "Item 1" and not lines[2]:IsShown())
buttonNamed("数量").scripts.OnClick()
assert(lines[1].row.name == "Item 1")
buttonNamed("数量").scripts.OnClick()
assert(lines[1].row.name == "Item 13")
edits[1]:SetNumber(120)
edits[1].scripts.OnEnterPressed(edits[1])
assert(lines[2].row.name == "Item 12" and not lines[3]:IsShown())
lines[1].scripts.OnClick(lines[1])
assert(edits[2].text == "Item 13" and edits[2].focused and edits[2].highlighted)
assert(clicks == 0)
buttonNamed("扫描拍卖行").scripts.OnClick()
assert(clicks == 1)
addon.auctionOpen = false
addon.OnUpdate()
assert(not buttonNamed("扫描拍卖行").enabled)
buttonNamed("分解套利").scripts.OnClick()
assert(lines[1].row.name == "Disenchant item" and not lines[2]:IsShown())
assert(lines[1].cells[4].text == "0金01银25铜")
assert(lines[1].cells[6].text == "0金02银50铜")
local breakdown
GameTooltip = object({})
function GameTooltip:AddDoubleLine(left, right) breakdown = { left, right } end
lines[1].scripts.OnEnter(lines[1])
assert(breakdown[1] == "Dust   80%   x1-2" and breakdown[2] == "E[qty] 1.20   0g 01s 32c")
lines[1].scripts.OnClick(lines[1])
local expectedValues
for _, frame in ipairs(frames) do
    for _, label in ipairs(frame.labels) do
        if tostring(label.text):find("单件分解期望", 1, true) == 1 then
            expectedValues = label.text
        end
    end
end
assert(expectedValues == "单件分解期望    税前 0金01银32铜    税后 0金01银25铜")
edits[1]:SetNumber(0)
edits[1].scripts.OnEnterPressed(edits[1])
assert(not lines[2]:IsShown())
buttonNamed("显示全部估算").scripts.OnClick()
assert(lines[2].row.name == "Costlier item" and lines[2].cells[7].text == "-0金01银00铜")
edits[1]:SetNumber(120)
edits[1].scripts.OnEnterPressed(edits[1])
assert(not lines[2]:IsShown())
buttonNamed("商人套利").scripts.OnClick()
assert(lines[1].row.name == "Item 13" and lines[2].row.name == "Item 12")
assert(clicks == 1)
print("PASS 3 - slash command, pagination, sorting, filtering, manual search handoff")
