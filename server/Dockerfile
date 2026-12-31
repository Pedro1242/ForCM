# PROJECT VANGUARD: ZERO PROTOCOL — Servidor Dedicado (--headless)
# Imagen ligera para servidores comunitarios, VPS económicos u Oracle Cloud Always Free.
FROM ubuntu:24.04

ARG GODOT_VERSION=4.4.1-stable
ENV DEBIAN_FRONTEND=noninteractive
ENV VANGUARD_PORT=24565
ENV VANGUARD_MODE=zone_control
ENV VANGUARD_DIFFICULTY=normal

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    unzip \
    libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*

# Descarga binario oficial Linux x86_64 (para ARM64 en Oracle Always Free cambiar a linux.arm64)
RUN curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" -o /tmp/godot.zip \
    && unzip /tmp/godot.zip -d /usr/local/bin \
    && mv /usr/local/bin/Godot_v${GODOT_VERSION}_linux.x86_64 /usr/local/bin/godot \
    && chmod +x /usr/local/bin/godot \
    && rm -f /tmp/godot.zip

RUN useradd -m -u 1001 vanguard
WORKDIR /srv/vanguard

# Copia el paquete exportado del proyecto (vanguard_server.pck generado desde Godot)
COPY vanguard_server.pck /srv/vanguard/vanguard_server.pck
RUN chown -R vanguard:vanguard /srv/vanguard

USER vanguard
EXPOSE 24565/udp

ENTRYPOINT ["/bin/sh", "-c", "exec godot --headless --main-pack /srv/vanguard/vanguard_server.pck -- --dedicated --port=${VANGUARD_PORT} --mode=${VANGUARD_MODE} --difficulty=${VANGUARD_DIFFICULTY}"]
