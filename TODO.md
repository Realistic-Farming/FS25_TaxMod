# TODO: FS25_TaxMod

> Ecosystem role: **Markets and Economy** · Part of the Realistic Farming connected suite
> Status: FILLED from the ecosystem audit/baseline, kept current.
> Convention: `[ ]` open · `[~]` in progress · `[x]` done · `[!]` blocked. Newest at the top of each section.

## From the ecosystem audit (Arissani)
- [x] StateLedger `TaxMod_Data` bridge live (delegate-when-present); own `modSettings/` save kept as the safety copy per the ecosystem pattern. Shipped v1.1.5.0. (Fully retiring the FS22 createXMLFile path is a later cleanup.)
- [~] SettingsHub bridged (selfPersisted, v1.1.5.0); removing TaxSettingsUI.lua + UIHelper.lua (ESC injection) is still open (ESC retained as the standalone fallback meanwhile).
- [ ] Decide: keep or remove `returnPercentage`.

## Bugs
- [x] Load crash, nil savegameDirectory concat (2026-08-18, PR fix/tax-savegame-dir-nil): `getSettingsPath()` (main.lua:162-166) guarded on `g_currentMission.missionInfo` but concatenated `missionInfo.savegameDirectory`, which is nil during the shared I3D load, so any early settings save/load threw "attempt to concatenate nil with string" and aborted the mission load. Reported as the full-RF-suite load crash on SoilFertilizer #857 / #858. Now guarded on `savegameDirectory`; both callers already no-op on a nil path. 499 SCS + SF suites unaffected; no TaxMod suite exists, the staged Lua syntax gate passes.
- [x] MP tax bug (F15): RESOLVED on development (commit 8ff9989d, 2026-07-01). The annual-tax `addMoney` is gated on `getIsServer` (main.lua:226); `applyDailyTax` only accumulates and moves no money. Note: the mislabeled pre-release asset (modDesc 1.1.4.1) predates this, so re-verify against dev HEAD before release.
- [x] TX-001 / TX-002: additional TaxMod bugs fixed in 2026-07-26 bug sweep, merged to main.

## Features / enhancements
- [~] Bedrock 3/4 built (delegate-when-present): StateLedger + MasterHUD + SettingsHub (v1.1.5.0). NetworkSync (`TaxMod_Sync`) still open.

## Cross-mod integration
- [x] SCS-011 irrigation-expense mirror: DONE + IN-GAME VERIFIED 2026-07-17 (`src/integrations/CropStressIrrigationExpense.lua`, commit 9b19058). Reads the SCS B3.2b facade (`getIrrigationSystems` / `getIrrigationCostsEnabled`) once per in-game day and records ONE aggregated "Irrigation Operations" debit via `recordExpense` (bookkeeping only, no money moved; SCS already charges it, so no double-charge). Attributes to `g_currentMission:getFarmId()` (the same local player farm SCS's FinanceIntegration debits; corrects the brief's pivot-ownership OI-1). Depreciation wired but neutral at 0 (OI-2: needs a capital value + useful life from the balance pass). Verified in-game: -€40 Irrigation Operations debit fired on the day change, no errors. Deployed, not released (batched). Soft follow-ups: confirm the amount equals SCS's actual daily deduction; check the `M0` month stamp in the ledger display.
- [ ] TaxMod has NO self-test harness (verify gap). SCS-011 was verified via Lua 5.1 parse + the SCS-side getter test + in-game; stand up a `tools/test/` harness (mirror SoilFertilizer/SCS) before the next real logic build.
- [x] StateLedger: `TaxMod_Data` bridge live (delegate-when-present). Shipped v1.1.5.0.
- [ ] NetworkSync: `TaxMod_Sync` (settings broadcast). Not built yet.
- [x] MasterHUD: `TaxMod_HUD` registered (delegate-when-present). Shipped v1.1.5.0.
- [x] SettingsHub: 5 settings registered (selfPersisted). Shipped v1.1.5.0.

## Docs / localization
- [ ] Keep all 26 languages in step for any new setting.
- [ ] Update README/version on each release.

## Blocked / waiting on
- [~] Bedrock migrations: 3/4 adopted (StateLedger/MasterHUD/SettingsHub, v1.1.5.0); NetworkSync remaining.
- [!] MasterHUD GUI-visibility suppression policy (waits on: audit answer on whether MasterHUD or each panel guards GUI visibility).

## 2026-10-04 (Fred): the shared RF Esc door (Wizard, #62)

- [x] The four shared door files at the suite's STOCK page set, byte-same in all ten door mods; StockGuard's STOCK page chrome inert without StockGuard; the herd-advisory panel hidden.
- [~] In game (owed): TESTING row 420.

## 2026-10-05 (Fred): the Esc side panel's info box (Wizard, #65)

- [x] The side info boxes start clear of the selected tab; text bodies 352 and 348 px wide, so line length and the right edge are unchanged; byte-same in all ten door mods.
- [~] In game (owed): TESTING row 444.

## 2026-10-06 (Fred): the Tax side text and the build fallback (Wizard, #64 and #66)

- [x] The Tax side text in five lines, in every locale entry of `rf_pda_side_info_tax`; `build.sh`'s Python fallback runs each candidate before taking it.
- [~] In game (owed): TESTING row 458 (#64). #66 is build tooling only (row 457).

## 2026-10-06 (Fred): description and settings texts restored from history (MAINTENANCE row 228)

- [x] modDesc.xml: 151 lines back to the text of f8dada4 (125) or 6b5e244 (26), the description's bullets and accented letters, the settings texts in Ukrainian, Polish, Danish, German, French and others and the Esc rate line's middle dots.
- [~] In game (owed): TESTING row 489.

## 2026-10-08 (Fred): the server's tax record to clients (MAINTENANCE row 272)

- [x] `src/integrations/TaxNetworkSyncBridge.lua` (new): one public NetworkSync module, `FS25_TaxMod`, carrying the five admin settings, the global scalars and every farm's record as whole numbers (the annual rate in ten-thousandths); a pure client applies it, mirrors its own farm and raises its own daily and annual notices from the change. `main.lua`: the bridge sourced and registered; `applyDailyTax` and `applyAnnualTax` stand down on a synced client; the module is marked dirty in `saveSettings`, `applyDailyTax` and `recordExpense`; the annual pass keeps each farm's last charge (not saved). `src/ui/TaxHUD.lua`: `formatAnnualRate`. Bar `MAINT-272-tax_record_to_clients_test.lua` on NetworkSync's own code (`tools/test/lua/networksync_fixture`, 63b390c); battery `tools/test/mutate_maint272.py`, 19 of 19.
- [~] In game (owed): TESTING row 525.

## 2026-10-14 (Fred (via Desk)): keyboard defaults (Wizard, #70)

- [x] `modDesc.xml`: TM_TOGGLE_HUD on Right Shift + X, TM_HUD_DRAG on Right Ctrl + X.
- [~] In game (owed): TESTING row 541.

## 2026-12-10: the daily tax rate scales with days per month (proposal #75)

- [x] `main.lua`: `REFERENCE_DAYS_PER_PERIOD` (15), `LEVEL_PER_REFERENCE_DAY` (1/15), `getCalendarFactor`, `getDailyAccrualRate`; used by `applyDailyTax` and `getLoanTaxProjection`. The two older bars now set days per month to 1 so their numbers keep their meaning.
- [~] Owed: in-game check; decision 1 on #75 (level), 3 (rate labels on the HUD, Esc page and console).
- [ ] Known gaps: a save mid-year holds charges at the old scale until March; no catch-up for skipped days; cash parking around the daily sample.

## 2026-12-12: the HUD, Esc page and advisory read the real month and the scaled rates (audit TX-T2, TX-T3)

- [x] `main.lua`: `getCalendarMonth()` (period map, nil when unknown), exported with `getTaxRate` and `getAnnualTaxRate`. The advisory, HUD record, ledger entry and console status use them. `TaxNetworkSyncBridge.lua` stamps the client HUD record with it. `TaxHUD.lua` and `TaxRfPdaGuest.lua` read the month and the rates through them.
- [~] Owed: in-game check; multiplayer client display without NetworkSync still shows the unscaled dial (only the server profile carries it).
- [ ] Known gaps: records with an unknown month store 0 and the ledger print shows it as M0; the console and advisory log print rates unrounded; the daily rate label shows the nominal rate times the dial, not the per-day calendar factor (decision 3 on #75).
