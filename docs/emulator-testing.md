# Firebase Emulator Testing

The local Auth and Firestore emulators run on `127.0.0.1:9099` and
`127.0.0.1:8080`. Emulator tests use only the Firebase CLI demo project
`demo-aquaqueue`; scripts reject the production project ID and hard-code
loopback emulator endpoints.

## Run the integration tests

From the repository root, with Node.js and the Firebase CLI installed:

```powershell
$env:JAVA_HOME = '<path to JDK 21 or newer>'
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
npm run test:emulator
```

This starts Auth and Firestore, seeds one admin, two customers, and three
products, runs integration tests against the local emulators, and shuts them
down. Seed accounts use the local-only password `LocalOnly123!`; never use
these fixtures with a real Firebase project. Emulator-owner authorization is
used only to write fixture profiles with the admin role.

## Sample app accounts and products

The emulator seed script creates these accounts and products:

| Role | Email | Password |
|---|---|---|
| Admin | `admin@aquaqueue.test` | `LocalOnly123!` |
| Customer | `customer.one@aquaqueue.test` | `LocalOnly123!` |
| Customer | `customer.two@aquaqueue.test` | `LocalOnly123!` |

| Product | Price | Availability |
|---|---:|---|
| Purified Water - 5 Gallon | 50 | Available |
| Mineral Water - 5 Gallon | 75 | Available |
| Purified Water - 1 Gallon | 20 | Available |

The sample credentials work only against the Auth emulator. The app's admin
role is assigned only in the emulator fixture; public registration always
creates customer accounts.

These are emulator-only fixtures, not production accounts or catalog data. If
the production catalog is empty, the product screens will show an empty state
until an administrator adds products to the production Firestore `products`
collection.

Run the existing Firestore rules suite separately with:

```powershell
npm run test:rules
```

To connect a debug Android app to the same emulators, start the emulators in
one terminal:

```powershell
firebase emulators:start --only auth,firestore --project demo-aquaqueue
```

In another terminal, seed the sample accounts and products, then run the app
with the shop address used for route previews:

```powershell
npm run emulator:seed
flutter run --dart-define=AQUAQUEUE_USE_FIREBASE_EMULATORS=true --dart-define="AQUAQUEUE_STORE_ADDRESS=<shop address>"
```

The Android emulator reaches the host through `10.0.2.2`. The app refuses to
use emulator mode in non-debug builds and initializes the default Firebase app
with the `demo-aquaqueue` project ID and dummy API/app identifiers when the
emulator flag is set. It injects that app's Auth/Firestore instances into the
services. The debug manifest removes Android's automatic Firebase initializer
and permits cleartext only so the local Auth emulator can be reached; the
main/release manifest does neither. This prevents emulator mode from
initializing or calling the configured production Firebase app. Normal builds
continue to use the configured project.

Delivery address lookup and driving-route previews use public OpenStreetMap
Nominatim and OSRM demo services. Searching an address or requesting a route
sends the entered address or pinned coordinates to those services; map tile
requests also go to OpenStreetMap. These public endpoints are suitable for
development and light testing, not production service guarantees. Use a
provider or hosted services with appropriate capacity and privacy terms before
production deployment. The shop address is supplied through the
`AQUAQUEUE_STORE_ADDRESS` build define and is not stored in the repository.
