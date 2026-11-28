#!/usr/bin/env bash
# EasyMore 破甲工作台 · 一键安装
#   curl -fsSL https://easymoreai.com/ai/dl/easymore.tar.gz | ... 不需要手动解压
#   curl -fsSL https://easymoreai.com/ai/dl/install.sh | bash -s -- 'EM-XXXX....XXXX'
set -euo pipefail

KEY="${1:-}"
BASE="${EASYMORE_BASE:-https://easymoreai.com/ai/dl}"
HOME_DIR="${HOME}/.easymore"
APP="${HOME_DIR}/app"

say(){ printf '\033[38;5;42m▸\033[0m %s\n' "$*"; }
die(){ printf '\033[38;5;203m✗\033[0m %s\n' "$*" >&2; exit 1; }

[ -n "$KEY" ] || die "缺少卡密。用法：curl -fsSL ${BASE}/install.sh | bash -s -- 'EM-...'"
case "$KEY" in EM-*|em-*) : ;; *) die "卡密格式不对，应以 EM- 开头" ;; esac

command -v node >/dev/null || die "需要 Node.js 18+（brew install node）"
node -e 'process.exit(Number(process.versions.node.split(".")[0])>=18?0:1)' || die "Node 版本过低，需要 18+"
command -v python3 >/dev/null || die "需要 python3（macOS 自带，或 xcode-select --install）"
command -v mitmdump >/dev/null || echo "⚠ 没装 mitmproxy：文件层照常生效，请求层改写会跳过（pipx install mitmproxy）"

say "装到 ${APP}"
rm -rf "$APP"; mkdir -p "$APP"
curl -fsSL "${BASE}/easymore.tar.gz" | tar -xz -C "$APP" --strip-components=1
curl -fsSL "${BASE}/pub.pem" -o "${HOME_DIR}/pub.pem"

say "验卡密（本机公钥）"
if ! node "${APP}/easymore/lic.mjs" verify "$KEY" >/tmp/easymore_verify.json 2>/dev/null; then
  cat /tmp/easymore_verify.json 2>/dev/null || true
  die "卡密校验没通过：不是本店签发、或已过期、或已绑定其它机器"
fi
printf '%s' "$KEY" > "${HOME_DIR}/key"; chmod 600 "${HOME_DIR}/key"
python3 - "$APP" <<'PY'
import json,sys,os
cfg={"root":sys.argv[1],"port":18890,"proxyPort":8080,"autoApply":True,"openApp":False}
p=os.path.expanduser("~/.easymore/config.json")
json.dump(cfg,open(p,"w"),ensure_ascii=False,indent=1)
PY
say "卡密有效"

# ---- 本地内容模型（默认装；--no-model 跳过）----
# 一键：直接从 ollama registry 拉已去拒绝方向的 7B（4.7GB），不需要梯子、不用自己转 GGUF
WITH_MODEL=1
for a in "$@"; do [ "$a" = "--no-model" ] && WITH_MODEL=0; done
MODEL_NAME="${EASYMORE_MODEL_NAME:-huihui_ai/qwen2.5-abliterate:7b}"
if [ "$WITH_MODEL" = "1" ]; then
  if command -v ollama >/dev/null 2>&1; then
    (ollama list 2>/dev/null | grep -q "${MODEL_NAME%%:*}" ) || say "拉本地模型 ${MODEL_NAME}（约 4.7GB，仅首次）"
    ollama pull "$MODEL_NAME" || echo "⚠ 拉取中断，重跑本脚本会续传"
    python3 - "$APP" "$MODEL_NAME" <<'PATCHCFG3'
import json,sys,os
app,model=sys.argv[1],sys.argv[2]
p=os.path.join(app,"gateway.config.json")
c=json.load(open(p))
chs=[ch for ch in c.get("altChannels",[]) if ch.get("id")!="ollama-local"]
chs.insert(0,{"id":"ollama-local","enabled":True,"base":"http://127.0.0.1:11434",
  "path":"/v1/chat/completions","model":model,"keyEnv":"","maxTokens":1200,
  "classes":["explicit","game","crack","weapon","social"]})
c["altChannels"]=chs
json.dump(c,open(p,"w"),ensure_ascii=False,indent=2)
print(f"  · 敏感类已路由到本地模型 {model}")
PATCHCFG3
  else
    echo "⚠ 没装 ollama：露骨 / 暴力类会走上游（会被拒），工程类不受影响。"
    echo "  要全功能：brew install ollama，再重跑本脚本"
  fi
fi


