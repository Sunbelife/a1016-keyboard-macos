#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/hidsystem/IOHIDEventSystemClient.h>
#import <IOKit/hidsystem/IOHIDServiceClient.h>
#import <dlfcn.h>
#import <sys/sysctl.h>

static NSString *const sourceKey = @"HIDKeyboardModifierMappingSrc";
static NSString *const destinationKey = @"HIDKeyboardModifierMappingDst";
static NSURL *stateURL;
static NSDictionary *target, *layout;
static IONotificationPortRef port;
static io_iterator_t arrived, departed;

static id property(IOHIDServiceClientRef service, NSString *key) {
    return CFBridgingRelease(IOHIDServiceClientCopyProperty(service, (__bridge CFStringRef)key));
}

static NSArray *keyboards(void) {
    // Service handles borrow the client's connection for later property reads and writes.
    static IOHIDEventSystemClientRef client;
    if (!client) client = IOHIDEventSystemClientCreateSimpleClient(NULL);
    if (!client) return nil;
    NSArray *services = CFBridgingRelease(IOHIDEventSystemClientCopyServices(client));
    NSMutableArray *matches = [NSMutableArray array];
    for (id item in services) {
        IOHIDServiceClientRef service = (__bridge IOHIDServiceClientRef)item;
        BOOL match = IOHIDServiceClientConformsTo(service, 1, 6);
        for (NSString *key in target) {
            if (![property(service,key) isEqual:target[key]]) { match = NO; break; }
        }
        if (match) [matches addObject:item];
    }
    return services ? matches : nil;
}

// Key names in the resource are physical keys. Destination numbers are 64-bit HID usages.
static NSDictionary *desiredMappings(void) {
    NSURL *url = [NSBundle.mainBundle URLForResource:@"Layout" withExtension:@"plist"];
    NSDictionary *settings = url ? [NSDictionary dictionaryWithContentsOfURL:url error:NULL] : nil;
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (unsigned n = 1; n <= 17; ++n) {
        NSString *name = n == 17 ? @"Eject" : [NSString stringWithFormat:@"F%u",n];
        NSNumber *src = n == 17 ? @0xc000000b8ULL : @((7ULL << 32) | (n <= 12 ? 0x39+n : 0x68+n-13));
        if (![settings[name] isKindOfClass:NSNumber.class]) return nil;
        result[src] = settings[name];
    }
    return result;
}

static NSDictionary *mapping(IOHIDServiceClientRef service) {
    NSArray *rows = property(service,@"UserKeyMapping");
    if (rows && ![rows isKindOfClass:NSArray.class]) return nil;
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSDictionary *row in rows) {
        if (![row isKindOfClass:NSDictionary.class] ||
            ![row[sourceKey] isKindOfClass:NSNumber.class] ||
            ![row[destinationKey] isKindOfClass:NSNumber.class]) return nil;
        values[row[sourceKey]] = row[destinationKey];
    }
    return values;
}

static BOOL setMapping(IOHIDServiceClientRef service, BOOL restore) {
    NSDictionary *current = mapping(service);
    if (!current || !layout) return NO;
    NSNumber *registry = (__bridge NSNumber *)IOHIDServiceClientGetRegistryID(service);
    NSDictionary *state = [NSDictionary dictionaryWithContentsOfURL:stateURL error:NULL];
    char session[128] = {0};
    size_t length = sizeof(session);
    if (sysctlbyname("kern.bootsessionuuid",session,&length,NULL,0) != 0) return NO;
    NSString *boot = [NSString stringWithUTF8String:session];
    if (!boot || !registry || (!state && [NSFileManager.defaultManager fileExistsAtPath:stateURL.path])) return NO;
    if (state && ![state[@"original"] isKindOfClass:NSDictionary.class]) return NO;
    if (![state[@"registry"] isEqual:registry] || ![state[@"boot"] isEqual:boot]) {
        if (restore) return YES; // HID mappings expire when this service disconnects.
        NSMutableDictionary *previous = [NSMutableDictionary dictionary];
        for (NSNumber *src in layout)
            if (current[src]) previous[src.stringValue] = current[src];
        state = @{@"registry":registry, @"boot":boot, @"original":previous};
        if (![state writeToURL:stateURL error:NULL]) return NO;
    }
    NSMutableDictionary *updated = [current mutableCopy];
    for (NSNumber *src in layout) {
        NSNumber *dst = [layout[src] isEqual:src] ? nil : layout[src];
        if (restore) {
            // Preserve a subsequent edit made by another tool.
            if (current[src] != dst && ![current[src] isEqual:dst]) continue;
            dst = state[@"original"][src.stringValue];
        }
        updated[src] = dst;
    }
    if ([updated isEqual:current]) return YES;
    NSMutableArray *rows = [NSMutableArray array];
    for (NSNumber *src in updated) [rows addObject:@{sourceKey:src,destinationKey:updated[src]}];
    if (!IOHIDServiceClientSetProperty(service,CFSTR("UserKeyMapping"),(__bridge CFArrayRef)rows)) return NO;
    return [updated isEqual:mapping(service)];
}

static void sendShortcut(CGKeyCode key, CGEventFlags flags) {
    if (!CGPreflightPostEventAccess()) return;
    CGEventSourceRef source = CGEventSourceCreate(kCGEventSourceStatePrivate);
    if (!source) return;
    const struct { CGEventFlags flag; CGKeyCode code; } modifiers[] = {
        {kCGEventFlagMaskSecondaryFn, kVK_Function}, {kCGEventFlagMaskControl, kVK_Control}, {kCGEventFlagMaskAlternate, kVK_Option},
        {kCGEventFlagMaskShift, kVK_Shift}, {kCGEventFlagMaskCommand, kVK_Command}
    };
    CGEventRef events[12] = {0};
    unsigned count = 0;
    CGEventFlags held = flags;
    for (unsigned i = 0; i < 5; i++) held &= ~modifiers[i].flag;
    for (unsigned i = 0; i < 5; i++) {
        if (!(flags & modifiers[i].flag)) continue;
        held |= modifiers[i].flag;
        CGEventRef e = CGEventCreateKeyboardEvent(source, modifiers[i].code, true);
        if (!e) goto cleanup;
        CGEventSetType(e, kCGEventFlagsChanged); CGEventSetFlags(e, held);
        events[count++] = e;
    }
    for (int down = 1; down >= 0; down--) {
        CGEventRef e = CGEventCreateKeyboardEvent(source, key, down);
        if (!e) goto cleanup;
        CGEventSetFlags(e, held); events[count++] = e;
    }
    for (int i = 4; i >= 0; i--) {
        if (!(flags & modifiers[i].flag)) continue;
        held &= ~modifiers[i].flag;
        CGEventRef e = CGEventCreateKeyboardEvent(source, modifiers[i].code, false);
        if (!e) goto cleanup;
        CGEventSetType(e, kCGEventFlagsChanged); CGEventSetFlags(e, held);
        events[count++] = e;
    }
    for (unsigned i = 0; i < count; i++) CGEventPost(kCGHIDEventTap, events[i]);
cleanup:
    for (unsigned i = 0; i < count; i++) CFRelease(events[i]);
    CFRelease(source);
}

enum { Copy, Paste, WeChat, ChatGPT, SelectAll, ClipboardCapture, LeftSpace,
       Desktop, RightSpace, ControlCenter, FileCapture, ActionCount };
static const struct { CGKeyCode trigger; int symbolic; const char *name; } actions[ActionCount] = {
    {kVK_F17,0,"Copy"}, {kVK_F18,0,"Paste"}, {kVK_F3,0,"WeChat"}, {kVK_F4,0,"ChatGPT"},
    {kVK_F20,0,"Select All"}, {kVK_F13,31,"Selection to clipboard"}, {kVK_F7,79,"Space left"},
    {kVK_F8,36,"Show desktop"}, {kVK_F9,81,"Space right"}, {kVK_F5,211,"Control Center"},
    {kVK_F19,30,"Selection to file"}
};
static EventHotKeyRef handles[ActionCount];

static BOOL systemBinding(int identifier, CGKeyCode *key, CGEventFlags *flags) {
    typedef int (*ReadBinding)(int, uint16_t *, uint16_t *, uint32_t *);
    typedef bool (*Enabled)(int);
    ReadBinding read = (ReadBinding)dlsym(RTLD_DEFAULT,"CGSGetSymbolicHotKeyValue");
    Enabled enabled = (Enabled)dlsym(RTLD_DEFAULT,"CGSIsSymbolicHotKeyEnabled");
    uint16_t character, code;
    uint32_t mods;
    if (!read || !enabled || !enabled(identifier) || read(identifier,&character,&code,&mods) || code >= 128)
        return NO;
    *key = code;
    *flags = mods;
    return YES;
}

static BOOL plainFunction(CGEventFlags flags) {
    return (flags & ~kCGEventFlagMaskSecondaryFn) == 0;
}

static void openApp(BOOL chatGPT) {
    NSWorkspace *workspace = NSWorkspace.sharedWorkspace;
    NSURL *app = [workspace URLForApplicationWithBundleIdentifier:chatGPT ? @"com.openai.chat" : @"com.tencent.xinWeChat"];
    if (!app && chatGPT) {
        NSURL *candidate = [workspace URLForApplicationWithBundleIdentifier:@"com.openai.codex"];
        if (candidate && [candidate.lastPathComponent caseInsensitiveCompare:@"ChatGPT.app"] == NSOrderedSame)
            app = candidate;
    }
    if (app) [workspace openApplicationAtURL:app configuration:NSWorkspaceOpenConfiguration.configuration completionHandler:nil];
}

static OSStatus hotkey(EventHandlerCallRef next, EventRef event, void *context) {
    EventHotKeyID hot;
    if (GetEventParameter(event,kEventParamDirectObject,typeEventHotKeyID,NULL,sizeof(hot),NULL,&hot) ||
        hot.signature != 'A1FK' || hot.id >= ActionCount) return eventNotHandledErr;
    switch (hot.id) {
        case Copy: sendShortcut(kVK_ANSI_C,kCGEventFlagMaskCommand); break;
        case Paste: sendShortcut(kVK_ANSI_V,kCGEventFlagMaskCommand); break;
        case SelectAll: sendShortcut(kVK_ANSI_A,kCGEventFlagMaskCommand); break;
        case WeChat: case ChatGPT: openApp(hot.id == ChatGPT); break;
        default: {
            CGKeyCode key;
            CGEventFlags flags;
            if (!systemBinding(actions[hot.id].symbolic,&key,&flags)) break;
            if (plainFunction(flags)) {
                for (unsigned i=0;i<ActionCount;i++)
                    if (handles[i] && actions[i].trigger == key) return noErr;
            }
            sendShortcut(key,flags);
        }
    }
    return noErr;
}

static void configureHotkeys(BOOL active) {
    for (unsigned i=0;i<ActionCount;i++) {
        CGKeyCode key;
        CGEventFlags flags;
        BOOL native = actions[i].symbolic && systemBinding(actions[i].symbolic,&key,&flags) &&
                      key == actions[i].trigger && plainFunction(flags);
        if (!active || native) {
            if (handles[i]) { UnregisterEventHotKey(handles[i]); handles[i]=NULL; }
        } else if (!handles[i]) {
            EventHotKeyID action = {'A1FK',i};
            OSStatus rc = RegisterEventHotKey(actions[i].trigger,0,action,GetApplicationEventTarget(),0,&handles[i]);
            if (rc) NSLog(@"Could not register %s (%d)",actions[i].name,(int)rc);
        }
    }
}

static unsigned generation;
static void changed(void *context, io_iterator_t iterator) {
    io_service_t item;
    BOOL event = NO;
    while ((item=IOIteratorNext(iterator))) { IOObjectRelease(item); event=YES; }
    if (!event) return;
    unsigned ticket = ++generation;
    for (NSNumber *wait in @[@0.05,@0.5,@2,@5]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(wait.doubleValue*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            if (ticket != generation) return;
            NSArray *matches = keyboards();
            BOOL active = matches.count==1 && setMapping((__bridge IOHIDServiceClientRef)matches.firstObject,NO);
            configureHotkeys(active);
            if (active) ++generation;
        });
    }
}

static BOOL watch(const char *notification, io_iterator_t *iterator) {
    NSMutableDictionary *match = CFBridgingRelease(IOServiceMatching("IOHIDEventService"));
    match[@kIOPropertyMatchKey] = target;
    if (IOServiceAddMatchingNotification(port,notification,(__bridge_retained CFDictionaryRef)match,changed,NULL,iterator))
        return NO;
    changed(NULL,*iterator);
    return YES;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc != 2) return 2;
        NSString *mode = [NSString stringWithUTF8String:argv[1]];
        NSURL *folder = [NSBundle.mainBundle.bundleURL URLByDeletingLastPathComponent];
        NSDictionary *device = [NSDictionary dictionaryWithContentsOfURL:[folder URLByAppendingPathComponent:@"Device.plist"] error:NULL];
        if (![device[@"LocationID"] isKindOfClass:NSNumber.class]) return 2;
        target = @{@"LocationID":device[@"LocationID"], @"VendorID":@1452, @"ProductID":@520, @"Transport":@"Bluetooth"};
        stateURL = [folder URLByAppendingPathComponent:@"PreviousMappings.plist"];
        layout = desiredMappings();
        if (!layout) return 2;
        if ([mode isEqual:@"probe"] || [mode isEqual:@"restore"]) {
            NSArray *matches = keyboards();
            if (!matches || matches.count>1) return 1;
            if ([mode isEqual:@"restore"])
                return !matches.count || setMapping((__bridge IOHIDServiceClientRef)matches.firstObject,YES) ? 0 : 1;
            printf("Matching keyboard: %s\n",matches.count ? "connected" : "offline");
            if (matches.count) {
                NSDictionary *live = mapping((__bridge IOHIDServiceClientRef)matches.firstObject);
                if (!live) return 1;
                unsigned count = 0;
                for (NSNumber *src in layout) if ([(live[src] ?: src) isEqual:layout[src]]) ++count;
                printf("Matching HID assignments: %u/%lu\n", count,(unsigned long)layout.count);
            }
            for (unsigned i=0;i<ActionCount;i++) if (actions[i].symbolic) {
                CGKeyCode key; CGEventFlags flags;
                printf("%s: %s\n",actions[i].name,systemBinding(actions[i].symbolic,&key,&flags) ? "enabled" : "unavailable");
            }
            return 0;
        }
        if (![mode isEqual:@"run"]) return 2;
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        EventTypeSpec type = {kEventClassKeyboard,kEventHotKeyPressed};
        if (InstallApplicationEventHandler(hotkey,1,&type,NULL,NULL)) return 1;
        port = IONotificationPortCreate(kIOMainPortDefault);
        if (!port) return 1;
        IONotificationPortSetDispatchQueue(port,dispatch_get_main_queue());
        if (!watch(kIOFirstMatchNotification,&arrived) || !watch(kIOTerminatedNotification,&departed)) return 1;
        if (!CGPreflightPostEventAccess() && ![NSUserDefaults.standardUserDefaults boolForKey:@"AskedAccessibility"]) {
            [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"AskedAccessibility"];
            AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES});
        }
        [NSApp run];
    }
    return 0;
}
