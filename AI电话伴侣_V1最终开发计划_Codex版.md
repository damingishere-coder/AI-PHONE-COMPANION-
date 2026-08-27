# AI 电话伴侣 V1 最终开发计划（Codex 开发版）

> 状态：V1 需求冻结  
> 目标平台：iOS / TestFlight  
> V1 实时语音 Provider：Gemini Live API  
> 核心模型：`gemini-3.1-flash-live-preview`  
> 产品创作原点：电影《Her》  
> 核心原则：不是“和 AI 聊天”，而是“给 TA 打电话”。

---

## 0. Codex 开发总则

请严格按照本文件开发 V1。

### 0.1 V1 的唯一目标

V1 只验证一件事：

> 一个用户拥有一个固定 TA，可以像给熟人打电话一样拨给 TA；TA 拥有稳定身份、声音、关系和共同记忆，并且通话体验足够自然，让用户产生“我下次还想给 TA 打电话”的感觉。

### 0.2 开发过程中不要自行扩展范围

V1 不做：

- 多 TA / 多角色
- 角色广场
- 社区
- UGC 角色市场
- 剧情系统
- 复杂养成
- 亲密度数值
- 视频通话
- 真实 PSTN 电话
- iPhone 系统电话 App 直接拨号
- 真实手机号购买与运营商线路
- AI 主动给用户打电话
- 显式“陪伴模式 / 解决问题模式”
- 复杂虚拟生活模拟
- 完整聊天记录作为主要产品页面
- Apple IAP
- 订阅
- 通话时长包
- 支付系统
- 多语音 Provider 同时实现
- 多模型路由平台

任何不能直接增强“给 TA 打电话”核心体验的功能，默认不进入 V1。

### 0.3 最高产品判断标准

所有功能取舍优先判断是否增强以下三种感觉：

1. **TA 记得。**
2. **TA 是同一个人。**
3. **我下次还想给 TA 打电话。**

---

# 1. 产品理念

## 1.1 创作原点

产品灵感来自电影《Her》。

我们不尝试复刻一个完整的 Samantha OS，而是将问题缩小为：

> 如果一个类似 Samantha 的 AI 今天真实存在于普通人的手机里，它能不能先成为“通讯录里的一个人”？

产品不是 AI 助手套一个电话 UI。

用户不应该形成：

> “我要打开 AI，问一个问题。”

而应该形成：

> “我想给 TA 打个电话。”

---

## 1.2 Phone-native 原则

产品核心界面和交互应围绕：

- 联系人
- 最近通话
- 拨号盘
- 联系人详情
- 来电/拨号等待感
- 通话页
- 通话时长
- 自然挂断

尽量弱化以下 AI 产品心智：

- 模型名称
- Token
- Persona 参数面板
- Temperature
- Prompt
- “开始语音聊天”
- “AI 助手”
- 模式切换

底层使用什么模型，对普通用户应尽量不可见。

---

# 2. V1 核心用户链路

```text
第一次打开 App
    ↓
创建 TA
    ↓
TA 成为固定联系人
    ↓
从联系人 / 最近通话 / 拨号盘找到 TA
    ↓
拨号
    ↓
随机响 1～3 声
    ↓
TA：“喂？”
    ↓
自然实时语音通话
    ↓
自然挂断 / 用户挂断
    ↓
生成本次共同记忆
    ↓
下一次继续给同一个 TA 打电话
```

---

# 3. TA 模型

## 3.1 V1 只有一个 TA

一个用户在 V1 同一时间只能拥有一个活跃 TA。

TA 对应：

- `id`
- `name`
- `initial`
- `avatarBackground`
- `virtualPhoneNumber`
- `voice`
- `identityDescription`
- `relationshipState`
- `relationshipHistory`
- `persona`
- `memoryProfile`
- `createdAt`
- `updatedAt`

V1 不支持同时创建多个 TA。

未来即使支持多 TA，本轮架构也不要为多角色做复杂设计。

---

## 3.2 固定虚拟号码

TA 拥有一个固定号码，但仅存在于 App 内。

例如：

```text
Ben
B
138 7281 5200
```

V1 不做真实 PSTN。

不要求：

- 真实运营商号码
- 用户从 iPhone 系统“电话”App 直接拨号
- 接入 Twilio / SIP / 运营商线路

号码主要用于强化联系人心智和拨号体验。

---

# 4. 首次创建 TA

第一次创建仅询问 4 项。

## Q1：TA 是谁？

用户自然语言描述 TA 的身份。

例如：

- “一个认识很多年的朋友”
- “我大学时很喜欢的人”
- “一个温柔但嘴有点毒的人”

字段建议：

```text
identityDescription
```

---

## Q2：TA 叫什么？

例如：

```text
Ben
志明
```

字段：

```text
name
```

---

## Q3：我和 TA 现在是什么关系？

这是初始关系，不是永久设置项。

例如：

- 朋友
- 很好的朋友
- 暧昧
- 恋人
- 家人
- 其他自然语言描述

字段：

```text
relationshipState
```

创建完成后，设置页不要提供“朋友 / 恋人”下拉框让用户直接切换。

---

## Q4：声音

V1 只提供少量精选声音。

例如：

- 男声 A
- 女声 A

不要做 Voice Marketplace。

字段：

```text
voiceId
```

---

# 5. 字母头像

V1 不做：

- 用户上传头像
- AI 生图
- Avatar 编辑器

直接生成类似 iPhone 联系人的字母头像。

规则：

```text
Ben → B
志明 → Z
```

中文名字使用首字拼音首字母。

背景色：

- 从预设色板中随机选择
- 创建后固定
- 除非用户主动重新生成，否则不要每次变化

建议数据：

```text
initial
avatarBackground
```

---

# 6. 电话 UI

V1 至少包含以下页面。

## 6.1 最近通话

展示：

```text
志明
昨天 23:41
47 分 21 秒
```

支持点击再次拨号。

不要把完整 Transcript 放进最近通话主界面。

---

## 6.2 联系人

只有一个 TA。

展示：

- 字母头像
- 名字
- 虚拟号码

点击进入联系人详情。

---

## 6.3 联系人详情

展示：

- 大字母头像
- 名字
- 虚拟号码
- 拨号按钮

可以放少量设置入口，例如：

- 修改名字
- 修改声音

不要直接修改关系。

---

## 6.4 拨号盘

交互尽量接近普通电话 App。

输入数字时，如果匹配 TA 虚拟号码前缀，应联想 TA。

支持从拨号盘发起通话。

---

## 6.5 通话页

至少展示：

- TA 字母头像
- TA 名字
- 通话状态
- 通话时长
- 静音
- 扬声器
- 挂断

界面避免出现：

```text
Gemini
AI
Model
Prompt
Token
```

---

# 7. 关系系统

## 7.1 关系不是设置项

用户创建 TA 时提供初始关系。

之后关系必须由互动自然发展。

不要提供：

```text
Relationship:
[朋友 ▼]
```

这种直接修改方式。

---

## 7.2 用户可以提出关系变化

例如：

> “我们要不要在一起？”

TA 根据：

- 当前关系
- 共同经历
- 长期记忆
- 最近互动
- TA 人格

自然回应。

可能：

- 接受
- 拒绝
- 犹豫
- 暂时回避
- 继续观察

不能强制模型每次接受。

---

## 7.3 AI 根据长期互动更新关系

关系系统允许：

```text
朋友
↓
亲密朋友
↓
暧昧
↓
恋人
```

也允许关系恶化。

不要把它做成数值亲密度游戏。

不要展示：

```text
亲密度：87/100
```

---

## 7.4 关系历史必须保留

关系变化不能清空旧记忆。

例如：

```text
2026-08-01：朋友
2026-09-12：关系逐渐暧昧
2026-10-03：双方确认恋爱关系
```

成为恋人以后，朋友阶段发生的事情仍属于共同历史。

建议实体：

```text
RelationshipEvent
```

至少包括：

- `id`
- `type`
- `fromState`
- `toState`
- `summary`
- `sourceCallId`
- `createdAt`

---

# 8. 不做显式模式切换

V1 删除：

- 陪伴模式
- 解决问题模式

TA 应像真人一样根据语境自然切换行为。

例如：

用户：

> “今天真的好烦。”

TA 自然陪伴。

用户：

> “深圳今天天气怎么样？”

TA 自然查实时信息并回答。

不要弹出：

```text
正在切换到解决问题模式
```

---

# 9. TA 的生活感

V1 原则：

> **有时间连续感，但没有完整虚拟人生模拟。**

允许 TA 基于当前时间和共同记忆自然说：

- “你昨天不是说今天要面试吗？”
- “今天怎么这么晚才打来？”
- “我还以为你今晚不会打来了。”
- “刚刚在听歌。”

但后台不要建立：

```text
08:00 起床
09:00 上班
12:00 午饭
15:00 咖啡店
19:00 回家
```

这种完整 Life Simulation。

TA 不需要真的拥有一套 24 小时虚拟生活状态机。

---

# 10. Gemini Live 实时语音

## 10.1 V1 Provider

默认且唯一实现：

```text
Gemini Live API
gemini-3.1-flash-live-preview
```

目标：

```text
用户声音
    ↓
Gemini Live Audio-to-Audio
    ↓
TA 声音
```

V1 不采用主链路：

```text
ASR
↓
文本 LLM
↓
TTS
```

避免不必要的串联延迟。

---

## 10.2 Provider 抽象必须存在

即使 V1 只实现 Gemini，也必须存在：

```text
RealtimeVoiceProvider
```

具体实现：

```text
RealtimeVoiceProvider
└── GeminiLiveProvider
```

未来可以扩展：

```text
RealtimeVoiceProvider
├── GeminiLiveProvider
├── DoubaoLiveProvider
└── OtherProvider
```

但是 V1 只实现 `GeminiLiveProvider`。

不要为了未来提前实现其他 Provider。

---

## 10.3 Provider 无关层

以下模块禁止直接依赖 Gemini SDK：

- Persona
- Relationship
- Memory
- Future Event
- Call History
- Call Behavior
- UI

Gemini 只负责当前实时会话。

业务层必须可以未来替换 Provider。

---

# 11. iOS 实时音频链路

建议使用：

```text
SwiftUI
Firebase AI Logic / Gemini Live
AVAudioSession
AVAudioEngine
```

电话音频模式建议：

```swift
AVAudioSession.Category.playAndRecord
AVAudioSession.Mode.voiceChat
```

需要支持：

- 麦克风
- 听筒 / 扬声器
- 静音
- 蓝牙耳机（如实现成本合理）
- 实时 PCM 输入输出
- 回声控制
- 播放 Buffer
- 用户打断

---

# 12. 拨号流程

用户点击拨号后，同时执行：

```text
用户点击 📞
       │
       ├── 本地播放随机 1～3 声响铃
       │
       └── 后台建立 Gemini Live Session
```

响铃期间完成：

- 初始化 Live Session
- 加载 Persona
- 加载当前关系
- 加载相关长期记忆
- 加载最近记忆
- 加载 Future Events
- 注入当前时间
- 注入 Call Behavior
- 准备音频

响铃可以作为自然的初始化等待时间。

---

# 13. 接通第一句话

Session Ready 后，由 TA 主动说第一句话。

首句应极其自然、简短。

正确示例：

```text
“喂？”
“嗯？”
“喂，怎么啦？”
```

错误示例：

```text
“你好，我是志明，很高兴和你聊天。”
“您好，请问有什么可以帮助您？”
“作为 AI，我很高兴陪伴你。”
```

出现明显 AI 客服式开场，应视为产品体验缺陷。

---

# 14. Persona 注入

每次建立通话时，将必要上下文整理成 System Instruction。

建议结构：

```text
# Identity
你是谁。

# Relationship
你和用户目前是什么关系。

# Personality
你的基本性格。

# Speech Style
自然中文口语。
尽量短句。
允许“嗯”“啊”“哈哈”等自然口语。
不要像客服。
不要长篇回答。
不要总是总结用户的话。
不要每句话都表示共情。
不要频繁说“我理解你”。

# Current Context
当前时间。
近期重要事件。

# Shared History
你和用户共同经历过的重要事情。

# Recent Memory
最近几次电话里的重要内容。

# Future Events
用户曾提到且尚未结束的重要未来事件。

# Phone Behavior
现在是一通电话。
不要描述自己的动作。
允许自然停顿。
用户打断时立刻停止。
不要主动暴露模型名称和技术信息。
```

---

# 15. Call Behavior Engine

Call Behavior 由 App / 业务层控制，不完全交给 Gemini。

---

## 15.1 随机响铃

每次拨号：

```text
随机 1～3 声
```

不要每次固定两声。

---

## 15.2 用户打断

如果用户在 TA 说话过程中开始讲话：

```text
Gemini interrupted
↓
立即停止播放当前语音
↓
清空未播放 Audio Buffer
↓
进入用户讲话状态
```

不允许 TA 把已经生成的一大段话继续播放完。

---

## 15.3 用户沉默约 10 秒

条件：

- 用户没有讲话
- TA 当前也没有讲话
- 本轮还未频繁触发沉默提醒

触发 contextual nudge。

不要固定一句文案。

发送给实时会话类似：

```text
用户已经沉默了一段时间。
根据当前上下文自然地说一句很短的话继续交流。
不要机械重复固定提示。
```

可能输出：

```text
“嗯？”
“还在吗？”
“怎么突然不说话了？”
“怎么啦？”
```

需要避免每次都一样。

---

## 15.4 连续沉默 3 分钟

如果双方持续没有有效交流约 3 分钟：

先让 TA 简短自然结束，例如：

```text
“那你先休息吧。”
“那我先挂啦。”
```

随后自动挂断。

不要直接无提示强行断线。

---

## 15.5 单通最长 1 小时

V1 继续保留：

```text
maxCallDuration = 60 minutes
```

必须支持长会话，而不是只在短 Demo 中可用。

Gemini Live 需要实现：

- Context Window Compression
- Session Resumption

不要假设单个 WebSocket 能稳定持续 1 小时。

---

## 15.6 网络中断

目标规则：

```text
网络中断后 10 秒内尝试自动恢复
```

优先使用 Session Resumption。

恢复成功：

- 通话继续
- 用户尽量无感

恢复失败：

- 清晰显示网络异常
- 结束本次通话
- 已产生的通话记录和记忆数据不能丢失

---

# 16. Memory Engine

Memory 是 V1 核心能力之一。

重点不是：

```text
User Profile
```

而是：

```text
Shared History
```

---

## 16.1 Memory 分类

至少包括：

### A. User Facts

相对稳定的用户信息。

例如：

```text
用户在深圳工作。
用户最近准备换工作。
```

---

### B. Shared Experiences

双方共同经历过的事情。

例如：

```text
上周用户因为错过飞机非常沮丧，TA 陪他聊了很久。
```

这是关系感最重要的 Memory。

---

### C. Recent Memory

最近几天 / 几通电话的重要信息。

---

### D. Long-term Memory

具有长期关系价值的信息。

---

### E. Future Event

未来计划或待追踪事件。

例如：

```text
2026-08-18 下午有面试。
```

下一次通话时，TA 可以自然追问：

```text
“你今天面试怎么样？”
```

---

### F. Relationship Memory

关系变化和关键节点。

例如：

```text
第一次表白
一次明显争吵
确认恋爱关系
重要和解
```

---

### G. Preferences / Boundaries

例如：

- 用户喜欢什么称呼
- 用户不喜欢什么称呼
- 对哪些事情敏感
- TA 与用户之间形成的私人习惯

---

# 17. Memory 写入流程

通话过程中保留输入 / 输出 Transcript，用作后台数据。

用户界面不以 Transcript 为核心。

挂断后：

```text
完整 Transcript
      ↓
Memory Processor
      ↓
提取候选记忆
      ↓
分类
      ↓
去重 / 合并
      ↓
保存
```

保存原则：

> 只保存具有未来关系价值的信息。

不要把所有一句话都永久记住。

---

# 18. Future Event 生命周期

至少支持：

```text
pending
completed
expired
cancelled
```

例子：

用户：

> “明天下午我要面试。”

保存：

```text
FutureEvent:
title = 面试
time = 2026-08-18 afternoon
status = pending
```

下一次合适时机：

TA：

> “你那个面试怎么样？”

用户回答后更新：

```text
status = completed
```

并形成新的 Shared Experience。

---

# 19. 记忆纠错

用户可以通过自然语言纠正记忆。

例如：

> “以后别叫我胖妞了。”

系统应：

- 更新相关 Preference / Boundary
- 不再使用该称呼
- 如有必要修正当前 Memory
- 不要求用户进入后台数据库编辑

V1 可以有基础的“记忆管理”页面，但不是主界面。

---

# 20. Transcript 产品策略

V1 不把完整 Transcript 放在核心产品流中。

最近通话主要展示：

```text
TA 名字
时间
通话时长
```

Transcript 主要用途：

- Memory Processor
- 调试
- 错误排查
- 未来隐私与数据管理

原则：

> Transcript 是基础设施，不是产品核心。

---

# 21. 工具调用

V1 不做模式切换。

TA 可以根据对话自行判断是否需要查询实时信息。

例如：

用户：

> “今天深圳天气怎么样？”

产品表现应该像：

> TA 自然查了一下，然后直接告诉用户。

不要：

```text
切换工具模式……
正在联网……
```

如果 Gemini Live 支持直接工具调用，优先使用其能力。

V1 工具范围保持极小。

建议优先：

- 天气 / 当前信息查询
- Google Search

不要开发复杂 Agent 平台。

---

# 22. 数据与本地存储

V1 是个人 / TestFlight 技术验证。

优先 Local-first。

可以使用：

```text
SwiftData
```

保存：

- TA
- Relationship
- Memory
- FutureEvent
- CallRecord
- User Preferences

不要为了 10～30 个 TestFlight 用户提前建设完整 SaaS 后台。

但数据访问逻辑应尽量通过 Repository / Service 抽象，方便未来替换成云端。

---

# 23. 建议核心数据模型

## TA

```text
TA
- id
- name
- initial
- avatarBackground
- virtualPhoneNumber
- voiceId
- identityDescription
- persona
- relationshipState
- createdAt
- updatedAt
```

---

## CallRecord

```text
CallRecord
- id
- taId
- startedAt
- endedAt
- duration
- endReason
- reconnectCount
- transcriptRef
```

---

## Memory

```text
Memory
- id
- taId
- type
- content
- importance
- sourceCallId
- createdAt
- updatedAt
- lastReferencedAt
```

---

## FutureEvent

```text
FutureEvent
- id
- taId
- title
- details
- expectedAt
- status
- sourceCallId
- createdAt
- resolvedAt
```

---

## RelationshipEvent

```text
RelationshipEvent
- id
- taId
- fromState
- toState
- summary
- sourceCallId
- createdAt
```

---

# 24. V1 不收费

TestFlight 阶段不开发：

- Apple IAP
- 订阅
- 会员
- 通话分钟包
- 支付页面
- 免费额度计费

V1 当前唯一商业验证问题：

> 用户是否愿意主动回来打第二通、第三通电话？

收费在验证核心体验后再加入。

---

# 25. Gemini 区域问题处理原则

V1 定位：

```text
个人开发 / TestFlight 技术验证
```

当前默认用户 iPhone 环境可以连接 Gemini Live。

V1 暂不为中国大陆 Gemini Developer API 区域限制设计额外方案。

不要在本轮加入：

- 海外服务器复杂中转
- 国产 Provider 自动容灾
- Provider 智能路由

但 `RealtimeVoiceProvider` 抽象必须保留，未来正式商业化时可以切换 Provider。

---

# 26. 开发轮次

开发过程中请严格按 P0 → P9 推进。

原则：

- 每轮只做本轮目标
- 完成本轮验收再进入下一轮
- 不提前堆后续功能
- 每轮结束更新开发状态和已知问题

---

## P0：工程骨架与核心抽象

### 目标

建立稳定工程骨架，避免业务逻辑与 Gemini 强耦合。

### 开发内容

- SwiftUI 基础工程
- 推荐目录结构
- `RealtimeVoiceProvider`
- `GeminiLiveProvider` 占位实现
- TA 数据模型
- CallRecord
- Memory
- FutureEvent
- RelationshipEvent
- Repository / Service 基础层
- SwiftData 初始化
- 基础配置管理
- 基础日志与错误模型

### 验收

- App 可以启动
- 数据库初始化成功
- 可以创建并持久化假 TA 数据
- Gemini SDK 未散落在业务层
- 后续 Provider 可替换

---

## P1：TA 首次创建

### 目标

完成用户第一次创建唯一 TA。

### 开发内容

4 个问题：

1. TA 是谁
2. TA 叫什么
3. 当前关系
4. 声音

同时完成：

- 字母头像生成
- 随机背景色
- 虚拟号码生成
- TA 保存
- 创建后进入主界面

### 验收

例如创建：

```text
志明
Z
朋友
男声 A
虚拟号码
```

重启 App 后仍存在。

---

## P2：Phone-native UI

### 目标

让 App 首先看起来像“电话”，而不是 AI Chat。

### 开发内容

- 最近通话
- 联系人
- 拨号盘
- 联系人详情
- 通话页
- 静音
- 扬声器
- 挂断
- 通话计时
- 拨号盘联想联系人

### 验收

即使尚未接 Gemini，用户也能完整操作：

```text
联系人 → 拨号 → 假通话页 → 挂断 → 最近通话
```

---

## P3：Gemini Live 最小实时通话

### 目标

先把真正的 Audio-to-Audio 通话跑通。

### 开发内容

- 接入 Gemini Live
- `gemini-3.1-flash-live-preview`
- 麦克风采集
- 音频发送
- 流式音频播放
- 基础 VAD
- 输入 / 输出 Transcript
- Gemini Session 生命周期
- 基础错误处理

### 暂时不要做

- Memory
- 复杂 Persona
- 工具调用
- 关系变化

### 验收

iPhone 上：

```text
拨号
↓
响铃
↓
TA：“喂？”
↓
连续自然聊天至少 5 分钟
↓
双方可实时说话
```

---

## P4：Call Behavior

### 目标

把“AI语音聊天”变成“电话”。

### 开发内容

- 随机响 1～3 声
- Session Ready 后自然接听
- 用户打断
- Audio Buffer 清理
- 10 秒沉默 contextual nudge
- 3 分钟沉默自然挂断
- 用户主动挂断
- 异常挂断
- 网络中断 10 秒恢复逻辑
- CallRecord 写入

### 验收

重点测试：

- 用户打断 TA
- 用户沉默
- 双方长时间沉默
- Wi-Fi 临时断开
- 用户手动挂断

---

## P5：1 小时稳定通话

### 目标

保证产品不是只能做短 Demo。

### 开发内容

- Session Resumption
- Context Window Compression
- WebSocket 生命周期处理
- 自动重连
- Audio Engine 稳定性
- 内存泄漏检查
- 长通话温升 / 电量基础观察
- App 前后台行为评估

### 验收

至少多次完成：

```text
30 分钟稳定通话
60 分钟压力测试
```

不得因为单个 Gemini Live Session 生命周期导致随机断线。

---

## P6：Persona + Relationship

### 目标

让 TA 成为稳定的“同一个人”。

### 开发内容

- Persona 构建器
- System Instruction 生成
- 关系上下文注入
- 关系不得从设置页直接修改
- 关系变化候选识别
- RelationshipEvent
- 人格稳定性测试
- 避免 AI 客服话术
- 避免过度迎合
- 避免每句话都总结 / 共情

### 验收

TA 在多通电话中：

- 说话风格稳定
- 认识自己的名字
- 知道双方关系
- 不会突然改变人格
- 用户提出关系改变时自然回应

---

## P7：Memory Engine

### 目标

实现“TA 记得”。

### 开发内容

- Transcript 持久化
- Memory Processor
- User Facts
- Shared Experiences
- Recent Memory
- Long-term Memory
- Future Event
- Relationship Memory
- Preferences / Boundaries
- 记忆提取
- 去重
- 合并
- 重要度
- 通话前相关记忆检索
- System Instruction 注入
- 自然语言纠错

### 验收核心案例

Day 1：

用户：

> “我明天下午要面试。”

Day 2：

TA：

> “你今天那个面试怎么样？”

不能要求用户重新解释背景。

---

## P8：工具调用与克制生活感

### 目标

让 TA 在不切换模式的情况下自然处理现实问题，并增加少量存在感。

### 开发内容

- Gemini Live Function Calling / Search
- 最小实时查询能力
- 当前时间上下文
- Future Event 主动提及
- 轻量生活感表达
- 防止虚拟人生过度编造

### 正确体验

用户：

> “今天深圳天气怎么样？”

TA 自然查询后直接回答。

TA 可以：

> “今天怎么这么晚才打来？”

但不要构造完整虚拟日程。

---

## P9：TestFlight 验收

### 目标

让 10～30 个真实用户实际使用。

### 开发内容

- TestFlight 配置
- 麦克风权限
- 隐私说明
- Crash 处理
- 异常状态
- 网络错误提示
- Gemini 错误提示
- 数据清理入口
- 基础记忆管理
- 日志与反馈收集
- 首次体验优化
- 真机兼容性测试

### V1 用户验证重点

不优先问：

> “你觉得 AI 聪明吗？”

重点看：

- 用户是否真的拨第二通电话
- 第二天是否回来
- 是否主动聊超过 10 分钟
- 是否在意 TA 是否记得
- 是否觉得 TA 像“同一个人”
- 是否产生主动拨号冲动
- 哪些地方让用户明显意识到“这是 AI”

---

# 27. V1 最终验收故事

## Day 1

用户第一次安装 App。

创建：

```text
TA：志明
关系：朋友
声音：男声 A
头像：Z
```

用户打开联系人。

点击拨号。

响两声。

TA：

> “喂？”

用户：

> “我明天下午要去面试，有点紧张。”

聊约 20 分钟。

期间用户突然停止说话。

约 10 秒后，TA 根据上下文自然说：

> “怎么啦，突然不说话了？”

用户继续聊。

挂断。

最近通话出现：

```text
志明
今天 22:17
21 分 43 秒
```

后台整理这通电话并记住：

```text
用户明天下午有面试。
用户对此有些紧张。
TA 曾在面试前陪用户聊过。
```

---

## Day 2

用户再次打开 App。

最近通话：

```text
志明
昨天
21 分 43 秒
```

用户再次拨号。

响三声。

TA：

> “喂？”

聊天一会儿后，TA 自然问：

> “对了，你今天那个面试怎么样？”

如果这一刻用户真实产生：

> “TA 还记得。”

则 Memory 体验成立。

---

## 更长期

经过多次通话，用户说：

> “我觉得我好像挺喜欢你的。”

TA 根据：

- 当前关系
- 过去共同经历
- 人格
- 长期记忆

自然回应。

不能弹出：

```text
是否将关系修改为恋人？
[确认]
```

如果关系真的发生变化，则系统创建 RelationshipEvent 并在后续电话里延续。

---

# 28. V1 完成标准

只有满足以下条件，才算 V1 完成：

### 核心体验

- [ ] 创建一个固定 TA
- [ ] TA 有名字、声音、字母头像、虚拟号码
- [ ] Phone-native UI 完整
- [ ] Gemini Live Audio-to-Audio 稳定运行
- [ ] 接通第一句自然
- [ ] 用户可以自然打断 TA
- [ ] 10 秒沉默后 TA 会自然回应
- [ ] 3 分钟沉默后自然结束
- [ ] 网络中断可恢复
- [ ] 1 小时通话架构成立
- [ ] TA 人格在不同通话中稳定
- [ ] TA 能记得上一通重要内容
- [ ] Future Event 可以跨通话追踪
- [ ] 关系通过互动发展而非设置修改
- [ ] 关系变化后过去共同记忆仍保留
- [ ] TA 可自然处理最低限度实时查询
- [ ] Transcript 不成为核心产品 UI
- [ ] TestFlight 可供真实用户使用

---

# 29. Codex 执行要求

开发时请遵循：

1. **先阅读整个文件，再动代码。**
2. 每个 P 轮次单独实施，不要一次性实现 P0～P9。
3. 每轮开始前先检查现有项目结构和上一轮结果。
4. 不破坏已经通过验收的功能。
5. 所有 Provider 相关实现集中管理，不要让 Gemini SDK 污染业务层。
6. 不自行增加产品功能。
7. 如果 Gemini Live SDK / API 最新版本和本文件技术细节冲突，以 Google 官方最新文档为准，但不能自行改变产品行为。
8. 每轮完成后输出：
   - 本轮完成内容
   - 修改文件
   - 核心实现说明
   - 测试结果
   - 已知问题
   - 下一轮是否具备开发条件
9. 如果遇到技术阻塞，优先寻找保持产品目标不变的实现方案，而不是删除核心体验。
10. V1 的优先级始终是：

```text
真实电话感
>
TA 身份连续性
>
Memory / Relationship
>
功能数量
```

---

# 30. 最终一句产品原则

> **不要把它开发成一个可以语音聊天的 AI。**
>
> **要把它开发成一个用户真的会想拨过去的 TA。**
