import type { ReactNode } from 'react'
import type { SharedValue } from 'react-native-reanimated'
import { StyleSheet, View } from 'react-native'
import Animated, { useAnimatedStyle } from 'react-native-reanimated'

interface ChatKeyboardPanelProps {
  height: number
  safeAreaBottom: number
  panelHeight: SharedValue<number>
  progress: SharedValue<number>
  active: boolean
  children: ReactNode
}

export function ChatKeyboardPanel({
  height,
  safeAreaBottom,
  panelHeight,
  progress,
  active,
  children,
}: ChatKeyboardPanelProps) {
  const animatedStyle = useAnimatedStyle(() => {
    const currentProgress = progress.get()
    return {
      opacity: currentProgress > 0 ? 1 : 0,
      transform: [{ translateY: panelHeight.get() * (1 - currentProgress) }],
    }
  })

  return (
    <Animated.View
      pointerEvents={active ? 'auto' : 'none'}
      style={[styles.overlay, animatedStyle]}
    >
      <View onLayout={event => panelHeight.set(event.nativeEvent.layout.height)}>
        <View style={[styles.surface, { height }]}>
          {children}
        </View>
        <View style={[styles.safeArea, { height: safeAreaBottom }]} />
      </View>
    </Animated.View>
  )
}

const styles = StyleSheet.create({
  overlay: {
    position: 'absolute',
    left: 0,
    right: 0,
    bottom: 0,
    backgroundColor: '#FFFFFF',
  },
  surface: {
    flex: 1,
    borderTopWidth: StyleSheet.hairlineWidth,
    borderTopColor: '#E5E7EB',
    backgroundColor: '#F3F4F6',
  },
  safeArea: {
    backgroundColor: '#FFFFFF',
  },
})
