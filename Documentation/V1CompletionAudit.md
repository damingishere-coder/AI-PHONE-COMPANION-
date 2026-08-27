# V1 完成度审计

日期：2026-08-21  
唯一需求基线：`AI电话伴侣_V1最终开发计划_Codex版.md`

本审计区分三种状态：

- **本地已证明**：当前环境存在可重复执行的代码、自动化或静态门禁证据。
- **已实现、待真实证明**：代码路径存在，但需求要求 iOS/Gemini/真机行为，命令行替代证据不足。
- **外部阻塞**：缺少当前环境无法自行获得的工具、账号、凭据或设备。

## V1 完成标准逐项证据

| 需求 | 当前证据 | 审计结论 |
| --- | --- | --- |
| 创建一个固定 TA | 测试覆盖四字段/唯一 TA；Simulator 创建“志明”后杀进程重启仍存在 | Simulator + 真实 SwiftData 已证明 |
| 名字、声音、字母头像、虚拟号码 | 中英文首字母、固定资产和 Day 1 志明故事测试 | 本地已证明 |
| Phone-native UI 完整 | iPhone 17 Pro + iPhone SE Simulator 已检查首次创建、最近通话、联系人/详情、完整号码联想、拨号/通话、隐私页面；SE 遮挡缺陷已修复 | 大/小屏 Simulator 冒烟已证明；真机音频交互待测 |
| Gemini Live Audio-to-Audio | 固定模型真实握手；完整 24 kHz PCM/输出转写；16 kHz 合成用户语音触发 VAD；一次 Session Resumption 后继续输出 | 服务侧主要链路已证明；真机麦克风→模型→听筒完整回路待测 |
| 接通第一句自然 | Ready + 响铃完成后只发送极短“喂？”指令；Simulator 控制器集成测试验证响铃/连接并发及接通后启动音频和首句；Persona 禁止客服开场 | 本地编排已证明；真实模型听感待测 |
| 用户自然打断 | 两次真实服务 VAD 打断约 758～974 ms；Simulator 控制器测试验证 Provider 事件立即清理播放器 | 服务端与本地编排已证明；真机听感和 Player 时延待测 |
| 10 秒沉默自然回应 | `CallBehaviorEngineTests.contextualNudge` | 本地时序已证明；真实生成自然度待测 |
| 3 分钟沉默自然结束 | 先请求告别、3 秒播放窗、用户打断取消的确定性测试 | 本地时序已证明；真实音频待测 |
| 网络中断恢复 | 10 秒状态机、GoAway 测试及控制器使用最新 Session handle 恢复并累计重连次数的 Simulator 集成测试 | 本地逻辑已证明；真实 Wi-Fi/弱网待测 |
| 1 小时架构成立 | 3,600 秒虚拟时钟、Context Compression、10,000 帧有界队列；真实 handle 重连后继续 PCM/转写 | 短恢复已证明；10 分钟连接轮换、30/60 分钟真机压力待测 |
| 跨通话 Persona 稳定 | 冻结区块、身份注入防覆盖、关系历史和反客服约束测试 | 本地已证明；五通真实自然度待测 |
| 记得上一通重要内容 | Day 1/Day 2 集成故事覆盖 Transcript 文件、CallRecord、Memory、FutureEvent；查询检索排除仅共享单字符的无关记忆且不误更新引用时间 | 本地数据链路已证明；真实跨日语音待测 |
| Future Event 跨通话 | pending/completed/expired/cancelled、带日期纯取消不重建 pending、改期唯一替换和自然追问完成测试 | 本地已证明 |
| 关系通过互动发展 | 接受/拒绝/暂缓、三通双向信号、无单方面升级及“这样不太好”否定语境测试 | 本地已证明；真实表达覆盖待测 |
| 关系变化保留旧共同记忆 | 长期验收故事同时验证朋友阶段 Shared Experience、自然进入暧昧和后续 Persona | 本地已证明 |
| 最低限度实时查询 | Search grounding + 同步时间函数 Wire/执行器测试；缺失、错误类型、空值、无效时区均失败关闭；真实 Setup 因 quota 1011 被拒 | 已实现；补足额度后真实 Search/Function 待测 |
| Transcript 不成为核心 UI | Transcript 只在基础设施/数据隐私使用；Simulator 最近通话只显示名字、日期、时长 | 源码与 Simulator 已证明 |
| TestFlight 可供真实用户使用 | Archive Scheme、图标、隐私清单、数据清理、诊断、安全配置、每通 App Attest challenge + assertion + 动态 ephemeral-token broker 客户端已实现 | App ID capability、broker 服务端验证/部署、Apple 签名与真实分发仍外部阻塞 |

## 当前可重复本地门禁

执行：

```bash
Verification/run_local_regression.sh
```

当前结果：

- Swift Package 82/82 自动化测试通过。
- Swift 全量语法、完整 iOS 源码/测试类型检查、Scheme、工程、生产 Info 与 Privacy plist、Asset JSON、AppIcon：通过。
- Xcode 26.6 / iOS 26.5 Simulator `clean test` 87/87，包含 5 项仅 iOS 执行的通话控制器/音频生命周期测试；首次创建、重启持久化、Phone UI、隐私页和无凭据安全失败：通过。
- `Verification/run_xcode_regression.sh`：Simulator 测试、Release Swift 警告即错误、静态分析、无签名 arm64 Release Archive 及包内隐私/配置/密钥扫描全部通过。
- iPhone SE 小屏完整 UI、杀进程重启及真实 SwiftData 文件存在性：通过；iOS 17 Runtime 因 Apple 下载源不可用仍需真机。
- Provider 分层、真实密钥模式、本地 `Secrets.xcconfig` 覆盖路径、broker 重定向拒绝和 Release 静态凭据禁用：通过；Release 模式凭据安全测试 7/7。
- 脚本不覆盖 Simulator 执行、Gemini Live、真机音频或 TestFlight；这些使用独立门禁，不可互相替代。

## 真实完成仍需的外部证据

1. Apple Developer Team、App Store Connect App、正式唯一 Bundle ID、启用 App Attest 的 App ID 和签名身份，用于 production attestation、签名 Archive、Organizer Validate 与上传。
2. iPhone 真机完成音频路由、权限、打断、1～3 声、10 秒、3 分钟、弱网恢复、前后台与锁屏。
3. Gemini 项目启用可用计费/额度；当前开发凭据已通过基础 Live 验证但随后 quota exhausted。生产还需经过认证的 ephemeral-token broker。
4. 按 `Documentation/TokenBrokerContract.md` 部署 Token broker；客户端已强制每通 App Attest challenge/assertion、恢复复用、75 分钟有效期和 HTTPS/no-store 门禁。服务端须验证 attestation/assertion 与计数器，原子消费 challenge，并设置 `uses = 1`、锁定 V1 模型、AUDIO 与 Session Resumption。
5. 多次 30 分钟、至少两次 60 分钟通话，以及真实 Day 1/Day 2 跨日故事。
6. 上传内部 TestFlight，并完成 10～30 人验证。

在这些证据齐全前，P9 和 V1 总目标保持未完成状态。
