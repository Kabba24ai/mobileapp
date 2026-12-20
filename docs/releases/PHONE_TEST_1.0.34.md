# 1.0.34: test session on a real iPhone

**For Gary.** One short session that replaces running the separate lists in `docs/checklist-media` and `docs/stuck-records` one after the other. It covers what a simulator cannot show: the real camera, video, a weak signal, and iOS closing the app. Claude runs the test server on the Mac, watches it, and says when to go on.

**Safety**
1. Before anything else, open the current Kabba app and look at Settings › Sync. It must say **All synced**. If it does not, stop: that work has to reach Kabba first.
2. Delete the current Kabba app from this phone. The test version needs an empty start, so it can never use your real sign-in. You get the normal app back from the App Store afterwards.
3. Never sign in by hand. If you see the Login screen, stop and tell Claude.
4. "Offline" means Airplane Mode on **and** Wi-Fi off.
5. All orders, people and machines are invented.

**Stop the release** if a photo, video or answer disappears, if the app asks for a video that was already filmed and confirmed, if a delivery can finish without its video, if a record is sent again and again, or if the app crashes.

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
- [ ] Wi-Fi off, mobile data on, in a spot with one bar (or Settings › Developer › Network Link Conditioner › Very Bad Network). Record a **2-minute** video.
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
- [ ] Claude closes the test server. Delete the test version and install Kabba from the App Store again.

| Part | Result | Notes |
|---|---|---|
| 1 | | |
| 2 | | |
| 3 | | |
| 4 | | |
| 5 | | |
| 6 | | |
| 7 | | |
