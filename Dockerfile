# POMP NET MOHAMMAD - independent deployment wrapper for upstream 3x-ui
ARG XUI_TAG=v2.9.4
ARG JINX_REF=e44c4744078e33a3745db778bb11b18a3c4a25a4
FROM golang:1.26-alpine AS builder
ARG XUI_TAG
ARG JINX_REF
ARG TARGETARCH
RUN apk add --no-cache build-base gcc git curl unzip bash
WORKDIR /app
RUN git clone --depth 1 --branch ${XUI_TAG} https://github.com/MHSanaei/3x-ui.git .
# Override embedded HTML templates BEFORE compilation. The Go binary embeds web/html.
COPY login.html web/html/login.html
COPY subpage.html web/html/settings/panel/subscription/subpage.html
COPY pompTelegram.html web/html/component/pompTelegram.html
COPY index.html web/html/index.html
ENV CGO_ENABLED=1 CGO_CFLAGS="-D_LARGEFILE64_SOURCE"
RUN go build -ldflags "-w -s" -o build/x-ui main.go && ./DockerInit.sh "$TARGETARCH"
# Pin the POMP NET control-plane source to a reviewed commit; do not track a moving branch.
RUN git clone https://github.com/PompNetMohammadOfficial/Panel_Technamooz_VPN.git /tmp/jinx \
    && git -C /tmp/jinx checkout "$JINX_REF" \
    && mkdir -p /tmp/jinx-app \
    && cp /tmp/jinx/*.py /tmp/jinx-app/ \
    && cp /tmp/jinx/requirements.txt /tmp/jinx-app/requirements.txt \
    && cp -a /tmp/jinx/assets /tmp/jinx-app/assets \
    && rm -rf /tmp/jinx/.git

FROM caddy:2-alpine AS caddy
FROM alpine:3.20
ENV TZ=Asia/Tehran XUI_ENABLE_FAIL2BAN=false
RUN apk add --no-cache ca-certificates tzdata bash curl sqlite util-linux python3 py3-pip python3-dev build-base linux-headers libffi-dev openssl-dev libstdc++
WORKDIR /app
COPY --from=builder /app/build/ /app/
COPY --from=builder /tmp/jinx-app/ /opt/jinx/
COPY --from=builder /app/x-ui.sh /usr/bin/x-ui
COPY --from=caddy /usr/bin/caddy /usr/bin/caddy
COPY Caddyfile /etc/caddy/Caddyfile
COPY announcements.html /app/announcements/index.html
COPY entrypoint.sh /app/entrypoint.sh
RUN python3 -m venv /opt/jinx-venv \
    && /opt/jinx-venv/bin/pip install --no-cache-dir -r /opt/jinx/requirements.txt \
    && chmod +x /app/entrypoint.sh /app/x-ui /usr/bin/x-ui
EXPOSE 8080
ENTRYPOINT ["/app/entrypoint.sh"]
