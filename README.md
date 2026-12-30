# Lilam Bazar

Android-first marketplace app built with Flutter and Supabase. The repository
contains the Flutter application and an additive PostgreSQL migration; applying
the migration is a separate, deliberate deployment step.

## Prerequisites

- Flutter 3.38 stable (Dart 3.3 or later)
- Android Studio / Android SDK for local APK builds
- A Supabase project with database and Storage enabled
- A Google Maps Android API key with Maps SDK for Android enabled

## Configure Supabase

The live Supabase project `vjxihbculclzquubgkve` was not inspectable or
configurable from this session: no Supabase MCP tools were exposed. No live
backend changes are claimed. Before applying anything, inspect the target
project's existing tables, functions, policies and `product-images` bucket.
The SQL is additive and does not drop tables or rows. Existing bucket
configuration is retained.
Then apply `supabase/migrations/202612300001_lilam_bazar_foundation.sql` using the
Supabase CLI (`supabase db push`) or the SQL editor after reviewing it.
Use a Supabase **publishable/anon** key only in the Flutter client. Never put
a service-role key in the app, repository, CI build arguments or logs.
Assign `admin`, `moderator` and `head_office` entries in
`public.marketplace_roles` only through trusted administrative tooling. Do
not expose direct client writes to that table.
Configure Auth email confirmation and password policies in the Supabase
dashboard. A profile row is created by a database trigger after signup.

The first migration creates profiles, marketplace roles and settings, products
and publication events, conversations, messages, partners, partner cities,
auction settings, auctions and auction bids. The additive
`202612300002_ideas_dial_real_estate.sql` migration adds real-estate attributes,
public seller contact numbers, Ideas and comments/likes, and the Dial worker
directory. Both migrations enable RLS and use ownership/moderator checks.
`product-images` is created
as a public-read listing-image bucket when absent; uploads, updates and deletes
are authenticated and restricted to the user's UUID folder. Do not store
private or personal photos in this bucket.

Publishing limit defaults to five published transitions per user per UTC day.
Drafts do not count; unpublishing or deleting a product does not erase its
publication event. An admin can change it with the guarded
`lilam_bazar_set_daily_publish_limit(integer)` function. Only a user assigned the
moderator role can set `verified_by_lilam`; the label means reviewed by an
authorized moderator and does not guarantee authenticity. Product coordinates are listing-specific and
are not part of the profile.

Auctions are represented in the database only and are intentionally absent
from ordinary-user navigation. The migration defines approved-partner,
contract, city, stock-source, auction, commission and permission boundaries;
an operational auction interface, bid-extension scheduler and partner approval
workflow still need dedicated implementation before auctions can be enabled.
Commission starts at 3%, with no listing-fee feature.

## Configure and run Flutter

```sh
flutter pub get
flutter run \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_PUBLISHABLE_OR_ANON_KEY
```

The project URL defaults to `https://vjxihbculclzquubgkve.supabase.co`; override
it with `--dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co` for another
project. Use either `SUPABASE_PUBLISHABLE_KEY` or the legacy
`SUPABASE_ANON_KEY` define. These are public client credentials and are safe to
embed in an app when RLS is correctly configured, but keep them out of source
files and never pass a `service_role` or secret key. The login screen checks the
project's PostgREST endpoint using the configured public key and shows whether
the server actually responded; having non-empty defines alone is not reported
as a successful connection.
The diagnostic sends publishable keys only in `apikey` (they are not JWTs);
legacy anon JWTs are also sent as a bearer token. A `401` is reported as an API
key/authentication rejection, not as a successful connectivity check.

For GitHub Actions, add repository **Actions secrets**:

- `SUPABASE_PUBLISHABLE_KEY`: your project's publishable key (recommended), or
  `SUPABASE_ANON_KEY`: the legacy anon key. Configure one, not both.
- `SUPABASE_URL`: optional; defaults to the project URL above.

The workflow builds using the publishable key secret first, then the legacy anon
secret. For local builds, provide the key only to the Flutter command:

```sh
flutter build apk --debug \
  --dart-define=SUPABASE_URL=https://vjxihbculclzquubgkve.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_PUBLISHABLE_KEY
```

`lib/l10n` contains English, Pashto and Dari ARB resources and Flutter's
localization delegates set RTL direction for `ps` and `fa` locales.

Email/password registration uses Supabase Auth and requires a phone number
stored as normalized E.164 contact metadata in the public seller profile.
Supabase Auth signup accepts either email or phone as the login identity, not
both in one signup request. Phone/password login uses Supabase's native phone
auth identity. After email signup, users can verify/link their phone from the
profile screen; this requires an SMS provider and phone confirmation configured
in Supabase Auth. The app does not simulate SMS verification or do a
client-side phone-to-email lookup. Until the phone is linked and verified,
email/password login remains available and phone/password login is not enabled.

The public seller profile intentionally shows the seller's phone number. This
is separate from listing-specific public map coordinates. Ideas and Dial
require the follow-up SQL migration to be applied before their database-backed
actions work.

Put `MAPS_API_KEY=...` in `android/local.properties` for local Android builds,
or set a GitHub Actions secret named `MAPS_API_KEY`. Restrict the key by Android
package name/signing certificate and the Maps SDK for Android. It is injected
through Gradle manifest placeholders rather than committed source. Map tiles
and location selection require a correctly configured key.

## Checks and APK

```sh
dart format .
flutter analyze
flutter test
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://vjxihbculclzquubgkve.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_PUBLISHABLE_KEY
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`. A GitHub
Actions workflow builds a debug APK on pushes and pull requests; the workflow
artifact is available from the completed run.

## Structure

- `lib/core`: Supabase repositories, formatting and reusable async states
- `lib/features`: authentication, browse, product details/forms, profiles and
  messaging
- `lib/l10n`: ARB localization sources
- `supabase/migrations`: reproducible database and RLS changes
- `android`: generated Android host project and Maps API key injection

Payment functionality, wallets, cryptocurrency and blockchain are not
implemented.
