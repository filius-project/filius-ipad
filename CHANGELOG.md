# Changelog

All notable user-visible changes to Filius on iPad are recorded here. Release notes under `release/notes/` contain the audience-ready summary and evidence links.

## Unreleased

### 2.1 (planned first App Store release)

- Interactive tour on the real interface, from the first computer to a ping, data exchange, layer lens and Document mode. It runs in a practice project and can be repeated from Settings.
- Offline handbook in German, English and French, and a "What is this?" explanation for devices, tools and the layer lens.
- Light or dark setting: Automatic, Light or Dark.
- Document mode is readable in dark mode, and its toolbar no longer sits under the mode switch in portrait.
- New computers have the address 192.168.0.10 from the start, as in Java FILIUS. Before, the settings showed it but a ping failed until they were edited.
- `dhcp release` keeps an address that was set by hand.
- Switching straight from Simulate to Document works, rectangles have resize handles, and a computer can open beside the network.

### 2.0 interface (not publicly released)

- New default interface: floating labelled toolbars, device sidebar and tool pill, live-edit inspector with undo, layer lens (L1–L7, off by default) with IP network zones, data exchange panel with timeline, list and packet envelopes, Mac-style computer desktop with Dock, and an App Store-style Software app.
- Dark mode, narrow Split View windows, Dynamic Type limits, 44 pt touch targets and an accessibility audit test.
- Settings › Appearance › Classic layout keeps the 1.0 interface available.
- The terminal app is named Befehlszeile / Command line / Ligne de commande, as in desktop FILIUS.
- Packet details show full MAC addresses (#56).
- Marketing version 2.0.

### Added

- Project readiness documentation, physical-iPad validation protocol, safe issue intake, and future Apple release inventory.
- Bounded inert preservation of unknown FILIUS JavaBean/XML content and supplemental `.fls` archive entries across explicit save/reopen cycles.
- Hosted iPad simulator CI for the complete XCTest and XCUITest targets with `.xcresult`, logs, and screenshot evidence.

### Changed

- Reconciled project roadmap and status documentation through completed M012.
- Extended the complete Java `.fls` corpus oracle to exercise lossless source-content preservation during export/reopen.

### Fixed

- Preserved canonical empty/unknown-only FILIUS collection roles during import and save.
- Preserved working-directory identifiers referenced by opaque applications and legacy identifiers on indexed network interfaces.

## Release history

No signed/TestFlight/App Store release has been recorded in this repository. Add the first version section only after the release checklist is accepted.
