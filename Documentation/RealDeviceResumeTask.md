# 免费 Personal Team 真机恢复任务

## 背景

V1 P0–P9 应用侧和本地自动化已经完成。本轮只推进免费 Personal Team 下的真机 Debug 签名、安装和可验证功能；不把免费账户结果当作 TestFlight 或生产 App Attest 验收。

## 目标

1. 使用已登录 Xcode 的 Personal Team 自动管理签名。
2. 注册已连接并受信任的个人 iPhone，生成开发证书和开发描述文件。
3. 使用唯一的本地 Debug Bundle ID 构建、安装并启动应用。
4. 在不暴露凭据的前提下继续真机 P3–P8 验证。

## 允许修改范围

- 被 `.gitignore` 忽略的 `Config/Secrets.xcconfig`
- 本文档及现有真机验收记录
- 为修复实际真机 Bug 所必需的项目内生产代码（由主代理定位、最小修改并回归）

## 禁止修改范围

- 不改变单一固定 TA 的 V1 产品范围
- 不让 Persona、Memory、Relationship、Call Engine 或 UI 依赖 Gemini
- 不降低 Release 的 App Attest + HTTPS Token Broker 安全要求
- 不把 API Key、Token、Apple 账户信息、设备标识或本地密钥文件写入文档或公共配置
- 不使用已在聊天中暴露的 Gemini Key

## 已确定实现要求

- `CODE_SIGN_STYLE` 保持 `Automatic`
- Team ID 和本地 Bundle ID 通过 `Config/Secrets.xcconfig` 注入
- Debug 可使用本地开发凭据；Release 继续强制 Broker
- 免费 Personal Team 的签名、能力和有效期限制必须如实记录

## 验收标准

- Xcode 显示已连接 iPhone 为可用运行目标
- 存在有效的 Apple Development 开发证书
- Xcode 自动生成开发描述文件并成功完成真机 Debug 构建
- 应用成功安装、启动并通过麦克风权限流程
- 可运行的自动化测试全部通过；真实 Gemini 与 App Attest 仅在具备安全凭据和账户能力时标记通过

## 测试命令

- `swift test --disable-sandbox`
- `Verification/run_local_regression.sh`
- `Verification/run_xcode_regression.sh`
- 使用已连接设备的 `xcodebuild ... -allowProvisioningUpdates build`
- 新且未暴露的凭据就绪后：`Verification/run_gemini_live_verification.sh`

## 返回格式

- 完成内容
- 修改文件
- 测试结果
- 已知问题和外部门槛

## 执行结果（2026-08-24）

### 已完成

- Xcode 已登录免费 Personal Team，iPhone 已通过 USB 连接并被识别为可用目标。
- Xcode 已自动生成有效 Apple Development 证书和开发描述文件。
- 发现 Personal Team 不支持 App Attest，已用独立空 entitlement 仅适配本机 Debug。
- Debug 真机构建签名通过，App 安装通过，用户已信任开发者身份，进程启动通过。
- Release 解析结果仍使用正式 `Config/AIPhoneCompanion.entitlements`，未移除 production App Attest。
- 增加隐藏输入的本地 Gemini Key 配置脚本；Key 只写入 Debug，Release 保持为空。
- 用户完成 Google Cloud 条款后重新创建 `WANMOTAI` 开发 Key；Models 真实认证返回 HTTP 200。
- `gemini-3.1-flash-live-preview` 真实通过首轮 24 kHz PCM、输出转写、Session Resumption、16 kHz 合成语音打断和当前时间 Function Calling。
- Search grounding 单独会话仍在握手阶段被 Google 以 WebSocket 1011 `quota exceeded` 拒绝；已确认不是普通 Live 或 Function Calling 故障。
- Gemini Live 验证器支持核心、搜索和函数调用分阶段重试，默认仍执行完整验证。

### 修改文件

- `AIPhoneCompanion.xcodeproj/project.pbxproj`
- `Config/Shared.xcconfig`
- `Config/AIPhoneCompanion.PersonalTeam.entitlements`
- `Config/Secrets.xcconfig`（本机忽略文件）
- `Documentation/RealDeviceResumeTask.md`
- `Documentation/RealDeviceVerification.md`
- `Verification/configure_local_gemini_key.sh`
- `Verification/GeminiLiveSmokeTest/main.swift`
- `Verification/run_gemini_live_verification.sh`
- `Verification/run_local_regression.sh`
- `Verification/run_xcode_regression.sh`

### 测试结果

- Personal Team 描述文件生成：通过
- Debug 真机编译与代码签名：通过
- App 安装：通过
- 开发者身份信任：通过
- App 启动及进程存活：通过
- 本地 Debug：86/86 通过（18 suites，0 失败）
- Release 凭据安全：7/7 通过（0 失败）
- Xcode Simulator：87/87 通过（0 失败）
- Release warnings-as-errors、Debug analyze、Release generic iOS archive：通过
- Archive 敏感配置、API Key 和模型字段检查：通过
- 最终脚本结果：`Full Xcode V1 regression: PASS`
- 新 Key 本地 Debug-only 配置：通过；Release 为空：通过
- Gemini Models 真实认证：HTTP 200 通过
- Gemini Live 核心电话能力：通过（音频、输出转写、用户打断、Session Resumption）
- Gemini Live Function Calling：通过并返回有效语音
- Gemini Live Search grounding：失败（Google 项目侧 WebSocket 1011 quota）
- 分阶段验证器编译：通过；本地回归 86/86、凭据安全回归 7/7：通过
- Search 开关默认启用、显式关闭时保留 Function Calling：自动化通过
- 一次性关闭 Search 的 iOS Debug 真机包签名构建、安装与进程启动：通过

### 已知问题和外部门槛

- 免费 Personal Team 不支持 App Attest，不能完成生产 Token Broker 身份验证。
- 当前 Key 与普通 Live 已可用；Search grounding 的免费项目配额仍待 Google 项目侧生效或后续计费项目验证。已在聊天中暴露的旧 Key 仍不得使用。
- 真机麦克风授权：通过；响铃、双向音频、沉默、自然挂断、断线恢复、长通话、Memory / Relationship 和 Day 1 / Day 2 仍需继续验收。
- TestFlight、正式 App ID、签名 Release Archive 和 production App Attest 仍需付费 Apple Developer Program。

### 非阻断日志

- 模拟器存在 Accessibility 重复类警告。
- 工程未依赖 AppIntents.framework，因此 metadata 提取被正常跳过。
