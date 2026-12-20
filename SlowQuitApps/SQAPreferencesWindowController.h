@import Cocoa;

NS_ASSUME_NONNULL_BEGIN

@interface SQAPreferencesWindowController : NSWindowController

- (instancetype)init;
- (void)refreshPermissionStatus;
- (void)reloadFromPreferences;

@end

NS_ASSUME_NONNULL_END