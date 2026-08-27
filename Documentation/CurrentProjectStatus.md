# AI 电话伴侣 V1 当前项目状态

更新时间：2026-08-24

## 一句话结论

V1 的 App 侧主体、核心实时语音链路、安全凭据客户端和本地自动化已经形成完整基线；当前还不能称为“可发布完成”，主要缺口是真机完整 Audio-to-Audio/长通话验收、Search 配额、生产 Token Broker、正式 Apple 分发能力和 TestFlight 用户验证。

## Git 基线

- 项目根目录已经初始化为本地 Git 仓库，默认分支为 `main`。
- 当前尚无提交，也没有配置远程仓库；首次提交和远程推送需要单独确认。
- `.build`、DerivedData、Xcode 用户态文件、测试/归档产物、本地环境文件、`Secrets.xcconfig`、签名材料和日志均被忽略。
- 源码、测试、共享 Xcode Scheme、示例配置和项目文档保留为可跟踪文件。

## 产品与技术边界

- 产品定位：一个固定 TA 的 iPhone 原生电话伴侣，不扩展为多 TA、社区或通用聊天产品。
- 体验优先级：真实电话感 > TA 身份连续性 > Memory / Relationship > 功能数量。
- 平台基线：iOS 17+、Swift 6、SwiftUI、SwiftData、Xcode 工程与 Swift Package 双验证入口。
- 语音边界：业务层只依赖 `RealtimeVoiceProvider`；Gemini Live 的协议、凭据和 Wire 类型限制在 Provider/基础设施层。
- Release 安全边界：App Attest → HTTPS Token Broker → 每通短期凭据；Release 禁止降级使用静态 API Key 或静态 Token。

## 当前实现完成度

| 阶段 | 当前状态 | 仍需证明 |
| --- | --- | --- |
| P0 工程骨架 | App、领域层、服务层、持久化和 Provider 抽象已实现 | 真机文件保护行为 |
| P1 固定 TA 创建 | 四步创建、固定身份、唯一 TA 和持久化已实现 | 真机重启/文件保护复核 |
| P2 Phone-native UI | 联系人、最近通话、拨号盘、假通话闭环和大小屏 Simulator 冒烟已通过 | 真机尺寸与系统交互复核 |
| P3 Gemini Live | 真实握手、24 kHz PCM 输出、输出转写、输入 VAD 和一次 Session Resumption 已有证据 | 真机麦克风→模型→听筒完整双向通话至少 5 分钟 |
| P4 通话行为 | 响铃、首句、打断、沉默、挂断和恢复状态机已实现并有自动化/服务侧证据 | 真机听感、音频停止时延、弱网和系统打断 |
| P5 长通话 | GoAway、Context Compression、恢复状态机和有界音频队列已实现并有压力测试 | 30/60 分钟真机通话、Instruments、温升和电量 |
| P6 Persona/Relationship | 人格冻结、关系演化和防单方面升级已实现 | 至少 5 通真实自然语言验证 |
| P7 Memory | Transcript、Memory、Future Event、Day 1/Day 2 数据链路已实现 | 真实跨日语音的自然回忆和追问 |
| P8 工具调用 | Search/Function Wire 与执行器已实现；当前时间 Function Calling 已真实通过 | Search grounding 受项目配额阻塞，真机同步工具交互仍待测 |
| P9 TestFlight | 隐私清单、数据清理、诊断、App Attest + Broker 客户端和无签名 Archive 基线已实现 | Broker 服务端、正式 App ID/App Attest、签名 Archive、上传和 10～30 人验证 |

## 本次 Git 初始化后的复验

- 本地回归：86 项测试、18 个测试套件通过。
- Release 凭据专项安全回归：7 项测试、1 个测试套件通过。
- Xcode Simulator 生产 SwiftData 路径：92 项测试、19 个测试套件通过。
- Release warnings-as-errors 构建、Debug 静态分析和无签名 iOS Archive 均成功。
- Archive 内的 `Info.plist`、`PrivacyInfo.xcprivacy` 和敏感配置扫描通过。
- 非阻断日志包括未使用 AppIntents 时跳过元数据、无签名构建未执行 bitcode strip，以及一次 Simulator 音频插件注册提示；均未导致测试失败。

## 已记录的真机与 UI 基线

- iPhone SE（第三代）与 iPhone 17 Pro Simulator 已完成核心 UI、拨号、最近通话和持久化冒烟。
- 免费 Personal Team 的 Debug 真机包已有签名构建、安装和启动记录；这不等于 App Attest、Release 或 TestFlight 通过。

本次没有运行真实 Gemini 网络验证；真实 Gemini、真机音频和 TestFlight 必须使用各自独立门禁。

## 当前外部阻塞与风险

1. Search grounding 在握手阶段返回项目侧 quota 错误，应与核心电话和 Function Calling 分开验收。
2. 真机尚未完成双向 Audio-to-Audio、听筒/扬声器/蓝牙、系统打断、前后台、锁屏和 30/60 分钟长通话矩阵。
3. 免费 Personal Team 只适合本机 Debug；正式 App Attest、签名 Archive 和 TestFlight 仍需合适的 Apple Developer/App Store Connect 能力、唯一 Bundle ID 和 App ID capability。
4. 客户端 Broker 安全链路已实现，但生产服务端仍需按 `Documentation/TokenBrokerContract.md` 部署并验证 attestation/assertion、计数器和一次性 challenge。
5. 在签名分发前必须继续确认 Archive 不含长期 Key、静态 Token 或 `Secrets.xcconfig`。

## 推荐下一步

1. 审核当前可跟踪文件后，决定是否创建首次本地提交；不要把被忽略的本地凭据加入 Git。
2. 在现有 Debug 真机包上先完成不依赖 Search 的核心双向通话、音频路由、打断和弱网验收。
3. 配额恢复后单独补 Search grounding，不重复混跑已经通过的核心电话与 Function Calling。
4. 完成 30/60 分钟长通话、Memory/Relationship 跨通话及 Day 1/Day 2 真机故事。
5. 部署生产 Token Broker，再处理正式 Apple 签名、Archive、Organizer Validate、TestFlight 和用户矩阵。

## 证据入口

- `Documentation/DevelopmentStatus.md`
- `Documentation/FinalRegression.md`
- `Documentation/V1CompletionAudit.md`
- `Documentation/RealDeviceVerification.md`
- `Documentation/P9TestFlightChecklist.md`
- `Documentation/TokenBrokerContract.md`
- `Verification/run_local_regression.sh`
- `Verification/run_xcode_regression.sh`
