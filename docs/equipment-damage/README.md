# Equipment: Rental Ready and Damages

Planned for app 1.0.34; the version number and the release notes are not set yet. Branched from 1.0.33 (1021) `dd914ec`
on 2026-12-18. The design is the approved prototype's phone screens. The server's contract is "Damage Management" in the web repository (`docs/mobile-integration/MOBILE_API_CONTRACT.md`).

Damage Management is **off** on the server until a company switches it on. Off, or on an older server, the app shows Rental
Ready as before, in the light look, without the pill and without any damage wording.

## Screens

| Screen | What it does | Code (`RentnKing/Modules/TABBAR/Equipment Model/`) |
|---|---|---|
| Equipment list | Pill "Rental Ready \| Damages", search by equipment ID or name, filter funnel (Category, Product, Status, Reset; Store in Rental Ready; Location and Payment outstanding in Damages), Customer Billing Needed with its count | `MachineProfile/`, `EquipmentLight/EquipmentListViews.swift` |
| One machine | The pill switches the same machine between its inspection and its damage story. A rented machine opens in Damages | `MachineProfile Details/MachineDetailsViewController.swift` |
| Inspection | The Rental Ready checklist. Same questions, rules, calls and order of saving as 1.0.33; only the look changed | `MachineProfile Details/Pages/Rantal Ready/` |
| Damage story | Damage, photos and videos, action plan, history, parts, and what this phone still has to send | `Damages/DamageStoryViewController.swift` |
| Report damage, Add observation, Add media | Works without a connection | `Damages/DamageReportViewController.swift`, `DamageCapture.swift` |
| Photos and videos | All of them on one page, and one large: zoom, play | `Damages/DamageMediaViews.swift`, `DamageFiles.swift` |
| Part identification | A part without a known name or number, and what a supplier would see. Nothing is ordered or sent | `Damages/DamagePartViewController.swift` |
| Manager actions | Plan, assess, resolve, close, open again, missing media, dealer departure and return, release. Online only | `Damages/DamageDecisionViewController.swift` |
| Dispatch | "Known damage" on a machine that comes back; why On My Way was refused | `../Home Model/Dispatch Model/DispatchDamageNotice.swift` |

## How it works

- **Is it on?** `DamageFeature` asks `GET damage-management/options` when Equipment or Dispatch opens and remembers the answer
  per company and person. 200: pill. 403 or 404: no pill. No connection: the last answer.
- **What a person may do** comes only from the server (`can`, `actions`). A button the server did not list is not shown, and the
  server checks again when it is saved.
- **Sending** goes through `KabbaDamageSync` (`RentnKing/Sync/App`). A report, its files and a part are kept on the phone first
  and sent later; a file waits for its report. "Received" is shown only after the server confirmed it.
- **The light look.** Colors, fonts and controls live in `EquipmentLight/`. Since the light design of 1.0.34 (#19) the whole app
  uses them, and the shared colors have the same values. `LightChrome` in `EquipmentLight/EquipmentLightChrome.swift` sets the
  header and the dark status bar text; the camera and the launch screen ask it for white text while they are in front.
- **Damage media is private.** It is requested with the sign-in token, kept protected on the phone, and removed when somebody else
  signs in.
- **On My Way on an order's delivery.** The server refuses it (409 `DAMAGE_HOLD`) when the machine has damage that keeps it off rent.
  Pickups and Manual Dispatch are never refused because of damage (owner's rule, 2026-12-19). Nothing was
  recorded, so the phone takes its own departure back, says why, and keeps the step in the list of waiting work to send again.
  Where Damage Management is on, the map opens after the server's answer (at most 5 seconds); elsewhere at once, as before.

## Differences from the approved prototype

- The machine's pill shows the open count, "Damages (2)". The list's cards also show the machine's status and what is wrong.
- The funnel has Status in both modes, Store in Rental Ready and Location in Damages.
- "From this phone" lists only what still has to be sent. What arrived while the page is open is one line. The prototype has a simulation
  switch there instead.
- **Inspection:** the prototype's section cards with "Report issue in this section" are not built. The checklist works exactly as in 1.0.33.
- A rented machine in Rental Ready shows its status and Move To Order, no checklist. 1.0.33 meant to do this, but waits for a field
  (`current_order_unique_id`) the server does not send. With Damage Management off it behaves as 1.0.33 does.
- Manager actions are behind one button per damage. An employee with a single allowed action sees that action's name instead.

## What was tested (2026-12-18)

On iOS 26.5 simulators, against a local copy of the server's branch with an invented fleet. No company server was used.

| | |
|---|---|
| Sync core (`Scripts/test-sync-core.sh`) | 927 tests, 0 failures |
| Hosted (`RentnKingHostedTests`) | 407 tests, 0 failures. One (`testTheAppItselfSendsDamageRecords`) is skipped while the simulator is signed in; it passed on a signed-out one |
| Walk-throughs (`EquipmentDamageUITests`, `HomeTilesUITests`) | 12 and 2 tests, all passed. After the last layout change only `testD_damages`, `testR_rentalReady` and `testX_look` (largest text) were repeated |

Nothing failed at the end, so there was nothing to compare with the base `dd914ec`; which was not run here.

- **Walk-throughs:** each sits in front of the real server code through a small local proxy that can cut the connection, act as an older server and
  switch the module off.
- **Core and hosted tests only:** closing the app in the middle of an upload, a half-sent file, the wrong machine, 401 and signing in again, the module
  switched off with reports waiting, another company or person on the same phone.
- **Looks:** iPhone 17, iPhone SE (3rd generation), iPad mini, a phone in dark mode, and the largest text size.

## Still to be checked by a person, on real phones

- Camera: taking photos and a 30-second video. The simulator has no camera; photos and videos came from its library.
- Uploads that go on while the app is in the background or the phone is locked, on weak reception.
- VoiceOver by ear. Labels and order are set, but nobody listened to them.
- iOS 15.6 to 18: only iOS 26.5 was available here. The code builds for 15.6.
- On My Way with Maps on a real phone, when Kabba takes long to answer.
- The button that opens billing on the web.
