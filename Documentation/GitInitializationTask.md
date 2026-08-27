# 项目 Git 初始化与状态整理任务

## 背景

项目已经包含 SwiftUI/Xcode 源码、Swift Package 验证入口、测试与阶段验收文档，但项目根目录尚未初始化 Git 仓库。

## 目标

1. 在项目根目录初始化本地 Git 仓库，默认分支使用 `main`。
2. 补齐适用于 macOS、SwiftPM、Xcode、运行日志和本地凭据的忽略规则。
3. 基于现有源码、测试入口和验收文档，生成一份不夸大真实发布状态的当前项目摘要。

## 允许修改范围

- `.gitignore`
- `Documentation/GitInitializationTask.md`
- `Documentation/CurrentProjectStatus.md`
- 项目根目录的 `.git/` 元数据

## 禁止修改范围

- App 生产源码、Xcode 工程配置、测试实现与验证脚本
- `Config/Secrets.xcconfig`、`.env` 或任何本地凭据内容
- OpenAI/Codex 或第三方模型的提供商、登录与认证配置
- Git 提交、远程仓库、推送、发布与部署

## 已确定实现要求

- Release 继续保持 App Attest + HTTPS broker + 每通短期凭据的安全边界。
- Gemini 相关实现继续限制在 `RealtimeVoiceProvider` 实现层。
- 当前状态必须区分“代码/本地测试已完成”“真机待验收”和“外部发布门槛”。
- 不在文档、Git 输出或最终回复中显示 API Key、Token、Cookie 或本地秘密配置。

## 验收标准

- `git branch --show-current` 输出 `main`。
- 本地构建目录、用户态 Xcode 文件和 `Config/Secrets.xcconfig` 均被 Git 忽略。
- 应跟踪的源码、测试、共享 Scheme、配置示例和项目文档仍显示为可纳入版本控制。
- 当前状态摘要包含项目定位、能力完成度、验证基线、真实待办、外部门槛和推荐下一步。

## 测试命令

```bash
git status --short --branch
git check-ignore -v .build .DS_Store Config/Secrets.xcconfig
git check-ignore -v AIPhoneCompanion/App/AIPhoneCompanionApp.swift Config/Secrets.xcconfig.example
```

最后一条命令中，源码和示例配置不应被忽略；`Config/Secrets.xcconfig` 应被忽略。

## 返回格式

- Git 初始化结果
- 新增或修改文件
- 忽略规则验证
- 当前项目状态
- 已知问题、外部门槛与下一步
