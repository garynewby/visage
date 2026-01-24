/* Copyright Vital Audio, LLC
 *
 * Permission is hereby granted, free of charge, to any person obtaining a
 * copy of this software and associated documentation files (the "Software"),
 * to deal in the Software without restriction, including without limitation
 * the rights to use, copy, modify, merge, publish, distribute, sublicense,
 * and/or sell copies of the Software, and to permit persons to whom the
 * Software is furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
 * THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
 * FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
 * DEALINGS IN THE SOFTWARE.
 */

#if VISAGE_IOS
#include "windowing_ios.h"

#include "visage_utils/file_system.h"
#include "visage_utils/time_utils.h"

#include <cmath>
#include <map>

namespace visage {

  class NativeWindowLookup {
  public:
    static NativeWindowLookup& instance() {
      static NativeWindowLookup instance;
      return instance;
    }

    void addWindow(WindowIOS* window) { native_window_lookup_[window->nativeHandle()] = window; }

    void removeWindow(WindowIOS* window) {
      if (native_window_lookup_.count(window->nativeHandle()))
        native_window_lookup_.erase(window->nativeHandle());
    }

    bool anyWindowOpen() const {
      for (auto& window : native_window_lookup_) {
        if (window.second->isShowing())
          return true;
      }
      return false;
    }

    void closeAll() const {
      auto windows = native_window_lookup_;
      for (auto& window : windows)
        window.second->close();
    }

    bool requestAllToClose() const {
      bool result = true;
      for (auto& window : native_window_lookup_) {
        if (!window.second->handleCloseRequested())
          result = false;
      }
      return result;
    }

    WindowIOS* findWindow(void* handle) {
      auto it = native_window_lookup_.find((void*)handle);
      return it != native_window_lookup_.end() ? it->second : nullptr;
    }

  private:
    NativeWindowLookup() = default;
    ~NativeWindowLookup() = default;

    std::map<void*, WindowIOS*> native_window_lookup_;
  };

  class InitialMetalLayer {
  public:
    static CAMetalLayer* layer() { return instance().metal_layer_; }

  private:
    static InitialMetalLayer& instance() {
      static InitialMetalLayer instance;
      return instance;
    }

    InitialMetalLayer() {
      metal_layer_ = [CAMetalLayer layer];
      metal_layer_.colorspace = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
    }

    CAMetalLayer* metal_layer_ = nullptr;
  };

  std::string readClipboardText() {
    UIPasteboard* pasteboard = [UIPasteboard generalPasteboard];
    NSString* clipboard_text = [pasteboard string];
    if (clipboard_text != nil)
      return [clipboard_text UTF8String];
    return "";
  }

  void setClipboardText(const std::string& text) {
    UIPasteboard* pasteboard = [UIPasteboard generalPasteboard];
    NSString* ns_text = [NSString stringWithUTF8String:text.c_str()];
    [pasteboard setString:ns_text];
  }

  void setCursorStyle(MouseCursor style) {
    // No-op on iOS - no cursor support
  }

  Point cursorPosition() {
    // Return default position on iOS
    return { 0.0f, 0.0f };
  }

  void setCursorVisible(bool visible) {
    // No-op on iOS - no cursor support
  }

  void setCursorScreenPosition(Point screen_position) {
    // No-op on iOS - no cursor support
  }

  void setCursorPosition(Point window_position) {
    // No-op on iOS - no cursor support
  }

  bool isMobileDevice() {
    return true;
  }

  KeyCode translateKeyCode(int ios_key_code) {
    // iOS keyboard support - basic implementation
    // This may need to be expanded based on actual iOS key codes
    switch (ios_key_code) {
    default: return KeyCode::Unknown;
    }
  }
}

@implementation VisageAppViewDelegate
- (instancetype)initWithWindow:(visage::WindowIOS*)window {
  self = [super init];
  self.visage_window = window;
  self.start_microseconds = visage::time::microseconds();
  return self;
}

- (void)drawWindow {
  long long ms = visage::time::microseconds();
  self.visage_window->drawCallback((ms - self.start_microseconds) / 1000000.0);
}

- (void)mtkView:(MTKView*)view drawableSizeWillChange:(CGSize)size {
  self.visage_window->handleNativeResize(size.width, size.height);
}

- (void)drawInMTKView:(MTKView*)view {
  if (!view.currentDrawable || !view.currentRenderPassDescriptor)
    return;

  view.layer.contentsScale = self.visage_window->dpiScale();
  [self drawWindow];
}
@end

@implementation VisageAppView
- (instancetype)initWithFrame:(CGRect)frame_rect inWindow:(visage::WindowIOS*)window {
  self = [super initWithFrame:frame_rect];
  self.visage_window = window;
  self.device = MTLCreateSystemDefaultDevice();
  self.clearColor = MTLClearColorMake(0.1, 0.1, 0.1, 1.0);
  self.enableSetNeedsDisplay = NO;
  self.framebufferOnly = YES;
  self.preferredFramesPerSecond = 120;
  self.multipleTouchEnabled = YES;
  self.userInteractionEnabled = YES;  // Ensure view can receive touch events

  return self;
}

- (BOOL)canBecomeFirstResponder {
  return YES;
}

- (UIView*)hitTest:(CGPoint)point withEvent:(UIEvent*)event {
  // Ensure this view receives touch events when embedded
  // Point is already in this view's coordinate system
  if (self.userInteractionEnabled && !self.hidden && self.alpha > 0.01) {
    if ([self pointInside:point withEvent:event]) {
      return [super hitTest:point withEvent:event];
    }
  }
  return nil;
}

- (void)layoutSubviews {
  [super layoutSubviews];
  // When view frame changes (e.g., due to parent resizing), update the window size
  if (self.visage_window) {
    CGRect bounds = self.bounds;
    float scale = self.visage_window->dpiScale();
    int width = std::round(bounds.size.width * scale);
    int height = std::round(bounds.size.height * scale);
    self.visage_window->handleNativeResize(width, height);
  }
}

- (visage::Point)touchPosition:(UITouch*)touch {
  CGPoint location = [touch locationInView:self];
  CGFloat view_height = self.bounds.size.height;
  CGFloat scale = self.contentScaleFactor;
  visage::Point pixel_point(location.x * scale, (location.y) * scale);
  return pixel_point;
}

- (int)keyboardModifiers {
  // iOS doesn't have persistent modifier state like macOS
  // This would need to track modifier keys if keyboard support is added
  return 0;
}

- (void)touchesBegan:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
  UITouch* touch = [touches anyObject];
  if (touch == nil)
    return;

  visage::Point point = [self touchPosition:touch];
  // Mark as touch event: kMouseButtonLeft | kMouseButtonTouch
  int button_state = visage::kMouseButtonLeft | visage::kMouseButtonTouch;
  self.visage_window->handleMouseDown(visage::kMouseButtonLeft, point.x, point.y,
                                      button_state, [self keyboardModifiers]);
}

- (void)touchesMoved:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
  UITouch* touch = [touches anyObject];
  if (touch == nil)
    return;

  visage::Point point = [self touchPosition:touch];
  // Mark as touch event: kMouseButtonLeft | kMouseButtonTouch
  int button_state = visage::kMouseButtonLeft | visage::kMouseButtonTouch;
  self.visage_window->handleMouseMove(point.x, point.y, button_state, [self keyboardModifiers]);
}

- (void)touchesEnded:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
  UITouch* touch = [touches anyObject];
  if (touch == nil)
    return;

  visage::Point point = [self touchPosition:touch];
  self.visage_window->handleMouseUp(visage::kMouseButtonLeft, point.x, point.y,
                                    0, [self keyboardModifiers]);
}

- (void)touchesCancelled:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
  UITouch* touch = [touches anyObject];
  if (touch == nil)
    return;

  visage::Point point = [self touchPosition:touch];
  self.visage_window->handleMouseUp(visage::kMouseButtonLeft, point.x, point.y,
                                    0, [self keyboardModifiers]);
}

@end

namespace visage {
  void* WindowIOS::initWindow() const {
    return (__bridge void*)InitialMetalLayer::layer();
  }

  void showMessageBox(std::string title, std::string message) {
    dispatch_async(dispatch_get_main_queue(), ^{
      @autoreleasepool {
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:[NSString stringWithUTF8String:title.c_str()]
                                                                       message:[NSString stringWithUTF8String:message.c_str()]
                                                                preferredStyle:UIAlertControllerStyleAlert];
        UIAlertAction* okAction = [UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil];
        [alert addAction:okAction];
        
        // Get the key window using iOS 13+ scene API
        UIWindow* keyWindow = nil;
        NSSet<UIScene*>* connectedScenes = [UIApplication sharedApplication].connectedScenes;
        for (UIScene* scene in connectedScenes) {
          if ([scene isKindOfClass:[UIWindowScene class]]) {
            UIWindowScene* windowScene = (UIWindowScene*)scene;
            for (UIWindow* window in windowScene.windows) {
              if (window.isKeyWindow) {
                keyWindow = window;
                break;
              }
            }
            if (keyWindow) break;
          }
        }
        
        if (keyWindow && keyWindow.rootViewController) {
          [keyWindow.rootViewController presentViewController:alert animated:YES completion:nil];
        }
      }
    });
  }

  float defaultDpiScale() {
    UIScreen* screen = [UIScreen mainScreen];
    return screen.scale;
  }

  static IBounds computeWindowBoundsWithScale(const Dimension& x, const Dimension& y,
                                              const Dimension& w, const Dimension& h, float& scale) {
    scale = defaultDpiScale();
    UIScreen* screen = [UIScreen mainScreen];
    CGRect screen_bounds = screen.bounds;
    int screen_width = screen_bounds.size.width * scale;
    int screen_height = screen_bounds.size.height * scale;
    int x_pos = x.computeInt(scale, screen_width, screen_height, 0);
    int y_pos = y.computeInt(scale, screen_width, screen_height, 0);
    int width = w.computeInt(scale, screen_width, screen_height, 0);
    int height = h.computeInt(scale, screen_width, screen_height, 0);

    int default_x = (screen_width - width) / 2;
    int default_y = (screen_height - height) / 2;
    x_pos = x.computeInt(scale, screen_width, screen_height, default_x);
    y_pos = y.computeInt(scale, screen_width, screen_height, default_y);

    return { x_pos, screen_height - y_pos - height, width, height };
  }

  IBounds computeWindowBounds(const Dimension& x, const Dimension& y, const Dimension& w,
                              const Dimension& h) {
    float scale = 1.0f;
    return computeWindowBoundsWithScale(x, y, w, h, scale);
  }

  std::unique_ptr<Window> createWindow(const Dimension& x, const Dimension& y, const Dimension& width,
                                       const Dimension& height, Window::Decoration decoration) {
    float scale = 1.0f;
    IBounds bounds = computeWindowBoundsWithScale(x, y, width, height, scale);
    return std::make_unique<WindowIOS>(bounds.x(), bounds.y(), bounds.width(), bounds.height(),
                                       scale, decoration);
  }

  void* headlessWindowHandle() {
    return (__bridge void*)InitialMetalLayer::layer();
  }

  void closeApplication() {
    NativeWindowLookup::instance().closeAll();
  }

  std::unique_ptr<Window> createPluginWindow(const Dimension& width, const Dimension& height,
                                             void* parent_handle) {
    float scale = defaultDpiScale();
    IBounds bounds = computeWindowBoundsWithScale({}, {}, width, height, scale);
    return std::make_unique<WindowIOS>(bounds.width(), bounds.height(), scale, parent_handle);
  }

  WindowIOS::WindowIOS(int x, int y, int width, int height, float scale, Decoration decoration) :
      Window(width, height), decoration_(decoration) {
    setDpiScale(scale);
    last_content_rect_ = CGRectMake(x / scale, y / scale, width / scale, height / scale);
    CGRect rect = last_content_rect_;

    rect.origin.x = 0;
    rect.origin.y = 0;
    view_ = [[VisageAppView alloc] initWithFrame:rect inWindow:this];
    view_delegate_ = [[VisageAppViewDelegate alloc] initWithWindow:this];
    view_.delegate = view_delegate_;
    view_.allow_quit = true;
    
    // Set view's contentScaleFactor to match dpiScale for proper coordinate conversion
    view_.contentScaleFactor = scale;

    createWindow();
    NativeWindowLookup::instance().addWindow(this);
  }

  WindowIOS::WindowIOS(int width, int height, float scale, void* parent_handle) :
      Window(width, height) {
    parent_view_ = (__bridge UIView*)parent_handle;
    
    float screen_scale = [UIScreen mainScreen].scale;
    setDpiScale(screen_scale);
    
    // Use parent view's bounds for embedded view to ensure proper touch handling
    CGRect parent_bounds = parent_view_.bounds;
    CGRect view_frame = CGRectMake(0.0f, 0.0f, parent_bounds.size.width, parent_bounds.size.height);

    view_ = [[VisageAppView alloc] initWithFrame:view_frame inWindow:this];
    view_delegate_ = [[VisageAppViewDelegate alloc] initWithWindow:this];
    view_.delegate = view_delegate_;
    view_.allow_quit = false;
    
    // Set view's contentScaleFactor to match dpiScale for proper coordinate conversion
    view_.contentScaleFactor = screen_scale;
    
    // Set up autoresizing for embedded view to fill parent
    view_.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    
    // Ensure view can receive touches and is on top
    view_.userInteractionEnabled = YES;
    [parent_view_ addSubview:view_];
    [parent_view_ bringSubviewToFront:view_];

    // Initialize window size - convert view frame from points to pixels
    int client_width = std::round(view_frame.size.width * dpiScale());
    int client_height = std::round(view_frame.size.height * dpiScale());
    handleResized(client_width, client_height);

    NativeWindowLookup::instance().addWindow(this);
  }

  WindowIOS::~WindowIOS() {
    NativeWindowLookup::instance().removeWindow(this);
    hide();
    view_.visage_window = nullptr;

    if (parent_view_)
      [view_ removeFromSuperview];
  }

  void WindowIOS::createWindow() {
    // On iOS, standalone windows use UIWindow
    // This should only be called when parent_view_ is nullptr (standalone window)
    if (parent_view_ != nullptr)
      return;

    if (decoration_ == Decoration::Popup) {
      // Popup windows on iOS would use a UIWindow with specific configuration
      window_handle_ = [[UIWindow alloc] initWithFrame:last_content_rect_];
      window_handle_.windowLevel = UIWindowLevelStatusBar;
    } else {
      window_handle_ = [[UIWindow alloc] initWithFrame:last_content_rect_];
    }

    UIViewController* viewController = [[UIViewController alloc] init];
    viewController.view = view_;
    window_handle_.rootViewController = viewController;

    setDpiScale([UIScreen mainScreen].scale);
    int client_width = std::round(last_content_rect_.size.width * dpiScale());
    int client_height = std::round(last_content_rect_.size.height * dpiScale());
    handleResized(client_width, client_height);
  }

  void WindowIOS::closeWindow() {
    NativeWindowLookup::instance().removeWindow(this);
    hide();
    window_handle_ = nullptr;
  }

  void WindowIOS::setParentView(UIView* view) {
    if (parent_view_ == nullptr)
      return;

    // Update parent view reference if needed
    parent_view_ = view;
    resetBackingScale();
  }

  void WindowIOS::resetBackingScale() {
    if (parent_view_ != nullptr) {
      setDpiScale([UIScreen mainScreen].scale);
    } else if (window_handle_) {
      setDpiScale([UIScreen mainScreen].scale);
    }
  }

  void WindowIOS::windowContentsResized(int width, int height) {
    float w = width / dpiScale();
    float h = height / dpiScale();

    if (parent_view_ != nullptr) {
      // For embedded views, match parent's bounds to ensure proper touch handling
      CGRect parent_bounds = parent_view_.bounds;
      view_.frame = CGRectMake(0, 0, parent_bounds.size.width, parent_bounds.size.height);
    } else {
      view_.frame = CGRectMake(0, 0, w, h);
      if (window_handle_) {
        window_handle_.frame = CGRectMake(last_content_rect_.origin.x, last_content_rect_.origin.y, w, h);
      }
    }
  }

  void WindowIOS::show() {
    if (parent_view_ == nullptr) {
      if (window_handle_ == nullptr)
        createWindow();

      [window_handle_ makeKeyAndVisible];
    } else {
      // Ensure embedded view matches parent bounds and can receive touches
      CGRect parent_bounds = parent_view_.bounds;
      view_.frame = CGRectMake(0, 0, parent_bounds.size.width, parent_bounds.size.height);
      view_.hidden = NO;
      view_.userInteractionEnabled = YES;
      [parent_view_ bringSubviewToFront:view_];
    }
    handleWindowShown();
  }

  void WindowIOS::showMaximized() {
    if (window_handle_ == nullptr)
      createWindow();

    UIScreen* screen = [UIScreen mainScreen];
    CGRect screen_bounds = screen.bounds;
    window_handle_.frame = screen_bounds;
    view_.frame = screen_bounds;

    [window_handle_ makeKeyAndVisible];
    handleWindowShown();
  }

  void WindowIOS::hide() {
    if (window_handle_ && parent_view_ == nullptr) {
      window_handle_.hidden = YES;
      handleWindowHidden();
    } else if (parent_view_) {
      view_.hidden = YES;
      handleWindowHidden();
    }
  }

  void WindowIOS::close() {
    if (window_handle_) {
      window_handle_.hidden = YES;
      window_handle_ = nullptr;
    }
    if (parent_view_) {
      [view_ removeFromSuperview];
    }
  }

  bool WindowIOS::isShowing() const {
    if (parent_view_ != nullptr) {
      return !view_.hidden && view_.superview != nil;
    }
    return window_handle_ && !window_handle_.hidden;
  }

  void WindowIOS::setWindowTitle(const std::string& title) {
    // iOS doesn't have window titles in the same way
    // This could set a navigation bar title if using UINavigationController
  }

  IPoint WindowIOS::maxWindowDimensions() const {
    UIScreen* screen = [UIScreen mainScreen];
    CGRect screen_bounds = screen.bounds;
    int display_width = dpiScale() * screen_bounds.size.width;
    int display_height = dpiScale() * screen_bounds.size.height;
    return { display_width, display_height };
  }

  void WindowIOS::setAlwaysOnTop(bool on_top) {
    if (window_handle_) {
      if (on_top)
        window_handle_.windowLevel = UIWindowLevelAlert;
      else
        window_handle_.windowLevel = UIWindowLevelNormal;
    }
  }

  void WindowIOS::handleNativeResize(int width, int height) {
    handleResized(width, height);
  }

  void WindowIOS::runEventLoop() {
    // iOS doesn't run its own event loop - events are handled by UIKit
    // This can be a no-op or minimal implementation
  }
}

#endif
