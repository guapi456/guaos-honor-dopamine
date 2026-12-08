# Honor / GuaOS Continuation

Updated: 2026-12-08 (host local date, Asia/Shanghai).
Previous task: 01a24b72-6305-70d1-b70c-b695e8cde08e.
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
- Official tag 3.0.13: `5b1d2c1c3bf54dd8e3641d29c60cd3a0c13cde88`.
  Exact tree/submodule evidence: `UPSTREAM_PROVENANCE.md`.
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
- Exact side-by-side installation and pending acceptance: `MANUAL_ACCEPTANCE.md`.
- Goal evidence/gaps and repeated installation dependency: `GOAL_AUDIT.md`.
- Implemented: transactional App/extension rules, C/XPC refreshable runtime
  config, hide/no-injection decisions, diagnostics/timeouts, icon refresh,
  branded and signed store/support packages, locked/atomic APT repair.
- New roots use `guappp-`; existing `dopamine-` discovery remains.
- Store helper parent authentication is preserved and adapted to GuaOS.
- Tweak loading in hiding mode and automatic official replacement prompts
  are disabled. No new exploit support or Mijia-rule import was added.

## Current Delivery

- RC3 source: `07473a907eaf3ab23d92364c63919c17751e63bf`.
- Successful CI: `47670919707`, upload completed 2026-12-06 16:20:50 UTC.
- Five native suites/nine invocations, 14 Python cases, compilation,
  archive verification, and upload passed. Downloaded artifact independently
  rechecked; structured local/CI reports are exactly equal.
- File: `../deliverables/Honor-GuaOS-07473a9/Honor.tipa`, 54,264,187 bytes.
- SHA-256: `84ab17deb84042b4d3ebedd24c09f987bd052fbe3960a65647308780444e46fd`.
- RC3 release tag: `honor-guaos-3.0.13-rc3-20261207`; prerelease only.
- Checks: 94 outer/286 store resources, 14 nested and 22 runtime executables,
  signatures, source binding, package IDs/icons, helper ownership/setuid.
- RC1 (`ab21c0a`) and RC2 (`d4e3d51`) remain historical evidence. The initial
  `6bf87e4` package is superseded and rejected by the current helper verifier.
- Documentation-only commits do not change the delivered binary source SHA.

## Remaining Validation

- No installation or runtime functional test has been performed.
- Original acceptance device: iPhone8,2 / iOS 15.8.8 / 19H422. Its latest
  recorded enumeration found TrollStore, not Honor or Mijia. A DVT preboot
  listing found a `zhifukkk-` root. This device is no longer connected.
- On that original device, DDI mounting, TrollStore launch without killing
  its process, screenshots, and accessibility inspection worked. Frida
  attachment failed; UI activation was not confirmed. Its separate URL
  Scheme setting was off; the in-app URL-install command does not require it.
- Fresh 2026-12-08 11:51 UTC+8 structured checks found only one connected
  device: iPhone10,2 / iOS 16.7.15 / 20H380, over USB. Its installation-proxy
  lookup returned 174 apps, with neither Honor nor TrollStore present.
  The old root/DDI/access observations must not be transferred to this device.
- No installation, jailbreak, persistence-helper change, settings change,
  or environment replacement occurred on either device in this continuation.
- Read `DEVICE_VALIDATION.md` before device work. Do not replace the existing
  environment without an explicit decision.
- Hiding is user-space filtering, not kernel removal or universal bypass.
- No new exploit support was implemented.
- Legacy Mijia rule formats are not automatically imported.
- Keep unknown device behavior unknown. A successful archive inspection
  must never be described as a successful jailbreak or hiding test.

## Changes Since RC1

- RC3 resolves runtime paths against the current root on every transaction,
  handles nil/empty root strings without a Foundation path exception, and
  refuses unreadable rollback snapshots. The new production-manager suite
  verifies real file transactions, mode/list edits, preserved config keys,
  second/final-write denial, unreadable originals, absent-file rollback,
  memory rollback, and no termination request on failure. Permission cases
  executed, not skipped. Root/unsandbox blocks and termination are test doubles.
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
  manual side-by-side install of the exact RC3. Do not execute Jailbreak or
  replace the old root without an explicit decision. Continue real-device
  acceptance; archive success is not product equivalence.
- Manual route confirmed from TrollStore 2.1.1 source: Apps / `+` /
  Install from URL (does not need URL Scheme enabled). No successful remote
  tap or installation is established. The next external dependency is
  manual installation and opening Honor without pressing Jailbreak.
- 2026-12-07 00:41 UTC+8 audit: current app enumeration still lacks Honor.
  RC3, CI, remote assets, and a fresh full archive check passed. The same
  installation dependency has persisted across three consecutive goal turns.
  Treat completion as unproven and pause for manual install/open or a working
  control route; do not retry equivalent failed UI requests or replace the root.
- 2026-12-08 continuation: worktree was clean, and local/remote branch plus
  remote main were all `588974fde6bc40d810665333f1529034e62ad5ab` before this
  documentation update. The connected device has changed as recorded above;
  the original acceptance device is absent. No new installation/control
  route or functional evidence exists. The previously audited installation
  dependency remains blocked, not complete. Reconnect the original device
  and install/open exact RC3, or establish the intended replacement test
  device and a working installation route. Runtime environment changes still
  require a separate explicit decision. Do not rebuild an unchanged candidate.
