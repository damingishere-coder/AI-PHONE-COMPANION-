# Taya Mac 本机真实验收记录

日期：2026-08-27

此文件只记录真实 MacBook 操作证据。Swift 单元测试、Xcode 构建、Mock 音频、合成 WAV 或 UI 自动化不能填写为真实语音通过。

## 开始前

1. 在 Xcode 选择 `TayaMac` Scheme 和 `My Mac`，使用 Debug 运行。
2. 在“设置与隐私 → 本机验证”确认：模型为 `gemini-3.1-flash-live-preview`、Search 为“已关闭”、开发凭据为“已配置”。不要截图或复制任何凭据文件。
3. 首次拨号时允许 Taya 使用麦克风。系统输出设备通过 macOS 控制中心选择，Mac 页面不会显示 iPhone 的“扬声器覆盖”按钮。
4. 若连接明确返回 WebSocket `1011 quota exceeded`，记录为“Gemini 额度阻塞”，停止本轮网络验收；不要修改协议、切换非计划模型或伪造通过。

## 自动化基线

| 项目 | 结果 | 证据 |
| --- | --- | --- |
| Swift Package / 凭据安全 | PASS：86 tests / 18 suites；7 tests / 1 suite | `./Verification/run_local_regression.sh` |
| iOS 回归 | PASS：94 tests / 19 suites；Release build/analyze/archive 通过 | `./Verification/run_xcode_regression.sh` |
| Mac build/unit/integration/UI/analyze/archive | PASS：93 tests / 19 suites；UI 2/2；Release、analyze、archive、安全扫描通过 | `./Verification/run_macos_regression.sh` |

以上自动化于 2026-08-27 在当前 MacBook 上完成，全程未启动真实通话、麦克风、响铃或 Gemini 网络语音；不代表下列 Gate A–D 已通过。

## 真实通话记录模板

每通只记录必要的技术事实和对话摘要；不得写入密钥、完整私人对话或原始音频。

| Commit | macOS | 模型 | 输入/输出设备 | 时长 | 重连 | 结果 |
| --- | --- | --- | --- | ---: | ---: | --- |
| 待填写 | 待填写 | gemini-3.1-flash-live-preview | 待填写 | 待填写 | 待填写 | 待验证 |

## Gate A：5 分钟核心电话

- [ ] 1–3 声响铃可听见，接通后自然说出极短首句。
- [ ] 麦克风输入与 TA 返回音频均真实可听。
- [ ] 静音时不再向 Provider 发送新麦克风帧。
- [ ] 手动挂断后最近通话出现时长和结束记录。
- [ ] 转写、CallRecord、Memory 与 Relationship 写入后，重启 App 仍存在。

## Gate B：20 分钟自然通话

- [ ] 连续通话至少 20 分钟，没有旧音频乱序恢复。
- [ ] 用户在 TA 播放时开口，播放在 1 秒内停止。
- [ ] 10 秒双向沉默后只出现一次自然提醒。
- [ ] 记录实际重连次数；没有发生则填 0，不推断恢复已通过。

## Gate C：设备与故障

- [ ] 系统默认扬声器。
- [ ] 耳机输出。
- [ ] 通话中切换输入或输出设备，PCM 转换器随设备格式重建。
- [ ] 拒绝麦克风权限时给出可理解错误，并保存音频失败记录。
- [ ] 短暂断网在 10 秒内恢复；失败时以网络失败结束并保存记录。
- [ ] 无凭据时 fail-closed，不建立实时连接。

## Gate D：人格、关系与跨通话记忆

- [ ] 至少 5 通电话中，固定 TA 的名字、身份、声音和关系起点稳定。
- [ ] Day 1 自然提到“明天有面试”等未来事件并结束通话。
- [ ] 重启 App 后进行 Day 2 通话，TA 能基于已保存事件自然追问。
- [ ] Day 2 完成后 FutureEvent 状态正确推进，历史事件不被静默覆盖。

只有 Gate A–D 的相应勾选项拥有真实记录时，才能把该项标为通过。CloudKit、Search、60 分钟压力、生产 Broker、Mac 分发、iPhone 真机和 TestFlight 仍是后续独立门禁。
