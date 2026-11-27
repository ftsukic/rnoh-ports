# rnoh-ports

React Native OpenHarmony（RNOH）第三方库适配集合，目标是在 HarmonyOS 上为常用 React Native 库提供可复用的原生实现，并验证其在 **React Native CLI** 与 **Expo Harmony** 工程中的接入方式。

仓库已纳入首个适配包 [`@ftsukic/rnoh-keyboard-insets`](packages/rnoh-keyboard-insets/README.md)（基于 [`@sdcx/keyboard-insets`](https://github.com/sdcxtech/react-native-troika/tree/master/packages/keyboard-insets) 开发的鸿蒙版适配），当前包版本为 `1.0.0`。它的 README 记录了 RN CLI / RNOH 接入方式以及 API 12–26 分级兼容配置；其他库和版本的支持情况以各包 README 与兼容性记录为准。

## 目标与范围

- 尽量沿用上游 React Native 库的 JavaScript API，Harmony 平台差异收敛在适配层。
- 对需要原生移植的库，集中维护其 RNOH ArkTS、C++、Codegen 和 Harmony 包装代码。
- 对每个包分别验证 RN CLI 和 Expo Harmony；Expo Harmony 验证按需覆盖 CNG 与 Bare 工程。
- 记录上游版本、React Native/RNOH/Expo Harmony 版本、HarmonyOS SDK、DevEco Studio、链接方式和已知限制。
- 适配以包为单位独立版本化；一个包未通过的目标不标记为已支持。

## 兼容性状态

“兼容 RN CLI / Expo Harmony”是逐包验收的目标，不代表仓库中所有包天然适配两个工具链。Harmony 原生模块的链接方式、Expo Harmony 版本和上游依赖都可能影响结果。

| 适配包 | 包声明基线 | RN CLI | Expo Harmony CNG | Expo Harmony Bare | 状态 |
| --- | --- | --- | --- | --- | --- |
| [`@ftsukic/rnoh-keyboard-insets`](packages/rnoh-keyboard-insets/README.md) | 基于 `@sdcx/keyboard-insets` / RN 0.86.3 / RNOH 0.86.1 / HarmonyOS API 12–target 26.0.0 | 包文档提供接入步骤，RN CLI 宿主待验证 | API 17 模拟器已验证探针启动与键盘稳态；API 26 有历史探针数据 | 未验证 | HAR 最低兼容 API 12，API 12 运行与真机逐帧同步待验证 |

新包落地后，请在该包 README 中列出实际验证过的版本和步骤，并更新此表。未实际构建验证的组合应标为“未验证”。

## 仓库布局

```text
rnoh-ports/
├── packages/                  # 每个上游库一个独立适配包
├── apps/                      # Expo Harmony 集成示例；RN CLI 宿主待添加
├── docs/                      # 仓库规范、兼容性与设计记录
├── package.json               # workspace 根配置
└── pnpm-workspace.yaml
```

建议的完整目录结构、包内职责及验证流程见[仓库结构方案](docs/repository-structure.md)。

## 开始使用

### 环境准备

根目录 `package.json` 声明了 Node.js 与 pnpm 版本范围。安装依赖：

```bash
corepack enable
pnpm install
```

构建 Harmony 原生代码还需要与目标版本匹配的 HarmonyOS SDK、DevEco Studio 和设备/模拟器环境。每个适配包应在自己的文档中列出准确版本与构建步骤。

### 使用适配包

具体安装命令和 Harmony 原生链接步骤由每个包的 README 提供。RN CLI 工程按该包声明的 RNOH 接入方式配置；Expo Harmony 工程需使用该包验证过的 Expo Harmony 版本和链接流程。不要仅凭 JavaScript 依赖安装成功推断原生端已经可用。

仓库内的 [Expo Harmony 示例](apps/expo-harmony/README.md)使用 CNG 和 workspace 依赖演示 `@ftsukic/rnoh-keyboard-insets` 的接入，页面提供底部聊天输入框及表情、快捷短语面板。示例沿用 Altron 的 SDK 57/RNOH 0.86.1 工具链；workspace HAR 已按 RNOH 0.86.1 重建。构建与逐帧同步证据见[测量报告](docs/keyboard-sync-validation.md)。

## 贡献适配包

建议按以下顺序推进：

1. 确认上游库名称、目标版本、许可证、原生依赖和需要移植的 API。
2. 新建一个独立包，保留上游 JavaScript API；Harmony 原生实现放在 `harmony/`。
3. 先完成 RN CLI 集成，再验证 Expo Harmony；支持 Expo CNG 或 Bare 的范围要明确记录。
4. 在包 README 中填写版本矩阵、安装/链接步骤、能力差异、权限要求和已知限制。
5. 将通过的真实验证结果写入仓库根目录兼容性表。

具体提交流程和目录约定见[仓库结构方案](docs/repository-structure.md)。

## 参考资料

- [RNOH 第三方库使用与适配文档](https://github.com/react-native-oh-library/usage-docs)
- [Expo Harmony 项目](https://github.com/renbaoshuo/expo-harmony)

## English

`rnoh-ports` is a collection of third-party React Native library ports for React Native OpenHarmony. It currently includes `@ftsukic/rnoh-keyboard-insets` 1.0.0. React Native CLI setup is documented by the package; Expo Harmony CNG probe coverage is recorded for API 17 and earlier API 26 builds. See the validation report for the remaining device and animation checks. See each package README for its verified versions and platform-specific setup.
