# Filius II feature parity (M014)

Filius II (filius-ii.net, source at gitlab.com/filius1/fiilius) is a browser rewrite of Filius. It adds several features that help students see what happens in a network. Milestone M014 brings the most useful of these to Filius on iPad.

## Clean-room rule

The Filius II repository has no license. Its code, manual text, translations and bundled example files must not be copied into this repository. Features are implemented from observed behavior and public descriptions only, in this project's own Swift code and wording. Test fixtures for `.fls2` import must be scenarios created by the maintainer, not the bundled Filius II examples.

## Java compatibility

Java FILIUS `.fls` remains the compatibility contract. Behavior that differs from Java FILIUS (for example ARP entries that expire) is controlled by **Settings > Simulation details > Detailed protocol behavior**. The setting is on by default in the app and off by default in `TopologyNetworkRuntimeEngine`, so parity tests keep Java behavior. It is an app preference and is never written to project files. Native-only project data must produce an export warning when saving to `.fls`.

## Scope

| Phase | Items |
|---|---|
| 0 | Simulation details setting, this document |
| 1 | Packet connection filter and search, cable highlight per frame, ARP cache aging, stop running commands, reset simulation |
| 2 | DHCP address check (ARP probe/announce, DHCP Decline), home router with four LAN ports, CNAME records, terminal extras (`curl`, `tree`, `ss`, `natlist`, `route` table) |
| 3 | Time travel snapshots, `.fls2` import |
| 4 | WebDAV server and File Transfer app, Dutch localization, packet view in its own window |
