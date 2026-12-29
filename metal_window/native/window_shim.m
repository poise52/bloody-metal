// Objective-C ARC AppKit window host with CAMetalDisplayLink, resize and input queue.
#import "window_shim.h"

#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalDisplayLink.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <string.h>

#define BMW_EVENT_CAPACITY 256u

enum {
    BMW_KIND_KEY_DOWN = 1,
    BMW_KIND_KEY_UP = 2,
    BMW_KIND_KEY_REPEAT = 3,
    BMW_KIND_MOUSE_MOVE = 4,
    BMW_KIND_MOUSE_DOWN = 5,
    BMW_KIND_MOUSE_UP = 6,
    BMW_KIND_SCROLL = 7,
    BMW_KIND_RESIZE = 8,
    BMW_KIND_FOCUS_IN = 9,
    BMW_KIND_FOCUS_OUT = 10,
    BMW_KIND_CLOSE = 11,
};

enum {
    BMW_BUTTON_NONE = 0,
    BMW_BUTTON_LEFT = 1,
    BMW_BUTTON_RIGHT = 2,
    BMW_BUTTON_OTHER = 3,
};

@class BmwWindowState;

@interface BmwMetalView : NSView
@property (nonatomic, strong) CAMetalLayer *metalLayer;
@property (nonatomic, weak) BmwWindowState *state;
@end

@interface BmwWindowState : NSObject <NSWindowDelegate, CAMetalDisplayLinkDelegate>
@property (nonatomic, strong) NSWindow *window;
@property (nonatomic, strong) BmwMetalView *view;
@property (nonatomic, strong) CAMetalDisplayLink *link API_AVAILABLE(macos(14.0));
@property (nonatomic, strong) id<CAMetalDrawable> pendingDrawable;
@property (nonatomic, assign) BOOL closed;
@property (nonatomic, assign) BOOL cursorHidden;
@property (nonatomic, assign) uint32_t lastWidth;
@property (nonatomic, assign) uint32_t lastHeight;
@property (nonatomic, assign) double lastScale;
- (void)surfaceChanged;
- (void)pushEvent:(bmw_event)event;
- (void)translateEvent:(NSEvent *)event;
- (void)updatePaused;
@end

@implementation BmwMetalView

- (CALayer *)makeBackingLayer {
    return self.metalLayer;
}

- (BOOL)isFlipped {
    return NO;
}

- (BOOL)acceptsFirstResponder {
    return YES;
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (self.window) {
        self.window.acceptsMouseMovedEvents = YES;
        [self.state surfaceChanged];
    }
}

- (void)layout {
    [super layout];
    if (self.window) {
        [self.state surfaceChanged];
    }
}

- (void)viewDidChangeBackingProperties {
    [super viewDidChangeBackingProperties];
    if (self.window) {
        [self.state surfaceChanged];
    }
}

- (void)keyDown:(NSEvent *)event {
    (void)event;
}

- (void)keyUp:(NSEvent *)event {
    (void)event;
}

- (void)flagsChanged:(NSEvent *)event {
    (void)event;
}

- (void)mouseDown:(NSEvent *)event {
    (void)event;
}

- (void)mouseUp:(NSEvent *)event {
    (void)event;
}

- (void)mouseMoved:(NSEvent *)event {
    (void)event;
}

- (void)mouseDragged:(NSEvent *)event {
    (void)event;
}

- (void)rightMouseDown:(NSEvent *)event {
    (void)event;
}

- (void)rightMouseUp:(NSEvent *)event {
    (void)event;
}

- (void)rightMouseDragged:(NSEvent *)event {
    (void)event;
}

- (void)otherMouseDown:(NSEvent *)event {
    (void)event;
}

- (void)otherMouseUp:(NSEvent *)event {
    (void)event;
}

- (void)otherMouseDragged:(NSEvent *)event {
    (void)event;
}

- (void)scrollWheel:(NSEvent *)event {
    (void)event;
}

@end

@implementation BmwWindowState {
    bmw_event _events[BMW_EVENT_CAPACITY];
    uint32_t _head;
    uint32_t _tail;
    uint32_t _count;
}

static uint32_t bmw_mods(NSEventModifierFlags flags) {
    uint32_t m = 0;
    if (flags & NSEventModifierFlagShift) {
        m |= 1u;
    }
    if (flags & NSEventModifierFlagControl) {
        m |= 2u;
    }
    if (flags & NSEventModifierFlagOption) {
        m |= 4u;
    }
    if (flags & NSEventModifierFlagCommand) {
        m |= 8u;
    }
    if (flags & NSEventModifierFlagFunction) {
        m |= 16u;
    }
    if (flags & NSEventModifierFlagCapsLock) {
        m |= 32u;
    }
    return m;
}

static NSString *bmw_ns_string(const uint8_t *ptr, uint64_t len) {
    if (!ptr || len == 0) {
        return @"";
    }
    NSString *s = [[NSString alloc] initWithBytes:ptr length:(NSUInteger)len encoding:NSUTF8StringEncoding];
    return s ? s : @"";
}

static void bmw_ensure_menu(void) {
    if (NSApp.mainMenu) {
        return;
    }
    NSMenu *mainMenu = [[NSMenu alloc] init];
    NSMenuItem *appItem = [[NSMenuItem alloc] init];
    NSMenu *appMenu = [[NSMenu alloc] init];
    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:@"Quit" action:@selector(terminate:) keyEquivalent:@"q"];
    [appMenu addItem:quit];
    appItem.submenu = appMenu;
    [mainMenu addItem:appItem];
    NSApp.mainMenu = mainMenu;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_cursorHidden) {
        [NSCursor unhide];
    }
}

- (void)pushEvent:(bmw_event)event {
    if (_count == BMW_EVENT_CAPACITY) {
        _head = (_head + 1u) % BMW_EVENT_CAPACITY;
        _count -= 1u;
    }
    _events[_tail] = event;
    _tail = (_tail + 1u) % BMW_EVENT_CAPACITY;
    _count += 1u;
}

- (bmw_event)popEvent {
    bmw_event ev;
    memset(&ev, 0, sizeof(ev));
    if (_count == 0) {
        return ev;
    }
    ev = _events[_head];
    _head = (_head + 1u) % BMW_EVENT_CAPACITY;
    _count -= 1u;
    return ev;
}

- (NSPoint)viewPoint:(NSEvent *)event {
    NSPoint p = [self.view convertPoint:event.locationInWindow fromView:nil];
    CGFloat h = self.view.bounds.size.height;
    return NSMakePoint(p.x, h - p.y);
}

- (void)translateEvent:(NSEvent *)event {
    if (event.window != self.window) {
        return;
    }
    bmw_event ev;
    memset(&ev, 0, sizeof(ev));
    NSEventType type = event.type;
    ev.mods = bmw_mods(event.modifierFlags);
    if (type == NSEventTypeKeyDown || type == NSEventTypeKeyUp) {
        if (type == NSEventTypeKeyUp) {
            ev.kind = BMW_KIND_KEY_UP;
        } else if (event.isARepeat) {
            ev.kind = BMW_KIND_KEY_REPEAT;
        } else {
            ev.kind = BMW_KIND_KEY_DOWN;
        }
        ev.key_code = (uint32_t)event.keyCode;
        [self pushEvent:ev];
        return;
    }
    if (type == NSEventTypeMouseMoved || type == NSEventTypeLeftMouseDragged || type == NSEventTypeRightMouseDragged || type == NSEventTypeOtherMouseDragged) {
        NSPoint p = [self viewPoint:event];
        ev.kind = BMW_KIND_MOUSE_MOVE;
        ev.x = p.x;
        ev.y = p.y;
        ev.dx = event.deltaX;
        ev.dy = event.deltaY;
        if (type == NSEventTypeLeftMouseDragged) {
            ev.button = BMW_BUTTON_LEFT;
        } else if (type == NSEventTypeRightMouseDragged) {
            ev.button = BMW_BUTTON_RIGHT;
        } else if (type == NSEventTypeOtherMouseDragged) {
            ev.button = BMW_BUTTON_OTHER;
        } else {
            ev.button = BMW_BUTTON_NONE;
        }
        [self pushEvent:ev];
        return;
    }
    if (type == NSEventTypeLeftMouseDown || type == NSEventTypeRightMouseDown || type == NSEventTypeOtherMouseDown ||
        type == NSEventTypeLeftMouseUp || type == NSEventTypeRightMouseUp || type == NSEventTypeOtherMouseUp) {
        NSPoint p = [self viewPoint:event];
        ev.kind = (type == NSEventTypeLeftMouseDown || type == NSEventTypeRightMouseDown || type == NSEventTypeOtherMouseDown) ? BMW_KIND_MOUSE_DOWN : BMW_KIND_MOUSE_UP;
        ev.x = p.x;
        ev.y = p.y;
        if (type == NSEventTypeLeftMouseDown || type == NSEventTypeLeftMouseUp) {
            ev.button = BMW_BUTTON_LEFT;
        } else if (type == NSEventTypeRightMouseDown || type == NSEventTypeRightMouseUp) {
            ev.button = BMW_BUTTON_RIGHT;
        } else {
            ev.button = BMW_BUTTON_OTHER;
        }
        [self pushEvent:ev];
        return;
    }
    if (type == NSEventTypeScrollWheel) {
        NSPoint p = [self viewPoint:event];
        ev.kind = BMW_KIND_SCROLL;
        ev.x = p.x;
        ev.y = p.y;
        ev.dx = event.scrollingDeltaX;
        ev.dy = event.scrollingDeltaY;
        ev.momentum = event.momentumPhase != NSEventPhaseNone ? 1u : 0u;
        [self pushEvent:ev];
    }
}

- (void)surfaceChanged {
    NSWindow *win = self.window;
    BmwMetalView *view = self.view;
    if (!win || !view || !view.metalLayer) {
        return;
    }
    CGFloat scale = win.backingScaleFactor;
    if (scale <= 0.0) {
        scale = 1.0;
    }
    CGSize bounds = view.bounds.size;
    if (bounds.width <= 0.0 || bounds.height <= 0.0) {
        return;
    }
    uint32_t pw = (uint32_t)llround((double)bounds.width * (double)scale);
    uint32_t ph = (uint32_t)llround((double)bounds.height * (double)scale);
    if (pw < 1u) {
        pw = 1u;
    }
    if (ph < 1u) {
        ph = 1u;
    }
    CAMetalLayer *layer = view.metalLayer;
    if (layer.contentsScale != scale) {
        layer.contentsScale = scale;
    }
    if (layer.drawableSize.width != (CGFloat)pw || layer.drawableSize.height != (CGFloat)ph) {
        layer.drawableSize = CGSizeMake((CGFloat)pw, (CGFloat)ph);
    }
    if (pw != _lastWidth || ph != _lastHeight || (double)scale != _lastScale) {
        _lastWidth = pw;
        _lastHeight = ph;
        _lastScale = (double)scale;
        bmw_event ev;
        memset(&ev, 0, sizeof(ev));
        ev.kind = BMW_KIND_RESIZE;
        ev.width = pw;
        ev.height = ph;
        ev.scale = (double)scale;
        [self pushEvent:ev];
    }
}

- (void)updatePaused {
    if (@available(macOS 14.0, *)) {
        if (!self.link) {
            return;
        }
        BOOL paused = self.closed ||
                      NSApp.isHidden ||
                      self.window.isMiniaturized ||
                      !(self.window.occlusionState & NSWindowOcclusionStateVisible);
        self.link.paused = paused;
    }
}

- (void)updateRateRange {
    if (@available(macOS 14.0, *)) {
        if (!self.link) {
            return;
        }
        NSScreen *screen = self.window.screen;
        NSInteger maxFps = screen ? screen.maximumFramesPerSecond : 120;
        if (maxFps < 60) {
            maxFps = 60;
        }
        self.link.preferredFrameRateRange = CAFrameRateRangeMake(60.0f, (float)maxFps, (float)maxFps);
    }
}

- (void)appHiddenChanged:(NSNotification *)notification {
    (void)notification;
    [self updatePaused];
}

- (void)windowWillClose:(NSNotification *)notification {
    (void)notification;
    self.closed = YES;
    self.pendingDrawable = nil;
    bmw_event ev;
    memset(&ev, 0, sizeof(ev));
    ev.kind = BMW_KIND_CLOSE;
    [self pushEvent:ev];
    [self updatePaused];
}

- (void)windowDidResize:(NSNotification *)notification {
    (void)notification;
    [self surfaceChanged];
}

- (void)windowDidChangeBackingProperties:(NSNotification *)notification {
    (void)notification;
    [self surfaceChanged];
}

- (void)windowDidChangeScreen:(NSNotification *)notification {
    (void)notification;
    [self updateRateRange];
}

- (void)windowDidChangeOcclusionState:(NSNotification *)notification {
    (void)notification;
    [self updatePaused];
}

- (void)windowDidMiniaturize:(NSNotification *)notification {
    (void)notification;
    [self updatePaused];
}

- (void)windowDidDeminiaturize:(NSNotification *)notification {
    (void)notification;
    [self updatePaused];
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
    (void)notification;
    bmw_event ev;
    memset(&ev, 0, sizeof(ev));
    ev.kind = BMW_KIND_FOCUS_IN;
    [self pushEvent:ev];
}

- (void)windowDidResignKey:(NSNotification *)notification {
    (void)notification;
    bmw_event ev;
    memset(&ev, 0, sizeof(ev));
    ev.kind = BMW_KIND_FOCUS_OUT;
    [self pushEvent:ev];
}

- (void)metalDisplayLink:(CAMetalDisplayLink *)link needsUpdate:(CAMetalDisplayLinkUpdate *)update API_AVAILABLE(macos(14.0)) {
    (void)link;
    if (self.closed) {
        return;
    }
    self.pendingDrawable = update.drawable;
}

- (uint32_t)pollEvent:(bmw_event *)out {
    if (_count == 0 || !out) {
        return 0;
    }
    *out = [self popEvent];
    return 1;
}

- (void)drainAppEvents {
    NSApplication *app = [NSApplication sharedApplication];
    NSEvent *ev = nil;
    while ((ev = [app nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate distantPast] inMode:NSDefaultRunLoopMode dequeue:YES]) != nil) {
        [self translateEvent:ev];
        [app sendEvent:ev];
    }
    [app updateWindows];
}

- (BOOL)isDisplayLinkActive {
    if (@available(macOS 14.0, *)) {
        return self.link && !self.link.paused;
    }
    return NO;
}

- (BOOL)hasDisplayLink {
    if (@available(macOS 14.0, *)) {
        return self.link != nil;
    }
    return NO;
}

@end

static BmwWindowState *bmw_state(bmw_handle win) {
    if (win == 0) {
        return nil;
    }
    return (__bridge BmwWindowState *)(void *)(uintptr_t)win;
}

bmw_handle bmw_window_new(uint32_t width, uint32_t height, const uint8_t *title, uint64_t title_len, uint64_t device_handle) {
    @autoreleasepool {
        id<MTLDevice> dev = (__bridge id<MTLDevice>)(void *)(uintptr_t)device_handle;
        if (!dev) {
            return 0;
        }
        if (width < 1u) {
            width = 1u;
        }
        if (height < 1u) {
            height = 1u;
        }
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        bmw_ensure_menu();

        NSRect frame = NSMakeRect(0, 0, (CGFloat)width, (CGFloat)height);
        NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;
        NSWindow *win = [[NSWindow alloc] initWithContentRect:frame styleMask:style backing:NSBackingStoreBuffered defer:NO];
        win.releasedWhenClosed = NO;
        win.title = bmw_ns_string(title, title_len);
        win.acceptsMouseMovedEvents = YES;
        [win center];

        CGFloat scale = win.backingScaleFactor > 0.0 ? win.backingScaleFactor : 1.0;
        CAMetalLayer *layer = [CAMetalLayer layer];
        layer.device = dev;
        layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
        layer.framebufferOnly = YES;
        layer.maximumDrawableCount = 3;
        layer.contentsScale = scale;
        layer.drawableSize = CGSizeMake((CGFloat)width * scale, (CGFloat)height * scale);

        BmwMetalView *view = [[BmwMetalView alloc] initWithFrame:frame];
        view.metalLayer = layer;
        view.wantsLayer = YES;
        view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        win.contentView = view;

        BmwWindowState *state = [[BmwWindowState alloc] init];
        state.window = win;
        state.view = view;
        view.state = state;
        win.delegate = state;

        if (@available(macOS 14.0, *)) {
            CAMetalDisplayLink *link = [[CAMetalDisplayLink alloc] initWithMetalLayer:layer];
            link.delegate = state;
            state.link = link;
            [state updateRateRange];
            [link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        }

        [[NSNotificationCenter defaultCenter] addObserver:state selector:@selector(appHiddenChanged:) name:NSApplicationDidHideNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:state selector:@selector(appHiddenChanged:) name:NSApplicationDidUnhideNotification object:nil];

        [win makeKeyAndOrderFront:nil];
        [win makeFirstResponder:view];
        [app activateIgnoringOtherApps:YES];
        [state surfaceChanged];
        [state updatePaused];
        return (bmw_handle)(uintptr_t)(__bridge_retained void *)state;
    }
}

uint32_t bmw_window_pump(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (!state) {
            return 0;
        }
        [state updatePaused];
        [state drainAppEvents];
        if (state.closed) {
            return 0;
        }
        if (state.pendingDrawable) {
            return 1;
        }
        if ([state isDisplayLinkActive]) {
            double deadline = CACurrentMediaTime() + 0.25;
            while (!state.closed && !state.pendingDrawable && CACurrentMediaTime() < deadline) {
                [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
                [state drainAppEvents];
                [state updatePaused];
                if (![state isDisplayLinkActive]) {
                    break;
                }
            }
            return state.closed ? 0u : 1u;
        }
        NSApplication *app = [NSApplication sharedApplication];
        NSEvent *ev = [app nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:0.25] inMode:NSDefaultRunLoopMode dequeue:YES];
        if (ev) {
            [state translateEvent:ev];
            [app sendEvent:ev];
            [state drainAppEvents];
        }
        [state updatePaused];
        return state.closed ? 0u : 1u;
    }
}

bmw_handle bmw_window_next_drawable(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (!state || state.closed) {
            return 0;
        }
        id<CAMetalDrawable> drawable = state.pendingDrawable;
        if (drawable) {
            state.pendingDrawable = nil;
            return (bmw_handle)(uintptr_t)(__bridge_retained void *)drawable;
        }
        if (![state hasDisplayLink]) {
            drawable = [state.view.metalLayer nextDrawable];
            if (drawable) {
                return (bmw_handle)(uintptr_t)(__bridge_retained void *)drawable;
            }
        }
        return 0;
    }
}

uint64_t bmw_drawable_texture(bmw_handle drawable) {
    @autoreleasepool {
        id<CAMetalDrawable> dr = (__bridge id<CAMetalDrawable>)(void *)(uintptr_t)drawable;
        if (!dr) {
            return 0;
        }
        return (uint64_t)(uintptr_t)(__bridge void *)dr.texture;
    }
}

void bmw_drawable_present(bmw_handle drawable) {
    @autoreleasepool {
        if (drawable == 0) {
            return;
        }
        id<CAMetalDrawable> dr = (__bridge_transfer id<CAMetalDrawable>)(void *)(uintptr_t)drawable;
        [dr present];
    }
}

void bmw_drawable_release(bmw_handle drawable) {
    @autoreleasepool {
        if (drawable == 0) {
            return;
        }
        id<CAMetalDrawable> dr = (__bridge_transfer id<CAMetalDrawable>)(void *)(uintptr_t)drawable;
        (void)dr;
    }
}

uint32_t bmw_window_poll_event(bmw_handle win, bmw_event *out) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (!state || !out) {
            return 0;
        }
        return [state pollEvent:out];
    }
}

uint64_t bmw_window_width(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (!state || !state.view.metalLayer) {
            return 0;
        }
        return (uint64_t)state.view.metalLayer.drawableSize.width;
    }
}

uint64_t bmw_window_height(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (!state || !state.view.metalLayer) {
            return 0;
        }
        return (uint64_t)state.view.metalLayer.drawableSize.height;
    }
}

double bmw_window_scale(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (!state || !state.window) {
            return 1.0;
        }
        double scale = (double)state.window.backingScaleFactor;
        return scale > 0.0 ? scale : 1.0;
    }
}

void bmw_window_set_title(bmw_handle win, const uint8_t *title, uint64_t title_len) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (state && state.window) {
            state.window.title = bmw_ns_string(title, title_len);
        }
    }
}

void bmw_window_toggle_fullscreen(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (state && state.window) {
            [state.window toggleFullScreen:nil];
        }
    }
}

uint32_t bmw_window_is_fullscreen(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (!state || !state.window) {
            return 0;
        }
        return (state.window.styleMask & NSWindowStyleMaskFullScreen) ? 1u : 0u;
    }
}

void bmw_window_set_cursor_visible(bmw_handle win, uint32_t visible) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (!state) {
            return;
        }
        if (visible) {
            if (state.cursorHidden) {
                [NSCursor unhide];
                state.cursorHidden = NO;
            }
        } else if (!state.cursorHidden) {
            [NSCursor hide];
            state.cursorHidden = YES;
        }
    }
}

void bmw_window_set_min_size(bmw_handle win, uint32_t width, uint32_t height) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (state && state.window) {
            state.window.contentMinSize = NSMakeSize((CGFloat)width, (CGFloat)height);
        }
    }
}

void bmw_window_set_max_size(bmw_handle win, uint32_t width, uint32_t height) {
    @autoreleasepool {
        BmwWindowState *state = bmw_state(win);
        if (state && state.window) {
            if (width == 0 || height == 0) {
                state.window.contentMaxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
            } else {
                state.window.contentMaxSize = NSMakeSize((CGFloat)width, (CGFloat)height);
            }
        }
    }
}

void bmw_window_release(bmw_handle win) {
    @autoreleasepool {
        if (win == 0) {
            return;
        }
        BmwWindowState *state = (__bridge_transfer BmwWindowState *)(void *)(uintptr_t)win;
        if (@available(macOS 14.0, *)) {
            if (state.link) {
                [state.link invalidate];
                state.link.delegate = nil;
                state.link = nil;
            }
        }
        state.pendingDrawable = nil;
        if (state.cursorHidden) {
            [NSCursor unhide];
            state.cursorHidden = NO;
        }
        [[NSNotificationCenter defaultCenter] removeObserver:state];
        state.window.delegate = nil;
        state.view.state = nil;
        [state.window close];
    }
}
