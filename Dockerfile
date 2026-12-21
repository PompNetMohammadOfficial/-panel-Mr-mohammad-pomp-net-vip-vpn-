FROM golang:1.26-alpine AS builder
# Jinx is a Railway/Docker deployment wrapper around 3x-ui v2.9.4.
# Pin the Jinx recipe, reproduce its documented upstream core, then overlay POMP NET assets.
ARG JINX_SOURCE_COMMIT=619927a6c1c78719ff82cabfa67cb7d78aacec59
ARG XUI_TAG=v2.9.4
ARG TARGETARCH
RUN apk add --no-cache build-base gcc git curl unzip bash
WORKDIR /app
RUN git init /tmp/jinx \
    && git -C /tmp/jinx remote add origin https://github.com/JinxXv/Jinx_3x-ui.git \
    && git -C /tmp/jinx fetch --depth 1 origin ${JINX_SOURCE_COMMIT} \
    && git -C /tmp/jinx checkout --detach FETCH_HEAD \
    && test "$(git -C /tmp/jinx rev-parse HEAD)" = "${JINX_SOURCE_COMMIT}" \
    && grep -Fq 'ARG XUI_TAG=v2.9.4' /tmp/jinx/Dockerfile \
    && git clone --depth 1 --branch "${XUI_TAG}" https://github.com/MHSanaei/3x-ui.git .
RUN test -s web/html/settings/panel/security.html \
    && grep -Fq 'g.POST("/updateUser", a.updateUser)' web/controller/setting.go \
    && grep -Fq 'async updateUser()' web/html/settings.html \
    && grep -Fq '"/panel/setting/updateUser"' web/html/settings.html
COPY login.html web/html/login.html
COPY subpage.html web/html/settings/panel/subscription/subpage.html
COPY sjTelegram.html web/html/component/sjTelegram.html
COPY index.html web/html/index.html
ENV CGO_ENABLED=1 CGO_CFLAGS="-D_LARGEFILE64_SOURCE"
RUN go build -ldflags "-w -s" -o build/x-ui main.go && ./DockerInit.sh "$TARGETARCH"

FROM caddy:2-alpine AS caddy

FROM alpine:3.20
ENV TZ=Europe/Berlin XUI_ENABLE_FAIL2BAN=false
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
