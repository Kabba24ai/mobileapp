# Earlier delivery video: checks on a real iPhone

**For Gary.** One step at a time, on the test build and the test server. The safety rules at the top of `docs/dispatch-offline-phase-6/PHYSICAL_ACCEPTANCE.md` apply: never log in by hand, no App Store copy on the same phone, "offline" means Airplane Mode on **and** Wi-Fi off.

A simulator cannot show these things: a real camera recording, a long upload over a weak mobile signal, iOS continuing an upload after the app is closed, and a phone that was locked in between.

**It fails** if the app asks for a second video of a machine that was already filmed and confirmed, or lets a delivery finish without any video.

## Before you start
- [ ] The test server has the server change. The phone has the test build. Settings › Sync Status says **All synced**.
- [ ] Four test deliveries (V1 to V4) and two test returns (R1, R2) are in Dispatch. Two machines of the same kind are free.

## V1. The reported case
- [ ] Open V1, go to its photos and videos, and record a **20-second video**. Wait until it says it is synced.
- [ ] On Assembly Review, pick the **other machine**.
- [ ] Open the checklist, answer everything, submit.
- [ ] The app asks **"Use the video you already have?"** and names the time and the new machine with its ID (two machines of one kind can share a name). **Screenshot.**
- [ ] Tap **Yes, use that video**. The app goes to the order, **not** to the media screen. The video tile is done.
- [ ] Complete the delivery. Nothing asks for another video.
- [ ] In Kabba, the order shows **one** video, at the new machine, with an entry in the order history. **Screenshot.**

## V2. "No" still needs a new video
- [ ] The same as V1, but answer **No, record a new video**. The media screen opens and says a delivery video is still needed.
- [ ] Try to complete the delivery without one. The app does not accept it.
- [ ] Take a **photo** only. Still not accepted.
- [ ] Record a video. Now it is accepted.

## V3. Offline, closed and reopened
- [ ] Open V3 once online, then go offline.
- [ ] Record a video, pick the other machine, complete the checklist, answer **Yes**.
- [ ] Close the app (swipe it away) and open it again, still offline. V3 does not ask for a video. Sync Status shows records waiting.
- [ ] Go online. Within a few minutes Sync Status says **All synced**. Kabba shows one video, at the new machine.

## V4. Weak signal, app closed during the upload
- [ ] Wi-Fi off, mobile data on. Settings › Developer › Network Link Conditioner: **Very Bad Network** (or a place with one bar).
- [ ] Record a **2-minute** video, pick the other machine, complete the checklist, answer **Yes** while the video is still uploading.
- [ ] Lock the phone for 2 minutes, then close the app and wait 5 minutes.
- [ ] Open it. No question, no request for a second video. Once synced, Kabba shows one video, at the new machine.
- [ ] Switch the Network Link Conditioner **off**.

## V5. Nothing changed for a normal delivery
- [ ] On another delivery, pick the machine **first**, then film, then complete the checklist. No question appears.

## R1. Return, video
- [ ] Record a return video, complete the return checklist. The app goes to the order and asks for nothing more.

## R2. Return, photo, offline
- [ ] Offline: take a return photo, complete the checklist, close and reopen the app. Nothing more is asked. Go online: one photo in Kabba.
- [ ] On a return with **no** photo or video, the app still asks for one.

## With Damage Management on
- [ ] Repeat V1 and R1 with the module on. On My Way works for a healthy machine. For a machine with blocking damage it is refused for the **delivery** only, never for the return.
