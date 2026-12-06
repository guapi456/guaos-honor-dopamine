# Upstream Provenance

Checked on 2026-12-07, Asia/Shanghai, against GitHub's official repository
`opa334/Dopamine`. This is a source-tree comparison, not a runtime result.

## Fixed Baseline

- Official tag: `3.0.13`.
- Tag target commit: `5b1d2c1c3bf54dd8e3641d29c60cd3a0c13cde88`.
- Official recursive tree contained 690 blob/gitlink entries and was not
  truncated.
- Local initial import: `fcff4664827b02f74ed38a008190881ee7c73dd3`.
- Checked candidate source: `07473a907eaf3ab23d92364c63919c17751e63bf`.

| Revision | Identical blob/gitlink IDs | Changed IDs at existing paths | Missing official paths | Added paths |
| --- | ---: | ---: | ---: | ---: |
| Initial import | 656 | 24 | 10 | 13 |
| Checked candidate | 651 | 31 | 8 | 37 |

Counts compare object IDs by path, independently of executable mode bits.
They include documentation/assets and must not be interpreted as numbers of
features, lines of code, or semantic changes.

## Exploits And Submodules

All 135 official tracked entries under `Application/Dopamine/Exploits/`
have the same blob IDs in the candidate. One data asset,
`weightBufs/exploit/model_tmp.hwx`, has a different Git executable-mode bit.
Identical source bytes do not prove identical compiled behavior or a device
success rate.

All four official submodule commits match the candidate:

| Path | Pinned Commit |
| --- | --- |
| `BaseBin/ChOma` | `7dccded6bc17081c08f5f5cdbd7a4b051543a825` |
| `BaseBin/XPF` | `9e12b8faa7444f6fe7f699aec6b6c96d151455d3` |
| `BaseBin/_external/modules/litehook` | `4f062946a964575694878130acecb7c990baba38` |
| `BaseBin/opainject` | `0068566501f3ddd04830f1ef0f1b74a8d1512281` |

There are 13 same-object/different-mode entries overall: the data asset,
seven Preferences headers, and five scripts/tools. CI explicitly invokes
bootstrap/test scripts with bash and makes `BaseBin/tar` executable.

The eight missing official paths in this candidate are two workspace-check
files, the idownloadd SwiftPM resolution file, the original Sileo deb and
two Sileo image-set files, and two original-brand launch-daemon filenames.
The store resources and daemon names have branded replacements. Missing
workspace metadata is not an added jailbreak capability.

## Recheck

Use the fixed tag target rather than the moving `3.x` branch:

```bash
gh api repos/opa334/Dopamine/git/ref/tags/3.0.13
gh api 'repos/opa334/Dopamine/git/trees/5b1d2c1c3bf54dd8e3641d29c60cd3a0c13cde88?recursive=1'
git ls-tree -rz 07473a907eaf3ab23d92364c63919c17751e63bf
```

Compare the API blob/gitlink paths and object IDs with the NUL-delimited
local tree, then compare mode bits separately. Later documentation commits
will change whole-tree counts; the released package's embedded source SHA
selects the relevant revision. This document does not claim new exploit
support, kernel-level hiding, or real-device equivalence.
