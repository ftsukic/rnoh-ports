export const CHAT_KEYBOARD_PANELS = [
  { id: 'emoji', height: 280 },
  { id: 'more', height: 240 },
] as const

export type ChatPanelId = typeof CHAT_KEYBOARD_PANELS[number]['id']

export type ChatKeyboardMode
  = | { type: 'closed' }
    | { type: 'keyboard' }
    | { type: 'panel'; id: ChatPanelId }

export function toggleChatPanel(mode: ChatKeyboardMode, id: ChatPanelId): ChatKeyboardMode {
  return mode.type === 'panel' && mode.id === id
    ? { type: 'keyboard' }
    : { type: 'panel', id }
}

export function getChatPanelHeight(id: ChatPanelId) {
  return CHAT_KEYBOARD_PANELS.find(panel => panel.id === id)!.height
}
