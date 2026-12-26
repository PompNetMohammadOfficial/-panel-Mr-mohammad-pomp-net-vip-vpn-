# POMP NET MOHAMMAD — 3x-ui core with the reviewed JinX-X4G runtime features.
ARG XUI_TAG=v2.9.4
FROM golang:1.26-alpine AS builder
ARG XUI_TAG
ARG TARGETARCH
RUN apk add --no-cache build-base gcc git curl unzip bash
WORKDIR /app
RUN git clone --depth 1 --branch "${XUI_TAG}" https://github.com/MHSanaei/3x-ui.git .
# Keep the existing POMP NET login, dashboard and panel settings design.
COPY login.html web/html/login.html
COPY subpage.html web/html/settings/panel/subscription/subpage.html
COPY sjTelegram.html web/html/component/sjTelegram.html
COPY index.html web/html/index.html
ENV CGO_ENABLED=1 CGO_CFLAGS="-D_LARGEFILE64_SOURCE"
RUN go build -ldflags "-w -s" -o build/x-ui main.go && ./DockerInit.sh "$TARGETARCH"

FROM alpine:3.20
ARG S6_OVERLAY_VERSION=3.2.0.2
ENV TZ=Europe/Berlin \
    XUI_ENABLE_FAIL2BAN=false \
    XUI_DB_FOLDER=/etc/x-ui \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    S6_KEEP_ENV=1 \
    S6_CMD_WAIT_FOR_SERVICES_MAXTIME=0 \
    S6_BEHAVIOUR_IF_STAGE2_FAILS=2 \
    S6_KILL_GRACETIME=8000 \
    S6_SERVICES_GRACETIME=8000 \
    S6_VERBOSITY=1
RUN apk add --no-cache ca-certificates tzdata bash curl sqlite nginx python3 util-linux xz
RUN set -eux; \
    ARCH="$(uname -m)"; case "$ARCH" in x86_64|amd64) S6A=x86_64 ;; aarch64|arm64) S6A=aarch64 ;; *) S6A="$ARCH" ;; esac; \
    curl -fsSL --retry 8 --retry-delay 3 --retry-all-errors --connect-timeout 20 -o /tmp/s6-noarch.tar.xz "https://github.com/just-containers/s6-overlay/releases/download/v${S6_OVERLAY_VERSION}/s6-overlay-noarch.tar.xz"; \
    curl -fsSL --retry 8 --retry-delay 3 --retry-all-errors --connect-timeout 20 -o /tmp/s6-arch.tar.xz "https://github.com/just-containers/s6-overlay/releases/download/v${S6_OVERLAY_VERSION}/s6-overlay-${S6A}.tar.xz"; \
    tar -C / -Jxpf /tmp/s6-noarch.tar.xz; tar -C / -Jxpf /tmp/s6-arch.tar.xz; \
    rm -f /tmp/s6-*.tar.xz
WORKDIR /app
COPY --from=builder /app/build/ /app/
COPY --from=builder /app/x-ui.sh /usr/bin/x-ui
COPY runtime/pompnet/ /opt/pompnet/
RUN set -eux; \
    find /opt/pompnet -type f \( -name '*.sh' -o -name '*.py' -o -name '*.tpl' -o -name '*.js' -o -name '*.html' \) -exec sed -i 's/\r$//' {} +; \
    mkdir -p /opt/pompnet/segno; \
    for m in consts encoder helpers utils writers init; do t="$m.py"; [ "$m" = init ] && t="__init__.py"; mv "/opt/pompnet/segno-$m.py" "/opt/pompnet/segno/$t"; done; \
    chmod 755 /opt/pompnet/*.sh /opt/pompnet/*.py; \
    D=/etc/s6-overlay/s6-rc.d; mkdir -p "$D/user/contents.d"; \
    for s in jx-init x-ui nginx jx-helper jx-guard; do mkdir -p "$D/$s/dependencies.d"; touch "$D/$s/dependencies.d/base" "$D/user/contents.d/$s"; done; \
    echo oneshot > "$D/jx-init/type"; echo "/command/with-contenv /opt/pompnet/init.sh" > "$D/jx-init/up"; \
    for s in x-ui nginx jx-helper jx-guard; do echo longrun > "$D/$s/type"; touch "$D/$s/dependencies.d/jx-init"; done; \
    touch "$D/jx-guard/dependencies.d/x-ui" "$D/jx-guard/dependencies.d/nginx" "$D/jx-guard/dependencies.d/jx-helper"; \
    printf '#!/command/with-contenv sh\nulimit -n "$(ulimit -Hn 2>/dev/null || echo 65535)" 2>/dev/null || true\ncd /app || exit 1\nexec /app/x-ui 2>&1\n' > "$D/x-ui/run"; \
    printf '#!/command/with-contenv sh\nulimit -n "$(ulimit -Hn 2>/dev/null || echo 65535)" 2>/dev/null || true\nexec nginx -c /run/jinx/nginx.conf -g "daemon off;" 2>&1\n' > "$D/nginx/run"; \
    printf '#!/command/with-contenv sh\nexec python3 /opt/pompnet/helper.py 2>&1\n' > "$D/jx-helper/run"; \
    printf '#!/command/with-contenv sh\nexec python3 /opt/pompnet/guard.py 2>&1\n' > "$D/jx-guard/run"; \
    chmod 755 "$D/jx-init/up" "$D"/*/run /app/x-ui /usr/bin/x-ui; \
    python3 -m py_compile /opt/pompnet/*.py; rm -rf /opt/pompnet/__pycache__; \
    python3 -c "import sys; sys.path.insert(0,'/opt/pompnet'); import segno, bootstrap, guard, helper, xhttp"; \
    nginx -v; test -x /app/x-ui; test -x /usr/bin/x-ui
EXPOSE 8080
ENTRYPOINT ["/init"]
CMD []
