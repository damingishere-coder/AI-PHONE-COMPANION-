# Taya 全 App UI/UX 重设计任务

## 背景

当前 App 对外名称为“电话伴侣”，首次创建和三大电话页面主要由默认 SwiftUI 组件组成，品牌识别、信息层级和空状态利用不足。本任务将产品品牌统一为 Taya，并建立一套适用于亮色与深色模式的原生轻奢视觉系统。

## 目标

- 对外品牌名称统一为 `Taya`。
- 重做首次欢迎与四项创建流程，身份、关系和声音均提供三张选择卡片。
- 重做最近通话、联系人、拨号盘、联系人详情、通话和数据隐私页面。
- 生成并替换新的“T 字声纹”AppIcon。
- 保持单 TA、SwiftData、记忆、关系演化、拨号和实时语音行为不变。

## 允许修改范围

- `AIPhoneCompanion/App/**`
- `AIPhoneCompanion/Features/**`
- `AIPhoneCompanion/Presentation/**`
- `AIPhoneCompanion/Assets.xcassets/**`
- `AIPhoneCompanion/Infrastructure/Voice/GeminiLiveWireProtocol.swift`
- `AIPhoneCompanion/Services/DiagnosticsReportBuilder.swift`
- `AIPhoneCompanionTests/**`
- `Config/Info.plist`
- 面向用户的隐私与开发状态文档

## 禁止修改范围

- 不修改 `RealtimeVoiceProvider` 抽象和凭据获取路径。
- 不读取或修改 `Config/Secrets.xcconfig`。
- 不修改 SwiftData Schema，不删除或迁移用户数据。
- 不增加多 TA、账号、社区、付费、头像上传或声音市场。
- 不执行 Git 初始化、commit、push、发布、部署或生产服务操作。

## 已确定实现要求

- 视觉方向为雾白、石墨灰和低饱和鼠尾草绿，完整支持亮暗模式。
- 保留 `male-a`、`female-a` 原始值，新增 `soft-a` 并映射为 Gemini `Achernar`。
- 首次创建仍最终生成同一个 `CreateTARequest`，只在最后一步写入 SwiftData。
- 自定义底部 Tab Bar 不改变三 Tab 信息架构和全屏通话回调。
- 拨号盘继续兼容小屏，并且只有完整匹配固定号码时才允许拨号。
- 图标必须为 1024×1024、sRGB、无 Alpha，沿用现有资产文件名。

## 验收标准

- 主屏幕名称、欢迎页、设置和诊断文案显示 Taya。
- 现有用户数据可直接打开新版主界面，不重新进入首次创建。
- 新建 TA 的预设和自定义答案均正确保存；三种声音生成正确 Provider voiceName。
- 所有页面在 iPhone SE 与大屏 iPhone、亮色与深色模式下无裁切或不可点击区域。
- 清除全部本地数据后回到 Taya 欢迎页。
- 本地与 Xcode 全量回归通过，图标资产门禁通过。

## 测试命令

```zsh
swift test --disable-sandbox --filter TAOnboardingServiceTests
swift test --disable-sandbox --filter GeminiLiveWireProtocolTests
swift test --disable-sandbox --filter DiagnosticsReportBuilderTests
Verification/run_local_regression.sh
Verification/run_xcode_regression.sh
```

## 已知问题与独立验收门槛

- 本地与模拟器通过不等于真实设备麦克风、扬声器和音频路由通过。
- Gemini Live 线上服务、App Attest、Token Broker、签名和 TestFlight 仍需使用真实环境单独验收。
- 当前目录没有 Git 元数据，最终只能按文件清单和静态检查复核范围，无法生成 Git diff 或 commit。
- 本次没有联网声音试听；三种预置声音只在真实通话建立后生效。

## 返回格式

- 修改文件与主要用户体验变化。
- 实际执行的测试命令、通过/失败结果和失败证据。
- 尚未完成的真机、签名、TestFlight 或线上服务验收边界。
