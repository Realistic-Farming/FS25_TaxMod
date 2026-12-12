#!/usr/bin/env python3
"""Mutation battery for TX-T2 / TX-T3 (month and dial reads). Each mutant edits one source file
once, runs the suite, and must be KILLED (suite fails). Anchors must apply exactly once. Sources
are restored."""
import subprocess, sys, hashlib, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[2]
F = {"net": "src/integrations/TaxNetworkSyncBridge.lua", "main": "main.lua", "hud": "src/ui/TaxHUD.lua", "pda": "src/gui/TaxRfPdaGuest.lua"}
M = [
 ("main", "calendar month is the raw period", "    return _periodMonth(env.currentPeriod)\nend\nFS25TaxMod.getCalendarMonth", "    return env.currentPeriod\nend\nFS25TaxMod.getCalendarMonth"),
 ("main", "unknown month guessed as 1", "    return _periodMonth(env.currentPeriod)\nend\nFS25TaxMod.getCalendarMonth", "    return _periodMonth(env.currentPeriod) or 1\nend\nFS25TaxMod.getCalendarMonth"),
 ("main", "no environment guessed as 1", "    if env == nil then return nil end\n    return _periodMonth", "    if env == nil then return 1 end\n    return _periodMonth"),
 ("main", "HUD record month 0", "getCalendarMonth() or 0, false)", "0, false)"),
 ("main", "ledger entry month 0", "        month  = getCalendarMonth() or 0,", "        month  = 0,"),
 ("main", "console month unknown", '(getCalendarMonth() or "?")', '("?")'),
 ("main", "advisory on the raw annual rate", "math.floor(accrued * getAnnualTaxRate())", "math.floor(accrued * (settings.annualTaxRate or 0.05))"),
 ("main", "annual getter ignores the dial", "FS25TaxMod.getAnnualTaxRate = getAnnualTaxRate", "FS25TaxMod.getAnnualTaxRate = function() return settings.annualTaxRate or 0.05 end"),
 ("main", "daily getter ignores the dial", "FS25TaxMod.getTaxRate = getTaxRate", "FS25TaxMod.getTaxRate = function() return TAX_RATE_VALUES[settings.taxRate] or 0.02 end"),
 ("main", "annual getter scales twice", "FS25TaxMod.getAnnualTaxRate = getAnnualTaxRate", "FS25TaxMod.getAnnualTaxRate = function() return getAnnualTaxRate() * getAnnualTaxRate() / (settings.annualTaxRate or 0.05) end"),
 ("net", "client record month 0", "(tm.getCalendarMonth and tm.getCalendarMonth()) or 0, false)", "0, false)"),
 ("hud", "HUD counts from January when unknown", "taxMod.getCalendarMonth() or nil\n", "taxMod.getCalendarMonth() or 1\n"),
 ("hud", "HUD ignores the month getter", "local currentMonth = taxMod.getCalendarMonth ~= nil and taxMod.getCalendarMonth() or nil", "local currentMonth = nil"),
 ("hud", "HUD unknown month shows a count", '        nextVal   = "-"\n', '        nextVal   = "0 months"\n'),
 ("hud", "HUD picks the later event", "monthsUntil(returnMonth, currentMonth) <= monthsUntil(advisoryMonth, currentMonth) then", "monthsUntil(returnMonth, currentMonth) >= monthsUntil(advisoryMonth, currentMonth) then"),
 ("hud", "HUD estimate on the raw rate", "(stats.taxesAccumulatedAnnual or 0) * annualRate)", "(stats.taxesAccumulatedAnnual or 0) * (settings.annualTaxRate or 0.05))"),
 ("hud", "HUD annual line on the raw rate", "TaxHUD.formatAnnualRate(annualRate)", "TaxHUD.formatAnnualRate(taxMod.settings.annualTaxRate)"),
 ("hud", "HUD daily rate line unscaled", "local dailyRate = (taxMod.getTaxRate ~= nil and taxMod.getTaxRate())", "local dailyRate = (false)"),
 ("pda", "page counts from January when unknown", "tax.getCalendarMonth() or nil\n", "tax.getCalendarMonth() or 1\n"),
 ("pda", "page ignores the month getter", 'type(tax.getCalendarMonth) == "function" and tax.getCalendarMonth() or nil', "nil"),
 ("pda", "page unknown month shows a count", 'tr("tax_rf_pda_next_pay", "Next: Tax payment"), "-")', 'tr("tax_rf_pda_next_pay", "Next: Tax payment"), "0 months")'),
 ("pda", "page projection on the raw rate", '(type(tax.getAnnualTaxRate) == "function" and tonumber(tax.getAnnualTaxRate()))', "(false)"),
 ("pda", "page daily rate unscaled", 'local dailyRate = (type(tax.getTaxRate) == "function" and tonumber(tax.getTaxRate()))', "local dailyRate = (false)"),
 ("pda", "page picks the later event", "monthsUntil(returnMonth, currentMonth) <= monthsUntil(advisoryMonth, currentMonth) then", "monthsUntil(returnMonth, currentMonth) >= monthsUntil(advisoryMonth, currentMonth) then"),
]
orig = {k: (ROOT / v).read_text() for k, v in F.items()}
sha = {k: hashlib.sha256(t.encode()).hexdigest() for k, t in orig.items()}
def run():
    r = subprocess.run(["node", "run-tests.mjs"], cwd=ROOT / "tools/test", capture_output=True, text=True)
    return r.returncode
killed = 0
try:
    for key, name, a, b in M:
        n = orig[key].count(a)
        if n != 1:
            print(f"ANCHOR FAIL ({n}x): {name}"); sys.exit(2)
        (ROOT / F[key]).write_text(orig[key].replace(a, b))
        try:
            rc = run()
        finally:
            (ROOT / F[key]).write_text(orig[key])
        print(("KILLED  " if rc != 0 else "SURVIVED"), name)
        killed += rc != 0
finally:
    for k, v in F.items():
        (ROOT / v).write_text(orig[k])
for k, v in F.items():
    assert hashlib.sha256((ROOT / v).read_text().encode()).hexdigest() == sha[k]
print(f"{killed}/{len(M)} killed")
sys.exit(0 if killed == len(M) else 1)
