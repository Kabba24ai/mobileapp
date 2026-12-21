# App Store submission: 1.0.34 (1023)

| Field | Value |
|---|---|
| App | KABBA.AI, `com.RentnKingNew.app`, App Store id 6751110122 |
| Version and build | 1.0.34 (1023); 1022 was uploaded but is superseded (privacy file); live today: 1.0.33 (1021) |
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
- [x] Build 1023 (privacy file corrected, ad personalization off), commit 9b3197f, tag `v1.0.34-1023`, branch `release/1.0.34-1023`: preflight passed; core tests 980, 0 failures; hosted tests 452, 0 failures (one test skipped at first because the walks had left a signed-in user on that simulator; run again on a signed-out simulator: passed); archive stamped 9b3197fa27e9; signed export "Apple Distribution", `aps-environment` = production, `get-task-allow` = false, no test sign-in code.
- [x] Works with Rent 'n King's server as it is, without #520 (2026-12-20): the five light-design walks (delivery with the call, departure and arrival, return, Queue Line / Schedule / Orders, customers, suppliers, Rental Ready, audit, settings) passed against a test copy of production's commit 36cbf679e with Damage Management off; the server logged no errors.
- [ ] Build 1023 uploaded. First try 2026-12-20 20:01 CST: Xcode had no Apple account any more ("Failed to Use Accounts", then "No Accounts"); nothing was sent. A watcher uploads it as soon as Xcode has an account again.
- [ ] Privacy policy section 11 live on rentnking.com (owner ticket, below).
- [ ] Firebase console: Google signals off; no Google Ads, AdMob or other ad network links (Gary).
- [ ] App Privacy entered in App Store Connect as in the table below (Gary).
- [ ] The sign-in Apple's reviewers use still works.
- [ ] Rent 'n King's Dispatch shows dates month first (12/20/2026). If it shows 20/12/2026, Kabba's `DATE_FORMAT` must be set to `m/d/Y` on that installation (a server setting, with Gary's yes); the app shows the date Kabba sends.

## Privacy label (corrected 2026-12-20 evening; build 1023)
On 2026-12-20 the store page said **"Data Not Collected"**, which did not match this or earlier versions. Only Gary can enter the label, in App Store Connect › App Privacy; it is not part of the build. The app's own privacy file (`PrivacyInfo.xcprivacy`) lists exactly this table from build 1023 on.

| App Store Connect data type | What the app sends | Linked | Purpose |
|---|---|---|---|
| Name, Email Address, Phone Number, Physical Address | Employees' sign-in; customers' details on orders, deliveries and returns | Yes | App Functionality |
| Payment Info | Card number typed on the order payment screen, sent to Kabba to place the order | Yes | App Functionality |
| Purchase History | Rental orders placed or changed in the app: products, dates and prices, with the customer | Yes | App Functionality |
| Photos or Videos, Audio Data | Delivery, return, damage, part and driver's license pictures; videos with their sound | Yes | App Functionality |
| Other User Content | Checklist answers, notes, signatures | Yes | App Functionality |
| User ID | The signed-in employee | Yes | App Functionality |
| Device ID | The app's own installation id and push notification address (sent to Kabba with the employee); Firebase's app instance id and the iPhone's vendor id (IDFV) | Yes | App Functionality, Analytics |
| Product Interaction | Firebase Analytics: app opens, screens, sessions, notification opens | Yes | Analytics |
| Coarse Location | Firebase Analytics derives a general area from the network address; the app never uses Location Services | Yes | Analytics |
| Crash Data | Firebase Crashlytics crash reports | Yes | App Functionality |
| Other Diagnostic Data | Device model, iOS version, app version and build (Crashlytics, Analytics, and every request to Kabba) | Yes | App Functionality, Analytics |
| Other Data Types | Driver's license expiration date, sent with the license photos | Yes | App Functionality |

**Used for tracking: No.** No advertising id (AdSupport is not in the app, no tracking permission), no ads, nothing shared with data brokers. From build 1023 the app also tells Google Analytics not to use its data for ad personalization (`GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS` = false), whatever the Firebase project's own settings are.
**Not collected:** precise location, contacts, calendar (the app asks for access but adds nothing and sends nothing), health, browsing or search history, sensitive info. Firebase Auth is part of the app but not used.

### The three questions (2026-12-20)
1. **Purchase History: yes.** Employees place and change rental orders in the app (products, dates, prices, card payment), and those orders are tied to the customer. Apple's "Purchase History" covers that; the label had "purchases" under not collected, which was wrong.
2. **Analytics, coarse location and crash data: linked.** The app never gives Firebase the employee's name or account (no user id, no custom keys). But Google Analytics keys every event to its app instance id and collects the iPhone's vendor id (IDFV), and Crashlytics files each report under an installation id; the area Analytics derives from the network address is stored with the same events. These ids last as long as the app is installed. Apple counts data as linked when it is tied to the person's device and not de-identified before it leaves the phone, so these are declared linked. (`IS_ANALYTICS_ENABLED` = false in `GoogleService-Info.plist` does not switch Analytics off: Google's documentation names only `FIREBASE_ANALYTICS_COLLECTION_ENABLED` and `FIREBASE_ANALYTICS_COLLECTION_DEACTIVATED` in Info.plist, and the app sets neither.)
3. **Policy, label and privacy file: not consistent before this change.** The label said "Data Not Collected"; the privacy file listed nothing; the published policy (rentnking.com/privacy-policy, last updated January 20, 2024) describes the website only. Build 1023's privacy file and the table above now agree; the policy gains section 11 (below).

Gary accepted the table on 2026-12-20 and asked for the policy update, with Delivery and Return wording (no "pickup") and no retention promise the business cannot keep.

## Privacy policy: section 11, the KABBA.AI app (Gary's instruction, 2026-12-20)
- **Which policy.** The App Store lists `https://rentnking.com/privacy-policy` as KABBA.AI's privacy policy (store page, 2026-12-20; the developer website is `https://rentnking.com/`). It opens without signing in (HTTP 200), and rentnking.com links to it in its footer and cookie notice.
- **Several rental companies.** Six rental companies besides the Test Shop run Kabba and can use the app, so section 11 is written for all of them: each company keeps its own Kabba system, is responsible for its own customers' information, and receives privacy requests; Rent 'n King passes on requests that reach it by mistake. Other companies' websites are not touched.
- **Retention and deletion.** No periods and no deletion schedule are promised. Kabba keeps rental records until someone removes them; it can also prune some media (the video retention setting, which is off unless switched on; task media; equipment audit records). The text therefore says each company keeps the information "for as long as it considers necessary … or as required by law", that some media "may be removed sooner", and that a deletion request can be refused for information needed for accounting, tax, insurance, legal reasons or disputes.
- **What changes.** "Last Updated" becomes the day it is applied, the introduction gains one sentence pointing to section 11, and section 11 goes in before the closing line. Nothing else changes. The exact text is in `privacy/add-app-section-to-privacy-policy.php` (`SECTION_11`).
- **How it is applied.** With an owner ticket: the script works only on Rent 'n King's database, checks that each anchor appears exactly once, cleans the text exactly as Kabba admin › Configurations › Privacy Policy › Save does, writes that one setting and prints the previous text as its backup. It was rehearsed on 2026-12-20 on a test copy of production's code (36cbf679e) holding Rent 'n King's current text. Results: wrong database refused, apply without confirmation refused, check wrote nothing, apply made exactly the three changes, the backup matched the old text byte for byte, a second run changed nothing, and the page rendered. Proposed to the gateway as sha256 `05e0fdd873bfff8fcd8f7e8f4c3ad9de9d6df84c9bd3e692e45be5452a19d0d6` (label rnk-privacy-app-section); command `-- @php @script --root=/home/rentnking/public_html --expect-database=rentnking_kabba2 --mode=apply --confirm=UPDATE`.
- **Inside the app.** The app has no link to the policy. Apple's guideline 5.1.1(i) asks for one "within the app in an easily accessible manner". 1.0.33 and earlier passed review without it; adding it would be a new build.

## Firebase: advertising and data sharing (checked on the 1023 archive, 2026-12-20)
- No advertising id: neither the app nor its frameworks link AdSupport or App Tracking Transparency, there is no tracking permission text, and the app needs iOS 15.6 or later, where iOS returns a blank advertising id to an app that has not been allowed to track.
- No advertising or attribution SDKs: Firebase Analytics, Crashlytics and Messaging 10.28 only (Firebase Auth is linked but unused).
- Ad personalization off in the app: `GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS` = false.
- Not visible from here (Gary, in the Firebase console and Google Analytics): Google signals must be off, and the Firebase project and its Analytics property must not be linked to Google Ads, AdMob or any other ad network. Recommended: turn off sharing with "Google products & services" in Analytics › Admin › Account settings.

## App Store Connect, in order (Gary)
1. **App Privacy:** enter the table above (every type linked, none used for tracking) and publish it. Privacy Policy URL stays `https://rentnking.com/privacy-policy`.
2. **Version 1.0.34 › What's New:** paste the text from `Scripts/whats-new.sh 1.0.34`, without the line about the delivery video ("When the machine changes …"), which only works once Kabba #520 is live.
3. **Build:** choose **1023** (never 1022) once App Store Connect shows it as processed.
4. **App Review Information:** check that the sign-in for Apple's reviewers still works.
5. **App Store Version Release:** "Automatically release this version". Phased release is optional; for a staff app, release to everyone at once.
6. **Add for Review › Submit to App Review.**

## If something goes wrong after release
- Older Kabba servers do not answer with the size and checksum of a stored video. The app then works as 1.0.33 did: it accepts the server's answer and shows "Synced" instead of "Stored in Kabba, checked".
- An App Store version cannot be taken back. Stop new installs by removing the app from sale, or ship 1.0.35 with the fix.
- Equipment Damage Management stays hidden as long as a company has it switched off in Kabba.
- Without Kabba #520 the app never asks "Use the video you already have?": Kabba does not send `earlier_delivery_videos`, so the delivery video is required as in 1.0.33. The question appears by itself once #520 is live; no app update is needed.
- 1.0.33 and 1.0.34 keep waiting records in the same form: 1.0.34 opens what 1.0.33 saved (checked 2026-12-20 with five refused records and their files: unchanged, and not sent again).
