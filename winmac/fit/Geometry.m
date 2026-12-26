#import <AppKit/AppKit.h>
#import <assert.h>
#include "tools/metal/bridge/odyssey-fit.h"
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1280,720)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:YES];
        assert(!w.isVisible);
        CGRect wide = CGRectMake(0,0,5120,1440);
        // Replay a late Wine reset, after initial sizing, without showing UI.
        NSRect safeFrame = NSMakeRect(1387, 30, 2272, 1310);
        [w setFrame:safeFrame display:NO];
        NSView *content = w.contentView;
        [content setFrameSize:NSMakeSize(2272,1278)];
        NSView *client = [[NSView alloc] initWithFrame:content.bounds];
        NSView *metal = [[NSView alloc] initWithFrame:client.bounds];
        [content addSubview:client];
        [client addSubview:metal];
        [metal setWantsLayer:YES];
        NSRect saved = w.frame;
        for (int i = 0; i < 3; i++) {
            NSRect stale = NSMakeRect(0,0,i == 1 ? 1484 : 1028,i == 1 ? 930 : 746);
            if (i != 2) [client setFrame:stale];
            [metal setFrame:stale];
            assert(odyssey_sync_frames(metal,content));
            assert(NSEqualRects(client.frame,content.bounds) && NSEqualRects(metal.frame,client.bounds));
            assert(!odyssey_sync_frames(metal,content) && NSEqualRects(saved,w.frame));
            CGSize px = odyssey_drawable(metal.bounds.size,metal.bounds.size,CGSizeMake(2560,1440));
            assert(px.width == 2560 && px.height == 1440);
        }
        [content setFrameSize:NSMakeSize(3616,1017)];
        assert(odyssey_sync_frames(metal,content));
        assert(NSEqualRects(metal.frame,content.bounds));
        assert(CGSizeEqualToSize(odyssey_drawable(metal.bounds.size,metal.bounds.size,CGSizeMake(2560,1440)),content.bounds.size));
        assert(!odyssey_sync_frames(metal,[[NSView alloc] initWithFrame:wide]));
        [client removeFromSuperview];
        [metal removeFromSuperview];
        [content addSubview:metal];
        [metal setFrame:NSMakeRect(4,8,1028,746)];
        assert(odyssey_sync_frames(metal,content) && NSEqualRects(metal.frame,content.bounds));
        [metal removeFromSuperview];
        puts("PASS: 1028x746 / 1484x930 delayed resets, resize, direct and nested surface, independent of outer window");
        for (NSScreen *s in NSScreen.screens) {
            NSRect bounds = s.visibleFrame;
            CGSize qhd = CGSizeMake(2560,1440);
            NSRect fit = odyssey_frame(w, bounds, s.backingScaleFactor, qhd);
            assert(!NSIsEmptyRect(fit) && NSContainsRect(bounds, fit));
            [w setFrame:fit display:NO];
            NSSize client = [w contentRectForFrameRect:w.frame].size;
            assert(client.width * 9 == client.height * 16);
            assert(!w.visible && !(w.styleMask & NSWindowStyleMaskFullScreen));
            assert(CGSizeEqualToSize(odyssey_drawable(client,client,qhd), qhd));
            printf("Display %.0fx%.0f @ %.0f: usable %.0fx%.0f, window content %.0fx%.0f, Metal 2560x1440, fit, not fullscreen\n",
                   s.frame.size.width, s.frame.size.height, s.backingScaleFactor, bounds.size.width,
                   bounds.size.height, client.width, client.height);
        }
        for (NSString *m in @[@"1920x1080", @"2560x1440"]) {
            setenv("WINMAC_ODYSSEY_WINDOW",m.UTF8String,1);
            CGSize desired = odyssey_target();
            NSRect rect = odyssey_frame(w, wide, 1, desired);
            NSSize size = [w contentRectForFrameRect:rect].size;
            assert(NSContainsRect(wide, rect) && fabs(NSMidX(rect)-NSMidX(wide)) < 1);
            assert(size.width * 9 == size.height * 16);
            assert(size.height <= desired.height && size.height >= 1035);
            assert(CGSizeEqualToSize(odyssey_drawable(size, size, desired), desired));
            assert(CGSizeEqualToSize(odyssey_drawable(wide.size,wide.size,desired), wide.size));
        }
        unsetenv("WINMAC_ODYSSEY_WINDOW");
        assert(!odyssey_target().height);
        puts("PASS: 16:9 fit, both target sizes, manual ultrawide and disabled defaults");
    }
}
