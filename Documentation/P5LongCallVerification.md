# P5 长通话真实验收

此文档只记录真实设备结果；自动化模拟不得填入“通过”。Xcode 26.6 已安装，当前等待 iPhone 与 Gemini 凭据。

## 固定配置

- macOS：26.6.2
- Xcode：26.6（17F113，已安装）
- 模型：`gemini-3.1-flash-live-preview`
- App：Release / 真机
- API Key：仅本机安全配置，不写入本文件
- TestFlight Token：每通新取；`expireTime` 至少覆盖 60 分钟通话与恢复余量；同一通话恢复复用原 token
- 测试设备、iOS、网络、耳机型号：待填写

## 30 分钟稳定通话（至少 3 次）

每轮必须覆盖：自然对话、静音、扬声器/听筒、至少一次用户打断、一次前后台切换、一次锁屏、一次可恢复网络中断。

| 轮次 | 有效时长 | Resumption 次数 | 音频断裂 | 峰值内存 | 电量变化 | 最高温度状态 | 结果 |
| --- | ---: | ---: | --- | ---: | ---: | --- | --- |
| 1 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 |
| 2 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 |
| 3 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 |

## 60 分钟压力测试（至少 2 次）

确认 Context Window Compression 多次触发后 TA 仍维持身份；WebSocket 周期切换不得结束 CallRecord；到 60 分钟时 TA 先自然告别，约 3 秒后由 App 以 `maximumDuration` 挂断。

| 轮次 | 有效时长 | Resumption 次数 | 身份漂移 | 音频积压/延迟 | 峰值内存 | 电量变化 | 结果 |
| --- | ---: | ---: | --- | --- | ---: | ---: | --- |
| 1 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 |
| 2 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 | 待测 |

## Instruments 与设备观察

1. 使用 Instruments → Leaks + Allocations，从接通前开始记录到挂断后 2 分钟。
2. 播放队列应保持在最多 68 个 Buffer（4 个已调度 + 64 个待播放）；内存不得随通话时长线性增长。
3. 用 Xcode Energy Organizer/设备电池记录 30/60 分钟前后电量；记录 `ProcessInfo.thermalState` 的最高等级。
4. 前后台切换及锁屏 5 分钟期间，确认 `UIBackgroundModes=audio` 生效，双向语音与 WebSocket 不被系统挂起。
5. 触发来电或 Siri 音频中断，结束后确认 AVAudioEngine 自动恢复；恢复失败应结束并写入 `audioFailure`。
6. 查看统一日志，只允许生命周期和错误摘要；不得出现 API Key、完整 Transcript 或原始 PCM。

## 通过门槛

- 3 次 30 分钟和 2 次 60 分钟全部完成。
- 任何单条 WebSocket 结束都不得等同于通话结束。
- 无可复现内存泄漏；挂断后 Audio Engine、通知监听和 WebSocket 均释放。
- 无持续严重温升；电量结果被记录并可接受。
- 60 分钟上限、App 前后台、系统音频中断、网络恢复均与 CallRecord 结束原因一致。
