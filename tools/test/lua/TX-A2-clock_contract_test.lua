--!load: main.lua
-- TX-A2 clock contract: the daily accrual is scaled by REFERENCE_DAYS_PER_PERIOD (15) /
-- daysPerPeriod, so a whole game year (12 months of D days, one charge per day) accrues the
-- same total at 1, 3, 15 and 28 days per month. Drives the real daily entry
-- (FS25TaxMod:consoleTaxSimulate -> applyDailyTax) and the real cash-bill reader.

local M = FS25TaxMod
T.ok("TXA2 setup: module loaded", type(M) == "table")

local farm = { farmId = 7, money = 100000 }
g_farmManager = {
    getFarms = function() return { farm } end,
    getFarmById = function(_, id) if id == 7 then return farm end end,
}
local env = { currentYear = 1, currentPeriod = 1, currentDay = 1, currentMonotonicDay = 1,
    currentDayInPeriod = 1, daysPerPeriod = 1, dayTime = 0, daylight = { latitude = 0.5 } }
g_currentMission = {
    environment = env, getFarmId = function() return nil end, getIsServer = function() return true end,
    addMoney = function() end, missionInfo = {},
}
M.settings.enabled = true
M.settings.showNotification = false
M.settings.taxRate = "medium"      -- 2% of cash per reference day
M.settings.minimumBalance = 1000

local function yearAccrual(d)
    env.daysPerPeriod = d
    M.stats.taxesAccumulatedAnnual = 0
    M.stats.farmTax = { [7] = { taxesAccumulatedAnnual = 0, daysTaxed = 0, lastTaxYear = 0, imported = {} } }
    for _ = 1, 12 * d do M:consoleTaxSimulate() end
    return M.stats.farmTax[7].taxesAccumulatedAnnual
end
-- 2% per day at 1 day per month x 12 days = 0.24 x cash, at every setting (floored per day).
for _, d in ipairs({ 1, 3, 15, 28 }) do
    local got = yearAccrual(d)
    local want = 24000
    T.ok(string.format("TXA2 A%d game year at %d days per month accrues 0.24x cash (got %d)", d, d, got),
        math.abs(got - want) <= 12 * d)
end
T.eq("TXA2 B1 one day at 1 day per month charges 2% of cash (as before)", (function() env.daysPerPeriod = 1
    M.stats.farmTax = {}; M.stats.taxesAccumulatedAnnual = 0; M:consoleTaxSimulate(); return M.stats.farmTax[7].taxesAccumulatedAnnual end)(), 2000)
T.eq("TXA2 B2 one day at 15 days per month charges 2% / 15", (function() env.daysPerPeriod = 15
    M.stats.farmTax = {}; M.stats.taxesAccumulatedAnnual = 0; M:consoleTaxSimulate(); return M.stats.farmTax[7].taxesAccumulatedAnnual end)(), 133)
T.eq("TXA2 B3 one day at 28 days per month charges 2% / 28", (function() env.daysPerPeriod = 28
    M.stats.farmTax = {}; M.stats.taxesAccumulatedAnnual = 0; M:consoleTaxSimulate(); return M.stats.farmTax[7].taxesAccumulatedAnnual end)(), math.floor(100000 * 0.02 / 28))

-- Edge cases: nil, zero, string and absent environment never divide by zero; an unreadable
-- value does not apply the biggest factor (1, not 15).
env.daysPerPeriod = nil;  T.eq("TXA2 C1 nil days per month: no scaling", M._getCalendarFactor(), 1)
env.daysPerPeriod = 0;    T.eq("TXA2 C2 zero days per month: no scaling", M._getCalendarFactor(), 1)
env.daysPerPeriod = "3";  T.eq("TXA2 C3 numeric string is read", M._getCalendarFactor(), 1 / 3)
env.daysPerPeriod = "x";  T.eq("TXA2 C4 junk: no scaling", M._getCalendarFactor(), 1)
env.daysPerPeriod = 1 / 0; T.eq("TXA2 C4b infinity: no scaling", M._getCalendarFactor(), 1)
local savedEnv = g_currentMission.environment; g_currentMission.environment = nil
T.eq("TXA2 C5 no environment: no scaling", M._getCalendarFactor(), 1)
g_currentMission.environment = savedEnv

-- Time Guard keeps a stale copy of daysPerPeriod after an in-game change; the charge follows the
-- environment at the moment of the charge, whatever Time Guard says.
env.daysPerPeriod = 28
g_currentMission.timeGuard = { REFERENCE_DAYS_PER_PERIOD = 15, daysPerPeriod = 1,
    getNormalizationFactor = function() return 15 end }
T.near("TXA2 D1 a stale Time Guard factor is not used", M._getCalendarFactor(), 1 / 28, 1e-12)
-- A save loaded at 1 day, switched to 28 at a season start: the year after the switch bills the same.
env.daysPerPeriod = 1
local before = M._getCalendarFactor()
env.daysPerPeriod = 28
T.near("TXA2 D2 the factor follows the switch (1 to 1/28)", before / M._getCalendarFactor(), 28, 1e-12)
g_currentMission.timeGuard = setmetatable({}, { __index = function() error("boom") end })
T.near("TXA2 D4 a Time Guard whose field throws is harmless", M._getCalendarFactor(), 1 / 28, 1e-12)
g_currentMission.timeGuard = { REFERENCE_DAYS_PER_PERIOD = 30, getNormalizationFactor = function() return 30 / 28 end }
T.near("TXA2 D3 a Time Guard on the 30 day reference does not change the rate", M._getCalendarFactor(), 1 / 28, 1e-12)
g_currentMission.timeGuard = nil; g_timeGuard = nil
T.near("TXA2 D5 no Time Guard: same factor from the game's days per month", M._getCalendarFactor(), 1 / 28, 1e-12)
env.daysPerPeriod = 3

-- (i) year bill identical at every setting; (iv) the loan reader quotes what the daily charge builds.
for _, d in ipairs({ 1, 3, 15, 28 }) do
    env.daysPerPeriod = d
    local acc = yearAccrual(d)
    M.stats.farmTax[7].lastTaxYear = 0
    local proj = M.getLoanTaxProjection(7, { { isFuture = false, period = 1, year = 1, balance = 0, monotonicDay = 1, timeOfDayMs = 0 } })
    T.eq(string.format("TXA2 F%d the reader quotes floor(accumulator x 5%%) at %d days per month", d, d),
        proj.cashEvents[1] and proj.cashEvents[1].amount, math.floor(acc * 0.05))
end

-- The loan forecast's future accrual uses the same rate.
env.daysPerPeriod = 1
M.stats.farmTax = { [7] = { taxesAccumulatedAnnual = 0, daysTaxed = 0, lastTaxYear = 0, imported = {} } }
local r = M.getLoanTaxProjection(7, { { isFuture = true, period = 1, year = 1, balance = 100000, monotonicDay = 1, timeOfDayMs = 0 } })
T.eq("TXA2 E1 projection accrues the day at 1 day per month (2000 x 5% = 100)", r.cashEvents[1] and r.cashEvents[1].amount, 100)
env.daysPerPeriod = 3
M.stats.farmTax = { [7] = { taxesAccumulatedAnnual = 0, daysTaxed = 0, lastTaxYear = 0, imported = {} } }
local r3 = M.getLoanTaxProjection(7, { { isFuture = true, period = 1, year = 1, balance = 100000, monotonicDay = 1, timeOfDayMs = 0 } })
T.eq("TXA2 E2 projection at 3 days per month accrues 2% / 3 (666 x 5% = 33)", r3.cashEvents[1] and r3.cashEvents[1].amount, 33)
