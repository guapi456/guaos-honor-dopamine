#!/bin/bash
set -euo pipefail

for version in 1800 1900; do
    output="bootstrap_${version}.tar.zst"
    curl --fail --location --retry 4 --connect-timeout 30 \
        "https://apt.procurs.us/bootstraps/${version}/bootstrap-iphoneos-arm64.tar.zst" \
        --output "${output}.partial"
    tar -tf "${output}.partial" >/dev/null
    mv "${output}.partial" "$output"
done
