--!load: main.lua, src/ui/TaxHUD.lua, src/gui/TaxGuideDialog.lua, src/gui/TaxRfPdaGuest.lua
--!text: MOD_DESC modDesc.xml
-- TX-A2 labels: with the daily charge scaled by days per month (#75), the 1%, 2% and 3% rate is
-- what one game MONTH charges, not one day. Every screen that states the rate says so. Goes
-- through the real HUD panel, Esc page, console commands and the shipped texts.

local M = FS25TaxMod
T.ok("TXL setup: modules loaded", type(M) == "table" and type(TaxHUD) == "table" and type(TaxRfPdaGuest) == "table")

local LEVELS = { low = 1, medium = 2, high = 3 }
local farm = { farmId = 7, money = 100000 }
g_farmManager = { getFarms = function() return { farm } end, getFarmById = function() return farm end }
local env = { currentYear = 1, currentPeriod = 1, currentDay = 1, currentMonotonicDay = 1,
    currentDayInPeriod = 1, daysPerPeriod = 1, dayTime = 0, daylight = { latitude = 0.5 } }
g_currentMission = { environment = env, getFarmId = function() return 7 end, getIsServer = function() return true end,
    addMoney = function() end, missionInfo = {} }
M.settings.enabled = true
M.settings.showNotification = false
M.settings.showStatistics = false
M.settings.minimumBalance = 1000

-- What the label claims: one month of real daily charges adds this share of the balance.
for level, pct in pairs(LEVELS) do
    M.settings.taxRate = level
    for _, d in ipairs({ 1, 3, 15, 28 }) do
        env.daysPerPeriod = d
        M.stats.taxesAccumulatedAnnual = 0
        M.stats.farmTax = { [7] = { taxesAccumulatedAnnual = 0, daysTaxed = 0, lastTaxYear = 0, imported = {} } }
        for _ = 1, d do M:consoleTaxSimulate() end
        T.ok(string.format("TXL M %s: one month of %d days accrues %d%% of the balance", level, d, pct),
            math.abs(M.stats.farmTax[7].taxesAccumulatedAnnual - pct * 1000) <= d)
    end
end

-- HUD: the real drawPanel, with rendering captured.
local RENDERED = {}
function renderText(_, _, _, text) RENDERED[#RENDERED + 1] = tostring(text) end
for _, name in ipairs({ "setTextBold", "setTextAlignment", "setTextColor", "renderOverlay", "setOverlayColor", "createImageOverlay" }) do
    _G[name] = function() return 1 end
end
RenderText = { ALIGN_LEFT = 0, ALIGN_RIGHT = 2, ALIGN_CENTER = 1 }
local hud = TaxHUD.new(M)
hud.divider = function() end
hud.drawRect = function() end
env.daysPerPeriod = 3
for level, pct in pairs(LEVELS) do
    M.settings.taxRate = level
    RENDERED = {}
    hud:drawPanel()
    local want, found = string.format("Rate: %s (%d%%/month)", level, pct), false
    for _, t in ipairs(RENDERED) do if t == want then found = true end end
    T.ok("TXL H HUD says '" .. want .. "'", found, table.concat(RENDERED, " | "))
end

-- Esc page: the real onShow. No l10n stubbed, so the code's own fallback texts are used.
local function element()
    return setmetatable({ text = "" }, { __index = function(_, k)
        if k == "setText" then return function(self, v) self.text = v end end
        if k == "getDescendantById" then return nil end
        return function() end
    end })
end
local els = {}
local container = { getDescendantById = function(_, id) els[id] = els[id] or element(); return els[id] end }
g_taxManager = M
g_TaxManager = M
g_currentMission.taxManager = M
for level, pct in pairs(LEVELS) do
    M.settings.taxRate = level
    els = {}
    TaxRfPdaGuest.onShow(container)
    local hint = els.rfFwHint and els.rfFwHint.text or ""
    local want = string.format("Monthly rate: %s (%d%%)", level, pct)
    T.ok("TXL E Esc summary line starts '" .. want .. "'", hint:sub(1, #want) == want, hint)
end

-- Console: the real commands.
local OUT = {}
local realPrint = print
local function capture(fn)
    OUT = {}
    print = function(s) OUT[#OUT + 1] = tostring(s) end
    local ok, err = pcall(fn)
    print = realPrint
    if not ok then OUT[#OUT + 1] = "ERROR " .. tostring(err) end
    return table.concat(OUT, "\n")
end
for level, pct in pairs(LEVELS) do
    local set = capture(function() M:consoleTaxRate(level) end)
    T.ok("TXL C taxRate " .. level .. " prints a monthly rate",
        set:find("Tax rate: " .. level .. " %(" .. pct .. "%.?0?%% a month%)") ~= nil, set)
    local status = capture(function() M:consoleTaxStatus() end)
    T.ok("TXL C taxStatus at " .. level .. " prints a monthly rate",
        status:find("Tax Rate:        " .. level .. " %(" .. pct .. "%.?0?%% a month%)") ~= nil, status)
end
local help = capture(function() M:consoleCommandTax() end)
T.ok("TXL C help gives the daily-charge command its monthly levels", help:find("low=1%  medium=2%  high=3% a month", 1, true) ~= nil, help)
T.ok("TXL C help keeps the March levels apart", help:find("low=2%  medium=5%  high=10% in March", 1, true) ~= nil, help)

-- Field guide: the rows the dialog paints.
local guide = {}
for _, page in ipairs(TaxGuideDialog.PAGE_CONTENT) do
    for _, row in ipairs(page) do guide[#guide + 1] = row.v end
end
guide = table.concat(guide, " "):gsub("%s+", " ")
T.ok("TXL G guide: Tax Rate sets the monthly share", guide:find("Tax Rate sets the monthly share", 1, true) ~= nil)
T.ok("TXL G guide: a part is added each day", guide:find("A part of it is added to the bill each day", 1, true) ~= nil)
T.ok("TXL G guide: the summary line shows the monthly rate", guide:find("the monthly rate, the March rate", 1, true) ~= nil)
T.ok("TXL G guide: no 'daily rate' or 'daily share' left", guide:lower():find("daily rate") == nil
    and guide:lower():find("daily share") == nil and guide:find("daily one") == nil)

-- Shipped texts (modDesc.xml), every language entry.
local xml = MOD_DESC
for _, stale in ipairs({ "Daily rate", "Daily tax rate", "Täglicher Steuersatz", "Taux d'imposition quotidien",
        "Tasa impositiva diaria", "Aliquota fiscale giornaliera", "Dzienna stawka", "Щоденна ставка", "Daglig skattesats" }) do
    T.ok("TXL X modDesc no longer says '" .. stale .. "'", xml:find(stale, 1, true) == nil)
end
local block = xml:match('<text name="tm_taxrate_long">(.-)</text>') or ""
local MONTHLY = { en = "Monthly", de = "Monatlicher", fr = "mensuel", es = "mensual", it = "mensile",
    pl = "Miesięczna", uk = "Місячна", cz = "Monthly", br = "Monthly", ru = "Monthly", da = "Månedlig" }
local seen = 0
for lang, body in block:gmatch("<(%a%a)>(.-)</%1>") do
    seen = seen + 1
    T.ok("TXL X settings tooltip [" .. lang .. "] says monthly", MONTHLY[lang] ~= nil and body:find(MONTHLY[lang], 1, true) ~= nil, body)
end
T.eq("TXL X settings tooltip has 11 languages", seen, 11)
local desc = xml:match("<description>(.-)</description>", (xml:find("</version>", 1, true))) or ""
local DESC = { en = "monthly tax rate", de = "monatliche Steuersatzstufen", fr = "taux d'imposition mensuel",
    es = "tasa impositiva mensual", it = "aliquota fiscale mensile", pl = "miesięcznych stawek" }
for lang, word in pairs(DESC) do
    local body = desc:match("<" .. lang .. ">(.-)</" .. lang .. ">") or ""
    T.ok("TXL X mod description [" .. lang .. "] says the levels are monthly", body:find(word, 1, true) ~= nil)
end
