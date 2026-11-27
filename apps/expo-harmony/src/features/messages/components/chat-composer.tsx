import type { RefObject } from 'react'
import type { ChatKeyboardMode, ChatPanelId } from '../chat-keyboard-state'
import Animated, { Easing, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated'
import { Pressable, StyleSheet, Text, TextInput, View } from 'react-native'

interface ChatComposerProps {
  draft: string
  inputRef: RefObject<TextInput | null>
  mode: ChatKeyboardMode
  onDraftChange: (value: string) => void
  onFocus: () => void
  onToggleKeyboard: () => void
  onTogglePanel: (id: ChatPanelId) => void
  onSend: () => void
}

export function ChatComposer({
  draft,
  inputRef,
  mode,
  onDraftChange,
  onFocus,
  onToggleKeyboard,
  onTogglePanel,
  onSend,
}: ChatComposerProps) {
  const reduceMotion = useReducedMotion()
  const inputHeight = useSharedValue(INPUT_MIN_HEIGHT)
  const inputFrameHeightStyle = useAnimatedStyle(() => ({
    height: inputHeight.get() + INPUT_FRAME_VERTICAL_PADDING,
  }), [inputHeight])
  const composerHeightStyle = useAnimatedStyle(() => ({
    height: inputHeight.get() + COMPOSER_CHROME_HEIGHT,
  }), [inputHeight])

  function panelButton(id: ChatPanelId, label: string) {
    const selected = mode.type === 'panel' && mode.id === id
    return (
      <Pressable
        key={id}
        accessibilityRole="button"
        accessibilityLabel={selected ? '切换到键盘' : label}
        accessibilityState={{ selected }}
        onPress={() => onTogglePanel(id)}
        style={styles.panelButton}
      >
        <ComposerIcon
          color={COLORS.icon}
          name={id === 'emoji' && selected ? 'keyboard' : id === 'emoji' ? 'emoji' : 'plus'}
        />
      </Pressable>
    )
  }

  return (
    <Animated.View style={[styles.composer, composerHeightStyle]}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={mode.type === 'keyboard' ? '关闭键盘' : '打开键盘'}
        accessibilityState={{ selected: mode.type === 'keyboard' }}
        onPress={onToggleKeyboard}
        style={styles.voiceIcon}
      >
        <ComposerIcon color={COLORS.icon} name={mode.type === 'keyboard' ? 'keyboard' : 'voice'} />
      </Pressable>

      <Animated.View style={[styles.inputFrame, inputFrameHeightStyle]}>
        <TextInput
          ref={inputRef}
          accessibilityLabel="输入消息"
          multiline
          value={draft}
          onChangeText={onDraftChange}
          onSubmitEditing={onSend}
          selectionColor={COLORS.primary}
          cursorColor={COLORS.primary}
          onContentSizeChange={({ nativeEvent }) => {
            const nextHeight = Math.max(INPUT_MIN_HEIGHT, Math.min(INPUT_MAX_HEIGHT, Math.ceil(nativeEvent.contentSize.height)))
            inputHeight.set(reduceMotion
              ? nextHeight
              : withTiming(nextHeight, {
                  duration: INPUT_HEIGHT_ANIMATION_DURATION,
                  easing: Easing.inOut(Easing.ease),
                }))
          }}
          onFocus={onFocus}
          placeholder="输入消息"
          placeholderTextColor={COLORS.secondaryText}
          returnKeyType="send"
          style={styles.input}
        />
      </Animated.View>

      {panelButton('emoji', '表情面板')}
      {panelButton('more', '快捷短语面板')}

      {draft.trim() !== '' && (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="发送消息"
          onPress={onSend}
          style={styles.sendButton}
        >
          <Text style={styles.sendText}>发送</Text>
        </Pressable>
      )}
    </Animated.View>
  )
}

type ComposerIconName = 'emoji' | 'keyboard' | 'plus' | 'voice'

function ComposerIcon({ color, name }: { color: string, name: ComposerIconName }) {
  if (name === 'plus') {
    return (
      <View style={styles.iconCanvas}>
        <View style={[styles.plusLine, styles.plusHorizontal, { backgroundColor: color }]} />
        <View style={[styles.plusLine, styles.plusVertical, { backgroundColor: color }]} />
      </View>
    )
  }

  if (name === 'keyboard') {
    return (
      <View style={[styles.keyboardIcon, { borderColor: color }]}>
        <View style={styles.keyRow}>
          <View style={[styles.key, { backgroundColor: color }]} />
          <View style={[styles.key, { backgroundColor: color }]} />
          <View style={[styles.key, { backgroundColor: color }]} />
          <View style={[styles.key, { backgroundColor: color }]} />
        </View>
        <View style={styles.keyRow}>
          <View style={[styles.key, { backgroundColor: color }]} />
          <View style={[styles.key, { backgroundColor: color }]} />
          <View style={[styles.key, { backgroundColor: color }]} />
          <View style={[styles.key, { backgroundColor: color }]} />
        </View>
      </View>
    )
  }

  if (name === 'emoji') {
    return (
      <View style={[styles.emojiIcon, { borderColor: color }]}>
        <View style={styles.emojiEyes}>
          <View style={[styles.emojiEye, { backgroundColor: color }]} />
          <View style={[styles.emojiEye, { backgroundColor: color }]} />
        </View>
        <View style={[styles.emojiSmile, { borderBottomColor: color }]} />
      </View>
    )
  }

  return (
    <View style={styles.iconCanvas}>
      <View style={[styles.micCapsule, { borderColor: color }]} />
      <View style={[styles.micCradle, { borderColor: color }]} />
      <View style={[styles.micStem, { backgroundColor: color }]} />
      <View style={[styles.micBase, { backgroundColor: color }]} />
    </View>
  )
}

const COLORS = {
  primary: '#055FFD',
  secondaryText: '#6B7280',
  icon: '#667085',
  border: '#E5E7EB',
  input: '#F3F4F6',
}

const INPUT_MIN_HEIGHT = 22
const INPUT_MAX_HEIGHT = 140
const INPUT_FRAME_VERTICAL_PADDING = 20
const COMPOSER_VERTICAL_PADDING = 8
const COMPOSER_CHROME_HEIGHT = INPUT_FRAME_VERTICAL_PADDING + COMPOSER_VERTICAL_PADDING * 2 + StyleSheet.hairlineWidth
const INPUT_HEIGHT_ANIMATION_DURATION = 180

const styles = StyleSheet.create({
  composer: {
    flexDirection: 'row',
    alignItems: 'flex-end',
    gap: 8,
    paddingHorizontal: 10,
    paddingVertical: COMPOSER_VERTICAL_PADDING,
    borderTopWidth: StyleSheet.hairlineWidth,
    borderTopColor: COLORS.border,
    backgroundColor: '#FFFFFF',
  },
  voiceIcon: {
    width: 34,
    height: 42,
    alignItems: 'center',
    justifyContent: 'center',
    alignSelf: 'flex-end',
  },
  panelButton: {
    width: 34,
    height: 42,
    alignItems: 'center',
    justifyContent: 'center',
    alignSelf: 'flex-end',
  },
  inputFrame: {
    flex: 1,
    minHeight: INPUT_MIN_HEIGHT + INPUT_FRAME_VERTICAL_PADDING,
    maxHeight: INPUT_MAX_HEIGHT + INPUT_FRAME_VERTICAL_PADDING,
    borderRadius: 4,
    paddingVertical: INPUT_FRAME_VERTICAL_PADDING / 2,
    boxSizing: 'border-box',
    backgroundColor: COLORS.input,
  },
  input: {
    flex: 1,
    minHeight: INPUT_MIN_HEIGHT,
    maxHeight: INPUT_MAX_HEIGHT,
    borderRadius: 4,
    paddingHorizontal: 10,
    paddingVertical: 0,
    boxSizing: 'border-box',
    color: '#111827',
    fontSize: 15,
  },
  sendButton: {
    minHeight: 42,
    justifyContent: 'center',
    borderRadius: 10,
    paddingHorizontal: 16,
    backgroundColor: COLORS.primary,
    alignSelf: 'flex-end',
  },
  sendText: {
    color: '#FFFFFF',
    fontSize: 14,
    fontWeight: '600',
  },
  iconCanvas: {
    width: 24,
    height: 24,
    alignItems: 'center',
    justifyContent: 'center',
  },
  plusLine: {
    position: 'absolute',
    borderRadius: 1,
  },
  plusHorizontal: {
    width: 18,
    height: 2,
  },
  plusVertical: {
    width: 2,
    height: 18,
  },
  keyboardIcon: {
    width: 21,
    height: 16,
    alignItems: 'center',
    justifyContent: 'center',
    gap: 3,
    borderWidth: 1.7,
    borderRadius: 3,
    paddingHorizontal: 3,
  },
  keyRow: {
    flexDirection: 'row',
    gap: 2,
  },
  key: {
    width: 2.5,
    height: 2.5,
    borderRadius: 0.5,
  },
  emojiIcon: {
    width: 21,
    height: 21,
    alignItems: 'center',
    borderWidth: 1.7,
    borderRadius: 11,
  },
  emojiEyes: {
    width: 9,
    flexDirection: 'row',
    justifyContent: 'space-between',
    marginTop: 5,
  },
  emojiEye: {
    width: 2,
    height: 2,
    borderRadius: 1,
  },
  emojiSmile: {
    width: 8,
    height: 4,
    marginTop: 1,
    borderBottomWidth: 1.3,
    borderBottomLeftRadius: 5,
    borderBottomRightRadius: 5,
  },
  micCapsule: {
    position: 'absolute',
    top: 2,
    width: 8,
    height: 13,
    borderWidth: 1.7,
    borderRadius: 5,
  },
  micCradle: {
    position: 'absolute',
    top: 8,
    width: 17,
    height: 10,
    borderLeftWidth: 1.7,
    borderRightWidth: 1.7,
    borderBottomWidth: 1.7,
    borderBottomLeftRadius: 9,
    borderBottomRightRadius: 9,
  },
  micStem: {
    position: 'absolute',
    top: 17,
    width: 1.7,
    height: 3,
  },
  micBase: {
    position: 'absolute',
    top: 20,
    width: 9,
    height: 1.7,
    borderRadius: 1,
  },
})
