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

#pragma once

#if VISAGE_IOS
#include "windowing.h"

#include <UIKit/UIKit.h>
#include <MetalKit/MetalKit.h>

namespace visage {
  class WindowIOS;
}

@interface VisageAppViewDelegate : NSObject <MTKViewDelegate>
@property(nonatomic) visage::WindowIOS* visage_window;
@property long long start_microseconds;
@end

@interface VisageAppView : MTKView
@property(nonatomic) visage::WindowIOS* visage_window;
@property bool allow_quit;
@end

namespace visage {
  class WindowIOS : public Window {
  public:
    WindowIOS(int x, int y, int width, int height, float scale, Decoration decoration);
    WindowIOS(int width, int height, float scale, void* parent_handle);

    ~WindowIOS() override;

    void createWindow();
    void closeWindow();
    void setParentView(UIView* view);
    void resetBackingScale();

    void* nativeHandle() const override { return (__bridge void*)view_; }
    void* initWindow() const override;

    void runEventLoop() override;
    void windowContentsResized(int width, int height) override;
    void show() override;
    void showMaximized() override;
    void hide() final;
    void close() final;
    bool isShowing() const override;

    void setWindowTitle(const std::string& title) override;
    IPoint maxWindowDimensions() const override;
    void setAlwaysOnTop(bool on_top) override;

    void handleNativeResize(int width, int height);
    bool isPopup() const { return decoration_ == Decoration::Popup; }

  private:
    UIWindow* window_handle_ = nullptr;
    UIView* parent_view_ = nullptr;
    VisageAppView* view_ = nullptr;
    VisageAppViewDelegate* view_delegate_ = nullptr;
    CGRect last_content_rect_ {};
    Decoration decoration_ = Decoration::Native;
  };
}

#endif
