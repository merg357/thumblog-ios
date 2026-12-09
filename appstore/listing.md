# ThumbLog: Plant Care Log — App Store Connect listing pack (PREPARED, not submitted)

Copy mirrors the Google Play listing for the same app (source:
`/home/hatch/workspace/google-play-apps/plant-care/release/listing/listing-text.md`),
with store wording adapted for the App Store. The shipped core is Android
vc3 / versionName 1.0.0 under the ThumbLog name (rebuilt 2026-11-19;
BUILD-RECORD.md in the plant-care project). Two documented adaptations:
(1) the Play description's "YOU NAME THEM. LEAFONCE NEVER GUESSES." line
carries the superseded LeafOnce name in the Play record — corrected to
THUMBLOG here (no LeafOnce/FernLog branding ships anywhere in the iOS
build); (2) the "no internet permission" clause is reworded for iOS —
the truth is identical (no account, no cloud, nothing leaves the device
except user-initiated export).

## Identity
- **Name:** `ThumbLog: Plant Care Log` (24)
- **Subtitle:** `Plant care log & reminders` (26)
- **Bundle ID:** com.mergifystudios.thumblog
- **SKU:** thumblog-ios
- **Categories:** Lifestyle (primary) / Utilities (secondary)
- **Price:** Free app + one $0.99 non-consumable IAP `pro_unlock` (StoreKit product submitted with the version; paywall screenshot in the review pack). No subscriptions.
- **Age rating:** expected 4+ (questionnaire at submission; no objectionable content).

## Promotional text (170 chars)
Plant apps charge up to $47.99 a year. ThumbLog Pro is $0.99, once. Care schedules, reminders, a due board that tells the truth, and a photo journal — all on your phone.

## Description
The big plant apps want $35.99–$47.99 a year — rent on your own watering can. ThumbLog doesn't. Download it free, and if you outgrow the free shelf, Pro is $0.99 once. Once. No subscription, no account, no ads, ever.

A DUE BOARD THAT TELLS THE TRUTH
Open ThumbLog and see exactly what needs doing today: what's overdue, what's due, what's done. A green ring fills as the day's care gets finished — water the fern, feed the monstera, mist the calathea, tap, tap, tap, ring closed. Tomorrow's list is already waiting underneath. Two or more cares due? One "Mark all done" tap logs the whole board — Saturday-morning watering is one event, not nine — with an undo if you tapped too fast.

SCHEDULES THE WAY YOUR PLANTS ACTUALLY LIVE
Every plant gets its own rhythm: water every 7 days, fertilize every 30, mist every 3, rotate weekly, repot every spring. One tap logs care done; the next due date works itself out. And care happens when it happens: watered yesterday but only logging it now? Log it as yesterday — or pick the date — and the next due date counts from the day you actually did it. Going away for the weekend? Snooze a due task by a day or three instead of logging care you didn't do. Reminders land at the time of day you pick.

THE GROWTH STORY (PRO)
A dated photo journal for every plant — the new leaf in March, the repot in June, the first flower you almost missed. Scroll a year of growing in one screen. This is the part people actually fall in love with.

YOU NAME THEM. THUMBLOG NEVER GUESSES.
ThumbLog does not identify plants and does not diagnose problems. There's no AI camera verdict and no fake "your plant is sick" alarm. You type the name — "Monstera by the window" — and ThumbLog remembers the routine you set for it. Honest software for people who know their own plants.

PRIVATE BY DESIGN
No sign-up, no account, no cloud. ThumbLog keeps everything on your phone, so your plants, photos and history cannot leave your device unless you export them yourself.

FREE vs PRO
Free: 3 plants, full care schedules and reminders, the due board, care logging and history — including backdated logging, snoozing, and mark-all-done.
Pro ($0.99, one time): unlimited plants, the photo journal, custom care types (prune, propagate, check roots — your words), CSV export, and full backup/restore including photos.

ThumbLog is a personal record-keeping tool. It does not provide plant identification, diagnosis, or care advice.

## Keywords (100 chars)
plant care log,watering reminder,houseplant tracker,plant journal,care reminders,plant care

## URLs
- **Privacy Policy URL:** https://mergifystudios.com/thumblog/privacy.html (page prepared in the Play project at `release/listing/privacy.html`; deploy is a filing-pass step per BUILD-RECORD.md)
- **Support URL:** https://mergifystudios.com/ (fleet site; app page where published)

## App Privacy label
"Data Not Collected" — the app has no server, no account, no ads, no
analytics and no third-party SDKs that collect data; plants, photos and
history are stored on-device only and leave only through user-initiated
export (share sheet). Purchases are processed by the App Store; the app
receives only the entitlement signal (Pro owned / not owned) — declare per
ASC guidance for StoreKit IAP at submission.
- Permission strings shipped in the binary:
  NSCameraUsageDescription (journal photos, on-device only) and
  NSPhotoLibraryUsageDescription (photo picking / backup restore,
  on-device only). Care reminders are local notifications
  (UNUserNotificationCenter); no remote push.

## App Review Information
- **Sign-in required:** No.
- **Notes:** Free tier covers 3 plants with full schedules and reminders:
  add a plant on the Plants tab, set a care rhythm, and due care appears on
  the Today board; one tap logs it. Care reminders are local notifications
  scheduled at the user's chosen time (grant notifications when asked).
  The Pro unlock is the $0.99 non-consumable `pro_unlock`; the paywall is
  on the More tab (ThumbLog Pro card → Unlock Pro). The photo journal is a
  Pro feature: photos are taken with the camera or picked from the library
  and stored only on the device. No promo-code entry exists in the iOS
  build. See BUILD-RECORD-IOS.md for the bridge surface and the iOS cuts
  applied to the core.
