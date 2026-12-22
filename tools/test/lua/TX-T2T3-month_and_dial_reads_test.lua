--!load: tools/test/lua/tx_chain_hooks.lua, main.lua, src/integrations/TaxNetworkSyncBridge.lua, src/ui/TaxHUD.lua, src/gui/TaxRfPdaGuest.lua
-- TX-T2 / TX-T3: displays and estimates read the wrong value.
-- T2: the engine has no env.currentMonth; the HUD and Esc page counted the months to the next tax
--     event from January, records were stamped month 0, the console printed "?". They now read the
--     calendar month through the period map (FS25TaxMod.getCalendarMonth), and show "-" when unknown.
-- T3: the charge scales both rates by the Economy dial; the advisory, HUD and Esc page estimates
--     and rate lines read the raw settings. They now read the scaled getters.
-- Real entries: TaxHUD:drawPanel, TaxRfPdaGuest.onShow, the update poll (advisory), taxSimulate
-- (daily record), recordExpense (ledger entry), consoleTaxStatus.

local M = FS25TaxMod
T.ok("TXT2T3 setup: module loaded", type(M) == "table")
getfenv = getfenv or function() return _G end

-- ── engine stubs ─────────────────────────────────────────────────────────────
local RENDERED = {}
RenderText = RenderText or { ALIGN_LEFT = 0, ALIGN_CENTER = 1, ALIGN_RIGHT = 2 }
function renderText(_, _, _, text) RENDERED[#RENDERED + 1] = tostring(text) end
function setTextAlignment() end
function setTextColor() end
function setTextBold() end
function setOverlayColor() end
function renderOverlay() end
TaxSettingsUI = { new = function() return { inject = function() end } end }
local nop = function() end
for _, n in ipairs({ "TaxStateLedgerBridge", "TaxMasterHUDBridge", "TaxSettingsHubBridge" }) do
    _G[n] = { register = nop, hasState = function() return false end, applyState = nop }
end

local farm = { farmId = 7, money = 1000000 }
g_farmManager = {
    getFarms = function() return { farm } end,
    getFarmById = function(_, id) if id == 7 then return farm end end,
}
local NOTES = {}
local env = { currentYear = 1, currentPeriod = 1, currentDay = 1, currentMonotonicDay = 1,
    currentDayInPeriod = 1, daysPerPeriod = 1, dayTime = 0, daylight = { latitude = 0.5 } }
local mission
mission = {
    environment = env, getFarmId = function() return 7 end, getIsServer = function() return true end,
    getIsClient = function() return true end, missionInfo = {}, addMoney = nop,
    addUpdateable = nop, removeUpdateable = nop,
    addIngameNotification = function(_, _, text) NOTES[#NOTES + 1] = text end,
}
g_currentMission = mission
M.settings.enabled = true
M.settings.showNotification = false
M.settings.taxRate = "medium"
M.settings.annualTaxRate = 0.05
M.settings.minimumBalance = 1000
Mission00.load(mission)                       -- the real onLoad: builds the HUD
local hud = M.taxHUD
T.ok("TXT2T3 setup: HUD built by the real onLoad", hud ~= nil)
hud.bgOverlay = 1
Mission00.loadMission00Finished(mission)      -- the real onMissionLoaded: arms the update poll

-- The month map is cached on hemisphere plus the ui_month1 text, so each map change bumps a
-- generation tag into the text (labels and names stay equal, the cache key changes).
local GEN = 0
local function setMap(south, none)
    GEN = GEN + 1
    g_i18n.getText = function(_, key)
        if tostring(key):match("^ui_month%d+$") then return key .. "#" .. GEN end
        return key
    end
    g_i18n.formatPeriod = function(_, p)
        if none or type(p) ~= "number" then return nil end
        local m = south and (((p + 7) % 12) + 1) or (((p + 1) % 12) + 1)
        return "ui_month" .. m .. "#" .. GEN
    end
end
local function monthOf(p, south) return south and (((p + 7) % 12) + 1) or (((p + 1) % 12) + 1) end
-- Independent expectation: months until the target month, a full year when it is this month.
local function untilM(target, cur) local d = (target - cur) % 12; return d == 0 and 12 or d end
local function wantText(m)
    local pay, adv = untilM(3, m), untilM(12, m)
    if pay <= adv then return "Next: Tax payment", pay == 1 and "Next month!" or (pay .. " months") end
    return "Next: Advisory", adv == 1 and "Next month!" or (adv .. " months")
end

-- ── readers ──────────────────────────────────────────────────────────────────
local function call(name)
    if type(M[name]) ~= "function" then return "<missing " .. name .. ">" end
    return M[name]()
end
local function drawHud() RENDERED = {}; hud:drawPanel(); return RENDERED end
local function after(list, label)
    for i, t in ipairs(list) do if t == label then return list[i + 1] end end
    return nil
end
local function hudNext()
    local r = drawHud()
    for i, t in ipairs(r) do
        if t == "Next: Tax payment:" or t == "Next: Advisory:" then return t:gsub(":$", ""), r[i + 1] end
    end
end
local function newEl()
    return setmetatable({ text = "" }, { __index = function(t, k)
        if k == "setText" then return function(self, v) self.text = v end end
        return function() end
    end })
end
local function pdaLines()
    local els = {}
    local container = { getDescendantById = function(_, id) els[id] = els[id] or newEl(); return els[id] end }
    TaxRfPdaGuest.onShow(container)
    return els
end
local function pdaNext() return pdaLines().rfFwLine5.text end
local function pdaProjected() return pdaLines().rfFwLine3.text end

-- ── T2: countdown from the real month ────────────────────────────────────────
for _, south in ipairs({ false, true }) do
    setMap(south)
    env.daylight.latitude = south and -0.5 or 0.5
    local bad = 0
    for p = 1, 12 do
        env.currentPeriod = p
        local m = monthOf(p, south)
        local label, val = wantText(m)
        local hl, hv = hudNext()
        local pl = pdaNext()
        T.ok(string.format("TXT2 A%s%d HUD countdown at period %d (month %d) is '%s: %s'", south and "S" or "N", p, p, m, label, val),
            hl == label and hv == val, string.format("HUD says '%s: %s'", tostring(hl), tostring(hv)))
        T.ok(string.format("TXT2 B%s%d Esc page countdown at period %d (month %d) is '%s: %s'", south and "S" or "N", p, p, m, label, val),
            pl == label .. ": " .. val, "page says '" .. tostring(pl) .. "'")
    end
end
setMap(false); env.daylight.latitude = 0.5
env.currentPeriod = 12  -- month 2: the payment is next month (January reading says 2 months)
T.eq("TXT2 C1 February: the HUD says the payment is next month", select(2, hudNext()), "Next month!")
T.eq("TXT2 C2 February: the Esc page says the payment is next month", pdaNext(), "Next: Tax payment: Next month!")
env.currentPeriod = 9   -- month 11: the advisory is next month
T.eq("TXT2 C3 November: the HUD names the advisory", (hudNext()), "Next: Advisory")
T.eq("TXT2 C4 November: the Esc page says the advisory is next month", pdaNext(), "Next: Advisory: Next month!")

-- Unknown month: no map (formatPeriod gives nothing) shows a dash, never a count from January.
setMap(false, true)
env.currentPeriod = 12
T.eq("TXT2 D1 no month map: getCalendarMonth is nil", call("getCalendarMonth"), nil)
T.eq("TXT2 D2 no month map: the HUD shows a dash", select(2, hudNext()), "-")
T.eq("TXT2 D3 no month map: the Esc page shows a dash", pdaNext(), "Next: Tax payment: -")
local envSaved = mission.environment; mission.environment = nil
T.eq("TXT2 D4 no environment: getCalendarMonth is nil", call("getCalendarMonth"), nil)
mission.environment = envSaved
env.currentPeriod = nil
setMap(false)
T.eq("TXT2 D5 no current period: getCalendarMonth is nil", call("getCalendarMonth"), nil)
env.currentPeriod = 10
T.eq("TXT2 D6 period 10 on the northern map is December", call("getCalendarMonth"), 12)

-- Records and the console.
local function lastHudRecord() return hud.taxHistory[1] end
env.currentPeriod = 10  -- December
M.stats.farmTax = {}
env.currentDay = 5
M:consoleTaxSimulate()
T.eq("TXT2 E1 the daily HUD record carries the calendar month (December)", lastHudRecord() and lastHudRecord().month, 12)
setMap(false, true)
env.currentDay = 6
M:consoleTaxSimulate()
T.eq("TXT2 E2 unknown month: the HUD record keeps month 0", lastHudRecord() and lastHudRecord().month, 0)
setMap(false)
local okRec = M.recordExpense(7, -250, "probe")
T.ok("TXT2 E3 recordExpense accepted", okRec == true)
local entry = M.ledger and M.ledger.farms and M.ledger.farms[7] and M.ledger.farms[7].entries[1]
T.eq("TXT2 E4 the ledger entry carries the calendar month (December)", entry and entry.month, 12)
local printed = {}
local rawPrint = print
print = function(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; printed[#printed + 1] = table.concat(t, " ") end
M:consoleTaxStatus()
print = rawPrint
local monthLine
for _, l in ipairs(printed) do if l:find("Current Month:", 1, true) then monthLine = l end end
T.eq("TXT2 E5 the console status prints the calendar month", monthLine, "Current Month:   12")

-- ── T3: estimates read the scaled rates ──────────────────────────────────────
local DIAL = 1.0
OptionScalingResolver = {
    readProfile = function() return {} end,
    resolve = function(_, _) return DIAL end,
}
M.stats.farmTax = {}
local ACC = 200000
M.stats.taxesAccumulatedAnnual = ACC
M.stats.farmTax[7] = { taxesAccumulatedAnnual = ACC, daysTaxed = 3, lastTaxYear = 0, imported = {} }
M.settings.showNotification = true
setMap(false)
env.currentDay = 1; env.dayTime = 0
env.currentPeriod = 9
M.updateable.update(1)                        -- settles the one-shot due check and the day
M.stats.taxesAccumulatedAnnual = ACC
M.stats.farmTax[7] = { taxesAccumulatedAnnual = ACC, daysTaxed = 3, lastTaxYear = 0, imported = {} }
local function advisoryNote()
    NOTES = {}
    env.currentPeriod = 9;  env.dayTime = env.dayTime + 120000; M.updateable.update(1)
    env.currentPeriod = 10; env.dayTime = env.dayTime + 120000; M.updateable.update(1)
    for _, n in ipairs(NOTES) do if n:find("Tax Advisory", 1, true) then return n end end
end
local function hudEstimate() return after(drawHud(), "Est. March payment:") end
local function money(v) return "$" .. tostring(v) end
for _, c in ipairs({ { 1.0, 0.05 }, { 2.0, 0.10 }, { 0.4, 0.02 } }) do
    DIAL = c[1]
    local want = math.floor(ACC * c[2])
    local note = advisoryNote()
    T.ok(string.format("TXT3 A%g advisory at dial %g estimates %s", c[1], c[1], money(want)),
        note ~= nil and note:find("Est. March payment " .. money(want) .. " ", 1, true) ~= nil, tostring(note))
    T.eq(string.format("TXT3 B%g HUD estimate at dial %g", c[1], c[1]), hudEstimate(), "-" .. money(want))
    T.eq(string.format("TXT3 C%g Esc page projection at dial %g", c[1], c[1]), pdaProjected(), "Projected March payment: " .. money(want))
    local r = drawHud()
    local annualLine
    for _, t in ipairs(r) do if t:find("^Annual Rate") then annualLine = t end end
    T.eq(string.format("TXT3 D%g HUD annual-rate line at dial %g", c[1], c[1]), annualLine, string.format("Annual Rate: %g%%", c[2] * 100))
    local hint = pdaLines().rfFwHint.text
    T.ok(string.format("TXT3 E%g Esc page hint shows daily %g%% and March %g%% at dial %g", c[1], 2 * c[1], c[2] * 100, c[1]),
        hint:find(string.format("(%g%%)", 2 * c[1]), 1, true) ~= nil and hint:find(string.format("March rate: %g%%", c[2] * 100), 1, true) ~= nil, hint)
    local rl
    for _, t in ipairs(r) do if t:find("^Rate: ") then rl = t end end
    T.eq(string.format("TXT3 F%g HUD rate line at dial %g", c[1], c[1]), rl, string.format("Rate: medium (%g%%)", 2 * c[1]))
end
-- The displays agree with what the March charge takes (one source: the getter).
DIAL = 2.0
T.near("TXT3 G1 getAnnualTaxRate follows the dial", call("getAnnualTaxRate"), 0.10, 1e-9)
T.near("TXT3 G2 getTaxRate follows the dial", call("getTaxRate"), 0.04, 1e-9)
DIAL = 1.0
-- No SettingsHub: standalone numbers do not change.
OptionScalingResolver = nil
T.near("TXT3 H1 no resolver: annual rate is the setting", call("getAnnualTaxRate"), 0.05, 1e-9)
T.eq("TXT3 H2 no resolver: HUD estimate is the plain 5%", hudEstimate(), "-" .. money(math.floor(ACC * 0.05)))

-- ── T2: the NetworkSync client stamps its HUD record with the calendar month ─
local N = TaxNetworkSyncBridge
T.ok("TXT2 I0 bridge loaded", type(N) == "table" and type(N._onReadState) == "function")
if type(N) == "table" and type(N._onReadState) == "function" then
    local isServerSaved = isServer
    isServer = function() return false end
    setMap(false); env.currentPeriod = 10   -- December
    N._ownSeen = nil
    local function wire(acc)
        return { N.VERSION, true, "medium", math.floor(0.05 * N.RATE_SCALE + 0.5), 0, 1000, 12, 3, 0, 0,
                 1, 7, acc, 1, 0, 0, 0, 0 }
    end
    hud.taxHistory = {}
    N._onReadState(wire(1000))      -- first apply: nothing recorded
    N._onReadState(wire(1500))      -- the farm's accumulator grew: one record
    T.eq("TXT2 I1 the client HUD record carries the calendar month (December)", hud.taxHistory[1] and hud.taxHistory[1].month, 12)
    setMap(false, true)
    N._onReadState(wire(1900))
    T.eq("TXT2 I2 unknown month: the client HUD record keeps month 0", hud.taxHistory[1] and hud.taxHistory[1].month, 0)
    isServer = isServerSaved
end
