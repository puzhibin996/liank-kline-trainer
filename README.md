# 练K · K 线训练营

<p align="center">
  <img src="docs/logo.png" width="132" alt="练K App Icon" />
</p>

<h3 align="center">用真实历史行情做逐根回放，自己决定何时出手 —— 把盘感练成肌肉记忆。</h3>

一个 Flutter 多端应用（Web / Android / Windows / 微信小程序）+ Node 20 同源聚合服务：随机抽取 A 股真实历史区间，K 线一根一根往前走，你在不知道未来的情况下买入、卖出、控制仓位，结束后生成复盘报告并沉淀为可回看、可分享的训练记录。在训练之外，还提供全市场行情、今日情绪归因、热点新闻多空映射、政策与行业会议决策聚合等投研辅助模块。

<p align="center">
  <a href="releases/liank-v1.2.0.apk"><b>⬇️ 下载 Android APK（v1.2.0）</b></a>
  &nbsp;·&nbsp;
  <a href="releases/liank-windows-v1.2.0.zip"><b>⬇️ 下载 Windows 桌面版（v1.2.0）</b></a>
  &nbsp;·&nbsp;
  <a href="https://37oldluswtsxugzbi2o.traesite.cn">🌐 在线预览（Web）</a>
</p>

> **安装说明**
> - **Android APK**：通用版（arm64-v8a / armeabi-v7a / x86_64 全架构），Android 7.0+ 可直接安装。首次安装需在系统设置中允许「安装未知来源应用」。使用 Debug 签名分发，仅用于体验与学习，请勿用于正式上架。
> - **Windows 桌面版**：解压 `liank-windows-v1.2.0.zip` 后双击 `ktrain.exe`。需保留同目录的 `flutter_windows.dll` 与 `data/` 文件夹；桌面端通过已部署的线上聚合接口获取行情、热点与政策数据，运行时需要联网。
> - **微信小程序**：源码位于 `liank-miniapp/`，发布包见 `releases/liank-weapp-v1.0.0.zip`。
>
> 当前版本 **v1.2.0**，完整改动见 [v1.2.0 迭代说明](docs/releases/v1.2.0.md)（上一版见 [v1.1.0](docs/releases/v1.1.0.md)）。

在线预览：<https://37oldluswtsxugzbi2o.traesite.cn>（私有站点，需站点授权访问）

---

## 最新界面截图

### 桌面端（Web / Windows）

<p>
  <img src="docs/screenshots/desktop/01-train.png" width="49%" alt="训练首页" />
  <img src="docs/screenshots/desktop/02-today.png" width="49%" alt="今日 K 线与情绪归因" />
</p>
<p>
  <img src="docs/screenshots/desktop/03-forum.png" width="49%" alt="热点论坛与多空映射" />
  <img src="docs/screenshots/desktop/04-market.png" width="49%" alt="全市场行情" />
</p>
<p>
  <img src="docs/screenshots/desktop/05-policy.png" width="49%" alt="政策与行业会议决策聚合" />
  <img src="docs/screenshots/desktop/06-strategy.png" width="49%" alt="策略库" />
</p>
<p>
  <img src="docs/screenshots/desktop/07-profile.png" width="49%" alt="我的档案" />
</p>

### 手机端（政策页三 Tab + 首页）

<p>
  <img src="docs/screenshots/mobile/01-home.png" width="24%" alt="手机端训练首页" />
  <img src="docs/screenshots/mobile/02-policy-meetings.png" width="24%" alt="政策页 · 会议时间轴" />
  <img src="docs/screenshots/mobile/03-policy-decisions.png" width="24%" alt="政策页 · 决策内容流" />
  <img src="docs/screenshots/mobile/04-policy-insights.png" width="24%" alt="政策页 · 结论与大局观" />
</p>

---

## 功能特性

### 训练
- **随机区间回放**：从 2019-01-02 ~ 2026-12-10 的日线中随机抽取 180 个交易日作为一个训练周期，隐藏后续走势。
- **分时训练**：按交易日切分 5 分钟 K 线，每天 48 根，逐根揭示，可在任意一根成交。
- **盘后当日盘面训练**：交易日 15:05–23:55 开放，按当日真实分时逐根回放，消息实时弹出，训练收盘后决策。
- **图表能力**：自绘 K 线，支持双指缩放、拖动回看、十字光标、趋势线 / 黄金分割画线。
- **指标与策略线**：MA5 / MA10 / MA20（策略线）/ MA60、BOLL(20,2) 上下轨与通道、成本线；副图可切换 MACD / KDJ / RSI，成交量常驻。
- **时间维度切换**：日线与分时互切，分时缩放到足够宽时自动进入日线视图，放大回 5 分钟。
- **交易规则**：T+1、100 股整手、佣金 0.025%（最低 5 元）、印花税 0.05%（卖出）、过户费 0.001%；按 1/4、1/3、1/2 仓位一键下单或输入数量下单，支持「结算」一次性平仓。
- **复盘报告**：胜率、盈亏比、最大回撤、交易明细与关键决策点回顾。
- **训练记录**：每局复盘自动落库，提供历史列表、日线 / 分时筛选与汇总统计（训练次数、胜率、平均收益率、最大回撤、平均评分、盈利局数、累计交易、平均超额）。
- **复盘分享**：复盘页一键生成分享长图，Web 直接下载 PNG，Android / Windows 保存到 `.ktrain/exports`，同时支持复制文字摘要。
- **本地落库**：Web 端写入 `localStorage`，桌面端写入 `%APPDATA%/.ktrain/db.json`，交易记录、复盘记录与本地用户绑定。
- **策略库**：随机盯盘、平台突破、趋势回踩、支撑反转、做空特训五种专项训练，按完成次数记录熟练度。

### 桌面端
- **Windows 桌面版**：窗口默认 1440×900 居中启动；宽窗口下左侧导航 + 三栏 / 两栏响应式内容；训练器支持空格播放 / 暂停、方向键下一根、B 买入、S 卖出、Esc 退出沉浸等快捷键。

### 今日 K 线与情绪归因
- **最近交易日**：读取腾讯公开行情，展示上证 / 深证 / 北证涨跌家数、成交额、主力净流入与涨跌停统计。
- **情绪温度**：按涨跌广度、涨跌强度、涨跌停极值、资金流向四因子合成 0–100 温度，给出「过热 / 活跃 / 回暖 / 退潮 / 冰点」阶段与仓位提示。
- **情绪归因**：拆解每个因子的得分与拖累项，给出结论与盘面驱动；支持进入情绪详情页查看完整走势与归因。
- **板块排行**：行业板块涨跌幅、领涨股、资金净流入与个股数，可按板块查看成分股。

### 热点论坛
- **三源聚合**：自建代理合并金十数据、东方财富、新浪财经快讯，45 秒自动捕捉，支持重要 / A股 / 宏观 / 海外筛选。
- **多空映射**：逐条标注利好 / 利空 / 中性，给出影响板块与多空分析依据，可展开查看完整内容。
- **板块联动**：汇总当日利好、利空、中性条数，并关联当日板块涨跌。

### 全市场行情
- **全市场快照**：覆盖沪深北全部 A 股、行业板块与资金流，展示涨跌家数、上涨下跌比与主力净流入合计。
- **多维排序**：涨幅榜、跌幅榜、主力净流入、成交额、换手率，支持按代码 / 名称搜索。
- **板块与龙头**：行业板块、龙头识别、资金偏好三个视图；点击板块查看成分股，再进入标准分时线。
- **标准分时线**：同源代理获取分时数据，失败自动重试，支持查看个股当日分时走势。

### 政策与行业会议决策聚合
- **多源采集**：覆盖政务政策库（中国政府网国务院文件 + 部门文件）、部委（中国人民银行、国家统计局）、交易所（上海证券交易所）、财经快讯（新浪 7×24、东方财富）与科技媒体（InfoQ 中国、开源中国、IT之家）共 9 个公开源；单源独立 18 秒超时与 1 次重试，失败只标红自身、沿用上次成功数据，不中断整体。
- **去重与结构化**：按标题归一化跨源去重，按来源优先级合并；自动标注文种、发文机关、发文字号、领域（14 类）、关联板块、决策强度（1–5）、关键决策句与量化目标。
- **政务会议时间轴**：进行中 / 未召开（含倒计时）/ 已结束三态；会议通稿自动并入，已结束与进行中会议展示决定内容；每条标注「已确认 / 惯例推算」并给出依据。
- **行业大会日历**：16 个金融 / AI / 技术年度大会的当年与次年两届，含城市、议题方向、关联板块与官网；会期临近时聚合相关报道，无报道时如实留空。
- **结论与证据**：8 类规则结论卡片（发布密度、议题集中度、最高层级决策、文件结构、可验证量化目标、会议节点、未来行业大会、关联板块热度），每张带指标值、详细说明、生成依据、置信度与证据链接。
- **大局观判断**：按支持 / 约束类关键词计数、文件层级、规则类与执行类结构、发布节奏、议题焦点与会议节点规则推导政策取向，输出判断句、六项驱动、风险限制、统计口径与证据，置顶展示并可点开查看详情。
- **详情面板**：点击条目在当前页打开右侧抽屉（手机端全屏），展示元信息、摘要、关键决策句、量化目标、领域与板块、正文；正文缺失时按需自动抓取一次并缓存，失败给出原文链接与重新抓取按钮；媒体源只保存标题、摘要与链接。
- **筛选与同步**：7 / 30 / 90 天时间范围、Top5 领域快捷筛选、标题 / 摘要 / 关键句搜索；服务端每 10 分钟自动聚合（手动刷新与自动同步互斥），客户端显示「下次同步 N 分钟后」倒计时，页面不可见时暂停。
- **外链可点击**：原文、证据与大会官网均可点击，Web 端在新标签页打开，桌面与移动端复制链接并提示。

### 多端与响应式
- **三套独立布局**：Web/PC ≥1280px 三栏并排（政策页各栏独立滚动）；平板 768–1279px 两栏、右栏内容纵向堆叠；手机 <768px 单列 + 底部 Tab（会议 / 决策 / 结论），详情全屏。
- **多端产物**：Flutter Web、Android APK、Windows 桌面 exe、微信小程序。

### 数据源
| 来源 | 用途 | 是否需要密钥 |
| --- | --- | --- |
| BaoStock | 历史日线（默认数据源） | 否 |
| AKShare | 历史日线（可在「我的」页切换） | 否 |
| 腾讯行情 | 今日 K 线、分时数据 | 否 |
| 金十 / 东方财富 / 新浪 | 热点快讯、全市场快照、财经快讯 | 否 |
| 中国政府网政策库 / 中国人民银行 / 国家统计局 / 上海证券交易所 | 政策文件、部委发布、交易所动态 | 否 |
| InfoQ 中国 / 开源中国 / IT之家 | 科技媒体资讯（只保留标题、摘要与链接） | 否 |

---

## 技术架构

```
┌──────────────────────────────────────────────┐
│  Flutter 多端（Web / Android / Windows / 小程序）│
│  ├─ 训练大厅 / 训练器 / 复盘 / 策略库            │
│  ├─ 今日 K 线 / 情绪归因 / 热点论坛 / 全市场行情  │
│  ├─ 政策与行业会议决策聚合（三端响应式）          │
│  └─ 自绘 K 线 + 指标引擎 + 分时图                │
└──────────────────┬───────────────────────────┘
                   │ 同源请求（桌面端回退线上域名）
┌──────────────────▼───────────────────────────┐
│  Node 20 轻量服务 (server/)                    │
│  ├─ 静态托管 build/web（ETag / gzip / SPA 回退）│
│  ├─ /api/flash、/api/news/today                │
│  ├─ /api/market/overview、/sector、/intraday   │
│  ├─ /api/market/sentiment/trend                │
│  ├─ /api/policy/overview、/api/policy/detail   │
│  └─ /api/health                                │
└──────────────────┬───────────────────────────┘
                   │
   金十 / 东财 / 新浪 / 腾讯 / 政府网 / 部委 / 交易所 / 科技媒体
```

- 前端：Flutter 3.38+、Dart 3.13+，自定义 `CustomPainter` 绘制 K 线、指标与分时，无图表第三方库。
- 后端：Node 20，**零第三方依赖**，仅用内置 `http` / `fetch` / `zlib`。
- 聚合策略：多源并行抓取（单源独立超时隔离）→ 时区归一 → 标题去重 → 优先级合并 → 内存缓存 → 失败沿用上次成功数据。
- 静态资源：ETag / 304、Range 请求、SPA 回退、文本资源 gzip。

---

## 目录结构

```
├─ lib/
│  ├─ core/            # 主题、格式化、响应式断点、外链打开
│  ├─ data/            # 数据仓库、指标计算、内置行情读取
│  ├─ engine/          # 回放引擎、训练日志
│  ├─ models/          # 数据模型
│  ├─ screens/         # 首页、训练器、复盘、今日、情绪详情、热点、行情、政策、策略、我的
│  ├─ services/        # 本地存储、在线行情与快讯、情绪归因、新闻映射、盘后训练、政策聚合
│  └─ widgets/         # K 线图、分时图、新闻分析面板等自绘组件
├─ assets/market/      # 内置行情数据包（日线 / 5 分钟 / manifest）
├─ server/             # 聚合代理与静态托管
│  ├─ server.js
│  ├─ build.sh
│  └─ run.sh
├─ liank-miniapp/      # 微信小程序版本源码
├─ releases/           # Android APK、Windows 桌面版、小程序发布包
├─ tools/              # Python 采集、导出与图标生成脚本
├─ test/               # 单元测试与流程测试（55 项）
├─ docs/
│  ├─ screenshots/     # 最新界面截图（desktop / mobile）
│  └─ releases/        # 版本迭代说明
└─ .github/workflows/  # APK / Windows 构建与 Release 发布
```

---

## 快速开始

### 环境要求
- Flutter 3.38 或更高（Dart 3.13+）
- Node.js 20+（仅运行聚合接口时需要）
- Chrome / Edge 等现代浏览器；构建 Windows 桌面版需 Visual Studio（含 C++ 桌面开发负载）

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

### 构建 Windows 桌面版

```bash
flutter build windows --release
# 产物目录：build/windows/x64/runner/Release/
# 运行 ktrain.exe，需保留同目录的 flutter_windows.dll 与 data/
```

桌面端没有同源服务，行情、热点与政策接口会自动回退到已部署的线上域名 `https://37oldluswtsxugzbi2o.traesite.cn`。

---

## 部署教程

### 方式一：纯静态托管（最简单）

适用于 GitHub Pages、Vercel、Netlify、对象存储、Nginx 等。

```bash
flutter build web --release
# 将 build/web 目录整体上传即可
```

> 纯静态部署没有 `/api/*`，热点页会回退到金十直连；今日 K 线不受影响。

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

本项目实际采用该方式：同一域名既托管前端，也提供 `/api/*` 聚合接口。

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

---

## API

| 接口 | 说明 |
| --- | --- |
| `GET /api/health` | 运行时长、缓存时间与各数据源健康度 |
| `GET /api/flash?limit=60` | 金十 / 东财 / 新浪快讯聚合，20 秒缓存 |
| `GET /api/news/today` | 当日消息时间线，覆盖整个交易日 |
| `GET /api/market/overview?force=1` | 全市场快照：沪深北个股、行业板块与资金流 |
| `GET /api/market/sector?code=...` | 行业板块成分股 |
| `GET /api/market/intraday?code=...` | 个股分时数据（同源代理） |
| `GET /api/market/sentiment/trend` | 当日情绪走势采样点 |
| `GET /api/policy/overview?range=7\|30\|90` | 政策与会议聚合：条目、会议时间轴、行业大会、8 类结论、大局观、源健康度与同步倒计时 |
| `GET /api/policy/detail?id=...` | 政策条目详情，正文按需抓取一次并缓存 |

### `GET /api/flash` 返回示例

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

### `GET /api/policy/overview` 主要字段

- `sources`：每个来源的 `ok / count / ms / stale / error`，用于状态条展示健康度。
- `kpi`：`decisionCount / ongoingMeetings / upcomingNodes / topField / highLevel`。
- `items`：结构化条目，含 `kind / org / docNo / pubDate / summary / strength / tags / sectors / keyPoints / targets / url`。
- `meetings` / `industryEvents`：会议时间轴与行业大会，含 `status`（进行中 / 未召开 / 已结束）、`confidence`（已确认 / 惯例推算）、`basis`、`decisions`、`reports`、`website`。
- `conclusions`：8 类结论，每张含 `metric / detail / basis / confidence / evidence`。
- `outlook`：大局观判断，含 `stance / headline / summary / drivers / risks / basis / evidence`。
- `fieldStats` / `sectorStats` / `agenda`：议题分布、板块热度与前瞻日程。
- `nextSyncInSeconds` / `intervalSeconds`：同步倒计时（服务端 10 分钟缓存）。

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

当前共 55 项测试，覆盖：训练周期与数据规模、日线 / 分时完整训练闭环、盘后当日训练、训练记录汇总统计、复盘分享入口、在线行情与快讯解析、全市场与分时图、情绪归因与走势、新闻多空映射、政策聚合与详情解析、手机与桌面响应式布局。

---

## 已知限制

- 免费行情、快讯与政策接口无 SLA，可能变更字段或限流；商用前请确认授权范围。
- 聚合缓存为进程内内存，不跨实例；多实例部署时各实例独立抓取。
- 热点只保留实时流，不落库，暂不支持历史回溯。
- 政策聚合的行业大会会期按历年举办月份推算并标注「惯例推算」，官方公布后需替换；政务原文多为 PDF 附件，正文覆盖率有限；央行无公开列表，改用政府网部委文件按机关过滤。
- 政策结论与大局观判断由公开文本与固定规则生成，不含预测模型，不构成投资建议。
- 15:30 自动更新依赖 App 处于打开状态，不是系统级后台推送。
- 数据仅用于学习与训练，不构成任何投资建议。

---

## License

[MIT](LICENSE)
