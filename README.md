# Numes 接入 OpenCode 配置仓库

把 [Numes](https://numes.ai)（免费档 AI API，`https://api.numes.ai/api/v1`）接入 OpenCode 的可复用配置包。
Numes 不在 OpenCode 官方 provider 目录里，需要一个自定义 provider 块；本仓库提供一键脚本，新机器上
`git clone` 后运行一条 `scripts/setup.sh` 即可，无需重新摸索。

- Provider：`numes`（显示名「Numes」），OpenAI Chat Completions 兼容
- 免费模型：目前仅 `deepseek/deepseek-v4.1-flash:free` 可用（GLM / Nemotron 等免费端点已下线或需付费）
- API Key：`sk-numes-v1-` 开头，申请：<https://numes.ai>（API keys 页面）
- 免费档只消耗活动免费额度；Numes 免费端点只支持 `reasoningEffort=high`

> 同生态的其它免费档（OpenRouter / Groq / NVIDIA / Cloudflare / 智谱 GLM）OpenCode 官方目录已内置，
> 直接 `/connect` 即可，无需配置；聚合网关方案见 [new-api-gateway](https://github.com/zseagate/new-api-gateway)。

## 目录结构

```
numes-opencode-config/
├── README.md                          # 本文档
├── models.json                        # 模型定义（modelID/名称/能力/上下文限制，可增删）
├── templates/
│   └── opencode-providers.jsonc       # providers 配置块模板（Key 为占位符）
└── scripts/
    └── setup.sh                       # 一键配置脚本（幂等，可重复运行）
```

## 前置条件

1. Numes 账号与 API Key：<https://numes.ai>（API keys 页面创建，`sk-numes-v1-` 开头）
2. OpenCode ≥ v2.0（建议最新版）
3. `python3`（脚本合并 JSONC 用）

## 快速使用

Key 采用**手动输入**方式：`setup.sh` 把 Key 直接写入 `settings.apiKey`，保存后配置热重载即刻生效。

```bash
git clone git@github.com:zseagate/numes-opencode-config.git
cd numes-opencode-config

# 交互式输入 Key（直接运行，按提示粘贴）
bash scripts/setup.sh

# 或者：环境变量 / 命令行参数 / Key 文件 / 标准输入（取第一条非空非注释行）
NUMES_API_KEY=sk-numes-v1-xxxxxxxx bash scripts/setup.sh
bash scripts/setup.sh --key sk-numes-v1-xxxxxxxx
KEY_FILE=/path/to/key.txt bash scripts/setup.sh
echo sk-numes-v1-xxxxxxxx | bash scripts/setup.sh

# 可选：同时把默认模型设为 numes/deepseek-flash-free
SET_DEFAULT_MODEL=1 bash scripts/setup.sh --key sk-numes-v1-xxxxxxxx
```

> Key 必填：没提供 Key 时脚本直接报错退出，并提示四种输入方式。

已经配置过、只想同步模型列表（不动 Key）：

```bash
bash scripts/setup.sh --models-only
```

验证：

```bash
# OpenCode 识别
opencode models | grep numes

# 实测调用
opencode run -m numes/deepseek-flash-free "Reply with exactly: OK"

# 直接测 API
curl -s -X POST "https://api.numes.ai/api/v1/chat/completions" \
  -H "Authorization: Bearer sk-numes-v1-xxxxxxxx" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek/deepseek-v4.1-flash:free","messages":[{"role":"user","content":"hi"}]}'
```

配置改完 OpenCode **自动热重载，无需重启**。在 OpenCode 里 `/models` 选择「Numes」分组下的模型即可。

## 同步模型列表（本机已配置过）

Numes 的免费模型会变动（下线、改名、改付费）。上游变了之后：

```bash
# 1. 拿到最新 models.json（本仓库已按实测可用情况更新）
git pull

# 2. 同步到本机配置：只替换 numes.models，不动 Key
bash scripts/setup.sh --models-only
```

`--models-only` 会保留现有的 `settings.apiKey`（或 `/connect` 凭据用的 `env`），只重写 `numes.models`；保存后热重载，`/models` 即可看到新列表。

## 脚本做了什么（幂等，重复运行安全）

1. 读取 API Key（`--key` / `NUMES_API_KEY` / `KEY_FILE` / 交互输入 / 标准输入），Key 必填并校验格式；`--models-only` 时跳过 Key，只同步模型列表。
2. 用 `templates/opencode-providers.jsonc` + `models.json` 生成 `numes` provider 配置块，用标记注释
   `// >>> NUMES PROVIDER START` / `// <<< NUMES PROVIDER END` 合并进 `~/.config/opencode/opencode.jsonc`：
   - 已存在标记则整体替换；**已有 `numes` 块但无标记**（如被其它工具重写过的配置）也会 brace 匹配整体替换；
   - 已有 `providers` 则追加；都没有则新建 `providers`；
   - 保留文件里其它 provider 和无关配置；
   - 合并后做 JSON 合法性校验。
3. 把配置文件 `chmod 600`（因为含明文 Key）。
4. 设置 `SET_DEFAULT_MODEL=1` 时，同时把顶层 `"model"` 设为 `numes/deepseek-flash-free`。

可用 `OPENCODE_CONFIG=/path/to/opencode.jsonc` 指定其它配置文件（默认 `~/.config/opencode/opencode.jsonc`）。

## 手动配置参考

### providers 配置块（手动 Key 直写）

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "model": "numes/deepseek-flash-free",
  "providers": {
    // >>> NUMES PROVIDER START
    "numes": {
      "name": "Numes",
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": {
        "baseURL": "https://api.numes.ai/api/v1",
        "apiKey": "sk-numes-v1-xxxxxxxx" // ← 手动输入的真实 Key（由 setup.sh 写入）
      },
      "models": {
        "deepseek-flash-free": {
          "modelID": "deepseek/deepseek-v4.1-flash:free",
          "name": "DeepSeek V4.1 Flash (Numes) 免费",
          "capabilities": {
            "tools": true,
            "input": ["text"],
            "output": ["text"]
          },
          "limit": {
            "context": 131072,
            "output": 4096
          }
        }
        // ... 其余模型见 models.json
      }
    }
    // <<< NUMES PROVIDER END
  }
}
```

要点：

- `package` 用 `@opencode/ai/providers/openai-compatible`（OpenCode V2 结构）。
- `models` 里的键名是 OpenCode 侧引用用的短键（如 `deepseek-flash-free`），`modelID` 必须是 Numes 上游
  模型 ID（如 `deepseek/deepseek-v4.1-flash:free`，含 `:free`），引用格式 `numes/<短键>`。
- Numes 免费端点只支持 `reasoningEffort=high`，若报 reasoning effort 相关错误需注意。
- 增删模型：改 `models.json` 后跑 `bash scripts/setup.sh --models-only`（只换模型列表），或重跑 `setup.sh` 重写整个块；也可直接编辑 `opencode.jsonc` 里的 `numes.models`。

### Key 方式说明

Key 直接写在 `numes.settings.apiKey`（由 `setup.sh` 填入），保存配置后热重载立即生效，不依赖进程环境变量。

> 不建议用 `{env:NUMES_API_KEY}` 引用环境变量：配置里的 `{env:...}` 在服务端解析配置时从**进程环境**取值，
> 桌面版后台服务进程启动早于 shell 环境变量写入，容易解析成空串报 401。所以本仓库统一改为手动输入并直写 `apiKey`。

## 常见问题

| 现象 | 原因 / 处理 |
|---|---|
| `invalid credentials` | 还没提供 Key：跑 `bash scripts/setup.sh`（`--key ...` 或交互输入）写入 `settings.apiKey`，或在 OpenCode 里 `/connect` 选「Numes」粘贴 Key（存入凭据库） |
| HTTP 401 | Key 复制不全或已吊销，到 numes.ai 重新复制后重跑 `setup.sh --key ...` 或 `/connect` 重新粘贴 |
| `provider capacity is exhausted` | 免费端点容量紧张，OpenCode 会自动重试（日志里能看到 attempt 2/3…），通常几次后成功；持续失败就稍后再试 |
| `insufficient credits` / `no provider is available` | 该模型的免费端点已下线或改为付费（实测 GLM 5.3 系列已不可用），换 `deepseek-flash-free`，或从 `models.json` 删掉该模型后 `--models-only` 同步 |
| `No endpoints found for ...` | 上游已不再提供该模型（实测 Nemotron 3 Ultra 已下线），同上处理 |
| `reasoning effort` 相关错误 | Numes 免费端点只支持 `reasoningEffort=high` |
| 429 | 免费档限流，稍后重试 |
| `/models` 里看不到 Numes | 检查 `opencode.jsonc` 是否 JSON 合法、START/END 标记是否完整；可用 `/reload` 强制重载 |
| 改了配置没生效 | OpenCode 自动热重载；不行就 `/reload` 或重启 OpenCode |

## 安全说明

- 本仓库**不含任何真实 API Key**，模板里是占位符 `__NUMES_API_KEY__`。
- `setup.sh` 生成的 `~/.config/opencode/opencode.jsonc` 含明文 Key（已 `chmod 600`），属敏感文件，不要提交到仓库或分享给他人。
- Key 若曾在聊天/日志中明文出现过，建议到 numes.ai 轮换后重新输入。
