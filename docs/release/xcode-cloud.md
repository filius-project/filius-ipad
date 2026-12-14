# Xcode Cloud

Signed builds for TestFlight are made by Xcode Cloud. GitHub Actions keeps
running the unsigned build, the simulator tests and the readiness checks.

## Workflow

| Setting | Value |
| --- | --- |
| Name | Release to TestFlight |
| Start condition | Branch changes on `main` |
| Project / scheme | `ios/FiliusPad.xcodeproj`, scheme `FiliusPad` (shared) |
| Action | Archive, iOS, deployment preparation: TestFlight (Internal Testing Only) |
| Post-action | TestFlight internal testing group |

Xcode Cloud sets `CFBundleVersion` itself, counting up from the "next build
number" in its settings. `CURRENT_PROJECT_VERSION` in the project stays as it
is. `MARKETING_VERSION` is still raised by hand for each release.

## Scripts

Xcode Cloud looks for scripts in `ios/ci_scripts/`, next to the project.

- `ci_post_xcodebuild.sh` writes the TestFlight "What to Test" notes
  (English and German) from the commit subjects since the last tag. Tag each
  App Store release (for example `v2.0`) so the notes start from there.

The project has no package dependencies, so no `ci_post_clone.sh` is needed.
