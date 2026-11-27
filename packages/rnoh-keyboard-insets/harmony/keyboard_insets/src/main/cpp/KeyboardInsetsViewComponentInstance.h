#pragma once

#include "RNOH/ArkTSMessageHub.h"
#include "RNOH/CppComponentInstance.h"
#include "RNOH/VSyncListener.h"
#include "RNOH/arkui/CustomNode.h"
#include "RNOH/generated/components/BaseKeyboardInsetsViewComponentInstance.h"
#include <arkui/native_animate.h>
#include <string>

namespace facebook::react {
class KeyboardInsetsViewProps;
}

namespace rnoh {

class KeyboardInsetsViewComponentInstance final
    : public BaseKeyboardInsetsViewComponentInstance,
      public ArkTSMessageHub::Observer {
 public:
  KeyboardInsetsViewComponentInstance(Context context);
  ~KeyboardInsetsViewComponentInstance() override;

  void onPropsChanged(SharedConcreteProps const& props) override;
  void onLayoutChanged(
      facebook::react::LayoutMetrics const& layoutMetrics) override;

  void onChildInserted(ComponentInstance::Shared const& childComponentInstance,
                       std::size_t index) override;
  void onChildRemoved(
      ComponentInstance::Shared const& childComponentInstance) override;
  CustomNode& getLocalRootArkUINode() override;

  void onMessageReceived(ArkTSMessage const& message) override;

 private:
  void updateAutoTranslation(
      facebook::react::KeyboardInsetsViewProps const& props,
      float containerHeight);
  bool computeShouldEmitEvents(
      facebook::react::KeyboardInsetsViewProps const& props,
      bool shown,
      bool transitioning);
  bool startNativeAnimation(
      float targetPosition,
      int32_t durationMs,
      std::string const& curveName,
      float x1,
      float y1,
      float x2,
      float y2,
      int64_t diagnosticSequence);
  void cancelNativeAnimation();
  void requestProbeFrame(uint64_t generation, float begin, float target, int64_t startNs);
  void applyNativePosition(float position);
  void emitNativePosition(float position);
  void emitNativeStatus(float height, bool shown, bool transitioning);
  static void onNativeAnimatorFrame(ArkUI_AnimatorOnFrameEvent* event);
  static void onNativeAnimatorFinish(ArkUI_AnimatorEvent* event);

  CustomNode m_customNode;
  float m_lastPosition = 0;
  float m_lastHeight = 0;
  float m_windowHeight = 0;
  bool m_lastShown = false;
  bool m_lastTransitioning = false;
  bool m_systemAvoidsKeyboard = true;
  bool m_hasKeyboardState = false;
  bool m_keyboardRelevant = false;
  float m_lastAutoTranslation = 0;
  float m_cachedFocusedBottom = 0;
  float m_lastAutoFocusedBottom = 0;
  bool m_hasCachedFocusedBottom = false;
  bool m_lastAutoFocusedNow = false;
  bool m_lastAutoUsedCachedFocus = false;
  ArkUI_NativeAnimateAPI_1* m_nativeAnimateApi = nullptr;
  ArkUI_AnimatorHandle m_nativeAnimator = nullptr;
  ArkUI_CurveHandle m_nativeCurve = nullptr;
  float m_nativeTargetPosition = 0;
  bool m_nativeAnimatorActive = false;
  bool m_destroying = false;
  int64_t m_nativeDiagnosticSequence = 0;
  uint32_t m_nativeFrameCount = 0;
  std::shared_ptr<VSyncListener> m_probeVsync;
  uint64_t m_probeGeneration = 0;
};

} // namespace rnoh
