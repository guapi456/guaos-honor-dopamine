#import <Foundation/Foundation.h>
#include <assert.h>
#include <pthread.h>
#include <stdio.h>
#include "../BaseBin/systemhook/src/common/guaos_rules.h"
#include "../BaseBin/systemhook/src/common/guaos_path.h"

static const char *configPath;
static const char *processPath;
static const char *extensionPath;

const char *guaos_test_config_path(void) { return configPath; }

int guaos_test_proc_path(int pid, void *buffer, unsigned size)
{
    (void)pid;
    return strlcpy(buffer, processPath, size) < size ? (int)strlen(processPath) : 0;
}

static void write_plist(NSDictionary *plist, NSString *path)
{
    assert([[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
        withIntermediateDirectories:YES attributes:nil error:NULL]);
    assert([plist writeToFile:path atomically:YES]);
}

static void *read_rules(void *context)
{
    (void)context;
    for (unsigned i = 0; i < 500; i++) {
        assert(guaos_rules_noinject_for_path(processPath));
        assert(guaos_rules_path_hidden("/private/var/jb/./usr/../lib"));
        assert(!guaos_rules_path_hidden("/var/jb-other"));
    }
    return NULL;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        char normalized[128];
        assert(guaos_normalize_path("/a//b/../c/./", normalized, sizeof(normalized)));
        assert(!strcmp(normalized, "/a/c"));
        assert(guaos_normalize_path("/../../a", normalized, sizeof(normalized)));
        assert(!strcmp(normalized, "/a"));
        assert(!guaos_normalize_path("relative", normalized, sizeof(normalized)));
        assert(!guaos_normalize_path("/too-long", normalized, 3));

        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSString *config = [root stringByAppendingPathComponent:@"config.plist"];
        NSString *app = [root stringByAppendingPathComponent:@"Target.app"];
        NSString *extension = [app stringByAppendingPathComponent:@"PlugIns/Child.appex"];
        NSString *executable = [app stringByAppendingPathComponent:@"Target"];
        NSString *extensionExecutable = [extension stringByAppendingPathComponent:@"Child"];
        write_plist(@{@"CFBundleIdentifier": @"com.example.target"}, [app stringByAppendingPathComponent:@"Info.plist"]);
        write_plist(@{@"CFBundleIdentifier": @"com.example.extension"}, [extension stringByAppendingPathComponent:@"Info.plist"]);
        configPath = strdup(config.fileSystemRepresentation);
        extensionPath = strdup(extensionExecutable.fileSystemRepresentation);
        processPath = argc > 1 && !strcmp(argv[1], "extension") ? extensionPath : strdup(executable.fileSystemRepresentation);
        BOOL enabled = argc <= 1 || strcmp(argv[1], "disabled");
        NSDictionary *rules = @{
            @"AppHideEnvironment": enabled ? @[@"com.example.target"] : @[],
            @"AppHideNoInject": @[@"com.example.target"],
            @"HiddenPaths": @[@"/custom/root", @42],
        };
        write_plist(rules, config);
        assert(guaos_rules_should_hide_environment() == enabled);
        assert(guaos_rules_current_bundle_identifier());
        assert(guaos_rules_noinject_for_path(executable.fileSystemRepresentation));
        assert(guaos_rules_noinject_for_path(extensionPath));
        assert(!guaos_rules_noinject_for_path("/bin/ls"));
        assert(guaos_rules_path_hidden("/custom/root/file"));
        assert(!guaos_rules_path_hidden("/custom/root-other"));

        pthread_t readers[4];
        for (unsigned i = 0; i < 4; i++) assert(!pthread_create(&readers[i], NULL, read_rules, NULL));
        for (unsigned i = 0; i < 30; i++) write_plist(rules, config);
        for (unsigned i = 0; i < 4; i++) assert(!pthread_join(readers[i], NULL));
        assert([@"invalid plist" writeToFile:config atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        assert(guaos_rules_noinject_for_path(executable.fileSystemRepresentation));
        write_plist(@{@"AppHideNoInject": @[]}, config);
        assert(!guaos_rules_noinject_for_path(executable.fileSystemRepresentation));
        write_plist(@{@"AppHideNoInject": @[@"com.example.extension"]}, config);
        assert(guaos_rules_noinject_for_path(extensionPath));
        assert(!guaos_rules_noinject_for_path(executable.fileSystemRepresentation));
        assert([[NSFileManager defaultManager] removeItemAtPath:config error:NULL]);
        assert(!guaos_rules_noinject_for_path(extensionPath));
        assert([[NSFileManager defaultManager] removeItemAtPath:root error:NULL]);
        puts("PASS: path normalization, app/extension rules, refresh, malformed file, removal, concurrent readers");
    }
    return 0;
}
