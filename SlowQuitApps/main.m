#import <Cocoa/Cocoa.h>
#import "SQAAppDelegate.h"
#import "SQAPreferences.h"

int main(int argc, const char * argv[]) {
    (void)argc;
    (void)argv;
    @autoreleasepool {
        // Carry over settings from the pre-fork domain before anything reads
        // preferences.
        [SQAPreferences migrateLegacyPreferences];
        NSApplication *application = [NSApplication sharedApplication];
        SQAAppDelegate *delegate = [[SQAAppDelegate alloc] init];
        application.delegate = delegate;
        [application run];
    }
    return 0;
}