# 练K · K 线训练营

<p align="center">
  <img src="docs/logo.png" width="132" alt="练K App Icon" />
</p>

<h3 align="center">用真实历史行情做逐根回放，自己决定何时出手 —— 把盘感练成肌肉记忆。</h3>

一个 Flutter 应用（Web / Android / Windows）：随机抽取 A 股真实历史区间，K 线一根一根往前走，你在不知道未来的情况下买入、卖出、控制仓位，结束后生成复盘报告并沉淀为可回看、可分享的训练记录。项目内置 6 只标的 2019–2026 的日线与 5 分钟数据，并附带一个 Node 热点聚合接口。

<p align="center">
  <a href="https://github.com/puzhibin996/liank-kline-trainer/releases/download/v1.1.0/liank-v1.1.0.apk"><b>⬇️ 下载 Android APK（v1.1.0）</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/puzhibin996/liank-kline-trainer/releases/download/v1.1.0/liank-v1.1.0-windows-x64.zip"><b>⬇️ 下载 Windows 桌面版（v1.1.0）</b></a>
  &nbsp;·&nbsp;
  <a href="https://37oldluswtsxugzbi2o.traesite.cn">🌐 在线预览（Web）</a>
</p>

> **安装说明**：APK 为通用版（arm64-v8a / armeabi-v7a / x86_64 全架构），Android 7.0+ 可直接安装，首次安装需允许「安装未知来源应用」。Windows 版解压 zip 后运行 `ktrain.exe` 即可，无需安装运行时。两端均使用 Debug 签名/未签名分发，仅用于体验与学习，请勿用于正式上架。
>
> 当前版本 **v1.1.0**，完整改动见 [v1.1.0 迭代说明](docs/releases/v1.1.0.md)。

<p>
  <img src="docs/screenshots/01-home.png" width="240" />
  <img src="docs/screenshots/04-trainer.png" width="240" />
</p>
<p>
  <img src="docs/screenshots/02-today.png" width="240" />
  <img src="docs/screenshots/03-forum.png" width="240" />
</p>

在线预览：<https://37oldluswtsxugzbi2o.traesite.cn>（私有站点，需站点授权访问）

---

## 功能特性

### 训练
- **随机区间回放**：从 2019-01-02 ~ 2026-12-10 的日线中随机抽取 180 个交易日作为一个训练周期，隐藏后续走势。
- **分时训练**：按交易日切分 5 分钟 K 线，每天 48 根，逐根揭示，可在任意一根成交。
- **图表能力**：自绘 K 线，支持双指缩放、拖动回看、十字光标、趋势线 / 黄金分割画线。
- **指标与策略线**：MA5 / MA10 / MA20（策略线）/ MA60、BOLL(20,2) 上下轨与通道、成本线；副图可切换 MACD / KDJ / RSI，成交量常驻。
- **时间维度切换**：日线与分时互切，分时缩放到足够宽时自动进入日线视图，放大回 5 分钟。
- **交易规则**：T+1、100 股整手、佣金 0.025%（最低 5 元）、印花税 0.05%（卖出）、过户费 0.001%；按 1/4、1/3、1/2 仓位一键下单，支持「结算」一次性平仓。
- **复盘报告**：胜率、盈亏比、最大回撤、交易明细与关键决策点回顾。
- **训练记录（v1.1.0 新增）**：每局复盘自动落库，提供历史列表、日线 / 分时筛选与汇总统计（训练次数、胜率、平均收益率、最大回撤、平均评分、盈利局数、累计交易、平均超额）。
- **复盘分享（v1.1.0 新增）**：复盘页一键生成分享长图，Web 直接下载 PNG，Android / Windows 保存到 `.ktrain/exports`，同时支持复制文字摘要。
- **本地落库**：Web 端写入 `localStorage`，桌面端写入 `%APPDATA%/.ktrain/db.json`，交易记录、复盘记录与本地用户绑定。

### 桌面端
- **Windows 桌面版（v1.1.0 新增）**：宽窗口下左侧导航 + 内容最大宽度约束，训练器支持空格播放/暂停、方向键下一根、B 买入、S 卖出等快捷键；窗口默认 1440×900 居中启动。

### 数据
- **今日 K 线**：读取腾讯公开行情，展示最新一日的开高低收、涨跌幅、成交量与近 6 日迷你 K 线；工作日 15:30 自动更新并提示。
- **热点论坛**：通过自建聚合接口合并金十、东方财富、新浪财经快讯，45 秒自动捕捉，支持重要 / A股 / 宏观 / 海外筛选与展开阅读。

### 数据源
| 来源 | 用途 | 是否需要密钥 |
| --- | --- | --- |
| BaoStock | 历史日线（默认数据源） | 否 |
| AKShare | 历史日线（可在「我的」页切换） | 否 |
| 腾讯行情 | 今日 K 线 | 否 |
| 金十 / 东方财富 / 新浪 | 热点快讯（经自建代理聚合） | 否 |

---

## 技术架构

```
┌─────────────────────────────┐
│  Flutter Web / Android / Win │
│  ├─ 训练大厅 / 训练器 / 复盘   │
│  ├─ 训练记录 / 复盘分享        │
│  ├─ 今日 K 线 / 热点论坛       │
│  └─ 自绘 K 线 + 指标引擎       │
└──────────────┬──────────────┘
               │ 同源请求
┌──────────────▼──────────────┐
│  Node 20 轻量服务 (server/)   │
│  ├─ 静态托管 build/web        │
│  ├─ GET /api/flash            │
│  └─ GET /api/health           │
└──────────────┬──────────────┘
               │
   金十 / 东方财富 / 新浪财经
```

- 前端：Flutter 3.38+、Dart 3.13+，自定义 `CustomPainter` 绘制 K 线与指标，无图表第三方库。
- 后端：Node 20，**零第三方依赖**，仅用内置 `http` / `fetch` / `zlib`。
- 聚合策略：三源并行抓取（单源 7 秒超时隔离）→ 时区归一 → 标题去重 → 时间倒序 → 20 秒内存缓存 → 失败沿用上次成功数据。
- 静态资源：ETag / 304、Range 请求、SPA 回退、文本资源 gzip。

---

## 目录结构

```
├─ lib/
│  ├─ core/            # 主题、格式化、通用 UI
│  ├─ data/            # 数据仓库、指标计算、内置行情读取
│  ├─ engine/          # 回放引擎、训练日志
│  ├─ models/          # 数据模型
│  ├─ screens/         # 首页、训练器、复盘、行情、策略、我的、今日、热点
│  ├─ services/        # 本地存储、在线行情与快讯
│  └─ widgets/         # K 线图等自绘组件
├─ assets/market/      # 内置行情数据包（日线 / 5 分钟 / manifest）
├─ server/             # 聚合代理与静态托管
│  ├─ server.js
│  ├─ build.sh
│  └─ run.sh
├─ tools/              # Python 采集与导出脚本（BaoStock / AKShare）
├─ test/               # 单元测试与流程测试
├─ docs/
│  ├─ screenshots/     # 界面截图
│  └─ releases/        # 版本迭代说明
└─ .github/workflows/  # APK / Windows 构建与 Release 发布
```

---

## 快速开始

### 环境要求
- Flutter 3.38 或更高（Dart 3.13+）
- Node.js 20+（仅运行聚合接口时需要）
- Chrome / Edge 等现代浏览器

### 本地运行

```bash
# 1. 安装依赖
flutter pub get

# 2. 启动前端（默认 http://localhost:8080）
flutter run -d chrome
```

此时没有 `/api/flash`，热点页会自动回退到金十直连，功能不受影响。

### 联调完整链路（含聚合接口）

```bash
# 1. 构建 Web 产物
flutter build web --release

# 2. 把产物放进 server/public
#    Windows:  robocopy build\web server\public /E
#    macOS/Linux:  rm -rf server/public && cp -r build/web server/public

# 3. 启动同源服务（静态 + API）
PORT=8000 node server/server.js
# 浏览器打开 http://localhost:8000
```

---

## 部署教程

### 方式一：纯静态托管（最简单）

适用于 GitHub Pages、Vercel、Netlify、对象存储、Nginx 等。

```bash
flutter build web --release
# 将 build/web 目录整体上传即可
```

> 纯静态部署没有 `/api/flash`，热点页会回退到金十直连；今日 K 线不受影响。

### 方式二：Node 同源部署（推荐，含聚合接口）

把静态产物与 `server.js` 部署在一起，前后端同源，无 CORS 问题。

**Docker**

```dockerfile
FROM node:20-alpine
WORKDIR /app
COPY server/server.js server/package.json server/run.sh ./
COPY build/web ./public
ENV PORT=8000
EXPOSE 8000
CMD ["node", "server.js"]
```

```bash
flutter build web --release
docker build -t liank-kline .
docker run -d -p 8000:8000 --name liank liank-kline
```

**Linux 服务器 + systemd**

```bash
# 目录约定：/srv/liank/{server.js, public/}
PORT=8000 node /srv/liank/server.js
```

```ini
# /etc/systemd/system/liank.service
[Unit]
Description=LianK Kline Trainer
After=network.target

[Service]
WorkingDirectory=/srv/liank
Environment=PORT=8000
ExecStart=/usr/bin/node /srv/liank/server.js
Restart=always

[Install]
WantedBy=multi-user.target
```

**Nginx 反向代理**

```nginx
server {
    listen 80;
    server_name your-domain.com;

    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_read_timeout 60s;
    }
}
```

### 方式三：Trae 部署平台（FunctionWeb）

本项目实际采用该方式：同一域名既托管前端，也提供 `/api/flash`。

`execution.json`：

```json
{
  "schema_version": 1,
  "build": {
    "runtime_key": "nodejs20",
    "build_script": "build.sh",
    "output_dir": "dist",
    "environment": {},
    "timeout_seconds": 3600
  },
  "runtime": {
    "runtime_key": "nodejs20",
    "start_script": "run.sh",
    "port": 8000,
    "environment": {}
  }
}
```

`build.sh`：

```sh
#!/bin/sh
set -eu
mkdir -p dist
cp server.js run.sh dist/
cp -R public dist/public
chmod 755 dist/run.sh
```

`run.sh`：

```sh
#!/bin/sh
set -eu
exec node server.js
```

打包目录（注意脚本需保留 LF 换行与可执行权限）：

```
package/
├─ server.js
├─ package.json
├─ build.sh
├─ run.sh
├─ execution.json
└─ public/          # flutter build web --release 的产物
```

```bash
trae-deploy deployments create \
  --site-id <SITE_ID> \
  --type function-web \
  --source-dir ./package \
  --execution-config ./package/execution.json \
  --title "练K · 热点聚合" \
  --description "同源托管 Flutter Web 与 /api/flash 聚合接口"
```

### 方式四：打包 Android APK

```bash
# 1) 生成应用图标（可选，仓库已内置产物）
python tools/gen_app_icon.py

# 2) 构建通用 release 包
flutter build apk --release

# 产物：build/app/outputs/flutter-apk/app-release.apk
```

应用名称为「练K」，包名 `com.ktrain.ktrain`，图标为自绘的 K 线图形（白色 K 主体 + 红色阳线臂 / 绿色阴线臂，深蓝底），
同时输出 Android 自适应图标（adaptive icon）、mipmap 多密度位图与 Web PWA 图标。

如需自有签名，在 `android/app/build.gradle.kts` 中替换 `signingConfigs` 并配置 `key.properties`。

### 方式五：打包 Windows 桌面版

```bash
# 1) 在 Windows（需 Visual Studio 2022 + Desktop development with C++）上构建
flutter build windows --release

# 2) 产物位于 build\windows\x64\runner\Release\
#    将整个 Release 目录压缩为 zip 分发，入口为 ktrain.exe
```

也可以在 GitHub Actions 中由 `windows-latest` 自动构建，见 `.github/workflows/release.yml`。

---

## API

### `GET /api/flash`

| 参数 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `limit` | int | 60 | 返回条数，范围 1–120 |

```json
{
  "updatedAt": "2026-12-11T16:11:46.238Z",
  "stale": false,
  "sources": [
    { "id": "jin10", "name": "金十数据", "ok": true, "count": 48, "ms": 216 },
    { "id": "eastmoney", "name": "东方财富", "ok": true, "count": 80, "ms": 313 },
    { "id": "sina", "name": "新浪财经", "ok": true, "count": 80, "ms": 154 }
  ],
  "items": [
    {
      "id": "jin10-20261211160900003800",
      "time": "2026-12-11T16:09:00+08:00",
      "title": "两市成交额突破万亿",
      "content": "沪深两市成交额突破 1 万亿元。",
      "source": "金十数据",
      "provider": "jin10",
      "important": true,
      "url": ""
    }
  ],
  "tookMs": 382
}
```

### `GET /api/health`

返回运行时长、缓存时间与各数据源健康度，便于探活与排查。

---

## 数据管线

内置数据由 `tools/` 下的脚本采集并导出为 JSON：

```bash
# 采集多年历史（BaoStock 日线 / 5 分钟，AKShare 日线）
python tools/collect_history_market.py

# 导出到 assets/market/
python tools/export_history_data.py

# 重新构建
flutter build web --release
```

当前内置规模：

| 数据 | 区间 | 规模 |
| --- | --- | --- |
| 日线 | 2019-01-02 ~ 2026-12-10 | 6 标的 × 1,926 根（BaoStock + AKShare 双源） |
| 5 分钟 | 2023-01-03 ~ 2026-12-10 | 6 标的 × 45,792 根（954 个交易日 × 48 根） |

标的一览：贵州茅台 600519、平安银行 000001、比亚迪 002594、宁德时代 300750、中国平安 601318、五粮液 000858。

---

## 测试

```bash
flutter analyze
flutter test
```

覆盖：训练周期与数据规模、日线 / 分时完整训练闭环、训练记录汇总统计、复盘分享入口、宽屏桌面布局、在线行情与快讯解析、聚合接口响应解析。

---

## 已知限制

- 免费行情与快讯接口无 SLA，可能变更字段或限流；商用前请确认授权范围。
- 聚合缓存为进程内内存，不跨实例；多实例部署时各实例独立抓取。
- 热点只保留实时流，不落库，暂不支持历史回溯。
- 15:30 自动更新依赖 App 处于打开状态，不是系统级后台推送。
- 数据仅用于学习与训练，不构成任何投资建议。

---

## License

[MIT](LICENSE)
