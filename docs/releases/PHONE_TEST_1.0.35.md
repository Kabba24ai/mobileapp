# 1.0.35: test session on a real iPhone

**For Gary.** One session on your iPhone with the **Kabba TEST** app copy, against a test server on the Mac with invented data. It covers what the simulator cannot: the real camera, a real loss of signal, iOS closing the app, and the look on your phone. Claude runs the server, watches it, and says when to go on.

**Safety**
1. The Kabba app you use every day stays as it is, with its sign-in, its waiting records and its files. Do not delete it or update it for this test.
2. Use only **Kabba TEST**. It has its own storage and sign-in, and it talks only to the test server on the Mac.
3. Never sign in by hand. If you see the Login screen, stop and tell Claude.
4. "Offline" means Airplane Mode on **and** Wi-Fi off.
5. All machines, orders and people are invented. Photos come from the camera or from the three test pictures Claude puts on the phone; never pick one of your own.
6. Analyze Damage runs in the server's simulated mode: nothing is sent to an AI provider.

**Stop the release** if a report, photo or video disappears or is sent twice; if Manage Location changes a location without Confirm location; if saving an action plan does anything besides saving the plan; if a service ticket appears without the ticket form being submitted; or if the app crashes.

## 1. Home and Damages list
- [ ] Home: the KABBA.AI logo on the black panel lines up with the tiles. Nothing else on Home moved.
- [ ] Equipment › Damages: no search bar above the list. Filters holds "Equipment ID or name". Search TL-0001, then **Reset**: the search is cleared.

## 2. A damaged machine nobody described (TR-0011)
- [ ] One **Next Step Needed** panel. **Edit**, change the wording, save. It shows your name and time.
- [ ] **Dispatch** (left) and **+ Report Damage** (right). Dispatch opens the Manual Dispatch form with the machine filled in; there is no General choice. Cancel.
- [ ] **✎ Manage Location** beside the location: choose Move to Store, the other store, a reason. The page says what will happen. **Confirm location**. The page shows the new store, and the history shows "Location recorded".

## 3. Report Damage to a service ticket (TL-0001)
- [ ] + Report Damage with a camera photo and a short video. In **Repair assessment** choose Create Service Ticket. The button reads **Save Damage & Continue to Service Ticket**.
- [ ] Go offline, then tap it. The next page says the damage is saved and **Not sent yet**; no ticket form is offered.
- [ ] Close the app, open it, go online. The page (or Damages › the machine) gets the damage to Kabba once. **Continue to Service Ticket** opens the ticket form on the web, filled in. Do **not** submit it: Claude confirms no ticket exists.

## 4. Action plan (TL-0001)
- [ ] The plan from before shows as action 1 with its full wording.
- [ ] Add Create Service Ticket and an **Other** action with "Save to the company list". Move one up. Set action 1 to In Progress. Save.
- [ ] The machine page lists the actions in order with their status. **Open action ›** on Create Service Ticket asks which damage, then opens Report Damage. Cancel. Claude confirms saving the plan did nothing else.

## 5. Analyze Damage (TL-0001)
- [ ] Media & evidence › **Analyze Damage**: the notice comes first. Confirm. The draft says what it used. **Accept Plan** fills the plan form; nothing is saved until you save it. Cancel.

## 6. Manual Dispatch and Inventory Transfer (TL-0031)
- [ ] Dispatch › **+ Manual Dispatch** under the filters. Inventory Transfer, TL-0031: From is locked, To lists the other store. Create it once.
- [ ] Manage Location on TL-0031 now refuses, names the transfer and links to it.
- [ ] Offline: + Manual Dispatch cannot load or create; it says so with Try again, and nothing is kept to send later. Online again, Try again works.

## 7. The module off
- [ ] Claude switches Damage Management off. Damages disappears; + Manual Dispatch stays. Claude switches it back.

## Afterwards
- [ ] Claude stops the test server. Kabba TEST can stay or be deleted (only that one), as you prefer.

### Results
