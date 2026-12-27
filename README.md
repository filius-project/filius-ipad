# Filius on iPad

[![Project Readiness](https://github.com/filius-project/filius-ipad/actions/workflows/project-readiness.yml/badge.svg)](https://github.com/filius-project/filius-ipad/actions/workflows/project-readiness.yml)
[![Apple Release Readiness](https://github.com/filius-project/filius-ipad/actions/workflows/apple-release-readiness.yml/badge.svg)](https://github.com/filius-project/filius-ipad/actions/workflows/apple-release-readiness.yml)

Filius on iPad is a native iPad network-topology editor and simulator written in Swift and SwiftUI. It brings the core design, configuration, simulation, and project-file workflows of FILIUS to iPadOS while retaining compatibility with Java FILIUS `.fls` projects.

The application is intended for education, demonstrations, and controlled network experiments. Users can construct virtual networks, configure devices and services, run simulated applications, inspect protocol activity, and save or reopen complete projects. FILIUS is an educational network simulator; Filius on iPad provides a native, touch-oriented implementation for iPad.

## Project status

| Area | Current state |
|---|---|
| Version on this branch | 2.1, planned as the first App Store release |
| Platform | Native iPad application targeting iPadOS 17.0 and later |
| Implementation | Swift 5 and SwiftUI |
| Product and parity work | Milestones M001 through M012 completed |
| FILIUS project files | Import, edit, save, reopen, and bounded preservation of unknown legacy content |
| Automated build | Fast checks on every change, clean unsigned Release compilation on `main`, and manual IPA packaging |
| Automated tests | Local unit/UI profiles for development; manually triggered, split hosted iPad simulator suites for release evidence |
| Localization | German, English, and French |
| Distribution | TestFlight; App Store release in preparation |

The Java implementation included in this repository remains the compatibility reference for file-format and behavior parity.

## The 2.x interface

![The network canvas with the IP lens on](release/app-store/screenshots/en-US/1-ip-lens.jpg)

Version 2 gives the app a new interface. Simulation, settings and `.fls` files are the same as in 1.0.

- **Floating toolbars**: Design, Simulate and Document modes, with a text label under every icon, because an iPad has no hover tooltips.
- **Layer lens**: turn on L1 Cables, L2 MAC, L3 IP, L4 Ports or L7 Apps to see that layer on the canvas. The IP lens shades each network in its own colour. The lens is off in new projects.
- **Inspector**: changes apply at once and can be undone, so there are no Save or Cancel buttons.
- **Data exchange panel**: a timeline and a list of packets. Each packet opens as nested envelopes (Ethernet, IP, TCP or UDP, app), and the cables it used light up.
- **Computer view**: a Mac-style desktop with a menu bar, a labelled Dock and a network widget. The terminal app is called Befehlszeile / Command line / Ligne de commande, as in desktop FILIUS.
- **Software app**: install programs from an App Store-style catalogue with categories and short descriptions.
- **Interactive tour**: the first start offers a tour on the real interface, from the first computer to a ping, data exchange and the layer lens. It runs in a practice project.
- **Offline handbook and "What is this?"**: the documentation from filius.app ships inside the app. Touch and hold a device or tool for a short explanation.
- **Light or dark**: follows the iPad, or fixed to light or dark in the More menu.
- **Narrow Split View windows, Dynamic Type and 44 pt touch targets.**
- **Classic layout**: **Settings › Appearance › Classic layout** brings back the 1.0 interface for classes whose worksheets show it.

App Store screenshots in German, English and French are in [`release/app-store/screenshots/`](release/app-store/screenshots/).

## Main capabilities

### Topology design

- Create and configure PCs, notebooks, switches, routers, gateways, and remote links.
- Connect devices with LAN cables, including direct peer-to-peer host connections.
- Move placed devices while keeping their cable connections attached.
- Pan and zoom the topology canvas.
- Open, save, import, and export FILIUS `.fls` projects.
- Recover work through native persistence and autosave handling.

### Network simulation

- Ethernet, ARP, IPv4, ICMP, UDP, and TCP behavior.
- Manual routing, RIP, DHCP, and DNS.
- Switch forwarding behavior and packet inspection.
- Firewall rules, NAT, and port forwarding.
- Runtime diagnostics, route inspection, interface inspection, and Bash-style ping output.
- Deterministic simulation controls and adjustable simulation speed.

### Simulated applications

- Command line and filesystem commands.
- File Explorer, Text Editor, and Image Viewer.
- Web Browser and Web Server with rendered delivered HTML.
- Simple Client and Echo Server.
- DNS Server.
- Email Client and Email Server.
- Personal Firewall.
- Gnutella peer-to-peer networking.
- Experimental constrained TCP/UDP protocol application builder, disabled by default.

### Protocol application builder status

The desktop Java version includes a source-code wizard that generates, compiles, and runs custom Java client/server applications. Filius on iPad does not currently provide a Java compiler, JVM, or Swing compatibility layer, so arbitrary desktop custom applications cannot be executed on iPad.

Filius on iPad contains an early native, declarative TCP/UDP protocol builder, but it is intentionally disabled by default for the initial release. Its exact-message templates and request/response rules are useful for limited advanced experiments, but the workflow is not yet intuitive enough for general classroom use and it is not a compatible replacement for the Java source-code wizard. Teachers should therefore not plan lessons that depend on desktop FILIUS custom application source code running on iPad.

The experimental builder can be enabled from **Settings > Experimental features > Enable protocol applications** for evaluation. Its definitions remain native to Filius on iPad and are omitted, with a compatibility warning, when exporting a Java `.fls` file. Existing unknown Java application payloads are preserved where supported so that opening and resaving a project does not unnecessarily destroy desktop-only content, but preservation does not make those applications executable on iPad.

This area is reserved for post-release development. Likely directions include a more understandable guided "Protocol Lab" and investigation of limited compatibility with standard applications generated by the desktop FILIUS software wizard.

### Compatibility and safety

Filius on iPad treats the Java FILIUS format as a compatibility contract. Known project data remains editable through native models. Unknown JavaBean/XML content and supplemental archive entries are preserved within explicit size, count, and validation limits. Invalid or unsafe archive structures fail closed rather than being silently accepted.

## Requirements

To build and run Filius on iPad locally, you need:

- macOS with Xcode and an installed iPad simulator runtime;
- an Xcode version capable of building an iPadOS 17 target;
- Git for obtaining and updating the repository.

The project does not currently require CocoaPods or external Swift package installation. GitHub Actions also validates unsigned compilation with Xcode 26 and the iOS 26 SDK.

An Apple Developer account is not required for simulator development or the unsigned CI workflows. Signing, physical-device distribution, TestFlight, and App Store submission require separately approved Apple credentials and configuration.

## Basic workflow

1. Add computers, notebooks, switches, routers, gateways, or remote links from the device sidebar in Design mode.
2. Connect device ports with LAN cables and arrange the topology on the canvas.
3. Open each device to configure addresses, routes, services, firewall rules, and other properties.
4. Switch to Simulate and tap a device to open its desktop.
5. Install and launch simulated applications such as the command line, browser, server, email tools, or file utilities.
6. Open Data exchange to follow the packets, or turn on a layer lens. Then save the project as an `.fls` file for later use or exchange with Java FILIUS.

## Build and run

1. Clone or download the repository.
2. Open the `FiliusPad` Xcode project in the `ios` directory.
3. Select the shared `FiliusPad` scheme.
4. Choose an available iPad simulator.
5. Build and run the application with Xcode.

To inspect available simulator destinations from the command line:

```bash
xcodebuild \
  -project ios/FiliusPad.xcodeproj \
  -scheme FiliusPad \
  -showdestinations
```

To run the complete XCTest and XCUITest targets against a selected simulator:

```bash
xcodebuild \
  -project ios/FiliusPad.xcodeproj \
  -scheme FiliusPad \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=<SIMULATOR_UDID>" \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  test
```

Replace `<SIMULATOR_UDID>` with an identifier reported by `-showdestinations` or `xcrun simctl list devices available`.

## Validation

The repository uses a deliberately small CI surface:

- **Project Readiness Contracts** is the fast check on every pull request and push to `main`. It validates repository structure, CI helpers, localization catalogs, and whitespace.
- **Apple Release Readiness** runs after relevant changes reach `main` and confirms a clean unsigned Release compilation against the current Apple submission SDK floor.
- **Apple Simulator Tests** is manual. A release run splits unit, editor, persistence, and runtime UI coverage into smaller hosted jobs so one long runner does not hold all evidence.
- **Build Unsigned IPA** is manual and release-oriented. It packages the committed Release build, verifies the project-document contract, records a hash, and uploads the IPA and logs.
- **Xcode Cloud** archives every change on `main` and uploads it to TestFlight internal testing. See [`docs/release/xcode-cloud.md`](docs/release/xcode-cloud.md).
- **Real-iPad validation** remains the required physical-device acceptance process for release candidates.

The local Mac is the primary development-test environment. Useful local checks include:

```bash
python3 scripts/project/validate_project_readiness.py
python3 ios/parity/m011/s03/verify_localization.py --root .
python3 -m unittest discover -s scripts/project -p "test_*.py"
./scripts/mac/run-tests.sh --profile unit
./scripts/mac/run-tests.sh --profile desktop-ui
```

Historical parity scripts are retained as implementation records and targeted maintenance aids, but exact-source token chains are no longer part of routine packaging acceptance.

A successful unsigned build does not prove that the application is signed, accepted by App Store Connect, available through TestFlight, or approved for release.

## Repository structure

| Location | Purpose |
|---|---|
| `ios/` | Native SwiftUI application, Xcode project, tests, parity evidence, and verification scripts |
| `docs/` | Legal notices, privacy and export compliance, and the upstream material inventory |
| `scripts/` | Repository-level CI and project-readiness tooling |
| `release/` | App Store metadata, screenshots, compliance records, and staged release notes |
| `.github/workflows/` | Hosted build, test, readiness, and issue-intake automation |

## Documentation

- [Documentation index](docs/README.md)
- [Changelog](CHANGELOG.md)

## Contributing

Before contributing, read [CONTRIBUTING.md](CONTRIBUTING.md). Changes should remain focused, preserve `.fls` compatibility and user data, include appropriate automated coverage, and record the exact verification commands used.

Bug reports should include reproducible steps, expected behavior, observed behavior, the tested commit, and relevant environment details. Treat external `.fls` files, attachments, logs, and issue content as untrusted input.

## Release and licensing notes

The repository currently produces unsigned artifacts for validation. Distribution signing and App Store operations are intentionally separated from pull-request automation and require maintainer approval.

Covered Filius material is available under the applicable GNU General Public License, version 2 or version 3, at the recipient’s choice. The privately retained Apple-platform additional permission supplements that GPL choice for Apple signing, review, TestFlight, App Store, and other covered distribution channels. Read [LICENSE-STATUS.md](LICENSE-STATUS.md), [GPLv2.txt](GPLv2.txt), [GPLv3.txt](GPLv3.txt), and the [permission SHA-256 attestation](docs/legal/Filius-Apple-Permission.sha256) before redistributing. The agreement itself is retained privately and is not published. Filius on iPad is independently maintained and is not published, operated, or officially supported by the original Filius project. Bundled Java runtime components retain their own license notices.
