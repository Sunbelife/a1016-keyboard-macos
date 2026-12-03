// Stand-in HID service for apply/restore tests. No system HID properties are written.
#import <Cocoa/Cocoa.h>
#import <IOKit/hidsystem/IOHIDServiceClient.h>
static NSArray *rows;
static NSNumber *registryNumber;
static CFTypeRef testCopy(IOHIDServiceClientRef s, CFStringRef key) { return CFBridgingRetain(rows); }
static Boolean testSet(IOHIDServiceClientRef s, CFStringRef key, CFTypeRef value) {
    rows=[(__bridge NSArray *)value copy]; return true;
}
static CFTypeRef testRegistry(IOHIDServiceClientRef s) { return (__bridge CFTypeRef)registryNumber; }
#define IOHIDServiceClientCopyProperty testCopy
#define IOHIDServiceClientSetProperty testSet
#define IOHIDServiceClientGetRegistryID testRegistry
static CGEventFlags expectedFlags;
static CGKeyCode expectedKey;
static BOOL down, up;
static bool allowTestEvents(void) { return true; }
static void inspectEvent(CGEventTapLocation tap, CGEventRef event) {
    if (CGEventGetIntegerValueField(event,kCGKeyboardEventKeycode) != expectedKey ||
        CGEventGetFlags(event) != expectedFlags) return;
    if (CGEventGetType(event)==kCGEventKeyDown) down=YES;
    if (CGEventGetType(event)==kCGEventKeyUp) up=YES;
}
#define CGPreflightPostEventAccess allowTestEvents
#define CGEventPost inspectEvent
#define main helperMain
#import "../function-keys/A1016Keys.m"
#undef main

int main(int argc, char *argv[]) {
    @autoreleasepool {
        if (argc!=2) return 2;
        stateURL=[NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
        registryNumber=@1;
        layout=@{@1:@11,@2:@22,@3:@3,@4:@44};
        rows=@[@{sourceKey:@1,destinationKey:@9},@{sourceKey:@3,destinationKey:@8},
               @{sourceKey:@99,destinationKey:@999}];
        if (!setMapping(NULL,NO) || !setMapping(NULL,NO)) return 1;
        if (![mapping(NULL) isEqual:@{@1:@11,@2:@22,@4:@44,@99:@999}]) return 1;
        NSMutableArray *edited=[rows mutableCopy];
        for (NSUInteger i=0;i<edited.count;i++) {
            if ([edited[i][sourceKey] isEqual:@2]) edited[i]=@{sourceKey:@2,destinationKey:@222};
        }
        rows=edited;
        if (!setMapping(NULL,YES) || ![mapping(NULL) isEqual:@{@1:@9,@2:@222,@3:@8,@99:@999}]) return 1;
        registryNumber=@2; rows=@[];
        if (!setMapping(NULL,YES) || rows.count || !setMapping(NULL,NO)) return 1;
        if (!setMapping(NULL,YES) || rows.count) return 1;
        CGKeyCode keys[]={kVK_ANSI_A,kVK_ANSI_C,kVK_ANSI_V,kVK_ANSI_4};
        for (unsigned i=0; i<4; i++) {
            expectedKey=keys[i];
            expectedFlags=kCGEventFlagMaskCommand;
            if (i==3) expectedFlags |= kCGEventFlagMaskControl|kCGEventFlagMaskShift;
            down=NO; up=NO;
            sendShortcut(expectedKey,expectedFlags);
            if (!down || !up) return 1;
        }
        puts("HID merge, reconnect restoration and four keyboard chords passed.");
    }
    return 0;
}
