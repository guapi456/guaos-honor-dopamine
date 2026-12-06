# Honor / GuaOS Continuation

Updated: 2026-12-06. Previous task: 01a24b72-6305-70d1-b70c-b695e8cde08e.
Original requirements: 01a2429e-a3b9-7b41-a2bb-b6c888bf1119.

## Actual Goal

Deliver an installable Honor jailbreak based on official Dopamine 3.0.13,
matching observed Mijia 5.7 features except activation, binding, and expiry.
Use Honor / com.guapioss.Honor and GuaOS / Honor Store. Upload source,
detailed feature mapping, and artifacts to
https://github.com/guapi456/guaos-honor-dopamine.

The user wants an equivalent finished product, not only source. Keep build,
archive inspection, installation, and device behavior separate.

## Workspace and Tools

- Workspace: current repository, `guaos-dopamine` under the Mijia workspace.
- Branch: `honor-equivalence-20261206`, based on origin/main `985356b`.
- Official baseline: opa334/Dopamine 3.x, version 3.0.13.
- Mijia evidence: `../mijia-v5.7-feature-port/docs/feature_comparison_2026-12-04.md`.
- Git: `H:\Tools\MinGit\cmd\git.exe`.
- GitHub CLI: `H:\ete内核\.cache\gh_2.106.0_windows_amd64\bin\gh.exe`.
  Discover using `Get-ChildItem H:\*\.cache\gh_*\bin\gh.exe`.
- Python: `H:\Tools\python312\python.exe`.
- Use existing gh authentication. Do not put tokens in files or remote URLs.
- Do not confuse earlier binary-derived deliverables with this source build.

## Completed and Proven

- Restored four pinned submodule gitlinks and bootstrap script invocation.
- Fixed Objective-C compilation errors, C/private-header declarations, and varargs.
- Replaced runtime rule loader with C/XPC snapshot logic, guarded against recursion.
- Rules refresh for later spawns; parent App rules also match extensions.
- Transactional rule persistence, UI rollback/error handling, affected-App termination.
- Picker icons and separate environment / no-injection modes.
- `faccessat`, dirfd-relative hiding, path normalization, boundary matching.
- Launchd diagnostics with jbctl 20s, opainject 30s, boomerang 40s waits.
- Boomerang receive port cleanup and thread join on every return path.
- Internally branded GuaOS store from checksum-pinned Sileo 2.5.1 vendor package.
- macOS inside-out signing with original helper entitlements, strict deep verification.
- GuaOS dpkg IDs for store and three support packages, versioned legacy aliases.
- APT repair with frontend/database locks, pending-journal guard, backup,
  fsync, atomic replacement, and cache invalidation.
- Honor icons/header, visible refresh action, new `guappp-` root prefix with
  existing `dopamine-` root discovery compatibility.
- Native macOS rule and APT regression tests passed.
- First full build succeeded at commit `6bf87e43fa6a9685260cfab79e7dd1c50fe4c767`,
  GitHub run `47657005559`.
- Downloaded package: `../deliverables/Honor-GuaOS-6bf87e4/Honor.tipa`,
  54,260,837 bytes, SHA-256
  `62e36eb76722aac8455d84b03e2ded11ba9235d148c736a20086b601a6ddc019`.
- Archive inspection passed: source SHA, executable code pages and special slots,
  94 outer resources, 286 store resources, 14 nested Mach-O executables,
  22 runtime binaries, package IDs, icons, helper setuid/ownership.

## Current Batch

- Follow-up inspection found the vendor helper authenticates its caller using
  `/Applications/Sileo.app/Sileo`. Adapt that pinned literal to the actual
  GuaOS executable without removing the parent authentication check; add
  regression and archive guards. Do not publish the earlier candidate.
- Explicitly disable tweak loading for environment-hidden Apps.
- Disable automatic official Dopamine app/environment updates, matching Mijia
  and preventing an upstream TIPA from replacing branded runtime identities.
- Add `tools/verify_artifact.py`, 12 Python regression tests, and CI artifact gate.
- Replace stale documentation and add the detailed Mijia comparison.
- Rebuild this batch, download and inspect the exact matching artifact, then
  publish a clearly labeled prerelease with checksums and evidence.

## Remaining Validation

- No installation or runtime functional test has been performed.
- Prior USB observation: iPhone8,2 / iOS 15.8.8, already has Mijia 5.5,
  TrollStore, and its store. Do not replace this environment without an
  explicit device-testing decision.
- Hiding is user-space filtering, not kernel removal or universal bypass.
- No new exploit support was implemented.
- Legacy Mijia rule formats are not automatically imported.
- Keep unknown device behavior unknown. A successful archive inspection
  must never be described as a successful jailbreak or hiding test.
