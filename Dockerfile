FROM golang:1.26-alpine AS builder
# Build from the pinned Jinx repository snapshot, then overlay the POMP NET UI assets.
ARG JINX_SOURCE_COMMIT=619927a6c1c78719ff82cabfa67cb7d78aacec59
ARG TARGETARCH
RUN apk add --no-cache build-base gcc git curl unzip bash
WORKDIR /app
RUN git init . \
    && git remote add origin https://github.com/JinxXv/Jinx_3x-ui.git \
    && git fetch --depth 1 origin ${JINX_SOURCE_COMMIT} \
    && git checkout --detach FETCH_HEAD \
    && test "$(git rev-parse HEAD)" = "${JINX_SOURCE_COMMIT}"
COPY login.html web/html/login.html
COPY subpage.html web/html/settings/panel/subscription/subpage.html
COPY sjTelegram.html web/html/component/sjTelegram.html
COPY index.html web/html/index.html
ENV CGO_ENABLED=1 CGO_CFLAGS="-D_LARGEFILE64_SOURCE"
RUN go build -ldflags "-w -s" -o build/x-ui main.go && ./DockerInit.sh "$TARGETARCH"

FROM caddy:2-alpine AS caddy

FROM alpine:3.20
ENV TZ=Asia/Tehran XUI_ENABLE_FAIL2BAN=false
RUN apk add --no-cache ca-certificates tzdata bash curl sqlite util-linux
WORKDIR /app
COPY --from=builder /app/build/ /app/
COPY --from=builder /app/x-ui.sh /usr/bin/x-ui
COPY --from=caddy /usr/bin/caddy /usr/bin/caddy
COPY Caddyfile /etc/caddy/Caddyfile
COPY entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/entrypoint.sh /app/x-ui /usr/bin/x-ui
EXPOSE 8080
ENTRYPOINT ["/app/entrypoint.sh"]
