# Refused uploads count as done on the phone

Known behavior, not changed in 1.0.34. Gary asked on 2026-12-20 to document it and leave it alone for now.

## What happens
A driver records the delivery video (or the return media, or a checklist). Kabba refuses it for good, and the record moves to **Needs your attention** in Settings › Sync.

The phone still counts that requirement as done:
- Order Details does not ask for another video.
- The driver can complete the leg. The app shows its sync warning in place of the success message.
- The record stays on the phone with its file until someone uses **Try Again** or removes it. Kabba lists it under Mobile Sync Issues when the phone can report it.

So an order can be completed while Kabba holds no video for it. The only traces are the phone's record and the Mobile Sync Issue.

## Why it was built this way
The driver did the work, and an upload the server refused is the office's problem to sort out. Asking for the same video again at the customer's site would not fix a server refusal. The rule dates from 2026-09-11 (`877782c`).

## Where it lives
- `LegCompletionRequirements.status(from:)` returns `satisfiedNeedsAttention` when a refused record is the only evidence.
- `MediaRequirementPolicy.deliveryVideoSatisfied` accepts any record that is still on the phone, whatever its state.
- `LegCompletionEvaluatorTests` holds both cases in place.

## What 1.0.34 does change nearby
- A refused record no longer holds back other records.
- The question about an earlier video (`EarlierDeliveryVideo`) offers only a video Kabba really has or can still receive. A missing or refused video is never offered, so the normal requirement applies.

## If it is changed later
Decide first what the driver should do when Kabba refuses a video at the customer's site: record it again, or complete with a manager's override. Terms & Conditions signatures already work the strict way: a refused signature never counts.
