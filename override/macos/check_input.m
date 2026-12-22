/* Test only: the macOS counterpart of run.ps1's window input. override/check-macos.py loads it into the engine with
 * DYLD_INSERT_LIBRARIES; no package contains it. The live checks write each input they want to a numbered file
 * (state-<n>.txt, or key-<n>.txt from the AI and jump checks); this makes AppKit events of it and hands them to the
 * game's window. They take the same path through the engine as a player's, but need no permission to control the
 * computer, move no pointer, and work while the window is in the background.
 *
 * EVO_CHECK_INPUT   the folder the check writes to
 * EVO_CHECK_WINDOW  "tour" changes the window before some of the requests: full screen with the game's key, back again,
 *                   a wide window, a tall one. Original behaviour only, whose logical screen never changes. */
#import <Carbon/Carbon.h>
#import <Cocoa/Cocoa.h>
#import <IOKit/hidsystem/IOLLEvent.h>
#import <objc/runtime.h>

typedef struct { const char *name; unsigned short code; unichar character; } Key;
static const Key keys[] = {
    {"A", kVK_ANSI_A, 'a'}, {"B", kVK_ANSI_B, 'b'}, {"C", kVK_ANSI_C, 'c'}, {"E", kVK_ANSI_E, 'e'}, {"F", kVK_ANSI_F, 'f'},
    {"G", kVK_ANSI_G, 'g'}, {"H", kVK_ANSI_H, 'h'}, {"I", kVK_ANSI_I, 'i'}, {"J", kVK_ANSI_J, 'j'}, {"L", kVK_ANSI_L, 'l'},
    {"M", kVK_ANSI_M, 'm'}, {"N", kVK_ANSI_N, 'n'}, {"O", kVK_ANSI_O, 'o'}, {"P", kVK_ANSI_P, 'p'}, {"Q", kVK_ANSI_Q, 'q'},
    {"R", kVK_ANSI_R, 'r'}, {"S", kVK_ANSI_S, 's'}, {"T", kVK_ANSI_T, 't'}, {"U", kVK_ANSI_U, 'u'}, {"V", kVK_ANSI_V, 'v'},
    {"W", kVK_ANSI_W, 'w'}, {"X", kVK_ANSI_X, 'x'}, {"Y", kVK_ANSI_Y, 'y'}, {"Minus", kVK_ANSI_Minus, '-'},
    {"Backslash", kVK_ANSI_Backslash, '\\'}, {"Grave", kVK_ANSI_Grave, '`'}, {"Space", kVK_Space, ' '},
    {"Enter", kVK_Return, '\r'}, {"Escape", kVK_Escape, 0x1b}, {"Tab", kVK_Tab, '\t'}, {"Backspace", kVK_Delete, 0x7f},
    {"Up", kVK_UpArrow, NSUpArrowFunctionKey}, {"Left", kVK_LeftArrow, NSLeftArrowFunctionKey},
    {"Right", kVK_RightArrow, NSRightArrowFunctionKey}, {"F1", kVK_F1, NSF1FunctionKey}, {"F2", kVK_F2, NSF2FunctionKey},
    {"F3", kVK_F3, NSF3FunctionKey}, {"F4", kVK_F4, NSF4FunctionKey}, {"F5", kVK_F5, NSF5FunctionKey}, {"F6", kVK_F6, NSF6FunctionKey},
    {"F10", kVK_F10, NSF10FunctionKey}, {"F12", kVK_F12, NSF12FunctionKey},
};
typedef struct { const char *name; unsigned short code; NSUInteger flags; } Modifier;
static const Modifier modifiers[] = {
    {"Shift", kVK_Shift, NSEventModifierFlagShift | NX_DEVICELSHIFTKEYMASK},
    {"Control", kVK_Control, NSEventModifierFlagControl | NX_DEVICELCTLKEYMASK},
    {"Option", kVK_Option, NSEventModifierFlagOption | NX_DEVICELALTKEYMASK},
    {"Command", kVK_Command, NSEventModifierFlagCommand | NX_DEVICELCMDKEYMASK},
};

static NSWindow *gameWindow(void)
{
    for (NSWindow *window in [NSApp windows]) {
        if ([[window contentView] isKindOfClass:NSClassFromString(@"KestrelView")]) return window;
    }
    return nil;
}

static void stop(NSString *why)
{
    fprintf(stderr, "CHECK_INPUT_FAILED %s\n", [why UTF8String]);
    /* Not exit: the engine's own clean-up would run on this thread, beside the running game, and crash. */
    _exit(9);
}

static void pauseMs(int ms) { usleep((useconds_t)ms * 1000); }

static void sendKey(NSEventType type, unsigned short code, NSUInteger flags, NSString *characters)
{
    dispatch_sync(dispatch_get_main_queue(), ^{
        NSWindow *window = gameWindow();
        if (!window) stop(@"no game window");
        [window sendEvent:[NSEvent keyEventWithType:type location:NSZeroPoint modifierFlags:flags
                                          timestamp:[[NSProcessInfo processInfo] systemUptime]
                                       windowNumber:[window windowNumber] context:nil characters:characters
                        charactersIgnoringModifiers:characters isARepeat:NO keyCode:code]];
    });
}

/* A key by name, after any modifiers: "Tab", "Option+Tab". */
static void pressKey(NSString *spec, int holdMs)
{
    NSArray<NSString *> *parts = [spec componentsSeparatedByString:@"+"];
    const Key *key = NULL;
    for (size_t i = 0; i < sizeof keys / sizeof *keys; ++i) {
        if ([[parts lastObject] isEqualToString:@(keys[i].name)]) key = &keys[i];
    }
    if (!key) stop([@"unknown key " stringByAppendingString:spec]);
    NSUInteger flags = 0;
    const Modifier *held[4];
    int count = 0;
    for (NSString *part in [parts subarrayWithRange:NSMakeRange(0, [parts count] - 1)]) {
        const Modifier *found = NULL;
        for (size_t i = 0; i < 4; ++i) {
            if ([part isEqualToString:@(modifiers[i].name)]) found = &modifiers[i];
        }
        if (!found || count == 4) stop([@"unknown modifier in " stringByAppendingString:spec]);
        held[count++] = found;
        flags |= found->flags;
        sendKey(NSEventTypeFlagsChanged, found->code, flags, @"");
    }
    NSString *characters = [NSString stringWithCharacters:&key->character length:1];
    sendKey(NSEventTypeKeyDown, key->code, flags, characters);
    pauseMs(holdMs);
    sendKey(NSEventTypeKeyUp, key->code, flags, characters);
    while (count > 0) {
        flags &= ~held[--count]->flags;
        sendKey(NSEventTypeFlagsChanged, held[count]->code, flags, @"");
    }
    pauseMs(200);
}

static void typeCharacters(NSString *text)
{
    for (NSUInteger i = 0; i < [text length]; ++i) {
        NSString *one = [text substringWithRange:NSMakeRange(i, 1)];
        /* No key has this code: only the character counts. */
        sendKey(NSEventTypeKeyDown, 0xff, 0, one);
        sendKey(NSEventTypeKeyUp, 0xff, 0, one);
        pauseMs(40);
    }
}

/* The window's drawing area in pixels. */
static NSSize pixels(void)
{
    __block NSSize size;
    dispatch_sync(dispatch_get_main_queue(), ^{
        NSWindow *window = gameWindow();
        if (!window) stop(@"no game window");
        size = [[window contentView] convertSizeToBacking:[[window contentView] bounds].size];
    });
    return size;
}

/* x and y are on the logical screen, which is centred in the window. The scale is pixels per logical unit. Original
 * behaviour always has 832 x 624 units; the fixed one fills the window, so its bars are under a pixel. With a drag, the
 * button goes down at x, y and up at drag further on, then the pointer moves back. */
static void press(double x, double y, double scale, int clicks, NSUInteger flags, NSSize drag)
{
    const NSSize area = pixels();
    printf("CHECK_CLICK %.1f,%.1f scale %.4f in %.0fx%.0f pixels\n", x, y, scale, area.width, area.height);
    fflush(stdout);
    const char *mode = getenv("EVO_BEHAVIOUR_MODE");
    const BOOL bars = mode && strcmp(mode, "original") == 0;
    if (getenv("EVO_CHECK_WINDOW")) scale = fmin(area.width / 832, area.height / 624);
    const double left = bars ? (area.width - 832 * scale) / 2 : 0, top = bars ? (area.height - 624 * scale) / 2 : 0;
    static const NSEventType dragTypes[] = { NSEventTypeMouseMoved, NSEventTypeLeftMouseDown, NSEventTypeLeftMouseDragged,
        NSEventTypeLeftMouseDragged, NSEventTypeLeftMouseUp, NSEventTypeMouseMoved };
    static const double dragged[] = { 0, 0, 0.5, 1, 1, 0 };
    const BOOL dragging = drag.width != 0 || drag.height != 0;
    for (int step = 0; step <= (dragging ? 5 : 2 * clicks); ++step) {
        const NSEventType type = dragging ? dragTypes[step] : step == 0 ? NSEventTypeMouseMoved
            : step % 2 ? NSEventTypeLeftMouseDown : NSEventTypeLeftMouseUp;
        const double part = dragging ? dragged[step] : 0, px = x + drag.width * part, py = y + drag.height * part;
        const BOOL moved = type == NSEventTypeMouseMoved, up = type == NSEventTypeLeftMouseUp;
        dispatch_sync(dispatch_get_main_queue(), ^{
            NSWindow *window = gameWindow();
            if (!window) stop(@"no game window");
            NSView *view = [window contentView];
            const double backing = [window backingScaleFactor];
            const NSPoint inView = NSMakePoint((left + (px + 0.5) * scale) / backing, (top + (py + 0.5) * scale) / backing);
            NSEvent *event = [NSEvent mouseEventWithType:type location:[view convertPoint:inView toView:nil] modifierFlags:flags
                                               timestamp:[[NSProcessInfo processInfo] systemUptime]
                                            windowNumber:[window windowNumber] context:nil eventNumber:0
                                              clickCount:moved ? 0 : dragging ? 1 : (step + 1) / 2 pressure:moved || up ? 0 : 1];
            /* Straight to the view: the title bar's own handling would track a click with the real pointer. */
            if (moved) [view mouseMoved:event];
            else if (type == NSEventTypeLeftMouseDown) [view mouseDown:event];
            else if (type == NSEventTypeLeftMouseDragged) [view mouseDragged:event];
            else [view mouseUp:event];
        });
        pauseMs(120);
    }
    pauseMs(200);
}

static void click(double x, double y, double scale, int clicks, NSUInteger flags)
{
    press(x, y, scale, clicks, flags, NSZeroSize);
}

static void scroll(int steps)
{
    dispatch_sync(dispatch_get_main_queue(), ^{
        CGEventRef event = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitLine, 1, steps);
        [[gameWindow() contentView] scrollWheel:[NSEvent eventWithCGEvent:event]];
        CFRelease(event);
    });
}

static void pressKeys(NSString *list)
{
    for (NSString *name in [list componentsSeparatedByString:@" "]) {
        if ([name isEqualToString:@"ShiftTab"]) pressKey(@"Shift+Tab", 120);
        else if ([name isEqualToString:@"Eject"]) pressKey(@"Control+E", 120);
        else if ([name isEqualToString:@"Fly"]) { pressKey(@"Up", 120); pressKey(@"Left", 120); }
        else if ([name length]) pressKey(name, 120);
    }
}

static NSString *after(NSString *line, NSString *prefix)
{
    return [line hasPrefix:prefix] ? [line substringFromIndex:[prefix length]] : nil;
}

/* Waits for the window to be in full screen or out of it, with a drawing area of its own size in pixels. */
static void expectWindow(const char *step, BOOL full, NSSize points)
{
    for (int tries = 0; ; ++tries) {
        __block BOOL right = NO;
        __block NSString *found;
        dispatch_sync(dispatch_get_main_queue(), ^{
            NSWindow *window = gameWindow();
            if (!window) stop(@"no game window");
            const NSSize now = [[window contentView] bounds].size;
            const BOOL isFull = ([window styleMask] & NSWindowStyleMaskFullScreen) != 0;
            right = isFull == full && (full ? now.width >= [[window screen] frame].size.width
                                            : NSEqualSizes(now, points));
            found = [NSString stringWithFormat:@"%s %.0fx%.0f points, %s", step, now.width, now.height, isFull ? "full screen" : "windowed"];
        });
        if (right) { printf("CHECK_WINDOW %s\n", [found UTF8String]); fflush(stdout); break; }
        if (tries == 100) stop([@"window step " stringByAppendingString:found]);
        pauseMs(100);
    }
    pauseMs(1000); /* The animation's last callback and the game's new layout. */
}

static void resize(const char *step, NSSize points)
{
    dispatch_sync(dispatch_get_main_queue(), ^{ [gameWindow() setContentSize:points]; });
    expectWindow(step, NO, points);
}

static void tour(int request)
{
    static NSSize before;
    if (request == 2) {
        dispatch_sync(dispatch_get_main_queue(), ^{ before = [[gameWindow() contentView] bounds].size; });
        pressKey(@"Control+Command+F", 120);
        expectWindow("entered", YES, before);
    }
    else if (request == 5) {
        pressKey(@"Control+Command+F", 120);
        expectWindow("left", NO, before);
    }
    else if (request == 7) resize("wide", NSMakeSize(1200, 640));
    else if (request == 9) resize("tall", NSMakeSize(840, 800));
    else if (request == 11) { printf("CHECK_WINDOW_TOUR_OK\n"); fflush(stdout); }
}

/* One state file: a header, "phase <name>", "scale <s>", then a point and a command, or a key and a picture's name. */
static void perform(NSArray<NSString *> *lines)
{
    NSString *phase = [lines count] > 1 ? after(lines[1], @"phase ") : nil;
    if (!phase || [lines count] < 3) stop(@"unreadable request");
    printf("CHECK_INPUT %s\n", [phase UTF8String]);
    fflush(stdout);
    const double scale = [after(lines[2], @"scale ") doubleValue];
    NSString *fourth = [lines count] > 3 ? lines[3] : @"";
    NSString *fifth = [lines count] > 4 ? lines[4] : @"";
    NSString *rest;
    if ([fifth hasSuffix:@".png"]) pauseMs(400); /* run.ps1 takes a picture here. */
    if ((rest = after(fourth, @"key "))) { pressKeys(rest); return; }
    if ((rest = after(fifth, @"key ")) || (rest = after(fifth, @"keys "))) { pressKeys(rest); return; }
    const BOOL edit = [fifth hasPrefix:@"edit-command "];
    if ((rest = after(fifth, @"command ")) || (rest = after(fifth, @"edit-command "))) {
        typeCharacters(rest);
        if (edit) pressKey(@"Backspace", 120);
        pressKey(@"Enter", 120);
        return;
    }
    if ((rest = after(fifth, @"type "))) { typeCharacters(rest); return; }
    if ((rest = after(fifth, @"wheel "))) { scroll([rest intValue]); return; }
    /* The map checks (EVO_MAP_CHECK live and route) name a target or nothing: run.ps1 knows the steps. */
    if (getenv("EVO_MAP_CHECK")) {
        NSDictionary<NSString *, NSString *> *next = @{ @"ready": @"M", @"selected": @"Minus Minus", @"zoomed": @"Escape",
            @"unlinked": @"Escape", @"route-close": @"J", @"settled-1": @"J", @"settled-2": @"J", @"settled-3": @"M",
            @"cleared": @"Escape" };
        NSString *target = nil;
        for (NSString *line in lines) target = after(line, @"target ") ?: target;
        NSArray<NSString *> *place = [target componentsSeparatedByString:@" "];
        if (next[phase]) pressKeys(next[phase]);
        else if ([place count] == 3) {
            const BOOL shift = ![@[ @"open", @"replan-second" ] containsObject:phase];
            if (shift) sendKey(NSEventTypeFlagsChanged, kVK_Shift, modifiers[0].flags, @"");
            click([place[1] doubleValue], [place[2] doubleValue], scale, 1, shift ? modifiers[0].flags : 0);
            if (shift) sendKey(NSEventTypeFlagsChanged, kVK_Shift, 0, @"");
        }
        return;
    }
    NSString *point = after(fourth, @"point ") ?: after(fourth, @"click ");
    if (!point) {
        if ([fourth length]) stop([@"unknown request " stringByAppendingString:fourth]);
        return;
    }
    NSArray<NSString *> *xy = [point componentsSeparatedByString:@" "];
    if ((rest = after(fifth, @"drag "))) {
        NSArray<NSString *> *by = [rest componentsSeparatedByString:@" "];
        press([xy[0] doubleValue], [xy[1] doubleValue], scale, 1, 0, NSMakeSize([by[0] doubleValue], [by[1] doubleValue]));
        return;
    }
    rest = after(fifth, @"clicks ");
    click([xy[0] doubleValue], [xy[1] doubleValue], scale, rest ? [rest intValue] : 1, 0);
}

__attribute__((constructor)) static void begin(void)
{
    const char *folder = getenv("EVO_CHECK_INPUT");
    /* The launcher loads this too, before it becomes the engine. */
    if (!folder || strcmp(getprogname(), "Kestrel") != 0) return;
    unsetenv("DYLD_INSERT_LIBRARIES");
    /* Several checks run side by side, and only one window has the focus: the others would mute their sound and ignore
     * the pad. Every game believes it has it. */
    class_addMethod(NSClassFromString(@"KestrelWindow"), @selector(isKeyWindow),
                    imp_implementationWithBlock(^BOOL(__unused id window) { return YES; }), "c@:");
    NSString *directory = [@(folder) copy];
    /* The real keyboard and mouse must not disturb a check. Requests go straight to the window, past this monitor.
     * Command keys still work, so a person can quit the game. */
    dispatch_async(dispatch_get_main_queue(), ^{
        const NSEventMask input = NSEventMaskKeyDown | NSEventMaskKeyUp | NSEventMaskFlagsChanged | NSEventMaskMouseMoved
            | NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged | NSEventMaskRightMouseDown
            | NSEventMaskRightMouseUp | NSEventMaskRightMouseDragged | NSEventMaskScrollWheel;
        [NSEvent addLocalMonitorForEventsMatchingMask:input handler:^NSEvent *(NSEvent *event) {
            const BOOL key = [event type] == NSEventTypeKeyDown || [event type] == NSEventTypeKeyUp;
            return key && ([event modifierFlags] & NSEventModifierFlagCommand) ? event : nil;
        }];
    });
    [NSThread detachNewThreadWithBlock:^{
        for (int next = 1; ; ) {
            @autoreleasepool {
                NSString *state = [directory stringByAppendingPathComponent:[NSString stringWithFormat:@"state-%d.txt", next]];
                NSString *key = [directory stringByAppendingPathComponent:[NSString stringWithFormat:@"key-%d.txt", next]];
                NSString *text = [NSString stringWithContentsOfFile:state encoding:NSUTF8StringEncoding error:nil];
                NSString *name = [NSString stringWithContentsOfFile:key encoding:NSUTF8StringEncoding error:nil];
                if ([text length]) {
                    if (getenv("EVO_CHECK_WINDOW")) tour(next);
                    perform([text componentsSeparatedByString:@"\n"]);
                    ++next;
                }
                else if ([name hasSuffix:@"\n"]) {
                    name = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                    printf("CHECK_INPUT key %s\n", [name UTF8String]);
                    fflush(stdout);
                    pressKey(name, [name isEqualToString:@"V"] ? 450 : 120);
                    ++next;
                }
                else pauseMs(30);
            }
        }
    }];
}
