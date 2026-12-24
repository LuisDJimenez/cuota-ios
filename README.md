# Cuota

A subscription calendar for iPhone (iOS 17 or later). Your list stays on the phone.
Each subscription gets its real icon from the App Store search or, for a few services, their website. Only the name is sent. No logos are stored here.

GitHub builds `Cuota.ipa` on each push: Actions > Build app > the newest run > Artifacts > Cuota.
The file is unsigned, so sign it with a signing service or your own Apple ID before you install it.

With a Mac: `brew install xcodegen && xcodegen generate`, then open `Cuota.xcodeproj` in Xcode.

Never commit `cuota-backup.json`: it holds your subscriptions, and this repository may be public.
