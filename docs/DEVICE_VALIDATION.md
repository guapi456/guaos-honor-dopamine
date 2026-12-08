# Device Validation

Observed on 2026-12-06, Asia/Shanghai. This is not a jailbreak success report.

## Device And Access

- USB device: iPhone8,2, iOS 15.8.8, build 19H422.
- Developer Disk Image mounted at 23:01:17 local time.
- DVT process enumeration, directory listing, app launch, screenshots, and
  accessibility inspection worked after mounting.
- Existing TrollStore launched with `--no-kill-existing`, retaining PID 317.
  Its Settings UI and installed ldid were visible in a screenshot.
- Frida application enumeration worked, but attachment to TrollStore failed
  with `unable to attach to the specified process`.

## Current Environment Evidence

- The newer Frida enumeration reported 137 apps; a subsequent
  installation-proxy enumeration reported 138. These are different services,
  not proof that an app was installed between observations.
- TrollStore was visible. Honor and the earlier Mijia/store identities were
  not present in these newer enumeration results.
- Earlier notes reported Mijia 5.5 and its store. Do not repeat that as a
  current installation result or infer that their files have been removed.
- A DVT listing of the active preboot directory found a `zhifukkk-` root.
  A `/var/jb` listing failed. Neither result establishes whether an existing
  jailbreak is currently active, complete, or healthy.
- No WebDriverAgent/XCTest-runner identity matched the filtered app listing.

## Non-Replacement Verification Attempts

- Repeated screenshots confirmed that an app launch can wake/display
  TrollStore after an initially black screenshot.
- Accessibility inspection read its settings. URL Scheme Enabled was off,
  and install confirmation was set to Always.
- A press request on the non-destructive Advanced navigation item did not
  produce confirmed navigation in the following screenshot. API completion
  must not be called a successful UI tap.
- A follow-up at 23:42 used the corrected serialized-element envelope and
  waited for the launched app before focusing the target. Its inspected
  screenshot still showed Settings rather than the Advanced screen.
- A DVT `isPidDebuggable:` query was rejected as an unrecognized selector by
  this iOS service. The debug state could not be determined through it.
- A harmless DVT path-launch probe for `/usr/bin/true` with no bundle ID was
  rejected by `com.apple.dt.deviceprocesscontrolservice`, code 2. It did not
  establish an arbitrary CLI/helper execution route.
- No package was pushed to the device, no Honor installation was attempted,
  and no jailbreak, bootstrap, root removal, persistence-helper installation,
  registration refresh, or environment replacement was performed.
- No TrollStore security setting was changed.

## Remaining Acceptance

The next installation path needs a working TrollStore UI/file-opening route
or a manual side-by-side installation of the exact verified Honor TIPA.
Installing the app and validating its UI are distinct from pressing Jailbreak.
The latter still requires an explicit decision about the existing environment.
`MANUAL_ACCEPTANCE.md` pins the current RC3 and documents TrollStore's
in-app Apps / `+` / Install from URL route, checked against its 2.1.1 source.
That route does not require changing the URL Scheme setting.

Follow-up on 2026-12-07 around 00:41 UTC+8: a fresh installation-proxy
enumeration still returned 138 apps, with TrollStore 2.1.1 present and
`com.guapioss.Honor` absent. No Honor installation, jailbreak, or environment
replacement was performed. `GOAL_AUDIT.md` preserves the unmet requirements
and the manual-installation dependency.

After installation, verify launch, displayed brand, settings, installed-app
icons/search, rule editing/rollback, and persistence before attempting any
runtime environment changes. Actual hiding/no-injection, bootstrapping,
store package operations, timeout cleanup, and reboot behavior remain untested.

Local screenshots are in the parent `deliverables` directory:
`device-screen-20261206.png`, `device-trollstore-20261206.png`, and
`device-navigation-probe-20261206.png`, plus the follow-up
`device-advanced-probe-20261206.png`. They were inspected locally and are
not included in the release or committed to this repository.

## Connected Device Changed: 2026-12-08

At 11:51 UTC+8, a fresh direct installation-proxy lookup returned 174 apps
on iPhone10,2 / iOS 16.7.15 / 20H380. Neither Honor nor TrollStore was found.
A separate usbmux enumeration found this as the only connected device,
over USB; the original iPhone8,2 acceptance device was absent.

The initial CLI JSON parse failed in PowerShell and was not used as
evidence. The successful retry used
`create_using_usbmux`, `InstallationProxyService.get_apps`, and
`usbmux.list_devices` directly, without textual JSON round-tripping.

Do not attribute the original device's old preboot root, mounted DDI,
TrollStore settings, or working DVT services to this device. No installation,
launch, settings change, jailbreak, bootstrap, or environment replacement
was attempted in this follow-up. Installation and all functional acceptance
remain pending; restore the original acceptance setup or establish the
intended replacement device and installation route first.
