import type { KeyboardPositionPayload, KeyboardStatusPayload } from '@ftsukic/rnoh-keyboard-insets'
import type { ChatPanelId } from '../chat-keyboard-state'
import { useCallback, useMemo } from 'react'
import { Keyboard } from 'react-native'
import { scheduleOnRN, scheduleOnUI } from 'react-native-worklets'
import {
  Easing,
  interpolate,
  useAnimatedStyle,
  useDerivedValue,
  useReducedMotion,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated'
import { getChatPanelHeight } from '../chat-keyboard-state'

const TARGET_NONE = 0
const TARGET_KEYBOARD = 1
const TARGET_EMOJI = 2
const TARGET_MORE = 3
const PANEL_DURATION = 200
const PANEL_EASING = Easing.inOut(Easing.ease)

interface UseChatRekeyboardOptions {
  bottom: number
  onKeyboardSettled: (shown: boolean) => void
}

function keyboardHeightAtPosition(position: number, keyboardHeight: number, previousHeight: number) {
  'worklet'

  if (keyboardHeight <= 0)
    return 0

  return interpolate(position, [0, keyboardHeight], [previousHeight, keyboardHeight], 'clamp')
}

export function useChatRekeyboard({ bottom, onKeyboardSettled }: UseChatRekeyboardOptions) {
  const reduceMotion = useReducedMotion()
  const position = useSharedValue(0)
  const height = useSharedValue(0)
  const shown = useSharedValue(false)
  const activeTarget = useSharedValue(TARGET_NONE)
  const previousHeight = useSharedValue(0)
  const panelPosition = useSharedValue(0)

  const emojiHeight = useSharedValue(getChatPanelHeight('emoji') + bottom)
  const moreHeight = useSharedValue(getChatPanelHeight('more') + bottom)
  const emojiProgress = useSharedValue(0)
  const moreProgress = useSharedValue(0)
  const panelHeights = useMemo(() => ({ emoji: emojiHeight, more: moreHeight }), [emojiHeight, moreHeight])
  const panelProgress = useMemo(() => ({ emoji: emojiProgress, more: moreProgress }), [emojiProgress, moreProgress])

  const onStatusChanged = useCallback((event: KeyboardStatusPayload) => {
    'worklet'

    const wasShown = shown.get()
    height.set(event.height)
    shown.set(event.shown)

    if (event.shown) {
      if (!wasShown) {
        const target = activeTarget.get()
        if (target === TARGET_EMOJI || target === TARGET_MORE)
          previousHeight.set(panelPosition.get())
        else
          previousHeight.set(0)

        emojiProgress.set(0)
        moreProgress.set(0)
      }

      activeTarget.set(TARGET_KEYBOARD)
    }
    else if (activeTarget.get() === TARGET_KEYBOARD) {
      activeTarget.set(TARGET_NONE)
      previousHeight.set(0)
    }

    if (!event.transitioning)
      scheduleOnRN(onKeyboardSettled, event.shown)
  }, [activeTarget, emojiProgress, height, moreProgress, onKeyboardSettled, panelPosition, previousHeight, shown])

  const onPositionChanged = useCallback((event: KeyboardPositionPayload) => {
    'worklet'
    position.set(event.position)
  }, [position])

  const currentRaisedHeight = useCallback(() => {
    'worklet'

    const target = activeTarget.get()
    if (target === TARGET_KEYBOARD || target === TARGET_NONE) {
      return keyboardHeightAtPosition(
        position.get(),
        height.get(),
        target === TARGET_KEYBOARD ? previousHeight.get() : 0,
      )
    }

    return panelPosition.get()
  }, [activeTarget, height, panelPosition, position, previousHeight])

  const showPanel = useCallback((id: ChatPanelId) => {
    const panel = id === 'emoji' ? emojiHeight : moreHeight
    const progress = id === 'emoji' ? emojiProgress : moreProgress
    const target = id === 'emoji' ? TARGET_EMOJI : TARGET_MORE

    scheduleOnUI(() => {
      'worklet'

      panelPosition.set(currentRaisedHeight())
      previousHeight.set(0)
      emojiProgress.set(0)
      moreProgress.set(0)
      activeTarget.set(target)
      panelPosition.set(reduceMotion
        ? panel.get()
        : withTiming(panel.get(), { duration: PANEL_DURATION, easing: PANEL_EASING }))
      progress.set(reduceMotion
        ? 1
        : withTiming(1, { duration: PANEL_DURATION, easing: PANEL_EASING }))
    })
    Keyboard.dismiss()
  }, [activeTarget, currentRaisedHeight, emojiHeight, emojiProgress, moreHeight, moreProgress, panelPosition, previousHeight, reduceMotion])

  const translateY = useDerivedValue(() => {
    const target = activeTarget.get()
    const raisedHeight = target === TARGET_KEYBOARD
      ? keyboardHeightAtPosition(position.get(), height.get(), previousHeight.get())
      : target === TARGET_EMOJI || target === TARGET_MORE
        ? panelPosition.get()
        : keyboardHeightAtPosition(position.get(), height.get(), 0)

    return Math.min(0, bottom - raisedHeight)
  }, [bottom])

  const composerStyle = useAnimatedStyle(() => ({
    transform: [{ translateY: translateY.get() }],
  }), [translateY])
  const keyboardBackdropStyle = useAnimatedStyle(() => ({
    height: -translateY.get(),
  }), [translateY])

  return {
    composerStyle,
    keyboardBackdropStyle,
    panelHeights,
    panelProgress,
    onPositionChanged,
    onStatusChanged,
    showPanel,
  }
}
