# Taya Mac-first 双平台实施任务

日期：2026-08-27

## 背景

当前 `main` 基线为 `55eb8dc`。iOS App、SwiftData、Gemini Live Provider、通话状态机、Persona、Relationship、Memory 与本地回归已经存在，但还没有原生 macOS App、真实 Mac 麦克风/扬声器链路或 Mac 生产路径验收。

## 目标

1. 保留现有 iOS target 和 Release 安全边界。
2. 新增原生 `TayaMac` target，提供桌面原生布局和完整本地 SwiftData 体验。
3. 建立共享 `TayaAppEnvironment`、音频能力模型和平台音频工厂。
4. 在 Mac 上实现真实 16 kHz 麦克风输入、24 kHz 模型音频播放、打断、恢复和通话记录。
5. 建立可重复的 macOS build、test、analyze、无凭据 fail-closed 和产物敏感信息扫描门禁。

## 允许修改范围

- `AIPhoneCompanion/**`
- `TayaMacApp/**`
- `TayaMacTests/**`
- `TayaMacUITests/**`
- `AIPhoneCompanion.xcodeproj/**`
- `Config/**` 中非敏感共享配置、Mac plist 与 entitlement
- `AIPhoneCompanionTests/**`
- `Verification/**`
- `Documentation/**`
- `Package.swift`

## 禁止修改范围

- 不读取、提交、打印或重写 `Config/Secrets.xcconfig`、`.env`、Key、Token、Cookie、签名私钥或描述文件。
- 不删除或降低 iOS Release 的 App Attest → HTTPS Broker → ephemeral token 安全要求。
- 不把 Mac 本机 Debug 的静态凭据带入 Release、Archive 或可分发产物。
- 不把 Simulator、CLI、合成音频或 Mock 结果写成真实麦克风、扬声器、自然听感或 TestFlight 通过。
- 不实现 Search、CloudKit、Mac 对外分发、App Store、TestFlight 或生产 Broker 服务端。

## 已确定实现要求

- iOS 与 macOS 使用独立 App target、Info.plist 和 entitlement；共享业务源码和 SwiftData Schema。
- Mac 最低系统为 macOS 14，使用 SwiftUI `NavigationSplitView`、App Sandbox、音频输入和网络客户端权限。
- `RealtimeAudioService` 继续作为业务边界；新增 capabilities 与 factory，控制器不得直接实例化 iOS 音频实现。
- Mac 音频通过 `AVAudioEngine` 采集系统默认输入、转换为 16 kHz/16-bit/mono，并播放 24 kHz/16-bit/mono 返回音频。
- macOS 不显示听筒/扬声器覆盖控制；输出设备由系统管理，静音、挂断和播放打断仍可用。
- Mac Debug 默认关闭内建 Search；无凭据和 Release 静态凭据必须 fail-closed。
- 每个已开始的通话都必须有明确结束语义；准备失败、Provider 失败和音频失败不得静默丢失 CallRecord。

## 验收标准

- `main` 不被重写，所有改动位于 `codex/mac-first-taya`。
- 现有 Swift Package、本地凭据安全和 iOS Xcode 回归继续通过。
- `TayaMac` Debug/Release build、analyze 和无签名 Archive 通过，产物不含真实凭据。
- macOS 单元测试覆盖音频 capabilities、工厂、组合根、通话失败落库和平台 UI 分支。
- 无凭据启动/拨号给出可理解错误，不建立网络连接、不泄露底层 URL 或供应商错误。
- 真实 Gemini、麦克风、扬声器、5/20 分钟通话、五通人格关系与 Day 1/Day 2 只在用户参与后单独记录。

## 测试命令

```sh
./Verification/run_local_regression.sh
./Verification/run_xcode_regression.sh
./Verification/run_macos_regression.sh
xcodebuild -project AIPhoneCompanion.xcodeproj -scheme TayaMac -destination 'platform=macOS' build
```

真实 Gemini 验证只使用被忽略的本机配置，并默认关闭 Search；执行时不得把凭据放入命令参数、日志或报告。

## 返回格式

- 完成内容与实际文件
- 当前 commit 与分支
- 本地、iOS、macOS 自动化结果
- 真实 Mac 验收中已证明与未证明的项目
- 外部阻塞和下一步人工操作
