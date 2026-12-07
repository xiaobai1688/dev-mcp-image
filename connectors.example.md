# 连接器配置模板

把占位符替换成你自己的值即可。**不要把自己的真实地址、账号、密码提交到这个文件**——它是公开的。

镜像内不含任何连接信息，所有连接参数都在这里由客户端传入。

## 通用规则

- stdio 传输，`command` 统一是 `docker`
- 必须 `docker exec -i` 进**已在运行**的容器，容器名默认 `dev-mcp`
- 不要用 `docker run -i`：入口脚本会打 VNC 启动日志到 stdout，破坏 JSON-RPC
- 容器停止 = 所有连接器同时失效，所以用 `--restart unless-stopped`

## 1. 数据库（universal-db-mcp）

占位符：`{{DM_HOST}}` `{{DM_PORT}}` `{{DM_USER}}` `{{DM_PASSWORD}}` `{{DM_DATABASE}}`

```
docker exec -i dev-mcp universal-db-mcp --type dm --host {{DM_HOST}} --port {{DM_PORT}} --user {{DM_USER}} --password {{DM_PASSWORD}} --database {{DM_DATABASE}} --permission-mode safe
```

- `--type` 支持 `dm` / `mysql` / `postgres` 等，按库类型改
- `--permission-mode safe` 会限制为只读，生产库务必保留
- 建议给 MCP 单独建只读账号，不要用管理员账号

## 2. 浏览器自动化（playwright-mcp）

```
docker exec -i dev-mcp playwright-mcp --executable-path /ms-playwright/chromium-1140/chrome-linux/chrome --no-sandbox --isolated --viewport-size 1440x900
```

无占位符。`--isolated` 表示每次会话用临时用户目录，互不干扰。

## 3. DevTools 调试（chrome-devtools-mcp）

```
docker exec -i dev-mcp chrome-devtools-mcp -e /ms-playwright/chromium-1140/chrome-linux/chrome --headless --isolated --chromeArg=--no-sandbox
```

无占位符。两个坑：必须 `--chromeArg=--no-sandbox`；**不能加 `--viewport`**（Chromium 130 不支持）。

## 4. 结构化推理（sequential-thinking）

```
docker exec -i dev-mcp mcp-server-sequential-thinking
```

无占位符，无外部依赖。

## 5. 文档检索（context7）

```
docker exec -i dev-mcp context7-mcp
```

可选：`--api-key {{CONTEXT7_API_KEY}}`，不填走匿名额度。需要容器能访问 `context7.com`，不通时给容器加 `HTTPS_PROXY`。

## 客户端示例（JSON）

```jsonc
{
  "mcpServers": {
    "docker-dm": {
      "command": "docker",
      "args": ["exec","-i","dev-mcp","universal-db-mcp",
               "--type","dm","--host","{{DM_HOST}}","--port","{{DM_PORT}}",
               "--user","{{DM_USER}}","--password","{{DM_PASSWORD}}",
               "--database","{{DM_DATABASE}}","--permission-mode","safe"]
    },
    "playwright": {
      "command": "docker",
      "args": ["exec","-i","dev-mcp","playwright-mcp",
               "--executable-path","/ms-playwright/chromium-1140/chrome-linux/chrome",
               "--no-sandbox","--isolated","--viewport-size","1440x900"]
    },
    "chrome-devtools": {
      "command": "docker",
      "args": ["exec","-i","dev-mcp","chrome-devtools-mcp",
               "-e","/ms-playwright/chromium-1140/chrome-linux/chrome",
               "--headless","--isolated","--chromeArg=--no-sandbox"]
    },
    "sequential-thinking": {
      "command": "docker",
      "args": ["exec","-i","dev-mcp","mcp-server-sequential-thinking"]
    },
    "context7": {
      "command": "docker",
      "args": ["exec","-i","dev-mcp","context7-mcp"]
    }
  }
}
```

## 验证单个连接器是否真的可用

握手成功不代表能用。用最小的工具调用验证：

```bash
printf '%s\n' \
 '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}' \
 '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
 '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' \
 | docker exec -i dev-mcp universal-db-mcp --type dm --host {{DM_HOST}} --port {{DM_PORT}} \
   --user {{DM_USER}} --password {{DM_PASSWORD}} --database {{DM_DATABASE}} --permission-mode safe
```

返回里带 `tools` 数组才算通。