# Privacy and Export Compliance Checklist

Answers must describe the exact release binary, bundled SDKs, server behavior, and support practices. Do not infer “no data collected” from product intent alone.

## Privacy inventory

- [ ] Inventory every first- and third-party framework in the archive.
- [ ] Identify all data read from the user, device, files, network, logs, diagnostics, or support channels.
- [ ] For each data category, record collection, purpose, linkage to identity, tracking use, retention, deletion, transmission, and processor.
- [ ] Verify whether simulated network traffic remains on-device or can reach external systems in the release configuration.
- [ ] Review analytics, crash reporting, update checks, web content, email/share flows, document import/export, and support tooling.
- [ ] Confirm child/student/classroom considerations and age-rating answers with the accountable owner.
- [ ] Review system permission usage descriptions and remove unused entitlements/capabilities.
- [ ] Determine whether `PrivacyInfo.xcprivacy` is required for app code or included SDKs; validate declared accessed APIs, reasons, collected data, and tracking against the archive.
- [ ] Publish an approved privacy policy at the final HTTPS URL and ensure App Store metadata points to it.
- [ ] Ensure support documentation explains data deletion/export where applicable.
- [ ] Have the privacy/legal owner approve `release/app-store/privacy-questionnaire.json`.

## Current manifest state

`ios/FiliusPad/PrivacyInfo.xcprivacy` is included in the app target and declares no tracking, no collected data types, and the `UserDefaults` reason `CA92.1`. This is a source/build-input change, not final approval: the signed archive must still be inspected and the App Store Connect privacy answers must be approved by the accountable owner.

## Required-reason API and manifest evidence

Keep a release evidence table with API category, calling module/SDK, approved reason, manifest location, and verification owner. A source scan is a prompt for review, not a complete declaration; inspect the archived app and dependency privacy manifests.

## Export compliance

- [ ] Inventory encryption used by app code and dependencies, including only-OS-provided transport, custom cryptography, VPN/tunneling, document protection, and authentication.
- [ ] Determine whether the app uses, contains, or accesses encryption and whether an exemption applies.
- [ ] Record the accountable export-compliance owner and decision rationale in `release/app-store/export-compliance.json`.
- [ ] Obtain any required classification/documentation and record non-secret identifiers/expiry.
- [ ] Ensure App Store Connect answers match the shipped binary and `Info.plist` declaration if used.
- [ ] Re-review after dependency, networking, cryptography, or territory changes.

### Decision (2026-12-13)

The app uses encryption, but only through Apple's CryptoKit, which is part of iPadOS: SHA-256 digests for simulated email and, for Remote Link, HKDF-SHA256 plus ChaChaPoly. There is no third-party crypto library, no own algorithm and no HTTPS to our own servers. Remote Link is switched off in Release, but its code is compiled in, so we declare encryption rather than claiming none.

Apple's documentation table puts "encryption limited to that within the Apple operating system" in the group that needs no documentation in App Store Connect (no CCATS, no French declaration). Apple says to set `ITSAppUsesNonExemptEncryption` to `NO` when an app only uses exempt forms of encryption, so `Info.plist` now declares `NO` and App Store Connect will not ask at upload.

If App Store Connect asks anyway, answer:

1. Does your app use encryption? **Yes.**
2. What type of encryption algorithms does your app implement? **None of the algorithms mentioned above.**

Re-review this before adding a crypto library, an own algorithm, a VPN or tunnel, or network calls to our own servers. The full record is `release/app-store/export-compliance.json`.

Sources: [Export compliance documentation for encryption](https://developer.apple.com/help/app-store-connect/reference/export-compliance-documentation-for-encryption), [Complying with encryption export regulations](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations).

Repository maintainers and agents may inventory facts but must not make legal attestations unless they are the designated owner.

## Metadata quality and safety

- [ ] App name/subtitle/description/keywords accurately describe shipped behavior.
- [ ] Support and privacy URLs are public, stable, HTTPS, and contain no staging credentials.
- [ ] Screenshots use synthetic content and show the actual release UI.
- [ ] Review notes contain no private account credentials; provide synthetic setup steps.
- [ ] Copyright, content rights, license notices, category, age rating, and availability are approved.
- [ ] Localized metadata is reviewed by a fluent reviewer and stays within App Store Connect limits.

## Release gate

`python scripts/project/validate_project_readiness.py --release` checks structural completeness and unresolved markers. It cannot validate legal accuracy, App Store Connect acceptance, archived dependency manifests, or privacy-policy content. Those require owner review and signed/TestFlight evidence.
