# Expense Tracker (iOS)

A local-first expense tracker built with **SwiftUI + MVVM**, **SwiftData** for on-device storage, and **Firebase Auth + Cloud Firestore** for accounts and cloud sync.

| | |
|---|---|
| Platform | iOS / iPadOS 17+ (portrait & landscape) |
| Language | Swift 5.9+, SwiftUI, Observation (`@Observable`) |
| Storage | SwiftData (device), Cloud Firestore (cloud) |
| Auth | Firebase Authentication — email / password |
| Project | Xcode project generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) (committed), Firebase via Swift Package Manager |

---

## Features

- **Sign up / sign in / sign out / password reset** with email & password. Input validated on device, Firebase errors mapped to friendly messages. The session is restored from the Keychain, so the app opens offline after the first login.
- **Expenses**: title, amount, date & time, category, location, notes. Add, edit (with "discard changes?" guard), delete (with confirmation), detail screen with a map when the location has coordinates.
- **Validation & edge cases**: empty/too long title, locale-aware amount parsing (`12,5` on a Vietnamese device, `1,234.56` on a US one), zero/negative/huge amounts, more than 2 decimals, future dates, missing category, length limits on location and notes. All errors are shown inline at once.
- **Categories**: 8 predefined (Food, Transportation, Entertainment, Utilities, Shopping, Health, Education, Other) plus custom categories with icon and color. Duplicate names are rejected (case & diacritic insensitive). Deleting a custom category moves its expenses to *Other*.
- **Listing**: grouped by month with totals, sort (date, amount, title), filter (categories, date range), search across title, notes and location (diacritic insensitive), pull-to-refresh, swipe & context-menu actions, empty states.
- **Location suggestions** while typing (MapKit `MKLocalSearchCompleter`, no location permission needed). Free text is always accepted.
- **Offline-first sync** (see below), sync status indicator, per-row "not synced yet" badge.
- **Adaptive layout**: `NavigationSplitView` (list + detail side by side on iPad / large iPhones in landscape), Dynamic Type friendly, VoiceOver labels.

## Requirements

- Xcode 15.3+ (Xcode 16 recommended)
- iOS 17+ simulator or device

## Run (no setup needed)

```bash
git clone https://github.com/stevennguyen080892-web/expense-tracker-ios.git
cd expense-tracker-ios
open ExpenseTracker.xcodeproj
```

1. Wait for Xcode to resolve the Firebase package (first open only).
   If it fails: *File → Packages → Resolve Package Versions*.
2. Select the **ExpenseTracker** scheme and an iOS 17+ simulator, then **Run** (⌘R).
3. Tap **Sign Up** to create an account with any email and password.

The Xcode project and a demo `GoogleService-Info.plist` are committed so the app runs right after cloning,
against a demo Firebase project. A Firebase API key identifies the project and is not a secret:
access is enforced by the [Firestore security rules](firestore.rules), which only let each user read and write their own data.

> To run on a physical device, choose your own team in *Signing & Capabilities* (and a unique bundle id if needed).

### Use your own Firebase project (optional)

1. At <https://console.firebase.google.com> create a project, then:
   - *Authentication → Sign-in method*: enable **Email/Password**.
   - *Firestore Database*: create a database (production mode).
   - *Firestore → Rules*: paste [`firestore.rules`](firestore.rules) and publish.
   - *Project settings → Add app → iOS*, bundle id `com.tamnguyen.expensetracker`.
2. Replace `ExpenseTracker/Resources/GoogleService-Info.plist` with the downloaded file and rebuild.

> Without `GoogleService-Info.plist` the app still launches and shows a setup screen instead of crashing.
> No backend deployment is needed: Firebase is the backend.

### Regenerating the Xcode project (optional)

The project is generated from [`project.yml`](project.yml) with [XcodeGen](https://github.com/yonaskolb/XcodeGen).
Only needed after adding/removing files or changing build settings:

```bash
brew install xcodegen
xcodegen generate
```

### Run the tests

```bash
xcodebuild test -project ExpenseTracker.xcodeproj -scheme ExpenseTracker \
  -destination 'platform=iOS Simulator,name=iPhone 15'
```
or ⌘U in Xcode. Tests do not need Firebase: the server is replaced by an in-memory mock and SwiftData runs in memory.

---

## Architecture

```
┌──────────────────────── SwiftUI Views ─────────────────────────┐
│ AuthView · ExpenseListView · ExpenseFormView · FilterSheetView │
│ ExpenseDetailView · CategoryListView · SettingsView            │
└───────────────┬────────────────────────────────────────────────┘
                │ @Observable view models (MainActor)
┌───────────────▼────────────────────────────────────────────────┐
│ SessionViewModel · AuthViewModel · ExpenseListViewModel        │
│ ExpenseFormViewModel · CategoryViewModel · SyncViewModel       │
└───────┬───────────────────────┬────────────────────┬───────────┘
        │                       │                    │
┌───────▼───────┐      ┌────────▼────────┐   ┌───────▼────────┐
│  LocalStore   │◀────▶│   SyncService   │──▶│  RemoteStore   │ (protocol)
│  (SwiftData)  │      │ pull/push, LWW  │   │ FirestoreRemote│
└───────────────┘      └─────────────────┘   └────────────────┘
        ▲                                            ▲
  AuthServicing (protocol) ── FirebaseAuthService ───┘ Firebase SDK
  NetworkMonitor (NWPathMonitor) · LocationSearchService (MapKit)
```

- **Views** are thin: layout, navigation, presenting sheets and alerts.
- **View models** hold screen state and call services. They are `@Observable` and `@MainActor`.
- **LocalStore** is the single source of truth for the UI. Every query is scoped by the Firebase `uid`.
- **SyncService** moves data between SwiftData and Firestore. It only knows the `RemoteStore` protocol, which is why it is fully unit tested with `MockRemoteStore`.
- **Pure logic** (`AmountParser`, `ExpenseValidator`, `CategoryValidator`, `CredentialsValidator`, `ExpenseQuery`) has no UI or storage dependencies and is unit tested directly.

### Folder layout

```
ExpenseTracker/
  App/            App entry, RootView, Firebase bootstrap
  Models/         SwiftData models, CategoryOption & defaults, remote DTOs
  Services/       Auth, Remote (Firestore), Local (SwiftData), Sync, Network, Location
  Utilities/      Parsing, validation, sort/filter query, formatting
  ViewModels/     One per screen + session & sync
  Views/          Auth, Expenses, Categories, Settings, shared components
ExpenseTrackerTests/
  SyncServiceTests, ValidationTests, ExpenseQueryTests, Mocks/
```

### Firestore data model

```
users/{uid}                     { email, lastModified: serverTimestamp }
users/{uid}/expenses/{id}       { title, amount: "12.50", date, categoryId, locationName,
                                  latitude?, longitude?, notes, createdAt, updatedAt,
                                  serverUpdatedAt: serverTimestamp, isDeleted }
users/{uid}/categories/{id}     { name, iconName, colorHex, createdAt, updatedAt,
                                  serverUpdatedAt: serverTimestamp, isDeleted }
```

- `amount` is stored as a string to avoid floating-point errors with money.
- Predefined categories are constants in the app (`default.*` ids) and are never stored.
- Security rules allow a user to read and write only under `users/{their uid}`.

---

## Sync design

The UI always reads from SwiftData. Firestore's own offline cache is turned off (`MemoryCacheSettings`) so there is one local store and Firestore cannot upload offline writes behind the user's back.

### Pull (server → device), driven by a timestamp

| Situation | What happens | Firestore reads |
|---|---|---|
| First login on this device | Read `users/{uid}`, download all expenses and categories, save to SwiftData | 1 + all documents |
| Later launch, nothing changed on the server | Read `users/{uid}`, `lastModified` ≤ saved value → stop | **1** |
| Later launch, server changed (other device) | Download only documents with `serverUpdatedAt > lastServerModified` | 1 + changed documents |

Both timestamps are **server** timestamps, so device clock differences cannot make the app miss a change. `lastModified` is read *before* the delta query: a write landing in between is fetched now and once more later (harmless) rather than missed.

### Push (device → server) and offline writes

1. Every create, edit and delete is written to SwiftData first, with a status `pendingUpsert` / `pendingDelete`. Deletes are tombstones so they can be synced.
2. **Online**: the written record is uploaded right away (plus a pending custom category it uses).
3. **Offline**: it stays pending. The toolbar shows the number of unsynced changes and each row shows a badge.
4. **Back online**: the app pulls silently, then asks **"You're back online — sync now or later?"**
   - *Sync Now* uploads all pending changes in Firestore batches (≤ 450 writes each) and bumps `users/{uid}.lastModified`.
   - *Later* keeps them on the device. Later online writes upload only themselves, not the postponed ones. The user can sync any time from the toolbar or Settings, and is asked again on the next reconnect.

### Conflicts

**Last write wins** on the client `updatedAt`: during a pull a pending local record is kept if it is newer than or as new as the server copy, otherwise the server copy replaces it. A record edited while its upload is in flight stays pending.

### Accounts on a shared device

- Signing out **keeps** local data, including unsynced changes, so it is available immediately on the next login.
- All local data is tagged with the Firebase **uid**, and every query filters by it, so another account signing in on the same device never sees it.
- The email of the account is stored with the local data (`SyncState`) and checked on each login. The uid (not the email) is the key because a user can change their email in Firebase while the uid stays the same, and Firestore security rules are based on the uid too.

---

## Testing

| Test file | Covers |
|---|---|
| `SyncServiceTests` | first-login full download, no download when unchanged, delta download, LWW both ways, offline writes pending → pushed, push failure keeps data, delete tombstones, targeted push, category deletion, per-account isolation, email update |
| `ValidationTests` | amount parsing in `en_US` and `vi_VN`, every expense validation rule, category names, email/password |
| `ExpenseQueryTests` | every sort, category & inclusive date range filters, diacritic-insensitive search, combined filters |

Manual checklist used on simulators (iPhone SE, iPhone 15 Pro Max, iPad Air) in portrait and landscape:
airplane mode → add/edit/delete → turn network on → prompt → sync → verify in Firestore console; second simulator with the same account sees changes on refresh; sign out / sign in again keeps data; Dynamic Type XXL; VoiceOver labels.

## Screenshots

| Sign in | Expenses | New expense | Sort & filter |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/1-login.png" width="200" alt="Sign in screen"> | <img src="docs/screenshots/2-expenses.png" width="200" alt="Expense list grouped by month with total"> | <img src="docs/screenshots/3-new-expense.png" width="200" alt="New expense form"> | <img src="docs/screenshots/4-sort-filter.png" width="200" alt="Sort and filter sheet"> |

## Known limitations & possible next steps

- One currency, taken from the device region. Multi-currency would need a currency field per expense.
- Last-write-wins works per record, not per field: concurrent edits of different fields on two devices keep only the newer one.
- Synced deletions leave a small tombstone document in Firestore; a scheduled Cloud Function could purge old ones.
- Listening for changes in real time (Firestore snapshot listeners) was left out on purpose to keep the "only read when the timestamp moved" model and reads low.
- Charts / monthly budget and an export to CSV would be natural next features.
