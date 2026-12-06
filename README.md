# Honor / GuaOS

Honor is a branded fork of the official Dopamine 3.0.13 source. Device and
system compatibility remains dependent on the upstream exploit support;
this fork does not implement a new exploit or broaden that support.

## Added features

- Per-app environment hiding with search, a switch, and long-press mode selection.
- Bundle ID no-injection rules with validation and deduplication.
- GuaOS systemhook filtering for jailbreak files, directories, dynamic libraries, environment variables, process queries, mount information, URL schemes, and installed-app enumeration.
- Launchd and opainject diagnostics with bounded jbctl, opainject, and boomerang waits.
- TrollStore `refresh-all` icon refresh with `jbctl rebuild_icon_cache` fallback.
- Internally rebranded GuaOS store with sealed resources and preserved helper privileges.
- Locked APT/dpkg maintenance, atomic status replacement, backups, and legacy dependency aliases.
- Honor app identity: `com.guapioss.Honor`.
- GuaOS package-manager branding with the legacy `org.coolstar.SileoStore` preference key accepted on read.
- No activation, binding, subscription, build-expiry, or clock-rollback gate.

## Verification Status

The current RC2 source build passed on macOS in
[run 47665326749](https://github.com/guapi456/guaos-honor-dopamine/actions/runs/47665326749)
at commit `d4e3d51b225412b4fc8f6b6f534c3beaf9d17ebe`.
Four native suites (eight invocations) covering rules, C/Objective-C
wrappers, and APT maintenance, plus all 14 Python regressions, passed.
CI and local archive reports match: 94 outer resources, 286 store resources,
14 nested executables, 22 runtime binaries, package identities, permissions,
and the store helper's authenticated parent path were checked.

`Honor.tipa`: 54,264,170 bytes; SHA-256
`ef2cbe8aa14204a1a5d186d98dfd22565c6fde1c0739cd2e0daf2cfaaf22d964`.
The candidate and reports are attached to
[RC2](https://github.com/guapi456/guaos-honor-dopamine/releases/tag/honor-guaos-3.0.13-rc2-20261206).
RC2 fixes resolved symlink/relative paths, proc_pidpath failure behavior, and
Objective-C filter-set ownership across autorelease pools.
RC1 remains historical candidate evidence.
The earlier `6bf87e4` build is superseded: its store helper still expected the
Sileo executable path. That check is adapted, not removed, in the current RC.

This is not evidence of successful installation, jailbreak, or hiding on a
device. Real-device installation and behavior remain unverified. Earlier
Mijia-binary-derived artifacts are not builds of this source.
The newer native tests exercise production wrappers on macOS with some
controlled responses; they do not prove iOS interposition or target-app hiding.

See [the feature map](docs/GUAOS_FEATURES.md),
[the detailed Mijia comparison](docs/MIJIA_COMPARISON.md), and
[the continuation record](docs/CONTINUATION.md).
[Device observations](docs/DEVICE_VALIDATION.md) record the existing old
preboot root and the non-replacement installation constraints.

## Build

Build on macOS with Xcode, Procursus tools, Theos, and recursive submodules:

```bash
git submodule update --init --recursive
python3 -m pip install Pillow==13.0.0
bash tests/run_macos_tests.sh
python3 -m unittest discover -s tests -p 'test_*.py' -v
(cd Application/Dopamine/Resources && bash ./download_bootstraps.sh)
make
python3 tools/verify_artifact.py Application/Honor.tipa --report Application/Honor-verification.json
```

GitHub Actions installs the build toolchain and performs all verification.
The signed artifact is `Application/Honor.tipa`. BaseBin standalone output is
`Standalone/Honor-GuaOS.tar`.

## Package identity note

The store's actual dpkg identity is `com.guapioss.guaos`, application directory
is `GuaOS.app`, executable is `GuaOS`, and bundle ID is
`com.guapioss.GuaOSStore`. It provides the versioned `org.coolstar.sileo`
alias, conflicts with and replaces that upstream package. Compiled Swift
module names, storyboard names, background-task IDs, and the SILEO helper
protocol remain ABI contracts, not user-facing product names.

The source Sileo 2.5.1 deb is checksum-pinned in `Vendor/`; `prepare_store.py`
performs checked transformations and inside-out ad-hoc signing on macOS.
Upstream license and attribution resources remain included.

## License

See the upstream and component license files under `Application/Dopamine/Resources`.
