//
//  DOGuaOSRuleManager.h
//  GuaOS / Honor edition
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_OPTIONS(NSUInteger, DOGuaOSAppHideMode) {
    DOGuaOSAppHideModeNone        = 0,
    DOGuaOSAppHideModeEnvironment = 1 << 0,
    DOGuaOSAppHideModeNoInject    = 1 << 1,
};

@interface DOGuaOSInstalledApp : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, strong, nullable) NSURL *bundleURL;
@property (nonatomic, strong, nullable) UIImage *icon;
@end

@interface DOGuaOSRuleManager : NSObject
+ (instancetype)sharedManager;

@property (nonatomic, readonly) NSString *appHideRulesPath;
@property (nonatomic, readonly) NSString *injectionRulesPath;
@property (nonatomic, readonly) NSString *runtimeConfigPath;

- (NSArray<DOGuaOSInstalledApp *> *)installedApplications;
- (DOGuaOSAppHideMode)modeForBundleIdentifier:(NSString *)bundleIdentifier;
- (void)setMode:(DOGuaOSAppHideMode)mode forBundleIdentifier:(NSString *)bundleIdentifier;
- (void)removeRuleForBundleIdentifier:(NSString *)bundleIdentifier;
- (NSArray<NSString *> *)noInjectBundleIdentifiers;
- (void)setNoInjectBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers;

/// Flushes both plist files and the rootless runtime config consumed by launchdhook/systemhook.
- (BOOL)persistRules:(NSError * _Nullable * _Nullable)error;
/// Applies the current config to the running process table. The next launch is still required
/// for a process whose injection state has already been decided.
- (void)terminateAffectedApplications;

- (BOOL)isHiddenPath:(const char *)path;
- (BOOL)shouldHideEnvironmentForCurrentProcess;
@end

NS_ASSUME_NONNULL_END
