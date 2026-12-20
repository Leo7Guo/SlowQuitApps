@import Cocoa;
@import ApplicationServices;
@import UniformTypeIdentifiers;
#import "SQAPreferencesWindowController.h"
#import "SQADialogs.h"
#import "SQAAutostart.h"
#import "SQAPreferences.h"

@interface SQAAppEntry : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSImage *icon;
@property (nonatomic, assign) BOOL missing;
+ (NSImage *)genericIcon;
+ (instancetype)entryForBundleIdentifier:(NSString *)bundleIdentifier;
@end

@implementation SQAAppEntry

+ (NSImage *)genericIcon {
    NSImage *icon = [NSImage imageNamed:NSImageNameApplicationIcon];
    return icon ?: [[NSImage alloc] initWithSize:NSMakeSize(32, 32)];
}

+ (instancetype)entryForBundleIdentifier:(NSString *)bundleIdentifier {
    SQAAppEntry *entry = [[SQAAppEntry alloc] init];
    entry.bundleIdentifier = bundleIdentifier ?: @"";

    NSURL *url = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:bundleIdentifier];
    if (url) {
        NSBundle *bundle = [NSBundle bundleWithURL:url];
        NSDictionary *info = bundle.localizedInfoDictionary ?: bundle.infoDictionary;
        id displayName = info[@"CFBundleDisplayName"] ?: info[@"CFBundleName"];
        if (![displayName isKindOfClass:[NSString class]] || [(NSString *)displayName length] == 0) {
            displayName = url.URLByDeletingPathExtension.lastPathComponent;
        }
        entry.name = displayName ?: bundleIdentifier;
        entry.icon = [[NSWorkspace sharedWorkspace] iconForFile:url.path] ?: [self genericIcon];
        entry.missing = NO;
    } else {
        entry.name = bundleIdentifier;
        entry.icon = [self genericIcon];
        entry.missing = YES;
    }
    return entry;
}

@end

@interface SQAPreferencesTableView : NSTableView
@property (nonatomic, copy, nullable) void (^onDeleteKey)(void);
@property (nonatomic, copy, nullable) void (^onDropAppURLs)(NSArray<NSURL *> *urls);
@end

@implementation SQAPreferencesTableView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    }
    return self;
}

- (void)keyDown:(NSEvent *)event {
    if ((event.keyCode == 51 || event.keyCode == 117) && self.onDeleteKey) {
        self.onDeleteKey();
        return;
    }
    [super keyDown:event];
}

- (NSArray<NSURL *> *)appURLsFromDraggingInfo:(id<NSDraggingInfo>)sender {
    NSArray *urls = [sender.draggingPasteboard readObjectsForClasses:@[[NSURL class]]
                                                            options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
    NSMutableArray<NSURL *> *appURLs = [NSMutableArray array];
    for (id object in urls) {
        if (![object isKindOfClass:[NSURL class]]) {
            continue;
        }
        NSURL *url = (NSURL *)object;
        if ([url.pathExtension.lowercaseString isEqualToString:@"app"]) {
            [appURLs addObject:url];
        }
    }
    return appURLs;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    return [self appURLsFromDraggingInfo:sender].count > 0 ? NSDragOperationCopy : NSDragOperationNone;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSArray<NSURL *> *urls = [self appURLsFromDraggingInfo:sender];
    if (urls.count == 0) {
        return NO;
    }
    if (self.onDropAppURLs) {
        self.onDropAppURLs(urls);
    }
    return YES;
}

@end

static NSTableCellView *SQAMakeAppCell(NSTableView *tableView, BOOL withIcon) {
    NSString *identifier = withIcon ? @"SQAAppCell" : @"SQABundleCell";
    NSTableCellView *cell = [tableView makeViewWithIdentifier:identifier owner:nil];
    if (cell) {
        return cell;
    }

    cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 240, 32)];
    cell.identifier = identifier;

    NSTextField *label = [NSTextField labelWithString:@""];
    label.lineBreakMode = withIcon ? NSLineBreakByTruncatingTail : NSLineBreakByTruncatingMiddle;
    label.font = withIcon ? [NSFont systemFontOfSize:13] : [NSFont systemFontOfSize:11];
    label.textColor = withIcon ? NSColor.labelColor : NSColor.secondaryLabelColor;
    label.autoresizingMask = NSViewWidthSizable;

    if (withIcon) {
        NSImageView *iconView = [[NSImageView alloc] initWithFrame:NSMakeRect(4, 4, 24, 24)];
        iconView.imageScaling = NSImageScaleProportionallyUpOrDown;
        iconView.autoresizingMask = NSViewMaxXMargin;
        label.frame = NSMakeRect(36, 7, 240 - 42, 18);
        cell.imageView = iconView;
        cell.textField = label;
        [cell addSubview:iconView];
        [cell addSubview:label];
    } else {
        label.frame = NSMakeRect(6, 8, 240 - 12, 16);
        cell.textField = label;
        [cell addSubview:label];
    }
    return cell;
}

#pragma mark - Running applications picker

@interface SQAApplicationPickerController : NSWindowController <NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate> {
@private
    NSArray<SQAAppEntry *> *_allEntries;
    NSArray<SQAAppEntry *> *_visibleEntries;
    NSTableView *_tableView;
    NSSearchField *_searchField;
    NSButton *_addButton;
    void (^_completion)(NSArray<SQAAppEntry *> * _Nullable entries);
}
- (void)beginSheetForWindow:(NSWindow *)parent completion:(void (^)(NSArray<SQAAppEntry *> * _Nullable entries))completion;
@end

@implementation SQAApplicationPickerController

- (instancetype)init {
    NSRect frame = NSMakeRect(0, 0, 440, 430);
    NSWindow *window = [[NSWindow alloc] initWithContentRect:frame
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    window.title = NSLocalizedString(@"Add Running Apps", @"Window title");
    window.releasedWhenClosed = NO;

    self = [super initWithWindow:window];
    if (!self) {
        return nil;
    }

    NSView *content = window.contentView;

    _searchField = [[NSSearchField alloc] initWithFrame:NSMakeRect(16, 392, 408, 24)];
    _searchField.placeholderString = NSLocalizedString(@"Search app name or Bundle ID", @"Search field placeholder");
    _searchField.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    _searchField.delegate = self;
    [content addSubview:_searchField];

    NSScrollView *scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(16, 54, 408, 328)];
    scrollView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scrollView.hasVerticalScroller = YES;
    scrollView.autohidesScrollers = YES;
    scrollView.borderType = NSBezelBorder;

    _tableView = [[NSTableView alloc] initWithFrame:scrollView.bounds];
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"app"];
    column.title = NSLocalizedString(@"App", @"Column title");
    column.width = 380;
    column.resizingMask = NSTableColumnAutoresizingMask;
    [_tableView addTableColumn:column];
    _tableView.headerView = nil;
    _tableView.rowHeight = 32;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.target = self;
    _tableView.doubleAction = @selector(addSelected:);
    _tableView.allowsMultipleSelection = YES;
    scrollView.documentView = _tableView;
    [content addSubview:scrollView];

    NSButton *cancelButton = [NSButton buttonWithTitle:NSLocalizedString(@"Cancel", @"Button") target:self action:@selector(cancel:)];
    cancelButton.frame = NSMakeRect(256, 14, 80, 30);
    cancelButton.autoresizingMask = NSViewMinXMargin;
    cancelButton.keyEquivalent = @"\e";
    [content addSubview:cancelButton];

    _addButton = [NSButton buttonWithTitle:NSLocalizedString(@"Add", @"Button") target:self action:@selector(addSelected:)];
    _addButton.frame = NSMakeRect(344, 14, 80, 30);
    _addButton.autoresizingMask = NSViewMinXMargin;
    _addButton.keyEquivalent = @"\r";
    _addButton.enabled = NO;
    [content addSubview:_addButton];

    [self loadRunningApplications];
    return self;
}

- (void)loadRunningApplications {
    NSMutableArray<SQAAppEntry *> *entries = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet setWithArray:[SQAPreferences whitelist]];
    NSString *ownBundleIdentifier = NSBundle.mainBundle.bundleIdentifier;

    for (NSRunningApplication *app in [[NSWorkspace sharedWorkspace] runningApplications]) {
        if (app.activationPolicy != NSApplicationActivationPolicyRegular) {
            continue;
        }
        NSString *bundleIdentifier = app.bundleIdentifier;
        if (bundleIdentifier.length == 0 || [seen containsObject:bundleIdentifier]) {
            continue;
        }
        if ([bundleIdentifier isEqualToString:ownBundleIdentifier] ||
            [bundleIdentifier isEqualToString:@"com.apple.finder"]) {
            continue;
        }
        [seen addObject:bundleIdentifier];

        SQAAppEntry *entry = [[SQAAppEntry alloc] init];
        entry.bundleIdentifier = bundleIdentifier;
        entry.name = app.localizedName ?: (app.bundleURL.lastPathComponent.stringByDeletingPathExtension ?: bundleIdentifier);
        entry.icon = app.icon ?: [SQAAppEntry genericIcon];
        entry.missing = NO;
        [entries addObject:entry];
    }

    [entries sortUsingComparator:^NSComparisonResult(SQAAppEntry *a, SQAAppEntry *b) {
        return [a.name localizedCaseInsensitiveCompare:b.name];
    }];

    _allEntries = entries;
    [self applyFilter];
}

- (void)applyFilter {
    NSString *query = [_searchField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (query.length == 0) {
        _visibleEntries = _allEntries;
    } else {
        NSMutableArray<SQAAppEntry *> *filtered = [NSMutableArray array];
        for (SQAAppEntry *entry in _allEntries) {
            if ([entry.name rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [entry.bundleIdentifier rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [filtered addObject:entry];
            }
        }
        _visibleEntries = filtered;
    }
    [_tableView reloadData];
    [_tableView deselectAll:nil];
    _addButton.enabled = NO;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)_visibleEntries.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)_visibleEntries.count) {
        return nil;
    }
    SQAAppEntry *entry = _visibleEntries[(NSUInteger)row];
    NSTableCellView *cell = SQAMakeAppCell(tableView, YES);
    cell.imageView.image = entry.icon;
    cell.textField.stringValue = entry.name;
    return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    _addButton.enabled = (_tableView.numberOfSelectedRows > 0);
}

- (void)controlTextDidChange:(NSNotification *)obj {
    if (obj.object == _searchField) {
        [self applyFilter];
    }
}

- (NSArray<SQAAppEntry *> *)selectedEntries {
    NSMutableArray<SQAAppEntry *> *result = [NSMutableArray array];
    NSIndexSet *indexes = _tableView.selectedRowIndexes;
    NSUInteger visibleCount = _visibleEntries.count;
    [indexes enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) {
        (void)stop;
        if (idx < visibleCount) {
            [result addObject:self->_visibleEntries[idx]];
        }
    }];
    return result;
}

- (void)addSelected:(id)sender {
    if (_tableView.numberOfSelectedRows == 0) {
        return;
    }
    NSWindow *sheet = self.window;
    [sheet.sheetParent endSheet:sheet returnCode:NSModalResponseOK];
}

- (void)cancel:(id)sender {
    NSWindow *sheet = self.window;
    [sheet.sheetParent endSheet:sheet returnCode:NSModalResponseCancel];
}

- (void)beginSheetForWindow:(NSWindow *)parent completion:(void (^)(NSArray<SQAAppEntry *> * _Nullable entries))completion {
    _completion = [completion copy];
    __weak typeof(self) weakSelf = self;
    [parent beginSheet:self.window completionHandler:^(NSModalResponse returnCode) {
        SQAApplicationPickerController *strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        NSArray<SQAAppEntry *> *result = (returnCode == NSModalResponseOK) ? [strongSelf selectedEntries] : nil;
        void (^block)(NSArray<SQAAppEntry *> * _Nullable) = strongSelf->_completion;
        strongSelf->_completion = nil;
        if (block) {
            block(result);
        }
    }];
}

@end

#pragma mark - Preferences window

@interface SQAPreferencesWindowController () <NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate> {
@private
    NSSlider *_delaySlider;
    NSTextField *_delayField;
    NSButton *_overlayCheckbox;
    NSButton *_autostartCheckbox;
    NSButton *_modeAllRadio;
    NSButton *_modeOnlyRadio;
    NSTextField *_permissionLabel;
    NSPopUpButton *_languagePopup;
    SQAPreferencesTableView *_tableView;
    NSArray<SQAAppEntry *> *_appEntries;
    SQAApplicationPickerController *_activePicker;
    SQADialogs *_dialogs;
}
@end

@implementation SQAPreferencesWindowController

- (instancetype)init {
    NSRect frame = NSMakeRect(0, 0, 600, 480);
    NSWindow *window = [[NSWindow alloc] initWithContentRect:frame
                                                   styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    window.title = NSLocalizedString(@"SlowQuitApps Settings", @"Window title");
    window.releasedWhenClosed = NO;
    [window center];

    self = [super initWithWindow:window];
    if (!self) {
        return nil;
    }

    _dialogs = [[SQADialogs alloc] init];
    [self buildInterface];
    [self reloadFromPreferences];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(preferencesDidChange:)
                                                 name:SQAPreferencesDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(applicationDidBecomeActive:)
                                                 name:NSApplicationDidBecomeActiveNotification
                                               object:nil];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSTextField *)labelWithText:(NSString *)text frame:(NSRect)frame size:(CGFloat)size color:(NSColor *)color {
    NSTextField *label = [NSTextField labelWithString:text];
    label.frame = frame;
    label.font = [NSFont systemFontOfSize:size];
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.maximumNumberOfLines = 2;
    label.cell.wraps = YES;
    return label;
}

- (void)buildInterface {
    NSView *content = self.window.contentView;
    NSTabView *tabView = [[NSTabView alloc] initWithFrame:content.bounds];
    tabView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [content addSubview:tabView];

    NSTabViewItem *generalItem = [[NSTabViewItem alloc] initWithIdentifier:@"general"];
    generalItem.label = NSLocalizedString(@"General", @"Tab label");
    NSView *generalView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 570, 420)];
    generalItem.view = generalView;
    [tabView addTabViewItem:generalItem];

    NSTabViewItem *appsItem = [[NSTabViewItem alloc] initWithIdentifier:@"apps"];
    appsItem.label = NSLocalizedString(@"Apps", @"Tab label");
    NSView *appsView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 570, 420)];
    appsItem.view = appsView;
    [tabView addTabViewItem:appsItem];

    [self buildGeneralTab:generalView];
    [self buildAppsTab:appsView];

    // Avoid focusing the delay text field when the window opens.
    self.window.initialFirstResponder = tabView;
}

- (void)buildGeneralTab:(NSView *)view {
    NSTextField *delayTitle = [self labelWithText:NSLocalizedString(@"Delay before quitting on ⌘Q", @"Label")
                                            frame:NSMakeRect(24, 366, 320, 22)
                                             size:13
                                            color:NSColor.labelColor];
    delayTitle.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    [view addSubview:delayTitle];

    _delaySlider = [[NSSlider alloc] initWithFrame:NSMakeRect(24, 330, 360, 24)];
    _delaySlider.minValue = 0.1;
    _delaySlider.maxValue = 10.0;
    _delaySlider.doubleValue = 1.0;
    _delaySlider.continuous = NO;
    _delaySlider.target = self;
    _delaySlider.action = @selector(delaySliderChanged:);
    [view addSubview:_delaySlider];

    _delayField = [[NSTextField alloc] initWithFrame:NSMakeRect(396, 330, 64, 24)];
    _delayField.bezelStyle = NSTextFieldRoundedBezel;
    _delayField.font = [NSFont systemFontOfSize:13];
    _delayField.alignment = NSTextAlignmentRight;
    _delayField.target = self;
    _delayField.action = @selector(delayFieldChanged:);
    _delayField.delegate = self;
    [view addSubview:_delayField];

    [view addSubview:[self labelWithText:NSLocalizedString(@"sec", @"Unit label") frame:NSMakeRect(466, 332, 24, 20) size:13 color:NSColor.labelColor]];
    [view addSubview:[self labelWithText:NSLocalizedString(@"Range 0.1–10 seconds, default 1 second", @"Hint")
                                   frame:NSMakeRect(24, 302, 420, 18)
                                    size:11
                                   color:NSColor.secondaryLabelColor]];

    NSTextField *languageTitle = [self labelWithText:NSLocalizedString(@"Language", @"Label")
                                              frame:NSMakeRect(24, 274, 80, 20)
                                               size:13
                                              color:NSColor.labelColor];
    [view addSubview:languageTitle];

    _languagePopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(104, 268, 200, 26) pullsDown:NO];
    [_languagePopup addItemWithTitle:NSLocalizedString(@"System Default", @"Language option")];
    [_languagePopup addItemWithTitle:NSLocalizedString(@"English", @"Language option")];
    [_languagePopup addItemWithTitle:NSLocalizedString(@"Simplified Chinese", @"Language option")];
    _languagePopup.target = self;
    _languagePopup.action = @selector(languageChanged:);
    [view addSubview:_languagePopup];

    [view addSubview:[self labelWithText:NSLocalizedString(@"Choose the interface language. Changing the language requires restarting SlowQuitApps.", @"Hint")
                                   frame:NSMakeRect(316, 268, 230, 30)
                                    size:11
                                   color:NSColor.secondaryLabelColor]];

    NSBox *separator1 = [[NSBox alloc] initWithFrame:NSMakeRect(24, 250, 520, 1)];
    separator1.boxType = NSBoxSeparator;
    [view addSubview:separator1];

    _overlayCheckbox = [NSButton checkboxWithTitle:NSLocalizedString(@"Show progress ring in the center of the screen while holding", @"Checkbox")
                                            target:self
                                            action:@selector(overlayCheckboxChanged:)];
    _overlayCheckbox.frame = NSMakeRect(24, 214, 440, 22);
    [view addSubview:_overlayCheckbox];

    _autostartCheckbox = [NSButton checkboxWithTitle:NSLocalizedString(@"Launch at login", @"Checkbox")
                                              target:self
                                              action:@selector(autostartCheckboxChanged:)];
    _autostartCheckbox.frame = NSMakeRect(24, 180, 360, 22);
    [view addSubview:_autostartCheckbox];

    [view addSubview:[self labelWithText:NSLocalizedString(@"Starts via the bundled login item helper; toggle it off and on again after moving the app", @"Hint")
                                   frame:NSMakeRect(24, 158, 520, 18)
                                    size:11
                                   color:NSColor.secondaryLabelColor]];

    NSButton *showIconCheckbox = [NSButton checkboxWithTitle:NSLocalizedString(@"Show menu bar icon", @"Checkbox")
                                                      target:self
                                                      action:@selector(showIconCheckboxChanged:)];
    showIconCheckbox.frame = NSMakeRect(24, 130, 300, 22);
    showIconCheckbox.state = [SQAPreferences statusItemHidden] ? NSControlStateValueOff : NSControlStateValueOn;
    [view addSubview:showIconCheckbox];

    [view addSubview:[self labelWithText:NSLocalizedString(@"If the icon is hidden, relaunch SlowQuitApps to reopen this window.", @"Hint")
                                   frame:NSMakeRect(24, 108, 520, 18)
                                    size:11
                                   color:NSColor.secondaryLabelColor]];

    _permissionLabel = [self labelWithText:NSLocalizedString(@"Accessibility Permission: Checking…", @"Label")
                                     frame:NSMakeRect(24, 74, 300, 20)
                                      size:13
                                     color:NSColor.labelColor];
    [view addSubview:_permissionLabel];

    NSButton *permissionButton = [NSButton buttonWithTitle:NSLocalizedString(@"Open System Settings…", @"Button")
                                                    target:self
                                                    action:@selector(openAccessibilitySettings:)];
    permissionButton.bezelStyle = NSBezelStyleRounded;
    permissionButton.frame = NSMakeRect(332, 68, 180, 30);
    [view addSubview:permissionButton];

    NSBox *separator2 = [[NSBox alloc] initWithFrame:NSMakeRect(24, 46, 520, 1)];
    separator2.boxType = NSBoxSeparator;
    [view addSubview:separator2];

    NSButton *resetButton = [NSButton buttonWithTitle:NSLocalizedString(@"Restore Defaults…", @"Button")
                                               target:self
                                               action:@selector(resetDefaults:)];
    resetButton.bezelStyle = NSBezelStyleRounded;
    resetButton.frame = NSMakeRect(24, 8, 140, 30);
    [view addSubview:resetButton];

    NSButton *quitButton = [NSButton buttonWithTitle:NSLocalizedString(@"Quit SlowQuitApps", @"Button")
                                              target:self
                                              action:@selector(quitApplicationFromSettings:)];
    quitButton.bezelStyle = NSBezelStyleRounded;
    quitButton.frame = NSMakeRect(372, 8, 140, 30);
    [view addSubview:quitButton];

    [view addSubview:[self labelWithText:NSLocalizedString(@"All changes take effect immediately.", @"Hint")
                                   frame:NSMakeRect(180, 14, 180, 18)
                                    size:11
                                   color:NSColor.secondaryLabelColor]];

    [self refreshPermissionStatus];
}

- (void)buildAppsTab:(NSView *)view {
    [view addSubview:[self labelWithText:NSLocalizedString(@"Interception Mode", @"Label")
                                   frame:NSMakeRect(20, 366, 200, 20)
                                    size:13
                                   color:NSColor.labelColor]];

    _modeAllRadio = [NSButton radioButtonWithTitle:NSLocalizedString(@"Delay all apps, except those in the list below", @"Radio button")
                                            target:self
                                            action:@selector(modeChanged:)];
    _modeAllRadio.frame = NSMakeRect(20, 336, 500, 22);
    _modeAllRadio.tag = 0;
    [view addSubview:_modeAllRadio];

    _modeOnlyRadio = [NSButton radioButtonWithTitle:NSLocalizedString(@"Delay only apps in the list below", @"Radio button")
                                             target:self
                                             action:@selector(modeChanged:)];
    _modeOnlyRadio.frame = NSMakeRect(20, 310, 500, 22);
    _modeOnlyRadio.tag = 1;
    [view addSubview:_modeOnlyRadio];

    [view addSubview:[self labelWithText:NSLocalizedString(@"When the list is empty: the first mode delays all apps; the second mode delays none.", @"Hint")
                                   frame:NSMakeRect(20, 282, 530, 18)
                                    size:11
                                   color:NSColor.secondaryLabelColor]];

    NSScrollView *scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(20, 84, 530, 188)];
    scrollView.hasVerticalScroller = YES;
    scrollView.autohidesScrollers = YES;
    scrollView.borderType = NSBezelBorder;

    _tableView = [[SQAPreferencesTableView alloc] initWithFrame:scrollView.bounds];
    NSTableColumn *appColumn = [[NSTableColumn alloc] initWithIdentifier:@"app"];
    appColumn.title = NSLocalizedString(@"App", @"Column title");
    appColumn.width = 190;
    appColumn.minWidth = 120;
    appColumn.resizingMask = NSTableColumnUserResizingMask;
    [_tableView addTableColumn:appColumn];

    NSTableColumn *bundleColumn = [[NSTableColumn alloc] initWithIdentifier:@"bundleId"];
    bundleColumn.title = @"Bundle ID";
    bundleColumn.width = 310;
    bundleColumn.minWidth = 160;
    bundleColumn.resizingMask = NSTableColumnAutoresizingMask;
    [_tableView addTableColumn:bundleColumn];

    _tableView.rowHeight = 32;
    _tableView.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
    _tableView.usesAlternatingRowBackgroundColors = YES;
    _tableView.allowsMultipleSelection = YES;
    _tableView.allowsEmptySelection = YES;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    scrollView.documentView = _tableView;
    [view addSubview:scrollView];

    __weak typeof(self) weakSelf = self;
    _tableView.onDeleteKey = ^{
        [weakSelf removeSelectedApps:nil];
    };
    _tableView.onDropAppURLs = ^(NSArray<NSURL *> *urls) {
        [weakSelf addApplicationsAtURLs:urls];
    };

    NSButton *addRunningButton = [NSButton buttonWithTitle:NSLocalizedString(@"Add Running Apps…", @"Button")
                                                    target:self
                                                    action:@selector(addRunningApplication:)];
    addRunningButton.bezelStyle = NSBezelStyleRounded;
    addRunningButton.frame = NSMakeRect(20, 40, 156, 30);
    [view addSubview:addRunningButton];

    NSButton *addFinderButton = [NSButton buttonWithTitle:NSLocalizedString(@"Choose from Finder…", @"Button")
                                                   target:self
                                                   action:@selector(chooseApplicationFromFinder:)];
    addFinderButton.bezelStyle = NSBezelStyleRounded;
    addFinderButton.frame = NSMakeRect(184, 40, 152, 30);
    [view addSubview:addFinderButton];

    NSButton *removeButton = [NSButton buttonWithTitle:NSLocalizedString(@"Remove Selected", @"Button")
                                                target:self
                                                action:@selector(removeSelectedApps:)];
    removeButton.bezelStyle = NSBezelStyleRounded;
    removeButton.frame = NSMakeRect(344, 40, 130, 30);
    [view addSubview:removeButton];

    [view addSubview:[self labelWithText:NSLocalizedString(@"You can also drag a .app directly into the list.", @"Hint")
                                   frame:NSMakeRect(20, 14, 420, 18)
                                    size:11
                                   color:NSColor.secondaryLabelColor]];
}

#pragma mark - Reload / notifications

- (void)preferencesDidChange:(NSNotification *)notification {
    [self reloadFromPreferences];
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
    [self refreshPermissionStatus];
    if (self.window.isVisible) {
        _autostartCheckbox.state = [SQAAutostart isEnabled] ? NSControlStateValueOn : NSControlStateValueOff;
    }
}

- (void)showWindow:(id)sender {
    [super showWindow:sender];
    [self windowWillShow];
}

- (void)windowWillShow {
    [self refreshPermissionStatus];
    [self reloadFromPreferences];
    [self.window makeKeyAndOrderFront:nil];
}

- (void)reloadFromPreferences {
    double seconds = (double)[SQAPreferences delay] / 1000.0;
    _delaySlider.doubleValue = seconds;
    _delayField.stringValue = [NSString stringWithFormat:@"%.1f", seconds];
    _overlayCheckbox.state = [SQAPreferences displayOverlay] ? NSControlStateValueOn : NSControlStateValueOff;
    _autostartCheckbox.state = [SQAAutostart isEnabled] ? NSControlStateValueOn : NSControlStateValueOff;

    BOOL onlyList = [SQAPreferences invertList];
    _modeAllRadio.state = onlyList ? NSControlStateValueOff : NSControlStateValueOn;
    _modeOnlyRadio.state = onlyList ? NSControlStateValueOn : NSControlStateValueOff;

    NSString *language = [SQAPreferences languageOverride] ?: @"";
    NSInteger languageIndex = 0;
    if ([language hasPrefix:@"en"]) {
        languageIndex = 1;
    } else if ([language hasPrefix:@"zh"]) {
        languageIndex = 2;
    }
    [_languagePopup selectItemAtIndex:languageIndex];

    [self reloadApps];
}

- (void)reloadApps {
    NSMutableArray<SQAAppEntry *> *entries = [NSMutableArray array];
    for (NSString *bundleIdentifier in [SQAPreferences whitelist]) {
        [entries addObject:[SQAAppEntry entryForBundleIdentifier:bundleIdentifier]];
    }
    _appEntries = entries;
    [_tableView reloadData];
}

- (void)refreshPermissionStatus {
    BOOL trusted = AXIsProcessTrusted();
    _permissionLabel.stringValue = trusted ? NSLocalizedString(@"Accessibility Permission: Authorized", @"Status") : NSLocalizedString(@"Accessibility Permission: Not Authorized", @"Status");
    _permissionLabel.textColor = trusted ? NSColor.systemGreenColor : NSColor.systemOrangeColor;
}

#pragma mark - General actions

- (void)delaySliderChanged:(NSSlider *)sender {
    double seconds = round(sender.doubleValue * 10.0) / 10.0;
    _delayField.stringValue = [NSString stringWithFormat:@"%.1f", seconds];
    [SQAPreferences setDelay:(NSInteger)llround(seconds * 1000.0)];
}

- (void)delayFieldChanged:(NSTextField *)sender {
    double seconds = sender.doubleValue;
    if (!isfinite(seconds)) {
        seconds = 1.0;
    }
    double clamped = MIN(MAX(seconds, 0.1), 10.0);
    [SQAPreferences setDelay:(NSInteger)llround(clamped * 1000.0)];
    [self reloadFromPreferences];
}

- (void)controlTextDidEndEditing:(NSNotification *)notification {
    if (notification.object == _delayField) {
        [self delayFieldChanged:_delayField];
    }
}

- (void)overlayCheckboxChanged:(NSButton *)sender {
    [SQAPreferences setDisplayOverlay:sender.state == NSControlStateValueOn];
}

- (void)showIconCheckboxChanged:(NSButton *)sender {
    [SQAPreferences setStatusItemHidden:sender.state != NSControlStateValueOn];
}

- (void)quitApplicationFromSettings:(id)sender {
    [NSApp terminate:sender];
}

- (void)autostartCheckboxChanged:(NSButton *)sender {
    BOOL wantEnabled = sender.state == NSControlStateValueOn;
    BOOL success = wantEnabled ? [SQAAutostart enable] : [SQAAutostart disable];
    if (!success) {
        sender.state = wantEnabled ? NSControlStateValueOff : NSControlStateValueOn;
        [_dialogs informAutostartFailure];
    }
}

- (void)languageChanged:(NSPopUpButton *)sender {
    NSString *language = nil;
    switch (sender.indexOfSelectedItem) {
        case 1: language = @"en"; break;
        case 2: language = @"zh-Hans"; break;
        default: language = nil; break;
    }

    NSString *current = [SQAPreferences languageOverride] ?: @"";
    BOOL changed;
    if (language == nil) {
        changed = current.length > 0;
    } else {
        changed = ![language isEqualToString:current];
    }
    if (!changed) {
        return;
    }

    [SQAPreferences setLanguageOverride:language];

    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleInformational;
    alert.messageText = NSLocalizedString(@"Language changed", @"Alert title");
    alert.informativeText = NSLocalizedString(@"The new language will take effect after SlowQuitApps restarts.", @"Alert message");
    [alert addButtonWithTitle:NSLocalizedString(@"Relaunch Now", @"Button")];
    [alert addButtonWithTitle:NSLocalizedString(@"Later", @"Button")];
    if ([alert runModal] != NSAlertFirstButtonReturn) {
        return;
    }

    NSString *appPath = NSBundle.mainBundle.bundlePath;
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = @"/bin/sh";
    task.arguments = @[@"-c", @"sleep 0.4; /usr/bin/open \"$1\"", @"sh", appPath];
    [task launch];
    [NSApp terminate:nil];
}

- (void)openAccessibilitySettings:(id)sender {
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"];
    if (![[NSWorkspace sharedWorkspace] openURL:url]) {
        NSURL *fallback = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"];
        if (fallback) {
            [[NSWorkspace sharedWorkspace] openURL:fallback];
        }
    }
}

- (void)resetDefaults:(id)sender {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = NSLocalizedString(@"Restore default settings?", @"Alert title");
    alert.informativeText = NSLocalizedString(@"Delay, app list, interception mode, overlay and paused state will be restored to defaults. Launch at login is not affected.", @"Alert message");
    [alert addButtonWithTitle:NSLocalizedString(@"Restore Defaults", @"Button")];
    [alert addButtonWithTitle:NSLocalizedString(@"Cancel", @"Button")];
    if ([alert runModal] != NSAlertFirstButtonReturn) {
        return;
    }
    [SQAPreferences resetToDefaults];
    [self reloadFromPreferences];
}

#pragma mark - Apps actions

- (void)modeChanged:(NSButton *)sender {
    BOOL onlyList = sender.tag == 1;
    _modeAllRadio.state = onlyList ? NSControlStateValueOff : NSControlStateValueOn;
    _modeOnlyRadio.state = onlyList ? NSControlStateValueOn : NSControlStateValueOff;
    [SQAPreferences setInvertList:onlyList];
}

- (void)addRunningApplication:(id)sender {
    if (_activePicker) {
        return;
    }
    SQAApplicationPickerController *picker = [[SQAApplicationPickerController alloc] init];
    _activePicker = picker;
    __weak typeof(self) weakSelf = self;
    [picker beginSheetForWindow:self.window completion:^(NSArray<SQAAppEntry *> * _Nullable entries) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        strongSelf->_activePicker = nil;
        if (entries.count == 0) {
            return;
        }
        for (SQAAppEntry *entry in entries) {
            [SQAPreferences addWhitelistBundleIdentifier:entry.bundleIdentifier];
        }
        [strongSelf reloadApps];
    }];
}

- (void)chooseApplicationFromFinder:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = YES;
    panel.treatsFilePackagesAsDirectories = NO;
    panel.allowedContentTypes = @[UTTypeApplicationBundle];
    panel.prompt = NSLocalizedString(@"Add", @"Button");
    panel.message = NSLocalizedString(@"Choose an app to add to the list", @"Open panel message");

    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result == NSModalResponseOK) {
            [self addApplicationsAtURLs:panel.URLs];
        }
    }];
}

- (void)addApplicationsAtURLs:(NSArray<NSURL *> *)urls {
    NSMutableArray<NSString *> *missingNames = [NSMutableArray array];
    BOOL changed = NO;
    for (NSURL *url in urls) {
        NSBundle *bundle = [NSBundle bundleWithURL:url];
        NSString *bundleIdentifier = bundle.bundleIdentifier;
        if (bundleIdentifier.length == 0) {
            NSString *name = url.URLByDeletingPathExtension.lastPathComponent ?: url.path;
            [missingNames addObject:name];
            continue;
        }
        NSArray<NSString *> *before = [SQAPreferences whitelist];
        if (![before containsObject:bundleIdentifier]) {
            [SQAPreferences addWhitelistBundleIdentifier:bundleIdentifier];
            changed = YES;
        }
    }
    if (changed) {
        [self reloadApps];
    }
    for (NSString *name in missingNames) {
        [_dialogs informMissingBundleIdentifierForApplicationName:name];
    }
}

- (void)removeSelectedApps:(id)sender {
    NSIndexSet *selection = _tableView.selectedRowIndexes;
    if (selection.count == 0) {
        return;
    }
    NSMutableArray<NSString *> *bundleIdentifiers = [NSMutableArray array];
    [selection enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) {
        (void)stop;
        if (idx < self->_appEntries.count) {
            [bundleIdentifiers addObject:self->_appEntries[idx].bundleIdentifier];
        }
    }];
    [SQAPreferences removeWhitelistBundleIdentifiers:bundleIdentifiers];
    [self reloadApps];
}

#pragma mark - Table data source / delegate

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)_appEntries.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)_appEntries.count) {
        return nil;
    }
    SQAAppEntry *entry = _appEntries[(NSUInteger)row];
    if ([tableColumn.identifier isEqualToString:@"app"]) {
        NSTableCellView *cell = SQAMakeAppCell(tableView, YES);
        cell.imageView.image = entry.icon;
    cell.textField.stringValue = entry.missing ? [NSString stringWithFormat:NSLocalizedString(@"%@ (not found)", @"Missing app label"), entry.name] : entry.name;
        cell.textField.textColor = entry.missing ? NSColor.secondaryLabelColor : NSColor.labelColor;
        return cell;
    }

    NSTableCellView *cell = SQAMakeAppCell(tableView, NO);
    cell.textField.stringValue = entry.bundleIdentifier;
    return cell;
}

@end
