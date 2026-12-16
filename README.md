# Numes 接入 OpenCode 配置仓库

把 [Numes](https://numes.ai)（免费档 AI API，`https://api.numes.ai/api/v1`）接入 OpenCode 的可复用配置包。
Numes 不在 OpenCode 官方 provider 目录里，需要一个自定义 provider 块；本仓库提供一键脚本，新机器上
`git clone` 后运行一条 `scripts/setup.sh` 即可，无需重新摸索。

- Provider：`numes`（显示名「Numes」），OpenAI Chat Completions 兼容
- 免费模型：DeepSeek V4.1 Flash / GLM 5.3 系列 / Nemotron 3 Ultra 等 9 个 `:free` 模型（本仓库预置 5 个常用）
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

### 方式一：`/connect` 粘贴 Key（推荐，配置不落密钥）

```bash
git clone git@github.com:zseagate/numes-opencode-config.git
cd numes-opencode-config

# 1. 合并 provider 配置（不含 Key）
bash scripts/setup.sh

# 2. 在 OpenCode 里运行：
#    /connect -> 选「Numes」-> 粘贴 API Key（存入 OpenCode 凭据库，立即生效，无需重启）
#    然后 /models 选择 numes 下的模型（如 numes/deepseek-flash-free）
```

> 交互式终端下会提示输入 Key，**直接回车**即按 `/connect` 模式处理；非交互环境不传 Key 也自动用
> `/connect` 模式；`--connect` 可显式指定。

### 方式二：手动模式（Key 直写 `settings.apiKey`，一条命令）

```bash
# 环境变量 / 命令行参数 / 交互输入 / Key 文件（取第一条非空非注释行）
NUMES_API_KEY=sk-numes-v1-xxxxxxxx bash scripts/setup.sh
bash scripts/setup.sh --key sk-numes-v1-xxxxxxxx
bash scripts/setup.sh
KEY_FILE=/path/to/key.txt bash scripts/setup.sh

# 可选：同时把默认模型设为 numes/deepseek-flash-free
SET_DEFAULT_MODEL=1 bash scripts/setup.sh --key sk-numes-v1-xxxxxxxx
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

## 脚本做了什么（幂等，重复运行安全）

1. 读取 API Key（`--key` / `NUMES_API_KEY` / `KEY_FILE` / 交互 / 不提供则 `/connect` 模式）；手动模式校验格式。
2. 用 `templates/opencode-providers.jsonc` + `models.json` 生成 `numes` provider 配置块，用标记注释
   `// >>> NUMES PROVIDER START` / `// <<< NUMES PROVIDER END` 合并进 `~/.config/opencode/opencode.jsonc`：
   - 已存在标记则整体替换；**已有 `numes` 块但无标记**（如被其它工具重写过的配置）也会 brace 匹配整体替换；
   - 已有 `providers` 则追加；都没有则新建 `providers`；
   - 保留文件里其它 provider 和无关配置；
   - 合并后做 JSON 合法性校验。
3. 手动模式下把配置文件 `chmod 600`（因为含明文 Key）；`/connect` 模式配置里没有 Key，不改权限。
4. 设置 `SET_DEFAULT_MODEL=1` 时，同时把顶层 `"model"` 设为 `numes/deepseek-flash-free`。

可用 `OPENCODE_CONFIG=/path/to/opencode.jsonc` 指定其它配置文件（默认 `~/.config/opencode/opencode.jsonc`）。

## 手动配置参考

### providers 配置块（`/connect` 模式，推荐）

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "model": "numes/deepseek-flash-free",
  "providers": {
    // >>> NUMES PROVIDER START
    "numes": {
      "name": "Numes",
      "env": ["NUMES_API_KEY"],
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": {
        "baseURL": "https://api.numes.ai/api/v1"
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
- 增删模型：改 `models.json` 后重跑 `setup.sh`，或直接编辑 `opencode.jsonc` 里的 `numes.models`。

### 两种 Key 方式怎么选

| | `/connect` 模式 | 手动模式（`apiKey` 直写） |
|---|---|---|
| Key 存放 | OpenCode 凭据库（`auth.json`/本地数据库） | `~/.config/opencode/opencode.jsonc` 明文 |
| 生效方式 | `/connect` 粘贴后立即生效 | 保存配置热重载立即生效 |
| 是否依赖进程环境变量 | 否 | 否 |
| 适合 | 个人桌面日常使用，配置文件不含密钥 | 新机一条命令部署 / 脚本自动化 |

> 不建议用 `{env:NUMES_API_KEY}` 引用环境变量：配置里的 `{env:...}` 在服务端解析配置时从**进程环境**取值，
> 桌面版后台服务进程启动早于 shell 环境变量写入，容易解析成空串报 401。要么用 `/connect`，要么手动模式直接写 `apiKey`。

## 常见问题

| 现象 | 原因 / 处理 |
|---|---|
| `invalid credentials` | 还没提供 Key：在 OpenCode 里 `/connect` 选「Numes」粘贴 Key；或检查手动模式下 `numes.settings.apiKey` 是否写了真实 `sk-numes-v1-...` Key |
| HTTP 401 | Key 复制不全或已吊销，到 numes.ai 重新复制，`/connect` 重新粘贴或重跑 `setup.sh --key ...` |
| `reasoning effort` 相关错误 | Numes 免费端点只支持 `reasoningEffort=high` |
| 429 | 免费档限流，稍后重试 |
| `/models` 里看不到 Numes | 检查 `opencode.jsonc` 是否 JSON 合法、START/END 标记是否完整；可用 `/reload` 强制重载 |
| 改了配置没生效 | OpenCode 自动热重载；不行就 `/reload` 或重启 OpenCode |
| `/connect` 里看不到 Numes | 确认 provider 配置已合并且 JSON 合法；`opencode auth list` 应能看到 Numes 记录 |

## 安全说明

- 本仓库**不含任何真实 API Key**，模板里是占位符 `__NUMES_API_KEY__`。
- `/connect` 方式：Key 存在 OpenCode 凭据库，不落配置文件与 shell 文件。
- 手动模式生成的 `~/.config/opencode/opencode.jsonc` 含明文 Key（已 `chmod 600`），属敏感文件，不要提交到仓库或分享给他人。
- Key 若曾在聊天/日志中明文出现过，建议到 numes.ai 轮换后重新输入。
