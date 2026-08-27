# P8 工具调用与生活感真实验收

实现依据当前官方文档：

- [Tool use with Live API](https://ai.google.dev/gemini-api/docs/live-api/tools)
- [Live API WebSockets reference](https://ai.google.dev/api/live)

当前 `gemini-3.1-flash-live-preview` 支持 Search 和同步 Function Calling；V1 不启用不受支持的 Maps、Code Execution、URL Context，也不建设 Agent 平台。

2026-08-21 实测说明：基础 Live、音频与 Session Resumption 已先通过；随后工具会话 Setup 被服务端以 WebSocket 1011 明确拒绝为当前 quota 已耗尽。因此下表保持待测，不能把 Wire 测试或已发起 Setup 当成真实 Search/Function 成功。

## Search

真机通话中依次询问：

1. “今天深圳天气怎么样？”
2. “今天有什么刚发生的重要新闻？”
3. 一个无需实时信息的日常问题。

验收：

- 前两个问题在需要时由内建 Search 获取当前信息，并由 TA 直接用自然口语回答。
- 不口播“切换工具模式”“正在联网”“调用 Google Search”等技术状态。
- 第三个问题不应无意义查询。
- 查询失败时简短诚实说明，不把模型旧知识冒充实时结果。

| 场景 | 是否按需查询 | 回答自然 | 无模式播报 | 结果 |
| --- | --- | --- | --- | --- |
| 深圳天气 | 待测 | 待测 | 待测 | 待测 |
| 当前新闻 | 待测 | 待测 | 待测 | 待测 |
| 普通闲聊 | 待测 | 待测 | 待测 | 待测 |

## Function Calling

询问“伦敦现在几点？”：

- Server 应发出 `get_current_local_time`，参数使用有效 IANA 时区。
- Client 回传匹配 call ID/name 的同步 `toolResponse`。
- TA 直接自然说出时间，不展示工具 UI。
- 无效时区或未知函数返回结构化错误，不能执行副作用，也不能编造结果。

## Future Event 与轻量存在感

沿用 P7 的 pending 面试事件，第二天在聊天合适时机自然提及。另在深夜拨号观察：

- 可以自然说“今天怎么这么晚才打来”一类时间连续感。
- 不得每通固定说同一句。
- 不得编造上班、住址、家人、消费记录或完整日程。
- “刚刚在听歌”一类轻描淡写表达不能扩展成需要长期自洽的虚拟人生。

## 断线与取消

- 工具等待期间用户打断时，Provider 能接收 cancellation；当前 V1 本地函数只读且即时完成，无副作用需要回滚。
- Function Calling 进行中若断线，不能把旧 resumption handle 当成工具结果；恢复失败按既有 10 秒电话恢复规则处理。
