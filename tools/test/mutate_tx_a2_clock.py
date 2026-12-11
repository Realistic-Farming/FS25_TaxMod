#!/usr/bin/env python3
"""Mutation battery for the TX-A2 clock contract. Each mutant edits main.lua once, runs the
suite, and must be KILLED (suite fails). Anchors must apply exactly once. Source is restored."""
import subprocess, sys, hashlib, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "main.lua"
orig = SRC.read_text()
sha = hashlib.sha256(orig.encode()).hexdigest()
M = [
 ("reference 30", "FS25TaxMod.REFERENCE_DAYS_PER_PERIOD = 15", "FS25TaxMod.REFERENCE_DAYS_PER_PERIOD = 30"),
 ("reference 10", "FS25TaxMod.REFERENCE_DAYS_PER_PERIOD = 15", "FS25TaxMod.REFERENCE_DAYS_PER_PERIOD = 10"),
 ("factor inverted", "    return FS25TaxMod.LEVEL_PER_REFERENCE_DAY * ref / d\n", "    return FS25TaxMod.LEVEL_PER_REFERENCE_DAY * d / ref\n"),
 ("factor ignores days", "    return FS25TaxMod.LEVEL_PER_REFERENCE_DAY * ref / d\n", "    return FS25TaxMod.LEVEL_PER_REFERENCE_DAY * ref\n"),
 ("no clamp for d<1", "d < 1 or d == math.huge then", "d == math.huge then"),
 ("unreadable gives the biggest factor", "        return 1\n    end\n    return FS25TaxMod", "        return ref\n    end\n    return FS25TaxMod"),
 ("no infinity guard", " or d < 1 or d == math.huge then", " or d < 1 then"),
 ("level constant 1 (15x on default saves)", "FS25TaxMod.LEVEL_PER_REFERENCE_DAY = 1 / 15", "FS25TaxMod.LEVEL_PER_REFERENCE_DAY = 1"),
 ("level constant 1/30", "FS25TaxMod.LEVEL_PER_REFERENCE_DAY = 1 / 15", "FS25TaxMod.LEVEL_PER_REFERENCE_DAY = 1 / 30"),
 ("daily charge unscaled", "farm.money * getDailyAccrualRate()", "farm.money * getTaxRate()"),
 ("projection unscaled", "    local dailyRate  = getDailyAccrualRate()\n", "    local dailyRate  = getTaxRate()\n"),
 ("scaled twice", "return getTaxRate() * getCalendarFactor()", "return getTaxRate() * getCalendarFactor() * getCalendarFactor()"),
 ("uses the stale Time Guard factor", "    local d = env ~= nil and tonumber(env.daysPerPeriod) or nil\n", "    local d = env ~= nil and tonumber(env.daysPerPeriod) or nil\n    if tg ~= nil and tg.daysPerPeriod then d = tg.daysPerPeriod end\n"),
 ("trusts Time Guard factor", "    local env = g_currentMission ~= nil and g_currentMission.environment or nil\n    local d = env", "    if tg ~= nil and tg.getNormalizationFactor then return tg:getNormalizationFactor() end\n    local env = g_currentMission ~= nil and g_currentMission.environment or nil\n    local d = env"),
 ("unguarded Time Guard field read", "local ok, tgRef = pcall(function() return tg.REFERENCE_DAYS_PER_PERIOD end)", "local ok, tgRef = true, tg.REFERENCE_DAYS_PER_PERIOD"),
 ("annual rate also scaled", "return (settings.annualTaxRate or 0.05) * _spineScale(FS25TaxMod.SPINE_ANNUAL_TAX)", "return (settings.annualTaxRate or 0.05) * _spineScale(FS25TaxMod.SPINE_ANNUAL_TAX) * getCalendarFactor()"),
]
M = [m for m in M if m[1] != m[2]]
def run():
    r = subprocess.run(["node", "run-tests.mjs"], cwd=ROOT / "tools/test", capture_output=True, text=True)
    return r.returncode
killed = 0
try:
    for name, a, b in M:
        n = orig.count(a)
        if n != 1:
            print(f"ANCHOR FAIL ({n}x): {name}"); sys.exit(2)
        SRC.write_text(orig.replace(a, b))
        rc = run()
        print(("KILLED  " if rc != 0 else "SURVIVED"), name)
        killed += rc != 0
finally:
    SRC.write_text(orig)
assert hashlib.sha256(SRC.read_text().encode()).hexdigest() == sha
print(f"{killed}/{len(M)} killed")
sys.exit(0 if killed == len(M) else 1)
