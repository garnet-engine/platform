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

void garnet_mac_gamepads(void *list, void *context,
                         void (*sample)(void *, int32_t, uint16_t, const float *)) {
    @autoreleasepool {
        NSArray *controllers = list ? (__bridge NSArray *)list : GCController.controllers;
        for (GCController *controller in controllers) {
            GCExtendedGamepad *pad = controller.extendedGamepad;
            if (!pad) continue;
            GCControllerButtonInput *buttons[] = {
                pad.buttonA, pad.buttonB, pad.buttonX, pad.buttonY,
                pad.leftShoulder, pad.rightShoulder, pad.buttonOptions,
                pad.buttonMenu, pad.buttonHome, pad.leftThumbstickButton,
                pad.rightThumbstickButton, pad.dpad.up, pad.dpad.right,
                pad.dpad.down, pad.dpad.left
            };
            uint16_t mask = 0;
            for (unsigned i = 0; i < sizeof(buttons) / sizeof(buttons[0]); ++i)
                if (buttons[i].isPressed) mask |= 1u << i;
            float axes[] = {
                pad.leftThumbstick.xAxis.value, -pad.leftThumbstick.yAxis.value,
                pad.rightThumbstick.xAxis.value, -pad.rightThumbstick.yAxis.value,
                pad.leftTrigger.value * 2 - 1, pad.rightTrigger.value * 2 - 1
            };
            sample(context, controllerID(controller), mask, axes);
        }
    }
}
