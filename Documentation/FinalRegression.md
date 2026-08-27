# V1 最终回归记录

日期：2026-08-21

## 自动化结果

- `Verification/run_local_regression.sh`：通过；其中 `swift test --disable-sandbox` 为 86/86。
- Swift Package Release 模式凭据安全回归 7/7：Release 默认强制 App Attest broker，静态 API Key/ephemeral token 不可降级使用。
- Xcode 26.6（17F113）在 iPhone 17 Pro / iOS 26.5 Simulator 执行 `clean test`：87/87；真实 SwiftData、Swift Testing 宏和 Swift 6 complete strict concurrency 均通过。
- Simulator 可视化冒烟：完成“志明 / 朋友 / 男声 A”首次创建，联系人与隐私页面正常；杀进程重启后直接回到电话首页且 TA 仍存在。无 Gemini 凭据拨号只显示可理解的配置提示，不泄漏 URL/供应商错误；挂断后最近通话落库。
- 无签名 Release Archive 成功：arm64、最低 iOS 17、AppIcon、`PrivacyInfo.xcprivacy`、后台音频、麦克风说明和 `gemini-3.1-flash-live-preview` 均进入产物；Key/Token 均为空，未发现 `.env`、Secrets 或 Google API Key。
- `Verification/run_xcode_regression.sh`：87 项 Simulator 测试、Release Swift 警告即错误、Xcode 静态分析、iPhoneOS Archive 和包内安全检查全部通过。Xcode 对未使用 App Intents 的元数据跳过提示属于工具信息，不是源码告警。
- 增加 iPhone SE（第三代）小屏可视回归：四步创建、联系人/详情、拨号盘、完整 11 位号码联想、无凭据通话页、挂断、最近通话和杀进程重启持久化均通过。过程中发现拨号按钮被 Tab Bar 遮挡，已在 `DialPadView` 按可用高度采用紧凑布局并完成复测。
- Apple 当前 Xcode 下载源不提供 iOS 17.5/17.7 Simulator Runtime；最低部署目标仍由 iOS 17 编译门禁覆盖，iOS 17 运行表现保留到真机矩阵，不冒充已验证。
- 独立 `V1AcceptanceStoryTests` 完成：固定志明 / 朋友 / 男声 A / Z / 固定号码；两声与三声取值；10 秒沉默动作；Day 1 Transcript 文件、CallRecord、面试、紧张、陪伴记忆；Day 2 Instruction 延续身份并带入事件；回答后事件 completed 并形成新共同经历；长期关系自然进入暧昧后仍保留朋友阶段共同记忆。
- 1 小时虚拟时钟、10,000 音频帧有界队列、断线恢复、Session Resumption Wire、Persona/Relationship、工具调用、数据清理均包含在全量回归中。
- 修复跨通 Memory 合并后重试重复增加重要度、Future Event 改期产生双 pending、仅有开场问候却误写共同陪伴、静音只依赖 Audio Engine、音频恢复丢失控制状态、旧 WebSocket 错误击穿新恢复连接、原始底层错误进入 UI/烟雾测试、非 UUID Transcript 引用、畸形 PCM 越界风险和响铃一次计数内出现双脉冲。
- `Secrets.xcconfig` 现在可实际覆盖 Key/Token、Bundle ID 和 Team，不再被 target 的空构建设置遮蔽。
- `Verification/run_gemini_live_verification.sh` 真实通过指定模型握手、完整 24 kHz PCM + 输出转写、Session Resumption 与 16 kHz 合成用户语音打断；两次成功打断约 758～974 ms。凭据仅存在于进程环境，源码/产物扫描无泄漏。
- 2026-08-24 新 `WANMOTAI` Key 的 Models 认证返回 HTTP 200；Live 核心电话能力再次沿执行路径通过，当前时间 Function Calling 单独真实通过。Search grounding 单独会话仍由 Google 在握手阶段以 WebSocket 1011 quota 拒绝。
- Gemini Live 验证器新增核心、Search、Function Calling 分阶段重试开关，默认仍完整执行；本地 Search 开关默认启用，显式关闭只移除内建 Search、不影响 Function Calling。Swift 构建、本地 86/86 和凭据安全 7/7 回归通过。
- 为隔离当前 Google Search quota，已生成一次性 `REALTIME_VOICE_SEARCH_ENABLED=NO` 的 Debug 真机包；签名校验、覆盖安装和进程启动通过。共享/Release 默认仍为 `YES`，P8 Search 真实验收状态不变。
- 修复官方明确无顺序保证的输出转写与 `turnComplete` 竞争：Provider 延迟收敛轮次边界，新增迟到输出转写回归。
- 补齐 TestFlight 动态凭据客户端安全闭环：Provider 每通电话先经 App Attest 一次性 challenge 完成新 key attestation 或已注册 key assertion，再从 HTTPS broker 获取受约束 ephemeral token；恢复期间只复用本通 token，客户端拒绝短有效期、不安全端点、无效 challenge 和缓存响应。Debug/Release entitlement 分别锁定 development/production；服务端契约见 `Documentation/TokenBrokerContract.md`。
- 加固凭据边界：broker 网络层禁止重定向并校验最终响应 URL；Release 构建在代码级强制 broker，误配的静态 API Key/ephemeral token 也不会被使用；补测过期/畸形 challenge、App Attest key/proof 失败和单次 key 轮换。
- 修复最终复核缺口：查询式 Memory 不再以共享单字符判定相关；“明天的面试取消了”不再重建 pending；当前时间函数缺失/错误类型/空参数 fail-closed；系统禁止恢复音频时清理 Engine 并产生 `audioFailure`；关系回复“这样不太好”不再因包含“好”误接受。
- 新增 5 项 iOS 通话编排测试，实际覆盖响铃与连接并发、连接后启动音频和首句、Provider 音频/打断路由、最新 Session Resumption handle 恢复、音频失败记录及无凭据安全失败。
- 全量 Swift 语法、完整 iOS 源码/测试类型检查、Xcode 工程 plist、生产 Info.plist、Privacy Manifest、Asset JSON 和 AppIcon 属性：通过。
- Persona、Memory、Relationship、Call Engine、UI 供应商名称扫描：无结果。
- 源码与受追踪配置的真实密钥模式扫描：无结果。

## 未能执行的真实回归

以下不能标记通过：

- 已签名 Archive、Organizer Validate 和 TestFlight 上传。
- 真机麦克风到模型再到听筒的完整 Audio-to-Audio、Search 与 Function Calling。真实握手、音频输出、输入 VAD 打断和一次服务端 Session Resumption 已通过，不再列为全空白。
- 真机 AVAudioSession、麦克风权限、听筒/扬声器/蓝牙、来电打断、锁屏和前后台。
- 多次 30 分钟及 60 分钟压力通话、Leaks/Allocations、温升、电量。
- P6 五通真实人格/关系自然度。
- P7 真实跨日 Day 1 / Day 2 故事。
- 10～30 人 TestFlight 行为验证。

原因：开发凭据和普通 Gemini Live 已可用，但 Search grounding 仍返回项目侧 quota；生产分发仍需部署 App Attest 验证和 ephemeral-token 签发服务。免费 Personal Team 的签名身份和描述文件可用，最新通用 iOS Debug 包已完成签名构建、真机安装与启动；麦克风和真实通话故事仍需在设备上继续验收。付费 Apple Developer / App Store Connect 仍是 TestFlight 外部门槛。

真实验收必须继续使用：

- `Documentation/RealDeviceVerification.md`
- `Documentation/P5LongCallVerification.md`
- `Documentation/P6PersonaRelationshipVerification.md`
- `Documentation/P7MemoryVerification.md`
- `Documentation/P8ToolsVerification.md`
- `Documentation/P9TestFlightChecklist.md`
- `Documentation/V1CompletionAudit.md`
