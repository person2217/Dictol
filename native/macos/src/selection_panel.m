#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <pthread.h>
#include "selection_panel.h"

@interface DictolSelectionPanel : NSPanel <NSWindowDelegate>
@property(nonatomic, assign) int panelId;
@property(nonatomic, assign) BOOL enableLargerThanScreen;
@property(nonatomic, strong) NSWindow *host;
@property(nonatomic, strong) NSView *hostContent;
@property(nonatomic, assign) DictolPanelNotify notify;
@property(nonatomic, assign) BOOL originalHostHasShadow;
@property(nonatomic, assign) BOOL originalHostOpaque;
@property(nonatomic, strong) NSColor *originalHostBackgroundColor;
@property(nonatomic, assign) NSAutoresizingMaskOptions originalContentAutoresizingMask;
@end

@implementation DictolSelectionPanel
// Mouse actions in the toolbar leave keyboard focus with the source app.
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
- (NSRect)constrainFrameRect:(NSRect)frameRect toScreen:(NSScreen *)screen {
  // AppKit can move a floating panel below the menu bar when ordering it front.
  if (self.enableLargerThanScreen) return frameRect;
  return [super constrainFrameRect:frameRect toScreen:screen];
}
- (void)disableSelectionFromMenu:(id)sender {
  // AppKit reports the choice when menu tracking returns.
}
- (void)windowDidResize:(NSNotification *)notification {
  if (self.notify) self.notify(self.panelId, kPanelEventResize);
}
- (void)windowDidEndLiveResize:(NSNotification *)notification {
  if (self.notify) self.notify(self.panelId, kPanelEventResizeEnd);
}
- (void)windowDidMove:(NSNotification *)notification {
  if (self.notify) self.notify(self.panelId, kPanelEventMove);
}
@end

static NSMutableDictionary<NSNumber *, DictolSelectionPanel *> *panels;
static int nextPanelId = 1;
static const NSWindowCollectionBehavior kSelectionPanelCollectionBehavior =
    NSWindowCollectionBehaviorTransient | NSWindowCollectionBehaviorFullScreenAuxiliary |
    NSWindowCollectionBehaviorIgnoresCycle;
static char kDictolConfiguredElectronPanelKey;
static char kDictolLiquidGlassViewKey;
typedef void (*CollectionBehaviorSetter)(id, SEL, NSWindowCollectionBehavior);
typedef BOOL (*CanBecomeMainWindowGetter)(id, SEL);
static CollectionBehaviorSetter electronPanelCollectionBehaviorSetter;
static CollectionBehaviorSetter windowCollectionBehaviorSetter;
static CanBecomeMainWindowGetter electronPanelCanBecomeMainWindowGetter;
static pthread_once_t electronPanelSwizzleOnce = PTHREAD_ONCE_INIT;

static void dictol_electron_panel_set_collection_behavior(
    id self, SEL selector, NSWindowCollectionBehavior behavior) {
  // Keep configured selection panels on their transient fullscreen-auxiliary
  // policy even when Electron later updates window level or always-on-top.
  if (objc_getAssociatedObject(self, &kDictolConfiguredElectronPanelKey)) {
    windowCollectionBehaviorSetter(self, selector, kSelectionPanelCollectionBehavior);
    return;
  }
  electronPanelCollectionBehaviorSetter(self, selector, behavior);
}

static BOOL dictol_electron_panel_can_become_main_window(id self, SEL selector) {
  if (objc_getAssociatedObject(self, &kDictolConfiguredElectronPanelKey)) {
    return NO;
  }
  return electronPanelCanBecomeMainWindowGetter(self, selector);
}

static void install_electron_panel_overrides(void) {
  Class electronPanelClass = NSClassFromString(@"ElectronNSPanel");
  SEL selector = @selector(setCollectionBehavior:);
  Method method = class_getInstanceMethod(electronPanelClass, selector);
  Method windowMethod = class_getInstanceMethod(NSWindow.class, selector);
  SEL canBecomeMainSelector = @selector(canBecomeMainWindow);
  Method canBecomeMainMethod = class_getInstanceMethod(electronPanelClass, canBecomeMainSelector);
  if (!method || !windowMethod || !canBecomeMainMethod) return;

  electronPanelCollectionBehaviorSetter = (CollectionBehaviorSetter)method_getImplementation(method);
  windowCollectionBehaviorSetter = (CollectionBehaviorSetter)method_getImplementation(windowMethod);
  electronPanelCanBecomeMainWindowGetter =
      (CanBecomeMainWindowGetter)method_getImplementation(canBecomeMainMethod);
  // Install on ElectronNSPanel even when the lookup returned a superclass method.
  class_replaceMethod(electronPanelClass, selector,
                      (IMP)dictol_electron_panel_set_collection_behavior,
                      method_getTypeEncoding(method));
  class_replaceMethod(electronPanelClass, canBecomeMainSelector,
                      (IMP)dictol_electron_panel_can_become_main_window,
                      method_getTypeEncoding(canBecomeMainMethod));
}

static NSView *content_view_from_handle(void *viewPointer) {
  // Electron passes a live NSView*. Check its class before reading .window.
  id object = (__bridge id)viewPointer;
  return [object isKindOfClass:NSView.class] ? object : nil;
}

static BOOL supports_window_prevents_activation(NSWindow *window, SEL *getterOut, SEL *setterOut) {
  SEL getter = NSSelectorFromString(@"_preventsActivation");
  SEL setter = NSSelectorFromString(@"_setPreventsActivation:");
  if (![window respondsToSelector:getter] || ![window respondsToSelector:setter]) return NO;
  if (getterOut) *getterOut = getter;
  if (setterOut) *setterOut = setter;
  return YES;
}

bool dictol_is_liquid_glass_supported(void) {
  @autoreleasepool {
#if defined(__MAC_26_0)
    if (@available(macOS 26.0, *)) {
      return NSClassFromString(@"NSGlassEffectView") != nil;
    }
#endif
    return false;
  }
}

static void detach_liquid_glass_from_content_view(NSView *content) {
  if (!content) return;
  NSView *existing = objc_getAssociatedObject(content, &kDictolLiquidGlassViewKey);
  if (existing) {
    [existing removeFromSuperview];
    objc_setAssociatedObject(content, &kDictolLiquidGlassViewKey, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (content.layer) {
      content.layer.cornerRadius = 0;
      content.layer.masksToBounds = NO;
    }
  }
}

static DictolPanelStatus attach_liquid_glass_to_content_view(NSView *content,
                                                             const DictolGlassConfig *config,
                                                             bool *attached) {
  if (!content || !config || !attached) return kPanelInvalidTarget;
  NSWindow *window = content.window;
  if (!window || window.contentView != content) return kPanelInvalidTarget;
  *attached = false;

#if defined(__MAC_26_0)
  if (@available(macOS 26.0, *)) {
    if (NSClassFromString(@"NSGlassEffectView") == nil) return kPanelOK;

    window.opaque = NO;
    window.backgroundColor = NSColor.clearColor;

    NSGlassEffectView *glassView = objc_getAssociatedObject(content, &kDictolLiquidGlassViewKey);
    if (!glassView) {
      glassView = [[NSGlassEffectView alloc] initWithFrame:content.bounds];
      glassView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
      [content addSubview:glassView positioned:NSWindowBelow relativeTo:nil];
      objc_setAssociatedObject(content, &kDictolLiquidGlassViewKey, glassView,
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (glassView.superview != content || content.subviews.firstObject != glassView) {
      [glassView removeFromSuperview];
      [content addSubview:glassView positioned:NSWindowBelow relativeTo:nil];
    }

    glassView.frame = content.bounds;
    glassView.cornerRadius = (CGFloat)config->cornerRadius;
    glassView.style = (config->style == kGlassStyleClear) ? NSGlassEffectViewStyleClear
                                                          : NSGlassEffectViewStyleRegular;
    glassView.tintColor = config->hasTintColor
                              ? [NSColor colorWithSRGBRed:(CGFloat)config->tintRed
                                                    green:(CGFloat)config->tintGreen
                                                     blue:(CGFloat)config->tintBlue
                                                    alpha:(CGFloat)config->tintAlpha]
                              : nil;
    if (config->clipContent) {
      content.wantsLayer = YES;
      content.layer.cornerRadius = (CGFloat)config->cornerRadius;
      content.layer.cornerCurve = kCACornerCurveContinuous;
      content.layer.masksToBounds = YES;
    } else if (content.layer) {
      content.layer.cornerRadius = 0;
      content.layer.masksToBounds = NO;
    }
#if defined(__MAC_27_0)
    if (@available(macOS 27.0, *)) {
      glassView.effectIsInteractive = config->interactive ? YES : NO;
    }
#endif
    *attached = true;
    return kPanelOK;
  }
#endif
  return kPanelOK;
}

DictolPanelStatus dictol_attach_liquid_glass(void *viewPointer, const DictolGlassConfig *config,
                                             bool *attached) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    NSView *content = content_view_from_handle(viewPointer);
    return attach_liquid_glass_to_content_view(content, config, attached);
  }
}

DictolPanelStatus dictol_is_native_window_visible(void *viewPointer, bool *visible) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    NSView *content = content_view_from_handle(viewPointer);
    NSWindow *window = content.window;
    if (!visible || !window || window.contentView != content) return kPanelInvalidTarget;
    *visible = window.isVisible;
    return kPanelOK;
  }
}

DictolPanelStatus dictol_configure_electron_panel(void *viewPointer) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    NSView *content = content_view_from_handle(viewPointer);
    NSWindow *window = content.window;
    if (!window || window.contentView != content) return kPanelInvalidTarget;
    Class electronPanelClass = NSClassFromString(@"ElectronNSPanel");
    if (!electronPanelClass) return kPanelElectronClassMissing;
    if (![window isKindOfClass:electronPanelClass]) return kPanelInvalidTarget;

    // After successful configuration the window keeps the marker for its
    // lifetime so Electron's later updates preserve its panel policy.
    if (pthread_once(&electronPanelSwizzleOnce, install_electron_panel_overrides) != 0 ||
        !windowCollectionBehaviorSetter || !electronPanelCanBecomeMainWindowGetter) {
      return kPanelOverrideUnavailable;
    }

    SEL preventsGetter = NULL;
    SEL preventsSetter = NULL;
    BOOL hasPreventsActivationHook =
        supports_window_prevents_activation(window, &preventsGetter, &preventsSetter);
    BOOL originalPreventsActivation =
        hasPreventsActivationHook ? ((BOOL (*)(id, SEL))objc_msgSend)(window, preventsGetter) : NO;
    NSWindowCollectionBehavior originalBehavior = window.collectionBehavior;
    NSWindowLevel originalLevel = window.level;
    id originalMarker = objc_getAssociatedObject(window, &kDictolConfiguredElectronPanelKey);
    objc_setAssociatedObject(window, &kDictolConfiguredElectronPanelKey, @YES,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    window.collectionBehavior = kSelectionPanelCollectionBehavior;
    window.level = NSScreenSaverWindowLevel;
    // ElectronNSPanel inherits from NSWindow rather than NSPanel, so AppKit
    // leaves its WindowServer prevents-activation tag unset despite the
    // non-activating style mask. Apply it explicitly when AppKit exposes it.
    if (hasPreventsActivationHook) {
      ((void (*)(id, SEL, BOOL))objc_msgSend)(window, preventsSetter, YES);
    }

    // Fail immediately if the requested workspace/fullscreen policy did not
    // survive Electron's setter or AppKit's normalization.
    NSWindowCollectionBehavior behavior = window.collectionBehavior;
    BOOL preventsActivation =
        !hasPreventsActivationHook || ((BOOL (*)(id, SEL))objc_msgSend)(window, preventsGetter);
    BOOL hasRequiredPolicy =
        (behavior & NSWindowCollectionBehaviorCanJoinAllSpaces) == 0 &&
        (behavior & NSWindowCollectionBehaviorManaged) == 0 &&
        (behavior & kSelectionPanelCollectionBehavior) == kSelectionPanelCollectionBehavior &&
        window.level == NSScreenSaverWindowLevel &&
        !window.canBecomeMainWindow &&
        preventsActivation;
    if (!hasRequiredPolicy) {
      if (hasPreventsActivationHook) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(window, preventsSetter, originalPreventsActivation);
      }
      window.level = originalLevel;
      // Restore the value read from the window. Electron's setter can change it.
      windowCollectionBehaviorSetter(window, @selector(setCollectionBehavior:), originalBehavior);
      objc_setAssociatedObject(window, &kDictolConfiguredElectronPanelKey, originalMarker,
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      return kPanelPolicyRejected;
    }
    return kPanelOK;
  }
}

DictolPanelStatus dictol_panel_create(void *viewPointer, DictolPanelOptions options,
                                     DictolPanelNotify notify, int *createdId) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    if (!createdId) return kPanelInvalidTarget;

    NSView *content = content_view_from_handle(viewPointer);
    NSWindow *host = content.window;
    if (!host || host.contentView != content) return kPanelInvalidTarget;

    if ([host isKindOfClass:DictolSelectionPanel.class]) return kPanelInvalidTarget;
    for (DictolSelectionPanel *existing in panels.allValues) {
      if (existing.host == host) return kPanelInvalidTarget;
    }

    // The renderer remains owned by its BrowserWindow; this separate AppKit
    // panel supplies the visible non-activating window around that same view.
    NSWindowStyleMask style = NSWindowStyleMaskNonactivatingPanel;
    style |= NSWindowStyleMaskBorderless;
    if (options.resizable) style |= NSWindowStyleMaskResizable;

    DictolSelectionPanel *panel = [[DictolSelectionPanel alloc]
        initWithContentRect:host.frame
                  styleMask:style
                    backing:NSBackingStoreBuffered
                      defer:NO];
    panel.enableLargerThanScreen = options.enableLargerThanScreen;
    panel.releasedWhenClosed = NO;
    panel.hidesOnDeactivate = NO;
    panel.collectionBehavior = kSelectionPanelCollectionBehavior;
    NSWindowLevel level = options.floating ? NSFloatingWindowLevel : NSScreenSaverWindowLevel;
    panel.level = level;
    panel.ignoresMouseEvents = options.ignoresMouseEvents;
    // The renderer draws the rounded popup surface. Keep the native panel
    // transparent outside that surface so its shadow cannot expose a square
    // background rectangle around the renderer's rounded corners.
    panel.opaque = NO;
    panel.backgroundColor = NSColor.clearColor;
    panel.hasShadow = host.hasShadow;
    panel.minSize = host.minSize;
    panel.movableByWindowBackground = options.movable;
    panel.panelId = nextPanelId++;
    // Fail at the bridge boundary instead of silently creating a panel that
    // violates Dictol's workspace, activation, or fullscreen requirements.
    NSWindowCollectionBehavior behavior = panel.collectionBehavior;
    BOOL hasRequiredPolicy =
        (panel.styleMask & NSWindowStyleMaskNonactivatingPanel) != 0 &&
        panel.level == level && panel.ignoresMouseEvents == options.ignoresMouseEvents &&
        !panel.canBecomeKeyWindow && !panel.canBecomeMainWindow &&
        (behavior & NSWindowCollectionBehaviorCanJoinAllSpaces) == 0 &&
        (behavior & kSelectionPanelCollectionBehavior) == kSelectionPanelCollectionBehavior;
    if (!hasRequiredPolicy) {
      [panel close];
      return kPanelPolicyRejected;
    }

    panel.notify = notify;
    panel.delegate = panel;
    panel.originalHostHasShadow = host.hasShadow;
    panel.originalHostOpaque = host.opaque;
    panel.originalHostBackgroundColor = host.backgroundColor;
    panel.originalContentAutoresizingMask = content.autoresizingMask;

    // Chromium requires its BridgedContentView to remain the actual content
    // view of the visible NSWindow. Do not put an AppKit wrapper above it.
    content.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    host.contentView = [[NSView alloc] initWithFrame:content.frame];
    panel.contentView = content;
    panel.host = host;
    panel.hostContent = content;
    if (!panels) panels = [NSMutableDictionary new];
    panels[@(panel.panelId)] = panel;
    *createdId = panel.panelId;
    // The BrowserWindow is only a hidden owner for Chromium. Clear its native
    // frame decoration so it cannot leave a second rectangular edge behind.
    host.hasShadow = NO;
    host.opaque = NO;
    host.backgroundColor = NSColor.clearColor;
    [host orderOut:nil];
    return kPanelOK;
  }
}

DictolPanelStatus dictol_panel_destroy(int panelId) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    if (!panels[@(panelId)]) return kPanelInvalidTarget;

    DictolSelectionPanel *panel = panels[@(panelId)];
    NSWindow *host = panel.host;
    NSView *content = panel.hostContent;
    // Stop callbacks before reattaching Chromium's view to its Electron owner.
    // The host can then be destroyed without leaving its content in this panel.
    panel.notify = NULL;
    panel.delegate = nil;
    [panel orderOut:nil];
    if (host && content) {
      detach_liquid_glass_from_content_view(content);
      panel.contentView = [[NSView alloc] initWithFrame:content.frame];
      host.contentView = content;
      content.autoresizingMask = panel.originalContentAutoresizingMask;
      host.backgroundColor = panel.originalHostBackgroundColor;
      host.opaque = panel.originalHostOpaque;
      host.hasShadow = panel.originalHostHasShadow;
    }
    [panel close];
    [panels removeObjectForKey:@(panelId)];
    return kPanelOK;
  }
}

DictolPanelStatus dictol_panel_attach_liquid_glass(int panelId, const DictolGlassConfig *config,
                                                   bool *attached) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    if (!panels[@(panelId)]) return kPanelInvalidTarget;
    return attach_liquid_glass_to_content_view(panels[@(panelId)].contentView, config, attached);
  }
}

DictolPanelStatus dictol_panel_show(int panelId) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    if (!panels[@(panelId)]) return kPanelInvalidTarget;
    DictolSelectionPanel *panel = panels[@(panelId)];
    BOOL wasVisible = panel.isVisible;
    [panel orderFrontRegardless];
    if (!wasVisible && panel.isVisible && panel.notify) panel.notify(panelId, kPanelEventShow);
    return kPanelOK;
  }
}

DictolPanelStatus dictol_panel_hide(int panelId) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    if (!panels[@(panelId)]) return kPanelInvalidTarget;
    DictolSelectionPanel *panel = panels[@(panelId)];
    if (!panel.isVisible) return kPanelOK;
    [panel orderOut:nil];
    if (!panel.isVisible && panel.notify) panel.notify(panelId, kPanelEventHide);
    return kPanelOK;
  }
}

static NSPoint disable_menu_anchor(NSPanel *panel, NSSize menuSize) {
  NSView *view = panel.contentView;
  NSRect toolbar = [panel convertRectToScreen:[view convertRect:view.bounds toView:nil]];
  NSPoint cursor = [panel convertPointToScreen:panel.mouseLocationOutsideOfEventStream];

  // With no positioning item, AppKit expects the menu's top-left corner.
  // Use y-up screen coordinates for placement, then convert back into the view.
  NSPoint anchor = NSMakePoint(MIN(MAX(cursor.x, NSMinX(toolbar)), NSMaxX(toolbar)),
                               NSMinY(toolbar));
  NSScreen *screen = panel.screen;
  if (screen) {
    NSRect visible = screen.visibleFrame;
    if (anchor.y - menuSize.height < NSMinY(visible)) {
      anchor.y = NSMaxY(toolbar) + menuSize.height;
    }
    anchor.x = MAX(NSMinX(visible), MIN(anchor.x, NSMaxX(visible) - menuSize.width));
    anchor.y = MIN(NSMaxY(visible), MAX(anchor.y, NSMinY(visible) + menuSize.height));
  }
  return [view convertPoint:[panel convertPointFromScreen:anchor] fromView:nil];
}

DictolPanelStatus dictol_panel_show_disable_menu(int panelId, bool enabled, bool *selected) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    if (!panels[@(panelId)].isVisible || !selected) return kPanelInvalidTarget;

    DictolSelectionPanel *panel = panels[@(panelId)];
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    menu.autoenablesItems = NO;
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"在此应用禁用划词"
                                                action:@selector(disableSelectionFromMenu:)
                                         keyEquivalent:@""];
    item.target = panel;
    item.enabled = enabled;
    [menu addItem:item];

    NSPoint anchor = disable_menu_anchor(panel, menu.size);
    *selected = [menu popUpMenuPositioningItem:nil atLocation:anchor inView:panel.contentView];
    return kPanelOK;
  }
}

DictolPanelStatus dictol_panel_state(int panelId, unsigned int *state) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    if (!panels[@(panelId)] || !state) return kPanelInvalidTarget;
    DictolSelectionPanel *panel = panels[@(panelId)];
    *state = (panel.isVisible ? 1u : 0u) | (panel.isKeyWindow ? 2u : 0u);
    return kPanelOK;
  }
}

DictolPanelStatus dictol_panel_bounds(int panelId, double values[4]) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    if (!panels[@(panelId)] || !values) return kPanelInvalidTarget;
    NSRect frame = panels[@(panelId)].frame;
    NSScreen *primaryScreen = NSScreen.screens.firstObject;
    if (!primaryScreen) return kPanelScreenUnavailable;
    values[0] = frame.origin.x;
    values[1] = NSMaxY(primaryScreen.frame) - NSMaxY(frame);
    values[2] = frame.size.width;
    values[3] = frame.size.height;
    return kPanelOK;
  }
}

DictolPanelStatus dictol_panel_set_bounds(int panelId, double x, double y, double width, double height) {
  @autoreleasepool {
    if (!pthread_main_np()) return kPanelWrongThread;
    if (!panels[@(panelId)]) return kPanelInvalidTarget;
    NSScreen *primaryScreen = NSScreen.screens.firstObject;
    if (!primaryScreen) return kPanelScreenUnavailable;
    NSRect frame = NSMakeRect(x, NSMaxY(primaryScreen.frame) - y - height, width, height);
    DictolSelectionPanel *panel = panels[@(panelId)];
    // A geometry listener can write back the frame it just read without
    // generating another move or resize event for that same frame.
    if (!NSEqualRects(panel.frame, frame)) [panel setFrame:frame display:YES];
    // The reparented Chromium view fills the panel's local content rect.
    panel.contentView.frame = panel.contentView.bounds;
    // Keep Electron's hidden owner in sync with the frame of its visible content.
    NSWindow *host = panel.host;
    if (host) [host setFrame:frame display:NO];
    return kPanelOK;
  }
}
