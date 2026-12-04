//
//  DOGuaOSRuleManager.m
//  GuaOS / Honor edition
//

#import "DOGuaOSRuleManager.h"
#import "DOEnvironmentManager.h"
#import <CoreServices/LSApplicationProxy.h>
#import <CoreServices/LSApplicationWorkspace.h>
#import <libjailbreak/jbroot.h>
#import <libjailbreak/util.h>
#import <sys/proc_info.h>
#import <libproc.h>
#import <signal.h>
#import <errno.h>
#import <unistd.h>

@implementation DOGuaOSInstalledApp
@end

static NSString * const kAppHideEnvironmentKey = @"HideEnvironment";
static NSString * const kAppHideNoInjectKey = @"HideNoInject";
static NSString * const kRuntimeEnvironmentKey = @"AppHideEnvironment";
static NSString * const kRuntimeNoInjectKey = @"AppHideNoInject";
static NSString * const kRuntimeHiddenPathsKey = @"HiddenPaths";

@interface DOGuaOSRuleManager ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *appRules;
@property (nonatomic, strong) NSMutableOrderedSet<NSString *> *bundleNoInjectRules;
- (instancetype)initPrivate;
@end

@implementation DOGuaOSRuleManager

+ (instancetype)sharedManager
{
    static DOGuaOSRuleManager *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[DOGuaOSRuleManager alloc] initPrivate];
    });
    return manager;
}

- (instancetype)init
{
    return [DOGuaOSRuleManager sharedManager];
}

- (instancetype)initPrivate
{
    self = [super init];
    if (!self) return nil;

    _appHideRulesPath = @"/var/mobile/Library/Preferences/.GuaOSAppHideRules.plist";
    _injectionRulesPath = @"/var/mobile/Library/Preferences/.GuaOSInjectionRules.plist";
    _runtimeConfigPath = JBROOT_PATH(@"/basebin/config.plist") ?: @"/var/jb/basebin/config.plist";
    _appRules = [NSMutableDictionary dictionary];
    _bundleNoInjectRules = [NSMutableOrderedSet orderedSet];
    [self loadRules];
    return self;
}

- (void)loadRules
{
    NSDictionary *hide = [NSDictionary dictionaryWithContentsOfFile:self.appHideRulesPath];
    [hide enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSNumber *value, BOOL *stop) {
        if ([key isKindOfClass:[NSString class]] && [value respondsToSelector:@selector(unsignedIntegerValue)]) {
            self.appRules[key] = @([value unsignedIntegerValue] & (DOGuaOSAppHideModeEnvironment | DOGuaOSAppHideModeNoInject));
        }
    }];

    NSArray *noInject = [NSArray arrayWithContentsOfFile:self.injectionRulesPath];
    for (id value in noInject) {
        if ([value isKindOfClass:[NSString class]] && value.length > 0) {
            [self.bundleNoInjectRules addObject:value];
        }
    }
}

- (NSArray<DOGuaOSInstalledApp *> *)installedApplications
{
    NSMutableArray *result = [NSMutableArray array];
    LSApplicationWorkspace *workspace = [LSApplicationWorkspace defaultWorkspace];
    [workspace enumerateApplicationsOfType:0 block:^(LSApplicationProxy *proxy) {
        NSString *bundleIdentifier = proxy.bundleIdentifier;
        if (bundleIdentifier.length == 0 || [bundleIdentifier isEqualToString:NSBundle.mainBundle.bundleIdentifier]) return;

        DOGuaOSInstalledApp *app = [DOGuaOSInstalledApp new];
        app.bundleIdentifier = bundleIdentifier;
        NSString *localizedName = nil;
        @try {
            localizedName = [proxy valueForKey:@"localizedName"];
        } @catch (__unused NSException *exception) {
            localizedName = nil;
        }
        if (![localizedName isKindOfClass:[NSString class]] || localizedName.length == 0) {
            NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[proxy.bundleURL.path stringByAppendingPathComponent:@"Info.plist"]];
            localizedName = [info[@"CFBundleDisplayName"] isKindOfClass:[NSString class]] ? info[@"CFBundleDisplayName"] : info[@"CFBundleName"];
        }
        app.displayName = localizedName.length > 0 ? localizedName : bundleIdentifier;
        app.bundleURL = proxy.bundleURL;
        [result addObject:app];
    }];
    [result sortUsingComparator:^NSComparisonResult(DOGuaOSInstalledApp *a, DOGuaOSInstalledApp *b) {
        return [a.displayName localizedCaseInsensitiveCompare:b.displayName];
    }];
    return result;
}

- (DOGuaOSAppHideMode)modeForBundleIdentifier:(NSString *)bundleIdentifier
{
    DOGuaOSAppHideMode mode = (DOGuaOSAppHideMode)[self.appRules[bundleIdentifier] unsignedIntegerValue];
    if ([self.bundleNoInjectRules containsObject:bundleIdentifier]) mode |= DOGuaOSAppHideModeNoInject;
    return mode;
}

- (void)setMode:(DOGuaOSAppHideMode)mode forBundleIdentifier:(NSString *)bundleIdentifier
{
    if (bundleIdentifier.length == 0) return;
    mode &= (DOGuaOSAppHideModeEnvironment | DOGuaOSAppHideModeNoInject);
    if (mode == DOGuaOSAppHideModeNone) {
        [self.appRules removeObjectForKey:bundleIdentifier];
        [self.bundleNoInjectRules removeObject:bundleIdentifier];
    }
    else {
        self.appRules[bundleIdentifier] = @(mode);
        if (mode & DOGuaOSAppHideModeNoInject) [self.bundleNoInjectRules addObject:bundleIdentifier];
        else [self.bundleNoInjectRules removeObject:bundleIdentifier];
    }
    [self persistRules:nil];
    [self terminateAffectedApplications];
}

- (void)removeRuleForBundleIdentifier:(NSString *)bundleIdentifier
{
    [self setMode:DOGuaOSAppHideModeNone forBundleIdentifier:bundleIdentifier];
}

- (NSArray<NSString *> *)noInjectBundleIdentifiers
{
    return self.bundleNoInjectRules.array;
}

- (void)setNoInjectBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers
{
    [self.bundleNoInjectRules removeAllObjects];
    for (NSString *bundleIdentifier in bundleIdentifiers) {
        if (![bundleIdentifier isKindOfClass:[NSString class]]) continue;
        NSString *trimmed = [bundleIdentifier stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (trimmed.length > 0) [self.bundleNoInjectRules addObject:trimmed];
    }

    for (NSString *bundleIdentifier in self.appRules.allKeys.copy) {
        DOGuaOSAppHideMode mode = [self.appRules[bundleIdentifier] unsignedIntegerValue];
        if ([self.bundleNoInjectRules containsObject:bundleIdentifier]) mode |= DOGuaOSAppHideModeNoInject;
        else mode &= ~DOGuaOSAppHideModeNoInject;
        if (mode == DOGuaOSAppHideModeNone) [self.appRules removeObjectForKey:bundleIdentifier];
        else self.appRules[bundleIdentifier] = @(mode);
    }
    [self persistRules:nil];
    [self terminateAffectedApplications];
}

- (BOOL)persistRules:(NSError **)error
{
    NSMutableDictionary *hideRules = [NSMutableDictionary dictionary];
    NSMutableArray *runtimeEnvironment = [NSMutableArray array];
    for (NSString *bundleIdentifier in self.appRules) {
        DOGuaOSAppHideMode mode = [self.appRules[bundleIdentifier] unsignedIntegerValue];
        hideRules[bundleIdentifier] = @(mode);
        if (mode & DOGuaOSAppHideModeEnvironment) [runtimeEnvironment addObject:bundleIdentifier];
    }

    __block BOOL ok = NO;
    void (^writeRules)(void) = ^{
        [self ensureParentDirectoryForPath:self.appHideRulesPath];
        [self ensureParentDirectoryForPath:self.injectionRulesPath];
        BOOL localOK = [hideRules writeToFile:self.appHideRulesPath atomically:YES];
        localOK = localOK && [self.bundleNoInjectRules.array writeToFile:self.injectionRulesPath atomically:YES];
        if ([DOEnvironmentManager sharedManager].isJailbroken || geteuid() == 0) {
            NSDictionary *existingRuntime = [NSDictionary dictionaryWithContentsOfFile:self.runtimeConfigPath];
            NSMutableDictionary *runtime = existingRuntime.mutableCopy ?: [NSMutableDictionary dictionary];
            runtime[kRuntimeEnvironmentKey] = runtimeEnvironment;
            runtime[kRuntimeNoInjectKey] = self.bundleNoInjectRules.array;
            NSMutableOrderedSet *hiddenPaths = [NSMutableOrderedSet orderedSetWithArray:@[
                @"/var/jb",
                @"/usr/lib/systemhook.dylib",
                @"/usr/lib/TweakLoader.dylib",
                @"/usr/bin/jbctl",
                @"/usr/bin/opainject",
                @"/var/mobile/Library/Preferences/.GuaOSAppHideRules.plist",
                @"/var/mobile/Library/Preferences/.GuaOSInjectionRules.plist",
            ]];
            [hiddenPaths addObjectsFromArray:[existingRuntime[kRuntimeHiddenPathsKey] isKindOfClass:[NSArray class]] ? existingRuntime[kRuntimeHiddenPathsKey] : @[]];
            NSString *jailbreakRoot = JBROOT_PATH(@"");
            if (jailbreakRoot.length > 0) [hiddenPaths addObject:jailbreakRoot];
            runtime[kRuntimeHiddenPathsKey] = hiddenPaths.array;
            [self ensureParentDirectoryForPath:self.runtimeConfigPath];
            localOK = localOK && [runtime writeToFile:self.runtimeConfigPath atomically:YES];
        }
        ok = localOK;
    };
    if ([DOEnvironmentManager sharedManager].isJailbroken || geteuid() == 0) {
        [[DOEnvironmentManager sharedManager] runAsRoot:^{
            [[DOEnvironmentManager sharedManager] runUnsandboxed:writeRules];
        }];
    } else {
        writeRules();
    }

    if (!ok && error) {
        *error = [NSError errorWithDomain:@"GuaOSRules" code:errno userInfo:@{
            NSLocalizedDescriptionKey: @"无法保存 GuaOS 隐藏规则",
        }];
    }
    return ok;
}

- (void)ensureParentDirectoryForPath:(NSString *)path
{
    NSString *parent = path.stringByDeletingLastPathComponent;
    [[NSFileManager defaultManager] createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:nil];
}

- (void)terminateAffectedApplications
{
    NSArray<NSString *> *bundleIdentifiers = self.appRules.allKeys;
    if (bundleIdentifiers.count == 0 && self.bundleNoInjectRules.count == 0) return;

    int requiredBytes = proc_listpids(PROC_ALL_PIDS, 0, NULL, 0);
    if (requiredBytes <= 0) return;
    size_t capacityBytes = (size_t)requiredBytes + 32 * sizeof(pid_t);
    pid_t *pids = NULL;
    int bytes = -1;
    for (NSUInteger attempt = 0; attempt < 3; attempt++) {
        pid_t *resized = realloc(pids, capacityBytes);
        if (!resized) {
            free(pids);
            return;
        }
        pids = resized;
        bytes = proc_listpids(PROC_ALL_PIDS, 0, pids, (int)capacityBytes);
        if (bytes >= 0 && (size_t)bytes < capacityBytes) break;
        capacityBytes = bytes > 0 ? (size_t)bytes + 32 * sizeof(pid_t) : capacityBytes * 2;
    }
    if (bytes <= 0 || (size_t)bytes >= capacityBytes) {
        free(pids);
        return;
    }
    int pidCount = bytes / (int)sizeof(pid_t);
    for (int i = 0; i < pidCount; i++) {
        pid_t pid = pids[i];
        if (pid <= 1 || pid == getpid()) continue;
        char path[PROC_PIDPATHINFO_MAXSIZE] = {0};
        if (proc_pidpath(pid, path, sizeof(path)) <= 0) continue;
        NSString *bundleIdentifier = [self bundleIdentifierForExecutablePath:[NSString stringWithUTF8String:path]];
        if (bundleIdentifier.length > 0 &&
            ([bundleIdentifiers containsObject:bundleIdentifier] || [self.bundleNoInjectRules containsObject:bundleIdentifier])) {
            kill(pid, SIGKILL);
        }
    }
    free(pids);
}

- (NSString *)bundleIdentifierForExecutablePath:(NSString *)path
{
    NSRange appRange = [path rangeOfString:@".app/"];
    NSRange extensionRange = [path rangeOfString:@".appex/"];
    NSRange bundleRange = appRange;
    NSUInteger bundleSuffixLength = 4;
    if (extensionRange.location != NSNotFound &&
        (bundleRange.location == NSNotFound || extensionRange.location < bundleRange.location)) {
        bundleRange = extensionRange;
        bundleSuffixLength = 6;
    }
    if (bundleRange.location == NSNotFound) return nil;
    NSString *appPath = [path substringToIndex:bundleRange.location + bundleSuffixLength];
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[appPath stringByAppendingPathComponent:@"Info.plist"]];
    return [info[@"CFBundleIdentifier"] isKindOfClass:[NSString class]] ? info[@"CFBundleIdentifier"] : nil;
}

- (BOOL)isHiddenPath:(const char *)path
{
    if (!path) return NO;
    NSString *candidate = [NSString stringWithUTF8String:path];
    if (!candidate) return NO;
    NSArray *hiddenPrefixes = @[
        @"/var/jb", @"/usr/lib/systemhook.dylib",
        @"/usr/lib/TweakLoader.dylib", @"/usr/bin/jbctl", @"/usr/bin/opainject",
        @".fakelib", @"GuaOSAppHideRules", @"GuaOSInjectionRules",
    ];
    for (NSString *prefix in hiddenPrefixes) {
        if ([candidate isEqualToString:prefix] || [candidate hasPrefix:[prefix stringByAppendingString:@"/"]]) return YES;
    }
    NSString *jailbreakRoot = JBROOT_PATH(@"");
    return jailbreakRoot.length > 0 &&
        ([candidate isEqualToString:jailbreakRoot] || [candidate hasPrefix:[jailbreakRoot stringByAppendingString:@"/"]]);
}

- (BOOL)shouldHideEnvironmentForCurrentProcess
{
    uint32_t size = PROC_PIDPATHINFO_MAXSIZE;
    char path[PROC_PIDPATHINFO_MAXSIZE] = {0};
    if (proc_pidpath(getpid(), path, size) <= 0) return NO;
    NSString *bundleIdentifier = [self bundleIdentifierForExecutablePath:[NSString stringWithUTF8String:path]];
    return bundleIdentifier.length > 0 &&
        ([self modeForBundleIdentifier:bundleIdentifier] & DOGuaOSAppHideModeEnvironment);
}

@end
