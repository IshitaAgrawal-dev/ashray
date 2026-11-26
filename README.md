# Ashray

Ashray connects people who need accessibility support for exams and classes
with volunteers, called Sarthis. The kinds of support are a scribe, a reading
assistant, an interpreter, a notetaker, a companion, and assistive equipment.
The app is a Flutter client backed by Firebase (Auth, Firestore, Cloud
Functions, Storage, Cloud Messaging), with an in-memory backend that lets the
whole app run without a Firebase project.

## Roles

| Role | What they do |
|---|---|
| Requester | A student or independent candidate. Raises a request by voice or through a step-by-step form, then picks from the Sarthis who respond. |
| Sarthi | A volunteer. Sets what they offer, where and when, browses the board, and raises their hand for requests that suit them. |
| Institution admin | Raises needs for several volunteers on behalf of an institution, picks from who is willing, verifies the institution's Sarthis, and reviews escalations and reported threads. |
| Super admin | Approves institution admin signups, verifies independent Sarthis, and views escalations for independent candidates. Created by hand, never through signup. |

## How a request works

1. A requester (or an institution admin) publishes a request. It is `open`
   and appears on the Sarthi board.
2. Sarthis browse the board. Requests that suit them are highlighted as a good
   fit and can be filtered to, but nothing is ever assigned automatically.
3. A Sarthi taps "I'm interested" to raise their hand.
4. The requester opens "See who's willing", sees the interested Sarthis best
   fit first, and picks one. This is the only step that commits anyone. When
   every spot is filled the request is `confirmed`.
5. A picked Sarthi can step back, which reopens the spot and creates an
   escalation if it is less than 4 hours away. Whoever raised the request can
   withdraw it.
6. A request still open at its own date becomes `unmet`. This is the only
   clock in the system; nothing times out on an individual Sarthi.

## Architecture

**Client.** Flutter with Riverpod. Screens talk to five services through
providers in `lib/providers/app_providers.dart`: `AuthService`,
`FirestoreService`, `StorageService`, `PushService` and `SpeechService`.

**Server.** Every change to a request (publish, express interest, pick,
cancel, expire) runs in a Cloud Function in `functions/src`. Clients get read
access only to their own requests and no write access to `/requests`. The
Sarthi board and the interested list are computed server-side, so a requester's
identity is never exposed to every Sarthi and the security rules stay simple.

**Matching.** `lib/matching/matching_engine.dart` is the tested reference
implementation of fit assessment, visibility and ranking. The code that
actually runs is `functions/src/matching.ts`, a hand-written port. When one
changes, update the other and re-check `test/matching_engine_test.dart`
against it (`functions/test/matching.test.js` mirrors the same cases).

**In-memory backend.** `lib/memory` contains implementations of the four
Firebase-backed services that keep everything in memory. They implement the
same classes as the real services, so no screen changes. The store follows the
same rules as the Cloud Functions and reuses the real `MatchingEngine`. It is
selected at build time with `--dart-define=BACKEND=memory`. Nothing is
persisted and nothing is shared between devices.

### Project layout

```
lib/
  core/        coverage zones and availability windows (pure Dart)
  matching/    matching engine (pure Dart)
  models/      data models and enums
  services/    Firebase-backed services and the field extractor
  memory/      in-memory backend (store, services, build flag)
  providers/   Riverpod providers
  screens/     auth, requester, provider, admin and shared screens
  widgets/     reusable widgets
  theme/       colour and type tokens
functions/     Cloud Functions (TypeScript) and their tests
test/          Dart tests for the matching engine
firestore.rules, storage.rules, firestore.indexes.json, firebase.json
```

## Getting started

Requirements: Flutter (Dart 3), and for the Firebase backend also Node 20, the
Firebase CLI and the FlutterFire CLI.

The repository has no platform folders. Generate the Android project once:

```
flutter create . --platforms=android
flutter pub get
```

### Run with the in-memory backend

```
flutter run --dart-define=BACKEND=memory
flutter build apk --release --dart-define=BACKEND=memory
```

This needs no Firebase project and no network. It starts with seeded accounts
(password `ashray123` for all of them) and sample data:

| Role | Name | Email |
|---|---|---|
| Requester | Aarav Mehta | aarav.mehta@example.com |
| Sarthi (scribe, notetaker) | Priya Sharma | priya.sharma@example.com |
| Sarthi (interpreter, companion) | Rohan Verma | rohan.verma@example.com |
| Institution admin | SAMTA, the accessibility cell of Shyama Prasad Mukherji College | samta@spmc.example.com |
| Super admin | Ashray Admin | admin@ashray.example.com |
| Institution admin awaiting approval | Neha Kapoor | neha.kapoor@example.com |

The seed data covers each part of the app: requests on the board, a request
with two Sarthis waiting to be picked, an unmet request, a confirmed request,
a reported thread, escalations for the institution and for the super admin,
a Sarthi waiting for verification at the institution and an independent one
waiting for the super admin, and one pending institution admin signup.

Raising a request as the requester makes the matching seeded Sarthis raise
their hand a few seconds later, and messages get a short reply, so one device
can walk through the whole flow. Log out from the app bar to switch accounts.

Differences from the Firebase build:

- Nothing is persisted or shared between devices. All data is lost when the app
  closes.
- Sign-in is checked against the in-memory accounts, not Firebase
  Authentication. New institution admin signups stay pending until the super
  admin approves them, as on Firebase.
- Document uploads are optional and are not stored.
- No push notifications are sent.
- Requests whose date has passed become `unmet` when they are next read,
  instead of through the scheduled function.
- Voice input uses the phone's speech recognition, which may need a network
  connection on some devices.

### Run against Firebase

1. Create a Firebase project with Authentication (email and password),
   Firestore and Storage. Cloud Functions and Storage require the Blaze plan.
2. From the project root:
   ```
   firebase login
   flutterfire configure
   ```
   This overwrites the placeholder `lib/firebase_options.dart`.
3. Deploy the rules, indexes and functions:
   ```
   firebase deploy --only firestore:rules,firestore:indexes,storage:rules
   cd functions && npm install && npm run build && cd ..
   firebase deploy --only functions
   ```
4. Run `flutter run`.

Fonts: the theme uses Baloo 2 and Inter. Download the `.ttf` files into
`assets/fonts/` and uncomment the `fonts:` block in `pubspec.yaml`. Without
them Flutter falls back to the system font and the app still works.

To create a super admin, add a `/users/{uid}` document with
`role: super_admin` and a matching Firebase Auth account by hand.

### Tests

```
flutter test test/matching_engine_test.dart   # Dart matching engine
cd functions && npm test                      # TypeScript port, 14 tests
flutter analyze
```

## Data model

- `/users/{id}`: public profile (display name, role) readable by any signed-in
  user. `/users/{id}/private/profile` holds institutionId, fcmToken, phone and
  verificationStatus and is readable only by the owner.
- `/providers/{id}`: Sarthi profile (support types, coverage zones,
  availability, bio, reliability, verification tier, verified skill tiers,
  paused, createdAt).
- `/requests/{id}`: origin, support type, zone, datetime, status, slotsNeeded,
  selectedProviderIds, interestedProviderIds, excludedProviderIds, poolScope,
  note and report fields. Messages live in a `messages` subcollection.
- `/institutions/{id}`: name, admins and helpline number. Created only when a
  super admin approves an institution admin.
- `/escalations/{id}`: created when a picked Sarthi steps back less than 4 hours
  before the request.

Request statuses are `open`, `confirmed`, `completed`, `unmet` and
`cancelled`. `completed` is reserved and nothing writes it yet.

## Design notes

- **Skill tiers.** Support types map to three tiers (transcription,
  interpretation, facilitation). Admins verify per tier, so a Sarthi can be
  vouched for as a notetaker without being vouched for as an interpreter.
- **Verification gate.** `VERIFICATION_GATE_ACTIVATED_AT` in
  `functions/src/types.ts` is `null` by default, so nobody is filtered on
  verification. When set, unverified providers created after that instant are
  hidden from the board, and earlier ones stay visible.
- **Wall-clock times.** Request times are stored as wall-clock ISO strings, so
  `functions/src/time.ts` provides `wallClockNow()` for every "is this in the
  future" check. Comparing to `Date.now()` directly is off by 5.5 hours in India.
- **Pull, not push, for admin and board data.** The board, the interested list
  and the admin dashboards are fetched through callables and refreshed with
  pull-to-refresh rather than live listeners.

## Known limitations

- `createdAt` on a provider is written by the client at signup, so a malicious
  client could claim an older date to avoid the verification gate. This is
  accepted for the project's scale.
- `storage.rules` reads `verificationStatus` from the public user document,
  where it no longer lives, so institution admins cannot read uploaded
  credentials yet (see the comment in the file).
- "Mark complete" is shown but inert, and reliability scores never change.
- There is no way to pick someone else while keeping a request open; the
  options are to withdraw it or for the Sarthi to step back.
- An institution cannot assign a Sarthi who has not raised their hand.
- Sarthis are not notified when a request that suits them is posted.
- The institution helpline number has no editing UI; set it in Firestore.
- Admin dashboards read the whole `/requests` collection on the server and
  filter in memory, which is fine at this scale but should be revisited if the
  data grows.
- There is no offline handling and no rate limiting on request submission.

## Version history

| Increment | Scope |
|---|---|
| 1 | Role selector, signup and auth, requester home, Raise Request by voice or linear form, initial matching. |
| 2 | Confirmation push, Meet Your Sarthi thread, cancellation and escalation, private user profile split. |
| 3 | Institution and super admin dashboards, verification badges and the verification gate, reported threads. |
| 4 | Browse-and-suggest: the Sarthi board, interest and picking, skill tiers, institution requests with several volunteers, persisted pause. The earlier push-and-timeout matching was removed. |
