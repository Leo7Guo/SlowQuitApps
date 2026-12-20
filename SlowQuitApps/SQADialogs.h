@import Foundation;

NS_ASSUME_NONNULL_BEGIN

@interface SQADialogs : NSObject

- (BOOL)promptToOpenAccessibilitySettings;
- (void)informHotkeyRegistrationFailure;
- (void)informAutostartFailure;
- (void)informMissingBundleIdentifierForApplicationName:(nullable NSString *)appName;

@end

NS_ASSUME_NONNULL_END