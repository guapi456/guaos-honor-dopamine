#import "DOGuaOSNoInjectRulesViewController.h"
#import "DOGuaOSRuleManager.h"

@interface DOGuaOSNoInjectRulesViewController ()
@property (nonatomic, strong) UITextView *textView;
@end

@implementation DOGuaOSNoInjectRulesViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"禁止注入";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave
                                                                                           target:self
                                                                                           action:@selector(saveRules)];

    self.textView = [UITextView new];
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    self.textView.font = [UIFont monospacedSystemFontOfSize:14.0 weight:UIFontWeightRegular];
    self.textView.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.textView.layer.cornerRadius = 8.0;
    self.textView.textContainerInset = UIEdgeInsetsMake(14.0, 12.0, 14.0, 12.0);
    self.textView.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.textView.autocorrectionType = UITextAutocorrectionTypeNo;
    [self.view addSubview:self.textView];
    [NSLayoutConstraint activateConstraints:@[
        [self.textView.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:16.0],
        [self.textView.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-16.0],
        [self.textView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:16.0],
        [self.textView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-16.0],
    ]];
    self.textView.text = [[[DOGuaOSRuleManager sharedManager] noInjectBundleIdentifiers] componentsJoinedByString:@"\n"];
}

- (void)saveRules
{
    NSMutableOrderedSet<NSString *> *bundleIdentifiers = [NSMutableOrderedSet orderedSet];
    NSCharacterSet *separators = [NSCharacterSet characterSetWithCharactersInString:@",;\n\r"];
    for (NSString *candidate in [self.textView.text componentsSeparatedByCharactersInSet:separators]) {
        NSString *value = [candidate stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (value.length == 0) continue;
        NSError *error = nil;
        NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:@"^[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)+$"
                                                                                   options:0
                                                                                     error:&error];
        if (error || [expression numberOfMatchesInString:value options:0 range:NSMakeRange(0, value.length)] != 1) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Bundle ID 无效"
                                                                           message:value
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
            return;
        }
        [bundleIdentifiers addObject:value];
    }

    NSError *saveError = nil;
    if (![[DOGuaOSRuleManager sharedManager] setNoInjectBundleIdentifiers:bundleIdentifiers.array error:&saveError]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"保存失败" message:saveError.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self.navigationController popViewControllerAnimated:YES];
}

@end
