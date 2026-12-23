FROM node:24-bookworm-slim

ENV PNPM_HOME=/pnpm
ENV PATH=$PNPM_HOME:$PATH
RUN npm install -g pnpm@10.18.3

# YouTube 音频解析器：只用于服务端补上客户端拿不到的 poToken / 签名，
# 不转发媒体字节。yt-dlp[default] 自带 EJS 签名求解，无需额外 JS 运行时。
RUN apt-get update \
 && apt-get install -y --no-install-recommends python3 python3-pip ca-certificates \
 && pip3 install --no-cache-dir --break-system-packages 'yt-dlp[default]' \
 && apt-get purge -y python3-pip \
 && apt-get autoremove -y \
 && rm -rf /var/lib/apt/lists/* /root/.cache

ENV YTDLP_PATH=/usr/local/bin/yt-dlp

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