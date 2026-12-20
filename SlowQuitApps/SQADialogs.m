@import Cocoa;
#import "SQADialogs.h"

@implementation SQADialogs

- (BOOL)promptToOpenAccessibilitySettings {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleInformational;
    alert.messageText = NSLocalizedString(@"SlowQuitApps needs Accessibility permission", @"");
    alert.informativeText = NSLocalizedString(@"SlowQuitApps needs to monitor the keyboard and intercept ⌘Q to delay quitting apps.\n\nOpen System Settings → Privacy & Security → Accessibility (named \"Device Control and Data Access\" on macOS 26), find SlowQuitApps in the list, and turn it on. The change takes effect immediately; no restart is needed.\n\nIf SlowQuitApps is already listed but the switch has no effect (a stale record from an earlier install or rebuild), select it and click \"−\" to remove it, then click \"+\" to add the current SlowQuitApps.app again and turn it on.", @"");
    [alert addButtonWithTitle:NSLocalizedString(@"Open System Settings", @"")];
    [alert addButtonWithTitle:NSLocalizedString(@"Later", @"")];
    return [alert runModal] == NSAlertFirstButtonReturn;
}

- (void)informHotkeyRegistrationFailure {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = NSLocalizedString(@"Unable to monitor ⌘Q", @"");
    alert.informativeText = NSLocalizedString(@"SlowQuitApps could not register a global keyboard monitor. Make sure Accessibility permission is granted, then enable it in Settings and try again.", @"");
    [alert addButtonWithTitle:NSLocalizedString(@"OK", @"")];
    [alert runModal];
}

- (void)informAutostartFailure {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = NSLocalizedString(@"Unable to change \"Launch at Login\"", @"");
    alert.informativeText = NSLocalizedString(@"The system rejected the login item registration. Make sure the app is in a stable location (preferably /Applications), then check System Settings → General → Login Items.", @"");
    [alert addButtonWithTitle:NSLocalizedString(@"OK", @"")];
    [alert runModal];
}

- (void)informMissingBundleIdentifierForApplicationName:(NSString *)appName {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = NSLocalizedString(@"Unable to add this app", @"");
    alert.informativeText = [NSString stringWithFormat:NSLocalizedString(@"\"%@\" has no valid Bundle ID and cannot be used as a per-app rule.", @""), appName ?: NSLocalizedString(@"Selected app", @"")];
    [alert addButtonWithTitle:NSLocalizedString(@"OK", @"")];
    [alert runModal];
}

@end