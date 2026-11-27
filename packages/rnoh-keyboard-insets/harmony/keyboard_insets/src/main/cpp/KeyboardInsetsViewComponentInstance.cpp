#include "KeyboardInsetsViewComponentInstance.h"

#include <algorithm>
#include <arkui/native_interface.h>
#include <cmath>
#include <hilog/log.h>
#include <optional>
#include <time.h>
#include <utility>

#include "RNOHCorePackage/ComponentInstances/ScrollViewComponentInstance.h"
#include "react/renderer/components/_rnoh_react_native_keyboard_insets/Props.h"

namespace rnoh {
namespace {

struct RootRelativeGeometry {
  float topInRoot = 0.0f;
  float rootHeight = 0.0f;
};

std::optional<float> findFocusedBottom(
    ComponentInstance::Shared const& parent,
    float parentTop) {
  auto scrollView =
      std::dynamic_pointer_cast<ScrollViewComponentInstance>(parent);
  const float scrollOffsetY =
      scrollView == nullptr ? 0.0f : scrollView->getCurrentOffset().y;

  for (auto const& child : parent->getChildren()) {
    if (child->getComponentName() == "KeyboardInsetsView") {
      continue;
    }
    const auto frame = child->getLayoutMetrics().frame;
    const float childTop = parentTop + frame.origin.y - scrollOffsetY;
    bool focused = false;
    try {
      focused = child->getLocalRootArkUINode().isFocused();
    } catch (ComponentInstance::NoArkUINodeError const&) {
    }
    if (focused) {
      return childTop + frame.size.height;
    }
    if (auto focusedBottom = findFocusedBottom(child, childTop)) {
      return focusedBottom;
    }
  }
  return std::nullopt;
}

bool hasFocusedDescendantAny(ComponentInstance::Shared const& parent) {
  for (auto const& child : parent->getChildren()) {
    bool focused = false;
    try {
      focused = child->getLocalRootArkUINode().isFocused();
    } catch (ComponentInstance::NoArkUINodeError const&) {
    }
    if (focused || hasFocusedDescendantAny(child)) {
      return true;
    }
  }
  return false;
}

bool hasNestedKeyboardInsetsWithFocus(ComponentInstance::Shared const& parent) {
  for (auto const& child : parent->getChildren()) {
    if (child->getComponentName() == "KeyboardInsetsView") {
      if (hasFocusedDescendantAny(child)) {
        return true;
      }
      continue;
    }
    if (hasNestedKeyboardInsetsWithFocus(child)) {
      return true;
    }
  }
  return false;
}

RootRelativeGeometry computeRootRelativeGeometry(
    ComponentInstance::Shared const& self,
    float fallbackContainerHeight) {
  float topInRoot = 0.0f;
  auto current = self;
  auto root = self;

  while (auto parent = current->getParent().lock()) {
    const auto frame = current->getLayoutMetrics().frame;
    float parentScrollOffsetY = 0.0f;
    if (auto scrollView =
            std::dynamic_pointer_cast<ScrollViewComponentInstance>(parent)) {
      parentScrollOffsetY = scrollView->getCurrentOffset().y;
    }
    topInRoot += frame.origin.y - parentScrollOffsetY;
    current = parent;
    root = parent;
  }

  float rootHeight = root->getLayoutMetrics().frame.size.height;
  if (rootHeight <= 0.0f) {
    rootHeight = fallbackContainerHeight;
  }
  return {.topInRoot = topInRoot, .rootHeight = rootHeight};
}

ArkUI_NativeAnimateAPI_1* getNativeAnimateApi() {
  static ArkUI_NativeAnimateAPI_1* api = nullptr;
  if (api == nullptr) {
    OH_ArkUI_GetModuleInterface(
        ARKUI_NATIVE_ANIMATE, ArkUI_NativeAnimateAPI_1, api);
  }
  return api;
}

} // namespace

KeyboardInsetsViewComponentInstance::KeyboardInsetsViewComponentInstance(
    Context context)
    : BaseKeyboardInsetsViewComponentInstance(std::move(context)),
      ArkTSMessageHub::Observer(m_deps->arkTSMessageHub),
      m_customNode(m_arkUINodeCtx) {}

KeyboardInsetsViewComponentInstance::~KeyboardInsetsViewComponentInstance() {
  m_destroying = true;
  cancelNativeAnimation();
}

void KeyboardInsetsViewComponentInstance::onPropsChanged(
    SharedConcreteProps const& concreteProps) {
  BaseKeyboardInsetsViewComponentInstance::onPropsChanged(concreteProps);
  if (!m_hasKeyboardState) {
    return;
  }
  auto props = std::static_pointer_cast<
      const facebook::react::KeyboardInsetsViewProps>(concreteProps);
  updateAutoTranslation(*props, getLayoutMetrics().frame.size.height);
}

void KeyboardInsetsViewComponentInstance::onLayoutChanged(
    facebook::react::LayoutMetrics const& layoutMetrics) {
  BaseKeyboardInsetsViewComponentInstance::onLayoutChanged(layoutMetrics);
  if (!m_hasKeyboardState) {
    return;
  }
  auto props = std::dynamic_pointer_cast<
      const facebook::react::KeyboardInsetsViewProps>(getProps());
  if (props != nullptr) {
    updateAutoTranslation(*props, layoutMetrics.frame.size.height);
  }
}

void KeyboardInsetsViewComponentInstance::updateAutoTranslation(
    facebook::react::KeyboardInsetsViewProps const& props,
    float containerHeight) {
  if (!m_lastShown && !m_lastTransitioning && m_lastPosition <= 0) {
    m_hasCachedFocusedBottom = false;
  }
  m_lastAutoFocusedNow = false;
  m_lastAutoUsedCachedFocus = false;

  if (props.mode != facebook::react::KeyboardInsetsViewMode::Auto ||
      m_systemAvoidsKeyboard || m_lastPosition <= 0) {
    m_customNode.setTranslate(0, 0);
    m_lastAutoTranslation = 0;
    m_lastAutoFocusedBottom = 0;
    return;
  }

  auto focusedBottom = findFocusedBottom(shared_from_this(), 0);
  if (focusedBottom.has_value()) {
    m_cachedFocusedBottom = *focusedBottom;
    m_hasCachedFocusedBottom = true;
    m_lastAutoFocusedNow = true;
  } else if (m_hasCachedFocusedBottom) {
    focusedBottom = m_cachedFocusedBottom;
    m_lastAutoUsedCachedFocus = true;
  }
  if (!focusedBottom.has_value()) {
    m_customNode.setTranslate(0, 0);
    m_lastAutoTranslation = 0;
    m_lastAutoFocusedBottom = 0;
    return;
  }

  m_lastAutoFocusedBottom = *focusedBottom;
  const auto geometry =
      computeRootRelativeGeometry(shared_from_this(), containerHeight);
  float referenceHeight = geometry.rootHeight;
  if (m_windowHeight > 0.0f && referenceHeight > 0.0f) {
    referenceHeight = std::min(referenceHeight, m_windowHeight);
  } else if (referenceHeight <= 0.0f) {
    referenceHeight = containerHeight;
  }

  const float focusedBottomInRoot = geometry.topInRoot + *focusedBottom;
  const float keyboardTop = referenceHeight - m_lastPosition;
  const float overlap = focusedBottomInRoot + props.extraHeight - keyboardTop;
  m_lastAutoTranslation = -std::max(overlap, 0.0f);
  m_customNode.setTranslate(0, m_lastAutoTranslation);
}

bool KeyboardInsetsViewComponentInstance::computeShouldEmitEvents(
    facebook::react::KeyboardInsetsViewProps const& props,
    bool shown,
    bool transitioning) {
  auto self = shared_from_this();
  const bool hasFocusedDescendant = findFocusedBottom(self, 0).has_value();

  if (props.mode == facebook::react::KeyboardInsetsViewMode::Manual) {
    // A manual KeyboardInsetsView emits unless a closer nested KeyboardInsetsView
    // owns the currently focused input.
    const bool nestedHandlesFocus = hasNestedKeyboardInsetsWithFocus(self);
    if (!nestedHandlesFocus && (shown || transitioning)) {
      m_keyboardRelevant = true;
    }
    const bool shouldEmit =
        !nestedHandlesFocus && (hasFocusedDescendant || m_keyboardRelevant || shown || transitioning);
    if (!shown && !transitioning) {
      m_keyboardRelevant = false;
    }
    return shouldEmit;
  }

  if (hasFocusedDescendant && shown) {
    m_keyboardRelevant = true;
  }
  const bool shouldEmit = hasFocusedDescendant || m_keyboardRelevant;
  if (!shown && !transitioning) {
    m_keyboardRelevant = false;
  }
  return shouldEmit;
}

bool KeyboardInsetsViewComponentInstance::startNativeAnimation(
    float targetPosition,
    int32_t durationMs,
    std::string const& curveName,
    float x1,
    float y1,
    float x2,
    float y2,
    int64_t diagnosticSequence) {
  cancelNativeAnimation();

  m_nativeAnimateApi = getNativeAnimateApi();
  auto uiContext = m_arkUINodeCtx->nodeApi->getUIContext();
  if (m_nativeAnimateApi == nullptr ||
      m_nativeAnimateApi->createAnimator == nullptr ||
      m_nativeAnimateApi->disposeAnimator == nullptr ||
      uiContext == nullptr) {
    return false;
  }

  ArkUI_CurveHandle curve = nullptr;
  int32_t effectiveDurationMs = durationMs;
  if (curveName == "cubicBezier") {
    if (effectiveDurationMs <= 0) {
      return false;
    }
    curve = OH_ArkUI_Curve_CreateCubicBezierCurve(x1, y1, x2, y2);
  } else if (curveName == "interpolatingSpring") {
    // ArkUI C-API AnimatorOption requires a bounded-duration curve and rejects
    // OH_ArkUI_Curve_CreateInterpolatingSpring on API 26; use SpringCurve with
    // the same physical parameters and a bounded duration (falling back to
    // cubicBezier if SetCurve still rejects it).
    if (effectiveDurationMs <= 0) {
      effectiveDurationMs = 500;
    }
    curve = OH_ArkUI_Curve_CreateSpringCurve(x1, y1, x2, y2);
  } else if (curveName == "linear") {
    if (effectiveDurationMs <= 0) {
      return false;
    }
    curve = OH_ArkUI_Curve_CreateCurveByType(ARKUI_CURVE_LINEAR);
  } else {
    return false;
  }

  if (curve == nullptr) {
    return false;
  }

  ArkUI_AnimatorOption* option = OH_ArkUI_AnimatorOption_Create(0);
  if (option == nullptr) {
    OH_ArkUI_Curve_DisposeCurve(curve);
    return false;
  }

  if (OH_ArkUI_AnimatorOption_SetCurve(option, curve) != 0) {
    OH_ArkUI_Curve_DisposeCurve(curve);
    curve = OH_ArkUI_Curve_CreateCubicBezierCurve(0.2f, 0.0f, 0.0f, 1.0f);
    if (curve == nullptr || OH_ArkUI_AnimatorOption_SetCurve(option, curve) != 0) {
      OH_ArkUI_AnimatorOption_Dispose(option);
      if (curve != nullptr) {
        OH_ArkUI_Curve_DisposeCurve(curve);
      }
      return false;
    }
  }

  bool optionConfigured =
      OH_ArkUI_AnimatorOption_SetDuration(option, effectiveDurationMs) == 0 &&
      OH_ArkUI_AnimatorOption_SetIterations(option, 1) == 0 &&
      OH_ArkUI_AnimatorOption_SetBegin(option, m_lastPosition) == 0 &&
      OH_ArkUI_AnimatorOption_SetEnd(option, targetPosition) == 0 &&
      OH_ArkUI_AnimatorOption_RegisterOnFrameCallback(
          option, this, &KeyboardInsetsViewComponentInstance::onNativeAnimatorFrame) == 0 &&
      OH_ArkUI_AnimatorOption_RegisterOnFinishCallback(
          option, this, &KeyboardInsetsViewComponentInstance::onNativeAnimatorFinish) == 0;
  if (!optionConfigured) {
    OH_ArkUI_AnimatorOption_Dispose(option);
    OH_ArkUI_Curve_DisposeCurve(curve);
    return false;
  }

  auto animator = m_nativeAnimateApi->createAnimator(uiContext, option);
  OH_ArkUI_AnimatorOption_Dispose(option);
  if (animator == nullptr) {
    OH_ArkUI_Curve_DisposeCurve(curve);
    return false;
  }

  m_nativeAnimator = animator;
  m_nativeCurve = curve;
  m_nativeTargetPosition = targetPosition;
  m_nativeDiagnosticSequence = diagnosticSequence;
  m_nativeFrameCount = 0;
  m_nativeAnimatorActive = true;

  if (diagnosticSequence > 0) {
    timespec now{};
    clock_gettime(CLOCK_MONOTONIC, &now);
    const auto timeNs = static_cast<long long>(now.tv_sec) * 1000000000LL + now.tv_nsec;
    OH_LOG_Print(LOG_APP, LOG_INFO, 0, "RnohKeyboardProbe",
        "stage=cppNativeStart seq=%{public}lld timeNs=%{public}lld tag=%{public}d beginDp=%{public}f targetDp=%{public}f durationMs=%{public}d curve=%{public}s",
        static_cast<long long>(diagnosticSequence), timeNs,
        static_cast<int>(getTag()), m_lastPosition, targetPosition,
        effectiveDurationMs, curveName.c_str());
  }

  if (OH_ArkUI_Animator_Play(m_nativeAnimator) != 0) {
    cancelNativeAnimation();
    return false;
  }
  return true;
}

void KeyboardInsetsViewComponentInstance::cancelNativeAnimation() {
  ++m_probeGeneration;
  m_nativeAnimatorActive = false;
  auto animator = m_nativeAnimator;
  m_nativeAnimator = nullptr;
  if (animator != nullptr) {
    if (m_nativeAnimateApi != nullptr) {
      OH_ArkUI_Animator_Cancel(animator);
      m_nativeAnimateApi->disposeAnimator(animator);
    }
  }
  auto curve = m_nativeCurve;
  m_nativeCurve = nullptr;
  if (curve != nullptr) {
    OH_ArkUI_Curve_DisposeCurve(curve);
  }
}

void KeyboardInsetsViewComponentInstance::requestProbeFrame(
    uint64_t generation, float begin, float target, int64_t startNs) {
  auto weakSelf = std::weak_ptr<KeyboardInsetsViewComponentInstance>(
      std::static_pointer_cast<KeyboardInsetsViewComponentInstance>(shared_from_this()));
  m_probeVsync->requestFrame([weakSelf, generation, begin, target, startNs](long long timestamp) {
    auto self = weakSelf.lock();
    if (!self) return;
    auto task = [weakSelf, generation, begin, target, startNs, timestamp] {
      auto self = weakSelf.lock();
      if (!self || self->m_probeGeneration != generation) return;
      const int64_t firstFrame = startNs == 0 ? timestamp : startNs;
      const auto progress = std::clamp((timestamp - firstFrame) / 150000000.0, 0.0, 1.0);
      self->applyNativePosition(begin + (target - begin) * progress);
      if (progress < 1.0) {
        self->requestProbeFrame(generation, begin, target, firstFrame);
      } else {
        OH_LOG_Print(LOG_APP, LOG_INFO, 0, "RnohKeyboardProbe",
            "stage=cppKbcFinish timeNs=%{public}lld targetDp=%{public}f", timestamp, target);
      }
    };
    auto executor = self->m_deps->taskExecutor;
    if (executor->isOnTaskThread(TaskThread::MAIN)) {
      task();
    } else {
      executor->runTask(TaskThread::MAIN, std::move(task));
    }
  });
}

void KeyboardInsetsViewComponentInstance::applyNativePosition(float position) {
  if (m_destroying || !std::isfinite(position)) {
    return;
  }
  const float nextPosition = std::max(position, 0.0f);
  const bool positionChanged = !m_hasKeyboardState || nextPosition != m_lastPosition;
  m_lastPosition = nextPosition;
  m_hasKeyboardState = true;

  auto props = std::dynamic_pointer_cast<
      const facebook::react::KeyboardInsetsViewProps>(getProps());
  if (props != nullptr) {
    updateAutoTranslation(*props, getLayoutMetrics().frame.size.height);
  }
  if (positionChanged) {
    emitNativePosition(nextPosition);
  }
}

void KeyboardInsetsViewComponentInstance::emitNativePosition(float position) {
  if (!m_keyboardRelevant) {
    return;
  }
  auto eventEmitter = getEventEmitter();
  if (eventEmitter != nullptr) {
    eventEmitter->onPositionChanged({.position = position});
  }
}

void KeyboardInsetsViewComponentInstance::emitNativeStatus(
    float height,
    bool shown,
    bool transitioning) {
  if (!m_keyboardRelevant) {
    return;
  }
  auto eventEmitter = getEventEmitter();
  if (eventEmitter != nullptr) {
    eventEmitter->onStatusChanged({
        .height = height,
        .shown = shown,
        .transitioning = transitioning,
    });
  }
}

void KeyboardInsetsViewComponentInstance::onNativeAnimatorFrame(
    ArkUI_AnimatorOnFrameEvent* event) {
  auto* instance = static_cast<KeyboardInsetsViewComponentInstance*>(
      OH_ArkUI_AnimatorOnFrameEvent_GetUserData(event));
  if (instance == nullptr || !instance->m_nativeAnimatorActive ||
      instance->m_destroying) {
    return;
  }
  ++instance->m_nativeFrameCount;
  instance->applyNativePosition(OH_ArkUI_AnimatorOnFrameEvent_GetValue(event));
}

void KeyboardInsetsViewComponentInstance::onNativeAnimatorFinish(
    ArkUI_AnimatorEvent* event) {
  auto* instance = static_cast<KeyboardInsetsViewComponentInstance*>(
      OH_ArkUI_AnimatorEvent_GetUserData(event));
  if (instance == nullptr || !instance->m_nativeAnimatorActive ||
      instance->m_destroying) {
    return;
  }
  instance->m_nativeAnimatorActive = false;
  const bool wasTransitioning = instance->m_lastTransitioning;
  instance->m_lastTransitioning = false;
  instance->applyNativePosition(instance->m_nativeTargetPosition);

  if (wasTransitioning) {
    instance->emitNativeStatus(
        instance->m_lastHeight,
        instance->m_lastShown,
        false);
  }
  if (!instance->m_lastShown) {
    instance->m_keyboardRelevant = false;
    instance->m_hasCachedFocusedBottom = false;
  }

  if (instance->m_nativeDiagnosticSequence > 0) {
    timespec now{};
    clock_gettime(CLOCK_MONOTONIC, &now);
    const auto timeNs = static_cast<long long>(now.tv_sec) * 1000000000LL + now.tv_nsec;
    OH_LOG_Print(LOG_APP, LOG_INFO, 0, "RnohKeyboardProbe",
        "stage=cppNativeFinish seq=%{public}lld timeNs=%{public}lld tag=%{public}d frames=%{public}u positionDp=%{public}f",
        static_cast<long long>(instance->m_nativeDiagnosticSequence), timeNs,
        static_cast<int>(instance->getTag()), instance->m_nativeFrameCount,
        instance->m_lastPosition);
  }
}

void KeyboardInsetsViewComponentInstance::onMessageReceived(
    ArkTSMessage const& message) {
  if (message.name != "KeyboardInsets::KeyboardChanged" ||
      !message.payload.isObject() ||
      !message.payload.count("position") ||
      !message.payload.count("height") ||
      !message.payload.count("shown") ||
      !message.payload.count("transitioning") ||
      !message.payload.count("systemAvoidsKeyboard") ||
      !message.payload["position"].isNumber() ||
      !message.payload["height"].isNumber() ||
      !message.payload["shown"].isBool() ||
      !message.payload["transitioning"].isBool() ||
      !message.payload["systemAvoidsKeyboard"].isBool()) {
    return;
  }

  auto props = std::dynamic_pointer_cast<const facebook::react::KeyboardInsetsViewProps>(
      getProps());
  if (props == nullptr) {
    return;
  }

  if (message.payload.count("windowHeight") &&
      message.payload["windowHeight"].isNumber()) {
    const float nextWindowHeight =
        static_cast<float>(message.payload["windowHeight"].asDouble());
    if (std::isfinite(nextWindowHeight) && nextWindowHeight > 0.0f) {
      m_windowHeight = nextWindowHeight;
    }
  }

  const float position = static_cast<float>(message.payload["position"].asDouble());
  const auto sequence = message.payload.getDefault("diagnosticSequence", 0).asInt();
  if (sequence > 0) {
    timespec now{};
    clock_gettime(CLOCK_MONOTONIC, &now);
    const auto timeNs = static_cast<long long>(now.tv_sec) * 1000000000LL + now.tv_nsec;
    OH_LOG_Print(LOG_APP, LOG_INFO, 0, "RnohKeyboardProbe",
        "stage=cppReceive seq=%{public}lld timeNs=%{public}lld tag=%{public}d positionDp=%{public}f",
        static_cast<long long>(sequence), timeNs, static_cast<int>(getTag()), position);
  }
  const float height = static_cast<float>(message.payload["height"].asDouble());
  const bool shown = message.payload["shown"].asBool();
  const bool transitioning = message.payload["transitioning"].asBool();
  const bool systemAvoidsKeyboard =
      message.payload["systemAvoidsKeyboard"].asBool();

  const bool requestsNativeAnimation =
      message.payload.count("nativeAnimation") &&
      message.payload["nativeAnimation"].isBool() &&
      message.payload["nativeAnimation"].asBool() &&
      message.payload.count("nativeTargetPosition") &&
      message.payload["nativeTargetPosition"].isNumber() &&
      message.payload.count("nativeDurationMs") &&
      message.payload["nativeDurationMs"].isNumber() &&
      message.payload.count("nativeCurve") &&
      message.payload["nativeCurve"].isString();

  if (requestsNativeAnimation) {
    const bool statusChanged = !m_hasKeyboardState || height != m_lastHeight ||
        shown != m_lastShown || transitioning != m_lastTransitioning;
    m_lastHeight = height;
    m_lastShown = shown;
    m_lastTransitioning = transitioning;
    m_systemAvoidsKeyboard = systemAvoidsKeyboard;
    m_hasKeyboardState = true;

    const bool shouldEmitKeyboardEvents =
        computeShouldEmitEvents(*props, shown, transitioning);
    auto eventEmitter = getEventEmitter();
    if (shouldEmitKeyboardEvents && statusChanged && eventEmitter != nullptr) {
      eventEmitter->onStatusChanged({
          .height = height,
          .shown = shown,
          .transitioning = transitioning,
      });
    }

    const std::string curveName = message.payload["nativeCurve"].asString();
    if (curveName == "vsyncLinear") {
      cancelNativeAnimation();
      if (!m_probeVsync) {
        m_probeVsync = std::make_shared<VSyncListener>("KeyboardInsetsKbcProbe");
      }
      const float target = static_cast<float>(
          message.payload["nativeTargetPosition"].asDouble());
      OH_LOG_Print(LOG_APP, LOG_INFO, 0, "RnohKeyboardProbe",
          "stage=cppKbcStart seq=%{public}lld fromDp=%{public}f targetDp=%{public}f",
          static_cast<long long>(sequence), m_lastPosition, target);
      requestProbeFrame(m_probeGeneration, m_lastPosition, target, 0);
      return;
    }

    const auto readCurveParameter = [&message](char const* key, double fallback) {
      return message.payload.count(key) && message.payload[key].isNumber()
          ? static_cast<float>(message.payload[key].asDouble())
          : static_cast<float>(fallback);
    };
    const float targetPosition = static_cast<float>(
        message.payload["nativeTargetPosition"].asDouble());
    const bool started = startNativeAnimation(
        targetPosition,
        static_cast<int32_t>(message.payload["nativeDurationMs"].asDouble()),
        curveName,
        readCurveParameter("nativeX1", 0),
        readCurveParameter("nativeY1", 0),
        readCurveParameter("nativeX2", 1),
        readCurveParameter("nativeY2", 1),
        sequence);
    if (!started) {
      if (sequence > 0) {
        OH_LOG_Print(LOG_APP, LOG_ERROR, 0, "RnohKeyboardProbe",
            "stage=cppNativeStartFailed seq=%{public}lld tag=%{public}d curve=%{public}s",
            static_cast<long long>(sequence), static_cast<int>(getTag()),
            curveName.c_str());
      }
      m_lastTransitioning = false;
      applyNativePosition(targetPosition);
      if (shouldEmitKeyboardEvents && eventEmitter != nullptr) {
        eventEmitter->onStatusChanged({
            .height = height,
            .shown = shown,
            .transitioning = false,
        });
      }
      if (!shown) {
        m_keyboardRelevant = false;
      }
    }
    return;
  }

  // A plain KeyboardChanged message supersedes any native run (terminal state
  // or raw-window diagnostic mode).
  if (m_nativeAnimator != nullptr || m_probeVsync != nullptr) {
    cancelNativeAnimation();
  }

  const bool positionChanged = !m_hasKeyboardState || position != m_lastPosition;
  const bool statusChanged = !m_hasKeyboardState || height != m_lastHeight ||
      shown != m_lastShown || transitioning != m_lastTransitioning;

  m_lastPosition = position;
  m_lastHeight = height;
  m_lastShown = shown;
  m_lastTransitioning = transitioning;
  m_systemAvoidsKeyboard = systemAvoidsKeyboard;
  m_hasKeyboardState = true;

  if (props->mode == facebook::react::KeyboardInsetsViewMode::Auto) {
    updateAutoTranslation(*props, getLayoutMetrics().frame.size.height);
    if (sequence > 0) {
      timespec now{};
      clock_gettime(CLOCK_MONOTONIC, &now);
      const auto timeNs = static_cast<long long>(now.tv_sec) * 1000000000LL + now.tv_nsec;
      OH_LOG_Print(LOG_APP, LOG_INFO, 0, "RnohKeyboardProbe",
          "stage=cppAutoApply seq=%{public}lld timeNs=%{public}lld tag=%{public}d positionDp=%{public}f translationDp=%{public}f systemAvoids=%{public}d focusedNow=%{public}d cachedFocus=%{public}d focusedBottomDp=%{public}f",
          static_cast<long long>(sequence), timeNs, static_cast<int>(getTag()), position, m_lastAutoTranslation,
          m_systemAvoidsKeyboard, m_lastAutoFocusedNow, m_lastAutoUsedCachedFocus, m_lastAutoFocusedBottom);
    }
  }

  const bool shouldEmitKeyboardEvents =
      computeShouldEmitEvents(*props, shown, transitioning);
  if (!shouldEmitKeyboardEvents) {
    return;
  }

  auto eventEmitter = getEventEmitter();
  if (eventEmitter == nullptr) {
    return;
  }
  if (statusChanged) {
    eventEmitter->onStatusChanged({
        .height = height,
        .shown = shown,
        .transitioning = transitioning,
    });
  }
  if (positionChanged) {
    if (sequence > 0) {
      timespec now{};
      clock_gettime(CLOCK_MONOTONIC, &now);
      const auto timeNs = static_cast<long long>(now.tv_sec) * 1000000000LL + now.tv_nsec;
      OH_LOG_Print(LOG_APP, LOG_INFO, 0, "RnohKeyboardProbe",
          "stage=cppEmit seq=%{public}lld timeNs=%{public}lld tag=%{public}d positionDp=%{public}f",
          static_cast<long long>(sequence), timeNs, static_cast<int>(getTag()), position);
    }
    eventEmitter->onPositionChanged({.position = position});
  }
}

void KeyboardInsetsViewComponentInstance::onChildInserted(
    ComponentInstance::Shared const& childComponentInstance,
    std::size_t index) {
  CppComponentInstance::onChildInserted(childComponentInstance, index);
  m_customNode.insertChild(
      childComponentInstance->getLocalRootArkUINode(), index);
}

void KeyboardInsetsViewComponentInstance::onChildRemoved(
    ComponentInstance::Shared const& childComponentInstance) {
  CppComponentInstance::onChildRemoved(childComponentInstance);
  m_customNode.removeChild(childComponentInstance->getLocalRootArkUINode());
}

CustomNode& KeyboardInsetsViewComponentInstance::getLocalRootArkUINode() {
  return m_customNode;
}

} // namespace rnoh
