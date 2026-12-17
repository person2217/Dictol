#import <AppKit/AppKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <assert.h>
#include <string.h>
#include "selection_panel.h"

// Build from the repository root:
// xcrun clang -fobjc-arc -fblocks -framework AppKit -framework QuartzCore -I native/macos/src \
//   tests/native/macos/panel-collection-behavior.m native/macos/src/selection_panel.m \
//   -o /tmp/dictol-panel-collection-behavior
// Run with `inherited` and `local` in separate processes because the production
// bridge installs its override only once.
@interface TestPanelParent : NSWindow
@property(nonatomic, assign) BOOL rejectPanelLevel;
@end

@implementation TestPanelParent
- (BOOL)canBecomeMainWindow {
  return YES;
}
- (void)setCollectionBehavior:(NSWindowCollectionBehavior)behavior {
  [super setCollectionBehavior:NSWindowCollectionBehaviorCanJoinAllSpaces];
}
- (void)setLevel:(NSWindowLevel)level {
  [super setLevel:self.rejectPanelLevel && level == NSScreenSaverWindowLevel
                      ? NSFloatingWindowLevel : level];
}
@end

@interface TestFlippedView : NSView
@end

@implementation TestFlippedView
- (BOOL)isFlipped { return YES; }
@end

static NSWindow *make_panel(Class panelClass) {
  return [[panelClass alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
                                      styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskNonactivatingPanel
                                        backing:NSBackingStoreBuffered
                                          defer:NO];
}

static BOOL window_prevents_activation(NSWindow *window) {
  SEL getter = NSSelectorFromString(@"_preventsActivation");
  assert([window respondsToSelector:getter]);
  return ((BOOL (*)(id, SEL))objc_msgSend)(window, getter);
}

static BOOL test_menu_selection;
static BOOL expect_menu_above;
static BOOL capture_menu_popup(NSMenu *menu, SEL selector, NSMenuItem *item, NSPoint point, NSView *view) {
  assert(item == nil && view.window.screen);
  NSPoint anchor = [view.window convertPointToScreen:[view convertPoint:point toView:nil]];
  NSRect visible = view.window.screen.visibleFrame;
  assert(anchor.x >= NSMinX(visible) && anchor.x + menu.size.width <= NSMaxX(visible));
  assert(anchor.y <= NSMaxY(visible) && anchor.y - menu.size.height >= NSMinY(visible));
  NSRect toolbar = [view.window convertRectToScreen:[view convertRect:view.bounds toView:nil]];
  CGFloat expectedY = expect_menu_above ? NSMaxY(toolbar) + menu.size.height : NSMinY(toolbar);
  assert(anchor.y == expectedY);
  NSMenuItem *action = [menu itemAtIndex:0];
  assert(action.isEnabled == test_menu_selection);
  assert([action.target respondsToSelector:action.action]);
  return test_menu_selection;
}

int main(int argc, char **argv) {
  @autoreleasepool {
    assert(argc == 2);
    BOOL hasLocalSetter = strcmp(argv[1], "local") == 0;
    assert(hasLocalSetter || strcmp(argv[1], "inherited") == 0);
    [NSApplication sharedApplication];

    SEL setter = @selector(setCollectionBehavior:);
    Class parent = TestPanelParent.class;
    Method parentMethod = class_getInstanceMethod(parent, setter);
    IMP parentSetter = method_getImplementation(parentMethod);
    IMP windowSetter = class_getMethodImplementation(NSWindow.class, setter);
    NSWindow *sibling = make_panel(parent);
    assert(dictol_configure_electron_panel((__bridge void *)sibling.contentView) ==
           kPanelElectronClassMissing);
    Class electronPanel = objc_allocateClassPair(parent, "ElectronNSPanel", 0);
    assert(electronPanel);
    if (hasLocalSetter) {
      assert(class_addMethod(electronPanel, setter, parentSetter, method_getTypeEncoding(parentMethod)));
    }
    objc_registerClassPair(electronPanel);

    NSWindow *configured = make_panel(electronPanel);
    NSWindow *unconfigured = make_panel(electronPanel);
    assert(!window_prevents_activation(configured));
    assert(!window_prevents_activation(unconfigured));
    assert(!window_prevents_activation(sibling));
    assert(dictol_configure_electron_panel((__bridge void *)sibling.contentView) == kPanelInvalidTarget);
    assert(dictol_configure_electron_panel((__bridge void *)configured.contentView) == kPanelOK);
    assert(class_getMethodImplementation(parent, setter) == parentSetter);
    assert(class_getMethodImplementation(NSWindow.class, setter) == windowSetter);

    const NSWindowCollectionBehavior expectedBehavior =
        NSWindowCollectionBehaviorTransient | NSWindowCollectionBehaviorFullScreenAuxiliary |
        NSWindowCollectionBehaviorIgnoresCycle;
    assert(configured.collectionBehavior == expectedBehavior);
    assert(!configured.canBecomeMainWindow);
    assert(unconfigured.canBecomeMainWindow);
    assert(sibling.canBecomeMainWindow);
    assert(window_prevents_activation(configured));
    assert(!window_prevents_activation(unconfigured));
    assert(!window_prevents_activation(sibling));

    configured.collectionBehavior =
        NSWindowCollectionBehaviorManaged | NSWindowCollectionBehaviorTransient;
    unconfigured.collectionBehavior = NSWindowCollectionBehaviorTransient;
    sibling.collectionBehavior = NSWindowCollectionBehaviorTransient;
    assert(configured.collectionBehavior == expectedBehavior);
    assert((configured.collectionBehavior & NSWindowCollectionBehaviorManaged) == 0);
    assert((configured.collectionBehavior & NSWindowCollectionBehaviorCanJoinAllSpaces) == 0);
    assert(unconfigured.collectionBehavior == NSWindowCollectionBehaviorCanJoinAllSpaces);
    assert(sibling.collectionBehavior == NSWindowCollectionBehaviorCanJoinAllSpaces);

    // A later change to the base setter must not affect configured panels.
    Method baseMethod = class_getInstanceMethod(NSWindow.class, setter);
    IMP replacement = imp_implementationWithBlock(^(NSWindow *window, NSWindowCollectionBehavior behavior) {});
    method_setImplementation(baseMethod, replacement);
    configured.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces;
    method_setImplementation(baseMethod, windowSetter);
    imp_removeBlock(replacement);
    assert(configured.collectionBehavior == expectedBehavior);

    // Force readback failure after both policy fields have been written. Test
    // rollback with and without a previous configuration marker.
    ((void (*)(id, SEL, NSWindowCollectionBehavior))windowSetter)(
        unconfigured, setter, NSWindowCollectionBehaviorTransient);
    for (TestPanelParent *panel in @[configured, unconfigured]) {
      panel.level = NSNormalWindowLevel;
      NSWindowCollectionBehavior originalBehavior = panel.collectionBehavior;
      panel.rejectPanelLevel = YES;
      assert(dictol_configure_electron_panel((__bridge void *)panel.contentView) == kPanelPolicyRejected);
      assert(panel.level == NSNormalWindowLevel);
      assert(panel.collectionBehavior == originalBehavior);
      assert(panel.canBecomeMainWindow == (panel != configured));
      assert(window_prevents_activation(panel) == (panel == configured));
      panel.collectionBehavior = NSWindowCollectionBehaviorIgnoresCycle;
      assert(panel.collectionBehavior == (panel == configured
          ? expectedBehavior : NSWindowCollectionBehaviorCanJoinAllSpaces));
    }

    // The bridge accepts an NSView handle. A different live Objective-C object
    // should be rejected before sending it view-specific messages.
    int toolbarId, highlightId;
    DictolPanelOptions toolbarOptions = {0};
    DictolPanelOptions highlightOptions = {
      .floating = true, .ignoresMouseEvents = true, .enableLargerThanScreen = true
    };
    assert(dictol_panel_create((__bridge void *)sibling, toolbarOptions, NULL, &toolbarId) ==
           kPanelInvalidTarget);
    if (hasLocalSetter) {
      sibling.contentView = [[TestFlippedView alloc] initWithFrame:sibling.contentView.frame];
    }
    NSView *content = sibling.contentView;
    sibling.hasShadow = YES;
    sibling.opaque = YES;
    sibling.backgroundColor = NSColor.redColor;
    content.autoresizingMask = NSViewMinXMargin;
    assert(dictol_panel_create((__bridge void *)content, toolbarOptions, NULL, &toolbarId) == kPanelOK);
    assert(sibling.contentView != content);
    assert((content.window.collectionBehavior & NSWindowCollectionBehaviorIgnoresCycle) != 0);
    assert(dictol_panel_show(toolbarId) == kPanelOK);
    assert(!content.window.canBecomeKeyWindow && !content.window.isKeyWindow);
    assert(content.window.level == NSScreenSaverWindowLevel && !content.window.ignoresMouseEvents);
    NSWindow *host = make_panel(parent);
    NSView *highlight = host.contentView;
    assert(dictol_panel_create((__bridge void *)highlight, highlightOptions, NULL, &highlightId) == kPanelOK);
    assert(highlightId != toolbarId);
    assert(dictol_panel_set_bounds(highlightId, 140, 2, 58, 21) == kPanelOK);
    NSRect requestedFrame = highlight.window.frame;
    assert(dictol_panel_show(highlightId) == kPanelOK);
    assert(NSEqualRects(highlight.window.frame, requestedFrame));
    assert(highlight.window.level == NSFloatingWindowLevel && highlight.window.ignoresMouseEvents);
    assert(highlight.window.collectionBehavior == content.window.collectionBehavior);
    assert(!(highlight.window.collectionBehavior & NSWindowCollectionBehaviorCanJoinAllSpaces));
    assert(!highlight.window.canBecomeKeyWindow && !highlight.window.isKeyWindow);
    assert(dictol_panel_hide(highlightId) == kPanelOK);
    assert(content.window.isVisible);
    assert(dictol_panel_destroy(highlightId) == kPanelOK);
    assert(highlight.window == host);
    assert(dictol_panel_show(highlightId) == kPanelInvalidTarget);
    NSRect visible = content.window.screen.visibleFrame;
    NSRect primary = NSScreen.screens.firstObject.frame;
    Method popup = class_getInstanceMethod(NSMenu.class, @selector(popUpMenuPositioningItem:atLocation:inView:));
    IMP originalPopup = method_setImplementation(popup, (IMP)capture_menu_popup);
    for (int atBottom = 0; atBottom < 2; atBottom++) {
      expect_menu_above = atBottom != 0;
      CGFloat toolbarBottom = expect_menu_above ? NSMinY(visible) : NSMidY(visible);
      assert(dictol_panel_set_bounds(toolbarId, NSMaxX(visible) - 100,
                                     NSMaxY(primary) - toolbarBottom - 100, 100, 100) == kPanelOK);
      for (int choice = 0; choice < 2; choice++) {
        test_menu_selection = choice != 0;
        bool selected = !test_menu_selection;
        assert(dictol_panel_show_disable_menu(toolbarId, test_menu_selection, &selected) == kPanelOK);
        assert(selected == test_menu_selection);
      }
    }
    method_setImplementation(popup, originalPopup);
    assert(dictol_panel_destroy(toolbarId) == kPanelOK);
    assert(sibling.contentView == content);
    assert(sibling.hasShadow && sibling.opaque);
    assert([sibling.backgroundColor isEqual:NSColor.redColor]);
    assert(content.autoresizingMask == NSViewMinXMargin);
  }
  return 0;
}
