# 1.0.34: test session on a real iPhone

**For Gary.** One short session that replaces running the separate lists in `docs/checklist-media` and `docs/stuck-records` one after the other. It covers what a simulator cannot show: the real camera, video, a weak signal, and iOS closing the app. Claude runs the test server on the Mac, watches it, and says when to go on.

**Safety**
1. The Kabba app you use every day stays on the phone, with its sign-in, its waiting records and its files. Do not delete it and do not update it for this test.
2. Claude installs a second app beside it, named **Kabba TEST**. It has its own id, storage and sign-in, and it talks only to a test server on this Mac. Open that one for every step below.
3. Never sign in by hand. If you see the Login screen, stop and tell Claude.
4. "Offline" means Airplane Mode on **and** Wi-Fi off.
5. All orders, people and machines are invented.

**Stop the release** if a photo, video or answer disappears, if the app asks for a video that was already filmed and confirmed, if a delivery can finish without its video, if a record is sent again and again, or if the app crashes.

## 0. Videos of every length (orders 92031 to 92036) — Claude drives the phone
The phone is unlocked, Auto-Lock is set to Never, and it lies beside the Mac. `VideoLengthsDeviceUITests` does the tapping; nobody has to touch it.
- [ ] Films 5, 10, 20 and 30 seconds with the camera and sends them. Claude compares size, checksum and length of what Kabba stored with what left the phone.
- [ ] Plays every stored file on this iPhone from start to end. Each has to end by itself at its full length.
- [ ] Opens a stored video inside the app and watches it to the end.
- [ ] 60 and 125 seconds: both cameras in the app stop at 30 seconds, so longer videos come only from the photo library. `VideoPreparationHostedTests` makes them on this iPhone and runs them through the same preparation. Nobody's own photo library is opened.
- [ ] The test server stops in the middle of an upload and comes back: the video arrives once, complete.

## 1. Normal delivery and return (order 92005)
- [ ] Assembly Review: confirm the machine. Delivery checklist: answer, sign, record a **20-second video** with sound. Complete the delivery.
- [ ] Play the video on the phone. Picture and sound are right.
- [ ] Return the same order: checklist, one return **photo**. Nothing is asked twice.

## 2. Video first, then another machine (orders 92001 and 92002)
- [ ] 92001: record a video first, then pick another machine on Assembly Review, then do the checklist. The app asks **"Use the video you already have?"** and names the new machine. Tap **Yes**. No second video is asked for. Complete the delivery.
- [ ] 92002: the same, but tap **No, record a new video**. The delivery cannot finish until a new video is recorded. A photo is not enough.

## 3. Offline, closed and reopened (order 92003)
- [ ] Open the order once, go offline, record a video, change the machine, do the checklist, tap **Yes**.
- [ ] Swipe the app away and open it again, still offline. Everything is still there. Settings › Sync shows it waiting.
- [ ] Go online. It reaches **All synced** by itself.

## 4. Weak signal, app closed during the upload (order 92004)
- [ ] Wi-Fi off, mobile data on, in a spot with one bar (or Settings › Developer › Network Link Conditioner › Very Bad Network). Record a **30-second** video.
- [ ] Lock the phone while it uploads, then close the app. Wait 5 minutes. Open it.
- [ ] No second video is asked for, and it finishes by itself. Switch Network Link Conditioner off.

## 5. Deleted order (orders 92011 and 92012)
- [ ] Open both, go offline. On 92011 tap **Load Map & Go** and record a short video. On 92012 take a photo.
- [ ] Claude deletes order 92011. Go online.
- [ ] 92012 is sent. 92011 is under **Needs Attention** with "This order was deleted". Its video still plays.
- [ ] Claude confirms nothing from 92011 is sent again. Close and reopen the app: the records are still there.

## 6. Damages (module switched on, on the test server only)
- [ ] Rental Ready › Damages: report damage on a machine with **two photos and a video** from the camera. Go offline halfway and finish it. It is sent once, after you go online.
- [ ] Open the machine's damage history: photos open, the video plays.
- [ ] Add a part with a photo.
- [ ] 92021: report damage that keeps its machine off rent, then try **On My Way**. It is refused in plain words. Changing the machine and Manual Dispatch still work.
- [ ] Claude switches the module off. The Damages button disappears; Rental Ready still works.

## 7. Machine hours
- [ ] On Rental Ready, enter machine hours and save. Claude confirms the number in Kabba. Enter a lower number: the app asks you to confirm.

## Afterwards
- [ ] Claude stops the test server. Delete **Kabba TEST** (only that one) from the phone.

### Results, 2026-12-20

iPhone 17 Pro Max, Wi-Fi, "Kabba TEST" 1.0.34 (1022), test server with the code of Kabba `main` plus #520. `VideoLengthsDeviceUITests` did every step; each file was measured on the server afterwards (size, checksum, every picture decoded).

| Part | Result | Notes |
|---|---|---|
| 0 | Passed | Camera: 5, 6, 8, 10, 15, 20 and 30 s, each stored once and whole, then played from the server to the last moment on this iPhone. 62 and 125 s: prepared on the iPhone without loss; stored files of that length played to the end. Three recordings from the live Rent 'n King server (10, 19 and 23 s) also played to the end. The stored 20 s video plays to its end inside the app |
| 1 | Passed in parts | Delivery checklist with signature and video, and a 10 s return video, on the iPhone. The return checklist: simulator |
| 2 | Passed | "Yes": no second video. "No": the new video is required and counts |
| 3 | Passed | Three videos waiting without service, app closed and reopened, all sent by themselves, once each |
| 4 | Passed on Wi-Fi | Upload broken off halfway four to eight times, app closed in between, a file that arrived without its end (refused), 25 KB per second: every video once and whole. Mobile data: open |
| 5 | Passed | The order deleted while its video waited: refused, kept on the phone with "This order was deleted"; after the order was restored, Try Again stored the same record once |
| 6 | Passed in parts | Damage report with one photo and a 12 s video from the camera, received once, the video whole and in the story; module switched off: filming and sending are the same. Offline report, parts and On My Way refusal: simulator |
| 7 | Simulator only | Passed there |

### Light design on the same iPhone, 2026-12-20 evening

"Kabba TEST" built from mobile PR #19 (commit after bb0ad26), Wi-Fi, the same test server. `LightLook1034UITests` drove the phone.

| Walk | Result | Notes |
|---|---|---|
| Delivery (`testA_delivery`) | Passed | Dispatch with All / Deliveries / Returns, driver and Today / All; Directions records nothing; Assembly Review; the three-step call; the Driver Checklist |
| Departure (`testA2_departure`) | Passed | Job #4: its machine has open test damage (DMG-00009), Load Map & Go is refused with the reason and nothing is recorded. Job #34: On My Way is recorded first (03:26 PM, this phone's time), then Arrived opens the order. The job has no address yet, so the app says Service Offline: this is how the app has always behaved when Maps cannot find the address |
| Return (`testB2_return`) | Passed | Purple return job and checklist |
| Boards (`testC_boards`) | Passed | Queue Line Pending / Staged / Completed, Schedule Truck / Store / All and Today / Tomorrow / All, Orders |
| Everything else (`testD_everythingElse`) | Passed | Customers, suppliers, Rental Ready, Equipment Audit, Settings |

### Mobile data and the photo library, 2026-12-20 evening

Same iPhone and test copy. For mobile data Gary approved a temporary HTTPS address for the test server: a Cloudflare quick tunnel to a small gate on this Mac that let through only Kabba's API and stored files behind a long random secret, never the test proxy's switches. It was closed straight after the tests (the address then answered 530) and nothing from outside reached it. Invented records only.

| Test | Result | Notes |
|---|---|---|
| Wi-Fi off in Settings | Passed | The phone itself reported mobile network only (5G) |
| Videos over mobile data | Passed | 10 s and 30 s filmed and sent; stored whole (300 and 899 pictures, all decoded); both played to the end on the phone over mobile data, and in the app |
| Photo library | Passed | Three made-up photos (colored quarters, "KABBA TEST PHOTO n OF 3") added with add-only access, found in Apple's picker by their exact time. Two went on an order's delivery media over mobile data, one on a damage report over Wi-Fi. All three checked on the server: they are the test photos. No other picture was chosen or recorded |
| Wi-Fi on again | Passed | The phone reported Wi-Fi in use again |

Seen through the temporary address only (two of two tries): with a fresh sign-in on mobile data, a machine chosen from the Damages list opened on Rental Ready. Over Wi-Fi with a normal server address it opened on Damages as it should. Damage Management is off on Rent 'n King, so nobody can meet it there; to be looked at before the module is switched on.

### Dates

Gary saw day-first dates (20/12/2026) in the review pictures. They came from the test servers, not from the app: Dispatch, the Driver Checklist, Schedule and Orders show the date exactly as Kabba sends it, and Kabba formats it with its `DATE_FORMAT` setting, which falls back to day first (`d/m/Y`) when an installation does not set it. The test servers had no setting. With the settings of Kabba's `.env.example` (`DATE_FORMAT=m/d/Y`, `DATE_TIME_FORMAT=m/d/Y - H:i`, America/Chicago) every screen reads 12/20/2026; the review pictures were taken again that way, on the iPhone 17, the iPhone SE and at the largest text size. The dates the app formats itself were already month first (MM/dd/yyyy, "Dec 20, 7:40 AM"). No app change.

The three test photos stay in the phone's photo library (Recents, 4:15 PM on 2026-12-20) for Gary to delete; the test had add-only access and could not delete them.
