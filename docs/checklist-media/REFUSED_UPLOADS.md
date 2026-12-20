# Refused uploads: which ones count on the phone

Documented on 2026-12-20, then corrected for broken files the same day (Gary: "Correct any behavior that allows a corrupt or incomplete video to be treated as successfully stored, while preserving legitimate checklist recovery workflows").

## The rule since 1.0.34
Kabba can refuse a photo or video for good. The record then moves to **Needs your attention** in Settings › Sync. What happens to the requirement depends on why:

| Why | Counts as done? | What the app says |
|---|---|---|
| **The file is broken**: the video stops before its end, the file is gone from the phone or changed, or Kabba's copy is not the same file | **No**, in no state, also after Try Again until Kabba has it complete | "The video is not complete · record it again" |
| **Something about the order**: deleted, reassigned, not allowed, a server rule | Yes, as before | "Video saved on this phone · office review needed" |

In both cases the record and its file stay on the phone until a person removes them.

## Why the second kind still counts
The driver did the work, and an upload the server refused for a reason of the order is the office's problem. Asking for the same video again at the customer's site would not fix it. The rule dates from 2026-09-11 (`877782c`).

So an order can still be completed while Kabba holds no video for it, for a reason of the order. The traces are the phone's record and the Mobile Sync Issue.

## How a broken file is found
1. **Recording and choosing** (`VideoPreparation`): the original has to be a whole file. The smaller copy made from it is checked: whole, as long as the original, readable to its last picture. The original is deleted only when the copy is safe in the sync queue.
2. **Before sending** (`MediaIntegrity.facts`): the file is there, has the size and checksum it was saved with, and is a whole video.
3. **After Kabba answered** (`MediaIntegrity.confirmed`): Kabba reads its stored copy back and answers with its size and checksum. The phone lets its file go only when they are its own. An older Kabba answers with the size alone, and that is compared.

## Where it lives
- `EffectiveFieldState.countsAsDurableEvidence(_ op:)`: a broken file is never evidence. Used by `LegCompletionRequirements`, `MediaRequirementPolicy` and the delivery-video rules.
- `LegCompletionRequirements.status(from:)` returns `satisfiedNeedsAttention` for a refusal of the second kind.
- `LegCompletionEvaluatorTests` and `MediaIntegrityTests` hold both in place.

## Nearby
- A refused record does not hold back other records.
- The question about an earlier video (`EarlierDeliveryVideo`) offers only a video Kabba has complete or can still receive. Kabba refuses to confirm one it does not have complete.
- Terms & Conditions signatures already work the strict way: a refused signature never counts.

## If the second kind is ever changed
Decide first what the driver should do when Kabba refuses a video at the customer's site: record it again, or complete with a manager's override.
