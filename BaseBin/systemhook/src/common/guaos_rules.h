#ifndef GUAOS_RULES_H
#define GUAOS_RULES_H

#include <stdbool.h>

bool guaos_rules_should_hide_environment(void);
bool guaos_rules_noinject_for_path(const char *path);
bool guaos_rules_path_hidden(const char *path);
const char *guaos_rules_current_bundle_identifier(void);
void guaos_install_hide_hooks(void);
void guaos_install_objc_hide_hooks(void);

#endif
