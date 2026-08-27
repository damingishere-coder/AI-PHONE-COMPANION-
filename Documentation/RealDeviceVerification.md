# 真机验证

## 当前前置条件与证据（2026-08-24）

1. Xcode 26.6（17F113）已安装，`xcode-select` 已切换到 `/Applications/Xcode.app`。
2. iPhone 已通过 USB 连接并信任此 Mac，Xcode 已识别为可用运行目标。
3. 免费 Personal Team 已由 Xcode 自动生成 Apple Development 证书和开发描述文件。
4. Debug 真机构建已签名通过，App 已安装、由用户信任开发者身份并成功启动；进程保持运行。
5. 免费 Personal Team 不支持 App Attest。仅本机 Debug 通过 `Config/AIPhoneCompanion.PersonalTeam.entitlements` 移除该 entitlement；Release 仍使用 `Config/AIPhoneCompanion.entitlements` 和 production App Attest，安全边界未降级。
6. 新生成的本地开发 Key 已通过隐藏输入写入 Debug-only 配置；Release 解析仍为空。Models 真实认证返回 HTTP 200。
7. `gemini-3.1-flash-live-preview` 已真实通过首轮 24 kHz PCM、输出转写、Session Resumption、16 kHz 用户打断和当前时间 Function Calling。Search grounding 单独会话在握手阶段返回 WebSocket 1011 `quota exceeded`，保持为 Google 项目侧外部门槛。
8. 最新 Debug 包已用现有 Personal Team 证书和描述文件成功签名构建，并已在重新连接的 iPhone 上完成安装和进程启动。为避免 Search quota 阻断整通电话，本次一次性真机构建显式关闭 Search；共享/Release 默认仍保持开启。
9. 真机麦克风授权已由用户完成；1～3 声响铃、双向音频、音频路由、长通话、Memory / Relationship 和 Day 1 / Day 2 尚未在本轮标记通过。

## 本地运行配置

在 Xcode 的 `AIPhoneCompanion` Scheme → Run → Arguments → Environment Variables 中添加：

```text
GEMINI_API_KEY=<仅保存在本机的真实 Key>
# 或：GEMINI_EPHEMERAL_TOKEN=<刚签发的短期 Token>
GEMINI_LIVE_MODEL=gemini-3.1-flash-live-preview
```

本地开发真机也可复制 `Config/Secrets.xcconfig.example` 为被忽略的 `Config/Secrets.xcconfig`。这会把凭据写入本地构建产物，因此只允许开发验证，不得上传含长期 Key 的 Archive。

免费 Personal Team 还需要在本地 `Config/Secrets.xcconfig` 中将 `DEBUG_CODE_SIGN_ENTITLEMENTS` 指向 `Config/AIPhoneCompanion.PersonalTeam.entitlements`。这一覆盖只影响 Debug；付费团队开始验证 App Attest 时应移除该本地覆盖。

Release Archive 只可在已接通经过认证的 ephemeral-token broker 后构建：

```sh
xcodebuild -project AIPhoneCompanion.xcodeproj \
  -scheme AIPhoneCompanion \
  -configuration Release \
  GEMINI_LIVE_MODEL="gemini-3.1-flash-live-preview" \
  archive
```

上传前必须检查 Archive 不含长期 Key、静态 Token 或 `Secrets.xcconfig`。TestFlight 每通电话应由经过认证的后端签发受限短期 Token。

## P3 真机验收

配置本地 Key 或短期 Token 后，先执行不依赖 iPhone 的真实服务端冒烟验证：

```sh
swift run gemini-live-smoke-test
```

通过标准：输出 `PASS`，并确认已完成 SetupComplete 握手且收到非空 24 kHz PCM 音频。仅本地 Key 配置脚本输出 `PASS` 不代表 Gemini 服务认证通过；这个检查也不能替代下面的真机双向音频验收。

- 首次创建“志明 / 朋友 / 男声 A”并重启确认仍存在
- 联系人点击拨号
- 允许麦克风权限
- 等待接通并确认首句为自然、极短的“喂？”类开场
- 连续双向自然聊天至少 5 分钟
- 确认输入音频不中断、输出不卡顿且不是 ASR→文本→TTS 串联体验
- 通话中分别切换静音、听筒/扬声器和蓝牙耳机
- 挂断后确认最近通话时间和时长存在
- 查看设备日志确认没有 API Key、完整 Transcript 或原始音频内容泄漏

## P4 真机验收

- 连续拨号至少 12 次并记录每次响铃次数，确认每次都在 1～3 声内，且不是固定次数
- 在 TA 正在说长句时开始讲话，确认声音立即停止且未播放 Buffer 不会继续漏出
- 双方停止讲话约 10 秒，确认 TA 结合上文短促回应；同一轮继续沉默时不得频繁重复催促
- 双方连续无有效交流约 3 分钟，确认 TA 先说自然结束语，再由 App 自动挂断并记录 `silenceTimeout`
- 通话中主动挂断，确认记录为 `userEnded`
- 临时关闭 Wi‑Fi 后在 10 秒内恢复，确认 Session Resumption 成功、通话继续且 `reconnectCount` 增加
- 保持网络不可用超过 10 秒，确认显示网络异常、自动结束并记录 `networkFailure`
- 对每个场景返回最近通话，确认时长、结束原因对应，强制退出并重启 App 后记录仍存在
