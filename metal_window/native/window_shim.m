// Objective-C ARC AppKit window and CAMetalLayer host for presenting Metal 4 drawables.
#import "window_shim.h"

#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>

@interface BmwCloseDelegate : NSObject <NSWindowDelegate>
@property (nonatomic, assign) BOOL closed;
@end

@implementation BmwCloseDelegate
- (void)windowWillClose:(NSNotification *)notification {
    (void)notification;
    self.closed = YES;
}
@end

@interface BmwMetalView : NSView
@property (nonatomic, strong) CAMetalLayer *metalLayer;
@end

@implementation BmwMetalView
- (CALayer *)makeBackingLayer {
    return self.metalLayer;
}

- (void)layout {
    [super layout];
    CGFloat scale = self.window ? self.window.backingScaleFactor : 2.0;
    self.metalLayer.contentsScale = scale;
    self.metalLayer.drawableSize = CGSizeMake(self.bounds.size.width * scale, self.bounds.size.height * scale);
}
@end

@interface BmwWindowState : NSObject
@property (nonatomic, strong) NSWindow *window;
@property (nonatomic, strong) BmwMetalView *view;
@property (nonatomic, strong) BmwCloseDelegate *delegate;
@end

@implementation BmwWindowState
@end

static NSString *bmw_ns_string(const uint8_t *ptr, uint64_t len) {
    if (!ptr || len == 0) {
        return @"";
    }
    return [[NSString alloc] initWithBytes:ptr length:(NSUInteger)len encoding:NSUTF8StringEncoding];
}

bmw_handle bmw_window_new(uint32_t width, uint32_t height, const uint8_t *title, uint64_t title_len, uint64_t device_handle) {
    @autoreleasepool {
        id<MTLDevice> dev = (__bridge id<MTLDevice>)(void *)(uintptr_t)device_handle;
        if (!dev) {
            return 0;
        }
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];

        NSRect frame = NSMakeRect(0, 0, (CGFloat)width, (CGFloat)height);
        NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;
        NSWindow *win = [[NSWindow alloc] initWithContentRect:frame styleMask:style backing:NSBackingStoreBuffered defer:NO];
        win.title = bmw_ns_string(title, title_len);
        [win center];

        CAMetalLayer *layer = [CAMetalLayer layer];
        layer.device = dev;
        layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
        layer.framebufferOnly = YES;
        layer.maximumDrawableCount = 3;
        layer.contentsScale = win.backingScaleFactor;
        layer.drawableSize = CGSizeMake((CGFloat)width * win.backingScaleFactor, (CGFloat)height * win.backingScaleFactor);

        BmwMetalView *view = [[BmwMetalView alloc] initWithFrame:frame];
        view.metalLayer = layer;
        view.wantsLayer = YES;
        view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

        BmwCloseDelegate *del = [[BmwCloseDelegate alloc] init];
        del.closed = NO;
        win.delegate = del;
        win.contentView = view;
        [win makeKeyAndOrderFront:nil];
        [app activateIgnoringOtherApps:YES];

        BmwWindowState *state = [[BmwWindowState alloc] init];
        state.window = win;
        state.view = view;
        state.delegate = del;
        return (bmw_handle)(uintptr_t)(__bridge_retained void *)state;
    }
}

uint32_t bmw_window_pump(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = (__bridge BmwWindowState *)(void *)(uintptr_t)win;
        if (!state || state.delegate.closed) {
            return 0;
        }
        NSApplication *app = [NSApplication sharedApplication];
        NSEvent *ev = nil;
        while ((ev = [app nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate distantPast] inMode:NSDefaultRunLoopMode dequeue:YES]) != nil) {
            [app sendEvent:ev];
        }
        [app updateWindows];
        return state.delegate.closed ? 0u : 1u;
    }
}

bmw_handle bmw_window_next_drawable(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = (__bridge BmwWindowState *)(void *)(uintptr_t)win;
        if (!state) {
            return 0;
        }
        id<CAMetalDrawable> drawable = [state.view.metalLayer nextDrawable];
        if (!drawable) {
            return 0;
        }
        return (bmw_handle)(uintptr_t)(__bridge_retained void *)drawable;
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

uint64_t bmw_window_width(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = (__bridge BmwWindowState *)(void *)(uintptr_t)win;
        return state ? (uint64_t)state.view.metalLayer.drawableSize.width : 0;
    }
}

uint64_t bmw_window_height(bmw_handle win) {
    @autoreleasepool {
        BmwWindowState *state = (__bridge BmwWindowState *)(void *)(uintptr_t)win;
        return state ? (uint64_t)state.view.metalLayer.drawableSize.height : 0;
    }
}

void bmw_window_set_title(bmw_handle win, const uint8_t *title, uint64_t title_len) {
    @autoreleasepool {
        BmwWindowState *state = (__bridge BmwWindowState *)(void *)(uintptr_t)win;
        if (state && state.window) {
            state.window.title = bmw_ns_string(title, title_len);
        }
    }
}

void bmw_window_release(bmw_handle win) {
    @autoreleasepool {
        if (win == 0) {
            return;
        }
        BmwWindowState *state = (__bridge_transfer BmwWindowState *)(void *)(uintptr_t)win;
        state.window.delegate = nil;
        [state.window close];
    }
}
