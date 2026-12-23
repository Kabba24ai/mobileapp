# App Store submission: 1.0.35 (1025)

| Field | Value |
|---|---|
| App | KABBA.AI, `com.RentnKingNew.app`, App Store id 6751110122 |
| Version and build | 1.0.35 (1025), from `release/1.0.35-1025` at 7cb01772ffaa (tag `v1.0.35-1025`). Live today: 1.0.34 (1024), on the App Store since 2026-12-21 |
| What's New | output of `Scripts/whats-new.sh 1.0.35`, unchanged (below) |
| Release | Automatically after approval (Gary, 2026-12-23) |
| Encryption | Exempt (`ITSAppUsesNonExemptEncryption` = false), as before |
| App Privacy | Unchanged from 1.0.34: the privacy file, Info.plist and entitlements are the same as 1024's |
| Privacy Policy URL | `https://kabba.ai/privacy-policy`, unchanged |
| TestFlight | Not used |

## Server
Kabba #538 (Next Step Needed, Analyze Damage), #540 (Manage Location, ordered action plan, service ticket hand-off) and #539 (Manual Dispatch from the phone, Inventory Transfers) went live on Rent 'n King on 2026-12-23 between 13:19 and 13:24 UTC, in that order (main = df6d4e1d1, one additive migration). Damage Management is on at Rent 'n King (Gary, 2026-12-23); Analyze Damage stays off in production until the owner's privacy review. Other companies run older Kabba code: there the app behaves as 1.0.34 (it decides from the server's `features` list).

## Before uploading
- [x] Owner's release approval, 2026-12-23 (after ChatGPT's independent review of the package, screenshots, regression and CI).
- [x] Real-iPhone session passed (`PHONE_TEST_1.0.35.md`): 17 walks, three phone-only checks, the largest text size and Continue to Service Ticket on the web.
- [x] ~~Airplane Mode with Wi-Fi off, by hand.~~ Waived by Gary on 2026-12-23. Connection loss was covered by the proxy-cut tests (testT, testU).
- [x] Server regression on the final tree (97b118601): 2,036 tests, 0 failures; CI green on #538, #539, #540.
- [x] PR #20 merged into `release/1.0.35-1025` (made from `release/1.0.34-1024` at 1b401f0); preflight passed at 7cb01772ffaa; core tests 1,027, 0 failures.
- [x] Archive stamped 7cb01772ffaa, clean; signed export "Apple Distribution", `aps-environment` = production, `get-task-allow` = false; no test sign-in code; the app holds `https://kabba.ai/privacy-policy`; privacy file identical to 1024's; no ad frameworks.
- [x] **Build 1025 uploaded** 2026-12-23 07:59 CST ("Upload succeeded").

## What's New in This Version (paste)
```
• Damages: each machine shows one Next Step Needed, which you can edit and save (where your company has switched on Damage Management)
• Analyze Damage drafts what the stored photos and the damage record show, possible causes, missing information and a suggested plan for you to check and edit. Nothing changes until you save it (where your company has switched it on)
• Action plans hold several actions in order, each Pending, In Progress or Completed. Each action opens the screen you already use for it, such as Report Damage, Manual Dispatch or an inventory transfer
• Report Damage asks whether a service ticket is needed and continues to the service ticket form, filled in from the damage. The ticket is created only when you submit that form
• Manage Location records where a machine already is: another store, a supplier, or back on-site. It does not schedule a move
• Dispatch a machine straight from its damage page: the Manual Dispatch form opens filled in for that machine
• + Manual Dispatch on the Dispatch list: create a manual dispatch or an inventory transfer between your stores from the phone
• Damages: the equipment search is now in Filters, and the equipment history comes last, three events at a time
• Home: a larger KABBA.AI logo
• Various fixes and refinements
```

## App Store Connect, in order (Gary)
1. **+ Version** (iOS App, left column): 1.0.35.
2. **What's New in This Version:** paste the text above.
3. **Build:** choose **1025** once App Store Connect shows it as processed.
4. **App Privacy:** nothing to change (same answers as 1.0.34). The Privacy Policy URL stays `https://kabba.ai/privacy-policy`.
5. **App Review Information:** check that the sign-in for Apple's reviewers still works.
6. **App Store Version Release:** "Automatically release this version".
7. **Add for Review › Submit to App Review.**

## If something goes wrong after release
- On a Kabba without #538, #539 and #540, or with Damage Management off, the new damage screens stay hidden and Dispatch shows no + Manual Dispatch or Transfers, as in 1.0.34.
- Analyze Damage appears only where a company has it switched on in Kabba (`EQUIPMENT_DAMAGE_AI_ANALYSIS`), which is off in production. Before switching it on anywhere, review the App Privacy answers and the KABBA.AI policy for the photos it reads.
- An App Store version cannot be taken back. Stop new installs by removing the app from sale, or ship 1.0.36 with the fix. Server rollback: revert the code; never `migrate:rollback` once action plans hold actions (the columns stay).
