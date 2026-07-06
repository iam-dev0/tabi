# Tabi — App Store Connect metadata

Copy these into App Store Connect when creating the app + version. Character
limits noted; everything here fits.

## App information

| Field | Value |
|-------|-------|
| **Name** (30) | `Tabi: Subscription Tracker` |
| **Subtitle** (30) | `Bill reminders, save money` |
| **Bundle ID** | `com.codedharmony.tabi` |
| **SKU** | `tabi-001` (any unique string) |
| **Primary category** | Finance |
| **Secondary category** | Utilities |
| **Age rating** | 4+ |
| **Primary language** | English (U.S.) |

## URLs

| Field | Value |
|-------|-------|
| **Privacy Policy URL** (required) | `https://simple-sub-tracker-803ac.web.app/privacy.html` |
| **Support URL** (required) | `https://simple-sub-tracker-803ac.web.app/support.html` |
| **Marketing URL** (optional) | `https://simple-sub-tracker-803ac.web.app` |
| **Copyright** | `2026 Awais Manzoor` |

## Promotional text (170)

> Tabi keeps every subscription in one place — see what you really spend each
> month and get reminded before anything renews. Private by design, no account.

## Description (4000)

> **Know exactly what you’re paying for.**
>
> Tabi is a beautifully simple way to track every subscription — streaming,
> music, AI tools, cloud storage, games, and more — and never get surprised by a
> renewal again.
>
> **See your real spend**
> A clear monthly and yearly total across all your subscriptions, in your
> currency. Mixed currencies are converted automatically.
>
> **Never miss a renewal**
> A visual renewal timeline shows what’s coming up, and local reminders nudge you
> before each one bills — so you can cancel in time if you want to.
>
> **Add in seconds**
> Pick from a catalog of 3,000+ services with real brand logos, or import from a
> screenshot or receipt — text is recognized right on your device.
>
> **Private by design**
> No account. No login. No ads. No tracking. Your data lives on your device and
> can sync privately through your own iCloud across your Apple devices.
>
> **More**
> • Home Screen and Lock Screen widgets
> • Multi-currency support
> • Categories, notes, and custom icons
> • Export your data as CSV or JSON anytime
>
> Tabi is made to be fast, calm, and respectful of your privacy. Track your
> subscriptions, cut the ones you don’t use, and keep your spending in check.

## Keywords (100, comma-separated)

```
renewal,spending,recurring,expenses,finance,manager,payments,cancel,trial,annual,monthly,alerts
```

## What’s New (first release)

> First release of Tabi. Thanks for trying it — feedback is welcome at the
> support link.

## App Privacy (nutrition label)

Answer in App Store Connect → App Privacy:

- **Do you collect data from this app?** → **No** ("Data Not Collected").
- The app has no account, no analytics, no ads, and no tracking. Subscription
  data is stored locally / in the user's own iCloud. Catalog + logo requests
  fetch public data only and send no personal information.

## Export compliance

- Already set in Info.plist: `ITSAppUsesNonExemptEncryption = false`.
- This auto-answers the export-compliance question (app uses only standard
  encryption such as HTTPS). No documentation upload needed.

## Pricing

- Free. No in-app purchases.

## Review notes (App Review Information)

> No login required — all features are available immediately. Subscription data
> is stored locally / in the user's iCloud. The app fetches a public service
> catalog and brand logos from our content server; no user data is transmitted.
