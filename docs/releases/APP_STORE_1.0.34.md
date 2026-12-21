# App Store submission: 1.0.34 (1024)

| Field | Value |
|---|---|
| App | KABBA.AI, `com.RentnKingNew.app`, App Store id 6751110122 |
| Version and build | 1.0.34 (1024). Never submit 1022 (privacy file) or 1023 (no Privacy Policy link). Live today: 1.0.33 (1021) |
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
- [x] Build 1024 = 1023 plus a Privacy Policy link on the sign-in screen and in Settings (`https://kabba.ai/privacy-policy`, opened in Safari), branch `release/1.0.34-1024`, 2026-12-21: core tests 980, 0 failures; hosted tests 455, 0 failures (3 new: the address, and each link opens it, is a full finger high, is not covered and needs no scrolling on the smallest iPhone); the Privacy Policy walk passed on the simulator (both links open the published policy in Safari without signing in; the way back returns to the same screen; ends signed out); the signed-out hosted test passed.
- [x] Works with Rent 'n King's server as it is, without #520 (2026-12-20): the five light-design walks (delivery with the call, departure and arrival, return, Queue Line / Schedule / Orders, customers, suppliers, Rental Ready, audit, settings) passed against a test copy of production's commit 36cbf679e with Damage Management off; the server logged no errors.
- [x] Build 1024 archived from f3b1446 (tag `v1.0.34-1024`): preflight passed; stamped f3b1446a0f2d, clean; signed export "Apple Distribution", `aps-environment` = production, `get-task-allow` = false; no test sign-in code; the app holds `https://kabba.ai/privacy-policy`; privacy file identical to 1023's (16 types, all linked, none tracking; tracking off, no tracking domains); `GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS` = false; `IS_ADS_ENABLED` = false; no tracking permission, no SKAdNetwork entries, no AdSupport, App Tracking Transparency or AdServices linked; permissions asked: camera, microphone, photo library, calendar (no location).
- [x] **Build 1024 uploaded** 2026-12-21 02:30 CST ("Upload succeeded").
- [ ] ~~Build 1023 uploaded.~~ Not uploaded, superseded by 1024 (Gary, 2026-12-21). First try 2026-12-20 20:01 CST: Xcode had no Apple account. When Gary signed in again, the watcher started an upload at 01:52 CST on 2026-12-21. It was stopped at Gary's instruction at 01:53, while it waited for App Store Connect's analysis of the package, before the upload itself. If App Store Connect lists a 1023 anyway, leave it unused.
- [x] The KABBA.AI privacy policy is published at `https://kabba.ai/privacy-policy` ("Last updated: 12/21/2026"); Gary confirmed it on 2026-12-21. It opens in a browser without signing in, and its "KABBA.AI Mobile App" section covers every type in the App Privacy table, Firebase, no advertising or tracking, retention, deletion requests and withdrawing consent (checked against the table below, 2026-12-21).
- [x] ~~Privacy policy section 11 on rentnking.com.~~ Abandoned (Gary, 2026-12-21): the app's policy is `https://kabba.ai/privacy-policy`. The Rent 'n King policy is unchanged; the gateway proposals `a0a73f5b…` and `05e0fdd8…` were never authorized or run.
- [ ] Firebase console: Google signals off; no Google Ads, AdMob or other ad network links; every Analytics data-sharing setting off (Gary; the policy's promise that service providers protect the data relies on the last one).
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

## Privacy policy: section 11 for rentnking.com (prepared 2026-12-20, NOT APPLIED)
Gary chose `https://kabba.ai/privacy-policy` as KABBA.AI's permanent policy on 2026-12-21; this Rent 'n King update is not to be authorized or run. The notes stay because the facts behind them (what the app collects, what Kabba deletes, what the app lets a person withdraw) are what the KABBA.AI policy must cover.

- **Which policy.** The App Store lists `https://rentnking.com/privacy-policy` as KABBA.AI's privacy policy (store page, 2026-12-20; the developer website is `https://rentnking.com/`). It opens without signing in (HTTP 200), and rentnking.com links to it in its footer and cookie notice.
- **Several rental companies.** Six rental companies besides the Test Shop run Kabba and can use the app, so section 11 is written for all of them: each company keeps its own Kabba system, is responsible for its own customers' information, and receives privacy requests; Rent 'n King passes on requests that reach it by mistake. Other companies' websites are not touched.
- **Who the app is for (Gary, 2026-12-21).** 11.1 says the app is intended for the authorized personnel of the rental companies that use Kabba, not that it is unavailable to the public (it is on the public App Store).
- **Retention and deletion, checked against production's code (36cbf679e).** Kabba deletes no customers or orders on a schedule. It does remove some media sooner: attachments of completed Task Center tasks (automatically), older completed equipment audits (automatically, keeping a number per category), and delivery and return videos (only when the company switches video retention on; every installation starts Off). So 11.6 promises no period: each company keeps the information "for as long as it considers necessary … or as required by law", and "some photos and videos are removed sooner, automatically or under the company's settings". Firebase data is kept for Google's own periods. 11.7 says a deletion request can be refused for information needed for accounting, tax, insurance, legal reasons or disputes.
- **Service-provider protections.** Google acts as a processor for Firebase and Google Analytics under its data processing terms (Firebase Data Processing and Security Terms; Google Analytics help, "Data sharing settings"). With every Analytics data-sharing setting off, Analytics data is used only to provide and maintain the Analytics service, so 11.4's "not shared with Google for its other products or for advertising" holds only once Gary has switched those settings off (checklist). Card processors are bound by PCI DSS.
- **Withdrawing consent (new 11.8).** What the app actually allows: iPhone permissions (camera, microphone, photos, calendar, notifications) can be withdrawn in the iPhone's Settings, after which the work that needs them cannot be done; Analytics and crash reports are collected only when the app runs and stop when it is deleted (the app has no switch for them); customers can opt out of marketing as section 6 says; information already collected is handled as 11.7 says. The existing policy covers withdrawing consent only for website cookies and marketing.
- **What changes.** "Last Updated" becomes the day it is applied, the introduction gains one sentence pointing to section 11, and section 11 goes in before the closing line. Nothing else changes. The exact text is in `privacy/add-app-section-to-privacy-policy.php` (`SECTION_11`).
- **How it is applied.** With an owner ticket: the script works only on Rent 'n King's database, checks that each anchor appears exactly once, cleans the text exactly as Kabba admin › Configurations › Privacy Policy › Save does, writes that one setting and prints the previous text as its backup. The revised text was rehearsed on 2026-12-21 on a test copy of production's code (36cbf679e) holding Rent 'n King's current text. Results: wrong database refused, apply without confirmation refused, check wrote nothing, apply made exactly the three changes, the backup matched the old text byte for byte, a second run changed nothing, and the page rendered with 11.1 to 11.8 and no "pickup". Proposed to the gateway as sha256 `a0a73f5bb8aa7d8af436be39cbb86e705dcf8480b8b80891141292226a4f0a50` (label rnk-privacy-app-section-v2). It replaces the first proposal `05e0fdd8…`, which must not be authorized. Command: `-- @php @script --root=/home/rentnking/public_html --expect-database=rentnking_kabba2 --mode=apply --confirm=UPDATE`.
- **Inside the app (build 1024).** A Privacy Policy link at the bottom of the sign-in screen, and a Privacy Policy row under Sync in Settings, open `https://kabba.ai/privacy-policy` in Safari, as the app already opens directions and phone numbers; iOS's "◀ KABBA.AI" link returns to the same screen. On 2026-12-21 that address showed KABBA's current policy ("Last updated: 11/24/2026") without signing in; the site is a single-page app, so the server answers HTTP 200 for any address and only a browser shows whether the policy itself is there. Apple's guideline 5.1.1(i) asks for this link. (Safari's in-app view was tried first: on the iOS 26 simulator its Done button did not close it when the UI test tapped it, so the established way was used instead. The Damage screen's "Open billing on the web" uses that in-app view; check its Done button on a phone before Damage Management is switched on.)

## What the KABBA.AI policy must cover (Apple guideline 5.1.1(i) and the App Privacy table above)
The version of 11/24/2026 did not mention the mobile app. The version published on 12/21/2026 covers all seven points below in its "KABBA.AI Mobile App" section. Apple reviews the policy against the App Privacy label; the points:
1. **The app and who uses it.** KABBA.AI is the mobile app of Kabba, intended for the authorized personnel of the rental companies that use Kabba; not directed to children.
2. **What the app collects** (the label): customers' names, email addresses, phone numbers and addresses; rental orders (products, dates, prices); payment card details sent to the rental company's payment processor; photos and videos with sound (equipment, deliveries, returns, damage, parts); driver's license photos and expiration dates; signatures, checklist answers, notes; the employee's account; device model, iOS and app version, installation and notification identifiers; usage analytics, an approximate area from the network address, crash reports.
3. **Uses**, and that each rental company's information stays in its own Kabba system and is not shared with other rental companies.
4. **Service providers**: Google Firebase (notifications, Google Analytics for Firebase, Crashlytics) and the payment processor, with a statement that they protect the data as the policy does (true once every Analytics data-sharing setting is off; Google is a processor under its data processing terms; card processors under PCI DSS).
5. **No advertising or tracking** across other companies' apps or websites (the label says not used for tracking).
6. **Retention and deletion**: kept as long as necessary or as the law requires; some photos and videos are removed sooner, automatically or under the company's settings (no fixed periods: Kabba prunes completed-task attachments and older audits automatically, videos only when a company turns video retention on). The current "Data Retention" section already fits; it should name the app's data too.
7. **Withdrawing consent and asking for deletion**: iPhone permissions (camera, microphone, photos, calendar, notifications) can be withdrawn in the iPhone's Settings; analytics and crash reports stop when the app is deleted; customers contact their rental company (or KABBA, which passes the request on); employees contact their employer; information needed for accounting, tax, insurance, legal reasons or disputes may be kept.
The wording prepared for rentnking.com (section 11 in `privacy/add-app-section-to-privacy-policy.php`, `SECTION_11`) covers all seven and can be adapted, with KABBA in place of Rent 'n King.

## Firebase: advertising and data sharing (checked on the 1023 archive, 2026-12-20)
- No advertising id: neither the app nor its frameworks link AdSupport or App Tracking Transparency, there is no tracking permission text, and the app needs iOS 15.6 or later, where iOS returns a blank advertising id to an app that has not been allowed to track.
- No advertising or attribution SDKs: Firebase Analytics, Crashlytics and Messaging 10.28 only (Firebase Auth is linked but unused).
- Ad personalization off in the app: `GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS` = false.
- Not visible from here (Gary, in the Firebase console and Google Analytics): Google signals must be off, and the Firebase project and its Analytics property must not be linked to Google Ads, AdMob or any other ad network. Required for section 11.4: switch off every data-sharing setting in Analytics › Admin › Account settings ("Google products & services" and the others listed there). Analytics data is then used only to provide the Analytics service.

## App Store Connect, in order (Gary)
1. **App Privacy:** enter the table above (every type linked, none used for tracking) and publish it. Set the **Privacy Policy URL** to `https://kabba.ai/privacy-policy` (App Privacy › Privacy Policy, Edit).
2. **Version 1.0.34 › What's New:** paste the text from `Scripts/whats-new.sh 1.0.34`, without the line about the delivery video ("When the machine changes …"), which only works once Kabba #520 is live.
3. **Build:** choose **1024** once App Store Connect shows it as processed. Never 1022 or 1023.
4. **App Review Information:** check that the sign-in for Apple's reviewers still works.
5. **App Store Version Release:** "Automatically release this version". Phased release is optional; for a staff app, release to everyone at once.
6. **Add for Review › Submit to App Review** (the KABBA.AI policy was confirmed published on 2026-12-21).

## If something goes wrong after release
- Older Kabba servers do not answer with the size and checksum of a stored video. The app then works as 1.0.33 did: it accepts the server's answer and shows "Synced" instead of "Stored in Kabba, checked".
- An App Store version cannot be taken back. Stop new installs by removing the app from sale, or ship 1.0.35 with the fix.
- Equipment Damage Management stays hidden as long as a company has it switched off in Kabba.
- Without Kabba #520 the app never asks "Use the video you already have?": Kabba does not send `earlier_delivery_videos`, so the delivery video is required as in 1.0.33. The question appears by itself once #520 is live; no app update is needed.
- 1.0.33 and 1.0.34 keep waiting records in the same form: 1.0.34 opens what 1.0.33 saved (checked 2026-12-20 with five refused records and their files: unchanged, and not sent again).
