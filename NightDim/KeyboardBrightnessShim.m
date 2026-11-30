#import "KeyboardBrightnessShim.h"
#import <dlfcn.h>
#import <string.h>

// Direct-distribution edition only. Check the private ABI before messaging it:
// checking only that the class exists doesn't protect against a changed selector.
@protocol NDimCoreBrightness <NSObject>
- (NSArray<NSNumber *> *)copyKeyboardBacklightIDs;
- (BOOL)isKeyboardBuiltIn:(unsigned long long)keyboardID;
- (float)brightnessForKeyboard:(unsigned long long)keyboardID;
- (BOOL)setBrightness:(float)value forKeyboard:(unsigned long long)keyboardID;
@end

@implementation NDimKeyboardBacklightClient {
    id<NDimCoreBrightness> _client;
    unsigned long long _keyboardID;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    static void *framework;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        framework = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness",
                           RTLD_LAZY | RTLD_LOCAL);
    });
    if (!framework) return self;
    Class cls = NSClassFromString(@"KeyboardBrightnessClient");
    NSMethodSignature *get = [cls instanceMethodSignatureForSelector:@selector(brightnessForKeyboard:)];
    NSMethodSignature *set = [cls instanceMethodSignatureForSelector:@selector(setBrightness:forKeyboard:)];
    NSMethodSignature *ids = [cls instanceMethodSignatureForSelector:@selector(copyKeyboardBacklightIDs)];
    NSMethodSignature *builtIn = [cls instanceMethodSignatureForSelector:@selector(isKeyboardBuiltIn:)];
    if (ids.numberOfArguments == 2 && ids.methodReturnType[0] == '@' &&
        builtIn.numberOfArguments == 3 && !strcmp(builtIn.methodReturnType, @encode(BOOL)) &&
        !strcmp([builtIn getArgumentTypeAtIndex:2], @encode(unsigned long long)) &&
        get.numberOfArguments == 3 && set.numberOfArguments == 4 &&
        !strcmp(get.methodReturnType, @encode(float)) &&
        !strcmp([get getArgumentTypeAtIndex:2], @encode(unsigned long long)) &&
        !strcmp(set.methodReturnType, @encode(BOOL)) &&
        !strcmp([set getArgumentTypeAtIndex:2], @encode(float)) &&
        !strcmp([set getArgumentTypeAtIndex:3], @encode(unsigned long long))) {
        id<NDimCoreBrightness> client = [[cls alloc] init];
        id devices = [client copyKeyboardBacklightIDs];
        if ([devices isKindOfClass:NSArray.class]) {
            for (NSNumber *device in devices) {
                if ([device isKindOfClass:NSNumber.class] &&
                    [client isKeyboardBuiltIn:device.unsignedLongLongValue]) {
                    _keyboardID = device.unsignedLongLongValue;
                    _client = client;
                    break;
                }
            }
        }
    }
    return self;
}

- (BOOL)isAvailable { return _client != nil; }
- (float)currentBrightness { return _client ? [_client brightnessForKeyboard:_keyboardID] : -1; }
- (BOOL)setBrightness:(float)value { return [_client setBrightness:value forKeyboard:_keyboardID]; }
@end
