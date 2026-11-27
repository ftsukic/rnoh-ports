import type {
  KeyboardPositionChangedEvent,
  KeyboardPositionPayload,
  KeyboardStatusChangedEvent,
  KeyboardStatusPayload,
} from '@ftsukic/rnoh-keyboard-insets'
import type { ComponentType, PropsWithChildren } from 'react'
import type { ViewProps } from 'react-native'
import type { AnimatedProps } from 'react-native-reanimated'
import { KeyboardInsetsViewNativeComponent } from '@ftsukic/rnoh-keyboard-insets'
import Animated, { useEvent, useHandler } from 'react-native-reanimated'

const AnimatedKeyboardInsetsView = Animated.createAnimatedComponent(
  KeyboardInsetsViewNativeComponent as ComponentType<any>,
)

interface KeyboardPositionEventData extends KeyboardPositionPayload {
  eventName: string
}

interface KeyboardStatusEventData extends KeyboardStatusPayload {
  eventName: string
}

interface ChatKeyboardInsetsViewProps extends AnimatedProps<ViewProps> {
  mode?: 'auto' | 'manual'
  onPositionChanged?: (event: KeyboardPositionPayload) => void
  onStatusChanged?: (event: KeyboardStatusPayload) => void
}

export function ChatKeyboardInsetsView(props: PropsWithChildren<ChatKeyboardInsetsViewProps>) {
  const { children, mode = 'manual', onPositionChanged, onStatusChanged, ...rest } = props
  const positionHandler = useKeyboardPositionChangedHandler(
    { onPositionChanged: (event) => {
      'worklet'
      onPositionChanged?.(event)
    } },
    [onPositionChanged],
  )
  const statusHandler = useKeyboardStatusChangedHandler(
    { onStatusChanged: (event) => {
      'worklet'
      onStatusChanged?.(event)
    } },
    [onStatusChanged],
  )

  return (
    <AnimatedKeyboardInsetsView
      mode={mode}
      onPositionChanged={positionHandler}
      onStatusChanged={statusHandler}
      {...rest}
    >
      {children}
    </AnimatedKeyboardInsetsView>
  )
}

function useKeyboardPositionChangedHandler<TContext extends Record<string, unknown>>(
  handlers: { onPositionChanged: (event: KeyboardPositionPayload, context: TContext) => void },
  dependencies?: unknown[],
) {
  const { context, doDependenciesDiffer } = useHandler(handlers, dependencies)

  return useEvent<KeyboardPositionChangedEvent>(
    (event) => {
      'worklet'
      if ((event as KeyboardPositionEventData).eventName.endsWith('onPositionChanged'))
        handlers.onPositionChanged(event, context)
    },
    ['onPositionChanged'],
    doDependenciesDiffer,
  )
}

function useKeyboardStatusChangedHandler<TContext extends Record<string, unknown>>(
  handlers: { onStatusChanged: (event: KeyboardStatusPayload, context: TContext) => void },
  dependencies?: unknown[],
) {
  const { context, doDependenciesDiffer } = useHandler(handlers, dependencies)

  return useEvent<KeyboardStatusChangedEvent>(
    (event) => {
      'worklet'
      if ((event as KeyboardStatusEventData).eventName.endsWith('onStatusChanged'))
        handlers.onStatusChanged(event, context)
    },
    ['onStatusChanged'],
    doDependenciesDiffer,
  )
}
