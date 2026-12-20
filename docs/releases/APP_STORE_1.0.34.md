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
- [ ] `PHONE_TEST_1.0.34.md` passed on a real iPhone. Part 0 (videos stored whole and played to the end) must pass: no submission while the video defect is open.
- [ ] The Apple account in Xcode works again. On 2026-12-20 the store export failed: "Unable to log in with account" and no distribution certificate.
- [ ] #14 to #19 are merged into `release/1.0.34-1022`; the commit is tagged `v1.0.34-1022`.
- [ ] Preflight, core tests and hosted tests pass on that commit; new archive from it.
- [ ] The exported app has `aps-environment` = production and `get-task-allow` = false, and contains no test sign-in code.
- [ ] The sign-in Apple's reviewers use still works.

## Privacy label
On 2026-12-20 the store page said **"Data Not Collected"**. That does not match the app, and did not match earlier versions either. Only Gary can confirm and change it in App Store Connect (App Privacy). It needs no new build. Proposal from reading the code:

| Data type in App Store Connect | Why |
|---|---|
| Name, email address | Employees sign in; customers' contact details are shown and edited |
| Phone number, physical address | Customers' details on orders and deliveries |
| Photos or videos (with sound) | Delivery, return and damage media; driver's license pictures |
| Other user content | Checklist answers, notes, signatures |
| User ID, device ID | Signed-in employee; an id for this installation and the push address |
| Crash data, product interaction | Firebase Crashlytics and Firebase Analytics are part of the app |

All of it is for **App Functionality** (Firebase also **Analytics**), **linked to the person** except where Firebase's own guidance says otherwise. **Not used for tracking.** The app's own privacy file (`PrivacyInfo.xcprivacy`) also lists no collected data. It should get the same entries once Gary has confirmed the list.

## If something goes wrong after release
- Older Kabba servers do not answer with the size and checksum of a stored video. The app then works as 1.0.33 did: it accepts the server's answer and shows "Synced" instead of "Stored in Kabba, checked".
- An App Store version cannot be taken back. Stop new installs by removing the app from sale, or ship 1.0.35 with the fix.
- Equipment Damage Management stays hidden as long as a company has it switched off in Kabba.
- 1.0.33 and 1.0.34 keep waiting records in the same form: 1.0.34 opens what 1.0.33 saved (checked 2026-12-20 with five refused records and their files: unchanged, and not sent again).
