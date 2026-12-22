#!/usr/bin/env python3
"""Mutation battery for the TX-A2 rate labels. Each mutant edits one shipped file once, runs the
suite, and must be KILLED (suite fails). Anchors must apply exactly once. Sources are restored."""
import subprocess, sys, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[2]
M = [
 ("HUD drops the unit", "src/ui/TaxHUD.lua", '"Rate: %s (%.0f%%/month)"', '"Rate: %s (%.0f%%)"'),
 ("Esc page says daily", "src/gui/TaxRfPdaGuest.lua", '"tax_rf_pda_lbl_daily_rate", "Monthly rate"', '"tax_rf_pda_lbl_daily_rate", "Daily rate"'),
 ("console status drops the unit", "main.lua", '(getTaxRate() * 100) .. "% a month)")', '(getTaxRate() * 100) .. "%)")'),
 ("console set prints the per day rate", "main.lua", '(getTaxRate()*100) .. "% a month)")', '(getDailyAccrualRate()*100) .. "% a month)")'),
 ("guide says daily share", "src/gui/TaxGuideDialog.lua", "sets the monthly share", "sets the daily share"),
 ("German tooltip left daily", "modDesc.xml", "Monatlicher Steuersatz auf", "Täglicher Steuersatz auf"),
 ("one Esc label language left daily", "modDesc.xml", "<en><![CDATA[Monthly rate]]>", "<en><![CDATA[Daily rate]]>"),
 ("a month no longer charges the stated share", "main.lua", "FS25TaxMod.LEVEL_PER_REFERENCE_DAY = 1 / 15", "FS25TaxMod.LEVEL_PER_REFERENCE_DAY = 1"),
]
def run():
    # only the new bar decides a kill
    r = subprocess.run(["node", "run-tests.mjs"], cwd=ROOT / "tools/test", capture_output=True, text=True)
    out = r.stdout
    tail = out[out.find("TX-A2-labels"):] if "TX-A2-labels" in out else ""
    return r.returncode != 0 and ("\u2717 " in out and "TX-A2-labels_contract_test.lua (" in tail and ", 0 failed)" not in tail.split("\n")[0])
killed = 0
for name, rel, a, b in M:
    path = ROOT / rel
    orig = path.read_bytes()
    n = orig.decode().count(a)
    if n != 1:
        print(f"ANCHOR FAIL ({n}x): {name}"); sys.exit(2)
    try:
        path.write_bytes(orig.decode().replace(a, b).encode())
        k = run()
    finally:
        path.write_bytes(orig)
    print("KILLED  " if k else "SURVIVED", name)
    killed += k
print(f"{killed}/{len(M)} killed")
sys.exit(0 if killed == len(M) else 1)
