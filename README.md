# Telebey for iPhone

A native app (Swift 6 and SwiftUI, iOS 18 and later) and a sticker pack for Messages. It uses the website's API, so plans, prices,
orders and SIMs come from the same Admin panel.

The website, the Admin panel, `docs/` and the scripts that draw the pictures are in the `TelebeyISP/Telebey` repository. Telebey Cloud isn't part of this project.

## Open it

1. On a Mac, open `Telebey.xcodeproj` in Xcode 26 or later.
2. Click the project, then for **Telebey** and **TelebeyStickers** open *Signing & Capabilities* and pick your Team.
   If `com.telebey.app` is taken, change both bundle identifiers, and the background task in `Info.plist` and `Reminders.swift`. The stickers' one has to start with the app's.
3. Choose an iPhone or simulator and press Run.

## Settings

- **`TELEBEY_SERVER`** (project, *Build Settings*, User-Defined): the website's address. It is `https://telebey.com`; change it if the
  site lives somewhere else. For a site on your own Mac use `http://localhost:3006` in the simulator.
- **`APP_STORE_URL`** (website's environment): the app's App Store address. Until it is set, the website says "Coming soon to the App Store".
- **`TELEBEY_APP_RETURN_URL`** (website's environment): set to `telebey://signin` once AUTHENTIC accepts that address. Until
  then people land on a web page with an "Open the Telebey app" button after approving.

## Where things are

- `Telebey/Core`: the account, the API and reminders.
- `Telebey/Core/Usage.swift`: data history and notifications. How readings get there: `docs/telecom.md` in the Telebey repository.
- `Telebey/Views`: the screens. They are made of Apple's own parts: grouped lists, large titles, search, standard buttons, the system font
  and system colours. `Theme.swift` has the few shared pieces. Telebey's blue is `Deep` in `Assets.xcassets`. Before drawing something
  new, look for the part Apple has for it.
- `Assets.xcassets/Bey`: Bey, the character, for people who haven't chosen a picture.
- `Views/Playful.swift`: the yellow SIM card for the first line in use and on top of a line's page (`SimCard`), and the playful look with stickers, for switching on a SIM, setting one up, ordering, the order that went through and
  the lock. Put `.playful()` on a page to give it that look.
- Movement: `LiveSticker` in `Playful.swift` bounces in and wiggles when tapped, numbers roll when they change, and `LineIsOnView` shows when a line
  starts working (`Store.justOn`). Reduce Motion keeps the stickers still.
- `Telebey/Resources/ar.lproj/Localizable.strings`: Arabic. The key is the English text in the code.
- `TelebeyStickers`: the sticker pack. The stickers, Bey, colours and the icon are drawn by `apps/ios/scripts/build-assets.mjs` in the Telebey repository; copy the result here, without `CloudIcon`.
- `TelebeyTests`: press Command-U.

The photo, appearance and the Face ID lock stay on the phone. Names for lines and saved items are shared with the website.

Changes to texts and hidden sections in the Admin panel apply to the website only. Plans and prices apply to both.

## Before the App Store

`APP_STORE.md` has the texts for the listing, the notes for Apple's reviewer and the privacy answers, ready to paste.

You need:

- An Apple Developer account.
- One run on a real iPhone from Xcode. The code is checked here with Swift 6 against stand-ins for Apple's parts, not with Xcode itself.
- The website live at the address in `TELEBEY_SERVER`, with plans, a SIM supplier and card payment switched on. Apple rejects an app whose server isn't there.
- An AUTHENTIC account the reviewer can use without the owner's phone, and a video of signing in. Signing in needs a second app, so explain it.
- If AUTHENTIC belongs to another company, Apple may ask for a second way to sign in that keeps the email address private, such as Sign in with Apple (guideline 4.8).
- Email switched on (`SMTP_URL` and `MAIL_FROM`). Apple wants people to hear when their account is deleted.
- Real screenshots, 1320 by 2868 pixels. The pictures on the website's app page are drawings of the design. Replace them too, in Admin under
  Website Text & Pictures ("App: sign in" and the others that start with "App").

Good to know:

- Country rules (Admin > System > Geo) come before everything. As they are now, SIMs can only be switched on from the UAE, and most of Asia can't open the app at all,
  also customers who travel there. Apple reviews mostly from the United States, where looking around and signing in work and switching on a SIM doesn't.
- "Delete my account" puts the customer on top in Admin > Customers. Someone has to finish it there within 30 days.
- "Block this SIM" blocks the line in Admin at once and at the supplier when one is connected. Without a supplier, someone still has to do it.
- Notifications come from the app itself: it looks for news in the background when iOS lets it, which can be hours apart. Instant push needs an
  Apple Developer account, a push key and code on the website that isn't there yet.
- The website's community isn't in the app. Apple wants reporting and blocking for anything members post.
- Raise *Current Project Version* for every upload.
