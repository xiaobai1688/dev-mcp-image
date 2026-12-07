# 研发常用 MCP 一体化镜像（含 VNC 桌面，可看浏览器画面）
# 基础镜像用微软官方公开镜像，任何构建机都能拉到
FROM mcr.microsoft.com/playwright:v1.48.2-noble

ENV DEBIAN_FRONTEND=noninteractive \
    NPM_CONFIG_REGISTRY=https://registry.npmmirror.com \
    PLAYWRIGHT_BROWSERS_PATH=/ms-playwright \
    CHROME_BIN=/ms-playwright/chromium-1140/chrome-linux/chrome \
    DISPLAY=:1 \
    VNC_PORT=5900 \
    NOVNC_PORT=6080 \
    VNC_PASSWORD=playwright

# ── 1. VNC 桌面：Xtigervnc 提供 X server，noVNC 提供网页客户端 ──────────────
RUN set -eux; \
    if [ -f /etc/apt/sources.list.d/ubuntu.sources ]; then \
        sed -i 's|http://archive.ubuntu.com|http://mirrors.aliyun.com|g; s|http://security.ubuntu.com|http://mirrors.aliyun.com|g' /etc/apt/sources.list.d/ubuntu.sources; \
    fi; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        tigervnc-standalone-server tigervnc-common tigervnc-tools \
        novnc websockify x11-xserver-utils xterm; \
    rm -rf /var/lib/apt/lists/*

# ── 2. Node 20.19.5 ────────────────────────────────────────────────────────
# 基础镜像自带 20.18.0，不满足 chrome-devtools-mcp 的 ^20.19.0；
# 不能升到 22：universal-db-mcp 的原生依赖会走 node-gyp 编译（容器内无 g++/make）。
ARG NODE_VER=20.19.5
RUN set -eux; \
    curl -fsSL "https://registry.npmmirror.com/-/binary/node/v${NODE_VER}/node-v${NODE_VER}-linux-x64.tar.gz" -o /tmp/node.tar.gz; \
    tar -xzf /tmp/node.tar.gz -C /usr/local --strip-components=1 \
        --exclude=CHANGELOG.md --exclude=LICENSE --exclude=README.md; \
    rm -f /tmp/node.tar.gz; \
    node -v; npm -v

# ── 3. MCP 服务 ────────────────────────────────────────────────────────────
# 镜像内不含任何连接信息，数据库地址/账号/密码全部由连接器在启动时传参
RUN npm install -g --no-fund --no-audit \
        @joyous-coder/universal-db-mcp@5.0.2 \
        chrome-devtools-mcp@1.15.0 \
        @playwright/mcp@0.0.86 \
        @modelcontextprotocol/server-sequential-thinking@2.2.1 \
        @upstash/context7-mcp@4.9.6 \
    && npm cache clean --force \
    && npm ls -g --depth=0

# ── 4. 启动脚本 ────────────────────────────────────────────────────────────
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

EXPOSE 5900 6080
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["tail", "-f", "/dev/null"]

# ── 5. 自描述标签：docker inspect 即可读出"有哪些 MCP、怎么配" ──────────────
# {{container}} {{DM_HOST}} 等为占位符，由连接器配置在运行时替换
LABEL com.dev-mcp.schema="1" \
      com.dev-mcp.servers="dm,playwright,chrome-devtools,sequential-thinking,context7" \
      com.dev-mcp.runtime="node=20.19.5 chromium=/ms-playwright/chromium-1140/chrome-linux/chrome user=root" \
      com.dev-mcp.ports="vnc=5900 novnc=6080" \
      com.dev-mcp.wrap="docker exec -i {{container}} {{args}}" \
      com.dev-mcp.cmd.dm="universal-db-mcp --type dm --host {{DM_HOST}} --port 5236 --user {{DM_USER}} --password {{DM_PASSWORD}} --database {{DM_DATABASE}} --permission-mode safe" \
      com.dev-mcp.cmd.playwright="playwright-mcp --executable-path /ms-playwright/chromium-1140/chrome-linux/chrome --no-sandbox --isolated --viewport-size 1440x900" \
      com.dev-mcp.cmd.chrome-devtools="chrome-devtools-mcp -e /ms-playwright/chromium-1140/chrome-linux/chrome --headless --isolated --chromeArg=--no-sandbox" \
      com.dev-mcp.cmd.sequential-thinking="mcp-server-sequential-thinking" \
      com.dev-mcp.cmd.context7="context7-mcp" \
      com.dev-mcp.note.chrome-devtools="禁止加 --viewport：Chromium 130 不支持 Browser.setContentsSize" \
      com.dev-mcp.note.context7="需能访问 context7.com，否则配 HTTPS_PROXY"