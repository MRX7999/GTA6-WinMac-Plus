// Only the local optional bridge includes this file. All window operations run
// on the main thread and target the view associated with this Metal layer.
// No full screen, display-mode switch, AX events, or tracking another app.
static CGSize odyssey_target(void) {
    const char *s = getenv("WINMAC_ODYSSEY_WINDOW");
    if (s && !strcmp(s, "2560x1440")) return CGSizeMake(2560, 1440);
    if (s && !strcmp(s, "1920x1080")) return CGSizeMake(1920, 1080);
    return CGSizeZero;
}
static NSRect odyssey_frame(NSWindow *w, NSRect visible, CGFloat scale, NSSize target) {
    if (!w || scale <= 0 || target.height <= 0) return NSZeroRect;
    // Reserve the title bar, menu bar and Dock. Keep the content in exact
    // 16-by-9 units, even when the screen can't show all 1440 rows in a window.
    NSRect room = [w contentRectForFrameRect:NSInsetRect(visible, 4, 4)];
    CGFloat k = floor(fmin(fmin(room.size.width / 16, room.size.height / 9),
                           target.height / (9 * scale)));
    if (k < 24) return NSZeroRect;
    NSRect rect = [w frameRectForContentRect:NSMakeRect(0, 0, k * 16, k * 9)];
    rect.origin = NSMakePoint(floor(NSMidX(visible) - NSWidth(rect) / 2),
                              floor(NSMidY(visible) - NSHeight(rect) / 2));
    return NSContainsRect(visible, rect) ? rect : NSZeroRect;
}
static CGSize odyssey_drawable(CGSize points, CGSize current, CGSize target) {
    // A fixed 2560x1440 drawable on a 32:9 window would stretch it a second
    // time. In a differently shaped window give the original Fit viewport the
    // actual bounds. The normal preset window instead gets the exact output.
    if (target.height > 0 && points.width >= 16 && points.height >= 9 &&
        fabs(points.width - points.height * 16.0 / 9.0) < 1.1) return target;
    return current;
}
// Plus on Apple family 9 (M3 Pro), x86_64 Wine. A delayed client-size event
// can put the old 1028x746 surface back inside the 2272x1278 content view,
// well after launch. Match the two child views, not the user's outer frame.
static __weak NSView *odyssey_owner;
static BOOL odyssey_sync_frames(NSView *metal, NSView *content) {
    NSView *client = metal.superview;
    if (!client || !content || (client != content && client.superview != content) ||
        NSIsEmptyRect(content.bounds)) return NO;
    BOOL changed = NO;
    if (client != content && !NSEqualRects(client.frame, content.bounds)) {
        [client setFrame:content.bounds];
        changed = YES;
    }
    if (!NSEqualRects(metal.frame, client.bounds)) {
        [metal setFrame:client.bounds];
        changed = YES;
    }
    return changed;
}
static BOOL odyssey_sync_content(NSView *metal) {
    NSWindow *window = metal.window;
    if (!window || !window.visible || window.miniaturized || window.inLiveResize ||
        window.parentWindow || (window.styleMask & NSWindowStyleMaskFullScreen)) return NO;
    return odyssey_sync_frames(metal, window.contentView);
}
// Called by the existing periodic main-thread refit before sampling layer.bounds.
// NSWindow positioning is still a one-shot, asynchronous operation. Never
// call setFrame: on the window, center it or change display modes here.
static void odyssey_maintain(NSView *metal) {
    if (!metal || metal != odyssey_owner) return;
    NSSize old = metal.bounds.size;
    if (odyssey_sync_content(metal)) {
        NSSize size = metal.bounds.size;
        static unsigned fixes;
        if (++fixes <= 8 || !(fixes % 120))
            fprintf(stderr, "Odyssey Fit: repaired client %.0fx%.0f -> %.0fx%.0f, window unchanged (#%u)\n",
                    old.width, old.height, size.width, size.height, fixes);
    }
}
static void odyssey_start_once(NSView *view, CGSize target, void (^refit)(void)) {
    static BOOL scheduled;
    if (scheduled || !target.height || ![view isKindOfClass:NSView.class]) return;
    NSWindow *win = view.window;
    if (!win || !win.visible || !win.screen || !win.contentView) return;
    scheduled = YES;
    __weak NSView *weakView = view;
    // Never resize in a synchronous winemac callback or while holding its locks.
    dispatch_async(dispatch_get_main_queue(), ^{
        NSView *live = weakView;
        NSWindow *w = live.window;
        if (!w || !w.visible || w.miniaturized || w.inLiveResize || w.parentWindow ||
            (w.styleMask & NSWindowStyleMaskFullScreen)) { scheduled = NO; return; }
        NSScreen *screen = w.screen;
        for (NSScreen *s in NSScreen.screens) {
            NSSize res = s.frame.size;
            if (res.height > 0 && fabs(res.width / res.height - 32.0/9.0) < 0.02 &&
                res.width * s.backingScaleFactor >= 5000) { screen = s; break; }
        }
        NSRect rect = odyssey_frame(w, screen.visibleFrame, screen.backingScaleFactor, target);
        if (NSIsEmptyRect(rect)) { scheduled = NO; return; }
        [w setFrame:rect display:YES animate:NO];
        odyssey_owner = live;
        odyssey_sync_content(live);
        [w.contentView layoutSubtreeIfNeeded];
        // The first screens can stay on a single frame. Do not wait for the
        // next periodic (30th) present before adjusting drawableSize.
        refit();
        NSSize content = w.contentView.bounds.size;
        fprintf(stderr, "Odyssey Fit: requested %.0fx%.0f, client %.0fx%.0f pt, scale %.1f, fullscreen=%d\n",
                target.width, target.height, content.width, content.height, w.backingScaleFactor,
                !!(w.styleMask & NSWindowStyleMaskFullScreen));
        // Let Wine finish its deferred window geometry notifications. Never
        // reapply the initial window frame after a possible manual resize.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            NSView *v = weakView;
            if (!v || v.window != w || !w.visible || (w.styleMask & NSWindowStyleMaskFullScreen)) return;
            refit();
        });
    });
}
