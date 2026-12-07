# dev-mcp-image

把研发常用的 MCP 服务打成一个容器镜像，附带 VNC 桌面，**浏览器画面可以直接看**。

- 基础镜像：`mcr.microsoft.com/playwright:v1.48.2-noble`（微软官方公开镜像）
- 体积：约 3.9GB（含 Chromium / Firefox / WebKit 与 VNC 桌面）
- 镜像内**不含任何连接信息**，数据库地址、账号、密码全部由连接器在运行时传参

## 一、包含的 MCP

| MCP | 可执行文件 | 工具数 | 用途 |
|---|---|---|---|
| [universal-db-mcp](https://www.npmjs.com/package/@joyous-coder/universal-db-mcp) | `universal-db-mcp` | 42 | 达梦 / MySQL / PostgreSQL 等数据库查询 |
| [chrome-devtools-mcp](https://www.npmjs.com/package/chrome-devtools-mcp) | `chrome-devtools-mcp` | 33 | Chrome DevTools 协议：网络、性能、调试 |
| [@playwright/mcp](https://www.npmjs.com/package/@playwright/mcp) | `playwright-mcp` | 25 | 页面自动化，带快照 |
| [context7](https://www.npmjs.com/package/@upstash/context7-mcp) | `context7-mcp` | 2 | 第三方库文档检索（需能访问 context7.com） |
| [sequential-thinking](https://www.npmjs.com/package/@modelcontextprotocol/server-sequential-thinking) | `mcp-server-sequential-thinking` | 1 | 结构化推理 |

运行时：Node **20.19.5**、Chromium 130（`/ms-playwright/chromium-1140/chrome-linux/chrome`）、VNC `:5900`、noVNC `:6080`。

## 二、构建

```bash
docker build -t dev-mcp:1.0 .
```

注意两点：

1. **不要用 Node 22**：`universal-db-mcp` 的原生依赖会走 node-gyp 编译，基础镜像里没有 g++/make，构建会失败。20.19.x 的 ABI 与 20.18 一致，可直接用预编译包。
2. 下载 Node 用 `tar.gz`，**不要用 `.tar.xz`**：Ubuntu 基础镜像没装 `xz`。

## 三、运行

```bash
docker run -d --name dev-mcp --restart unless-stopped \
  -p 6080:6080 -p 5900:5900 \
  -e VNC_PASSWORD=playwright \
  dev-mcp:1.0
```

- `http://localhost:6080/vnc.html` → 浏览器里看桌面画面（noVNC）
- `5900` → VNC 客户端直连，密码即 `VNC_PASSWORD`
- 端口被占用时改左边那一位即可，容器内始终是 6080 / 5900

可选环境变量：`VNC_GEOMETRY`（默认 `1440x900`）；`VNC_PASSWORD` 留空则关闭 VNC 认证（仅限本地使用）。

## 四、连接器配置

所有连接器统一用 **`docker exec -i` 进常驻容器**。**不要用 `docker run -i`**——容器入口会往 stdout 打 VNC 启动信息，污染 MCP 的 JSON-RPC 流。

MCP 客户端（Claude Desktop / Trae / Cursor / 豆包等）的 stdio 配置，`command` 填 `docker`，`args` 按下面写：

```jsonc
// 1. 达梦（凭据由连接器传，镜像里没有）
{ "command": "docker", "args": ["exec","-i","dev-mcp","universal-db-mcp",
  "--type","dm","--host","<DM_HOST>","--port","5236","--user","<DM_USER>",
  "--password","<DM_PASSWORD>","--database","<DM_DATABASE>","--permission-mode","safe"] }

// 2. playwright
{ "command": "docker", "args": ["exec","-i","dev-mcp","playwright-mcp",
  "--executable-path","/ms-playwright/chromium-1140/chrome-linux/chrome",
  "--no-sandbox","--isolated","--viewport-size","1440x900"] }

// 3. chrome-devtools
{ "command": "docker", "args": ["exec","-i","dev-mcp","chrome-devtools-mcp",
  "-e","/ms-playwright/chromium-1140/chrome-linux/chrome",
  "--headless","--isolated","--chromeArg=--no-sandbox"] }

// 4. sequential-thinking
{ "command": "docker", "args": ["exec","-i","dev-mcp","mcp-server-sequential-thinking"] }

// 5. context7
{ "command": "docker", "args": ["exec","-i","dev-mcp","context7-mcp"] }
```

镜像自带自描述标签，不确定参数时可以直接问镜像：

```bash
docker inspect dev-mcp:1.0 --format '{{json .Config.Labels}}' | jq
```

## 五、已知问题

**chrome-devtools-mcp 有两个硬约束**，不满足会直接报错：

- 必须带 `--chromeArg=--no-sandbox`：容器内是 root，Chrome 默认拒绝以 root 启动，报 `Target closed`。
- **不能加 `--viewport`**：Chromium 130 不支持 `Browser.setContentsSize`，报 `wasn't found`。要看窗口大小用 VNC 的 `VNC_GEOMETRY`。

**context7 依赖外网**：容器访问不到 `context7.com` 时，服务能起来但工具调用会一直挂住，需配代理：

```bash
docker run -d --name dev-mcp -e HTTPS_PROXY=http://<proxy>:<port> ...
```

## 六、阿里云镜像仓库自动构建

1. 阿里云「容器镜像服务 → 个人实例 → 镜像仓库 → 创建镜像仓库」
2. 代码源选 **GitHub**，授权后选择本仓库
3. 构建设置勾选「代码变更自动构建镜像」
4. 构建规则：分支 `main`、Dockerfile 路径 `/Dockerfile`、构建上下文 `/`、镜像版本 `latest`
5. 之后每次 push 到 `main` 会自动构建并推送到 `<registry>/<namespace>/dev-mcp-image`

> 构建机在杭州时，`mcr.microsoft.com` 偶有超时；失败就把「海外机器构建」勾上。

## 七、License

MIT