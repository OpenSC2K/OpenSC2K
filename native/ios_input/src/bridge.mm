// UIKit bridge for iPadOS pointer devices. Godot does not expose raw trackpad
// hover or two-finger scroll to GDScript on iOS, so we install gesture
// recognizers on the app's root view and expose their state as plain C.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <stdlib.h>
#include <string.h>

@class OpenSC2KPointerTarget;

static CGPoint osc2k_pointer_position = {-1.0, -1.0};
static CGPoint osc2k_pending_scroll = {0.0, 0.0};
// UIGestureRecognizer targets are weak: keep the target alive.
static OpenSC2KPointerTarget *osc2k_target;

@interface OpenSC2KPointerTarget : NSObject
- (void)handleHover:(UIHoverGestureRecognizer *)recognizer;
- (void)handlePan:(UIPanGestureRecognizer *)recognizer;
@end

@implementation OpenSC2KPointerTarget {
    int _hover_logs;
    int _pan_logs;
}

- (void)handleHover:(UIHoverGestureRecognizer *)recognizer {
    osc2k_pointer_position = [recognizer locationInView:recognizer.view];
    if (_hover_logs++ < 5) {
        NSLog(@"OSC2K hover state=%ld point=%@", (long)recognizer.state,
              NSStringFromCGPoint(osc2k_pointer_position));
    }
}

- (void)handlePan:(UIPanGestureRecognizer *)recognizer {
    CGPoint delta = [recognizer translationInView:recognizer.view];
    if (_pan_logs++ < 10) {
        NSLog(@"OSC2K pan state=%ld delta=%@", (long)recognizer.state, NSStringFromCGPoint(delta));
    }
    osc2k_pending_scroll.x += delta.x;
    osc2k_pending_scroll.y += delta.y;
    [recognizer setTranslation:CGPointZero inView:recognizer.view];
}

@end

static NSURL *osc2k_sync_url;

@interface OpenSC2KSyncPickerDelegate : NSObject <UIDocumentPickerDelegate>
@end

@implementation OpenSC2KSyncPickerDelegate

- (void)documentPicker:(UIDocumentPickerViewController *)controller
didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (url == nil) {
        return;
    }

    // iOS does not use security-scoped bookmark options. First take scoped
    // access to the picked URL, then store an ordinary bookmark to its path.
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSError *error = nil;
    NSData *bookmark = [url bookmarkDataWithOptions:0
                            includingResourceValuesForKeys:nil
                                             relativeToURL:nil
                                                     error:&error];
    NSLog(@"OSC2K sync pick url=%@ scoped=%d bookmark=%@", url, scoped, bookmark ? @"ok" : @"failed");
    if (bookmark != nil) {
        [NSUserDefaults.standardUserDefaults setObject:bookmark forKey:@"OSC2KSyncFolder"];
        osc2k_sync_url = url;
        NSLog(@"OSC2K sync folder: %@", url.path);
    } else {
        NSLog(@"OSC2K sync bookmark failed: %@", error);
    }
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
}

@end

extern "C" void osc2k_bridge_pick_sync_folder(void) {
    NSLog(@"OSC2K pick sync folder requested");
    static OpenSC2KSyncPickerDelegate *delegate;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        delegate = [OpenSC2KSyncPickerDelegate new];
    });

    if (@available(iOS 14.0, *)) {
        static UIDocumentPickerViewController *picker;
        picker = [[UIDocumentPickerViewController alloc]
            initForOpeningContentTypes:@[UTTypeFolder]];
        picker.delegate = delegate;
        picker.allowsMultipleSelection = NO;

        // keyWindow is unreliable for scene-based apps. Find a window from
        // the connected scene, then present from its topmost controller.
        UIViewController *presenter = nil;
        UIWindow *window = nil;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) {
                continue;
            }
            UIWindowScene *window_scene = (UIWindowScene *)scene;
            window = window_scene.keyWindow ?: window_scene.windows.firstObject;
            presenter = window.rootViewController;
            if (presenter != nil) {
                break;
            }
        }
        while (presenter.presentedViewController != nil) {
            presenter = presenter.presentedViewController;
        }

        NSLog(@"OSC2K pick sync folder window=%@ presenter=%@", window, presenter);
        [presenter presentViewController:picker animated:YES completion:nil];
    }
}

extern "C" const char *osc2k_bridge_sync_folder(char *buffer, size_t size) {
    if (buffer == NULL || size == 0) {
        return "";
    }

    buffer[0] = 0;
    NSData *bookmark = [NSUserDefaults.standardUserDefaults objectForKey:@"OSC2KSyncFolder"];
    if (bookmark == nil) {
        return buffer;
    }

    NSError *error = nil;
    BOOL stale = NO;
    NSURL *url = [NSURL URLByResolvingBookmarkData:bookmark
                                           options:0
                                     relativeToURL:nil
                               bookmarkDataIsStale:&stale
                                             error:&error];
    if (url == nil) {
        return buffer;
    }

    [url startAccessingSecurityScopedResource];
    osc2k_sync_url = url;
    NSLog(@"OSC2K sync resolved url=%@ stale=%d error=%@", url, stale, error);
    const char *path = url.path.UTF8String;
    strncpy(buffer, path, size - 1);
    buffer[size - 1] = 0;
    return buffer;
}

extern "C" void osc2k_bridge_attach(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIWindow *window = UIApplication.sharedApplication.keyWindow;
        if (window == nil) {
            window = UIApplication.sharedApplication.windows.firstObject;
        }
        UIView *view = window.rootViewController.view ?: window.subviews.firstObject;
        NSLog(@"OSC2K bridge attach window=%@ view=%@ subviews=%@", window, view, view.subviews);
        if (window == nil) {
            return;
        }

        osc2k_target = [OpenSC2KPointerTarget new];
        OpenSC2KPointerTarget *target = osc2k_target;

        // Attach to the window, not the SwiftUI hosting view: the hosting view
        // does not forward pointer hover or trackpad scroll to recognizers.
        UIHoverGestureRecognizer *hover = [[UIHoverGestureRecognizer alloc] initWithTarget:target
                                                                                    action:@selector(handleHover:)];
        hover.cancelsTouchesInView = NO;
        hover.delaysTouchesBegan = NO;
        [window addGestureRecognizer:hover];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:target
                                                                              action:@selector(handlePan:)];
        pan.cancelsTouchesInView = NO;
        pan.delaysTouchesBegan = NO;
        if (@available(iOS 13.4, *)) {
            pan.allowedScrollTypesMask = UIScrollTypeMaskAll;
        }
        [window addGestureRecognizer:pan];
    });
}

extern "C" void osc2k_bridge_pointer(double *x, double *y) {
    *x = osc2k_pointer_position.x;
    *y = osc2k_pointer_position.y;
}

extern "C" void osc2k_bridge_take_scroll(double *x, double *y) {
    *x = osc2k_pending_scroll.x;
    *y = osc2k_pending_scroll.y;
    osc2k_pending_scroll = CGPointZero;
}

extern "C" void osc2k_bridge_quit(void) {
    // iPadOS has no public API to terminate an app. Suspending it is the
    // graceful equivalent: it leaves the app and stops its audio.
    UIApplication *application = UIApplication.sharedApplication;
    SEL suspend = NSSelectorFromString(@"suspend");
    if ([application respondsToSelector:suspend]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [application performSelector:suspend];
#pragma clang diagnostic pop
    } else {
        _exit(0);
    }
}
