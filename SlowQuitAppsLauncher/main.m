#import <Cocoa/Cocoa.h>

@interface SQALauncherDelegate : NSObject <NSApplicationDelegate>
@end

@implementation SQALauncherDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    BOOL alreadyRunning = NO;
    for (NSRunningApplication *app in [[NSWorkspace sharedWorkspace] runningApplications]) {
        if ([app.bundleIdentifier isEqualToString:@"com.leo7guo.SlowQuitApps"]) {
            alreadyRunning = YES;
            break;
        }
    }
    if (alreadyRunning) {
        return;
    }

    // SlowQuitAppsLauncher.app lives at:
    //   SlowQuitApps.app/Contents/Library/LoginItems/SlowQuitAppsLauncher.app
    NSURL *path = NSBundle.mainBundle.bundleURL;
    for (int i = 0; i < 4; i++) {
        path = [path URLByDeletingLastPathComponent];
    }

    NSWorkspaceOpenConfiguration *configuration = [NSWorkspaceOpenConfiguration configuration];
    configuration.activates = NO;
    // Tell the main app it was started at login, so it never surfaces the
    // Settings window, even when the menu bar icon is hidden.
    configuration.arguments = @[@"--login-launch"];
    [[NSWorkspace sharedWorkspace] openApplicationAtURL:path
                                          configuration:configuration
                                      completionHandler:nil];
}

@end

int main(int argc, const char * argv[]) {
    (void)argc;
    (void)argv;
    @autoreleasepool {
        NSApplication *application = [NSApplication sharedApplication];
        SQALauncherDelegate *delegate = [[SQALauncherDelegate alloc] init];
        application.delegate = delegate;
        [application run];
    }
    return 0;
}
