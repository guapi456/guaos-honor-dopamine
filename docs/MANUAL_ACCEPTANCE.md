# Manual Device Acceptance

Status: not executed. Build/archive evidence does not fill these results.
Updated 2026-12-08, Asia/Shanghai (host local date).

## Exact Candidate

- Release: `honor-guaos-3.0.13-rc3-20261207`.
- Source: `07473a907eaf3ab23d92364c63919c17751e63bf`.
- App identity: `com.guapioss.Honor`, display name Honor in Chinese.
- TIPA size: 54,264,187 bytes.
- SHA-256:
  `84ab17deb84042b4d3ebedd24c09f987bd052fbe3960a65647308780444e46fd`.
- Local artifact: parent workspace
  `deliverables/Honor-GuaOS-07473a9/Honor.tipa`.

Direct release asset:

```text
https://github.com/guapi456/guaos-honor-dopamine/releases/download/honor-guaos-3.0.13-rc3-20261207/Honor.tipa
```

## Installation And UI Only

The original iPhone8,2 / iOS 15.8.8 acceptance device contained an old
`zhifukkk-` preboot root. Do not remove or replace it during this phase.
On 2026-12-08, that device was absent; the only connected device was
iPhone10,2 / iOS 16.7.15 with neither Honor nor TrollStore found. The steps
below apply to the original TrollStore-equipped acceptance setup, not an
assumption that TrollStore is available on the replacement device. Restore
that setup or establish the intended test device and installation route.

1. Open the existing TrollStore.
2. Select Apps, then the top-right `+`, then Install from URL. Enter the
   exact asset URL above. Alternatively, use Install IPA File for the same
   verified TIPA already accessible to the device.
3. Inspect the confirmation for the Honor app, then install it side-by-side.
   Stop and record any prompt about replacing a different app.
4. Open Honor and leave it on the main screen. Do not select Jailbreak,
   Remove Jailbreak, Reinstall Package Managers, Refresh Icons, or a
   persistence-helper installation during this initial launch check.
5. Record the displayed version/hash, brand, layout, and any launch error.
   A launch success is not a jailbreak success.
6. Inspect settings and the per-app picker. Record icons, names, bundle IDs,
   sorting, search, switch state, long-press mode options, and navigation.

These menu labels were checked in TrollStore tag `2.1.1`,
`TrollStore/TSAppTableViewController.m`, lines 118-165. Install from URL is an
in-app command; it does not require enabling the separate URL Scheme setting.
No installation step above has been executed by the agent.

Before changing rules, check whether Honor reports a currently jailbroken
environment. Rule changes can publish configuration and terminate selected
apps in a live jailbreak. Use a designated test app and record its original
state; do not select arbitrary apps. UI saving, privilege transitions, and
actual process termination are distinct observations.

## Result Record

| Check | Result | Required Evidence |
| --- | --- | --- |
| Exact TIPA installed side-by-side | Pending | TrollStore result and installed bundle/version |
| Honor launches and stays open | Pending | Screenshot, PID, absence/presence of crash |
| Branding, main/settings layout | Pending | Inspected screenshots |
| App icons/names/search/navigation | Pending | UI observations and selected test identifiers |
| Rule modes, input validation, deduplication | Pending | Recorded inputs, displayed states, saved files |
| Save failure and UI rollback | Pending | Reproducible failure and unchanged state |
| Rule persistence after app restart | Pending | Before/after saved rules and UI |

## Separate Runtime Phase

Do not start this phase without an explicit decision about the existing
environment and its data. Simply continuing a goal is not evidence that the
old root was approved for replacement.

Required device evidence remains:

- Jailbreak/bootstrap completion, restart and re-jailbreak, normal removal.
- Environment mode: confirm systemhook is present, third-party tweak loading
  is suppressed, and file/directory/environment/process/mount/image/URL/app
  queries behave correctly for a designated test app.
- No-injection mode: confirm systemhook and third-party tweaks are absent;
  do not expect the injected user-space filters in this mode.
- Add/change/remove rules, parent-app/extensions, subsequent launches, and
  reboot persistence. Confirm actual process termination separately.
- Store initial install/reinstall, package install/remove, dependency
  resolution, helper authentication and privileges.
- APT repair under real dpkg lock/journal conditions without unintended
  status changes.
- TrollStore refresh success and jbctl fallback.
- Injection failure/timeout logs, child reaping, receiver/thread cleanup.
- Retained upstream settings: global injection, JIT, Jetsam, iDownload,
  mobile password, global hiding, themes, and boot-logo controls.

Each observation needs the exact package/source SHA, device/OS, environment
state, commands or actions, expected/actual result, and evidence location.
Leave unknown results pending. Host tests do not satisfy this phase.
