#import "SQAOverlayWindowController.h"
#import "SQAOverlayView.h"

@interface SQAOverlayWindowController () {
@private
    SQAOverlayView *overlayView;
    NSTextField *titleView;
}
@end

@implementation SQAOverlayWindowController

- (instancetype)init {
    self = [super initWithWindow:nil];
    if (!self) {
        return nil;
    }

    // 240 = 200 (actual width of bar) + 20 (padding) + (20 padding).
    // 20 is defined in the internals of SQAOverlayView.
    const CGFloat overlaySize = 240;
    overlayView = [[SQAOverlayView alloc] initWithFrame:NSMakeRect(0, 0, overlaySize, overlaySize)];
    overlayView.translatesAutoresizingMaskIntoConstraints = NO;

    titleView = [NSTextField labelWithString:@""];
    titleView.editable = NO;
    titleView.selectable = NO;
    titleView.alignment = NSTextAlignmentCenter;
    titleView.font = [NSFont labelFontOfSize:18];
    titleView.textColor = NSColor.labelColor;
    titleView.lineBreakMode = NSLineBreakByTruncatingTail;
    titleView.translatesAutoresizingMaskIntoConstraints = NO;

    NSVisualEffectView *titleFxView = [[NSVisualEffectView alloc] init];
    titleFxView.translatesAutoresizingMaskIntoConstraints = NO;
    titleFxView.wantsLayer = YES;
    titleFxView.layer.masksToBounds = YES;
    titleFxView.layer.cornerRadius = 4;
    titleFxView.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    titleFxView.material = NSVisualEffectMaterialSheet;
    titleFxView.state = NSVisualEffectStateActive;
    [titleFxView addSubview:titleView];

    NSStackView *stackView = [NSStackView stackViewWithViews:@[overlayView, titleFxView]];
    stackView.translatesAutoresizingMaskIntoConstraints = NO;
    stackView.orientation = NSUserInterfaceLayoutOrientationVertical;
    stackView.alignment = NSLayoutAttributeCenterX;
    stackView.spacing = 0;
    stackView.detachesHiddenViews = YES;

    NSView *contentView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 260, 290)];
    [contentView addSubview:stackView];

    [NSLayoutConstraint activateConstraints:@[
        [overlayView.widthAnchor constraintEqualToConstant:overlaySize],
        [overlayView.heightAnchor constraintEqualToConstant:overlaySize],

        [titleView.leadingAnchor constraintEqualToAnchor:titleFxView.leadingAnchor constant:4],
        [titleView.trailingAnchor constraintEqualToAnchor:titleFxView.trailingAnchor constant:-4],
        [titleView.topAnchor constraintEqualToAnchor:titleFxView.topAnchor constant:2],
        [titleView.bottomAnchor constraintEqualToAnchor:titleFxView.bottomAnchor constant:-2],
        [titleView.widthAnchor constraintLessThanOrEqualToConstant:240],

        [stackView.centerXAnchor constraintEqualToAnchor:contentView.centerXAnchor],
        [stackView.centerYAnchor constraintEqualToAnchor:contentView.centerYAnchor],
        [stackView.leadingAnchor constraintGreaterThanOrEqualToAnchor:contentView.leadingAnchor constant:10],
        [stackView.trailingAnchor constraintLessThanOrEqualToAnchor:contentView.trailingAnchor constant:-10],
        [stackView.topAnchor constraintGreaterThanOrEqualToAnchor:contentView.topAnchor constant:10],
        [stackView.bottomAnchor constraintLessThanOrEqualToAnchor:contentView.bottomAnchor constant:-10],
    ]];

    NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 260, 290)
                                                styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                                  backing:NSBackingStoreBuffered
                                                    defer:NO];
    panel.opaque = NO;
    panel.backgroundColor = NSColor.clearColor;
    panel.hasShadow = NO;
    panel.level = NSScreenSaverWindowLevel;
    panel.ignoresMouseEvents = YES;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                               NSWindowCollectionBehaviorStationary |
                               NSWindowCollectionBehaviorFullScreenAuxiliary;
    panel.contentView = contentView;

    self.window = panel;
    return self;
}

#pragma mark - SQAOverlayViewInterface implementation

- (void)showOverlay:(CGFloat)duration withTitle:(NSString * _Nonnull)title {
    titleView.stringValue = title ?: @"";
    [self.window center];

    overlayView.progressDuration = MAX(duration, 0.01);
    [overlayView reset];
    [overlayView updateLayer];

    [self.window orderFrontRegardless];
}

- (void)hideOverlay {
    [self.window orderOut:nil];
}

- (void)resetOverlay {
    [overlayView reset];
}

@end