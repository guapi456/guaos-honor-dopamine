#include "guaos_rules.h"
#include "guaos_path.h"
#include <xpc/xpc.h>
#include <xpc_private.h>
#ifdef GUAOS_RULES_TEST
extern const char *guaos_test_config_path(void);
extern int guaos_test_proc_path(int pid, void *buffer, unsigned size);
#define JBROOT_PATH(path) guaos_test_config_path()
#define proc_pidpath guaos_test_proc_path
#define PROC_PIDPATHINFO_MAXSIZE 4096
#else
#include <libjailbreak/jbroot.h>
#include <libproc.h>
#include <sys/proc_info.h>
#endif
#include <pthread.h>
#include <sys/stat.h>
#include <sys/mman.h>
#include <fcntl.h>
#include <unistd.h>
#include <string.h>
#include <limits.h>

static pthread_mutex_t configLock = PTHREAD_MUTEX_INITIALIZER;
static xpc_object_t runtimeConfig;
static struct stat configIdentity;
static __thread bool readingRules;
static pthread_once_t processOnce = PTHREAD_ONCE_INIT;
static char processBundleIdentifier[256];
static bool processHidesEnvironment;

static xpc_object_t read_plist(const char *path)
{
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return NULL;
    struct stat st;
    xpc_object_t result = NULL;
    if (fstat(fd, &st) == 0 && st.st_size > 0 && st.st_size <= 16 * 1024 * 1024) {
        void *bytes = mmap(NULL, (size_t)st.st_size, PROT_READ, MAP_PRIVATE, fd, 0);
        if (bytes != MAP_FAILED) {
            result = xpc_create_from_plist(bytes, (size_t)st.st_size);
            munmap(bytes, (size_t)st.st_size);
        }
    }
    close(fd);
    if (result && xpc_get_type(result) != XPC_TYPE_DICTIONARY) {
        xpc_release(result);
        result = NULL;
    }
    return result;
}

// All callers hold configLock. A failed/incomplete replacement keeps the last
// valid snapshot, while unlinking the file clears the snapshot.
static void refresh_config_locked(void)
{
    const char *path = JBROOT_PATH("/basebin/config.plist");
    struct stat st;
    if (!path || stat(path, &st) != 0) {
        if (runtimeConfig) xpc_release(runtimeConfig);
        runtimeConfig = NULL;
        memset(&configIdentity, 0, sizeof(configIdentity));
        return;
    }
    if (runtimeConfig && st.st_ino == configIdentity.st_ino &&
        st.st_size == configIdentity.st_size &&
        st.st_mtimespec.tv_sec == configIdentity.st_mtimespec.tv_sec &&
        st.st_mtimespec.tv_nsec == configIdentity.st_mtimespec.tv_nsec) return;
    xpc_object_t next = read_plist(path);
    if (!next) return;
    if (runtimeConfig) xpc_release(runtimeConfig);
    runtimeConfig = next;
    configIdentity = st;
}

static bool array_contains_locked(const char *key, const char *identifier)
{
    if (!runtimeConfig || !identifier) return false;
    xpc_object_t array = xpc_dictionary_get_value(runtimeConfig, key);
    if (!array || xpc_get_type(array) != XPC_TYPE_ARRAY) return false;
    for (size_t i = 0; i < xpc_array_get_count(array); i++) {
        xpc_object_t value = xpc_array_get_value(array, i);
        if (xpc_get_type(value) == XPC_TYPE_STRING &&
            !strcmp(xpc_string_get_string_ptr(value), identifier)) return true;
    }
    return false;
}

static bool bundle_identifier_for_path(const char *path, char *output, size_t size, bool parentApp)
{
    const char *end = strstr(path, ".app/");
    size_t suffix = 4;
    if (!parentApp) {
        const char *extension = strstr(path, ".appex/");
        if (extension) {
            end = extension;
            suffix = 6;
        }
    }
    if (!end) return false;
    size_t length = (size_t)(end - path) + suffix;
    char infoPath[PATH_MAX];
    if (length + sizeof("/Info.plist") > sizeof(infoPath)) return false;
    memcpy(infoPath, path, length);
    strlcpy(infoPath + length, "/Info.plist", sizeof(infoPath) - length);
    xpc_object_t info = read_plist(infoPath);
    if (!info) return false;
    const char *identifier = xpc_dictionary_get_string(info, "CFBundleIdentifier");
    bool found = identifier && *identifier && strlcpy(output, identifier, size) < size;
    xpc_release(info);
    return found;
}

static void initialize_process_rules(void)
{
    readingRules = true;
    char path[PROC_PIDPATHINFO_MAXSIZE] = {0};
    if (proc_pidpath(getpid(), path, sizeof(path)) > 0 &&
        bundle_identifier_for_path(path, processBundleIdentifier, sizeof(processBundleIdentifier), false)) {
        char parentIdentifier[256] = {0};
        bundle_identifier_for_path(path, parentIdentifier, sizeof(parentIdentifier), true);
        pthread_mutex_lock(&configLock);
        refresh_config_locked();
        processHidesEnvironment =
            array_contains_locked("AppHideEnvironment", processBundleIdentifier) ||
            array_contains_locked("AppHideEnvironment", parentIdentifier);
        pthread_mutex_unlock(&configLock);
    }
    readingRules = false;
}

const char *guaos_rules_current_bundle_identifier(void)
{
    if (readingRules) return NULL;
    pthread_once(&processOnce, initialize_process_rules);
    return processBundleIdentifier[0] ? processBundleIdentifier : NULL;
}

bool guaos_rules_should_hide_environment(void)
{
    if (readingRules) return false;
    pthread_once(&processOnce, initialize_process_rules);
    return processHidesEnvironment;
}

bool guaos_rules_noinject_for_path(const char *path)
{
    if (!path || readingRules) return false;
    readingRules = true;
    char identifier[256] = {0}, parentIdentifier[256] = {0};
    bool found = bundle_identifier_for_path(path, identifier, sizeof(identifier), false);
    if (found) bundle_identifier_for_path(path, parentIdentifier, sizeof(parentIdentifier), true);
    bool result = false;
    if (found) {
        pthread_mutex_lock(&configLock);
        refresh_config_locked();
        result = array_contains_locked("AppHideNoInject", identifier) ||
            array_contains_locked("AppHideNoInject", parentIdentifier);
        pthread_mutex_unlock(&configLock);
    }
    readingRules = false;
    return result;
}

static bool path_has_prefix(const char *path, const char *prefix)
{
    size_t length = strlen(prefix);
    return length && !strncmp(path, prefix, length) && (!path[length] || path[length] == '/');
}

bool guaos_rules_path_hidden(const char *path)
{
    if (!path || !*path || readingRules) return false;
    char normalized[PATH_MAX];
    if (!guaos_normalize_path(path, normalized, sizeof(normalized))) return false;
    path = normalized;
    // Treat /private/var and /var consistently without resolving symlinks through
    // APIs that are themselves hooked.
    if (!strncmp(path, "/private/var/", 13) || !strcmp(path, "/private/var")) path += 8;
    static const char *defaults[] = {
        "/var/jb", "/usr/lib/systemhook.dylib", "/usr/lib/TweakLoader.dylib",
        "/usr/bin/jbctl", "/usr/bin/opainject",
        "/var/mobile/Library/Preferences/.GuaOSAppHideRules.plist",
        "/var/mobile/Library/Preferences/.GuaOSInjectionRules.plist",
    };
    for (size_t i = 0; i < sizeof(defaults) / sizeof(defaults[0]); i++) {
        if (path_has_prefix(path, defaults[i])) return true;
    }
    bool result = false;
    pthread_mutex_lock(&configLock);
    xpc_object_t paths = runtimeConfig ? xpc_dictionary_get_value(runtimeConfig, "HiddenPaths") : NULL;
    if (paths && xpc_get_type(paths) == XPC_TYPE_ARRAY) {
        for (size_t i = 0; i < xpc_array_get_count(paths); i++) {
            xpc_object_t entry = xpc_array_get_value(paths, i);
            if (xpc_get_type(entry) != XPC_TYPE_STRING) continue;
            char normalizedPrefix[PATH_MAX];
            if (!guaos_normalize_path(xpc_string_get_string_ptr(entry), normalizedPrefix, sizeof(normalizedPrefix))) continue;
            const char *prefix = normalizedPrefix;
            if (!strncmp(prefix, "/private/var/", 13)) prefix += 8;
            if (path_has_prefix(path, prefix)) {
                result = true;
                break;
            }
        }
    }
    pthread_mutex_unlock(&configLock);
    return result;
}
