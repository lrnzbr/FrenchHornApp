# French horn TestFlight build

Prepared 22 October 2026 for the existing Hornist's Almanac app, App Store ID
6462354990 and bundle ID `dev.lorenzobrown.FrenchHornApp`. The beta uses version
**1.3.0**, initially build **1**. Xcode may increase the upload build number to avoid
an existing build; record the number Apple actually receives before testing.

## Artifacts and provenance

Local artifacts are under the ignored `build/TestFlight/` directory:

- `FrenchHornApp-1.3.0-1.xcarchive`: signed Release archive and debug symbols.
- `Export-1.3.0-1/FrenchHornApp.ipa`: App Store distribution-signed export.
- `source-manifest-1.3.0-1.json`: SHA-256 hashes of project inputs and exported IPA.

The archive uses the current working tree, including the ongoing uncommitted
musical, audio and SwiftUI work. Base commit:
`8180f4a291268d9e6b6cb53b82b3d34da031c6cd`. That commit alone does not reproduce
this build; preserve the archive and source manifest together with the working
tree. No commit or tag was created as part of packaging.

The local IPA SHA-256 is
`3f92247640c54b1c41dd99659d20f03e6cccfd4aa9c7841827a8288979e3f3c6`.

## Release configuration

- Project build settings own version/build, expanded by `Info.plist`.
- Xcode Cloud changes only the build number; it preserves the marketing version.
- iPhone/iPad support and the iOS 15.5 deployment target are preserved.
- The packaged microphone purpose explains pitch detection.
- The app uses local settings and timing, without tracking or collected data.
  `PrivacyInfo.xcprivacy` declares `CA92.1` for app-only defaults and `35F9.1` for
  elapsed-time calculations/timers, as described in Apple's
  [required-reason API documentation](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype).
- The current app has no non-exempt encryption; its Info.plist declares this for
  export compliance. Reassess if encryption/network features are added.
- Export uses automatic App Store signing for team `L63W9QSW59`, with debugging
  disabled and beta reports enabled. Upload/export configuration keeps symbols.

## Reproduce packaging

Use the full Xcode toolchain and the shared `FrenchHornApp` scheme. With packages
resolved, archive the current tree:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project FrenchHornApp.xcodeproj -scheme FrenchHornApp \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath build/TestFlight/FrenchHornApp-1.3.0-1.xcarchive \
  -allowProvisioningUpdates archive
```

Choose a fresh archive path for another candidate. Do not overwrite a build being
tested. Export a local distribution IPA:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -exportArchive -archivePath build/TestFlight/FrenchHornApp-1.3.0-1.xcarchive \
  -exportPath build/TestFlight/Export-1.3.0-1 \
  -exportOptionsPlist Release/ExportOptions.plist -allowProvisioningUpdates
```

`Release/UploadOptions.plist` changes the destination to an App Store Connect
upload. Use it only for the candidate intended for beta distribution. An export
success alone does not mean Apple received or processed a build.

## Validation and device handoff

The signed Release archive and App Store IPA export passed. The IPA's bundle ID,
version/build, embedded App Store provisioning profile, disabled debugging,
privacy manifest, sampler resources/root key and code signature were checked.
All **76 Swift package regressions passed with Release optimization**, including
actual reference-sampler rendering, musical calculations, display hold and
metronome timing/settings. Cloud-script checks confirm numeric build updates,
stable marketing version and rejection of invalid build values.

The preceding implementation pass covered eleven iPhone and five affected iPad
UI scenarios across runs. These are simulator/development results, not a pass for
the distributed beta. Upload/processing status is recorded below when available.

### Upload status · 22 October 2026

Xcode's App Store Connect upload completed successfully for version **1.3.0
(build 1)**. Apple reported **“Uploaded package is processing”** and **“Upload
succeeded.”** Processing completion, tester-group availability and installation
have not yet been verified. The archive is open in Xcode Organizer for review.
The successful upload is not a completed device acceptance run.

App Store Connect: [French horn TestFlight](https://appstoreconnect.apple.com/apps/6462354990/testflight/ios).
The browser's App Store Connect page remained on its loading screen during the
initial upload session. The existing Xcode account handled signing and upload.

### Processing/access follow-up · 22 October 2026

App Store Connect now confirms that **1.3.0 (1) has finished processing**. Its
listed status is **Ready to Submit**, with expiry in 90 days. The build detail
page initially showed **Groups (0)** and **Individual Testers (0)**, so installation
access had not yet been assigned. Focused tuner/metronome instructions were saved
in What to Test; the page confirmed Saved.

### Internal access enabled · 23 October 2026

Following the owner's explicit approval, **Adagio iPad Testing** was created as an
internal testing group. App Store Connect confirms:

- Exactly **1 tester**: the owner's existing `lrnzbr@gmail.com` account, Lorenzo
  Brown. Status **Invited**, dated 23 October 2026. No other accounts were added.
- Exactly **1 build**: **1.3.0 (1)**, status **Testing**.
- Build Distribution: **Manual for Xcode Builds**. Automatic distribution is off.

The [internal group](https://appstoreconnect.apple.com/teams/2ca9d17b-d0de-48ca-8f09-a495aed8653a/apps/6462354990/testflight/groups/82aede80-8cde-4d08-8f67-9cf8c7c98a78/builds)
is open in the browser. Evidence is saved under `build/TestFlight/` in
`internal-group-testing-2026-10-23.jpg`, `internal-group-settings-2026-10-23.jpg`
and `internal-group-invited-2026-10-23.jpg`.

TestFlight installation on the physical iPad has not been verified; do not count
the older development install as a beta installation or acceptance result. The
owner must accept the invitation in TestFlight and install version 1.3.0 (1) on
the iPad before starting the beta checklist.

### Release preparation follow-up · 12 November 2026

App Store Connect still lists **Adagio iPad Testing** with one tester and build
**1.3.0 (1)** in **Testing** status. The owner's `lrnzbr@gmail.com` tester status
remains **Invited**. At the owner's request, the existing tester was selected and
App Store Connect's **Reinvite** action was submitted. The confirmation dialog
closed; email delivery, invitation acceptance, and physical installation have
not been verified.

The Swift package suite passed with **76 tests and 0 failures** using normal
macOS CoreAudio access. The `FrenchHornApp-UI` suite passed on the dedicated
iOS 27.0 Adagio review simulator with **11 tests and 0 failures**. These checks
do not substitute for the physical TestFlight acceptance run below.

### Physical installation confirmed · 12 November 2026

App Store Connect now shows the owner tester as **Installed 1.3.0 (1)** on an
**iPhone Duo running iOS 27.3**, dated 12 November 2026. This confirms beta
installation, not completion of the physical acceptance suite. The iPad run and
the documented audio, permission, accessibility, and musical checks remain open.

### App Store submission draft · 12 November 2026

The public App Store version is still **1.2.1**. A new **1.3.0** version draft was
created in App Store Connect with status **Prepare for Submission**. The draft
has **build 1.3.0 (1)** attached, matching the installed TestFlight build. Its
description and What's New text were updated for the three core tools and saved.
**Add for Review** has not been used.

App Store Connect also has **1.3.0 (18)**, uploaded 10 November 2026, but it is
not in the tester group and has no recorded installation. Do not substitute it
for build 1 without identifying its source and testing that exact build.

The draft inherited three iPhone and three iPad screenshots dated August 2023.
Replace these with captures of the current 1.3.0 UI before submission. The
inherited Support URL is `https://vydr.io`, the Privacy Policy URL is
`https://lrnzbr.github.io`, and the listed copyright owner is Vydrio
Technologies LLC; verify these details with the owner before submission. App
Privacy currently states that the app collects no data, consistent with the
local-only implementation documented above.

After installing the beta, use
[What to Test](../Testing/TESTFLIGHT_WHAT_TO_TEST.txt), the
[acceptance suite](../Testing/TESTFLIGHT_TEST_SUITE.md) and
[run template](../Testing/TESTFLIGHT_RUN_TEMPLATE.md). Prioritize TUN-04/TUN-05,
MET-01/MET-02/MET-05, then interruption/route recovery and fresh permission flows.
Record the installed version/build on each real device. An external testing group
may require Apple's beta review; uploading a build is not a public App Store
release.

## All four apps · 15 December 2026

Uploaded from `testflight-builds` (`main` at `b3ac03b` plus the commit that sets the
build numbers and gives the trumpet app its name and icon), built against `AdagioCore`
commit `467a75d`. Apple finished processing all four the same evening.

| App | App Store ID | Version (build) | Internal group |
|---|---|---|---|
| The Hornist's Almanac | 6462354990 | 1.3.0 (19) | Adagio iPad Testing |
| Adagio Clarinet | 6846775957 | 1.0 (3) | Adagio Testing |
| Adagio Flute | 6846775811 | 1.0 (2) | Adagio Testing |
| Adagio Trumpet | 6847960149 | 1.0 (1) | Adagio Testing |

- The Adagio Trumpet entry was created that day: English (U.S.), SKU `ADAGIO-TRUMPET`,
  bundle ID `dev.lorenzobrown.TrumpetApp`.
- Each group holds one tester, the owner's existing account. Automatic distribution is
  off, so a new build must be added to its group by hand.
- The clarinet and flute apps need iOS 27.0; the horn and trumpet apps need iOS 17.0.
- The archives are in Xcode's Archives folder under `2026-12-15`.
- Before the upload, all 16 UI tests passed on `main` (iPhone simulator, microphone off)
  and each Release build was launched once in the simulator. TestFlight shows horn
  build 19 installed on the owner's iPhone that night, with no crashes reported. The
  device acceptance run is not yet done.
- The horn app's App Store draft still has build 1.3.0 (1) attached.

### Horn build 20 · 16 December 2026

The Hornist's Almanac 1.3.0 (20) replaces build 19 for testers. The only change is the
name under the icon, now "Adagio for Horn"; build 19 shows "FrenchHornApp". It was
archived from `testflight-builds` at `02f9320` against the same `AdagioCore` commit, and
added to Adagio iPad Testing. The archive is in Xcode's Archives folder under
`2026-12-16`. The UI tests were not repeated for this change.

`xcodebuild -exportArchive` failed that morning with "Failed to Use Accounts", also after
signing in again in Xcode's settings, where the account and its teams showed correctly.
Uploading the same archive from Xcode's Archives window (Distribute App, App Store
Connect) worked. The cause was not found.

For the next upload, raise `CURRENT_PROJECT_VERSION` for the target in question, archive
its scheme, and export with `Release/UploadOptions.plist` as described above.

### Full-screen openings · 17 December 2026

Archived from `testflight-full-screen` (`main` at `29b412f`, the merge of #18, plus the
commit that raises the build numbers) against `AdagioCore` commit `467a75d`. Each app now
bundles its opening in three shapes; see `InstrumentModels/Intros/README.md`.

| App | Version (build) | Uploaded |
|---|---|---|
| The Hornist's Almanac | 1.3.0 (21) | 17 December, from Xcode's Archives window |
| Adagio Clarinet | 1.0 (4) | 21 December, with `xcodebuild -exportArchive` |
| Adagio Flute | 1.0 (3) | 21 December, with `xcodebuild -exportArchive` |
| Adagio Trumpet | 1.0 (2) | 21 December, with `xcodebuild -exportArchive` |

- `xcodebuild -exportArchive` failed again on 17 December with "Failed to Use Accounts", but worked
  on 21 December with no change on this side.
- The archives are in Xcode's Archives folder under `2026-12-17`. Release app sizes:
  horn 55 MB, trumpet 47 MB, clarinet 37 MB, flute 32 MB.
- Before archiving, the two `WoodwindPracticeTests` passed on `main` (iPhone 17
  simulator, microphone off). Earlier that day they had crashed on `main` and on #18
  while the Mac was heavily loaded; the other 14 UI tests passed on #18.
- None of the four builds has been added to its test group yet.
