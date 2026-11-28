# easymoreai.com

EasyMore AI 的静态站：首页 + 一个看板（`/bench/`）。

- 首页 `index.html` — 这套破甲工程做了什么、有什么结论。
- 看板 `/bench/` — 六页签（网关 / 破甲 / 判定 / 预填充 / 样本 / 日志），数据来自 `data/snapshot.json`。
- 快照由源项目的 `export_snapshot.py` 生成，导出时剥掉 Authorization / Cookie，本机 pid 与代理变量置空。

## 结构

```
index.html            首页
bench/index.html      看板（快照模式；有 /api/ 时自动切实时）
data/snapshot.json    导出的数据
CNAME                 （本仓不带 CNAME：apex 与 www 归 dsh-download，见「部署」）
robots.txt            首页可收录，/bench/ 不收录
sitemap.xml / 404.html
```

## 换数据

在源项目里：

```bash
python3 export_snapshot.py          # 重新生成 site/data/snapshot.json
git add -A && git commit -m "snapshot: $(date +%F)" && git push
```

## 部署（现状，2026-11-28）

`easymoreai.com` 与 `www.easymoreai.com` 已被 **dsh-download** 仓占用（那是 DSH 增强包下载页）。
所以这套站挂在同一个域下的子目录，不动首页：

| URL | 内容 | 来自 |
|---|---|---|
| https://easymoreai.com/ | DSH 增强包下载页（原样，只加了一个入口卡片） | `dsh-download/index.html` |
| https://easymoreai.com/ai/ | EasyMore AI 首页 | `dsh-download/ai/` |
| https://easymoreai.com/ai/bench/ | 破甲控制台（静态快照） | `dsh-download/ai/bench/` |

本仓（user site）是同一份内容的镜像：`https://sotirioublytherqbcc408-cpu.github.io/`

### 想要 apex 直接就是这个站

两条命令（会把 dsh-download 的自定义域摘掉，它仍可从 `github.io/dsh-download/` 访问）：

```bash
gh api -X PUT repos/sotirioublytherqbcc408-cpu/dsh-download/pages -f cname=null
gh api -X PUT repos/sotirioublytherqbcc408-cpu/sotirioublytherqbcc408-cpu.github.io/pages -f cname=easymoreai.com
```

回滚同理，把两个 `cname` 反向设回去。DNS 不用动：apex 的 A 记录本来就指向 Pages。
