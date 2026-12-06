#import <Foundation/Foundation.h>
#include <assert.h>
#include "../BaseBin/systemhook/src/common/hide_hooks.c"

static const char *configPath;
static const char *processPath;
static unsigned installedHooks;

const char *guaos_test_config_path(void) { return configPath; }
int guaos_test_proc_path(int pid, void *buffer, unsigned size)
{
    (void)pid;
    return strlcpy(buffer, processPath, size) < size ? (int)strlen(processPath) : 0;
}

void litehook_rebind_symbol(const mach_header_u *header, void *replacee, void *replacement,
    bool (*filter)(const mach_header_u *))
{
    assert(header == LITEHOOK_REBIND_GLOBAL && replacee && replacement && !filter);
    installedHooks++;
}

static int fake_pidpath(int pid, void *buffer, uint32_t size)
{
    const char *path = pid == 2 ? "/usr/bin/jbctl" : "/usr/bin/ordinary";
    return strlcpy(buffer, path, size) < size ? (int)strlen(path) : 0;
}

static int fake_listpids(uint32_t type, uint32_t info, void *buffer, int size)
{
    (void)type; (void)info;
    pid_t pids[] = {2, 3};
    if (!buffer) return sizeof(pids);
    int count = size < (int)sizeof(pids) ? size : (int)sizeof(pids);
    memcpy(buffer, pids, (size_t)count);
    return count;
}

static int fake_sysctl(int *name, u_int count, void *buffer, size_t *size, void *newp, size_t newlen)
{
    (void)name; (void)count; (void)newp; (void)newlen;
    struct kinfo_proc records[2] = {0};
    strlcpy(records[0].kp_proc.p_comm, "ordinary", sizeof(records[0].kp_proc.p_comm));
    strlcpy(records[1].kp_proc.p_comm, "Honor", sizeof(records[1].kp_proc.p_comm));
    if (buffer) {
        if (*size < sizeof(records)) { *size = sizeof(records); errno = ENOMEM; return -1; }
        memcpy(buffer, records, sizeof(records));
    }
    *size = sizeof(records);
    return 0;
}

static int fake_sysctlbyname(const char *name, void *buffer, size_t *size, void *newp, size_t newlen)
{
    (void)name;
    return fake_sysctl(NULL, 0, buffer, size, newp, newlen);
}

static int fake_statfs(const char *path, struct statfs *buffer)
{
    memset(buffer, 0, sizeof(*buffer));
    strlcpy(buffer->f_mntonname, !strcmp(path, "/") ? "/" : "/var/jb", sizeof(buffer->f_mntonname));
    strlcpy(buffer->f_mntfromname, "/dev/test", sizeof(buffer->f_mntfromname));
    return 0;
}

static int fake_getfsstat(struct statfs *buffer, int size, int flags)
{
    (void)flags;
    if (!buffer) return 2;
    int count = size / (int)sizeof(*buffer);
    if (count > 2) count = 2;
    for (int i = 0; i < count; i++) fake_statfs(i ? "/hidden" : "/", &buffer[i]);
    return count;
}

static int fake_getmntinfo(struct statfs **buffer, int flags)
{
    static struct statfs mounts[2];
    *buffer = mounts;
    return fake_getfsstat(mounts, sizeof(mounts), flags);
}

static int fake_dladdr(const void *address, Dl_info *info)
{
    memset(info, 0, sizeof(*info));
    info->dli_fname = address == (void *)1 ? "/var/jb/lib/test.dylib" : "/usr/lib/libSystem.B.dylib";
    return 1;
}

static const char *fake_image_name(uint32_t index)
{
    return index == 0 ? "/var/jb/lib/test.dylib" : (index == 1 ? "/usr/lib/libobjc.A.dylib" : NULL);
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSString *hidden = [root stringByAppendingPathComponent:@"hidden"];
        NSString *visible = [root stringByAppendingPathComponent:@"visible"];
        NSString *config = [root stringByAppendingPathComponent:@"config.plist"];
        NSString *app = [root stringByAppendingPathComponent:@"Target.app"];
        NSFileManager *manager = NSFileManager.defaultManager;
        assert([manager createDirectoryAtPath:hidden withIntermediateDirectories:YES attributes:nil error:NULL]);
        assert([manager createDirectoryAtPath:app withIntermediateDirectories:YES attributes:nil error:NULL]);
        assert([@{@"CFBundleIdentifier": @"com.example.target"} writeToFile:
            [app stringByAppendingPathComponent:@"Info.plist"] atomically:YES]);
        BOOL enabled = argc == 1 || strcmp(argv[1], "disabled");
        NSDictionary *rules = @{@"AppHideEnvironment": enabled ? @[@"com.example.target"] : @[],
            @"HiddenPaths": @[hidden]};
        assert([rules writeToFile:config atomically:YES]);
        configPath = config.fileSystemRepresentation;
        processPath = [app stringByAppendingPathComponent:@"Target"].fileSystemRepresentation;
        guaos_install_hide_hooks();
        assert(installedHooks == (enabled ? 21 : 0));
        if (!enabled) {
            assert([manager removeItemAtPath:root error:NULL]);
            puts("PASS: nonselected process installs no C hiding hooks");
            return 0;
        }

        NSString *secret = [hidden stringByAppendingPathComponent:@"file"];
        assert([@"secret" writeToFile:secret atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        int fd = hide_open(visible.fileSystemRepresentation, O_WRONLY | O_CREAT, 0600);
        assert(fd >= 0 && close(fd) == 0);
        struct stat st;
        assert(hide_stat(visible.fileSystemRepresentation, &st) == 0 && (st.st_mode & 0777) == 0600);
        assert(hide_stat(secret.fileSystemRepresentation, &st) == -1 && errno == ENOENT);
        assert(hide_lstat(secret.fileSystemRepresentation, &st) == -1 && errno == ENOENT);
        int directory = open(root.fileSystemRepresentation, O_RDONLY);
        assert(directory >= 0);
        assert(hide_fstatat(directory, "hidden/file", &st, 0) == -1 && errno == ENOENT);
        assert(hide_fstatat(directory, "hidden/../visible", &st, 0) == 0);
        assert(hide_faccessat(directory, "hidden/file", F_OK, 0) == -1 && errno == ENOENT);
        assert(hide_faccessat(directory, "visible", F_OK, 0) == 0);
        assert(hide_access(secret.fileSystemRepresentation, F_OK) == -1 && errno == ENOENT);
        assert(hide_open(secret.fileSystemRepresentation, O_RDONLY) == -1 && errno == ENOENT);
        assert(hide_openat(directory, "hidden/file", O_RDONLY) == -1 && errno == ENOENT);
        assert(hide_fopen(secret.fileSystemRepresentation, "r") == NULL && errno == ENOENT);
        assert(close(directory) == 0);

        NSString *alias = [root stringByAppendingPathComponent:@"alias"];
        NSString *relativeAlias = [root stringByAppendingPathComponent:@"relative-alias"];
        assert(symlink(secret.fileSystemRepresentation, alias.fileSystemRepresentation) == 0);
        assert(symlink("hidden/file", relativeAlias.fileSystemRepresentation) == 0);
        char path[PATH_MAX];
        assert(hide_realpath(alias.fileSystemRepresentation, path) == NULL && errno == ENOENT && !path[0]);
        assert(hide_realpath(alias.fileSystemRepresentation, NULL) == NULL && errno == ENOENT);
        assert(hide_realpath(visible.fileSystemRepresentation, path) == path);
        assert(hide_readlink(alias.fileSystemRepresentation, path, sizeof(path)) == -1 && errno == ENOENT);
        assert(hide_readlink(relativeAlias.fileSystemRepresentation, path, sizeof(path)) == -1 && errno == ENOENT);
        assert(hide_readlink(alias.fileSystemRepresentation, path, 4) == -1 && errno == ENOENT);
        DIR *dir = opendir(root.fileSystemRepresentation);
        assert(dir);
        struct dirent *entry;
        BOOL sawVisible = NO;
        while ((entry = hide_readdir(dir))) {
            assert(strcmp(entry->d_name, "hidden"));
            if (!strcmp(entry->d_name, "visible")) sawVisible = YES;
        }
        assert(sawVisible && closedir(dir) == 0);
        assert(setenv("DYLD_INSERT_LIBRARIES", "/var/jb/lib/test.dylib", 1) == 0);
        assert(setenv("GUAOS_TEST_VISIBLE", "value", 1) == 0);
        assert(hide_getenv("DYLD_INSERT_LIBRARIES") == NULL);
        assert(!strcmp(hide_getenv("GUAOS_TEST_VISIBLE"), "value"));

        orig_proc_pidpath = fake_pidpath;
        orig_proc_listpids = fake_listpids;
        memset(path, 'x', sizeof(path));
        assert(hide_proc_pidpath(2, path, sizeof(path)) == 0 && errno == ENOENT);
        for (size_t i = 0; i < sizeof(path); i++) assert(path[i] == 0);
        assert(hide_proc_pidpath(3, path, sizeof(path)) > 0 && !strcmp(path, "/usr/bin/ordinary"));
        pid_t pids[2];
        assert(hide_proc_listpids(PROC_ALL_PIDS, 0, pids, sizeof(pids)) == (int)sizeof(pid_t) && pids[0] == 3);
        orig_sysctl = fake_sysctl;
        orig_sysctlbyname = fake_sysctlbyname;
        struct kinfo_proc records[2];
        size_t length = sizeof(records);
        int name[] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL};
        assert(hide_sysctl(name, 3, records, &length, NULL, 0) == 0 && length == sizeof(records[0]));
        length = sizeof(records);
        assert(hide_sysctlbyname("kern.proc.all", records, &length, NULL, 0) == 0 && length == sizeof(records[0]));
        length = sizeof(records);
        assert(hide_sysctlbyname("unrelated", records, &length, NULL, 0) == 0 && length == sizeof(records));
        orig_statfs = fake_statfs;
        orig_getfsstat = fake_getfsstat;
        orig_getmntinfo = fake_getmntinfo;
        struct statfs mounts[2], *mountPointer;
        assert(hide_statfs("/query", mounts) == 0 && !strcmp(mounts[0].f_mntonname, "/"));
        assert(hide_getfsstat(mounts, sizeof(mounts), 0) == 1);
        assert(hide_getmntinfo(&mountPointer, 0) == 1);
        orig_dladdr = fake_dladdr;
        orig_dyld_get_image_name = fake_image_name;
        Dl_info image;
        assert(hide_dladdr((void *)1, &image) == 0 && image.dli_fname == NULL);
        assert(hide_dladdr((void *)2, &image) == 1);
        assert(!strcmp(hide_dyld_get_image_name(0), "/usr/lib/libSystem.B.dylib"));
        assert(!strcmp(hide_dyld_get_image_name(1), "/usr/lib/libobjc.A.dylib"));
        assert(hide_dyld_get_image_name(2) == NULL);
        assert([manager removeItemAtPath:root error:NULL]);
        puts("PASS: 21 registrations, file/dirfd/variadic APIs, aliases, directories, environment, process ABI, mounts, images");
    }
    return 0;
}
