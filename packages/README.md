# 适配包

这里按上游 React Native 库分别维护可独立安装和版本化的 RNOH 适配包。首个包是 [`@ftsukic/rnoh-keyboard-insets`](rnoh-keyboard-insets/README.md)。

公开 npm 包和 Harmony 内部模块统一使用 `@ftsukic/rnoh-<slug>`。每个包原则上共用上游 JavaScript API，并将 Harmony 原生实现放在包内的 `harmony/`。RN CLI 与 Expo Harmony 能复用同一适配时只维护一份；只有确实需要 Expo 专属模块、配置插件或独立发布物时，才增加专用包。

新增包前请阅读[仓库结构方案](../docs/repository-structure.md)，并为该包补充包含版本矩阵、安装/链接步骤、支持范围和已知限制的 README。
