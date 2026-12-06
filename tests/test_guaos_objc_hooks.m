#import <Foundation/Foundation.h>
#include <assert.h>
#include <unistd.h>
#include "../BaseBin/systemhook/src/common/guaos_objc_hooks.m"

static const char *configPath;
static const char *processPath;
static NSUInteger enumeratedType;
const char *guaos_test_config_path(void) { return configPath; }
int guaos_test_proc_path(int pid, void *buffer, unsigned size)
{
    (void)pid;
    return strlcpy(buffer, processPath, size) < size ? (int)strlen(processPath) : 0;
}

@interface GuaOSTestApplication : NSObject
- (BOOL)canOpenURL:(NSURL *)url;
@end
@implementation GuaOSTestApplication
- (BOOL)canOpenURL:(NSURL *)url { return url != nil; }
@end

static NSArray *testApplications;
static NSArray *all_applications(id self, SEL command)
{
    (void)self; (void)command;
    return testApplications;
}

static void enumerate_applications(id self, SEL command, NSUInteger type, void (^block)(id))
{
    (void)self; (void)command;
    enumeratedType = type;
    for (id application in testApplications) block(application);
}

static NSDictionary *process_environment(id self, SEL command)
{
    (void)self; (void)command;
    return @{@"DYLD_INSERT_LIBRARIES": @"/var/jb/lib/test.dylib",
        @"JB_ROOT_PATH": @"/var/jb", @"VISIBLE": @"value"};
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSString *hidden = [root stringByAppendingPathComponent:@"hidden"];
        NSString *visible = [root stringByAppendingPathComponent:@"visible"];
        NSString *app = [root stringByAppendingPathComponent:@"Target.app"];
        NSString *config = [root stringByAppendingPathComponent:@"config.plist"];
        NSFileManager *manager = NSFileManager.defaultManager;
        assert([manager createDirectoryAtPath:hidden withIntermediateDirectories:YES attributes:nil error:NULL]);
        assert([manager createDirectoryAtPath:app withIntermediateDirectories:YES attributes:nil error:NULL]);
        assert([@"secret" writeToFile:[hidden stringByAppendingPathComponent:@"file"]
            atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        assert([@"visible" writeToFile:visible atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        assert([@{@"CFBundleIdentifier": @"com.example.target"} writeToFile:
            [app stringByAppendingPathComponent:@"Info.plist"] atomically:YES]);
        BOOL enabled = argc == 1 || strcmp(argv[1], "disabled");
        NSDictionary *rules = @{@"AppHideEnvironment": enabled ? @[@"com.example.target"] : @[],
            @"HiddenPaths": @[hidden]};
        assert([rules writeToFile:config atomically:YES]);
        configPath = config.fileSystemRepresentation;
        processPath = [app stringByAppendingPathComponent:@"Target"].fileSystemRepresentation;

        @autoreleasepool {
            assert(GuaOSIsJailbreakBundleIdentifier(@"com.guapioss.Honor"));
            (void)GuaOSCanOpenURL(nil, NULL, [NSURL URLWithString:@"guaos://package/test"]);
        }
        assert(GuaOSIsJailbreakBundleIdentifier(@"com.guapioss.Honor"));
        GuaOSTestApplication *application = [GuaOSTestApplication new];
        GuaOSHookInstanceMethod(GuaOSTestApplication.class, @selector(canOpenURL:),
            (IMP)GuaOSCanOpenURL, (IMP *)&origCanOpenURL);
        assert([application canOpenURL:[NSURL URLWithString:@"GuAoS://package/test"]] == !enabled);
        assert([application canOpenURL:[NSURL URLWithString:@"https://example.invalid"]]);
        assert(![application canOpenURL:nil]);
        testApplications = @[@{@"bundleIdentifier": @"com.guapioss.GuaOSStore"},
            @{@"bundleIdentifier": @"com.example.visible"}, NSNull.null];
        origAllInstalledApplications = all_applications;
        origEnumerateApplications = enumerate_applications;
        NSArray *filtered = GuaOSAllInstalledApplications(nil, NULL);
        assert(filtered.count == (enabled ? 2 : 3));
        NSMutableArray *enumerated = [NSMutableArray array];
        GuaOSEnumerateApplications(nil, NULL, 42, ^(id item) { [enumerated addObject:item]; });
        assert(enumeratedType == 42 && [enumerated isEqualToArray:filtered]);
        origProcessEnvironment = process_environment;
        NSDictionary *environment = GuaOSProcessEnvironment(nil, NULL);
        assert([environment[@"VISIBLE"] isEqualToString:@"value"]);
        assert((environment[@"DYLD_INSERT_LIBRARIES"] == nil) == enabled);
        assert((environment[@"JB_ROOT_PATH"] == nil) == enabled);

        Class managerClass = object_getClass(manager);
        origFileExistsAtPath = (void *)method_getImplementation(class_getInstanceMethod(managerClass, @selector(fileExistsAtPath:)));
        origFileExistsAtPathIsDirectory = (void *)method_getImplementation(class_getInstanceMethod(managerClass, @selector(fileExistsAtPath:isDirectory:)));
        origContentsOfDirectoryAtPath = (void *)method_getImplementation(class_getInstanceMethod(managerClass, @selector(contentsOfDirectoryAtPath:error:)));
        origContentsAtPath = (void *)method_getImplementation(class_getInstanceMethod(managerClass, @selector(contentsAtPath:)));
        NSString *oldDirectory = manager.currentDirectoryPath;
        assert([manager changeCurrentDirectoryPath:root]);
        assert(GuaOSFileExistsAtPath(manager, @selector(fileExistsAtPath:), @"hidden/file") == !enabled);
        assert(GuaOSFileExistsAtPath(manager, @selector(fileExistsAtPath:), @"visible"));
        BOOL isDirectory = YES;
        assert(GuaOSFileExistsAtPathIsDirectory(manager, @selector(fileExistsAtPath:isDirectory:),
            @"hidden", &isDirectory) == !enabled);
        assert(isDirectory == !enabled);
        NSError *error = nil;
        NSArray *contents = GuaOSContentsOfDirectoryAtPath(manager, @selector(contentsOfDirectoryAtPath:error:),
            @"hidden", &error);
        assert((contents == nil) == enabled);
        if (enabled) assert([error.domain isEqualToString:NSPOSIXErrorDomain] && error.code == ENOENT);
        contents = GuaOSContentsOfDirectoryAtPath(manager, @selector(contentsOfDirectoryAtPath:error:),
            @".", NULL);
        assert([contents containsObject:@"hidden"] == !enabled && [contents containsObject:@"visible"]);
        NSData *data = GuaOSContentsAtPath(manager, @selector(contentsAtPath:), @"hidden/file");
        assert((data == nil) == enabled);
        assert(GuaOSContentsAtPath(manager, @selector(contentsAtPath:), @"visible"));
        assert([manager changeCurrentDirectoryPath:oldDirectory]);
        assert([manager removeItemAtPath:root error:NULL]);
        [application release];
        puts("PASS: ObjC method replacement, persistent filter sets, URL/app enumeration, environment, real Foundation file APIs, relative paths, disabled passthrough");
    }
    return 0;
}
