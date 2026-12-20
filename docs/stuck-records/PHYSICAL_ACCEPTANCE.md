# Records Kabba cannot accept: checks on a real iPhone

**For Gary.** One step at a time, on the test build and the test server. The safety rules at the top of `docs/dispatch-offline-phase-6/PHYSICAL_ACCEPTANCE.md` apply. Run T1 once more on a phone with the current 1.0.33 code, pointed at the same test server: the server change alone must already stop the repeating there.

**It fails** if an answer, photo or video disappears without a person removing it, or if the same record is sent again and again.

## Before you start
- [ ] Settings › Sync Status says **All synced**. Two test deliveries, T1 and T2, are in Dispatch.

## T1. The order is deleted while the phone is offline
- [ ] Open T1 and T2 online once, then go offline. On T1, fill in the driver checklist, tap **Load Map & Go**, and record a short video.
- [ ] On T2, also offline, take a photo.
- [ ] Claude deletes the order of T1 on the test server.
- [ ] Go online. Within a few minutes T2's photo is **synced**, and T1's records are under **Needs Attention**. Open one: it says **"This order was deleted"**. **Screenshot.**
- [ ] In Kabba, Mobile Sync Issues names the order and what was recorded.
- [ ] Wait 15 minutes. Claude confirms T1's records were not sent again.
- [ ] Close and reopen the app. T1's records and the video are still there.

## T2. The order comes back
- [ ] Claude restores the order on the test server.
- [ ] Tap **Try Again** on each record. All are synced, Kabba shows the step and **one** video, and the Mobile Sync Issues are closed.

## T3. Kabba itself has a fault
- [ ] Claude makes the test server fail for one record only.
- [ ] Take a photo on another order. It is synced although the first record keeps failing.
