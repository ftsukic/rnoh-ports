# 仓库结构方案

本文定义 `rnoh-ports` 适配包集合的目录约定。当前仓库包含 `@ftsukic/rnoh-keyboard-insets` 适配包，以及基于 Expo CNG 的 `apps/expo-harmony` 示例；示例的原生构建与模拟器覆盖见[键盘同步测量报告](keyboard-sync-validation.md)。

## 设计目标

1. **以一个上游库为一个适配单元**：版本、依赖、文档和发布可以独立维护。
2. **共享 JavaScript API，集中 Harmony 实现**：不复制上游 JS 包，只记录必要的源代码补丁。
3. **明确区分宿主验证路径**：RN CLI、Expo Harmony CNG、Expo Harmony Bare 的结果分别记录。
4. **按需增加 Expo 专用适配**：Expo Harmony 能自动链接同一个 RNOH 包时，不另建重复实现；只有配置插件、Expo Modules API 或分发形式确实不同才增加专用层。
5. **版本结论可复现**：每个“支持”结论都附具体工具链版本和真实构建/运行记录。

## 建议目录

```text
rnoh-ports/
├── apps/
│   ├── rn-cli-smoke/                  # RN CLI + RNOH 集成验证宿主
│   ├── expo-harmony/                  # Expo CNG 生成 Harmony 工程后的示例宿主
│   └── expo-harmony-bare-smoke/       # 已有 Harmony 原生工程接入的验证宿主
├── packages/
│   ├── react-native-foo/
│   │   ├── package.json               # 该适配包的 JS 入口、依赖和发布信息
│   │   ├── README.md                  # 安装、版本矩阵、差异与验证状态
│   │   ├── src/                       # 共用 JS/TS 实现或对上游 API 的薄适配
│   │   ├── harmony/
│   │   │   ├── oh-package.json5       # Harmony 包元数据及依赖
│   │   │   └── src/main/
│   │   │       ├── ets/               # ArkTS 模块、组件及包注册实现
│   │   │       └── cpp/               # C++/JSI/Codegen 与 CMakeLists.txt（需要时）
│   │   ├── patches/                   # 对上游依赖的最小补丁（需要时）
│   │   ├── tests/                     # JS、类型或原生单元测试（需要时）
│   │   └── docs/                      # API 覆盖率、接入或故障记录（需要时）
│   └── expo-harmony-foo/              # 仅在需要单独发布 Expo 专用适配时创建
├── docs/
│   ├── repository-structure.md        # 本方案
│   ├── compatibility.md               # 仓库级版本/验收口径
│   └── decisions/                     # 影响多个包的设计决策
├── scripts/                           # 多包共用的维护脚本（出现需求后再建）
├── .github/workflows/                 # CI 与发布工作流（接入自动化后再建）
├── package.json
└── pnpm-workspace.yaml
```

## 包内职责

### `src/`

保存对外 JavaScript/TypeScript API 和跨平台可共享实现。优先保持上游 API 和行为；Harmony 需要的平台分支应集中、可读，并在包文档中说明行为差异。

### `harmony/`

保存该库的 RNOH 原生适配，包括 ArkTS、C++、Codegen 输入以及 Harmony 包配置。生成物与发布产物按包的构建流程管理；不要把需要由消费者构建的源码和生成的 HAR 是否入库混为一谈，应在发布方案中明确。

RN CLI 和 Expo Harmony 若能通过各自的 RNOH 链接/自动链接流程使用同一原生包，就共用这里的实现。RN CLI 是否需要手动链接取决于工程和包版本；不能把某一种链接方式写成对所有版本都成立。

### `patches/`

仅放无法通过独立 Harmony 适配代码解决、且有明确上游版本基线的最小补丁。注明补丁原因、应用方式、上游 issue/提交及移除条件，避免形成未记录的长期分叉。

### 可选 Expo Harmony 专用包

只有在 Expo Harmony 确实需要额外的 Expo config plugin、Expo Modules API 实现或不同发布物时，才创建独立的 `expo-harmony-foo` workspace 包。它应复用或依赖通用适配包，不应复制一份 ArkTS/C++ 实现。若差异很小且不需要独立发布，可留在适配包内部的可选目录。

## 三条验证路径

| 宿主 | 用途 | 每个包需要记录 |
| --- | --- | --- |
| `rn-cli-smoke` | 验证传统 RN CLI/RNOH 原生工程集成 | RN、RNOH、HarmonyOS SDK、链接方式、设备结果 |
| `expo-harmony` | 验证 Expo CNG 生成 Harmony 工程 | Expo SDK、Expo Harmony 版本、RNOH、预构建/自动链接结果 |
| `expo-harmony-bare-smoke` | 验证向已有 RNOH 原生工程集成 Expo Harmony | 同上，并记录原生工程已有配置和冲突处理 |

测试宿主只负责可复现地消费适配包，不承担包本身的实现。若维护成本初期过高，可先采用一个 RN CLI 宿主和一个 Expo Harmony CNG 宿主；只有确实承诺支持 Bare 后再加第三个宿主，并将未覆盖路径标为“未验证”。

## 版本与发布约定

- 每个包固定并公开一个上游基线版本；适配包版本单独管理，不要求整个仓库统一发版。
- `package.json` 声明 JS 侧 peer/runtime 依赖；Harmony 侧依赖在 `oh-package.json5` 中声明，分别记录最低/验证版本。
- 包 README 维护四元版本信息：上游库、React Native/RNOH、Expo SDK/Expo Harmony、HarmonyOS SDK/DevEco。
- 对外 npm 包统一使用 `@ftsukic/rnoh-<slug>`，例如 `@ftsukic/rnoh-keyboard-insets`；Harmony `oh-package.json5` 的模块名及 `harmony.autolinking.ohPackageName` 也使用同一名称。
- 发布前检查 npm 包实际包含 Harmony 源码/配置和必要 HAR，并验证安装后的路径与链接说明一致。

## 建议的验收门槛

1. JavaScript 入口、类型定义和依赖关系在目标 RN 版本下可解析。
2. RN CLI 宿主能够安装、链接、构建并运行核心场景。
3. Expo Harmony CNG/Bare 按承诺范围安装、自动链接或执行明确的手动步骤，并通过原生构建。
4. 包 README 与根兼容性表只列出确实完成的验证；模拟器、真机、操作系统和 SDK 范围如有差异应注明。
5. 上游升级、RNOH/Expo Harmony 升级分别更新兼容性记录，避免用单一“支持 HarmonyOS”标签掩盖版本边界。
