FROM golang:1.26-alpine AS build
ENV CGO_ENABLED=0 GOTOOLCHAIN=local GOPROXY=https://goproxy.cn,direct GOTELEMETRY=off
WORKDIR /src
COPY . .
ARG DEPENDENCY_MODE=mod
RUN if [ "$DEPENDENCY_MODE" = mod ]; then sha256sum go.mod go.sum > /tmp/echotodo-locks && go mod vendor && sha256sum -c /tmp/echotodo-locks; fi
RUN go test -mod=vendor ./internal/modules/workspace/... -count=1 && \
    go test -mod=vendor ./internal/platform/database -run TestNormalizeMySQLDSN -count=1 && \
    go test -mod=vendor ./internal/transport/httpapi -run TestBusinessWorkspaceAuthenticationAndRecordChanges -count=1 && \
    go build -mod=vendor -trimpath -ldflags="-s -w" -o /out/api ./cmd/api && \
    go build -mod=vendor -trimpath -ldflags="-s -w" -o /out/migrate ./cmd/migrate && \
    go build -mod=vendor -trimpath -ldflags="-s -w" -o /out/healthcheck deploy-healthcheck.go
FROM gcr.io/distroless/static-debian12:nonroot AS runtime
WORKDIR /app
COPY --from=build /out/healthcheck /app/healthcheck
COPY database/migrations /app/database/migrations
USER nonroot:nonroot
FROM runtime AS api
ARG APP_SHA
LABEL org.opencontainers.image.revision=$APP_SHA
COPY --from=build /out/api /app/app
EXPOSE 8080
ENTRYPOINT ["/app/app"]
FROM runtime AS migrate
ARG APP_SHA
LABEL org.opencontainers.image.revision=$APP_SHA
COPY --from=build /out/migrate /app/app
ENTRYPOINT ["/app/app"]
