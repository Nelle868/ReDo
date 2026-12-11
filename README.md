# ReDo

An iOS and iPadOS study app built in SwiftUI.

## What it does

1. **Add a problem you missed** (from a class, an exam, LeetCode, anywhere) along with its solution. Each one can be **Text**, a **Photo** (document camera with auto-crop, or the photo library), or an **Upload** (PDF, JPG, JPEG or PNG from Files, a screenshot, or paste).
2. **Redo it when it comes due.** Only the problem is shown. Answer as text (code-friendly editor), a photo, or an upload.
3. **AI grades the attempt** against your saved solution: *correct*, *partial*, *incorrect* or *invalid*, with a sentence or two pointing at your first mistake.
4. **Only then is the solution revealed.** Blank, unreadable or copied answers are marked invalid, and the solution stays hidden.

It also has:
- **A spaced schedule.** A correct answer doubles the wait before a problem comes back (at least 3 days), a partial one keeps the wait the same, and an incorrect one brings it back tomorrow. Invalid answers don't change the schedule.
- **Mastery ranks:** Needs Work → Intermediate → Master. Two correct answers move a problem up a rank, and an incorrect one moves it down. At Needs Work, an incorrect adds a red flag instead, and the next correct only clears the flag. Master shows a green flag. Partial and invalid answers don't change the rank.
- **A daily goal of 2 redos,** with a streak, a progress ring and a daily reminder.
- **Browse and Stats.** Search and filter by category, or practice any problem early. Stats shows current and best streak, accuracy by category, weakest topics, and a 7-week activity heatmap.
- **Accounts and cloud sync** (username, email, password). Each user gets 40 MB of photo storage. Redo photos are never saved or uploaded.
- **Light and dark mode, iPad support** (multiple windows, drag and drop), and Dynamic Type.

## Tech stack

| | |
|---|---|
| App | Swift, SwiftUI, SwiftData, iOS 18+ (iPhone and iPad) |
| Apple frameworks | VisionKit (document camera), PhotosUI, PDFKit, UserNotifications, URLSession |
| Backend | [Supabase](https://supabase.com): Auth, Postgres with row-level security, Storage; via [`supabase-swift`](https://github.com/supabase/supabase-swift) 2.55.6 (Swift Package Manager) |
| AI grading | Google Gemini API (`gemini-3.8-flash`) over REST |
| Design | Figma Make, rebuilt natively in SwiftUI |
| Tests | XCTest (unit) and XCUITest (UI) |

Everything runs on free tiers.

## Running it

### Requirements
- A Mac with **Xcode 27** or later
- The iOS Simulator, or an iPhone or iPad on **iOS 18** or later
- A free **Google Gemini API key** and a free **Supabase** project

### 1. Add your keys
Create `ReDo/Secrets.plist`. It's already in `.gitignore`, so never commit it. Use these three string keys:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>GEMINI_API_KEY</key>
    <string>your-gemini-key</string>
    <key>SUPABASE_URL</key>
    <string>https://your-project.supabase.co</string>
    <key>SUPABASE_ANON_KEY</key>
    <string>your-supabase-publishable-key</string>
</dict>
</plist>
```

- **Gemini key:** sign in at [aistudio.google.com](https://aistudio.google.com) and click **Get API key**.
- **Supabase URL and key:** in your project's dashboard, click **Connect**.

### 2. Set up the backend
1. In the Supabase dashboard, open **SQL Editor → New query**.
2. Paste the whole of [`supabase/schema.sql`](supabase/schema.sql) and click **Run**.

This creates the tables, security rules, the private photo bucket, the per-user quota, and account deletion. It's safe to run again.

Under **Authentication → Sign In / Providers**, turn off **Confirm email**. Supabase's built-in email service only sends to project team members.

### 3. Build and run
1. Open `ReDo.xcodeproj` in Xcode.
2. Choose the **ReDo** scheme and a simulator or device.
3. Press **⌘R**.

Or from the terminal:

```bash
xcodebuild -scheme ReDo -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
```

Swift Package Manager fetches the Supabase package automatically on the first build.

### Try it without an account
Debug builds have a **test profile** with example problems. It's stored only on the device and never synced. Open it from the sign-in screen ("Use test profile"), or switch to it anytime in **Settings → Profile**.

These launch arguments are useful in the simulator (**Product → Scheme → Edit Scheme → Run → Arguments**):

| Argument | Effect |
|---|---|
| `-SkipAuth` | Opens straight into the test profile (debug builds only) |
| `-FakeGrader` | Grades every answer *correct* with a fake grader instead of Gemini, so no API calls are used (works in any build) |

### Install on your own iPhone (free)
1. **Xcode → Settings → Accounts**: add your Apple ID.
2. Select the **ReDo** target. Under **Signing & Capabilities**, set **Team** to your Personal Team. If the bundle ID is taken, change it to something unique.
3. On the phone, turn on **Settings → Privacy & Security → Developer Mode**.
4. Plug the phone in, choose it as the run destination, and press **⌘R**.
5. The first time, trust the developer under **Settings → General → VPN & Device Management**.

Free installs expire after 7 days; run again from Xcode to reinstall. Your data syncs, so nothing is lost.

## Tests

Press **⌘U** in Xcode, or run:

```bash
xcodebuild -scheme ReDo -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

There are 70 tests:
- **Unit tests** cover mastery ranks, scheduling, streaks, the daily goal, stats, sign-up validation, image and PDF import, text/code problems, redo-photo deletion, and profile switching.
- **UI tests** check Settings and switching profiles.

The unit tests use an in-memory database and a fake grader, so they never touch the network.

## Project structure

```
ReDo/
  ReDoApp.swift        App entry and sign-in gate
  DesignSystem/        Colors (light/dark), typography, spacing, from the Figma design
  Models/              Problem and Attempt (SwiftData), mastery and scheduling rules
  Logic/               Redo session, streak, daily goal, stats
  Services/            Gemini grader, notifications, Supabase account and sync
  Support/             Image/PDF processing, text cleanup, example data
  Views/               Today, Browse, Stats, Add Problem, Redo, Settings, Account, shared components
ReDoTests/             Unit tests
ReDoUITests/           UI tests
supabase/schema.sql    The complete backend setup
```

## Limits and privacy

- **AI grading** uses Gemini's free tier, about **20 grades per day per API key**, shared by everyone using that key. On the free tier, Google may use submitted content to improve its products. The app says so in Settings.
- **Storage:** 40 MB of photos per user. Supabase's free plan has 1 GB, enough for about 25 users. Free projects pause after a week of inactivity.
- **Photos:** problem and solution images are kept. Photos of your redo attempts are kept in memory only while you view the result, then discarded. They're never saved or uploaded; only the verdict, feedback and date are kept.
- **Deleting your account** (Settings → Delete Account) permanently removes the account, all problems and photos, and the redo history.
