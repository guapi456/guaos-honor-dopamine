#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
output="$(mktemp -d)"
trap 'rm -rf "$output"' EXIT
clang -Wall -Wextra -Werror -Wno-unused-parameter -DGUAOS_RULES_TEST \
    -IBaseBin/_external/include tests/test_guaos_rules.m \
    BaseBin/systemhook/src/common/guaos_rules.c -framework Foundation \
    -o "$output/test_guaos_rules"
"$output/test_guaos_rules"
"$output/test_guaos_rules" extension
"$output/test_guaos_rules" disabled
clang -Wall -Wextra -Werror -Wno-unused-parameter -DGUAOS_RULES_TEST \
    -IBaseBin/_external/include -IBaseBin/_external/modules/litehook/src \
    tests/test_guaos_hide_hooks.m BaseBin/systemhook/src/common/guaos_rules.c \
    -framework Foundation -o "$output/test_guaos_hide_hooks"
"$output/test_guaos_hide_hooks"
"$output/test_guaos_hide_hooks" disabled
clang -Wall -Wextra -Werror -Wno-unused-parameter -DGUAOS_RULES_TEST \
    -isystem BaseBin/_external/include tests/test_guaos_objc_hooks.m \
    BaseBin/systemhook/src/common/guaos_rules.c -framework Foundation \
    -o "$output/test_guaos_objc_hooks"
NSZombieEnabled=YES "$output/test_guaos_objc_hooks"
NSZombieEnabled=YES "$output/test_guaos_objc_hooks" disabled
clang -fobjc-arc -Wall -Wextra -Werror -Wno-unused-parameter \
    -Itests/support -isystem BaseBin/_external/include \
    tests/test_guaos_rule_manager.m -framework Foundation \
    -o "$output/test_guaos_rule_manager"
"$output/test_guaos_rule_manager"
clang -fobjc-arc -Wall -Wextra -Werror tests/test_guaos_apt.m \
    BaseBin/libjailbreak/src/guaos_apt.m -framework Foundation \
    -o "$output/test_guaos_apt"
"$output/test_guaos_apt"
