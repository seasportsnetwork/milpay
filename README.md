# MilPay

Ad-free, subscription-free military pay app. SwiftUI, iOS 17+, all data on-device.

**Tabs**
- **My Pay** – take-home, per-paycheck, gross, tax-free, where-it-goes donut, entitlements/deductions, annual totals, civilian-salary equivalent, next longevity raise (with PEBD).
- **Compare** – any year vs any year (2025, 2026, 2027 projected): basic, BAS, gross, taxes, take-home, monthly + annual deltas; basic-pay-by-year chart; full-career pay curve per year; raise-by-grade chart.
- **Pay Tables** – every grade/YOS for each year with change vs prior year.
- **Profile** – grade, YOS or PEBD, BAH, special pays, TSP, SGLI, filing status, state tax, 2027 raise assumptions.

## Option A – unsigned IPA for SideStore / LiveContainer / Feather
```bash
cd MilPay
./build_ipa.sh          # → MilPay.ipa
```
AirDrop `MilPay.ipa` to the phone and open it in your sideloader.
Installing it **inside LiveContainer** doesn't use one of the 3 free App ID slots.

## Option B – straight from Xcode
Open `MilPay.xcodeproj` → MilPay target → Signing & Capabilities → pick your Personal Team
(change the bundle ID if it complains) → select the iPhone → ⌘R.

Requires Xcode 16 or newer (project uses synchronized folders — any .swift you add to `MilPay/` is picked up automatically).

## Updating pay data
`MilPay/PayData.swift` holds the tables; `PayYears` in `Models.swift` holds BAS, caps and tax brackets.
When the 2027 table is published, add `basicPay2027` and a `y2027` `PayYear`, then swap it in for `projected2027` in `PayYears.all`.
