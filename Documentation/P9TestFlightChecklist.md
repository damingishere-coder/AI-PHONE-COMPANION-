# P9 TestFlight 发布与真机验收清单

## 当前自动化基线

- 本地回归脚本：通过；Swift Package 回归 82/82。
- V1 Day 1 / Day 2 集成故事：通过确定性数据验收。
- Xcode 26.6 / iOS 26.5 Simulator `clean test`：87/87；Swift 6 strict concurrency 通过。
- iOS 通话控制器集成测试：响铃/连接并发、首句、播放/打断、Session Resumption 恢复、音频失败 CallRecord 和无凭据安全路径通过。
- Simulator 首次创建、重启持久化、Phone UI、隐私页和无凭据安全失败：通过。
- 无签名 Release Archive：通过；包内配置/隐私/空凭据/密钥扫描通过。
- `Verification/run_xcode_regression.sh`：完整通过；包括 Release Swift 警告即错误与 Xcode 静态分析。
- iPhone SE（第三代）/ iOS 26.5 Simulator 小屏完整 UI 冒烟：通过；拨号按钮遮挡缺陷已修复并复测。
- Xcode 工程与 Privacy Manifest plist：通过。
- AppIcon：1024×1024、无 alpha。
- 供应商分层扫描、源码密钥扫描：通过。

这些结果不等于真机音频、签名分发或 TestFlight 通过。

## 发布前外部条件

- [x] 安装 Xcode 26.6，并将 `xcode-select` 切换到 `/Applications/Xcode.app`。
- [ ] 用户提供 Apple Developer Team 权限。
- [ ] 在 App Store Connect 创建 App，并确认唯一 Bundle ID；当前占位为 `com.aiphonecompanion.app`，本机通过 `APP_BUNDLE_IDENTIFIER` 覆盖。
- [ ] 在正式 App ID 启用 App Attest capability；Debug 使用 development、Release/TestFlight 使用 production 环境。
- [ ] 通过被忽略的 `Secrets.xcconfig` 设置 `APPLE_DEVELOPMENT_TEAM`，保持 Automatic Signing。
- [ ] 提供 Privacy Policy 公网 URL，并按真实 Gemini/搜索配置完成 App Privacy 问卷。
- [ ] 提供 Gemini 计费项目。
- [x] 客户端支持按 `Documentation/TokenBrokerContract.md` 每通执行 App Attest challenge + attestation/assertion、校验 75 分钟有效期，并通过 `BidiGenerateContentConstrained?access_token=...` 建立会话；恢复复用本通 token，下一通重新获取。
- [x] App Attest key 持久化、失配单次轮换、不支持设备/生成或证明失败 fail-closed、无效/过期 challenge、可缓存响应和重定向拒绝均有自动化覆盖。
- [x] Release 在代码级强制 broker；即使误配静态 API Key 或 ephemeral token，也不会降级使用。Release 模式凭据安全回归 7/7。
- [ ] TestFlight 分发不得嵌入长期 API Key。按 [Gemini ephemeral token 官方说明](https://ai.google.dev/gemini-api/docs/live-api/ephemeral-tokens) 部署最小 token broker，并按 Apple App Attest 服务端流程验证 attestation、assertion、App ID 和计数器。
- [ ] 每次拨号由经过认证的后端获取短期、`uses = 1`、锁定 `gemini-3.1-flash-live-preview` + AUDIO + Session Resumption 的 token。
- [ ] `newSessionExpireTime` 保持约 1 分钟；`expireTime` 必须覆盖 60 分钟通话和恢复余量（建议至少 75 分钟，且遵守官方小于 20 小时的上限）。同一通话在 `expireTime` 内通过 Session Resumption 重连可复用该 token；下一通电话重新获取。

本地开发可将 `Config/Secrets.xcconfig.example` 复制为被 Git 忽略的 `Config/Secrets.xcconfig`；这只适用于开发真机验证，不能让长期 Key 在分发包中变安全。

## Xcode 构建门禁

当前可重复执行：

```bash
Verification/run_xcode_regression.sh

xcodebuild -project AIPhoneCompanion.xcodeproj \
  -scheme AIPhoneCompanion \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  clean test

xcodebuild -project AIPhoneCompanion.xcodeproj \
  -scheme AIPhoneCompanion \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  archive -archivePath /tmp/AIPhoneCompanion.xcarchive
```

- [x] Swift 6 strict concurrency 无错误。
- [x] Release Swift 编译警告按错误处理并通过；Xcode 静态分析通过。
- [x] Asset Catalog / AppIcon 构建通过。
- [x] `PrivacyInfo.xcprivacy` 出现在无签名归档中。
- [x] 无签名 Release 包内没有 `Secrets.xcconfig`、`.env` 或长期 API Key，Key/Token 字段为空。
- [x] 源码与 Release build setting 将 App Attest 环境解析为 production；Debug 解析为 development。
- [ ] 已签名 Archive / TestFlight 产物中实际嵌入 production App Attest entitlement（需正式 App ID capability、Team 与签名）。
- [ ] Organizer Validate App 通过。
- [ ] 上传内部 TestFlight 并处理 Export Compliance。

## 真机兼容性矩阵

至少覆盖一台小屏和一台近期设备：

Simulator 已覆盖 iPhone SE（第三代）与 iPhone 17 Pro；Apple 下载源当前不提供 iOS 17.5/17.7 Runtime。下表仍只记录真机结果，不能用 Simulator 替代。

| 设备 / 系统 | 首次权限 | 听筒 | 扬声器 | 蓝牙 | 后台/前台 | 结果 |
| --- | --- | --- | --- | --- | --- | --- |
| iPhone，iOS 17.x | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 |
| iPhone，iOS 18.x 或更高 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 |

逐项完成：

- [ ] 第一次拨号在响铃前请求麦克风权限；拒绝后显示可理解错误且不崩溃。
- [ ] 1～3 声响铃、首句“喂？”、用户打断、10 秒沉默、3 分钟告别。
- [ ] 飞行模式/弱网下 10 秒恢复与失败提示。
- [ ] 来电、Siri、耳机插拔、蓝牙切换、锁屏和前后台。
- [ ] 30 分钟多次与 60 分钟压力通话、Session Resumption、温升、电量、Leaks/Allocations。
- [ ] P6 至少 5 通人格/关系验收。
- [ ] P7 真实跨 Day 1 / Day 2 Memory 验收。
- [ ] P8 深圳天气、当前新闻、伦敦时间和查询失败。
- [ ] Memory 单条删除和全部数据清除后文件/数据库均不可恢复。

## 10～30 人 TestFlight 观察

反馈重点：

- 是否主动拨第二通、第二天是否回来。
- 是否自然聊超过 10 分钟。
- 是否在意 TA 记得，以及是否像同一个人。
- 是否产生主动拨号冲动。
- 哪些瞬间明显暴露“这是 AI”。

V1 不加入收费、社区、角色广场、多 TA 或增长功能来改善这些指标。
