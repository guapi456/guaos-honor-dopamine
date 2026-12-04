# GuaOS Feature Map

This document maps the Honor/GuaOS behavior to the implementation files.

## App hide and no-injection rules

| Feature | Implementation |
| --- | --- |
| Installed-app discovery and search | `Application/Dopamine/Jailbreak/DOGuaOSRuleManager.m`, `Application/Dopamine/UI/Settings/DOAppHidePickerViewController.m` |
| Hide-environment switch | `DOGuaOSAppHideModeEnvironment` |
| Long-press mode menu | `DOAppHidePickerViewController.m` |
| Bundle ID no-injection editor | `DOGuaOSNoInjectRulesViewController.m` |
| Bundle ID validation and deduplication | `DOGuaOSNoInjectRulesViewController.m` |
| Rule persistence | `/var/mobile/Library/Preferences/.GuaOSAppHideRules.plist` and `.GuaOSInjectionRules.plist` |
| Runtime hand-off | `/var/jb/basebin/config.plist` keys `AppHideEnvironment`, `AppHideNoInject`, and `HiddenPaths` |

Changing a rule persists it immediately and terminates matching processes so the next launch receives the new injection decision.

## systemhook hiding

`BaseBin/systemhook/src/common/hide_hooks.c` covers:

- `stat`, `lstat`, `fstatat`, `access`, `open`, `openat`, `fopen`
- `readlink`, `realpath`, `readdir`
- `getenv` and common jailbreak-related environment keys
- `sysctl`/`sysctlbyname` process tables
- `statfs`, `getfsstat`, and `getmntinfo`
- `dladdr`, `_dyld_get_image_name`
- `proc_listpids`, `proc_pidpath`

`BaseBin/systemhook/src/common/guaos_objc_hooks.m` covers:

- `UIApplication canOpenURL:` for jailbreak URL schemes
- LaunchServices installed-app enumeration
- `NSProcessInfo environment`
- `NSFileManager` path and directory queries

The hooks are only installed for bundle IDs present in `AppHideEnvironment`.

## Launchd diagnostics

`Application/Dopamine/Jailbreak/DOJailbreaker.m` records:

- GuaOS rule persistence failures
- jbctl spawn, wait, exit status, and a 20-second timeout
- opainject return status
- launchdhook boomerang handshake and a 40-second timeout

The daemon files are named:

- `BaseBin/_external/basebin/LaunchDaemons/com.guapioss.Honor.startup.plist`
- `BaseBin/_external/basebin/LaunchDaemons/com.guapioss.Honor.idownloadd.plist`

## TrollStore icon refresh

`DOEnvironmentManager.m` invokes the bundled app's `trollstore refresh-all` action first. A non-zero result falls back to:

```text
jbctl rebuild_icon_cache
```

## GuaOS package and APT compatibility

- The package-manager picker displays `GuaOS` and installs `guaos.deb`.
- Legacy preference key `org.coolstar.SileoStore` migrates to `com.guapioss.GuaOSStore`.
- `DOBootstrapper.m` backs up `dpkg/status` to `status.guaos.bak`.
- Package version checks understand both current and GuaOS alias names.
- Existing upstream package identities are retained inside binary deb metadata so dpkg upgrades and removals remain compatible.
- Local package control files use GuaOS names and add `Provides` aliases (`libroot-guaos`, `libkrw0-guaos`, `guaos-basebin-link`).

## Brand identifiers

- App display name: `Honor`
- App bundle identifier: `com.guapioss.Honor`
- Preference file: `com.guapioss.Honor.plist`
- Package-manager key: `com.guapioss.GuaOSStore`
- LaunchDaemon labels: `com.guapioss.Honor.*`

The source directory remains `Application/Dopamine` to minimize Xcode path churn; product, bundle, package-manager, daemon, and runtime identifiers use Honor/GuaOS names.
