# Supabase Backend & Admin Panel

This folder contains everything needed to run the **Simple Subscription Tracker** catalog backend on [Supabase](https://supabase.com) plus the lightweight web admin panel used to manage it.

The backend is **optional**. The iOS app ships with a bundled `services.json` and works fully offline. Supabase only lets you update the shared service catalog (logos, brand colors, new services) without releasing a new app build.

---

## What's here

| Path | Purpose |
| --- | --- |
| `schema.sql` | Creates the `services` and `admins` tables, enables Row Level Security, and defines all policies. |
| `seed.sql` | Inserts the starter catalog rows (Netflix, Spotify, etc.). Mirrors the bundled `services.json`. |
| `../admin/` | Static web admin panel (HTML/JS) for editing the catalog. |
| `../admin/config.example.js` | Template for the admin panel's Supabase credentials. |
| `../Resources/SupabaseConfig.example.plist` | Template for the iOS app's Supabase credentials. |
| `../.env.example` | Template for local tooling / scripts. |

---

## 1. Create a Supabase project

1. Sign in at [app.supabase.com](https://app.supabase.com).
2. Click **New project**, pick an organization, name it (e.g. `subscription-tracker`), set a database password, and choose a region close to your users.
3. Wait for provisioning to finish. **No local Supabase install or `supabase` CLI is required** — everything below runs in the web dashboard.

---

## 2. Create the schema and seed the catalog

1. In the dashboard, open **SQL Editor**.
2. Open a new query, paste the entire contents of [`schema.sql`](./schema.sql), and click **Run**. This creates the tables, turns on RLS, and installs the policies.
3. Open another query, paste the contents of [`seed.sql`](./seed.sql), and click **Run**. This populates the starter catalog.

You can re-run `seed.sql` safely — it upserts on the `id` primary key.

---

## 3. Get your Project URL and anon key

1. Go to **Project Settings → API**.
2. Copy two values:
   - **Project URL** — looks like `https://abcdefghijklmno.supabase.co`
   - **anon / publishable key** — the long JWT under *Project API keys → `anon` `public`*

> Use the **anon (publishable)** key only. **Never** copy the `service_role` / secret key into the app, the admin panel, or any committed file. See [Security](#security) below.

---

## 4. Configure the app, admin panel, and tooling

Copy each example file to its real (git-ignored) counterpart and fill in the two values from step 3.

**iOS app** — `Resources/SupabaseConfig.plist`:

```sh
cp Resources/SupabaseConfig.example.plist Resources/SupabaseConfig.plist
```

Set `SupabaseURL` to your Project URL and `SupabaseAnonKey` to the anon key.

**Admin panel** — `admin/config.js`:

```sh
cp admin/config.example.js admin/config.js
```

Set `SUPABASE_URL` and `SUPABASE_ANON_KEY`.

**Local tooling** — `.env`:

```sh
cp .env.example .env
```

Set `SUPABASE_URL` and `SUPABASE_ANON_KEY`.

> The real `SupabaseConfig.plist`, `admin/config.js`, and `.env` should stay out of version control. Only the `*.example.*` templates are committed.

---

## 5. Create an admin user

RLS lets *anyone* read the catalog but only members of `public.admins` can write to it. To grant yourself write access:

1. **Sign up a user.** Either use the **Sign up** screen in the admin panel, or create the user manually in the dashboard under **Authentication → Users → Add user** (email + password). Supabase Auth issues each user a UUID.
2. **Find the UUID.** Open **Authentication → Users** and copy the `id` (UUID) of the user you just created.
3. **Add them to `public.admins`.** In the **SQL Editor**, run:

   ```sql
   insert into public.admins (user_id)
   values ('00000000-0000-0000-0000-000000000000'); -- replace with the real UUID
   ```

That user can now sign in to the admin panel and create, edit, or delete catalog entries. Repeat for each additional admin.

---

## Security

The anon key is deliberately embedded in the iOS app and the admin panel, and that is safe **because Row Level Security does the enforcement, not the client.**

- **`services` table** — RLS enabled.
  - `SELECT` is granted to **everyone** (anon + authenticated), so the app and admin panel can read the catalog.
  - `INSERT` / `UPDATE` / `DELETE` are granted **only** to users in `public.admins`. The anon role can never write, no matter what request it sends.
- **`admins` table** — readable only by authenticated admins; not writable from the client at all. You add admins via the SQL Editor (step 5).
- The **admin panel** authenticates with Supabase Auth (email/password) and the **anon key**. When a signed-in admin makes a write, RLS sees their authenticated identity and checks `public.admins`. A non-admin (or anonymous) request is rejected by the database.

Because every privileged action is gated by RLS, the publishable anon key cannot be abused to modify the catalog.

> **Never** ship or commit the `service_role` / secret key. It bypasses RLS entirely and would let anyone who extracts it rewrite or wipe the catalog. It is not needed anywhere in this project — the app and admin panel use only the anon key.

---

## Offline behavior

The iOS app does **not** require Supabase to function. It bundles `services.json` (the same data as `seed.sql`) and loads the catalog locally, so search and prefill work with no network and no configuration. Supabase is purely an optional sync source for keeping the shared catalog current between releases. If `SupabaseConfig.plist` is missing or unreachable, the app silently falls back to the bundled catalog.
