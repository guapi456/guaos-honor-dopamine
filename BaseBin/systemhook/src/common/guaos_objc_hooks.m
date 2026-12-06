#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <CoreServices/LSApplicationWorkspace.h>
#import <errno.h>
#import "guaos_rules.h"

static BOOL (*origCanOpenURL)(id, SEL, NSURL *);
static NSArray *(*origAllInstalledApplications)(id, SEL);
static void (*origEnumerateApplications)(id, SEL, NSUInteger, void (^)(id));
static NSDictionary *(*origProcessEnvironment)(id, SEL);
static BOOL (*origFileExistsAtPath)(id, SEL, NSString *);
static BOOL (*origFileExistsAtPathIsDirectory)(id, SEL, NSString *, BOOL *);
static NSArray *(*origContentsOfDirectoryAtPath)(id, SEL, NSString *, NSError **);
static NSData *(*origContentsAtPath)(id, SEL, NSString *);

static BOOL GuaOSPathHidden(NSString *path)
{
    if (!path.length) return NO;
    NSString *absolute = path.isAbsolutePath ? path :
        [NSFileManager.defaultManager.currentDirectoryPath stringByAppendingPathComponent:path];
    return guaos_rules_path_hidden(absolute.fileSystemRepresentation);
}

static BOOL GuaOSIsJailbreakBundleIdentifier(NSString *identifier)
{
    static NSSet<NSString *> *hiddenIdentifiers;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        hiddenIdentifiers = [[NSSet alloc] initWithArray:@[
            @"com.guapioss.Honor", @"com.guapioss.GuaOSStore", @"com.opa334.Dopamine",
            @"com.opa334.TrollStore", @"org.coolstar.SileoStore",
            @"com.saurik.Cydia", @"xyz.willy.Zebra",
            @"com.tigisoftware.Filza", @"org.coolstar.Sileo",
        ]];
    });
    return [hiddenIdentifiers containsObject:identifier];
}

static BOOL GuaOSCanOpenURL(id self, SEL command, NSURL *url)
{
    if (guaos_rules_should_hide_environment()) {
        NSString *scheme = url.scheme.lowercaseString;
        static NSSet<NSString *> *hiddenSchemes;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            hiddenSchemes = [[NSSet alloc] initWithArray:@[@"cydia", @"sileo", @"guaos", @"honor", @"guappp", @"zbra", @"filza", @"dopamine", @"trollstore"]];
        });
        if ([hiddenSchemes containsObject:scheme]) return NO;
    }
    return origCanOpenURL ? origCanOpenURL(self, command, url) : NO;
}

static NSArray *GuaOSFilteredApplications(NSArray *applications)
{
    if (!guaos_rules_should_hide_environment() || ![applications isKindOfClass:[NSArray class]]) return applications;
    NSMutableArray *visible = [NSMutableArray arrayWithCapacity:applications.count];
    for (id application in applications) {
        NSString *identifier = nil;
        @try {
            identifier = [application valueForKey:@"bundleIdentifier"];
        } @catch (__unused NSException *exception) {
            identifier = nil;
        }
        if (![identifier isKindOfClass:[NSString class]] || !GuaOSIsJailbreakBundleIdentifier(identifier)) {
            [visible addObject:application];
        }
    }
    return visible;
}

static NSArray *GuaOSAllInstalledApplications(id self, SEL command)
{
    NSArray *applications = origAllInstalledApplications ? origAllInstalledApplications(self, command) : @[];
    return GuaOSFilteredApplications(applications);
}

static void GuaOSEnumerateApplications(id self, SEL command, NSUInteger type, void (^block)(id))
{
    if (!origEnumerateApplications || !block) return;
    void (^filteredBlock)(id) = ^(id application) {
        NSString *identifier = nil;
        @try {
            identifier = [application valueForKey:@"bundleIdentifier"];
        } @catch (__unused NSException *exception) {
            identifier = nil;
        }
        if (!guaos_rules_should_hide_environment() || !GuaOSIsJailbreakBundleIdentifier(identifier)) block(application);
    };
    origEnumerateApplications(self, command, type, filteredBlock);
}

static NSDictionary *GuaOSProcessEnvironment(id self, SEL command)
{
    NSDictionary *environment = origProcessEnvironment ? origProcessEnvironment(self, command) : @{};
    if (!guaos_rules_should_hide_environment()) return environment;
    NSMutableDictionary *visible = [NSMutableDictionary dictionaryWithDictionary:environment];
    for (NSString *key in @[@"DYLD_INSERT_LIBRARIES", @"DYLD_LIBRARY_PATH", @"JB_ROOT_PATH", @"JB_BOOT_UUID", @"DISABLE_TWEAKS", @"_SafeMode", @"_MSSafeMode"]) {
        [visible removeObjectForKey:key];
    }
    return visible;
}

static BOOL GuaOSFileExistsAtPath(id self, SEL command, NSString *path)
{
    if (guaos_rules_should_hide_environment() && GuaOSPathHidden(path)) return NO;
    return origFileExistsAtPath ? origFileExistsAtPath(self, command, path) : NO;
}

static BOOL GuaOSFileExistsAtPathIsDirectory(id self, SEL command, NSString *path, BOOL *isDirectory)
{
    if (guaos_rules_should_hide_environment() && GuaOSPathHidden(path)) {
        if (isDirectory) *isDirectory = NO;
        return NO;
    }
    return origFileExistsAtPathIsDirectory ? origFileExistsAtPathIsDirectory(self, command, path, isDirectory) : NO;
}

static NSArray *GuaOSContentsOfDirectoryAtPath(id self, SEL command, NSString *path, NSError **error)
{
    if (guaos_rules_should_hide_environment() && GuaOSPathHidden(path)) {
        if (error) *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:ENOENT userInfo:nil];
        return nil;
    }
    NSArray *contents = origContentsOfDirectoryAtPath ? origContentsOfDirectoryAtPath(self, command, path, error) : nil;
    if (!contents || !guaos_rules_should_hide_environment()) return contents;
    NSMutableArray *visible = [NSMutableArray arrayWithCapacity:contents.count];
    for (NSString *entry in contents) {
        if (!GuaOSPathHidden([path stringByAppendingPathComponent:entry])) {
            [visible addObject:entry];
        }
    }
    return visible;
}

static NSData *GuaOSContentsAtPath(id self, SEL command, NSString *path)
{
    if (guaos_rules_should_hide_environment() && GuaOSPathHidden(path)) {
        return nil;
    }
    return origContentsAtPath ? origContentsAtPath(self, command, path) : nil;
}

static void GuaOSHookInstanceMethod(Class targetClass, SEL selector, IMP replacement, IMP *original)
{
    Method method = class_getInstanceMethod(targetClass, selector);
    if (!method) return;
    IMP previous = method_getImplementation(method);
    if (original) *original = previous;
    method_setImplementation(method, replacement);
}

void guaos_install_objc_hide_hooks(void)
{
    if (!guaos_rules_should_hide_environment()) return;
    Class applicationClass = NSClassFromString(@"UIApplication");
    if (applicationClass) {
        GuaOSHookInstanceMethod(applicationClass, @selector(canOpenURL:), (IMP)GuaOSCanOpenURL, (IMP *)&origCanOpenURL);
    }

    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    if (workspaceClass) {
        GuaOSHookInstanceMethod(workspaceClass, @selector(allInstalledApplications), (IMP)GuaOSAllInstalledApplications, (IMP *)&origAllInstalledApplications);
        GuaOSHookInstanceMethod(workspaceClass, @selector(enumerateApplicationsOfType:block:), (IMP)GuaOSEnumerateApplications, (IMP *)&origEnumerateApplications);
    }

    GuaOSHookInstanceMethod(NSProcessInfo.class, @selector(environment), (IMP)GuaOSProcessEnvironment, (IMP *)&origProcessEnvironment);

    Class fileManagerClass = NSFileManager.class;
    GuaOSHookInstanceMethod(fileManagerClass, @selector(fileExistsAtPath:), (IMP)GuaOSFileExistsAtPath, (IMP *)&origFileExistsAtPath);
    GuaOSHookInstanceMethod(fileManagerClass, @selector(fileExistsAtPath:isDirectory:), (IMP)GuaOSFileExistsAtPathIsDirectory, (IMP *)&origFileExistsAtPathIsDirectory);
    GuaOSHookInstanceMethod(fileManagerClass, @selector(contentsOfDirectoryAtPath:error:), (IMP)GuaOSContentsOfDirectoryAtPath, (IMP *)&origContentsOfDirectoryAtPath);
    GuaOSHookInstanceMethod(fileManagerClass, @selector(contentsAtPath:), (IMP)GuaOSContentsAtPath, (IMP *)&origContentsAtPath);
}
