# 集成验证应用

这里存放消费 `packages/` 适配包的 HarmonyOS 宿主工程，用于验证真实安装、原生链接、构建和核心功能。不要在宿主应用中复制包实现。

`expo-harmony/` 是基于 Expo CNG 的 HarmonyOS 示例，参考 Altron `apps/harmony` 聊天页的消息区和底部输入区布局，并通过 workspace 依赖接入 `@ftsukic/rnoh-keyboard-insets`。页面包含表情与快捷短语两个可切换面板。键盘构建及设备验收见[测量报告](../docs/keyboard-sync-validation.md)。当前还没有 RN CLI 宿主。

harmony-api12-keyboard-probe 存放只依赖 ArkUI 和窗口 API 的兼容性探针。

宿主划分和逐包验收口径见[仓库结构方案](../docs/repository-structure.md)。
