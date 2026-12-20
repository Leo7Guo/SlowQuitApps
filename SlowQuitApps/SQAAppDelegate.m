@import Carbon;
@import ApplicationServices;
@import Cocoa;
#import "SQAAppDelegate.h"
#import "SQADialogs.h"
#import "SQAAutostart.h"
#import "SQAOverlayWindowController.h"
#import "SQAPreferences.h"
#import "SQAPreferencesWindowController.h"
#import "SQAQResolver.h"

@interface SQAAppDelegate () <NSMenuDelegate> {
@private
    id<SQAOverlayViewInterface> _overlayView;
    CFMachPortRef _eventTapPort;
    CFRunLoopSourceRef _eventRunLoopSource;
    CGKeyCode _quitKeyCode;

    BOOL _commandDown;
    BOOL _sessionActive;
    BOOL _swallowQUp;
    pid_t _targetPID;
    NSRunningApplication *_targetApp;
    NSTimer *_holdTimer;
    CFTimeInterval _sessionStart;
    NSTimeInterval _sessionDuration;

    NSStatusItem *_statusItem;
    NSMenuItem *_toggleItem;
    NSMenuItem *_permissionItem;
    SQAPreferencesWindowController *_preferencesController;
    SQADialogs *_dialogs;

    NSTimer *_permissionTimer;
    BOOL _accessibilityPromptShown;
    BOOL _hotkeyFailureReported;
}
@end

@implementation SQAAppDelegate

- (instancetype)init {
    self = [super init];
    if (!self) {
        return nil;
    }
    _dialogs = [[SQADialogs alloc] init];
    _quitKeyCode = kVK_ANSI_Q;
    return self;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    _overlayView = [[SQAOverlayWindowController alloc] init];

    // Command line entry points:
    //   SlowQuitApps --preferences   open the Settings window
    //   SlowQuitApps --login-launch  set by the login-item helper: start silently
    NSArray *arguments = [[NSProcessInfo processInfo] arguments];
    BOOL loginLaunch = [arguments containsObject:@"--login-launch"];

    if (![SQAPreferences statusItemHidden]) {
        [self buildStatusItem];
        // Render the icon right away; the Accessibility prompt below runs a
        // modal alert that would otherwise delay the first icon update.
        [self updateStatusItem];
    }

    // A manual launch must always surface the Settings window when the menu
    // bar icon is hidden, otherwise there is no way back into the app.
    if ([arguments containsObject:@"--preferences"] ||
        (!loginLaunch && [SQAPreferences statusItemHidden])) {
        [self openPreferences:nil];
    }

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(preferencesDidChange:)
                                                 name:SQAPreferencesDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(applicationDidBecomeActive:)
                                                 name:NSApplicationDidBecomeActiveNotification
                                               object:nil];

    if ([SQAPreferences disableAutostart]) {
        [SQAAutostart disable];
    }

    BOOL trusted = [self isAccessibilityTrustedPrompting:YES];
    if (trusted) {
        if (![self installEventTap] && !_hotkeyFailureReported) {
            _hotkeyFailureReported = YES;
            [_dialogs informHotkeyRegistrationFailure];
        }
    } else {
        [self startPermissionTimer];
        if (!_accessibilityPromptShown) {
            _accessibilityPromptShown = YES;
            [NSApp activateIgnoringOtherApps:YES];
            if ([_dialogs promptToOpenAccessibilitySettings]) {
                [self openAccessibilitySettings:nil];
            }
        }
    }

    [self updateStatusItem];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_permissionTimer invalidate];
    [_holdTimer invalidate];

    if (_eventTapPort) {
        CGEventTapEnable(_eventTapPort, false);
    }
    if (_eventRunLoopSource) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), _eventRunLoopSource, kCFRunLoopCommonModes);
        CFRelease(_eventRunLoopSource);
        _eventRunLoopSource = NULL;
    }
    if (_eventTapPort) {
        CFRelease(_eventTapPort);
        _eventTapPort = NULL;
    }
}

- (BOOL)applicationSupportsSecureRestorableState:(NSApplication *)app {
    return YES;
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    [self openPreferences:nil];
    return YES;
}

#pragma mark - Menu bar

- (void)buildStatusItem {
    _statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];

    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"SlowQuitApps"];
    menu.autoenablesItems = NO;
    menu.delegate = self;

    _toggleItem = [[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Pause delay", @"") action:@selector(togglePaused:) keyEquivalent:@""];
    _toggleItem.target = self;
    [menu addItem:_toggleItem];

    NSMenuItem *preferencesItem = [[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Settings…", @"") action:@selector(openPreferences:) keyEquivalent:@","];
    preferencesItem.target = self;
    [menu addItem:preferencesItem];

    _permissionItem = [[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Accessibility Permission…", @"") action:@selector(openAccessibilitySettings:) keyEquivalent:@""];
    _permissionItem.target = self;
    [menu addItem:_permissionItem];

    NSMenuItem *hideIconItem = [[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Hide Menu Bar Icon", @"") action:@selector(hideMenuBarIcon:) keyEquivalent:@""];
    hideIconItem.target = self;
    [menu addItem:hideIconItem];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Quit SlowQuitApps", @"") action:@selector(quitApplication:) keyEquivalent:@"q"];
    quitItem.target = self;
    [menu addItem:quitItem];

    _statusItem.menu = menu;
}

- (void)updateStatusItem {
    if (!_statusItem) {
        return;
    }

    BOOL paused = [SQAPreferences paused];
    BOOL trusted = AXIsProcessTrusted();
    NSString *symbolName = paused ? @"pause.fill" : @"hand.raised.fill";
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:@"SlowQuitApps"];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:15 weight:NSFontWeightRegular];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    image.template = YES;

    if (image) {
        _statusItem.button.image = image;
        _statusItem.button.imagePosition = NSImageOnly;
        _statusItem.button.title = @"";
    } else {
        _statusItem.button.image = nil;
        _statusItem.button.title = paused ? @"SQ⏸" : @"SQ";
    }

    NSString *tooltip;
    if (!trusted) {
        tooltip = NSLocalizedString(@"SlowQuitApps: Accessibility permission required", @"");
    } else if (paused) {
        tooltip = NSLocalizedString(@"SlowQuitApps: delay paused", @"");
    } else if (!_eventTapPort) {
        tooltip = NSLocalizedString(@"SlowQuitApps: keyboard monitor not ready", @"");
    } else {
        tooltip = NSLocalizedString(@"SlowQuitApps: hold ⌘Q to delay quitting", @"");
    }
    _statusItem.button.toolTip = tooltip;

    _toggleItem.title = NSLocalizedString(paused ? @"Resume delay" : @"Pause delay", @"");
    _permissionItem.title = NSLocalizedString(trusted ? @"Accessibility Permission: Authorized" : @"Accessibility Permission: Not Authorized…", @"");
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [self refreshRuntimeState];
}

- (void)refreshRuntimeState {
    if (AXIsProcessTrusted() && !_eventTapPort) {
        [self stopPermissionTimer];
        if ([self installEventTap]) {
            _hotkeyFailureReported = NO;
            [_preferencesController refreshPermissionStatus];
        }
    }
    [self updateStatusItem];
}

- (void)togglePaused:(id)sender {
    [SQAPreferences setPaused:![SQAPreferences paused]];
}

- (void)hideMenuBarIcon:(id)sender {
    // Wait until the status item menu has finished tracking before hiding the
    // icon and surfacing the Settings window.
    [self performSelector:@selector(hideMenuBarIconAfterMenuCloses) withObject:nil afterDelay:0.0];
}

- (void)hideMenuBarIconAfterMenuCloses {
    [SQAPreferences setStatusItemHidden:YES];
    [self openPreferences:nil];
}

- (void)openPreferences:(id)sender {
    if (!_preferencesController) {
        _preferencesController = [[SQAPreferencesWindowController alloc] init];
    }
    [NSApp activateIgnoringOtherApps:YES];
    [_preferencesController showWindow:nil];
    [_preferencesController.window makeKeyAndOrderFront:nil];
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

- (void)quitApplication:(id)sender {
    [NSApp terminate:nil];
}

#pragma mark - Preferences / permission

- (void)preferencesDidChange:(NSNotification *)notification {
    if (_sessionActive) {
        [self cancelHoldSession];
    }
    BOOL iconHidden = [SQAPreferences statusItemHidden];
    if (iconHidden && _statusItem) {
        [[NSStatusBar systemStatusBar] removeStatusItem:_statusItem];
        _statusItem = nil;
        _toggleItem = nil;
        _permissionItem = nil;
    } else if (!iconHidden && !_statusItem) {
        [self buildStatusItem];
    }
    if (AXIsProcessTrusted() && !_eventTapPort) {
        [self stopPermissionTimer];
        [self installEventTap];
    }
    [self updateStatusItem];
    [_preferencesController refreshPermissionStatus];
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
    [self refreshRuntimeState];
    [_preferencesController refreshPermissionStatus];
}

- (BOOL)isAccessibilityTrustedPrompting:(BOOL)prompt {
    NSDictionary *options = @{(__bridge id)kAXTrustedCheckOptionPrompt: @(prompt)};
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
}

- (void)startPermissionTimer {
    if (_permissionTimer) {
        return;
    }
    _permissionTimer = [NSTimer timerWithTimeInterval:1.0
                                               target:self
                                             selector:@selector(permissionTimerFired:)
                                             userInfo:nil
                                              repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:_permissionTimer forMode:NSRunLoopCommonModes];
}

- (void)stopPermissionTimer {
    [_permissionTimer invalidate];
    _permissionTimer = nil;
}

- (void)permissionTimerFired:(NSTimer *)timer {
    if (!AXIsProcessTrusted()) {
        return;
    }
    [self stopPermissionTimer];
    if (!_eventTapPort && [self installEventTap]) {
        _hotkeyFailureReported = NO;
        [_preferencesController refreshPermissionStatus];
        [self updateStatusItem];
    }
}

#pragma mark - Event tap

- (BOOL)installEventTap {
    if (_eventTapPort) {
        return YES;
    }
    if (!AXIsProcessTrusted()) {
        return NO;
    }

    SQAQResolver *resolver = [[SQAQResolver alloc] init];
    _quitKeyCode = [resolver keyCode];

    CGEventMask eventMask = CGEventMaskBit(kCGEventFlagsChanged) |
                            CGEventMaskBit(kCGEventKeyDown) |
                            CGEventMaskBit(kCGEventKeyUp);
    CFMachPortRef port = CGEventTapCreate(kCGHIDEventTap,
                                          kCGHeadInsertEventTap,
                                          kCGEventTapOptionDefault,
                                          eventMask,
                                          &SQAHIDEventCallback,
                                          (__bridge void *)self);
    if (!port) {
        return NO;
    }

    CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0);
    if (!source) {
        CFRelease(port);
        return NO;
    }

    CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
    CGEventTapEnable(port, true);

    _eventTapPort = port;
    _eventRunLoopSource = source;
    _commandDown = NO;
    _swallowQUp = NO;

    return YES;
}

- (void)eventTapWasDisabled {
    if (_eventTapPort) {
        CGEventTapEnable(_eventTapPort, true);
    }
    _swallowQUp = NO;
    if (_sessionActive) {
        [self cancelHoldSession];
    }
}

- (CGEventRef)handleEvent:(CGEventRef)event type:(CGEventType)type {
    uint64_t flags = CGEventGetFlags(event);
    BOOL command = (flags & kCGEventFlagMaskCommand) != 0;
    BOOL control = (flags & kCGEventFlagMaskControl) != 0;

    if (type == kCGEventFlagsChanged) {
        _commandDown = command;
        if (_sessionActive && !command) {
            [self cancelHoldSession];
        }
        return event;
    }

    if (type != kCGEventKeyDown && type != kCGEventKeyUp) {
        return event;
    }

    _commandDown = command;
    CGKeyCode keyCode = (CGKeyCode)CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    BOOL isQuitKey = (keyCode == _quitKeyCode);

    if (type == kCGEventKeyUp) {
        if (isQuitKey && _swallowQUp) {
            _swallowQUp = NO;
            if (_sessionActive) {
                [self cancelHoldSession];
            }
            return NULL;
        }
        return event;
    }

    // Key down.
    if (_sessionActive) {
        if (isQuitKey) {
            // Auto-repeat while the user keeps holding ⌘Q.
            return NULL;
        }
        [self cancelHoldSession];
        return event;
    }

    if (isQuitKey && command && !control) {
        BOOL isRepeat = CGEventGetIntegerValueField(event, kCGKeyboardEventAutorepeat) != 0;
        if (!isRepeat && [self shouldHandleCmdQ]) {
            [self beginHoldSession];
            return NULL;
        }
    }

    return event;
}

- (BOOL)isCommandKeyPhysicallyDown {
    CGEventSourceStateID state = kCGEventSourceStateHIDSystemState;
    return CGEventSourceKeyState(state, kVK_Command) ||
           CGEventSourceKeyState(state, kVK_RightCommand);
}

- (void)beginHoldSession {
    NSRunningApplication *app = findActiveApp();
    if (!app) {
        _swallowQUp = NO;
        return;
    }

    _targetApp = app;
    _targetPID = app.processIdentifier;
    _sessionActive = YES;
    _swallowQUp = YES;
    _sessionStart = CACurrentMediaTime();
    _sessionDuration = (NSTimeInterval)[SQAPreferences delay] / 1000.0;

    if ([SQAPreferences displayOverlay]) {
        [_overlayView resetOverlay];
        [_overlayView showOverlay:_sessionDuration withTitle:app.localizedName ?: @""];
    }

    _holdTimer = [NSTimer timerWithTimeInterval:0.02
                                         target:self
                                       selector:@selector(holdTimerFired:)
                                       userInfo:nil
                                        repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:_holdTimer forMode:NSRunLoopCommonModes];
}

- (void)holdTimerFired:(NSTimer *)timer {
    if (!_sessionActive) {
        return;
    }

    // Q key events are swallowed while a session is active, so the HID key
    // state for Q is not reliable here. Q release is handled by key-up events;
    // only the Command modifier state is checked from the hardware.
    if (![self isCommandKeyPhysicallyDown]) {
        [self cancelHoldSession];
        return;
    }

    NSRunningApplication *activeApp = findActiveApp();
    if (!activeApp || activeApp.processIdentifier != _targetPID) {
        [self cancelHoldSession];
        return;
    }

    CFTimeInterval elapsed = CACurrentMediaTime() - _sessionStart;
    if (elapsed >= _sessionDuration) {
        [self completeHoldSession];
    }
}

- (void)stopHoldTimerAndHideOverlay {
    _sessionActive = NO;
    [_holdTimer invalidate];
    _holdTimer = nil;
    [_overlayView hideOverlay];
    [_overlayView resetOverlay];
    _targetApp = nil;
    _targetPID = 0;
}

- (void)cancelHoldSession {
    [self stopHoldTimerAndHideOverlay];
}

- (void)completeHoldSession {
    NSRunningApplication *app = _targetApp;
    pid_t targetPID = _targetPID;
    [self stopHoldTimerAndHideOverlay];

    NSRunningApplication *activeApp = findActiveApp();
    if (app && !app.terminated && activeApp && activeApp.processIdentifier == targetPID) {
        [app terminate];
    }
}

- (BOOL)shouldHandleCmdQ {
    if ([SQAPreferences paused]) {
        return NO;
    }

    NSRunningApplication *activeApp = findActiveApp();
    if (!activeApp) {
        return NO;
    }
    NSString *bundleIdentifier = activeApp.bundleIdentifier;
    if (bundleIdentifier.length == 0) {
        return NO;
    }
    if ([bundleIdentifier isEqualToString:@"com.apple.finder"]) {
        return NO;
    }
    if ([bundleIdentifier isEqualToString:NSBundle.mainBundle.bundleIdentifier]) {
        return NO;
    }

    BOOL invertList = [SQAPreferences invertList];
    BOOL inList = [[SQAPreferences whitelist] containsObject:bundleIdentifier];
    if (invertList) {
        return inList;
    }
    return !inList;
}

static NSRunningApplication *findActiveApp(void) {
    return [[NSWorkspace sharedWorkspace] menuBarOwningApplication];
}

static CGEventRef SQAHIDEventCallback(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *userInfo) {
    (void)proxy;
    SQAAppDelegate *delegate = (__bridge SQAAppDelegate *)userInfo;

    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        [delegate eventTapWasDisabled];
        return event;
    }

    if (type != kCGEventFlagsChanged && type != kCGEventKeyDown && type != kCGEventKeyUp) {
        return event;
    }

    return [delegate handleEvent:event type:type];
}

@end