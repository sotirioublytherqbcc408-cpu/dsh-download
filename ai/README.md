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
CNAME                 easymoreai.com
robots.txt            首页可收录，/bench/ 不收录
sitemap.xml / 404.html
```

## 换数据

在源项目里：

```bash
python3 export_snapshot.py          # 重新生成 site/data/snapshot.json
git add -A && git commit -m "snapshot: $(date +%F)" && git push
```

## 部署

GitHub Pages，分支 `main` 根目录，自定义域 `easymoreai.com`（`CNAME` 已在仓库里）。
DNS：`A @ 185.199.108.153 / 109 / 110 / 111`，`CNAME www → <user>.github.io`。
