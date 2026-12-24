#import <GameController/GameController.h>
#import <objc/runtime.h>

// Main-thread only. Indexes into GCController.controllers change on disconnect.
// Associate the identity with the controller without retaining disconnected pads.
static int32_t controllerID(GCController *controller) {
    static char key;
    static int32_t nextID;
    NSNumber *value = objc_getAssociatedObject(controller, &key);
    if (!value) {
        value = @(nextID++);
        objc_setAssociatedObject(controller, &key, value, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return value.intValue;
}

// Read one button at a time. A strong Objective-C array requires an ARC
// exception cleanup and a fourth unwind personality in Rust + C++ games.
static uint16_t pressed(GCControllerButtonInput *button, unsigned bit) {
    return button.isPressed ? (1u << bit) : 0;
}

void garnet_mac_gamepads(void *list, void *context,
                         void (*sample)(void *, int32_t, uint16_t, const float *)) {
    @autoreleasepool {
        NSArray *controllers = list ? (__bridge NSArray *)list : GCController.controllers;
        for (GCController *controller in controllers) {
            GCExtendedGamepad *pad = controller.extendedGamepad;
            if (!pad) continue;
            uint16_t mask =
                pressed(pad.buttonA, 0) | pressed(pad.buttonB, 1) |
                pressed(pad.buttonX, 2) | pressed(pad.buttonY, 3) |
                pressed(pad.leftShoulder, 4) | pressed(pad.rightShoulder, 5) |
                pressed(pad.buttonOptions, 6) | pressed(pad.buttonMenu, 7) |
                pressed(pad.buttonHome, 8) | pressed(pad.leftThumbstickButton, 9) |
                pressed(pad.rightThumbstickButton, 10) | pressed(pad.dpad.up, 11) |
                pressed(pad.dpad.right, 12) | pressed(pad.dpad.down, 13) |
                pressed(pad.dpad.left, 14);
            float axes[] = {
                pad.leftThumbstick.xAxis.value, -pad.leftThumbstick.yAxis.value,
                pad.rightThumbstick.xAxis.value, -pad.rightThumbstick.yAxis.value,
                pad.leftTrigger.value * 2 - 1, pad.rightTrigger.value * 2 - 1
            };
            sample(context, controllerID(controller), mask, axes);
        }
    }
}
