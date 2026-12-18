FROM node:24-bookworm-slim

ENV PNPM_HOME=/pnpm
ENV PATH=$PNPM_HOME:$PATH
RUN npm install -g pnpm@10.18.3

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