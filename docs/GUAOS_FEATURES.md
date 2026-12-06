# GuaOS Feature Map

Updated 2026-12-07. Implementation evidence is not device-behavior evidence.
See `MIJIA_COMPARISON.md` for the detailed comparison and remaining validation.

## Rules and UI

| Feature | Implementation |
| --- | --- |
| Installed apps, icons, search, toggles, long-press modes | `Application/Dopamine/UI/Settings/DOAppHidePickerViewController.m` |
| Bundle ID validation, deduplication, independent list editor | `Application/Dopamine/UI/Settings/DOGuaOSNoInjectRulesViewController.m` |
| Rule transaction, rollback, app and extension termination | `Application/Dopamine/Jailbreak/DOGuaOSRuleManager.m` |
| Refreshable C/XPC config, app/extension path matching | `BaseBin/systemhook/src/common/guaos_rules.c` |
| Parent-side spawn/exec no-injection decision | `BaseBin/systemhook/src/common/common.c` |
| Hide hooks and explicit tweak suppression | `BaseBin/systemhook/src/main.c` |

User files are `/var/mobile/Library/Preferences/.GuaOSAppHideRules.plist`
and `.GuaOSInjectionRules.plist`. Runtime config is
`/var/jb/basebin/config.plist`, with keys `AppHideEnvironment`,
`AppHideNoInject`, and `HiddenPaths`. Existing config keys are retained.

The runtime config is the final commit point. Failed writes restore earlier
preference writes and the UI reports the error. Successful edits terminate
affected apps and extensions; this does not automatically reopen them.
Removed targets are included. Rules selected before jailbreak are published
before launchd injection. Existing Mijia rule files are not imported.

Runtime configuration paths are resolved from the current root for each
transaction, not cached when the manager is created. Nil and empty roots
fall back to `/var/jb`; retrieving a root string does not convert an empty
NSString into a filesystem path. A transaction refuses to write if an
original cannot be read for rollback. Only a definite file-not-found result
is treated as absence.

## Hiding

`hide_hooks.c` implements file metadata, access including `faccessat`,
opening, path resolution, directory enumeration, environment variables,
process queries, mount queries, and dynamic-image name filtering.
`guaos_path.h` normalizes relative components and enforces prefix boundaries;
dirfd-aware calls resolve the parent without invoking hooked path APIs.

`guaos_objc_hooks.m` implements URL scheme checks, installed-app enumeration,
`NSProcessInfo.environment`, and selected `NSFileManager` queries.
Hooks are enabled only for environment-hidden apps and matching extensions.
That mode retains systemhook but disables third-party tweak loading.
No-injection mode excludes systemhook in the parent spawn/exec decision,
so it does not promise the user-space hiding provided by environment mode.

These are user-space filters, not a complete kernel hiding implementation
or a guarantee against all jailbreak checks.

## Diagnostics and Maintenance

`DOJailbreaker.m` logs rule publication, child spawn/wait/exit, and boomerang:
jbctl wait 20 seconds, opainject wait 30 seconds, handshake wait 40 seconds.
It kills and reaps timed-out child processes and destroys/joins the
boomerang receiver on every return path.

`DOEnvironmentManager.m` and `DOMainViewController.m` expose icon refresh
with progress, TrollStore `refresh-all`, and `jbctl rebuild_icon_cache`
fallback. `DOUIManager.m` disables automatic upstream app/environment
updates to avoid replacing the branded fork with official payloads.

`guaos_apt.m`, called from app/bootstrap maintenance and also exposed through
`jbctl internal guaos_repair_apt`, repairs
legacy essential dependencies and store `Provides` aliases only when the
branded store is installed. It holds dpkg frontend and database record locks,
skips pending update journals, saves `status.guaos.bak`, preserves status
ownership/mode, fsyncs, atomically renames, and invalidates APT binary caches.
Bootstrap/install maintenance calls are in `DOBootstrapper.m`.

## Product Identities

| Component | Actual identity |
| --- | --- |
| Main app | Display name Honor in Chinese; `Honor.app/Honor`; `com.guapioss.Honor` |
| Store | Honor Store in Chinese; `GuaOS.app/GuaOS`; `com.guapioss.GuaOSStore` |
| Store deb | `com.guapioss.guaos`, versioned `org.coolstar.sileo` alias |
| libroot | `libroot-guaos`, versioned `libroot-dopamine` alias |
| libkrw provider | `libkrw0-guaos`, versioned `libkrw0-dopamine` alias |
| Basebin link | `guaos-basebin-link`, versioned `dopamine-basebin-link` alias |
| Daemon labels | `com.guapioss.Honor.startup` and `com.guapioss.Honor.idownloadd` |
| New root prefix | `guappp-`; old `dopamine-` discovery retained |

`prepare_store.py` verifies the pinned vendor checksum and expected Swift
instruction literals, transforms bundle/package metadata, updates icons and
localizations, and signs executables inside-out with strict deep verification.
The root helper keeps its original entitlements, root owner, setuid mode, and
parent authentication check, with the expected executable adapted to
`/Applications/GuaOS.app/GuaOS`.
Swift module names, compiled storyboard identifiers, BGTask IDs, and the
SILEO helper protocol remain unchanged ABI contracts.

## Tests and Packaging

- `tests/run_macos_tests.sh`: app/extension rules, refresh, damaged/deleted
  configs, concurrent readers, normalization, APT parsing/idempotence,
  dpkg lock contention, pending journals, and backup. It also runs the
  production C/Objective-C hiding wrappers in selected and unselected modes.
- `tests/test_guaos_hide_hooks.m`: 21 registration requests, real temporary
  file and dirfd APIs, variadic open mode, symlink targets including truncated
  readlink buffers, directory/environment filtering, and controlled
  process/mount/image responses. Hidden `proc_pidpath` results clear the
  buffer and return zero. Symbol registration is stubbed, not interposed.
- `tests/test_guaos_objc_hooks.m`: a real method replacement, controlled
  application enumeration and environment responses, real Foundation file
  APIs, relative paths, and filter-set ownership across autorelease pools.
  Zombie diagnostics are enabled. Systemhook uses manual reference counting;
  its static sets own their storage, and returned environment dictionaries
  follow autoreleased return conventions.
- `tests/test_guaos_rule_manager.m`: the production manager with real
  temporary-file transactions, changing/nil/empty roots, unrelated runtime
  keys, mode/list updates, and affected-identifier recording. For a non-root
  test process it also checks failures at the second/final write, unreadable
  originals, rollback of previously absent files, and no termination after
  a failed edit. Privilege blocks and process termination use test doubles;
  UIKit declarations and a renamed workspace class isolate host dependencies.
- `tests/test_verify_artifact.py`: valid and damaged code pages, special
  slots, universal binaries, malformed hashes, resource seals, and the
  checksum-pinned helper path contract (14 cases).
- `tools/verify_artifact.py`: source SHA binding, TIPA integrity, main/nested/
  runtime signatures, resource seals, store IDs/icons/privileges, support
  package identities, and required runtime files.
- CI does not upload an artifact until compilation and archive checks pass.

These macOS tests exercise wrapper behavior, not iOS symbol rebinding,
private-class availability, launchd injection, or target-app detection.
See `DEVICE_VALIDATION.md` for the current non-replacement device observations.

No activation, binding, renewal, build-expiry, or clock-rollback gate was added.
Upstream exploit selection and supported-device logic are retained.
