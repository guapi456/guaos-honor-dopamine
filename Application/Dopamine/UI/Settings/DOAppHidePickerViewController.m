#import "DOAppHidePickerViewController.h"
#import "DOGuaOSRuleManager.h"
#import "DOGuaOSNoInjectRulesViewController.h"

@interface DOAppHidePickerViewController () <UISearchResultsUpdating>
@property (nonatomic, copy) NSArray<DOGuaOSInstalledApp *> *allApps;
@property (nonatomic, copy) NSArray<DOGuaOSInstalledApp *> *filteredApps;
@property (nonatomic, strong) UISearchController *searchController;
@end

@implementation DOAppHidePickerViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"按 App 隐藏环境";
    self.tableView.rowHeight = 58.0;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchResultsUpdater = self;
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Bundle ID 规则"
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(openNoInjectRules)];
    self.definesPresentationContext = YES;
    [self reloadApps];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self reloadApps];
}

- (void)reloadApps
{
    self.allApps = [[DOGuaOSRuleManager sharedManager] installedApplications];
    [self updateSearchResultsForSearchController:self.searchController];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController
{
    NSString *query = [searchController.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (query.length == 0) {
        self.filteredApps = self.allApps;
    } else {
        NSPredicate *predicate = [NSPredicate predicateWithBlock:^BOOL(DOGuaOSInstalledApp *app, NSDictionary *bindings) {
            return [app.displayName rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [app.bundleIdentifier rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound;
        }];
        self.filteredApps = [self.allApps filteredArrayUsingPredicate:predicate];
    }
    [self.tableView reloadData];
}

- (void)openNoInjectRules
{
    DOGuaOSNoInjectRulesViewController *controller = [DOGuaOSNoInjectRulesViewController new];
    [self.navigationController pushViewController:controller animated:YES];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return self.filteredApps.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *reuseIdentifier = @"GuaOSAppRule";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuseIdentifier];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuseIdentifier];
        UISwitch *toggle = [UISwitch new];
        [toggle addTarget:self action:@selector(environmentSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
        longPress.minimumPressDuration = 0.55;
        [cell addGestureRecognizer:longPress];
    }

    DOGuaOSInstalledApp *app = self.filteredApps[indexPath.row];
    DOGuaOSAppHideMode mode = [[DOGuaOSRuleManager sharedManager] modeForBundleIdentifier:app.bundleIdentifier];
    cell.textLabel.text = app.displayName;
    cell.detailTextLabel.text = app.bundleIdentifier;
    UISwitch *toggle = (UISwitch *)cell.accessoryView;
    toggle.accessibilityIdentifier = app.bundleIdentifier;
    toggle.on = (mode & DOGuaOSAppHideModeEnvironment) != 0;
    cell.accessibilityIdentifier = app.bundleIdentifier;
    return cell;
}

- (void)environmentSwitchChanged:(UISwitch *)sender
{
    DOGuaOSRuleManager *rules = [DOGuaOSRuleManager sharedManager];
    DOGuaOSAppHideMode mode = [rules modeForBundleIdentifier:sender.accessibilityIdentifier];
    if (sender.on) mode = DOGuaOSAppHideModeEnvironment;
    else mode &= ~DOGuaOSAppHideModeEnvironment;
    [rules setMode:mode forBundleIdentifier:sender.accessibilityIdentifier];
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan) return;
    UITableViewCell *cell = (UITableViewCell *)recognizer.view;
    NSString *bundleIdentifier = cell.accessibilityIdentifier;
    if (bundleIdentifier.length == 0) return;

    DOGuaOSRuleManager *rules = [DOGuaOSRuleManager sharedManager];
    DOGuaOSAppHideMode currentMode = [rules modeForBundleIdentifier:bundleIdentifier];
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:cell.textLabel.text
                                                                  message:bundleIdentifier
                                                           preferredStyle:UIAlertControllerStyleActionSheet];
    [menu addAction:[UIAlertAction actionWithTitle:(currentMode & DOGuaOSAppHideModeEnvironment) ? @"隐藏越狱环境 ✓" : @"隐藏越狱环境"
                                             style:UIAlertActionStyleDefault
                                           handler:^(__unused UIAlertAction *action) {
        [rules setMode:DOGuaOSAppHideModeEnvironment forBundleIdentifier:bundleIdentifier];
        [self.tableView reloadData];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:(currentMode & DOGuaOSAppHideModeNoInject) ? @"完全不注入 ✓" : @"完全不注入"
                                             style:UIAlertActionStyleDefault
                                           handler:^(__unused UIAlertAction *action) {
        [rules setMode:DOGuaOSAppHideModeNoInject forBundleIdentifier:bundleIdentifier];
        [self.tableView reloadData];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"清除规则"
                                             style:UIAlertActionStyleDestructive
                                           handler:^(__unused UIAlertAction *action) {
        [rules removeRuleForBundleIdentifier:bundleIdentifier];
        [self.tableView reloadData];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    if (menu.popoverPresentationController) {
        menu.popoverPresentationController.sourceView = cell;
        menu.popoverPresentationController.sourceRect = cell.bounds;
    }
    [self presentViewController:menu animated:YES completion:nil];
}

@end
