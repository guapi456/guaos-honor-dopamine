#import "guaos_rules.h"
#import "common.h"
#import <Foundation/Foundation.h>
#import <libproc.h>
#import <libjailbreak/jbroot.h>

static NSDictionary *GuaOSRuntimeConfig(void)
{
    static NSDictionary *config;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        const char *configPath = JBROOT_PATH("/basebin/config.plist");
        if (!configPath) return;
        NSString *path = [NSString stringWithUTF8String:configPath];
        NSDictionary *candidate = [NSDictionary dictionaryWithContentsOfFile:path];
        if ([candidate isKindOfClass:[NSDictionary class]]) config = candidate;
    });
    return config;
}

const char *guaos_rules_current_bundle_identifier(void)
{
    static char bundleIdentifier[256];
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        char processPath[PROC_PIDPATHINFO_MAXSIZE] = {0};
        if (proc_pidpath(getpid(), processPath, sizeof(processPath)) <= 0) return;
        NSString *path = [NSString stringWithUTF8String:processPath];
        NSRange appRange = [path rangeOfString:@".app/"];
        if (appRange.location == NSNotFound) return;
        NSString *appPath = [path substringToIndex:appRange.location + 4];
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[appPath stringByAppendingPathComponent:@"Info.plist"]];
        NSString *identifier = [info[@"CFBundleIdentifier"] isKindOfClass:[NSString class]] ? info[@"CFBundleIdentifier"] : nil;
        if (identifier.length > 0) strlcpy(bundleIdentifier, identifier.UTF8String, sizeof(bundleIdentifier));
    });
    return bundleIdentifier[0] ? bundleIdentifier : NULL;
}

static bool GuaOSArrayContainsString(NSArray *array, NSString *needle)
{
    if (![array isKindOfClass:[NSArray class]] || needle.length == 0) return false;
    for (id value in array) {
        if ([value isKindOfClass:[NSString class]] && [value isEqualToString:needle]) return true;
    }
    return false;
}

bool guaos_rules_should_hide_environment(void)
{
    const char *bundleIdentifier = guaos_rules_current_bundle_identifier();
    if (!bundleIdentifier) return false;
    NSArray *identifiers = GuaOSRuntimeConfig()[@"AppHideEnvironment"];
    return GuaOSArrayContainsString(identifiers, [NSString stringWithUTF8String:bundleIdentifier]);
}

bool guaos_rules_noinject_for_path(const char *path)
{
    if (!path) return false;
    NSString *processPath = [NSString stringWithUTF8String:path];
    NSRange appRange = [processPath rangeOfString:@".app/"];
    if (appRange.location == NSNotFound) return false;
    NSString *appPath = [processPath substringToIndex:appRange.location + 4];
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[appPath stringByAppendingPathComponent:@"Info.plist"]];
    NSString *bundleIdentifier = [info[@"CFBundleIdentifier"] isKindOfClass:[NSString class]] ? info[@"CFBundleIdentifier"] : nil;
    if (bundleIdentifier.length == 0) return false;
    NSArray *identifiers = GuaOSRuntimeConfig()[@"AppHideNoInject"];
    return GuaOSArrayContainsString(identifiers, bundleIdentifier);
}

bool guaos_rules_path_hidden(const char *path)
{
    if (!path) return false;
    NSString *candidate = [NSString stringWithUTF8String:path];
    if (candidate.length == 0) return false;
    NSArray *hiddenPaths = GuaOSRuntimeConfig()[@"HiddenPaths"];
    for (NSString *hiddenPath in hiddenPaths) {
        if (![hiddenPath isKindOfClass:[NSString class]] || hiddenPath.length == 0) continue;
        if ([candidate isEqualToString:hiddenPath] || [candidate hasPrefix:[hiddenPath stringByAppendingString:@"/"]]) return true;
    }
    static NSArray *defaults;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        defaults = @[@"/var/jb", @"/usr/lib/systemhook.dylib",
                     @"/usr/lib/TweakLoader.dylib", @"/usr/bin/jbctl", @"/usr/bin/opainject"];
    });
    for (NSString *hiddenPath in defaults) {
        if ([candidate isEqualToString:hiddenPath] || [candidate hasPrefix:[hiddenPath stringByAppendingString:@"/"]]) return true;
    }
    return false;
}
