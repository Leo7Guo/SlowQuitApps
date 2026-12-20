#import <Cocoa/Cocoa.h>
#import "SQAAppDelegate.h"

int main(int argc, const char * argv[]) {
    (void)argc;
    (void)argv;
    @autoreleasepool {
        NSApplication *application = [NSApplication sharedApplication];
        SQAAppDelegate *delegate = [[SQAAppDelegate alloc] init];
        application.delegate = delegate;
        [application run];
    }
    return 0;
}