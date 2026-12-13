# App Store submission plan — Filius on iPad 1.0

- **Status:** Draft for Sören's review (written 2026-12-10)
- **Scope:** What is still missing before the first App Store review, the listing copy, review notes and the screenshot plan.
- **Listing copy source of truth:** `release/app-store/locales/{de-DE,en-US,fr-FR}.json`

Items marked **(guess)** are proposals that need the owner's confirmation.

## 1. Review result (source audit, 2026-12-10)

| Area | Result | Action |
|---|---|---|
| Deployment target | iPadOS 17.0, iPad only, all four orientations, launch screen present | None |
| Build SDK | Apple requires Xcode 26 / iOS 26 SDK for uploads since 2026-04-28; CI already checks this | Archive with Xcode 26+ |
| Bundle ID | `com.filius.pad`; Debug config has `DEVELOPMENT_TEAM = WDSQVC23HQ`, Release has none | Confirm whose team that is (see §4) and set the paid team ID |
| App icon | All sizes present incl. 1024 px marketing icon | Approve the artwork on a real iPad |
| Privacy manifest | Present. Only required-reason API used is `UserDefaults` (CA92.1). No file-timestamp, boot-time, disk-space or keyboard APIs | None |
| Third-party SDKs | None (Apple frameworks only) | None |
| Encryption | No HTTPS and no SDKs, but Remote Link encrypts its payloads with CryptoKit (HKDF-SHA256 + ChaChaPoly) over plain TCP; email uses SHA-256 hashing. LAN Remote Link is switched off in Release builds, yet the code is in the binary | Owner answers the export questions (see §4); `ITSAppUsesNonExemptEncryption` only after that |
| Usage strings | `NSLocalNetworkUsageDescription` + `NSBonjourServices` (`_filiuslink._tcp`), localized DE/EN/FR. LAN Remote Link is disabled in Release, so the prompt should never show | Decide whether to keep these keys while the feature is off |
| Privacy policy | filius.app policy covered only the website | App section added in website PR |
| .fls handling | Safe ZIP/XML parsing with size/entry limits, no external entities, security-scoped access | See open behaviour question in §4 |
| Crash risks | No `fatalError`; one `try!` on a constant regex and one safe dictionary force-unwrap | None |
| Debug UI | Debug overlay only with `-ui-testing` launch argument | None |
| Localization | 941 keys in DE/EN/FR, verifier passes; `knownRegions` = en, de, fr | None |
| Accessibility | ~40 accessibility labels; canvas is mostly visual | Don't claim VoiceOver in Accessibility Nutrition Labels until tested; Dark Mode not supported (app forces light) |
| Attribution / licence | Attribution string in app; GPL texts and permission hash bundled | Keep attribution line in description (done) |

## 2. Checklist of what is missing

### Account and legal (Sören)
- [x] Register bitmeadow.de and set up the company mailbox (done 2026-12-10).
- [ ] Enroll in the Apple Developer Program as an individual (99 USD/year) with a new Apple Account on the bitmeadow.de company mailbox. The store support link stays on filius.app.
- [ ] EU Digital Services Act: declare **trader** status in App Store Connect (business activity). Apple shows address, phone and email on the EU store page. Verification can take days; the app is not available in the EU until it passes.
- [ ] If the app is paid: accept the Paid Apps Agreement, add bank account and tax forms. Not needed for a free app.
- [ ] Copyright line, e.g. `2026 Sören Schröder` (individual seller name is shown on the store).
- [ ] Review contact (name, email, phone) in App Store Connect only, not in the repo.

### Build and signing
- [ ] Set the paid team ID in the project (Release and Debug).
- [ ] Register App ID, create the App Store Connect record (SKU: `FILIUS-IPAD-1`).
- [ ] Archive with Xcode 26+, validate, upload, install from TestFlight on a real iPad.
- [ ] Run the real-iPad protocol (`docs/validation/real-ipad-protocol.md`) on the TestFlight build.

### App Store Connect forms
- [ ] App Privacy: **Data Not Collected**.
- [ ] Age rating questionnaire: answer "None/No" throughout. Unrestricted web access = **No** (the browser only reaches simulated servers). Expected result 4+.
- [x] Export compliance: encryption only through Apple's CryptoKit, so no documentation needed. `ITSAppUsesNonExemptEncryption = NO` is in Info.plist. If asked: "Yes", then "None of the algorithms mentioned above". See `docs/release/privacy-export-compliance.md`.
- [ ] Content rights: yes, third-party content (Filius name, icons, graphics) is used with written permission.
- [ ] Category: Education, secondary Developer Tools **(guess)**.
- [ ] Price: free **(guess, see decision)**; availability: all territories.
- [ ] Support URL `https://filius.app/support/` (EN `/en/support/`, FR `/fr/support/`), privacy URL `https://filius.app/privacy/`, marketing URL `https://filius.app/`.
- [ ] Have DE/FR copy read by a fluent reviewer.
- [ ] Release notes: fill `release/notes/next.md`, move CHANGELOG entries.

### Website (filius-app-website)
- [ ] Merge the privacy-policy app section and deploy before submission (Apple opens the URL).
- [ ] After approval: set App Store ID, switch badge from coming-soon (`src/config.ts`).

## 3. Listing copy

See the locale files for full descriptions. Summary:

| | EN | DE | FR |
|---|---|---|---|
| Name (≤30) | Filius for iPad | Filius for iPad | Filius for iPad |
| Subtitle (≤30) | Build and simulate networks | Netzwerke bauen und simulieren | Créer et simuler des réseaux |
| Keywords (≤100 bytes) | network, simulator, router, switch, IP, DNS, TCP, DHCP, computer science, classroom, school, teaching, LAN | Netzwerk, Simulation, Informatik, Unterricht, Schule, Router, Switch, IP, DNS, TCP, DHCP, Lernsoftware, LAN | réseau, simulateur, informatique, NSI, SNT, lycée, routeur, switch, IP, DNS, TCP, DHCP, enseignement |
| What's New | First release of Filius for iPad. | Erste Version von Filius for iPad. | Première version de Filius for iPad. |

Name: the store name is "Filius for iPad" (Apple's referential form for product names). The home-screen label (`CFBundleDisplayName`) is "Filius". The project and website keep the name "Filius on iPad"; the descriptions still say "Filius on iPad" when referring to the project.

## 4. Open questions for the owner

1. **Team `WDSQVC23HQ`.** Which Apple team is this? If it registered `com.filius.pad` through automatic signing, that identifier may be blocked for the new paid account. Check at developer.apple.com > Identifiers, or switch to a new bundle ID before the first upload (the bundle ID cannot change after release).
2. ~~Opening a .fls replaces the current project without asking.~~ Done: a "Replace current project?" prompt (with "Save current project first") now appears before Open and New when the project has content.
3. **Open in place.** `LSSupportsOpeningDocumentsInPlace = true`, but the app imports a copy and never writes back. Users opening a file from Files may expect saves to go back to that file. Either set it to false (iOS then copies the file into the app) or write back. Not a review blocker.
4. **Price** (free vs paid).
5. ~~Display name~~ Decided: "Filius".
6. ~~**Export compliance.**~~ Decided 2026-12-13: declared as encryption within Apple's OS only, `ITSAppUsesNonExemptEncryption = NO`. Background: Remote Link uses ChaChaPoly encryption via Apple's CryptoKit. It is disabled in Release, but compiled in. Options: answer the App Store Connect questions as "uses encryption, only via Apple's OS" (usually exempt, check the current wording), or remove the LAN code from Release builds so the app truly has no encryption.

## 5. Review notes (paste into App Store Connect)

> Filius on iPad is an educational network simulator for computer-science lessons, based on Filius by Dr. Stefan Freischlad and the Filius project. The use of the Filius name, icons and graphics, and distribution on the App Store under the GPL, are covered by a written permission from the rights holder; a copy can be provided on request.
>
> No login, account, purchase or internet connection is needed. All networks, websites and email accounts inside the app are simulated and never leave the device.
>
> Quick test (about 2 minutes):
> 1. Launch the app. Drag two "Computer" devices and one "Switch" from the palette onto the canvas.
> 2. Connect each computer to the switch with the cable tool.
> 3. Tap each computer and give it an IP address (e.g. 192.168.0.10 and 192.168.0.11).
> 4. Tap the green Play button to start the simulation.
> 5. Open the first computer, install and open "Command Line", and type `ping 192.168.0.11`.
> 6. Open the data-exchange view on a computer to see the packets.
>

The step labels above are a guess from the source; check them against the English UI before pasting.

## 6. Screenshot plan

Required: **13-inch iPad**, 2752 × 2064 landscape (or 2064 × 2752 portrait), PNG/JPEG without alpha, up to 10 per language. App Store Connect scales them for smaller iPads. Capture on the iPad Pro 13-inch (M4/M5) simulator in landscape, once per language with the in-app language switch, using a synthetic example project (no real names or school data).

| # | Screen | Caption EN / DE / FR |
|---|---|---|
| 1 | Medium network (2 LANs, router, DNS + web server) in design mode | Build networks by touch / Netzwerke per Fingertipp bauen / Construisez des réseaux au doigt |
| 2 | Simulation running, data-exchange (packet) table open | See every packet / Jedes Datenpaket sehen / Voyez chaque paquet |
| 3 | Command line with `ping` and `ipconfig` output | Real commands on simulated PCs / Echte Befehle auf simulierten Rechnern / De vraies commandes |
| 4 | Web browser showing a page from the simulated web server | Web, email and DNS inside the simulation / Web, E-Mail und DNS in der Simulation / Web, e-mail et DNS simulés |
| 5 | Router configuration (routing table / NAT / firewall) | Routing, NAT and firewall / Routing, NAT und Firewall / Routage, NAT et pare-feu |
| 6 | Files app open sheet with .fls projects | Opens FILIUS .fls projects / Öffnet FILIUS-Projekte (.fls) / Ouvre les projets FILIUS (.fls) |
| 7 | Documentation mode with notes, PDF export | Document and export / Dokumentieren und exportieren / Documenter et exporter |

Option: the existing visual-regression UI tests (`ios/scripts/run-visual-regression.sh`) can be extended with a screenshot scenario so each language is captured the same way.
