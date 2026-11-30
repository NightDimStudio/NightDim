#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Swift-friendly wrapper around the private CoreBrightness keyboard-backlight API.
/// See KeyboardBrightnessShim.m for the private-API declaration and why it's done
/// this way.
@interface NDimKeyboardBacklightClient : NSObject

/// YES if the private client resolved and a backlit keyboard is present.
@property (nonatomic, readonly) BOOL isAvailable;

/// Current backlight level in 0...1, or a negative value if unavailable.
- (float)currentBrightness;

/// Sets the backlight level (clamped 0...1 by the caller). Returns NO if unavailable.
- (BOOL)setBrightness:(float)brightness;

@end

NS_ASSUME_NONNULL_END
