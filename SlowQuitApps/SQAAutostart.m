@import AppKit;
@import ServiceManagement;
#import "SQAAutostart.h"

static NSString *const SQALauncherBundleIdentifier = @"com.leo7guo.SlowQuitAppsLauncher";

@implementation SQAAutostart

+ (BOOL)isLauncherRunning {
    for (NSRunningApplication *app in [[NSWorkspace sharedWorkspace] runningApplications]) {
        if ([app.bundleIdentifier isEqualToString:SQALauncherBundleIdentifier]) {
            return YES;
        }
    }
    return NO;
}

+ (BOOL)isEnabled {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    CFArrayRef jobs = SMCopyAllJobDictionaries(kSMDomainUserLaunchd);
#pragma clang diagnostic pop
    if (!jobs) {
        return [self isLauncherRunning];
    }

    NSArray *jobDictionaries = (__bridge_transfer NSArray *)jobs;
    for (NSDictionary *job in jobDictionaries) {
        if (![job isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        if ([job[@"Label"] isEqualToString:SQALauncherBundleIdentifier]) {
            return YES;
        }
    }
    return NO;
}

+ (BOOL)setEnabled:(BOOL)enabled {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return SMLoginItemSetEnabled((__bridge CFStringRef)SQALauncherBundleIdentifier, enabled ? true : false);
#pragma clang diagnostic pop
}

+ (BOOL)enable {
    return [self setEnabled:YES];
}

+ (BOOL)disable {
    return [self setEnabled:NO];
}

@end
