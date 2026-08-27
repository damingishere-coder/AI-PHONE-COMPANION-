# 真机 Search 配额隔离任务

## 背景

真机已能进入通话页并取得麦克风权限，但会话停留在“正在呼叫”。独立真实验证已经证明普通 Gemini Live 和当前时间 Function Calling 可用，而包含 Search 的 Setup 被项目侧 WebSocket 1011 quota 拒绝。

## 目标

允许本地 Debug 真机包在 Search 外部配额不可用时关闭内建 Web Search，以继续验证响铃、双向音频、打断、Session Resumption、Memory 与 Relationship。Release 默认行为必须继续启用 Search，P8 验收门槛不得删除或伪造为通过。

## 允许修改

- Provider 无关的应用配置
- 通话会话的内建工具选择
- Info.plist 与非敏感构建默认值
- 对应自动化测试和真机验收记录

## 禁止修改

- `RealtimeVoiceProvider` 抽象及 Gemini 边界
- Persona、Memory、Relationship 产品逻辑
- Release 的 Search 默认值与 Token Broker 安全策略
- 任何 API Key、Token 或本地 Secrets 内容

## 验收标准

1. 默认配置仍启用 `.webSearch`。
2. 显式关闭时，仅移除 `.webSearch`，当前时间 Function Calling 保留。
3. Release/共享构建默认启用 Search。
4. 使用一次性 Debug 构建参数关闭 Search 后，真机 App 可安装并进入普通实时通话。
5. Search 的真实 1011 quota 仍记录为 P8 外部门槛。

## 测试

- `./Verification/run_local_regression.sh`
- iOS Debug 真机构建、安装、启动
- 真机 1～3 声响铃、首句、双向语音与打断

## 返回格式

记录修改文件、自动化结果、真机结果和仍未解除的外部门槛。
