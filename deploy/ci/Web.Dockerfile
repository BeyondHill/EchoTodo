FROM node:24.19.0-bookworm-slim AS build
ENV CI=true
WORKDIR /src
RUN npm install --global pnpm@11.21.0 --registry=https://registry.npmjs.org
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY apps/web/package.json ./apps/web/package.json
RUN pnpm install --frozen-lockfile --filter echotodo
COPY apps/web ./apps/web
COPY contracts ./contracts
ARG APP_SHA
ENV VITE_API_BASE_URL=https://api-echotodo.pdurl.cn/api/v1
RUN pnpm --filter echotodo build && \
    printf '%s\n' "$APP_SHA" > apps/web/dist/.deploy-sha && \
    grep -Rq 'https://api-echotodo.pdurl.cn/api/v1' apps/web/dist/assets
FROM nginxinc/nginx-unprivileged:stable-alpine
ARG APP_SHA
LABEL org.opencontainers.image.revision=$APP_SHA
COPY --from=build /src/apps/web/dist/ /usr/share/nginx/html/
COPY deploy/ci/nginx-web.conf /etc/nginx/nginx.conf
USER 101:101
EXPOSE 8080
ENTRYPOINT ["nginx", "-g", "daemon off;"]
