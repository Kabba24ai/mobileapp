# Release history: KABBA.AI (RentnKing) iOS

One row per build uploaded to App Store Connect. `Scripts/release-preflight.sh` reads this table: a new build must be higher than every build here, and a version marked Released or Approved is closed to new builds.

**Source commit** is the commit the archive was built from. A binary from MOBILE-QUALITY-01 onwards also carries it: in Settings → About, tap the version to see it.

| Version | Build | Source commit | Branch | Uploaded | App Store status |
|---|---|---|---|---|---|
| 1.0.24 | 1010 | 92fbd1e | main | 2026-10-06 | Released |
| 1.0.25 | 1011 | ec5e410 | fix/independent-checklist-combine-release-2026-10-06 | 2026-10-07 | Released |
| 1.0.26 | 1012 | 6e5e1ec | fix/fuel-def-readings-1.0.26 | 2026-10-15 | Approved |
| 1.0.26 | 1013 | 47d24e9 | fix/fuel-def-readings-1.0.26 | 2026-10-18 | Rejected by App Store Connect: version 1.0.26 already closed (90062/90186) |
| 1.0.27 | 1013 | 44927ea635b8 | fix/fuel-def-readings-1.0.26 | 2026-10-18 | Released (approved; on every company phone, per Gary 2026-10-21) |
| 1.0.28 | 1014 | 375115102806 | release/1.0.28-1014 | 2026-10-21 | Uploaded; superseded by 1015, not to be submitted |
| 1.0.28 | 1015 | f2516522db0a | release/1.0.28-combined | 2026-10-21 | Uploaded 20:36 CDT (combined release); submit for review in App Store Connect |
| 1.0.29 | 1016 | not recorded (branch tip 2805f6e on the upload date) | release/1.0.29-1016 | 2026-11-15 | Released (uploaded and submitted by Gary; live on the App Store 2026-11-16 per Apple's lookup API) |
| 1.0.30 | 1017 | 431b96b90d87 | feature/manual-dispatch-combined-items-2026-11-18 | 2026-11-19 | Released (live on the App Store 2026-11-20 per Apple's lookup API) |
| 1.0.31 | 1018 | f96e02354b91 | release/1.0.31-1018 | 2026-11-23 | Released (live on the App Store 2026-11-24 per Apple's lookup API) |
| 1.0.32 | 1019 | 22d2ab50f036 | release/1.0.32-1019 | 2026-12-01 | Released (live on the App Store 2026-12-02 per Apple's lookup API) |
| 1.0.33 | 1020 | 589259b7fb29 | feature/equipment-audit-investigations-1.0.33 | 2026-12-07 | Uploaded 13:13 CST (buildUploads d9ee3220-0d26-4413-a391-7678eec8d132, no errors); **obsolete: never submit or use it** (owner, 2026-12-07). It still carried the older-server Equipment Audit workflows the owner retired the same day |
| 1.0.33 | 1021 | a707f2f1cbc1 | feature/equipment-audit-investigations-1.0.33 | 2026-12-07 | Released (live on the App Store 2026-12-08 per Apple's lookup API). Uploaded 14:28 CST (App Store Connect buildUploads dae094d1-2dd7-4fb4-a410-cca5ce4935f6; warning 90725 = iOS 27 SDK required from April 2027). The source is preserved on `release/1.0.33-1021` |
| 1.0.34 | 1022 | 0aec218f724e | release/1.0.34-1022 | 2026-12-20 | Uploaded 19:26 CST from Xcode, no errors (warnings: iOS 27 SDK required from April 2027; no crash symbols for Firebase's prebuilt frameworks). Tag `v1.0.34-1022`. **Superseded by 1023 (privacy file corrected): never submit** |
| 1.0.34 | 1023 | 9b3197fa27e9 | release/1.0.34-1023 | never | Not uploaded: the first try failed (no Apple account in Xcode); the second was stopped at Gary's instruction on 2026-12-21 01:53 CST, before the upload itself. Tag `v1.0.34-1023`. Superseded by 1024. |
| 1.0.34 | 1024 | f3b1446a0f2d | release/1.0.34-1024 | 2026-12-21 | Uploaded 02:30 CST from Xcode, no errors (warnings as for 1022: iOS 27 SDK required from April 2027; no crash symbols for Firebase's prebuilt frameworks). Tag `v1.0.34-1024`. 1023 plus the Privacy Policy link (`https://kabba.ai/privacy-policy`) on the sign-in screen and in Settings. Released (live on the App Store 2026-12-21 21:56 UTC per Apple's lookup API, checked 2026-12-23). |
| 1.0.35 | 1025 | 7cb01772ffaa | release/1.0.35-1025 | 2026-12-23 | Uploaded 07:59 CST from Xcode, no errors (warnings as for 1024: iOS 27 SDK required from April 2027; no crash symbols for Firebase's prebuilt frameworks). Tag `v1.0.35-1025`. Signed Apple Distribution, `aps-environment` = production, `get-task-allow` = false, no test sign-in code, privacy file identical to 1024's. Needs Kabba #538, #540 and #539 (live on Rent 'n King since 2026-12-23 13:24 UTC, main df6d4e1d1). The build to submit. |

**1.0.34 is closed.** The App Store has served 1.0.34 since 2026-12-21 (checked with Apple's lookup API on 2026-12-23), so the next release is **1.0.35 with build 1025 or higher**: 1.0.34 (1024) plus mobile PR #20 (Next Step, Analyze Damage, Manual Dispatch from the phone, Inventory Transfers, Manage Location, ordered action plans and the service ticket hand-off), on `release/1.0.35-1025`. It needs Kabba PRs #538, #539 and #540 on the server; on a server without them the app behaves as 1.0.34 (it decides from the server's `features` list, never from its own version). Analyze Damage stays off on Rent 'n King until the owner's privacy review.

**1.0.28 is ONE combined release** (owner decision 2026-10-21): build 1015 from `release/1.0.28-combined` carries the route events of 1014 plus every MOBILE-QUALITY-01 improvement (prepared as 1.0.29, which was never uploaded). When Apple approves 1.0.28, change its status to Approved (the preflight then treats 1.0.28 as closed); the next build is then **1016 or higher** under a higher version.

**1.0.33 is closed.** The App Store has served 1.0.33 since 2026-12-08 (checked with Apple's lookup API on 2026-12-20), so the next release is **1.0.34 with build 1022 or higher**: 1.0.33 (1021) plus one combined release of mobile PRs #14 (machine hours on Rental Ready), #15 (Equipment Damage Management and the light Rental Ready), #16 (one failing record no longer holds back the others) #17 (the delivery video recorded before the machine was picked), #18 (videos stored whole, checked by size and checksum) and #19 (the light design on every screen), on `release/1.0.34-1022`. Up to and including 1.0.33 the app sent "0" whatever was typed in Machine Hours. Rent 'n King's server has carried the checklist correction of Laravel PR #519 since 2026-12-20; #520 follows separately. On a server without them, or with Damage Management off, the app behaves as 1.0.33 does.

**1.0.32 is closed.** The App Store has served 1.0.32 since 2026-12-02 (checked with Apple's lookup API on 2026-12-07), so the next release is **1.0.33 with build 1021 or higher** (1020 was uploaded and superseded): 1.0.32 (1019) plus the Equipment Audit investigations work (`feature/equipment-audit-investigations-1.0.33`, Laravel PR #396).

**1.0.31 is closed.** The App Store has served 1.0.31 since 2026-11-24 (checked with Apple's lookup API on 2026-12-01), so the next release is **1.0.32 with build 1019 or higher**: 1.0.31 (1018) plus the three approved improvements of the December 1 priority maintenance release (`release/1.0.32-1019`). The What's New text Apple shows for 1.0.31 was rewritten in App Store Connect and differs from the 1.0.31 catalog entry; the entry is left as it shipped in the binary.

**1.0.30 is closed.** The App Store has served 1.0.30 since 2026-11-20, so the next release is **1.0.31 with build 1018 or higher**: 1.0.30 (1017) plus the Delivered By / Returned By correction (`release/1.0.31-1018`).

**1.0.29 is closed.** The App Store has served 1.0.29 since 2026-11-16, so the next release is **1.0.30 with build 1017 or higher**. The source commit of build 1016 was not recorded here at upload; on a phone running it, Settings → About → Version shows it. The 1.0.28 (1015) row above was never updated after its upload either; 1.0.29 superseded it on the App Store.

## Notes
- **Copies installed from a computer.** A copy installed with Xcode shows the in-app release notes of the code it was built from. Before 1.0.28, those notes could differ from the shorter text pasted into App Store Connect. From 1.0.28, both come from one draft (see `RELEASE_PROCESS.md`).
- **Settings → About shows how the copy was installed:** App Store, TestFlight, "Installed from a computer" or Simulator.
