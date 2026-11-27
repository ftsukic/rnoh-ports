import type { KeyboardPositionPayload, KeyboardStatusPayload } from '@ftsukic/rnoh-keyboard-insets'
import type { KeyboardProbeMode } from './keyboard-probe-mode'
import { useCallback } from 'react'
import { Keyboard, Platform, Pressable, StyleSheet, Text, TextInput, View } from 'react-native'
import Animated, {
  measure,
  useAnimatedRef,
  useAnimatedStyle,
  useFrameCallback,
  useSharedValue,
} from 'react-native-reanimated'
import { scheduleOnRN, scheduleOnUI } from 'react-native-worklets'
import { ChatKeyboardInsetsView } from '../messages/components/chat-keyboard-insets-view'

const MAX_SAMPLES = 12000
const JS_BLOCK_MS = 2500

interface Sample {
  stage: 'worklet' | 'frame' | 'jsBlock' | 'status'
  timeMs: number
  wallTimeMs: number
  positionDp: number
  rootHeightDp?: number
  composerBottomDp?: number
  shown?: boolean
  transitioning?: boolean
}

export default function KeyboardSyncPoc({ mode }: { mode: KeyboardProbeMode }) {
  const root = useAnimatedRef<Animated.View>()
  const composer = useAnimatedRef<Animated.View>()
  const position = useSharedValue(0)
  const samples = useSharedValue<Sample[]>([])
  const lastFrame = useSharedValue<Sample | null>(null)
  const usesPosition = mode === 'none' || mode === 'animator' || mode === 'kbc'
  const source = mode === 'kbc' ? '150 ms linear VSync' : mode === 'animator' || mode === 'native' ? 'system curve' : (process.env.EXPO_PUBLIC_RNOH_KEYBOARD_PROBE_SOURCE ?? 'height')

  const logPosition = useCallback(({ position: next }: KeyboardPositionPayload) => {
    'worklet'
    position.set(next)
    samples.modify((rows) => {
      if (rows.length < MAX_SAMPLES)
        rows.push({ stage: 'worklet', timeMs: performance.now(), wallTimeMs: Date.now(), positionDp: next })
      return rows
    })
  }, [position, samples])

  const logStatus = useCallback(({ shown, transitioning }: KeyboardStatusPayload) => {
    'worklet'
    const sample: Sample = {
      stage: 'status',
      timeMs: performance.now(),
      wallTimeMs: Date.now(),
      positionDp: position.get(),
      shown,
      transitioning,
    }
    samples.modify((rows) => {
      if (rows.length < MAX_SAMPLES)
        rows.push(sample)
      return rows
    })
  }, [position, samples])

  useFrameCallback(() => {
    const rootLayout = measure(root)
    const composerLayout = measure(composer)
    if (!rootLayout || !composerLayout)
      return

    const sample: Sample = {
      stage: 'frame',
      timeMs: performance.now(),
      wallTimeMs: Date.now(),
      positionDp: position.get(),
      rootHeightDp: rootLayout.height,
      composerBottomDp: composerLayout.pageY + composerLayout.height,
    }
    const previous = lastFrame.get()
    if (previous?.positionDp === sample.positionDp
      && previous.rootHeightDp === sample.rootHeightDp
      && previous.composerBottomDp === sample.composerBottomDp)
      return

    lastFrame.set(sample)
    samples.modify((rows) => {
      if (rows.length < MAX_SAMPLES)
        rows.push(sample)
      return rows
    })
  })

  const composerStyle = useAnimatedStyle(() => ({
    transform: [{ translateY: usesPosition ? -position.get() : 0 }],
  }))

  const printSamples = (rows: Sample[]) => {
    console.info(`[RnohKeyboardProbe] mode=${mode} source=${source} count=${rows.length}`)
    for (let start = 0; start < rows.length; start += 5)
      console.info(`[RnohKeyboardProbe] ${JSON.stringify(rows.slice(start, start + 5))}`)
  }

  const exportSamples = () => {
    scheduleOnUI(() => {
      'worklet'
      const rows = samples.get()
      samples.set([])
      scheduleOnRN(printSamples, rows)
    })
  }

  const blockJs = () => {
    const wallTimeMs = Date.now()
    scheduleOnUI(() => {
      'worklet'
      samples.modify((rows) => {
        if (rows.length < MAX_SAMPLES)
          rows.push({ stage: 'jsBlock', timeMs: performance.now(), wallTimeMs, positionDp: position.get() })
        return rows
      })
    })
    const deadline = performance.now() + JS_BLOCK_MS
    while (performance.now() < deadline) {
      // Measuring whether native keyboard motion continues while the RN runtime is busy.
    }
  }

  return (
    <Animated.View ref={root} collapsable={false} style={styles.root}>
      {mode === 'native'
        ? (
            <>
              <View pointerEvents="box-none" style={StyleSheet.absoluteFill}>
                <Text style={styles.label}>
                  NATIVE AUTO · {source} · OS {String(Platform.Version)}
                </Text>
                <View style={styles.controls}>
                  <Pressable onPress={Keyboard.dismiss} style={styles.button}>
                    <Text>Hide keyboard</Text>
                  </Pressable>
                  <Pressable onPress={blockJs} style={styles.button}>
                    <Text>Block JS (2.5 s)</Text>
                  </Pressable>
                  <Pressable onPress={exportSamples} style={styles.button}>
                    <Text>Export samples</Text>
                  </Pressable>
                </View>
              </View>
              <ChatKeyboardInsetsView
                mode="auto"
                onPositionChanged={logPosition}
                onStatusChanged={logStatus}
                pointerEvents="box-none"
                style={StyleSheet.absoluteFill}
              >
                <Animated.View ref={composer} collapsable={false} style={[styles.composer, styles.nativeComposer]}>
                  <TextInput accessibilityLabel="Probe input" placeholder="Probe input" style={styles.input} />
                </Animated.View>
              </ChatKeyboardInsetsView>
            </>
          )
        : (
            <ChatKeyboardInsetsView style={styles.content} onPositionChanged={logPosition} onStatusChanged={mode === 'animator' ? logStatus : undefined}>
              <Text style={styles.label}>
                {mode.toUpperCase()} · {source} · OS {String(Platform.Version)}
              </Text>
              <View style={styles.controls}>
                <Pressable onPress={Keyboard.dismiss} style={styles.button}>
                  <Text>Hide keyboard</Text>
                </Pressable>
                <Pressable onPress={blockJs} style={styles.button}>
                  <Text>Block JS (2.5 s)</Text>
                </Pressable>
                <Pressable onPress={exportSamples} style={styles.button}>
                  <Text>Export samples</Text>
                </Pressable>
              </View>
              <Animated.View ref={composer} collapsable={false} style={[styles.composer, composerStyle]}>
                <TextInput accessibilityLabel="Probe input" placeholder="Probe input" style={styles.input} />
              </Animated.View>
            </ChatKeyboardInsetsView>
          )}
    </Animated.View>
  )
}

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: '#f4f6f8' },
  content: { flex: 1 },
  label: { margin: 12, fontWeight: 'bold', color: '#111827' },
  controls: { flexDirection: 'row', flexWrap: 'wrap', marginHorizontal: 8, gap: 8 },
  button: { backgroundColor: '#dbeafe', padding: 8 },
  composer: { position: 'absolute', bottom: 0, left: 0, right: 0, height: 52, backgroundColor: '#ff00a8', padding: 4 },
  nativeComposer: { paddingBottom: 0 },
  input: { flex: 1, backgroundColor: '#fff', color: '#111827', paddingHorizontal: 8 },
})
