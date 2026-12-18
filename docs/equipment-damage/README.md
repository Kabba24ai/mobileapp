# Equipment: Rental Ready and Damages

App 1.0.34 (2026-12-18), branched from 1.0.33 (1021) `dd914ec`. The design is the approved prototype's phone screens. The
server's contract is "Damage Management" in the web repository (`docs/mobile-integration/MOBILE_API_CONTRACT.md`).

Damage Management is **off** on the server until a company switches it on. Off, or on an older server, the app shows Rental
Ready as before, in the light look, without the pill and without any damage wording.

## Screens

| Screen | What it does | Code (`RentnKing/Modules/TABBAR/Equipment Model/`) |
|---|---|---|
| Equipment list | Pill "Rental Ready \| Damages", search by equipment ID or name, filter funnel (Category, Product, Status, Reset; in Damages also Location and Payment outstanding), Customer Billing Needed with its count | `MachineProfile/`, `EquipmentLight/EquipmentListViews.swift` |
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
- **Light screens in a dark app.** `LightChrome` in `EquipmentLight/EquipmentLightChrome.swift` sets the header and the status
  bar text for these screens and puts the app's own back when the last one leaves. Colors, fonts and controls live in
  `EquipmentLight/`; no shared color or control was changed.
- **Damage media is private.** It is requested with the sign-in token, kept protected on the phone, and removed when somebody else
  signs in.
- **On My Way.** The server refuses it (409 `DAMAGE_HOLD`) when the machine has damage that keeps it off rent. Nothing was
  recorded, so the phone takes its own departure back, says why, and keeps the step in the list of waiting work to send again.
  Where Damage Management is on, the map opens after the server's answer (at most 5 seconds); elsewhere at once, as before.

@@TESTED@@
