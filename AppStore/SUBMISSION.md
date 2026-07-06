# Submitting Tabi to the App Store

Everything on the **project side** is ready (signing team set, encryption &
category keys added, unused push entitlement removed, icon + name done, privacy &
support pages live). The steps below are the ones that require **your Apple ID**
— I can't do these for you.

Your team: set `DEVELOPMENT_TEAM` in `project.yml` to your Apple Developer **Team ID** (find it at Apple Developer ▸ Membership).

---

## 0. Prerequisite — paid membership

App Store submission requires the **Apple Developer Program** ($99/year). A free
account (which you have, for on-device testing) **cannot** create an App Store
Connect record or submit. Confirm/enroll at <https://developer.apple.com/programs/>.

## 1. Register the App IDs + capabilities

At <https://developer.apple.com/account> → Certificates, IDs & Profiles → Identifiers,
make sure these exist (Xcode can auto-create them on archive, but the capabilities
must match):

- **`com.codedharmony.tabi`** (app) — enable **iCloud (CloudKit)** with container
  `iCloud.com.codedharmony.tabi`, and **App Groups** `group.com.codedharmony.tabi`.
- **`com.codedharmony.tabi.widgets`** (widget) — enable **App Groups**
  `group.com.codedharmony.tabi`.

> Do **not** enable Push Notifications — Tabi uses only local notifications.

## 2. Create the app record in App Store Connect

<https://appstoreconnect.apple.com> → Apps → ➕ → New App:

- Platform: iOS
- Name: **Tabi: Subscription Tracker**
- Primary language: English (U.S.)
- Bundle ID: **com.codedharmony.tabi**
- SKU: **tabi-001**

Then fill the listing from [`metadata.md`](metadata.md) (description, keywords,
subtitle, URLs, category, copyright), set **Price = Free**, and answer
**App Privacy → Data Not Collected**.

## 3. Archive & upload the build (Xcode)

1. `open SubscriptionTracker.xcodeproj`
2. Top bar → select **Any iOS Device (arm64)** (not a simulator).
3. Sign in: Xcode ▸ Settings ▸ Accounts → add your Apple ID (and your Developer team).
   Target ▸ Signing & Capabilities → **Automatically manage signing**, team =
   your Apple Developer team. Do this for **both** targets (app + widget).
4. **Product ▸ Archive**.
5. In the Organizer: **Distribute App ▸ App Store Connect ▸ Upload**. Let Xcode
   manage signing. Wait for "Upload Successful".
6. The build appears in App Store Connect under your app in a few minutes
   (TestFlight → Builds). Attach it to the 1.0 version.

## 4. Screenshots

App Store Connect requires screenshots for the **6.9" iPhone** display (and
**13" iPad** if you keep iPad support). Drafts are in [`screenshots/`](screenshots/).
You can also capture your own in the Simulator (⌘S) or with a device — the app is
already running in the iOS 26.5 simulator.

> Tip: to ship iPhone-only and skip iPad screenshots, set
> `TARGETED_DEVICE_FAMILY: "1"` in `project.yml` (currently `"1,2"`).

## 5. Submit for review

Once the build is attached, metadata filled, and screenshots uploaded → **Add for
Review ▸ Submit**. First reviews typically take ~24–48h.

---

### What I already did for you
- Set `DEVELOPMENT_TEAM = YOUR_TEAM_ID` (3 places in `project.yml`) — replace with your own Team ID.
- Added `ITSAppUsesNonExemptEncryption = false` and
  `LSApplicationCategoryType = finance` to `App/Info.plist`.
- Removed the unused `aps-environment` entitlement (no more Push requirement).
- App name **Tabi**, full title **Tabi: Subscription Tracker**, widget **Tabi**.
- App icon (light + dark + tinted) installed.
- Privacy + support pages deployed:
  `…/privacy.html`, `…/support.html`.
- Metadata drafted in `metadata.md`.
