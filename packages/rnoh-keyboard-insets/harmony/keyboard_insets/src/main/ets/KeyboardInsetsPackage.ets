import {
  EtsUITurboModule,
  RNOHPackage,
  type RNPackageContext,
  type UITurboModule,
  type UITurboModuleContext,
} from '@rnoh/react-native-openharmony';

import { KeyboardAvoidMode, type UIContext } from '@ohos.arkui.UIContext';
import deviceInfo from '@ohos.deviceInfo';
import systemDateTime from '@ohos.systemDateTime';
import window from '@ohos.window';

export type KeyboardNativeCurve =
  | 'linear'
  | 'cubicBezier'
  | 'interpolatingSpring'
  | 'vsyncLinear';

export interface KeyboardSyntheticAnimationOptions {
  duration?: number;
  curve?: 'linear' | 'cubicBezier' | 'interpolatingSpring';
  params?: number[];
}

export interface KeyboardInsetsOptions {
  /**
   * On API 12-13 where KeyboardAvoidMode.NONE (API 14+) is unavailable, hosts can
   * keep KeyboardAvoidMode.OFFSET and apply
   * `.expandSafeArea([SafeAreaType.KEYBOARD], [SafeAreaEdge.BOTTOM])` on the root
   * container, then set `systemAvoidsKeyboard: false` so KeyboardInsetsView takes
   * over avoidance.
   */
  systemAvoidsKeyboard?: boolean;
  /**
   * Default synthetic transition animation used on API 12-19 where system keyboard
   * animation metadata (keyboardWillShow/Hide) is unavailable.
   */
  syntheticAnimation?: KeyboardSyntheticAnimationOptions;
}

export const KEYBOARD_SYSTEM_AVOIDS_KEY = 'RnohKeyboardSystemAvoidsKeyboard';
export const KEYBOARD_SYNTHETIC_ANIMATION_KEY = 'RnohKeyboardSyntheticAnimation';

export class KeyboardInsetsConfig {
  static setSystemAvoidsKeyboard(avoids: boolean): void {
    AppStorage.setOrCreate<boolean>(KEYBOARD_SYSTEM_AVOIDS_KEY, avoids);
  }

  static setSyntheticAnimation(options: KeyboardSyntheticAnimationOptions): void {
    AppStorage.setOrCreate<KeyboardSyntheticAnimationOptions>(
      KEYBOARD_SYNTHETIC_ANIMATION_KEY,
      options,
    );
  }
}

interface KeyboardAnimation {
  duration: number;
  nativeCurve: KeyboardNativeCurve;
  params?: number[];
}

interface CompatWindowRect {
  left: number;
  top: number;
  width: number;
  height: number;
}

interface CompatWindowAnimationConfig {
  duration?: number;
  curve?: number;
  param?: number[];
}

interface CompatKeyboardInfo {
  beginRect?: CompatWindowRect;
  endRect: CompatWindowRect;
  animated?: boolean;
  config?: CompatWindowAnimationConfig;
}

interface DynamicKeyboardEventWindow {
  on(type: string, callback: (info: CompatKeyboardInfo) => void): void;
  off(type: string, callback?: (info: CompatKeyboardInfo) => void): void;
}

// Numeric constants matching HarmonyOS SDK enums introduced after API 12,
// avoiding compile-time references that trigger API 12 compatibility errors.
const KEYBOARD_AVOID_MODE_NONE = 4; // API 14+
const WINDOW_ANIMATION_CURVE_LINEAR = 0; // API 20+
const WINDOW_ANIMATION_CURVE_INTERPOLATION_SPRING = 1; // API 20+
const WINDOW_ANIMATION_CURVE_CUBIC_BEZIER = 2; // API 20+

const DEFAULT_SYNTHETIC_DURATION_MS = 220;
const DEFAULT_SYNTHETIC_CURVE: KeyboardNativeCurve = 'cubicBezier';
const DEFAULT_SYNTHETIC_PARAMS: number[] = [0.2, 0, 0, 1];

class KeyboardInsetsObserver extends EtsUITurboModule {
  private readonly options?: KeyboardInsetsOptions;
  private windowInstance?: window.Window;
  private uiContext?: UIContext;
  private keyboardHeightChange?: (height: number) => void;
  private avoidAreaChange?: (options: window.AvoidAreaOptions) => void;
  private windowSizeChange?: (size: window.Size) => void;
  private keyboardWillShow?: (info: CompatKeyboardInfo) => void;
  private keyboardWillHide?: (info: CompatKeyboardInfo) => void;
  private keyboardDidShow?: (info: CompatKeyboardInfo) => void;
  private keyboardDidHide?: (info: CompatKeyboardInfo) => void;
  private nativeTransitionTimer?: number;
  private destroyed = false;
  private hasEmittedState = false;
  private nativeAnimationActive = false;
  private windowHeightPx = 0;
  private currentPositionPx = 0;
  private stableKeyboardHeightPx = 0;
  private lastNonZeroKeyboardHeightPx = 0;
  private targetPositionPx = 0;
  private targetHeightPx = 0;
  private targetShown = false;
  private currentShown = false;
  private transitioning = false;
  private transitionGeneration = 0;
  private diagnosticSequence = 0;

  constructor(ctx: UITurboModuleContext, options?: KeyboardInsetsOptions) {
    super(ctx);
    this.options = options;
    this.initialize().catch((error: Error) => {
      console.error(`[KeyboardInsetsObserver] initialize failed: ${String(error)}`);
    });
  }

  private async initialize() {
    const rnWindow = await this.ctx.rnInstance.getRNWindow();
    if (this.destroyed) {
      return;
    }
    this.windowInstance = rnWindow;
    this.uiContext = rnWindow.getUIContext();
    this.windowHeightPx = this.readWindowHeightPx(rnWindow);

    this.windowSizeChange = (size: window.Size) => {
      if (size.height > 0 && size.height !== this.windowHeightPx) {
        this.windowHeightPx = size.height;
        if (this.hasEmittedState && !this.transitioning) {
          this.postKeyboardState(
            this.currentPositionPx,
            this.targetHeightPx,
            this.currentShown,
            false,
          );
        }
      }
    };
    try {
      rnWindow.on('windowSizeChange', this.windowSizeChange);
    } catch (error) {
      console.warn(`[KeyboardInsetsObserver] windowSizeChange unavailable: ${String(error)}`);
    }

    this.keyboardHeightChange = (keyboardHeight: number) => {
      if (AppStorage.get<boolean>('RnohKeyboardKbcProbe') === true) {
        const area = rnWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect;
        this.trace('kbcEndpoint', area.height, area.top);
        this.startTransition(area.height, area.height, area.height > 0, {
          duration: 150,
          nativeCurve: 'vsyncLinear',
        });
        return;
      }
      this.handleWindowSample('height', keyboardHeight);
    };
    rnWindow.on('keyboardHeightChange', this.keyboardHeightChange);

    this.avoidAreaChange = (options: window.AvoidAreaOptions) => {
      if (options.type === window.AvoidAreaType.TYPE_KEYBOARD) {
        this.handleWindowSample('area', options.area.bottomRect.height, options.area.bottomRect.top);
      }
    };
    try {
      rnWindow.on('avoidAreaChange', this.avoidAreaChange);
    } catch (error) {
      console.warn(`[KeyboardInsetsObserver] avoidAreaChange unavailable: ${String(error)}`);
    }

    this.registerKeyboardAnimationEvents(rnWindow);

    const initialArea = rnWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD);
    this.trace('initialArea', initialArea.bottomRect.height, initialArea.bottomRect.top);
    this.publishStableState(
      initialArea.bottomRect.height,
      initialArea.bottomRect.height > 0,
    );
  }

  private get diagnosticSource(): string | undefined {
    return AppStorage.get<string>('RnohKeyboardDiagnosticSource');
  }

  private get rawWindowOnly(): boolean {
    return AppStorage.get<boolean>('RnohKeyboardRawOnly') ?? false;
  }

  private pxToVp(px: number): number {
    if (this.uiContext !== undefined) {
      try {
        return this.uiContext.px2vp(px);
      } catch (_) {
        // Fallback to global px2vp if UIContext conversion fails.
      }
    }
    return px2vp(px);
  }

  private readWindowHeightPx(rnWindow: window.Window): number {
    try {
      return Math.max(rnWindow.getWindowProperties().windowRect.height, 0);
    } catch (error) {
      console.warn(`[KeyboardInsetsObserver] window height read failed: ${String(error)}`);
      return 0;
    }
  }

  private resolveSystemAvoidsKeyboard(): boolean {
    const uiContext = this.uiContext;
    if (uiContext !== undefined) {
      try {
        // HarmonyOS/OpenHarmony getKeyboardAvoidMode() may return either a numeric
        // enum value (e.g. 4 on API 26) or a stringified enum name (e.g.
        // "KeyBoardAvoidMode.NONE" on API 17). Handle both representations.
        const rawMode: Object = uiContext.getKeyboardAvoidMode() as Object;
        const modeStr = String(rawMode).toUpperCase();
        if (
          rawMode === KeyboardAvoidMode.RESIZE ||
          modeStr === '1' ||
          modeStr.endsWith('RESIZE') ||
          modeStr.endsWith('RESIZE_WITH_CARET')
        ) {
          // ArkUI expandSafeArea([SafeAreaType.KEYBOARD]) does not take effect
          // under KeyboardAvoidMode.RESIZE; system always resizes the page.
          return true;
        }
        if (
          deviceInfo.sdkApiVersion >= 14 &&
          ((rawMode as number) === KEYBOARD_AVOID_MODE_NONE ||
            modeStr === '4' ||
            modeStr.endsWith('.NONE') ||
            modeStr === 'NONE')
        ) {
          return false;
        }
      } catch (error) {
        console.warn(`[KeyboardInsetsObserver] getKeyboardAvoidMode failed: ${String(error)}`);
      }
    }

    const storageOverride = AppStorage.get<boolean>(KEYBOARD_SYSTEM_AVOIDS_KEY);
    if (storageOverride !== undefined) {
      return storageOverride;
    }
    if (this.options?.systemAvoidsKeyboard !== undefined) {
      return this.options.systemAvoidsKeyboard;
    }
    return true;
  }

  private getSyntheticAnimation(): KeyboardAnimation {
    const configured =
      AppStorage.get<KeyboardSyntheticAnimationOptions>(KEYBOARD_SYNTHETIC_ANIMATION_KEY) ??
      this.options?.syntheticAnimation;
    const duration =
      configured?.duration !== undefined &&
      Number.isFinite(configured.duration) &&
      configured.duration > 0
        ? configured.duration
        : DEFAULT_SYNTHETIC_DURATION_MS;
    const curve = configured?.curve ?? DEFAULT_SYNTHETIC_CURVE;

    if (curve === 'linear') {
      return {
        duration,
        nativeCurve: 'linear',
      };
    }

    if (curve === 'interpolatingSpring') {
      const params = configured?.params;
      if (
        params !== undefined &&
        params.length === 4 &&
        params.every((value: number) => Number.isFinite(value))
      ) {
        return {
          duration,
          nativeCurve: 'interpolatingSpring',
          params,
        };
      }
      return {
        duration,
        nativeCurve: 'interpolatingSpring',
        params: [0, 1, 228, 30],
      };
    }

    const params = configured?.params;
    if (
      params !== undefined &&
      params.length === 4 &&
      params.every((value: number) => Number.isFinite(value)) &&
      params[0] >= 0 && params[0] <= 1 &&
      params[2] >= 0 && params[2] <= 1
    ) {
      return {
        duration,
        nativeCurve: 'cubicBezier',
        params,
      };
    }

    return {
      duration,
      nativeCurve: DEFAULT_SYNTHETIC_CURVE,
      params: DEFAULT_SYNTHETIC_PARAMS,
    };
  }

  private trace(source: string, heightPx: number, topPx: number = -1): void {
    if (this.diagnosticSource === undefined) {
      return;
    }
    this.diagnosticSequence += 1;
    const time = systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, true);
    console.info(
      `[RnohKeyboardProbe] stage=window source=${source} seq=${this.diagnosticSequence} timeNs=${time} api=${deviceInfo.sdkApiVersion} heightPx=${heightPx} topPx=${topPx}`,
    );
  }

  private handleWindowSample(source: string, heightPx: number, topPx: number = -1): void {
    this.trace(source, heightPx, topPx);
    const diagnosticSource = this.diagnosticSource;
    if (
      AppStorage.get<boolean>('RnohKeyboardKbcProbe') !== true &&
      (diagnosticSource === undefined || source === diagnosticSource)
    ) {
      this.handleKeyboardPositionChange(heightPx);
    }
  }

  private handleKeyboardPositionChange(rawPositionPx: number) {
    if (this.nativeAnimationActive) {
      return;
    }
    const positionPx = Math.max(rawPositionPx, 0);
    const shown = positionPx > 0;

    if (this.rawWindowOnly) {
      this.publishStableState(positionPx, shown);
      return;
    }

    // Deduplicate concurrent keyboardHeightChange & avoidAreaChange samples
    // reporting the same target state.
    if (
      this.transitioning &&
      positionPx === this.targetPositionPx &&
      shown === this.targetShown
    ) {
      return;
    }
    if (
      !this.transitioning &&
      this.hasEmittedState &&
      positionPx === this.currentPositionPx &&
      shown === this.currentShown
    ) {
      return;
    }

    // Tier 2 (API 18-19) & Tier 3 (API 12-17): synthesize smooth C++ native
    // transition so auto/manual modes match @sdcx/keyboard-insets semantics.
    const targetHeightPx = shown ? positionPx : this.getHideMetadataHeightPx();
    this.startTransition(positionPx, targetHeightPx, shown, this.getSyntheticAnimation());
  }

  private registerKeyboardAnimationEvents(rnWindow: window.Window) {
    if (!canIUse('SystemCapability.Window.SessionManager')) {
      return;
    }
    const dynamicWindow = rnWindow as Object as DynamicKeyboardEventWindow;

    if (deviceInfo.sdkApiVersion >= 18) {
      this.keyboardDidShow = (info: CompatKeyboardInfo) => {
        const currentHeightPx = this.readKeyboardAreaHeightPx();
        const finalHeightPx = Math.max(info.endRect.height, 0);
        this.trace('didShow', finalHeightPx, info.endRect.top);
        if (this.rawWindowOnly) return;
        if (this.isStaleDidEvent(true)) return;
        this.publishStableState(
          finalHeightPx > 0 ? finalHeightPx : currentHeightPx,
          true,
        );
      };
      this.keyboardDidHide = (_info: CompatKeyboardInfo) => {
        this.trace('didHide', 0);
        if (this.rawWindowOnly) return;
        if (this.isStaleDidEvent(false)) return;
        this.publishStableState(0, false);
      };
      try {
        dynamicWindow.on('keyboardDidShow', this.keyboardDidShow);
        dynamicWindow.on('keyboardDidHide', this.keyboardDidHide);
      } catch (error) {
        this.keyboardDidShow = undefined;
        this.keyboardDidHide = undefined;
        console.warn(`[KeyboardInsetsObserver] keyboardDid events unavailable: ${String(error)}`);
      }
    }

    if (deviceInfo.sdkApiVersion < 20) {
      return;
    }

    this.keyboardWillShow = (info: CompatKeyboardInfo) => {
      this.trace('willShow', info.endRect.height, info.endRect.top);
      if (!this.rawWindowOnly) {
        this.handleKeyboardWillChange(info, true);
      }
    };
    this.keyboardWillHide = (info: CompatKeyboardInfo) => {
      this.trace('willHide', info.endRect.height, info.endRect.top);
      if (!this.rawWindowOnly) {
        this.handleKeyboardWillChange(info, false);
      }
    };

    let showRegistered = false;
    try {
      dynamicWindow.on('keyboardWillShow', this.keyboardWillShow);
      showRegistered = true;
      dynamicWindow.on('keyboardWillHide', this.keyboardWillHide);
    } catch (error) {
      if (showRegistered && this.keyboardWillShow !== undefined) {
        try {
          dynamicWindow.off('keyboardWillShow', this.keyboardWillShow);
        } catch (_) {
          // The platform may reject unregistering an unsupported event too.
        }
      }
      this.keyboardWillShow = undefined;
      this.keyboardWillHide = undefined;
      console.warn(`[KeyboardInsetsObserver] keyboardWill events unavailable: ${String(error)}`);
    }
  }

  private handleKeyboardWillChange(info: CompatKeyboardInfo, shown: boolean) {
    const fallbackPositionPx = shown ? this.readKeyboardAreaHeightPx() : 0;
    const eventPositionPx = shown ? Math.max(info.endRect.height, 0) : 0;
    const targetPositionPx = shown
      ? (eventPositionPx > 0 ? eventPositionPx : fallbackPositionPx)
      : 0;
    const targetHeightPx = shown ? targetPositionPx : this.getHideMetadataHeightPx();

    if (info.animated === false) {
      this.publishStableState(targetPositionPx, shown);
      return;
    }

    const animation = this.getKeyboardAnimation(info.config) ?? this.getSyntheticAnimation();
    this.nativeAnimationActive = true;
    this.startTransition(targetPositionPx, targetHeightPx, shown, animation);
  }

  private getKeyboardAnimation(
    config?: CompatWindowAnimationConfig,
  ): KeyboardAnimation | undefined {
    if (config === undefined) {
      return undefined;
    }
    const duration = config.duration;

    if (config.curve === WINDOW_ANIMATION_CURVE_LINEAR) {
      if (duration === undefined || !Number.isFinite(duration) || duration <= 0) {
        return undefined;
      }
      return {
        duration,
        nativeCurve: 'linear',
      };
    }

    if (config.curve === WINDOW_ANIMATION_CURVE_CUBIC_BEZIER) {
      const params = config.param;
      if (
        duration !== undefined &&
        Number.isFinite(duration) &&
        duration > 0 &&
        params !== undefined &&
        params.length === 4 &&
        params.every((value: number) => Number.isFinite(value)) &&
        params[0] >= 0 && params[0] <= 1 &&
        params[2] >= 0 && params[2] <= 1
      ) {
        return {
          duration,
          nativeCurve: 'cubicBezier',
          params,
        };
      }
      return undefined;
    }

    if (config.curve === WINDOW_ANIMATION_CURVE_INTERPOLATION_SPRING) {
      const params = config.param;
      if (
        params !== undefined &&
        params.length === 4 &&
        params.every((value: number) => Number.isFinite(value))
      ) {
        return {
          duration:
            duration !== undefined && Number.isFinite(duration) && duration > 0
              ? duration
              : 500,
          nativeCurve: 'interpolatingSpring',
          params,
        };
      }
      return undefined;
    }

    return undefined;
  }

  private readKeyboardAreaHeightPx(): number {
    const rnWindow = this.windowInstance;
    if (rnWindow === undefined) {
      return 0;
    }
    try {
      return Math.max(
        rnWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect.height,
        0,
      );
    } catch (error) {
      console.warn(`[KeyboardInsetsObserver] keyboard avoid area read failed: ${String(error)}`);
      return 0;
    }
  }

  private getHideMetadataHeightPx(): number {
    if (this.transitioning && this.targetShown && this.targetHeightPx > 0) {
      return this.targetHeightPx;
    }
    if (this.stableKeyboardHeightPx > 0) {
      return this.stableKeyboardHeightPx;
    }
    return this.lastNonZeroKeyboardHeightPx;
  }

  private publishStableState(rawPositionPx: number, shown: boolean) {
    const positionPx = shown ? Math.max(rawPositionPx, 0) : 0;
    const heightPx = shown ? positionPx : this.stableKeyboardHeightPx;
    if (
      this.hasEmittedState &&
      !this.transitioning &&
      positionPx === this.currentPositionPx &&
      shown === this.currentShown &&
      heightPx === this.targetHeightPx
    ) {
      return;
    }
    this.transitionGeneration += 1;
    this.clearNativeTransitionTimer();
    this.nativeAnimationActive = false;
    if (shown) {
      this.stableKeyboardHeightPx = positionPx;
      this.lastNonZeroKeyboardHeightPx = positionPx;
    }
    this.currentPositionPx = positionPx;
    this.currentShown = shown;
    this.targetPositionPx = positionPx;
    this.targetHeightPx = heightPx;
    this.targetShown = shown;
    this.transitioning = false;
    this.postKeyboardState(positionPx, this.targetHeightPx, shown, false);
  }

  private postKeyboardState(
    positionPx: number,
    heightPx: number,
    shown: boolean,
    transitioning: boolean,
    nativeAnimation?: KeyboardAnimation,
    nativeTargetPositionPx?: number,
  ) {
    this.hasEmittedState = true;
    this.ctx.rnInstance.postMessageToCpp('KeyboardInsets::KeyboardChanged', {
      diagnosticSequence: this.diagnosticSource === undefined ? 0 : this.diagnosticSequence,
      position: this.pxToVp(positionPx),
      height: this.pxToVp(heightPx),
      windowHeight: this.pxToVp(this.windowHeightPx),
      shown,
      transitioning,
      systemAvoidsKeyboard: this.resolveSystemAvoidsKeyboard(),
      nativeAnimation:
        nativeAnimation !== undefined && nativeTargetPositionPx !== undefined,
      nativeTargetPosition:
        nativeTargetPositionPx === undefined
          ? this.pxToVp(positionPx)
          : this.pxToVp(nativeTargetPositionPx),
      nativeDurationMs: nativeAnimation?.duration ?? 0,
      nativeCurve: nativeAnimation?.nativeCurve ?? 'linear',
      nativeX1: nativeAnimation?.params?.[0] ?? 0,
      nativeY1: nativeAnimation?.params?.[1] ?? 0,
      nativeX2: nativeAnimation?.params?.[2] ?? 1,
      nativeY2: nativeAnimation?.params?.[3] ?? 1,
    });
  }

  private isStaleDidEvent(shown: boolean): boolean {
    return this.transitioning && this.targetShown !== shown;
  }

  private isCurrentTransition(generation: number): boolean {
    return !this.destroyed && this.transitioning && generation === this.transitionGeneration;
  }

  private startTransition(
    targetPositionPx: number,
    targetHeightPx: number,
    targetShown: boolean,
    animation: KeyboardAnimation,
  ) {
    if (this.destroyed) {
      return;
    }

    if (
      this.transitioning &&
      targetPositionPx === this.targetPositionPx &&
      targetHeightPx === this.targetHeightPx &&
      targetShown === this.targetShown
    ) {
      return;
    }
    if (
      !this.transitioning &&
      targetPositionPx === this.currentPositionPx &&
      targetShown === this.currentShown
    ) {
      this.nativeAnimationActive = false;
      return;
    }

    this.transitionGeneration += 1;
    const generation = this.transitionGeneration;
    this.clearNativeTransitionTimer();

    const beginPositionPx = this.currentPositionPx;
    this.targetPositionPx = targetPositionPx;
    this.targetHeightPx = targetHeightPx;
    this.targetShown = targetShown;
    this.currentShown = targetShown;
    this.transitioning = true;

    const usesNativeAnimator =
      animation.nativeCurve === 'vsyncLinear' || beginPositionPx !== targetPositionPx;

    // Establish the status boundary and start the C++ UI-thread ArkUI Animator.
    this.postKeyboardState(
      beginPositionPx,
      targetHeightPx,
      targetShown,
      true,
      usesNativeAnimator ? animation : undefined,
      usesNativeAnimator ? targetPositionPx : undefined,
    );

    if (!usesNativeAnimator) {
      this.finishTransition(generation);
      return;
    }

    // The C++ ArkUI Animator owns all position frames and closes transitioning on finish.
    // Keep a watchdog timer here to keep ArkTS state synchronized when Did events are absent.
    const watchdogMs =
      animation.nativeCurve === 'interpolatingSpring'
        ? Math.max(animation.duration, 650) + 120
        : animation.duration + 120;
    this.nativeTransitionTimer = setTimeout(() => {
      if (this.isCurrentTransition(generation)) {
        this.finishTransition(generation);
      }
    }, watchdogMs);
  }

  private finishTransition(generation: number) {
    if (!this.isCurrentTransition(generation)) {
      return;
    }

    const targetPositionPx = this.targetPositionPx;
    const targetHeightPx = this.targetHeightPx;
    const targetShown = this.targetShown;
    this.currentPositionPx = targetPositionPx;
    this.currentShown = targetShown;
    if (targetShown) {
      this.stableKeyboardHeightPx = targetHeightPx;
      this.lastNonZeroKeyboardHeightPx = targetHeightPx;
    }
    this.clearNativeTransitionTimer();
    this.transitioning = false;
    this.nativeAnimationActive = false;
    this.postKeyboardState(
      targetPositionPx,
      targetHeightPx,
      targetShown,
      false,
    );
  }

  private clearNativeTransitionTimer() {
    const timer = this.nativeTransitionTimer;
    this.nativeTransitionTimer = undefined;
    if (timer !== undefined) {
      clearTimeout(timer);
    }
  }

  override __onDestroy__() {
    this.destroyed = true;
    this.transitionGeneration += 1;
    this.clearNativeTransitionTimer();
    const rnWindow = this.windowInstance;
    if (rnWindow !== undefined) {
      if (this.windowSizeChange !== undefined) {
        try {
          rnWindow.off('windowSizeChange', this.windowSizeChange);
        } catch (_) {
          // Ignore unregister errors on older/restricted windows.
        }
      }
      if (this.keyboardHeightChange !== undefined) {
        rnWindow.off('keyboardHeightChange', this.keyboardHeightChange);
      }
      if (this.avoidAreaChange !== undefined) {
        try {
          rnWindow.off('avoidAreaChange', this.avoidAreaChange);
        } catch (_) {
          // The listener may not have been available on this platform.
        }
      }
      const dynamicWindow = rnWindow as Object as DynamicKeyboardEventWindow;
      if (this.keyboardWillShow !== undefined) {
        try {
          dynamicWindow.off('keyboardWillShow', this.keyboardWillShow);
        } catch (_) {
          // API 12-19 do not expose this event.
        }
      }
      if (this.keyboardWillHide !== undefined) {
        try {
          dynamicWindow.off('keyboardWillHide', this.keyboardWillHide);
        } catch (_) {
          // API 12-19 do not expose this event.
        }
      }
      if (this.keyboardDidShow !== undefined) {
        try {
          dynamicWindow.off('keyboardDidShow', this.keyboardDidShow);
        } catch (_) {
          // API 12-17 do not expose this event.
        }
      }
      if (this.keyboardDidHide !== undefined) {
        try {
          dynamicWindow.off('keyboardDidHide', this.keyboardDidHide);
        } catch (_) {
          // API 12-17 do not expose this event.
        }
      }
    }
    this.windowInstance = undefined;
    this.uiContext = undefined;
    this.windowSizeChange = undefined;
    this.keyboardHeightChange = undefined;
    this.avoidAreaChange = undefined;
    this.keyboardWillShow = undefined;
    this.keyboardWillHide = undefined;
    this.keyboardDidShow = undefined;
    this.keyboardDidHide = undefined;
    super.__onDestroy__();
  }
}

/**
 * Registers the Harmony component package and the keyboard observer module.
 */
export class KeyboardInsetsPackage extends RNOHPackage {
  private readonly options?: KeyboardInsetsOptions;

  constructor(ctx: RNPackageContext, options?: KeyboardInsetsOptions) {
    super(ctx);
    this.options = options;
  }

  override async createEagerUITurboModuleByNameMap(
    ctx: UITurboModuleContext,
  ): Promise<Map<string, UITurboModule>> {
    return new Map([
      ['KeyboardInsetsObserver', new KeyboardInsetsObserver(ctx, this.options)],
    ]);
  }
}
