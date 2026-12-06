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
- GitHub CLI: discover using `Get-ChildItem H:\*\.cache\gh_*\bin\gh.exe`.
- Python: `H:\Tools\python312\python.exe`.
- Use existing gh authentication. Do not put tokens in files or remote URLs.
- Git direct HTTPS failed; per-command
  `-c http.proxy=http://127.0.0.1:10808` used the configured Windows proxy.
- Do not confuse earlier binary-derived deliverables with this source build.

## Implementation Map

- Full feature/source map: `GUAOS_FEATURES.md`.
- Detailed Mijia comparison and acceptance checklist: `MIJIA_COMPARISON.md`.
- Device observations and non-replacement constraints: `DEVICE_VALIDATION.md`.
- Implemented: transactional App/extension rules, C/XPC refreshable runtime
  config, hide/no-injection decisions, diagnostics/timeouts, icon refresh,
  branded and signed store/support packages, locked/atomic APT repair.
- New roots use `guappp-`; existing `dopamine-` discovery remains.
- Store helper parent authentication is preserved and adapted to GuaOS.
- Tweak loading in hiding mode and automatic official replacement prompts
  are disabled. No new exploit support or Mijia-rule import was added.

## Current Delivery

- RC2 source: `d4e3d51b225412b4fc8f6b6f534c3beaf9d17ebe`.
- Successful CI: `47665326749`, upload completed 2026-12-06 15:26:22 UTC.
- Four native suites/eight invocations, 14 Python cases, compilation,
  archive verification, and upload passed. Downloaded artifact independently
  rechecked; structured local/CI reports are exactly equal.
- File: `../deliverables/Honor-GuaOS-d4e3d51/Honor.tipa`, 54,264,170 bytes.
- SHA-256: `ef2cbe8aa14204a1a5d186d98dfd22565c6fde1c0739cd2e0daf2cfaaf22d964`.
- RC2 release tag: `honor-guaos-3.0.13-rc2-20261206`; prerelease only.
- Checks: 94 outer/286 store resources, 14 nested and 22 runtime executables,
  signatures, source binding, package IDs/icons, helper ownership/setuid.
- RC1 (`ab21c0a`, run `47660352693`) remains historical evidence. The initial
  `6bf87e4` package is superseded and rejected by the current helper verifier.
- Documentation-only commits do not change the delivered binary source SHA.

## Remaining Validation

- No installation or runtime functional test has been performed.
- USB device: iPhone8,2 / iOS 15.8.8 / 19H422. Newer app enumeration finds
  TrollStore, not Honor or Mijia. A DVT preboot listing still finds a
  `zhifukkk-` root. Older app-installation notes are not current evidence.
- DDI is mounted. TrollStore launch without killing its process, screenshots,
  and accessibility inspection worked. Frida attachment failed; UI activation
  is not confirmed. TrollStore URL installs are disabled. No installation,
  jailbreak, persistence helper, settings change, or replacement occurred.
- Read `DEVICE_VALIDATION.md` before device work. Do not replace the existing
  environment without an explicit decision.
- Hiding is user-space filtering, not kernel removal or universal bypass.
- No new exploit support was implemented.
- Legacy Mijia rule formats are not automatically imported.
- Keep unknown device behavior unknown. A successful archive inspection
  must never be described as a successful jailbreak or hiding test.

## Changes Since RC1

- Production fixes: resolved realpath and symlink-target checks, truncated
  readlink handling, proc_pidpath failure ABI/cleared buffer, Foundation
  relative paths, and retained static filter sets under manual reference
  counting. Environment dictionary returns no longer leak a mutable copy.
- Native C/Objective-C test suites run selected/unselected modes against
  production wrappers. C registration is stubbed; process/mount/image and
  app-enumeration responses are controlled. Real files/Foundation APIs and
  one method replacement are exercised. Zombie diagnostics cover static-set
  lifetime. These are not iOS interposition or target-app success tests.
- Next: establish a working TrollStore installation/UI path or request a
  manual side-by-side install of the exact RC2. Do not execute Jailbreak or
  replace the old root without an explicit decision. Continue real-device
  acceptance; archive success is not product equivalence.
