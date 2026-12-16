# The tunneld.it sandbox, minimal: Ubuntu with Python, Node, Docker, Podman and common tools, Node from NodeSource's
# apt repository and Docker from its static binaries.
# tunneld is the entrypoint and hands PID 1 to CMD, /usr/local/bin/sandbox, which runs tini over sleep infinity.

# Docker Hub's images through Google's mirror, mirror.gcr.io: Docker Hub refuses CI's anonymous pulls.
# Docker Engine, its CLI, buildx and compose, all statically linked. dockerd runs containerd itself.
FROM mirror.gcr.io/library/docker:29.10.1-dind AS docker

# s3fs-fuse 1.95, built from its release tag against this distro's libraries: 1.96 and later won't mount an empty
# prefix. 1.95 is a FUSE 2 program.
FROM mirror.gcr.io/library/ubuntu:26.04 AS s3fs

RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends autoconf automake ca-certificates g++ \
    make pkg-config libfuse-dev libcurl4-openssl-dev libxml2-dev libssl-dev

ADD --checksum=sha256:0c97b8922f005500d36f72aee29a1345c94191f61d795e2a7b79fb7e3e6f5517 https://github.com/s3fs-fuse/s3fs-fuse/archive/refs/tags/v1.95.tar.gz /src/s3fs.tar.gz

RUN mkdir /src/s3fs \
  && tar -xzf /src/s3fs.tar.gz -C /src/s3fs --strip-components=1 \
  && cd /src/s3fs \
  && ./autogen.sh \
  && ./configure --prefix=/usr/local \
  && make -j"$(nproc)" \
  && make install \
  && strip /usr/local/bin/s3fs

FROM mirror.gcr.io/library/ubuntu:26.04 AS assembled

# With it set, useradd stamps /etc/shadow with it rather than the build's date.
ARG SOURCE_DATE_EPOCH

ARG TARGETARCH

ENV DEBIAN_FRONTEND=noninteractive \
  LANG=C.UTF-8 \
  NODE_OPTIONS=--use-openssl-ca

# apt's lists, caches and logs, and dpkg's and debconf's backups, differ from build to build, so they go; the dpkg
# database stays, so apt install still works once apt update has run. pip installs without
# --break-system-packages, as on Fedora. systemd's install writes a random /etc/machine-id; empty,
# systemd makes one when it starts.
RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates curl \
  && curl -fsSL --create-dirs -o /etc/apt/keyrings/nodesource.asc \
  https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
  && printf '%s\n' 'Types: deb' 'URIs: https://deb.nodesource.com/node_26.x' 'Suites: nodistro' 'Components: main' \
  'Signed-By: /etc/apt/keyrings/nodesource.asc' > /etc/apt/sources.list.d/nodesource.sources \
  && apt-get update \
  && apt-get install -y --no-install-recommends \
  bindfs busybox conmon crun file fuse3 git iproute2 iptables jq lsof nftables nodejs passt podman procps \
  libfuse2t64 libxml2-16 python-is-python3 python3 python3-pip systemd systemd-sysv tini uidmap util-linux \
  && rm -f /usr/lib/python3*/EXTERNALLY-MANAGED \
  && : > /etc/machine-id \
  && apt-get clean \
  && rm -rf /var/lib/apt/lists/* /var/cache/apt/* /var/log/apt /var/log/dpkg.log /var/log/alternatives.log \
  /var/cache/debconf/*-old /var/lib/dpkg/*-old

COPY --from=docker \
  /usr/local/bin/containerd-shim-runc-v2 /usr/local/bin/docker /usr/local/bin/docker-init /usr/local/bin/docker-proxy \
  /usr/local/bin/runc \
  /usr/local/bin/

# Off PATH: common/dockerd, as dockerd, runs it.
COPY --from=docker /usr/local/bin/dockerd /usr/local/libexec/docker/dockerd

COPY --from=docker /usr/local/libexec/docker/cli-plugins/ /usr/local/libexec/docker/cli-plugins/

# tunneld, the entrypoint, and its license, at whatever :latest is when the image builds.
COPY --from=ghcr.io/tunneld-it/tunneld /usr/local/bin/tunneld /usr/local/bin/tunneld
COPY --from=ghcr.io/tunneld-it/tunneld /usr/share/licenses/tunneld/LICENSE /usr/share/licenses/tunneld/LICENSE

# tunneld hands PID 1 to this script, and answers each microVM lifecycle hook with the scripts in hooks.d.
COPY --chmod=755 common/sandbox /usr/local/bin/sandbox

COPY --chmod=755 common/tunneld/hooks.d/ /etc/tunneld/hooks.d/

COPY --from=s3fs /usr/local/bin/s3fs /usr/local/bin/s3fs

COPY common/motd common/shrc /etc/

COPY common/containers/ /etc/containers/

COPY --chmod=755 common/dockerd common/podman /usr/local/bin/

COPY --chmod=755 common/delegate-cgroups common/podman-network /usr/local/libexec/sandbox/

# busybox fills in only the tools nothing on PATH provides. The image's own ubuntu user goes, so node can be 1000.
RUN busybox="$(command -v busybox)" \
  && for tool in $(busybox --list); do command -v "$tool" >/dev/null || ln -s "$busybox" "/usr/bin/$tool"; done \
  && echo 'export NODE_OPTIONS="--use-openssl-ca${NODE_OPTIONS:+ $NODE_OPTIONS}"' > /etc/profile.d/node-ca.sh \
  && esc="$(printf '\033')" \
  && sed -i \
  -e "s|@PYTHON@|$(python3 -c 'import platform; print(platform.python_version())')|" \
  -e "s|@NODE@|$(node --version | cut -c2-)|" \
  -e "s|@DOCKER@|$(docker --version | cut -d' ' -f3 | tr -d ,)|" \
  -e "s|@PODMAN@|$(podman --version | cut -d' ' -f3)|" \
  -e "s|@OS@|Ubuntu $(. /etc/os-release && echo "$VERSION_ID")|" \
  -e "s|@ARCH@|$TARGETARCH|" \
  -e "s|@INSTALL@|apt update \&\& apt install|" \
  -e "s|{B}|$esc[1m|g" -e "s|{D}|$esc[2m|g" -e "s|{C}|$esc[36m|g" -e "s|{G}|$esc[32m|g" -e "s|{R}|$esc[0m|g" \
  /etc/motd \
  && printf '\n. /etc/shrc\n' >> /etc/bash.bashrc \
  && userdel --remove ubuntu \
  && for entry in node:1000 python:1001 docker:1002; do \
  user="${entry%:*}" id="${entry#*:}" \
  && groupadd -g "$id" "$user" \
  && useradd -u "$id" -g "$user" -s /bin/bash -m "$user" \
  && chmod 711 "/home/$user" \
  && install -d -o "$user" -g "$user" -m 755 "/home/$user/.local" "/home/$user/.local/bin"; \
  done \
  && usermod -aG docker node \
  && usermod -aG docker python

# smoke tests
RUN python3 --version \
  && python --version \
  && pip --version \
  && test "$(readlink -f /sbin/init)" = /usr/lib/systemd/systemd \
  && test ! -s /etc/machine-id \
  && ! ls /usr/lib/python3*/EXTERNALLY-MANAGED 2>/dev/null \
  && node --version \
  && npm --version \
  && git --version \
  && curl --version \
  && ps --version \
  && pkill --version \
  && jq --version \
  && ss --version \
  && ip -V \
  && lsof -v 2>&1 | grep -q revision \
  && file --version \
  && busybox --help >/dev/null \
  && s3fs --version | grep -q 'V1\.95' \
  && test "$(readlink -f "$(command -v s3fs)")" = /usr/local/bin/s3fs \
  && ! ldd /usr/local/bin/s3fs | grep -q 'not found' \
  && bindfs --version \
  && fusermount3 --version \
  && test -u /usr/bin/fusermount3 \
  && test "$(id -u node):$(id -g node):$(id -u python):$(id -g python):$(id -u docker):$(id -g docker)" = 1000:1000:1001:1001:1002:1002 \
  && id -nG node | grep -qw docker \
  && id -nG python | grep -qw docker \
  && iptables --version | grep -q nf_tables \
  && ip6tables --version \
  && test -x /usr/local/bin/tunneld \
  && grep -q 'GNU GENERAL PUBLIC LICENSE' /usr/share/licenses/tunneld/LICENSE \
  && tini --version \
  && test -x /usr/bin/tini \
  && test "$(/usr/local/bin/sandbox echo ok)" = ok \
  && test "$(TUNNELD_HOOK=run TUNNELD_HOOK_RUN_HOOK_PAYLOAD=c2VjcmV0 /etc/tunneld/hooks.d/50-tunneld run 2>&1)" \
    = 'TUNNELD_HOOK=run TUNNELD_HOOK_MICROVM_ID= TUNNELD_HOOK_RUN_HOOK_PAYLOAD=8 bytes' \
  && docker --version \
  && test "$(readlink -f "$(command -v dockerd)")" = /usr/local/bin/dockerd \
  && test "$(head -c 2 /usr/local/bin/dockerd)" = "#!" \
  && dockerd --version \
  && runc --version \
  && containerd-shim-runc-v2 -v \
  && docker-init --version \
  && docker buildx version \
  && docker compose version \
  && podman --version \
  && pasta --version \
  && test -u /usr/bin/newuidmap \
  && test -u /usr/bin/newgidmap \
  && for user in node python docker; do grep -q "^$user:" /etc/subuid && grep -q "^$user:" /etc/subgid; done \
  && test -x /usr/local/libexec/sandbox/podman-network \
  && test "$(readlink -f "$(command -v podman)")" = /usr/local/bin/podman \
  && test "$(head -c 2 /usr/local/bin/podman)" = "#!" \
  && test -x /usr/bin/podman \
  && crun --version \
  && conmon --version \
  && nft --version \
  && test -f /etc/containers/containers.conf.d/50-tunneld.conf \
  && ! grep -qE '@[A-Z]+@|\{[A-Z]\}' /etc/motd \
  && ! bash -i -c true 2>/dev/null | grep -q "$(printf '\033')" \
  && test -z "$(ENV=/etc/shrc sh -c true)" \
  && test -z "$(bash -c true)" \
  && ENV=/etc/shrc sh -i -c true 2>/dev/null | grep -q 'tunneld.it sandbox' \
  && bash -i -c true 2>/dev/null | grep -q 'tunneld.it sandbox' \
  && test "$(bash -l -i -c true 2>/dev/null | grep -c 'tunneld.it sandbox')" = 1 \
  && test -z "$(MOTD_SHOWN=1 bash -i -c true 2>/dev/null)" \
  && su node -c 'ls /home/python/.local/bin' \
  && su python -c 'ls /home/node/.local/bin' \
  && rm -rf /tmp/node-compile-cache /var/cache/ldconfig/aux-cache /root/.npm

# A single layer. Environment and labels don't carry over from a COPY.
FROM scratch

# revision, version and created are the build's to set. License texts: /usr/share/doc/*/copyright,
# /usr/share/doc/nodejs, each package under node_modules, /usr/share/licenses/tunneld for tunneld's GPL-2.0-or-later,
# and /usr/share/licenses for Docker's Apache-2.0.
LABEL org.opencontainers.image.title="tunneld-it/sandbox-images/sandbox:ubuntu" \
  org.opencontainers.image.description="Python, Node, Docker, Podman, git, curl, jq, procps, iproute, iptables, nftables, lsof, file, busybox, s3fs and bindfs on Ubuntu for a tunneld.it sandbox, prebuilt by tunneld-it/sandbox-images" \
  org.opencontainers.image.url="https://tunneld.it" \
  org.opencontainers.image.source="https://github.com/tunneld-it/sandbox-images" \
  org.opencontainers.image.vendor="tunneld.it" \
  org.opencontainers.image.licenses="PSF-2.0 AND MIT AND Apache-2.0 AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND MPL-2.0 AND BSD-2-Clause AND BSD-3-Clause AND (Artistic-1.0-Perl OR GPL-1.0-or-later) AND curl AND lsof"

# container: what systemd reads to know it's in a container. ENV: read by interactive sh for the MOTD. TUNNELD_*:
# tunneld, the entrypoint, answers the microVM's lifecycle hooks on port 32768, and on the run hook connects its tunnel
# at its default provider with the TUNNELD_TOKEN the run payload carries. TUNNELD_ORIGINS=-: the tunnel serves no origin
# until one is added, and answers 503 until then; tunneld runs the shell as its agent shell instead, for its MCP
# terminal tools and their watch_url. PATH: each user's ~/.local/bin, where pipx, uv and pip --user put tools. node's,
# python's and docker's come after the system directories, so a tool installed as one of them can't shadow a system one
# when root runs it. SHELL: the shell for programs that ask, tunneld among them.
ENV container=docker \
  ENV=/etc/shrc \
  LANG=C.UTF-8 \
  NODE_OPTIONS=--use-openssl-ca \
  PATH=/root/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/home/node/.local/bin:/home/python/.local/bin:/home/docker/.local/bin \
  SHELL=/bin/bash \
  TUNNELD_HOOKS_ADDR=0.0.0.0:32768 \
  TUNNELD_LOG=debug \
  TUNNELD_ORIGINS=- \
  TUNNELD_SILENT=1

# The signal systemd shuts down cleanly on.
STOPSIGNAL SIGRTMIN+3

COPY --from=assembled / /

# CMD is what tunneld hands PID 1 to; the script never exits.
ENTRYPOINT ["/usr/local/bin/tunneld", "--"]

CMD ["/usr/local/bin/sandbox"]
