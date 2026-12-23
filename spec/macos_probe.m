#import <AppKit/AppKit.h>
#import <GameController/GameController.h>

void *probe_pad(void) {
    @autoreleasepool {
        GCController *controller = [GCController controllerWithExtendedGamepad];
        GCExtendedGamepad *pad = controller.extendedGamepad;
        [pad.buttonA setValue:1];
        [pad.dpad setValueForXAxis:0 yAxis:-1];
        [pad.leftThumbstick setValueForXAxis:0.5 yAxis:1];
        [pad.rightThumbstick setValueForXAxis:-1 yAxis:-0.25];
        [pad.rightTrigger setValue:1];
        return (__bridge_retained void *)@[controller];
    }
}

void probe_release(void *obj) {
    if (obj) CFRelease(obj);
}

void *probe_window(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(20,20,240,160)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        return (__bridge_retained void *)window;
    }
}

void *probe_button(void *window) {
    @autoreleasepool {
        NSView *view = [(__bridge NSWindow *)window contentView];
        for (id node in view.accessibilityChildren) {
            if ([[node accessibilityRole] isEqual:NSAccessibilityButtonRole])
                return (__bridge_retained void *)node;
        }
        return NULL;
    }
}

bool probe_press(void *element) {
    return [(__bridge id)element accessibilityPerformPress];
}

bool probe_label(void *element, const char *label) {
    return [[(__bridge id)element accessibilityLabel] isEqual:@(label)];
}

bool probe_bounds(void *element) {
    NSRect rect = [(__bridge id)element accessibilityFrameInParentSpace];
    return NSEqualRects(rect, NSMakeRect(0,120,120,40));
}

bool probe_focused(void *element) {
    return [(__bridge id)element isAccessibilityFocused];
}

bool probe_visible(void *window, void *element) {
    NSWindow *host = (__bridge NSWindow *)window;
    return [host.accessibilityChildren containsObject:(__bridge id)element];
}
