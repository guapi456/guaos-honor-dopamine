#include "guaos_rules.h"
#include <mach/mach.h>
#include <libproc.h>
#include <dlfcn.h>
#include <dirent.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <errno.h>
#include <limits.h>
#include <unistd.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/proc.h>
#include <sys/proc_info.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <mach-o/dyld.h>
#include <litehook.h>

static int (*orig_stat)(const char *, struct stat *);
static int (*orig_lstat)(const char *, struct stat *);
static int (*orig_fstatat)(int, const char *, struct stat *, int);
static int (*orig_access)(const char *, int);
static int (*orig_faccessat)(int, const char *, int, int);
static int (*orig_open)(const char *, int, ...);
static int (*orig_openat)(int, const char *, int, ...);
static FILE *(*orig_fopen)(const char *, const char *);
static ssize_t (*orig_readlink)(const char *, char *, size_t);
static char *(*orig_realpath)(const char *, char *);
static struct dirent *(*orig_readdir)(DIR *);
static char *(*orig_getenv_blocked)(const char *);
static int (*orig_sysctl)(int *, u_int, void *, size_t *, void *, size_t);
static int (*orig_sysctlbyname)(const char *, void *, size_t *, void *, size_t);
static int (*orig_statfs)(const char *, struct statfs *);
static int (*orig_getfsstat)(struct statfs *, int, int);
static int (*orig_getmntinfo)(struct statfs **, int);
static int (*orig_dladdr)(const void *, Dl_info *);
static const char *(*orig_dyld_get_image_name)(uint32_t);
static int (*orig_proc_listpids)(uint32_t, uint32_t, void *, int);
static int (*orig_proc_pidpath)(int, void *, uint32_t);

static bool hidden_process_path(const char *path)
{
    if (!path) return false;
    static const char *names[] = {
        "/jbctl", "/opainject", "/launchdhook", "/TweakLoader",
        "/Dopamine.app/", "/Honor.app/",
    };
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
        if (strstr(path, names[i])) return true;
    }
    return guaos_rules_path_hidden(path);
}

static int hidden_errno(void)
{
    errno = ENOENT;
    return -1;
}

static bool should_hide_at(int fd, const char *path)
{
    if (!path || !guaos_rules_should_hide_environment()) return false;
    if (path[0] == '/') return guaos_rules_path_hidden(path);
    char parent[PATH_MAX], absolute[PATH_MAX];
    if (fd == AT_FDCWD) {
        if (!getcwd(parent, sizeof(parent))) return false;
    } else if (fcntl(fd, F_GETPATH, parent) != 0) {
        return false;
    }
    int length = snprintf(absolute, sizeof(absolute), "%s/%s", parent, path);
    return length >= 0 && (size_t)length < sizeof(absolute) && guaos_rules_path_hidden(absolute);
}

static bool should_hide_path(const char *path)
{
    return should_hide_at(AT_FDCWD, path);
}

static int hide_stat(const char *path, struct stat *st)
{
    if (should_hide_path(path)) return hidden_errno();
    return orig_stat(path, st);
}

static int hide_lstat(const char *path, struct stat *st)
{
    if (should_hide_path(path)) return hidden_errno();
    return orig_lstat(path, st);
}

static int hide_fstatat(int fd, const char *path, struct stat *st, int flags)
{
    if (should_hide_at(fd, path)) return hidden_errno();
    return orig_fstatat(fd, path, st, flags);
}

static int hide_access(const char *path, int mode)
{
    if (should_hide_path(path)) return hidden_errno();
    return orig_access(path, mode);
}

static int hide_faccessat(int fd, const char *path, int mode, int flags)
{
    if (should_hide_at(fd, path)) return hidden_errno();
    return orig_faccessat(fd, path, mode, flags);
}

static int hide_open(const char *path, int flags, ...)
{
    if (should_hide_path(path)) return hidden_errno();
    va_list args;
    va_start(args, flags);
    int result = (flags & O_CREAT) ? orig_open(path, flags, (mode_t)va_arg(args, int)) : orig_open(path, flags);
    va_end(args);
    return result;
}

static int hide_openat(int fd, const char *path, int flags, ...)
{
    if (should_hide_at(fd, path)) return hidden_errno();
    va_list args;
    va_start(args, flags);
    int result = (flags & O_CREAT) ? orig_openat(fd, path, flags, (mode_t)va_arg(args, int)) : orig_openat(fd, path, flags);
    va_end(args);
    return result;
}

static FILE *hide_fopen(const char *path, const char *mode)
{
    if (should_hide_path(path)) {
        errno = ENOENT;
        return NULL;
    }
    return orig_fopen(path, mode);
}

static ssize_t hide_readlink(const char *path, char *buf, size_t size)
{
    if (should_hide_path(path)) return hidden_errno();
    ssize_t result = orig_readlink(path, buf, size);
    if (result <= 0 || !guaos_rules_should_hide_environment()) return result;
    char target[PATH_MAX];
    ssize_t length = result;
    if ((size_t)result == size || (size_t)result >= sizeof(target)) {
        length = orig_readlink(path, target, sizeof(target) - 1);
        if (length <= 0) return result;
    } else {
        memcpy(target, buf, (size_t)length);
    }
    target[length] = '\0';
    bool hidden = false;
    if (target[0] == '/') {
        hidden = guaos_rules_path_hidden(target);
    } else {
        const char *slash = strrchr(path, '/');
        char absolute[PATH_MAX];
        int written = snprintf(absolute, sizeof(absolute), "%.*s/%s",
            slash ? (int)(slash - path) : 1, slash ? path : ".", target);
        if (written >= 0 && (size_t)written < sizeof(absolute)) hidden = should_hide_path(absolute);
    }
    if (hidden) {
        memset(buf, 0, (size_t)result);
        return hidden_errno();
    }
    return result;
}

static char *hide_realpath(const char *path, char *resolved)
{
    if (should_hide_path(path)) {
        errno = ENOENT;
        return NULL;
    }
    char *result = orig_realpath(path, resolved);
    if (result && guaos_rules_should_hide_environment() && guaos_rules_path_hidden(result)) {
        if (resolved) resolved[0] = '\0';
        else free(result);
        errno = ENOENT;
        return NULL;
    }
    return result;
}

static struct dirent *hide_readdir(DIR *dir)
{
    struct dirent *entry;
    while ((entry = orig_readdir(dir)) != NULL) {
        if (guaos_rules_should_hide_environment()) {
            if (should_hide_at(dirfd(dir), entry->d_name)) continue;
        }
        return entry;
    }
    return NULL;
}

static char *hide_getenv(const char *name)
{
    if (guaos_rules_should_hide_environment() && name) {
        static const char *blocked[] = {
            "DYLD_INSERT_LIBRARIES", "DYLD_LIBRARY_PATH", "JB_ROOT_PATH",
            "JB_BOOT_UUID", "DISABLE_TWEAKS", "_SafeMode", "_MSSafeMode",
        };
        for (size_t i = 0; i < sizeof(blocked) / sizeof(blocked[0]); i++) {
            if (!strcmp(name, blocked[i])) return NULL;
        }
    }
    return orig_getenv_blocked(name);
}

static bool hidden_process_name(const char *name)
{
    static const char *names[] = {"jbctl", "opainject", "launchdhook", "Dopamine", "Honor", "TweakLoader"};
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
        if (name && !strcmp(name, names[i])) return true;
    }
    return false;
}

static size_t filter_process_table(void *buffer, size_t length)
{
    size_t recordSize = sizeof(struct kinfo_proc);
    size_t count = length / recordSize;
    struct kinfo_proc *records = buffer;
    size_t kept = 0;
    for (size_t i = 0; i < count; i++) {
        if (hidden_process_name(records[i].kp_proc.p_comm)) continue;
        if (kept != i) records[kept] = records[i];
        kept++;
    }
    return kept * recordSize;
}

static int hide_sysctl(int *name, u_int namelen, void *oldp, size_t *oldlenp, void *newp, size_t newlen)
{
    int result = orig_sysctl(name, namelen, oldp, oldlenp, newp, newlen);
    if (result == 0 && oldp && oldlenp && guaos_rules_should_hide_environment() &&
        name && namelen >= 2 && name[0] == CTL_KERN && name[1] == KERN_PROC) {
        *oldlenp = filter_process_table(oldp, *oldlenp);
    }
    return result;
}

static int hide_sysctlbyname(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen)
{
    int result = orig_sysctlbyname(name, oldp, oldlenp, newp, newlen);
    if (result == 0 && oldp && oldlenp && guaos_rules_should_hide_environment() &&
        name && !strncmp(name, "kern.proc.", 10)) {
        *oldlenp = filter_process_table(oldp, *oldlenp);
    }
    return result;
}

static int hide_statfs(const char *path, struct statfs *buf)
{
    if (should_hide_path(path)) return hidden_errno();
    int result = orig_statfs(path, buf);
    if (result == 0 && guaos_rules_should_hide_environment() &&
        (guaos_rules_path_hidden(buf->f_mntonname) || guaos_rules_path_hidden(buf->f_mntfromname))) {
        return orig_statfs("/", buf);
    }
    return result;
}

static int hide_getfsstat(struct statfs *buf, int bufsize, int flags)
{
    int result = orig_getfsstat(buf, bufsize, flags);
    if (result <= 0 || !buf || !guaos_rules_should_hide_environment()) return result;
    int capacity = bufsize > 0 ? bufsize / (int)sizeof(*buf) : 0;
    int count = result < capacity ? result : capacity;
    int kept = 0;
    for (int i = 0; i < count; i++) {
        if (guaos_rules_path_hidden(buf[i].f_mntonname) || guaos_rules_path_hidden(buf[i].f_mntfromname)) continue;
        if (kept != i) buf[kept] = buf[i];
        kept++;
    }
    return kept;
}

static int hide_getmntinfo(struct statfs **mounts, int flags)
{
    int result = orig_getmntinfo(mounts, flags);
    if (result <= 0 || !mounts || !*mounts || !guaos_rules_should_hide_environment()) return result;
    int kept = 0;
    for (int i = 0; i < result; i++) {
        if (guaos_rules_path_hidden((*mounts)[i].f_mntonname) || guaos_rules_path_hidden((*mounts)[i].f_mntfromname)) continue;
        if (kept != i) (*mounts)[kept] = (*mounts)[i];
        kept++;
    }
    return kept;
}

static int hide_dladdr(const void *address, Dl_info *info)
{
    int result = orig_dladdr(address, info);
    if (result && info && guaos_rules_should_hide_environment() && guaos_rules_path_hidden(info->dli_fname)) {
        memset(info, 0, sizeof(*info));
        return 0;
    }
    return result;
}

static const char *hide_dyld_get_image_name(uint32_t index)
{
    const char *name = orig_dyld_get_image_name(index);
    if (name && guaos_rules_should_hide_environment() && guaos_rules_path_hidden(name)) return "/usr/lib/libSystem.B.dylib";
    return name;
}

static int hide_proc_pidpath(int pid, void *buffer, uint32_t buffersize)
{
    int result = orig_proc_pidpath(pid, buffer, buffersize);
    if (result > 0 && guaos_rules_should_hide_environment() && hidden_process_path(buffer)) {
        memset(buffer, 0, buffersize);
        errno = ENOENT;
        return 0;
    }
    return result;
}

static int hide_proc_listpids(uint32_t type, uint32_t typeinfo, void *buffer, int buffersize)
{
    int result = orig_proc_listpids(type, typeinfo, buffer, buffersize);
    if (result <= 0 || !buffer || buffersize <= 0 || !guaos_rules_should_hide_environment()) return result;
    size_t bytes = result < buffersize ? (size_t)result : (size_t)buffersize;
    size_t count = bytes / sizeof(pid_t);
    pid_t *pids = buffer;
    size_t kept = 0;
    for (size_t i = 0; i < count; i++) {
        char path[PROC_PIDPATHINFO_MAXSIZE] = {0};
        if (pids[i] > 0 && orig_proc_pidpath(pids[i], path, sizeof(path)) > 0 && hidden_process_path(path)) continue;
        if (kept != i) pids[kept] = pids[i];
        kept++;
    }
    return (int)(kept * sizeof(pid_t));
}

void guaos_install_hide_hooks(void)
{
    if (!guaos_rules_should_hide_environment()) return;
    orig_stat = stat;
    orig_lstat = lstat;
    orig_fstatat = fstatat;
    orig_access = access;
    orig_faccessat = faccessat;
    orig_open = open;
    orig_openat = openat;
    orig_fopen = fopen;
    orig_readlink = readlink;
    orig_realpath = realpath;
    orig_readdir = readdir;
    orig_getenv_blocked = getenv;
    orig_sysctl = sysctl;
    orig_sysctlbyname = sysctlbyname;
    orig_statfs = statfs;
    orig_getfsstat = getfsstat;
    orig_getmntinfo = getmntinfo;
    orig_dladdr = dladdr;
    orig_dyld_get_image_name = _dyld_get_image_name;
    orig_proc_listpids = proc_listpids;
    orig_proc_pidpath = proc_pidpath;

    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, stat, hide_stat, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, lstat, hide_lstat, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, fstatat, hide_fstatat, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, access, hide_access, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, faccessat, hide_faccessat, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, open, hide_open, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, openat, hide_openat, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, fopen, hide_fopen, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, readlink, hide_readlink, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, realpath, hide_realpath, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, readdir, hide_readdir, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, getenv, hide_getenv, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, sysctl, hide_sysctl, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, sysctlbyname, hide_sysctlbyname, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, statfs, hide_statfs, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, getfsstat, hide_getfsstat, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, getmntinfo, hide_getmntinfo, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, dladdr, hide_dladdr, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, _dyld_get_image_name, hide_dyld_get_image_name, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, proc_listpids, hide_proc_listpids, NULL);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, proc_pidpath, hide_proc_pidpath, NULL);
}
