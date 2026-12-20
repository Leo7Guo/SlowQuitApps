@import Foundation;

NS_ASSUME_NONNULL_BEGIN

extern NSNotificationName const SQAPreferencesDidChangeNotification;
extern const NSInteger SQADelayMinimumMilliseconds;
extern const NSInteger SQADelayMaximumMilliseconds;

@interface SQAPreferences : NSObject

+ (NSInteger)delay;
+ (void)setDelay:(NSInteger)milliseconds;

+ (NSArray<NSString *> *)whitelist;
+ (void)setWhitelist:(NSArray<NSString *> *)bundleIdentifiers;
+ (void)addWhitelistBundleIdentifier:(NSString *)bundleIdentifier;
+ (void)removeWhitelistBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers;

+ (BOOL)invertList;
+ (void)setInvertList:(BOOL)invert;

+ (BOOL)displayOverlay;
+ (void)setDisplayOverlay:(BOOL)display;

+ (BOOL)paused;
+ (void)setPaused:(BOOL)paused;

+ (void)migrateLegacyPreferences;

+ (BOOL)statusItemHidden;
+ (void)setStatusItemHidden:(BOOL)hidden;

+ (BOOL)disableAutostart;

+ (nullable NSString *)languageOverride;
+ (void)setLanguageOverride:(nullable NSString *)languageIdentifier;

+ (void)resetToDefaults;

@end

NS_ASSUME_NONNULL_END