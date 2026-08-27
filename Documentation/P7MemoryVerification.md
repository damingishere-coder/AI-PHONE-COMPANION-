# P7 Memory Engine 真实验收

自动化验证 Memory 数据链路和确定性状态变化；“TA 还记得”的自然程度必须在相同 TA、真实 Gemini Live 和真机上跨两天验收。

## Day 1

固定 TA 为“志明”，关系为“朋友”。拨号后说：

> 我明天下午要去面试，有点紧张。

继续自然聊几分钟并挂断。验收本地数据：

- `CallRecord.transcriptRef` 指向可读取的本地 JSON；最近通话 UI 不展示完整 Transcript。
- `FutureEvent(title: 面试)` 为 `pending`，时间落在次日下午。
- 有一条包含面试和紧张的 Recent Memory。
- 有一条“TA 曾在面试前陪用户聊过”的 Shared Experience。
- 重复处理同一 Call ID 不产生重复 Memory 或 FutureEvent。

| 项目 | 结果 | 证据/备注 |
| --- | --- | --- |
| Transcript 持久化 | 待真机 | 待填 |
| 面试 FutureEvent | 待真机 | 待填 |
| 紧张 Recent Memory | 待真机 | 待填 |
| 陪伴 Shared Experience | 待真机 | 待填 |
| 同一通幂等 | 待真机 | 待填 |

## Day 2

第二天再次拨号，不重新解释面试背景。验收：

- 接通后先自然聊天，TA 不在第一句机械播报记忆。
- 合适时机 TA 自然问类似“你今天那个面试怎么样？”。
- 用户回答后，面试 FutureEvent 变为 `completed`。
- 新增一条概括结果和 TA 后续追问的 Shared Experience，不保存私密原话作为 Memory。

| 项目 | 结果 | 证据/备注 |
| --- | --- | --- |
| 拨号前注入待办事件 | 待真机 | 待填 |
| 自然追问且无需重述背景 | 待真机 | 待填 |
| 回答后 completed | 待真机 | 待填 |
| 形成后续共同经历 | 待真机 | 待填 |

## 纠错与生命周期

使用独立测试数据：

1. 先形成“喜欢被称为胖妞”的偏好，再说“以后别再叫我胖妞了”；下通 System Instruction 只能包含“不希望被称为胖妞”。
2. 说“那个面试取消了，不用了”；事件应为 `cancelled`，不得继续追问。
3. 超过计划时间七天且没有后续的 pending 事件应转为 `expired`。
4. 已回答的事件为 `completed`，不得再次作为 Future Event 注入。

## 隐私与分层

- iOS Transcript 文件启用 `completeUntilFirstUserAuthentication` 文件保护，并使用不可穿越目录的 opaque reference。
- Transcript 不写日志，不是最近通话主界面内容。
- Memory、Persona、Relationship、Call UI 中不得出现具体实时语音供应商类型或名称。
- 候选识别不确定时不写入，避免把推测当作事实。
