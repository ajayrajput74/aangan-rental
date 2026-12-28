# Aangan — Android rental marketplace MVP v1.0

A mobile-first Android app for long-term residential and commercial rentals in Indore. Forest Green / Warm Ivory design. The app ships as a Java Android WebView wrapper around a bundled HTML/CSS/JS interface. It has no advertising and no real payment processor yet.

## Build the demo APK via GitHub (phone-friendly)

1. Create an empty GitHub repository named `aangan-rental` (private recommended initially).
2. Extract this ZIP and put **all files and folders** in the repository root, including the hidden `.github/workflows/android.yml`. Do not upload just the ZIP, and do not put the source inside a second nested folder. The root must contain `settings.gradle`, `build.gradle`, `app/`, `backend/` and `.github/`.
3. Commit to `main`. In GitHub, open **Actions → Build Aangan APK → Run workflow** if the build has not already started.
4. Once the workflow succeeds, open the run's **Artifacts → Aangan-debug-apk**. Download and extract the artifact, then install `app-debug.apk` on your phone (allow installing from that trusted source when Android prompts).
5. This is a debug APK, not a Play Store release. A production release needs signing, device testing, and the current Play requirements.

The project pins Android Gradle Plugin 8.7.3, Gradle 8.9, JDK 17 and Android SDK 35. GitHub Actions installs the tools and runs `assembleDebug`; Android Studio is not necessary for this workflow. If the first build fails, inspect the Actions log before changing versions.

## Demo mode

With empty values in `app/src/main/assets/config.js`, all three tabs can be opened. The sample properties and SVG illustrations are fictional. Changes persist locally on the device. Reset clears the sample changes. There is no real login or real money in demo mode.

Try the complete flow:
- Customer: open the private room → request a free visit, select date/time and acknowledge the success fee.
- Owner: accept the visit and enter private meeting instructions. Confirm rental only if agreed.
- Customer: go to Visits and confirm the same rental. The property becomes occupied and disappears from available search. Brokerage becomes **due, not collected**.
- Admin: Listings → approve the pending flat. It becomes visible to customers. Revenue shows confirmed fees due, not fictitious money received.
- Owner: Add property, fill in details, optionally choose an image; submit for review. Admin approves it. Demo image limit is 700 KB; live limit is 5 MB.

## Connect a shared Supabase backend (required before inviting real users)

1. Create a NEW project at https://supabase.com/dashboard. Use SQL Editor to run `backend/schema.sql` once. This creates property and visit tables, role checks, row-level security (RLS), restricted database procedures and a photo storage bucket.
2. In your project, enable email/password auth and keep email confirmation enabled. Configure appropriate email delivery, redirect URLs and security settings for your real deployment. In the app, confirm email in the browser and return to sign in. The browser confirmation flow has not yet been verified.
3. In `app/src/main/assets/config.js`, set the project's URL and **publishable key (or legacy anon key)**. Never put an `sb_secret_` or service-role key in this file or a client app. Rebuild the APK.
4. Create your own admin account through the app, confirm it, then find its user UUID in Supabase Authentication → Users. In SQL Editor, run `insert into public.aangan_admins(user_id) values ('YOUR-AUTH-USER-UUID');` with the actual UUID. Sign in again. Only accounts with an admin entry can access admin controls; the database also enforces the restriction. Never grant admin privileges to a test tenant or owner.
5. Test on at least two devices using distinct tenant and owner accounts plus a separate admin account. Approve a listing as admin, request a visit as tenant, accept as owner, refresh the other device, confirm on both sides, and verify the rental is no longer searchable. Shared data updates on app reload, role changes, refresh and mutations; push notifications and realtime subscriptions are not implemented.

Important: Any signed-in user can act as an owner by creating a listing, but cannot approve it. An owner cannot request their own property. Pending listings are only visible to their owner and admins in the database. Meeting instructions are only visible to the parties and authorised admin, not the public. The photos bucket is public (including photos awaiting review); only upload photos authorised for public listing. User-submitted content must be reviewed before launch. Do not use this bucket for identity documents or other private records.

## Implemented and not implemented

Implemented: customer search, budget/category filters, local favourites, property detail and fee display, owner listing submission and photo selection, admin moderation, visit scheduling and private meeting instructions, independent rental confirmations, vacancy update, pending brokerage accounting, backend schema, email/password integration and GitHub APK workflow.

Not yet connected: live Supabase project, UPI/payment gateway, brokerage collection enforcement, actual owner reward payouts, map/geolocation, phone OTP, messaging beyond visit instructions, push notifications, property editing/deletion, scalable pagination, formal ownership verification, abuse monitoring, legal agreements, production security review and Play Store signing. The simple demo does not guarantee detection of offline deals or payment. Do not market it as a secure verified live marketplace until these gaps and policies are addressed.

## Tests and limitations

- `node --check app/src/main/assets/app.js` and `node --check app/src/main/assets/api.js` passed.
- `tests/test_demo.py` covers the local UI flow (requires Python Playwright and Chromium). In this environment the local HTTP server was blocked by browser policy; the test was run with `AANGAN_IN_MEMORY=1` using bundled UI content, inline assets and a test storage shim. Listing moderation, new listing submission, visits, dual confirmation, vacancy removal and storage writes passed. Normal browser persistence, the installed Android APK and actual Supabase schema/API permissions remain unverified.
- Android SDK/Gradle were not available here, so no APK was compiled or installed. Use the supplied workflow to verify the build.
- Before production: test database permissions with different users; review authentication, content security, image URL handling, storage deletion, privacy and consent, cancellation/refund rules, and rate limits; use a regulated payment provider if collecting brokerage online. Restrict production CSP and photo sources to your actual backend, and add secure session handling and operational monitoring. See https://supabase.com/docs/guides/security/production-checklist.

## Source layout

```
.github/workflows/android.yml       GitHub APK build
app/src/main/java/.../MainActivity.java   Native Android wrapper
app/src/main/assets/index.html     App entry
app/src/main/assets/style.css      Selected green/ivory visual design
app/src/main/assets/app.js         Customer, owner and admin flows
app/src/main/assets/api.js         Supabase REST/Auth/Storage adapter
app/src/main/assets/config.js      Backend public config (blank for demo)
backend/schema.sql                 Database, RLS, RPC and storage setup
tests/test_demo.py                 UI smoke test
```