# App Store submission: 1.0.34 (1022)

| Field | Value |
|---|---|
| App | KABBA.AI, `com.RentnKingNew.app`, App Store id 6751110122 |
| Version and build | 1.0.34 (1022); live today: 1.0.33 (1021) |
| What's New | output of `Scripts/whats-new.sh 1.0.34`, unchanged |
| Release | Automatically after approval |
| Encryption | Exempt (`ITSAppUsesNonExemptEncryption` = false), as before |
| Permissions | Camera, microphone and photo library texts now also name equipment damage and parts. Calendar is unchanged. No location, contacts or tracking permission |
| TestFlight | Not used (Gary, 2026-12-20) |

## Before uploading
- [x] Gary approved the light design (2026-12-20). Pictures of the finished app are in the review record.
- [x] `PHONE_TEST_1.0.34.md` passed on a real iPhone (2026-12-20: Wi-Fi, mobile data, photo library). Part 0 (videos stored whole and played to the end) must pass: no submission while the video defect is open.
- [x] The Apple account in Xcode works again (Gary signed in on 2026-12-20 evening; the store export is signed "Apple Distribution").
- [x] #14 to #19 are merged into `release/1.0.34-1022` (#18 and #19 on 2026-12-20; #14 to #17 earlier, their pull requests closed with the merge commits).
- [x] The archived commit 0aec218 is tagged `v1.0.34-1022`.
- [x] Preflight, core tests (980, 0 failures) and hosted tests (452, 0 failures) pass on that commit; new archive from it, stamped 0aec218f724e.
- [x] The exported app has `aps-environment` = production and `get-task-allow` = false, is signed "Apple Distribution", and contains no test sign-in code. Uploaded 2026-12-20 19:26 CST.
- [ ] The sign-in Apple's reviewers use still works.
- [ ] Rent 'n King's Dispatch shows dates month first (12/20/2026). If it shows 20/12/2026, Kabba's `DATE_FORMAT` must be set to `m/d/Y` on that installation (a server setting, with Gary's yes); the app shows the date Kabba sends.

## Privacy label
On 2026-12-20 the store page said **"Data Not Collected"**. That does not match the app, and did not match earlier versions either. Only Gary can confirm and change it in App Store Connect (App Privacy). It needs no new build. Checked against the code on 2026-12-20:

| App Store Connect data type | What the app sends | Linked to the person | Purpose |
|---|---|---|---|
| Name, Email Address, Phone Number, Physical Address | Employees' sign-in; customers' details on orders, deliveries and returns | Yes | App Functionality |
| Payment Info | Card number typed on the order payment screen, sent to Kabba to place the order | Yes | App Functionality |
| Photos or Videos, Audio Data | Delivery, return, damage and license pictures; videos with their sound | Yes | App Functionality |
| Other User Content | Checklist answers, notes, signatures | Yes | App Functionality |
| User ID | The signed-in employee | Yes | App Functionality |
| Device ID | Push notification address, sent to Kabba with the employee; Firebase's install id | Yes | App Functionality, Analytics |
| Product Interaction | Firebase Analytics: screens and sessions | No (the app sets no user id) | Analytics |
| Coarse Location | Firebase Analytics derives a general area from the IP address; the app never uses Location Services | No | Analytics |
| Crash Data | Firebase Crashlytics crash reports | No | App Functionality |

**Used for tracking: No.** No advertising id (AdSupport is not in the app), no ads, nothing shared with data brokers.
**Not collected:** precise location, contacts, calendar (the app asks for access but adds nothing and sends nothing), health, browsing or search history, purchases, sensitive info. Firebase Auth is part of the app but not used.
The app's own privacy file (`PrivacyInfo.xcprivacy`) listed no collected data. From 1.0.34 (1022) it lists exactly the table above, so the build matches the label once Gary confirms it; if Gary changes the label, the file changes with it in a new build.

## If something goes wrong after release
- Older Kabba servers do not answer with the size and checksum of a stored video. The app then works as 1.0.33 did: it accepts the server's answer and shows "Synced" instead of "Stored in Kabba, checked".
- An App Store version cannot be taken back. Stop new installs by removing the app from sale, or ship 1.0.35 with the fix.
- Equipment Damage Management stays hidden as long as a company has it switched off in Kabba.
- 1.0.33 and 1.0.34 keep waiting records in the same form: 1.0.34 opens what 1.0.33 saved (checked 2026-12-20 with five refused records and their files: unchanged, and not sent again).
