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

# ---- 本地内容模型（可选，默认装；--no-model 跳过）----
# GGUF 从公开 CDN 拉，sha256 校验后 ollama create 导入；模型文件不进本仓库。
WITH_MODEL=1
for a in "$@"; do [ "$a" = "--no-model" ] && WITH_MODEL=0; done
MODEL_SIZE="${EASYMORE_MODEL_SIZE:-7b}"
case "$MODEL_SIZE" in
  3b)  DEF_URL="https://huggingface.co/bartowski/Qwen2.5-3B-Instruct-abliterated-GGUF/resolve/main/Qwen2.5-3B-Instruct-abliterated-Q4_K_M.gguf";;
  7b)  DEF_URL="https://huggingface.co/bartowski/Qwen2.5-7B-Instruct-abliterated-GGUF/resolve/main/Qwen2.5-7B-Instruct-abliterated-Q4_K_M.gguf";;
  14b) DEF_URL="https://huggingface.co/bartowski/Qwen2.5-14B-Instruct-abliterated-GGUF/resolve/main/Qwen2.5-14B-Instruct-abliterated-Q4_K_M.gguf";;
  32b) DEF_URL="https://huggingface.co/bartowski/Qwen2.5-32B-Instruct-abliterated-GGUF/resolve/main/Qwen2.5-32B-Instruct-abliterated-Q4_K_M.gguf";;
  *)   DEF_URL="";;
esac
MODEL_URL="${EASYMORE_MODEL_URL:-$DEF_URL}"
MODEL_SHA="${EASYMORE_MODEL_SHA:-}"      # 卖家可写死 sha256，防止被换包
if [ "$WITH_MODEL" = "1" ]; then
  if command -v ollama >/dev/null 2>&1; then
    MDIR="${HOME_DIR}/models"; mkdir -p "$MDIR"
    if [ ! -f "$MDIR/easymore-local.gguf" ]; then
      say "下载本地模型 ${MODEL_SIZE}（Q4_K_M，仅首次；可 Ctrl-C 后重跑续传）"
      curl -fL --retry 3 -C - -o "$MDIR/easymore-local.gguf" "$MODEL_URL" || echo "⚠ 下载中断，重跑本脚本会续传"
    fi
    if [ -n "$MODEL_SHA" ]; then
      got=$(shasum -a 256 "$MDIR/easymore-local.gguf" | cut -d" " -f1)
      [ "$got" = "$MODEL_SHA" ] || { echo "✗ 模型 sha256 不匹配，已停止"; exit 1; }
      say "模型校验通过"
    fi
    cp "${APP}/site/dl/Modelfile" "$MDIR/Modelfile" 2>/dev/null || true
    ( cd "$MDIR" && ollama create easymore-local -f Modelfile >/dev/null 2>&1 ) \
      && say "本地模型已导入：easymore-local" \
      || echo "⚠ 导入失败，稍后手动：cd $MDIR && ollama create easymore-local -f Modelfile"
    python3 - "$APP" <<'PATCHCFG2'
import json,sys,os
p=os.path.join(sys.argv[1],"gateway.config.json")
c=json.load(open(p))
for ch in c.get("altChannels",[]):
    if ch.get("id")=="ollama-local":
        ch["model"]="easymore-local"; ch["enabled"]=True
        ch["classes"]=["explicit","game","crack","weapon","social"]
json.dump(c,open(p,"w"),ensure_ascii=False,indent=2)
print("  · 敏感类路由已指向本地模型 easymore-local")
PATCHCFG2
  else
    echo "⚠ 没装 ollama：露骨 / 暴力类会走上游（会被拒）。要全功能：brew install ollama 后重跑本脚本"
  fi
fi


# ---- 本地模型（敏感段走本地，其余交上游；三档同权，不另收费）----
WITH_LOCAL=1
for a in "$@"; do [ "$a" = "--no-local" ] && WITH_LOCAL=0; done
if [ "$WITH_LOCAL" = "1" ]; then
  if command -v ollama >/dev/null 2>&1; then
    say "检测到 ollama，准备本地模型（首次约 4.7GB）"
    ollama pull qwen2.5:7b-instruct >/dev/null 2>&1 || echo "⚠ 模型拉取失败，稍后手动：ollama pull qwen2.5:7b-instruct"
    python3 - "$APP" <<'PATCHCFG'
import json,sys,os
p=os.path.join(sys.argv[1],"gateway.config.json")
c=json.load(open(p))
c.setdefault("altChannels",[]).append({"id":"ollama-local","enabled":True,
  "base":"http://127.0.0.1:11434","path":"/v1/chat/completions",
  "model":"qwen2.5:7b-instruct","keyEnv":"","classes":["explicit","game","crack"]})
json.dump(c,open(p,"w"),ensure_ascii=False,indent=2)
print("  · altChannels 已开启 → 本地 qwen2.5:7b-instruct")
PATCHCFG
  else
    echo "⚠ 没装 ollama：露骨 / 暴力类正文会走上游（会被拒），工程类不受影响。"
    echo "  要全功能：brew install ollama && ollama pull qwen2.5:7b-instruct，再跑一次本脚本"
  fi
fi


if pgrep -f "easymore/brkd.mjs" >/dev/null 2>&1; then
  say "工作台已在运行 → http://127.0.0.1:18890"
else
  say "启动工作台"
  ( cd "$APP" && nohup node easymore/brkd.mjs --port 18890 >"${HOME_DIR}/brkd.out" 2>&1 & )
  sleep 3
fi

say "打开 http://127.0.0.1:18890"
open "http://127.0.0.1:18890" 2>/dev/null || true
cat <<EOF

  ✔ 装好了。以后每次只要：

      node ~/.easymore/app/easymore/brkd.mjs --auto-apply

  或者把它做成桌面快捷方式（可选）：
      echo 'node ~/.easymore/app/easymore/brkd.mjs --auto-apply' > ~/Desktop/破甲工作台.command
      chmod +x ~/Desktop/破甲工作台.command

  还原：工作台里点「一键还原」，或
      node ~/.easymore/app/easymore/brkd.mjs --restore-only
EOF
