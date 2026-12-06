#import <Foundation/Foundation.h>
#include <assert.h>
#include <sys/stat.h>
#define LSApplicationWorkspace GuaOSTestApplicationWorkspace
#include "../Application/Dopamine/Jailbreak/DOGuaOSRuleManager.m"
#undef LSApplicationWorkspace

static NSString *testRoot;
static BOOL testJailbroken;
static NSUInteger rootCalls;
static NSUInteger unsandboxCalls;

char *get_jbroot(void)
{
    return (char *)testRoot.UTF8String;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
@implementation DOEnvironmentManager
+ (instancetype)sharedManager
{
    static DOEnvironmentManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ manager = [DOEnvironmentManager new]; });
    return manager;
}
- (BOOL)isJailbroken { return testJailbroken; }
- (void)runAsRoot:(void (^)(void))block { rootCalls++; block(); }
- (void)runUnsandboxed:(void (^)(void))block { unsandboxCalls++; block(); }
@end

@implementation GuaOSTestApplicationWorkspace
+ (instancetype)defaultWorkspace { return nil; }
@end
#pragma clang diagnostic pop

@interface GuaOSTestRuleManager : DOGuaOSRuleManager
@property (nonatomic, strong) NSSet<NSString *> *terminatedIdentifiers;
@property (nonatomic) NSUInteger terminationCalls;
@end

@implementation GuaOSTestRuleManager
- (void)terminateApplicationsForBundleIdentifiers:(NSSet<NSString *> *)identifiers
{
    self.terminatedIdentifiers = identifiers;
    self.terminationCalls++;
}
@end

static void make_directory(NSString *path)
{
    assert([NSFileManager.defaultManager createDirectoryAtPath:path
        withIntermediateDirectories:YES attributes:nil error:NULL]);
}

static NSData *read_bytes(NSString *path)
{
    NSData *data = [NSData dataWithContentsOfFile:path];
    assert(data);
    return data;
}

static NSDictionary *read_plist(NSString *path)
{
    NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:path];
    assert(plist);
    return plist;
}

static GuaOSTestRuleManager *make_manager(NSString *preferences)
{
    GuaOSTestRuleManager *manager = [[GuaOSTestRuleManager alloc] initPrivate];
    [manager setValue:[preferences stringByAppendingPathComponent:@"hide.plist"] forKey:@"appHideRulesPath"];
    [manager setValue:[preferences stringByAppendingPathComponent:@"injection.plist"] forKey:@"injectionRulesPath"];
    return manager;
}

int main(void)
{
    @autoreleasepool {
        NSString *temporary = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSString *firstRoot = [temporary stringByAppendingPathComponent:@"first"];
        NSString *secondRoot = [temporary stringByAppendingPathComponent:@"second"];
        NSString *preferences = [temporary stringByAppendingPathComponent:@"preferences"];
        make_directory(temporary);
        testRoot = nil;
        GuaOSTestRuleManager *fallback = make_manager(preferences);
        assert([fallback.runtimeConfigPath isEqualToString:@"/var/jb/basebin/config.plist"]);
        assert([fallback isHiddenPath:"/var/jb/bin/test"]);
        assert(![fallback isHiddenPath:"/ordinary"]);
        testRoot = @"";
        assert([fallback.runtimeConfigPath isEqualToString:@"/var/jb/basebin/config.plist"]);
        assert(![fallback isHiddenPath:"/ordinary"]);

        testRoot = firstRoot;
        testJailbroken = YES;
        GuaOSTestRuleManager *manager = make_manager(preferences);
        assert([manager isHiddenPath:[firstRoot stringByAppendingPathComponent:@"bin/test"].fileSystemRepresentation]);
        assert(![manager isHiddenPath:[firstRoot stringByAppendingString:@"-other"].fileSystemRepresentation]);
        NSString *firstRuntime = manager.runtimeConfigPath;
        make_directory(firstRuntime.stringByDeletingLastPathComponent);
        assert([@{@"Preserved": @"first"} writeToFile:firstRuntime atomically:YES]);
        NSError *error = nil;
        NSString *environmentID = @"com.guaos.tests.environment";
        NSString *noInjectID = @"com.guaos.tests.noinject";
        NSString *thirdID = @"com.guaos.tests.third";
        assert([manager setMode:DOGuaOSAppHideModeEnvironment forBundleIdentifier:environmentID error:&error]);
        assert(!error && rootCalls == 1 && unsandboxCalls == 1 && manager.terminationCalls == 1);
        assert([manager.terminatedIdentifiers containsObject:environmentID]);
        assert([read_plist(firstRuntime)[@"Preserved"] isEqualToString:@"first"]);
        assert([read_plist(firstRuntime)[@"AppHideEnvironment"] isEqualToArray:@[environmentID]]);
        assert([read_plist(firstRuntime)[@"HiddenPaths"] containsObject:firstRoot]);
        NSData *firstRuntimeBytes = read_bytes(firstRuntime);

        testRoot = secondRoot;
        NSString *secondRuntime = [secondRoot stringByAppendingPathComponent:@"basebin/config.plist"];
        assert([manager.runtimeConfigPath isEqualToString:secondRuntime]);
        assert([fallback.runtimeConfigPath isEqualToString:secondRuntime]);
        make_directory(secondRuntime.stringByDeletingLastPathComponent);
        assert([@{@"Preserved": @"second"} writeToFile:secondRuntime atomically:YES]);
        assert([manager setMode:DOGuaOSAppHideModeNoInject forBundleIdentifier:noInjectID error:&error]);
        assert([read_bytes(firstRuntime) isEqualToData:firstRuntimeBytes]);
        assert([read_plist(secondRuntime)[@"Preserved"] isEqualToString:@"second"]);
        assert([read_plist(secondRuntime)[@"AppHideNoInject"] isEqualToArray:@[noInjectID]]);
        assert([read_plist(secondRuntime)[@"AppHideEnvironment"] isEqualToArray:@[environmentID]]);
        assert([read_plist(secondRuntime)[@"HiddenPaths"] containsObject:secondRoot]);

        NSArray *edited = @[[NSString stringWithFormat:@" %@ ", thirdID], thirdID, @""];
        assert([manager setNoInjectBundleIdentifiers:edited error:&error]);
        assert([manager.noInjectBundleIdentifiers isEqualToArray:@[thirdID]]);
        assert([manager modeForBundleIdentifier:noInjectID] == DOGuaOSAppHideModeNone);
        assert([manager modeForBundleIdentifier:environmentID] == DOGuaOSAppHideModeEnvironment);
        NSSet *affected = [NSSet setWithArray:@[noInjectID, thirdID]];
        assert([manager.terminatedIdentifiers isEqualToSet:affected]);
        assert([manager setMode:DOGuaOSAppHideModeNone forBundleIdentifier:environmentID error:&error]);
        assert([read_plist(secondRuntime)[@"AppHideEnvironment"] count] == 0);
        assert([read_plist(secondRuntime)[@"AppHideNoInject"] isEqualToArray:@[thirdID]]);

        // Fail each later write after readable snapshots; earlier writes must roll back.
        if (geteuid() != 0) {
            NSString *restricted = [temporary stringByAppendingPathComponent:@"restricted"];
            make_directory(restricted);
            NSString *injection = [restricted stringByAppendingPathComponent:@"injection.plist"];
            assert([read_bytes(manager.injectionRulesPath) writeToFile:injection atomically:YES]);
            [manager setValue:injection forKey:@"injectionRulesPath"];
            NSData *hideBefore = read_bytes(manager.appHideRulesPath);
            NSData *injectionBefore = read_bytes(injection);
            NSData *runtimeBefore = read_bytes(secondRuntime);
            NSUInteger callsBefore = manager.terminationCalls;

            assert(chmod(restricted.fileSystemRepresentation, 0500) == 0);
            error = nil;
            assert(![manager setMode:DOGuaOSAppHideModeEnvironment forBundleIdentifier:environmentID error:&error]);
            assert(error && manager.terminationCalls == callsBefore);
            assert([manager modeForBundleIdentifier:environmentID] == DOGuaOSAppHideModeNone);
            assert([read_bytes(manager.appHideRulesPath) isEqualToData:hideBefore]);
            assert([read_bytes(injection) isEqualToData:injectionBefore]);
            assert([read_bytes(secondRuntime) isEqualToData:runtimeBefore]);
            assert(chmod(restricted.fileSystemRepresentation, 0700) == 0);

            NSString *runtimeDirectory = secondRuntime.stringByDeletingLastPathComponent;
            assert(chmod(runtimeDirectory.fileSystemRepresentation, 0500) == 0);
            error = nil;
            assert(![manager setNoInjectBundleIdentifiers:@[noInjectID] error:&error]);
            assert(error && manager.terminationCalls == callsBefore);
            assert([manager.noInjectBundleIdentifiers isEqualToArray:@[thirdID]]);
            assert([read_bytes(manager.appHideRulesPath) isEqualToData:hideBefore]);
            assert([read_bytes(injection) isEqualToData:injectionBefore]);
            assert([read_bytes(secondRuntime) isEqualToData:runtimeBefore]);
            assert(chmod(runtimeDirectory.fileSystemRepresentation, 0700) == 0);

            // An unreadable original is not an absent file and must not be replaced.
            assert(chmod(secondRuntime.fileSystemRepresentation, 0000) == 0);
            error = nil;
            assert(![manager setMode:DOGuaOSAppHideModeEnvironment forBundleIdentifier:environmentID error:&error]);
            assert(error && manager.terminationCalls == callsBefore);
            assert([manager modeForBundleIdentifier:environmentID] == DOGuaOSAppHideModeNone);
            assert([read_bytes(manager.appHideRulesPath) isEqualToData:hideBefore]);
            assert([read_bytes(injection) isEqualToData:injectionBefore]);
            assert(chmod(secondRuntime.fileSystemRepresentation, 0600) == 0);
            assert([read_bytes(secondRuntime) isEqualToData:runtimeBefore]);

            GuaOSTestRuleManager *fresh = make_manager([temporary stringByAppendingPathComponent:@"new-preferences"]);
            assert(chmod(runtimeDirectory.fileSystemRepresentation, 0500) == 0);
            error = nil;
            assert(![fresh setMode:DOGuaOSAppHideModeEnvironment forBundleIdentifier:environmentID error:&error]);
            assert(error && fresh.terminationCalls == 0);
            assert(![NSFileManager.defaultManager fileExistsAtPath:fresh.appHideRulesPath]);
            assert(![NSFileManager.defaultManager fileExistsAtPath:fresh.injectionRulesPath]);
            assert(chmod(runtimeDirectory.fileSystemRepresentation, 0700) == 0);
            puts("PASS: second/final-write rollback, unreadable snapshots, absent-file rollback, no termination on failure");
        } else {
            puts("SKIP: permission-denial cases require a non-root test process");
        }
        assert([NSFileManager.defaultManager removeItemAtPath:temporary error:NULL]);
        puts("PASS: production rule manager, changing jailbreak roots, runtime keys, mode/list updates, affected identifiers");
    }
    return 0;
}
