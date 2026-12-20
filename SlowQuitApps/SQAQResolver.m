@import Carbon;
#import "SQAQResolver.h"

CGKeyCode whatIsQ(void);

@interface SQAQResolver() {
@private
    CGKeyCode resolvedKeyCode;
}
@end

@implementation SQAQResolver

- (id)init {
    self = [super init];
    if (!self) return self;

    resolvedKeyCode = whatIsQ();

    return self;
}

- (CGKeyCode)keyCode {
    return resolvedKeyCode;
}

static CFDataRef CopyKeyboardLayoutData(TISInputSourceRef source) {
    if (!source) {
        return NULL;
    }
    CFDataRef layoutData = (CFDataRef)TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData);
    if (layoutData) {
        CFRetain(layoutData);
    }
    return layoutData;
}

CGKeyCode whatIsQ(void) {
    TISInputSourceRef source = TISCopyCurrentKeyboardInputSource();
    CFDataRef layoutData = CopyKeyboardLayoutData(source);
    if (source) {
        CFRelease(source);
    }

    // Some input methods (for example Chinese/Japanese IMEs) do not expose a
    // unicode keyboard layout. Try the ASCII-capable layout before giving up.
    if (!layoutData) {
        TISInputSourceRef asciiSource = TISCopyCurrentASCIICapableKeyboardLayoutInputSource();
        layoutData = CopyKeyboardLayoutData(asciiSource);
        if (asciiSource) {
            CFRelease(asciiSource);
        }
    }

    if (!layoutData) {
        return kVK_ANSI_Q;
    }

    NSData *rawLayout = (__bridge_transfer NSData *)layoutData;
    UInt32 cmdKeyBitmask = (cmdKey >> 8) & 0xFF;
    UInt32 deadKeyState = 0;
    UniChar str[4] = {0, 0, 0, 0};

    CGKeyCode candidates[] = {
        kVK_ANSI_Q, // Because most people would use QWERTY, try this first.
        kVK_ANSI_A,
        kVK_ANSI_B,
        kVK_ANSI_C,
        kVK_ANSI_D,
        kVK_ANSI_E,
        kVK_ANSI_F,
        kVK_ANSI_G,
        kVK_ANSI_H,
        kVK_ANSI_I,
        kVK_ANSI_J,
        kVK_ANSI_K,
        kVK_ANSI_L,
        kVK_ANSI_M,
        kVK_ANSI_N,
        kVK_ANSI_O,
        kVK_ANSI_P,
        kVK_ANSI_R,
        kVK_ANSI_S,
        kVK_ANSI_T,
        kVK_ANSI_U,
        kVK_ANSI_V,
        kVK_ANSI_W,
        kVK_ANSI_X,
        kVK_ANSI_Y,
        kVK_ANSI_Z
    };
    const size_t candidateCount = sizeof(candidates) / sizeof(candidates[0]);

    for (size_t i = 0; i < candidateCount; i++) {
        UniCharCount actualLength = 0;
        deadKeyState = 0;
        OSStatus status = UCKeyTranslate(rawLayout.bytes,
                                         candidates[i],
                                         kUCKeyActionDown,
                                         cmdKeyBitmask,
                                         LMGetKbdType(),
                                         kUCKeyTranslateNoDeadKeysBit,
                                         &deadKeyState,
                                         sizeof(str) / sizeof(str[0]),
                                         &actualLength,
                                         str);
        if (status != noErr || actualLength == 0) {
            continue;
        }
        NSString *result = [NSString stringWithCharacters:str length:actualLength];
        if ([result isEqualToString:@"q"]) {
            return candidates[i];
        }
    }

    // Give up.
    return kVK_ANSI_Q;
}

@end