import type { ChatKeyboardMode, ChatPanelId } from '../chat-keyboard-state'
import { useCallback, useRef, useState } from 'react'
import { Keyboard, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native'
import Animated from 'react-native-reanimated'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { ChatComposer } from '../components/chat-composer'
import { ChatKeyboardInsetsView } from '../components/chat-keyboard-insets-view'
import { ChatKeyboardPanel } from '../components/chat-keyboard-panel'
import { CHAT_KEYBOARD_PANELS, toggleChatPanel } from '../chat-keyboard-state'
import { useChatRekeyboard } from '../hooks/use-chat-rekeyboard'

type Message = {
  id: number
  text: string
  outgoing: boolean
}

const initialMessages: Message[] = [
  { id: 1, text: '点底部输入框调出键盘，再用表情或“+”切换面板。', outgoing: false },
  { id: 2, text: '输入区会和键盘、两个面板共用屏幕底部。', outgoing: true },
]

const emojis = ['😀', '😂', '🥰', '👍', '🎉', '❤️', '🙏', '🤔']
const quickReplies = ['你好', '收到', '谢谢', '稍后回复']
const COLORS = {
  primary: '#055FFD',
  page: '#F5F7FA',
  panel: '#F3F4F6',
  border: '#E5E7EB',
  text: '#111827',
  secondaryText: '#6B7280',
}

export default function BottomInputExample() {
  const insets = useSafeAreaInsets()
  const inputRef = useRef<TextInput | null>(null)
  const [keyboardMode, setKeyboardMode] = useState<ChatKeyboardMode>({ type: 'closed' })
  const [draft, setDraft] = useState('')
  const [messages, setMessages] = useState(initialMessages)

  const handleKeyboardSettled = useCallback((shown: boolean) => {
    if (!shown)
      setKeyboardMode(current => current.type === 'keyboard' ? { type: 'closed' } : current)
  }, [])

  const {
    composerStyle,
    keyboardBackdropStyle,
    panelHeights,
    panelProgress,
    onPositionChanged,
    onStatusChanged,
    showPanel,
  } = useChatRekeyboard({ bottom: insets.bottom, onKeyboardSettled: handleKeyboardSettled })

  const send = () => {
    const text = draft.trim()
    if (!text)
      return

    setMessages(current => [...current, { id: current.length + 1, text, outgoing: true }])
    setDraft('')
  }

  const insertText = (text: string) => {
    setDraft(current => current + text)
  }

  const handleTogglePanel = (id: ChatPanelId) => {
    const nextMode = toggleChatPanel(keyboardMode, id)
    setKeyboardMode(nextMode)

    if (nextMode.type === 'panel') {
      showPanel(nextMode.id)
    }
    else {
      requestAnimationFrame(() => inputRef.current?.focus())
    }
  }

  const handleToggleKeyboard = () => {
    if (keyboardMode.type === 'keyboard') {
      setKeyboardMode({ type: 'closed' })
      inputRef.current?.blur()
      Keyboard.dismiss()
      return
    }

    setKeyboardMode({ type: 'keyboard' })
    requestAnimationFrame(() => inputRef.current?.focus())
  }

  const handleInputFocus = () => {
    setKeyboardMode({ type: 'keyboard' })
  }

  return (
    <View style={styles.screen}>
      <View style={styles.keyboardClip}>
        <ChatKeyboardInsetsView
          onPositionChanged={onPositionChanged}
          onStatusChanged={onStatusChanged}
          style={styles.keyboardContent}
        >
          <ScrollView
            style={styles.thread}
            contentContainerStyle={styles.messages}
            keyboardShouldPersistTaps="handled"
          >
            <Text style={styles.timestamp}>今天 09:30</Text>
            {messages.map(message => (
              <View
                key={message.id}
                style={[
                  styles.message,
                  message.outgoing ? styles.outgoingMessage : styles.incomingMessage,
                ]}
              >
                <Text style={message.outgoing ? styles.outgoingText : styles.incomingText}>
                  {message.text}
                </Text>
              </View>
            ))}
          </ScrollView>

          <Animated.View style={[styles.composerDock, composerStyle]}>
            <ChatComposer
              draft={draft}
              inputRef={inputRef}
              mode={keyboardMode}
              onDraftChange={setDraft}
              onFocus={handleInputFocus}
              onToggleKeyboard={handleToggleKeyboard}
              onTogglePanel={handleTogglePanel}
              onSend={send}
            />
          </Animated.View>
        </ChatKeyboardInsetsView>

        <View style={[styles.safeAreaBottom, { height: insets.bottom }]} />
        <Animated.View pointerEvents="none" style={[styles.keyboardBackdrop, { bottom: insets.bottom }, keyboardBackdropStyle]} />

        {CHAT_KEYBOARD_PANELS.map(panel => (
          <ChatKeyboardPanel
            key={panel.id}
            height={panel.height}
            safeAreaBottom={insets.bottom}
            panelHeight={panelHeights[panel.id]}
            progress={panelProgress[panel.id]}
            active={keyboardMode.type === 'panel' && keyboardMode.id === panel.id}
          >
            <View style={styles.panelContent}>
              <View style={styles.panelHeading}>
                <Text style={styles.panelTitle}>{panel.id === 'emoji' ? '表情' : '快捷短语'}</Text>
                <Text style={styles.panelHint}>点按插入到输入框</Text>
              </View>
              {panel.id === 'emoji'
                ? (
                    <View style={styles.emojiGrid}>
                      {emojis.map(emoji => (
                        <Pressable
                          key={emoji}
                          accessibilityRole="button"
                          accessibilityLabel={`插入${emoji}`}
                          onPress={() => insertText(emoji)}
                          style={styles.emojiButton}
                        >
                          <Text style={styles.emoji}>{emoji}</Text>
                        </Pressable>
                      ))}
                    </View>
                  )
                : (
                    <View style={styles.quickReplies}>
                      {quickReplies.map(reply => (
                        <Pressable
                          key={reply}
                          accessibilityRole="button"
                          accessibilityLabel={`插入快捷短语：${reply}`}
                          onPress={() => insertText(reply)}
                          style={styles.quickReply}
                        >
                          <Text style={styles.quickReplyText}>{reply}</Text>
                        </Pressable>
                      ))}
                    </View>
                  )}
            </View>
          </ChatKeyboardPanel>
        ))}
      </View>
    </View>
  )
}

const styles = StyleSheet.create({
  screen: {
    flex: 1,
    backgroundColor: COLORS.page,
  },
  keyboardClip: {
    flex: 1,
    overflow: 'hidden',
  },
  keyboardContent: {
    flex: 1,
  },
  thread: {
    flex: 1,
  },
  messages: {
    flexGrow: 1,
    justifyContent: 'flex-end',
    paddingHorizontal: 16,
    paddingVertical: 18,
    gap: 12,
  },
  timestamp: {
    alignSelf: 'center',
    marginBottom: 6,
    color: COLORS.secondaryText,
    fontSize: 12,
  },
  message: {
    maxWidth: '84%',
    borderRadius: 16,
    paddingHorizontal: 14,
    paddingVertical: 10,
  },
  incomingMessage: {
    alignSelf: 'flex-start',
    backgroundColor: '#FFFFFF',
  },
  outgoingMessage: {
    alignSelf: 'flex-end',
    backgroundColor: COLORS.primary,
  },
  incomingText: {
    color: COLORS.text,
    fontSize: 15,
    lineHeight: 21,
  },
  outgoingText: {
    color: '#FFFFFF',
    fontSize: 15,
    lineHeight: 21,
  },
  composerDock: {
    backgroundColor: '#FFFFFF',
  },
  safeAreaBottom: {
    backgroundColor: '#FFFFFF',
  },
  keyboardBackdrop: {
    position: 'absolute',
    left: 0,
    right: 0,
    backgroundColor: '#FFFFFF',
  },
  panelContent: {
    flex: 1,
    gap: 14,
    paddingHorizontal: 18,
    paddingTop: 16,
    paddingBottom: 14,
  },
  panelHeading: {
    flexDirection: 'row',
    alignItems: 'baseline',
    gap: 10,
  },
  panelTitle: {
    color: '#202124',
    fontSize: 16,
    fontWeight: '700',
  },
  panelHint: {
    color: '#8A8A8A',
    fontSize: 12,
  },
  emojiGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 12,
  },
  emojiButton: {
    width: 46,
    height: 46,
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: 12,
    backgroundColor: COLORS.panel,
  },
  emoji: {
    fontSize: 24,
  },
  quickReplies: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
  },
  quickReply: {
    minWidth: 112,
    alignItems: 'center',
    borderRadius: 12,
    paddingHorizontal: 16,
    paddingVertical: 11,
    backgroundColor: '#FFFFFF',
  },
  quickReplyText: {
    color: COLORS.text,
    fontSize: 14,
  },
})
