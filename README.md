# Honor / GuaOS

Honor is a branded fork of Dopamine 3.0.13 for iOS 15.0-18.7.1 and supported A12/A13 26.x devices.

## Added features

- Per-app environment hiding with search, a switch, and long-press mode selection.
- Bundle ID no-injection rules with validation and deduplication.
- GuaOS systemhook filtering for jailbreak files, directories, dynamic libraries, environment variables, process queries, mount information, URL schemes, and installed-app enumeration.
- Launchd and opainject diagnostics with bounded jbctl and boomerang timeouts.
- TrollStore `refresh-all` icon refresh with `jbctl rebuild_icon_cache` fallback.
- APT/dpkg status backup and legacy Sileo package-key migration.
- Honor app identity: `com.guapioss.Honor`.
- GuaOS package-manager branding with the legacy `org.coolstar.SileoStore` preference key accepted on read.

## Build

Build on macOS with Xcode, Procursus tools, Theos, and the required submodules:

```sh
make
```

The signed artifact is written to `Application/Honor.tipa`. BaseBin standalone output is `Standalone/Honor-GuaOS.tar`.

This Windows checkout is source-only and has not been compiled or tested on a real iOS device. The systemhook and launchd paths require iOS SDK and device validation before release.

## Package identity note

The bundled GuaOS package-manager payload keeps its upstream internal dpkg identity so upgrades and removals remain compatible. The installer, UI, resource name, preference key, and migration layer use GuaOS branding; old Sileo state is read and migrated instead of being silently discarded.

## License

See the upstream and component license files under `Application/Dopamine/Resources`.
