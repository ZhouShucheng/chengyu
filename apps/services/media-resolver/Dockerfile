FROM node:24-bookworm-slim

ENV PNPM_HOME=/pnpm
ENV PATH=$PNPM_HOME:$PATH
RUN npm install -g pnpm@10.18.3

# YouTube 音频解析器：只用于服务端补上客户端拿不到的签名 / poToken，
# 不转发媒体字节。`deno` 额外项提供 EJS 的 JS 运行时，用来解决 n 签名挑战；
# 没有它 YouTube 只返回 storyboard，一条音频格式都不会给。
RUN apt-get update \
 && apt-get install -y --no-install-recommends python3 python3-pip ca-certificates \
 && pip3 install --no-cache-dir --break-system-packages 'yt-dlp[default,deno]' \
 && mkdir -p /opt/ejs \
 && python3 -c "import pathlib, yt_dlp_ejs.yt.solver as s; d = pathlib.Path('/opt/ejs'); (d / 'core.min.js').write_text(s.core()); (d / 'lib.min.js').write_text(s.lib())" \
 && apt-get purge -y python3-pip \
 && apt-get autoremove -y \
 && rm -rf /var/lib/apt/lists/* /root/.cache

ENV YTDLP_PATH=/usr/local/bin/yt-dlp
# `n` 签名求解器脚本（yt-dlp-ejs 提供），供 /api/youtube/nsig 使用。
ENV EJS_SOLVER_DIR=/opt/ejs
# EJS 求解脚本缓存放在容器内临时目录，冷启动重新下载几百 KB 即可。
ENV XDG_CACHE_HOME=/tmp/yt-dlp-cache

WORKDIR /app

# 只复制 workspace 元数据，先装依赖，利用 Docker 层缓存
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY apps/services/media-resolver/package.json apps/services/media-resolver/package.json
COPY packages/contract/package.json packages/contract/package.json
COPY packages/media-core/package.json packages/media-core/package.json
RUN pnpm install --frozen-lockfile --prod --filter media-resolver...

COPY apps/services/media-resolver apps/services/media-resolver
COPY packages/media-core packages/media-core

ENV HOST=0.0.0.0
ENV PORT=8787
ENV ALLOW_SERVER_DOWNLOAD=0
EXPOSE 8787

CMD ["node", "--dns-result-order=ipv4first", "apps/services/media-resolver/server.ts"]