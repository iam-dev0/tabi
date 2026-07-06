# Firebase — Feedback (Cloud Firestore)

The **Send Feedback** screen (Settings → Support) writes bug reports and ideas
into Cloud Firestore. It uses the **Firestore REST API** with a short-lived
**Firebase Anonymous Auth** token — no Firebase SDK, no embedded private key.

This is the same Firebase project already used to host the brand logos and
`catalog.json` (`simple-sub-tracker-803ac`).

## Security model (read this)

- The app ships only the **public Web API key**. It identifies the project and
  grants nothing on its own.
- Each write is authenticated (anonymous sign-in) so the rules can require
  `request.auth != null` — **not everyone on the internet can write**.
- `firestore.rules` makes the `feedback` collection **create-only**, validates
  the document shape, and **forbids client reads/updates/deletes**. Feedback is
  append-only from the app and readable only by you (console / Admin SDK).
- A service-account **private key is never placed in the app.** That would
  bypass all rules and, if extracted from the binary, hand over the whole
  project. Private-key writes belong only in a trusted server.

> Want truly "only my app can write" (block scripts replaying the public key)?
> Enable **App Check** (App Attest on iOS) and tighten the rules with
> `request.app != null`. Optional, recommended.

## One-time setup

1. **Enable Cloud Firestore**
   Firebase console → Build → Firestore Database → *Create database* →
   **Production mode** → pick a location.

2. **Enable Anonymous sign-in**
   Firebase console → Build → Authentication → *Sign-in method* →
   **Anonymous** → Enable.

3. **Deploy the security rules** (from this `firebase/` folder):
   ```bash
   firebase deploy --only firestore:rules
   ```
   …or paste `firestore.rules` into console → Firestore → *Rules* → Publish.
   (Use the `codedharmony` Firebase account already used for hosting.)

4. **Add the Web API key to the app**
   Copy the template and fill in the key:
   ```bash
   cp FirebaseConfig.example.plist Resources/FirebaseConfig.plist
   ```
   Set `FirebaseAPIKey` to your **Web API key**
   (console → Project settings → General → *Web API Key*).
   `FirebaseProjectID` already defaults to `simple-sub-tracker-803ac`.

5. **Regenerate the Xcode project** so the new files + config are bundled:
   ```bash
   xcodegen generate
   ```

## Where feedback lands

Collection `feedback`, one document per submission:

| field        | example                                  |
|--------------|------------------------------------------|
| `type`       | `bug` · `suggestion` · `other`           |
| `message`    | the user's text                          |
| `email`      | contact email                            |
| `appVersion` | `1.0 (1)`                                |
| `platform`   | `iOS 17.0`                               |
| `device`     | `iPhone15,2`                             |
| `locale`     | `en_US`                                  |
| `uid`        | anonymous auth uid (ties doc to creator) |
| `createdAt`  | submission timestamp                     |

Read it in the console: Firestore Database → `feedback`.
