#import <AppKit/AppKit.h>

// AppKit owns no pointers to the Crystal heap. Deliver actions on the next poll
// so an accessibility request cannot re-enter layout or mutate a closing frame.
@interface GarnetAXElement : NSAccessibilityElement
@property(nonatomic, weak) NSMutableArray<GarnetAXElement *> *queue;
@property(nonatomic) uint64_t token;
@property(nonatomic) BOOL actionable;
@end

@implementation GarnetAXElement
- (BOOL)accessibilityPerformPress {
    if (!self.queue || !self.actionable || !self.isAccessibilityEnabled) return NO;
    [self.queue addObject:self];
    return YES;
}
- (BOOL)isAccessibilitySelectorAllowed:(SEL)selector {
    if (selector == @selector(accessibilityPerformPress))
        return self.queue && self.actionable && self.isAccessibilityEnabled;
    return [super isAccessibilitySelectorAllowed:selector];
}
@end

@interface GarnetAXTree : NSObject
@property(nonatomic, weak) NSView *view;
@property(nonatomic, strong) NSArray *original;
@property(nonatomic, strong) NSMutableDictionary<NSNumber *, GarnetAXElement *> *nodes;
@property(nonatomic, strong) NSMutableArray<GarnetAXElement *> *queue;
@property(nonatomic, strong) NSMutableArray<GarnetAXElement *> *order;
@property(nonatomic, weak) GarnetAXElement *focused;
@end
@implementation GarnetAXTree
@end

void *garnet_ax_open(void *window) {
    @autoreleasepool {
        NSView *view = [(__bridge NSWindow *)window contentView];
        if (!view) return NULL;
        GarnetAXTree *tree = [GarnetAXTree new];
        tree.view = view;
        tree.original = view.accessibilityChildren;
        tree.nodes = [NSMutableDictionary new];
        tree.queue = [NSMutableArray new];
        tree.order = [NSMutableArray new];
        return (__bridge_retained void *)tree;
    }
}

void garnet_ax_node(void *handle, uint64_t token, const char *role, const char *label,
                    const char *value, bool enabled, bool focused, bool actionable,
                    float x, float y, float w, float h) {
    @autoreleasepool {
        GarnetAXTree *tree = (__bridge GarnetAXTree *)handle;
        NSView *view = tree.view;
        if (!view) return;
        GarnetAXElement *node = tree.nodes[@(token)];
        BOOL existing = node != nil;
        if (!node) {
            node = [GarnetAXElement new];
            node.token = token;
            node.queue = tree.queue;
            node.accessibilityParent = view;
            tree.nodes[@(token)] = node;
        }
        node.accessibilityRole = @(role);
        node.accessibilityLabel = label ? @(label) : nil;
        id next = value ? @(value) : nil;
        if ([node.accessibilityRole isEqual:NSAccessibilityCheckBoxRole] ||
            [node.accessibilityRole isEqual:NSAccessibilityRadioButtonRole])
            next = @([next isEqual:@"On"] || [next boolValue]);
        BOOL changed = node.accessibilityValue != next && ![node.accessibilityValue isEqual:next];
        node.accessibilityValue = next;
        node.accessibilityEnabled = enabled;
        node.accessibilityFocused = focused;
        node.actionable = actionable;
        NSRect bounds = view.bounds;
        node.accessibilityFrameInParentSpace = NSMakeRect(
            NSMinX(bounds) + x * NSWidth(bounds),
            NSMinY(bounds) + (view.isFlipped ? y : 1 - y - h) * NSHeight(bounds),
            w * NSWidth(bounds), h * NSHeight(bounds));
        [tree.order addObject:node];
        if (existing && changed)
            NSAccessibilityPostNotification(node, NSAccessibilityValueChangedNotification);
    }
}

void garnet_ax_commit(void *handle) {
    @autoreleasepool {
        GarnetAXTree *tree = (__bridge GarnetAXTree *)handle;
        NSView *view = tree.view;
        NSMutableArray *children = [NSMutableArray arrayWithArray:tree.original];
        [children addObjectsFromArray:tree.order];
        if (![view.accessibilityChildren isEqual:children]) {
            NSSet *visible = [NSSet setWithArray:tree.order];
            for (GarnetAXElement *node in tree.nodes.allValues) {
                if (![visible containsObject:node]) {
                    node.queue = nil;
                    node.accessibilityParent = nil;
                    [tree.nodes removeObjectForKey:@(node.token)];
                }
            }
            view.accessibilityChildren = children;
            NSAccessibilityPostNotification(view, NSAccessibilityLayoutChangedNotification);
        }
        GarnetAXElement *focus = nil;
        for (GarnetAXElement *node in tree.order)
            if (node.isAccessibilityFocused) { focus = node; break; }
        if (focus && focus != tree.focused)
            NSAccessibilityPostNotification(focus, NSAccessibilityFocusedUIElementChangedNotification);
        tree.focused = focus;
        [tree.order removeAllObjects];
    }
}

uint64_t garnet_ax_take(void *handle) {
    @autoreleasepool {
        GarnetAXTree *tree = (__bridge GarnetAXTree *)handle;
        while (tree.queue.count) {
            GarnetAXElement *node = tree.queue.firstObject;
            [tree.queue removeObjectAtIndex:0];
            if (node.queue && node.actionable && node.isAccessibilityEnabled) return node.token;
        }
        return 0;
    }
}

void garnet_ax_close(void *handle) {
    @autoreleasepool {
        GarnetAXTree *tree = (__bridge_transfer GarnetAXTree *)handle;
        for (GarnetAXElement *node in tree.nodes.allValues) {
            node.queue = nil;
            node.accessibilityParent = nil;
        }
        tree.view.accessibilityChildren = tree.original;
    }
}
