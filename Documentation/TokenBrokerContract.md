# V1 短期凭据 Broker 契约

用途：TestFlight 安装包在每通新电话建立前，经 App Attest 验证后获取一次受约束的 Gemini Live ephemeral token。长期 API Key 只能保留在服务端；客户端、Info.plist、日志和诊断中都不得出现。

## 客户端配置

仅配置非敏感 HTTPS 地址：

```text
REALTIME_VOICE_TOKEN_BROKER_URL=https://example.com/api/realtime-token
```

若存在该地址，Provider 优先使用 broker；本地静态 `GEMINI_EPHEMERAL_TOKEN` 和 `GEMINI_API_KEY` 仅作为 Debug 开发验证路径。Release 构建在代码级强制 broker：即使误配静态 Key，也会拒绝使用。客户端不允许因 broker 或 App Attest 失败而回退到包内长期 Key。

同一个 endpoint 承担 challenge 和 authorize 两种操作。客户端禁止 HTTP 重定向，并校验响应 URL 与配置 endpoint 完全一致，避免 attestation/assertion 被转发到其他主机。所有请求和响应均须使用 `Cache-Control: no-store`，不得记录完整请求体、attestation、assertion、token 或上游 Key。

## 第一步：一次性 challenge

客户端首次使用时通过 `DCAppAttestService.generateKey()` 生成硬件支持的 App Attest key，并只持久化非敏感 key ID。之后每次拨号复用该 key ID，但 challenge 必须每次重新签发。

```http
POST /api/realtime-token
Content-Type: application/json
Accept: application/json
Cache-Control: no-store
```

```json
{
  "operation": "challenge",
  "keyId": "APP_ATTEST_KEY_ID",
  "request": {
    "purpose": "realtime_voice_call",
    "model": "gemini-3.1-flash-live-preview",
    "responseModalities": ["AUDIO"],
    "sessionResumption": true,
    "minimumLifetimeSeconds": 4500
  }
}
```

服务端响应：

```json
{
  "challengeId": "ONE_TIME_CHALLENGE_ID",
  "clientData": "BASE64_EXACT_CLIENT_DATA",
  "mode": "attestation",
  "expiresAt": "2026-08-21T14:15:30Z"
}
```

已注册 key 返回 `mode: "assertion"`；未注册的新 key 返回 `mode: "attestation"`。`clientData` 是服务端生成的原始字节，至少必须包含：不可预测的一次性 nonce、key ID、challenge ID、过期时间，以及上述 token request 规范化结果的加密哈希。服务端必须保存 challenge 的单次使用状态。客户端只接受剩余 5～300 秒的 challenge。

## 第二步：App Attest 授权并取 token

客户端对服务端返回的原始 `clientData` 做 SHA-256：

- 新 key 调用 `attestKey(keyId, clientDataHash)`，提交 `attestationObject`。
- 已注册 key 调用 `generateAssertion(keyId, clientDataHash)`，提交 `assertion`。

```json
{
  "operation": "authorize",
  "keyId": "APP_ATTEST_KEY_ID",
  "challengeId": "ONE_TIME_CHALLENGE_ID",
  "clientData": "BASE64_EXACT_CLIENT_DATA",
  "attestationObject": "BASE64_CBOR_ATTESTATION",
  "request": {
    "purpose": "realtime_voice_call",
    "model": "gemini-3.1-flash-live-preview",
    "responseModalities": ["AUDIO"],
    "sessionResumption": true,
    "minimumLifetimeSeconds": 4500
  }
}
```

后续请求使用 `assertion` 字段并省略 `attestationObject`。两者不得同时出现。

服务端在签发 token 前必须：

1. 原子消费尚未过期、尚未使用的 `challengeId`，拒绝重放。
2. 校验回传的 `clientData` 与 challenge 完全一致，并重新核对其中绑定的 token request。
3. 新 key 按 Apple App Attest 服务端流程验证 attestation、App ID、开发/生产环境并注册公钥。
4. 已注册 key 验证 assertion 签名、认证数据与单调递增计数器；计数器异常必须拒绝并进入风控。
5. 仅以服务端常量签发 `uses = 1`、指定模型、`AUDIO`、Session Resumption 和有效期，绝不信任客户端自行扩大约束。
6. 按 key ID、IP 和失败率限流；错误响应不得包含上游 Key、token 或验证材料。

Debug 使用 development App Attest 环境，Release/TestFlight 使用 production。Apple Developer 后台的正式 App ID 必须启用 App Attest capability；服务端必须严格分离开发与生产验证数据。

若本地 key 丢失、无效，或服务端不再认识已 attested key，客户端只会清除本地 key ID 并重新生成一次；仍失败则关闭本通凭据获取。App Attest 不受支持时同样 fail-closed，不匿名签发 token。

## 成功响应

Broker 可以直接转发官方字段 `name`，也可以映射成 `token`：

```json
{
  "name": "auth_tokens/REDACTED",
  "expireTime": "2026-08-21T15:30:00Z",
  "newSessionExpireTime": "2026-08-21T14:16:00Z"
}
```

要求：

- HTTP 2xx，响应不得被缓存。
- token `uses = 1`。
- 锁定 `models/gemini-3.1-flash-live-preview`、`AUDIO` 与 Session Resumption。
- `newSessionExpireTime` 到达客户端时至少剩余 15 秒。
- `expireTime` 到达客户端时至少剩余 4,500 秒，覆盖 60 分钟通话及恢复余量。
- 错误响应不得包含上游 API Key 或 token。

客户端会拒绝 HTTP、带用户信息/查询参数的 endpoint、任何重定向/响应 URL 变化、App Attest 失败、无效/过期 challenge、可缓存响应、非 2xx、空 token、缺少有效期、过短有效期和即将关闭的新会话窗口。

## 生命周期

```text
新电话 prepare
  → 生成或读取 App Attest key ID
  → POST challenge
  → attest 新 key 或 assertion 已注册 key
  → POST authorize 并取得 constrained token
  → constrained endpoint 建立 Live Session
  → 保存当前 token + 最新 resumption handle（仅内存）
  → WebSocket 切换/断线恢复时复用当前 token
  → 下一通电话重新 challenge + assertion + 新 token
```

当前仍需外部完成：注册正式 App ID 并启用 App Attest、部署服务端 challenge/attestation/assertion 验证与 token 签发、配置 Gemini 计费额度，并用 TestFlight 真机验证 production App Attest 全链路。
