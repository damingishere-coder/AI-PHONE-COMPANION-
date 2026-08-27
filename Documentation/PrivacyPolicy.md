# Taya V1 隐私说明（TestFlight 草案）

更新日期：2026-08-21

Taya V1 是个人开发的 TestFlight 技术验证。V1 不包含广告、追踪、付费、账号体系、社区或多 TA。

## 数据如何使用

- 麦克风音频会在通话期间发送给配置的实时语音服务，用于识别语音并生成音频回答。
- 当用户询问天气、新闻等实时信息时，相关问题可能由实时语音服务使用搜索能力处理。
- 输入/输出 Transcript、Memory、Future Event、Relationship Event 和通话记录保存在用户设备本地，用于跨通话连续性、错误排查和用户主动的数据管理。
- 最近通话主界面只展示 TA、时间和时长，不把 Transcript 作为聊天产品展示。

第三方实时语音服务对传输数据的处理受其服务条款和隐私政策约束。提交 TestFlight 前，测试负责人必须在 App Store Connect 中按实际服务配置填写隐私标签，不能只依赖本文件或 `PrivacyInfo.xcprivacy`。

## 日志与反馈

- App 使用系统日志记录不含对话内容的生命周期状态。
- 用户主动分享的诊断文本只包含 App/系统版本、通话次数、重连次数和失败通话数量。
- 诊断文本不包含音频、Transcript、Memory 内容、TA 身份描述、API Key 或 ephemeral token。
- TestFlight 自身可能按照 Apple 的规则收集崩溃和使用诊断。

## 本地文件保护

- Transcript 使用 opaque reference 保存到 Application Support。
- iOS Transcript 文件设置为首次解锁前受保护。
- 本地路径拒绝 `..` 等路径穿越引用。

## 用户控制

用户可以在“最近通话 → 数据与隐私”中：

- 查看并逐条删除已整理的 Memory。
- 通过自然语言纠正称呼和边界。
- 一次清除固定 TA、通话记录、Transcript、Memory、Future Event 和 Relationship Event。

全部清除不可撤销，完成后 App 回到首次创建 TA。

## 安全配置

- 长期 API Key、ephemeral token 和 Apple 签名信息不得提交 Git。
- 本地开发配置放在被忽略的 `Config/Secrets.xcconfig` 或进程环境变量中。
- 面向 TestFlight 的 client-to-server Live API 按官方建议应使用后端签发的短期受约束 ephemeral token，不应把长期 API Key 打进安装包。
