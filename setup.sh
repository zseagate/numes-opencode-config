#!/usr/bin/env bash
# Numes -> OpenCode 一键配置（幂等，可重复运行）
# 用法:
#   bash scripts/setup.sh                          # 交互式：输入 Key，或直接回车用 /connect 模式
#   bash scripts/setup.sh --connect                # /connect 模式：配置不写 Key，在 OpenCode 里 /connect 选 Numes 粘贴
#   NUMES_API_KEY=sk-numes-v1-xxx bash scripts/setup.sh   # 手动模式（Key 写入 settings.apiKey）
#   bash scripts/setup.sh --key sk-numes-v1-xxx     # 手动模式（命令行参数）
#   KEY_FILE=/path/to/key.txt bash scripts/setup.sh  # 从文件读取 Key（取第一条非空非注释行）
#   SET_DEFAULT_MODEL=1 bash scripts/setup.sh ...   # 同时把默认模型设为 numes/deepseek-flash-free
#   OPENCODE_CONFIG=~/.config/opencode/opencode.jsonc bash scripts/setup.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CONFIG="${OPENCODE_CONFIG:-$HOME/.config/opencode/opencode.jsonc}"
SET_DEFAULT_MODEL="${SET_DEFAULT_MODEL:-0}"

KEY="${NUMES_API_KEY:-}"
KEY_FILE="${KEY_FILE:-}"
CONNECT_MODE=0

while [ $# -gt 0 ]; do
  case "$1" in
    --key)
      [ $# -ge 2 ] || { echo "ERROR: --key 需要一个值"; exit 1; }
      KEY="$2"; shift 2 ;;
    --key=*) KEY="${1#*=}"; shift ;;
    --connect) CONNECT_MODE=1; shift ;;
    -h|--help)
      sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) echo "ERROR: 未知参数: $1（支持 --key <KEY>、--connect、-h/--help）"; exit 1 ;;
  esac
done

echo "==> 1/3 读取 Numes API Key"
if [ "$CONNECT_MODE" = "1" ]; then
  KEY=""
  echo "    /connect 模式：跳过 Key，稍后在 OpenCode 里 /connect 选「Numes」粘贴"
elif [ -z "$KEY" ] && [ -n "$KEY_FILE" ]; then
  if [ ! -f "$KEY_FILE" ]; then
    echo "ERROR: Key 文件不存在: $KEY_FILE"; exit 1
  fi
  KEY="$(grep -v '^[[:space:]]*#' "$KEY_FILE" | grep -v '^[[:space:]]*$' | head -1 | tr -d '[:space:]' || true)"
  [ -n "$KEY" ] || { echo "ERROR: 在 $KEY_FILE 里没找到 Key"; exit 1; }
elif [ -z "$KEY" ] && [ -t 0 ]; then
  read -rsp "Numes API Key（sk-numes-v1-...，直接回车改用 /connect 模式）: " KEY
  echo
fi
if [ -z "$KEY" ] && [ "$CONNECT_MODE" != "1" ]; then
  echo "    未提供 Key，使用 /connect 模式（配置不写 Key）"
fi
if [ -n "$KEY" ]; then
  KEY="$(printf '%s' "$KEY" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  if ! printf '%s' "$KEY" | grep -qE '^[A-Za-z0-9._~+/=-]+$'; then
    echo "ERROR: Key 格式不对（含空白或非法字符），请重新复制"
    exit 1
  fi
  echo "    Key 已读取（长度 ${#KEY}）"
fi

echo "==> 2/3 生成 providers 配置块并合并到 $CONFIG"
mkdir -p "$(dirname "$CONFIG")"
python3 - "$CONFIG" "$SCRIPT_DIR/../templates/opencode-providers.jsonc" \
  "$SCRIPT_DIR/../models.json" "$KEY" "$SET_DEFAULT_MODEL" <<'PY'
import json, os, re, sys

cfg, tpl_path, models_path, key, set_default = (
    sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5] == "1"
)

DEFAULT_MODEL = "numes/deepseek-flash-free"
MARK_START = "// >>> NUMES PROVIDER START"
MARK_END = "// <<< NUMES PROVIDER END"

def strip_comments(text):
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    text = re.sub(r"(^|\s)//.*$", "", text, flags=re.M)
    return text

def next_is_close(tail):
    """跳过空白和整行 // 注释后，判断尾部是否以 } 开始（即当前块是最后一个元素）。"""
    s = tail.lstrip()
    while s.startswith("//"):
        nl = s.find("\n")
        if nl == -1:
            return False
        s = s[nl + 1:].lstrip()
    return s.startswith("}")

def line_has_comment(s):
    return s.lstrip().startswith("//")

def find_providers_span(text):
    """返回 (providers 对象内部内容起点, 终点) 的下标区间；找不到返回 None。"""
    m = re.search(r'"providers"\s*:\s*\{', text)
    if not m:
        return None
    start = m.end()
    depth = 1
    i = start
    in_str = False
    escape = False
    while i < len(text) and depth > 0:
        ch = text[i]
        if in_str:
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == '"':
                in_str = False
        else:
            if ch == '"':
                in_str = True
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
        i += 1
    if depth != 0:
        return None
    return start, i - 1  # i-1 是 providers 对象收尾 } 的下标

def replace_existing_provider(text, provider_id, indented):
    """无标记但已有同名 provider 块时，整体替换该块（brace 匹配）。"""
    span = find_providers_span(text)
    if span is None:
        return None
    start, end = span
    body = text[start:end]
    m = re.search(r'\n\s*"' + re.escape(provider_id) + r'"\s*:\s*\{', body)
    if not m:
        return None
    # brace 匹配找该块结束
    depth = 0
    in_str = False
    escape = False
    j = body.rfind("{", 0, m.end())
    k = j
    while k < len(body):
        ch = body[k]
        if in_str:
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == '"':
                in_str = False
        else:
            if ch == '"':
                in_str = True
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    break
        k += 1
    if depth != 0:
        return None
    block_start = m.start() + 1  # 含前导 \n
    block_end = k + 1
    tail = body[block_end:]
    if tail.lstrip().startswith("}"):
        # 该块是 providers 最后一个元素：保留原文尾部（含缩进的 }），不额外加换行
        new_body = body[:block_start] + "\n" + indented.rstrip() + tail
    else:
        # 后面还有其它 provider：统一成单个换行 + 原有分隔（逗号等），避免换行堆叠
        new_body = body[:block_start] + "\n" + indented.rstrip() + "\n" + tail.lstrip()
    return text[:start] + new_body + text[end:]

def insert_into_root(text, body):
    """把 body（一段顶部缩进好的配置文本，不含首尾换行）插入根对象末尾。"""
    t = text.rstrip()
    idx = t.rfind("}")
    if idx == -1:
        raise SystemExit("ERROR: 配置文件不是合法的 JSON 对象（缺少 }）")
    before, after = t[:idx].rstrip(), t[idx:]  # after 以 } 开头
    stripped_before = strip_comments(before).rstrip()
    has_content = not stripped_before.endswith("{")
    if has_content:
        lastline = before.splitlines()[-1].strip() if before else ""
        lead = before + ("\n," if line_has_comment(lastline) else ",")
    else:
        lead = before
    return lead + "\n" + body + "\n" + after + "\n"

# ---------- 1. 生成 provider 配置块 ----------
provider = json.loads(strip_comments(open(tpl_path).read()))
models = json.loads(open(models_path).read())

if key:
    # 手动模式：apiKey 直接写入 settings（不用环境变量引用，配置热重载即刻生效）
    provider["numes"]["settings"]["apiKey"] = key
else:
    # /connect 模式：不写 Key，保留 env: ["NUMES_API_KEY"]，Key 存入 OpenCode 凭据库
    provider["numes"]["settings"].pop("apiKey", None)

# 按 models.json 生成模型表（保留 modelID/name/capabilities/limit）
def model_entry(mid, m):
    entry = {"modelID": m.get("modelID", mid), "name": m["name"]}
    for k in ("capabilities", "compatibility", "limit", "variants", "cost", "disabled", "headers", "body"):
        if k in m:
            entry[k] = m[k]
    return entry

provider["numes"]["models"] = {
    mid: model_entry(mid, m) for mid, m in models.items()
}

raw = json.dumps(provider, ensure_ascii=False, indent=2).splitlines()
inner = raw[1:-1]  # 去掉首行 { 与末行 }，内部键值对按 providers 下 4 空格基准缩进
indented = "\n".join("  " + l for l in inner)

if os.path.exists(cfg):
    text = open(cfg).read()
else:
    text = '{\n  "$schema": "https://opencode.ai/config.json"\n}\n'

# ---------- 2. 合并 numes provider 块 ----------
if MARK_START in text:
    if MARK_END not in text:
        raise SystemExit(f"ERROR: {cfg} 里有 START 标记但缺少 END 标记，请手动修复")
    start = text.find(MARK_START)
    i = text.find(MARK_END)
    tail = text[i + len(MARK_END):]
    new_block = indented
    if not next_is_close(tail):
        new_block = new_block.rstrip() + ","
    text = (text[:start] + MARK_START + "\n" + new_block + "\n" + MARK_END + tail)
else:
    replaced = replace_existing_provider(text, "numes", indented)
    if replaced is not None:
        text = replaced
    elif re.search(r'"providers"\s*:\s*\{', text):
        m = re.search(r'"providers"\s*:\s*\{', text)
        head_end = m.end()
        tail = text[head_end:]
        new_block = indented
        if not next_is_close(tail):
            new_block = new_block.rstrip() + ","
        text = (text[:head_end] + "\n" + MARK_START + "\n" + new_block +
                "\n" + MARK_END + tail)
    else:
        providers_body = ('  "providers": {\n' + MARK_START + "\n" + indented +
                          "\n" + MARK_END + "\n  }")
        text = insert_into_root(text, providers_body)

# ---------- 3. 可选：设置默认模型 ----------
if set_default:
    lines = text.splitlines(keepends=True)
    replaced = False
    for i, line in enumerate(lines):
        if line_has_comment(line):
            continue
        m = re.match(r'^(\s*)"model"\s*:\s*"[^"]*"', line)
        if m:
            lines[i] = line[:m.start()] + f'{m.group(1)}"model": "{DEFAULT_MODEL}"' + line[m.end():]
            replaced = True
            break
    text = "".join(lines)
    if not replaced:
        text = insert_into_root(text, f'  "model": "{DEFAULT_MODEL}"')

# ---------- 4. 校验并写回 ----------
json.loads(strip_comments(text))
if not text.endswith("\n"):
    text += "\n"
with open(cfg, "w") as f:
    f.write(text)
if key:
    # 配置里含明文 Key，收紧权限
    os.chmod(cfg, 0o600)
print("    配置合并完成，JSON 合法" + ("（含明文 Key，文件权限已设为 600）" if key else "（/connect 模式，配置不含 Key）"))
PY

echo "==> 3/3 完成"
echo
echo "验证："
echo "  opencode models | grep numes"
echo "  opencode run -m numes/deepseek-flash-free 'Reply with exactly: OK'"
echo
if [ -z "$KEY" ]; then
  echo "下一步：在 OpenCode 里输入 /connect -> 选「Numes」-> 粘贴 API Key（存入凭据库，立即生效）"
  echo "然后 /models 选择 numes 下的模型（如 numes/deepseek-flash-free）"
else
  echo "在 OpenCode 里 /models 选择「Numes」分组下的模型（无需重启）"
fi
if [ "$SET_DEFAULT_MODEL" = "1" ]; then
  echo "已设置默认模型: numes/deepseek-flash-free"
fi
