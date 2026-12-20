#import "SQAPreferences.h"

NSNotificationName const SQAPreferencesDidChangeNotification = @"SQAPreferencesDidChangeNotification";
const NSInteger SQADelayMinimumMilliseconds = 100;
const NSInteger SQADelayMaximumMilliseconds = 10000;

static NSString *const SQADelayKey = @"delay";
static NSString *const SQAWhitelistKey = @"whitelist";
static NSString *const SQAInvertListKey = @"invertList";
static NSString *const SQADisplayOverlayKey = @"displayOverlay";
static NSString *const SQAPausedKey = @"paused";
static NSString *const SQAStatusItemHiddenKey = @"statusItemHidden";
static NSString *const SQADisableAutostartKey = @"disableAutostart";
static NSString *const SQAAppleLanguagesKey = @"AppleLanguages";

// Settings live in this dedicated domain so they survive Bundle ID changes.
static NSString *const SQAStoreSuiteName = @"com.leo7guo.SlowQuitApps";
// Domain used before the fork adopted its own Bundle ID.
static NSString *const SQALegacySuiteName = @"com.dteoh.SlowQuitApps";
static NSString *const SQALegacyMigrationKey = @"legacyPreferencesMigrated";

@implementation SQAPreferences

+ (NSUserDefaults *)defaults {
    static NSUserDefaults *defaults;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSUserDefaults *store = [[NSUserDefaults alloc] initWithSuiteName:SQAStoreSuiteName];
        if (!store) {
            store = [NSUserDefaults standardUserDefaults];
        }
        NSDictionary *registered = @{
            SQADelayKey: @1000,
            SQAWhitelistKey: @[],
            SQAInvertListKey: @NO,
            SQADisplayOverlayKey: @YES,
            SQAPausedKey: @NO,
            SQADisableAutostartKey: @NO
        };
        [store registerDefaults:registered];
        defaults = store;
    });
    return defaults;
}

+ (void)migrateLegacyPreferences {
    NSUserDefaults *store = [self defaults];
    if ([store boolForKey:SQALegacyMigrationKey]) {
        return;
    }
    NSUserDefaults *legacy = [[NSUserDefaults alloc] initWithSuiteName:SQALegacySuiteName];
    for (NSString *key in @[SQADelayKey, SQAWhitelistKey, SQAInvertListKey,
                            SQADisplayOverlayKey, SQAPausedKey,
                            SQAStatusItemHiddenKey, SQADisableAutostartKey,
                            SQAAppleLanguagesKey]) {
        id value = [legacy objectForKey:key];
        if (value != nil) {
            [store setObject:value forKey:key];
        }
    }
    // Launch-at-login is registered under the old launcher identifier and
    // cannot be carried over; the user re-toggles it once in Settings.
    [store setBool:YES forKey:SQALegacyMigrationKey];
}

+ (NSInteger)clampedDelay:(NSInteger)delay {
    if (delay < SQADelayMinimumMilliseconds) {
        return SQADelayMinimumMilliseconds;
    }
    if (delay > SQADelayMaximumMilliseconds) {
        return SQADelayMaximumMilliseconds;
    }
    return delay;
}

+ (void)notifyDidChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:SQAPreferencesDidChangeNotification object:self];
}

+ (NSInteger)delay {
    NSInteger delay = [[self defaults] integerForKey:SQADelayKey];
    return [self clampedDelay:delay];
}

+ (void)setDelay:(NSInteger)milliseconds {
    [[self defaults] setInteger:[self clampedDelay:milliseconds] forKey:SQADelayKey];
    [self notifyDidChange];
}

+ (NSArray<NSString *> *)sanitizedWhitelist:(NSArray *)raw {
    NSMutableArray<NSString *> *result = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id item in raw) {
        if (![item isKindOfClass:[NSString class]]) {
            continue;
        }
        NSString *bundleIdentifier = (NSString *)item;
        if (bundleIdentifier.length == 0 || [seen containsObject:bundleIdentifier]) {
            continue;
        }
        [seen addObject:bundleIdentifier];
        [result addObject:bundleIdentifier];
    }
    return result;
}

+ (NSArray<NSString *> *)whitelist {
    NSArray *raw = [[self defaults] arrayForKey:SQAWhitelistKey];
    return [self sanitizedWhitelist:raw ?: @[]];
}

+ (void)setWhitelist:(NSArray<NSString *> *)bundleIdentifiers {
    NSArray<NSString *> *sanitized = [self sanitizedWhitelist:bundleIdentifiers ?: @[]];
    [[self defaults] setObject:sanitized forKey:SQAWhitelistKey];
    [self notifyDidChange];
}

+ (void)addWhitelistBundleIdentifier:(NSString *)bundleIdentifier {
    if (bundleIdentifier.length == 0) {
        return;
    }
    NSMutableArray<NSString *> *list = [[self whitelist] mutableCopy];
    if ([list containsObject:bundleIdentifier]) {
        return;
    }
    [list addObject:bundleIdentifier];
    [self setWhitelist:list];
}

+ (void)removeWhitelistBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers {
    if (bundleIdentifiers.count == 0) {
        return;
    }
    NSMutableArray<NSString *> *list = [[self whitelist] mutableCopy];
    [list removeObjectsInArray:bundleIdentifiers];
    [self setWhitelist:list];
}

+ (BOOL)invertList {
    return [[self defaults] boolForKey:SQAInvertListKey];
}

+ (void)setInvertList:(BOOL)invert {
    [[self defaults] setBool:invert forKey:SQAInvertListKey];
    [self notifyDidChange];
}

+ (BOOL)displayOverlay {
    return [[self defaults] boolForKey:SQADisplayOverlayKey];
}

+ (void)setDisplayOverlay:(BOOL)display {
    [[self defaults] setBool:display forKey:SQADisplayOverlayKey];
    [self notifyDidChange];
}

+ (BOOL)paused {
    return [[self defaults] boolForKey:SQAPausedKey];
}

+ (void)setPaused:(BOOL)paused {
    [[self defaults] setBool:paused forKey:SQAPausedKey];
    [self notifyDidChange];
}

+ (BOOL)statusItemHidden {
    return [[self defaults] boolForKey:SQAStatusItemHiddenKey];
}

+ (void)setStatusItemHidden:(BOOL)hidden {
    [[self defaults] setBool:hidden forKey:SQAStatusItemHiddenKey];
    [self notifyDidChange];
}

+ (BOOL)disableAutostart {
    return [[self defaults] boolForKey:SQADisableAutostartKey];
}

+ (nullable NSString *)languageOverride {
    NSArray *languages = [[self defaults] arrayForKey:SQAAppleLanguagesKey];
    return languages.firstObject;
}

+ (void)setLanguageOverride:(nullable NSString *)languageIdentifier {
    NSUserDefaults *defaults = [self defaults];
    if (languageIdentifier.length == 0) {
        [defaults removeObjectForKey:SQAAppleLanguagesKey];
    } else {
        [defaults setObject:@[languageIdentifier] forKey:SQAAppleLanguagesKey];
    }
    [self notifyDidChange];
}

+ (void)resetToDefaults {
    NSUserDefaults *defaults = [self defaults];
    [defaults removeObjectForKey:SQADelayKey];
    [defaults removeObjectForKey:SQAWhitelistKey];
    [defaults removeObjectForKey:SQAInvertListKey];
    [defaults removeObjectForKey:SQADisplayOverlayKey];
    [defaults removeObjectForKey:SQAPausedKey];
    [defaults removeObjectForKey:SQAStatusItemHiddenKey];
    [defaults removeObjectForKey:SQADisableAutostartKey];
    [defaults removeObjectForKey:SQAAppleLanguagesKey];
    [self notifyDidChange];
}

@end
