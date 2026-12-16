# The tunneld.it sandbox: Fedora with Python, Node, Docker, Podman and common tools, everything but Node and Docker
# from Fedora's packages.
# tunneld is the entrypoint and hands PID 1 to CMD, /usr/local/bin/sandbox, which runs tini over sleep infinity.
# Copyright (c) 2015 Joyent, Inc. MIT: see LICENSE.docker-node. The node stage comes from nodejs/docker-node at
# 4730c96eda1aefbf7b952fd725d6b37e9e531a8c.

# Docker Hub's images through Google's mirror, mirror.gcr.io: Docker Hub refuses CI's anonymous pulls.
# From https://github.com/nodejs/docker-node/blob/4730c96eda1aefbf7b952fd725d6b37e9e531a8c/26/trixie/Dockerfile, on
# Fedora: dnf for its packages, and BuildKit's TARGETARCH for the architecture.
FROM mirror.gcr.io/library/fedora:45 AS node

ARG TARGETARCH

ENV NODE_VERSION=26.13.0

RUN dnf -y install --setopt=install_weak_deps=False gnupg2 xz

RUN ARCH= \
  && case "$TARGETARCH" in \
    amd64) ARCH='x64';; \
    arm64) ARCH='arm64';; \
    *) echo "unsupported architecture"; exit 1 ;; \
  esac \
  # use pre-existing gpg directory, see https://github.com/nodejs/docker-node/pull/1895#issuecomment-1550389150
  && export GNUPGHOME="$(mktemp -d)" \
  # gpg keys listed at https://github.com/nodejs/node#release-keys
  && set -ex \
  && for key in \
    5BE8A3F6C8A5C01D106C0AD820B1A390B168D356 \
    DD792F5973C6DE52C432CBDAC77ABFA00DDBF2B7 \
    CC68F5A3106FF448322E48ED27F5E38D5B0A215F \
    890C08DB8579162FEE0DF9DB8BEAB4DFCF555EF4 \
    C82FA3AE1CBEDC6BE46B9360C43CEC45C17AB93C \
    108F52B48DB57BB0CC439B2997B01419BD92F80A \
    655F3B5C1FB3FA8D1A0CA6BDE4A7D232B936D2FD \
    A363A499291CBBC940DD62E41F10027AF002F8B0 \
  ; do \
      gpg --batch --keyserver hkps://keys.openpgp.org --recv-keys "$key" || \
      gpg --batch --keyserver keyserver.ubuntu.com --recv-keys "$key" ; \
  done \
  && curl -fsSLO --compressed "https://nodejs.org/dist/v$NODE_VERSION/node-v$NODE_VERSION-linux-$ARCH.tar.xz" \
  && curl -fsSLO --compressed "https://nodejs.org/dist/v$NODE_VERSION/SHASUMS256.txt.asc" \
  && gpg --batch --decrypt --output SHASUMS256.txt SHASUMS256.txt.asc \
  && gpgconf --kill all \
  && rm -rf "$GNUPGHOME" \
  && grep " node-v$NODE_VERSION-linux-$ARCH.tar.xz\$" SHASUMS256.txt | sha256sum -c - \
  && mkdir /opt/node \
  && tar -xJf "node-v$NODE_VERSION-linux-$ARCH.tar.xz" -C /opt/node --strip-components=1 --no-same-owner \
  && rm -rf /opt/node/CHANGELOG.md /opt/node/README.md /opt/node/include /opt/node/share \
  && mkdir -p /opt/node/share/doc/node \
  && mv /opt/node/LICENSE /opt/node/share/doc/node/LICENSE \
  && ln -s node /opt/node/bin/nodejs

# Docker Engine, its CLI, buildx and compose, all statically linked. dockerd runs containerd itself.
FROM mirror.gcr.io/library/docker:29.10.1-dind AS docker

# s3fs-fuse 1.95, built from its release tag against this distro's libraries: 1.96 and later won't mount an empty
# prefix. 1.95 is a FUSE 2 program.
FROM mirror.gcr.io/library/fedora:45 AS s3fs

RUN dnf -y install --setopt=install_weak_deps=False autoconf automake gcc-c++ make fuse-devel libcurl-devel \
    libxml2-devel openssl-devel

ADD --checksum=sha256:0c97b8922f005500d36f72aee29a1345c94191f61d795e2a7b79fb7e3e6f5517 https://github.com/s3fs-fuse/s3fs-fuse/archive/refs/tags/v1.95.tar.gz /src/s3fs.tar.gz

RUN mkdir /src/s3fs \
  && tar -xzf /src/s3fs.tar.gz -C /src/s3fs --strip-components=1 \
  && cd /src/s3fs \
  && ./autogen.sh \
  && ./configure --prefix=/usr/local \
  && make -j"$(nproc)" \
  && make install \
  && strip /usr/local/bin/s3fs

FROM mirror.gcr.io/library/fedora:45 AS assembled

# With it set, useradd stamps /etc/shadow with it rather than the build's date.
ARG SOURCE_DATE_EPOCH

ARG TARGETARCH

ENV LANG=C.UTF-8 \
  NODE_OPTIONS=--use-openssl-ca

# dnf's caches, logs and transaction history differ from build to build, so they go; the rpm database stays, so
# dnf install still works. iptables stays nf_tables, for Docker's networking on the microVM kernel;
# iptables-legacy is there for scripts that call it by name. systemd's install writes a random /etc/machine-id; empty,
# systemd makes one when it starts.
RUN dnf -y install --setopt=install_weak_deps=False --setopt=tsflags=nodocs \
    bindfs busybox criu criu-libs dbus-broker file fuse3 git-core iproute iptables iptables-legacy iptables-nft jq \
    fuse fuse-libs libatomic libstdc++ lsof nftables passt podman procps-ng systemd \
    libxml2 python-unversioned-command python3 python3-pip tini util-linux \
  && alternatives --set iptables /usr/bin/iptables-nft \
  && : > /etc/machine-id \
  && dnf clean all \
  && rm -rf /var/cache/dnf /var/cache/libdnf5 /var/lib/dnf /var/log/dnf* /usr/lib/sysimage/libdnf5/transaction_history.sqlite*

COPY --from=node /opt/node/ /usr/local/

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

# CRIU's default network lock is an inet-family nftables table, which the microVM kernel lacks.
COPY common/criu/ /etc/criu/

COPY --chmod=755 common/dockerd common/podman /usr/local/bin/

COPY --chmod=755 common/delegate-cgroups common/podman-network /usr/local/libexec/sandbox/

# busybox fills in only the tools nothing on PATH provides. newuidmap and newgidmap are setuid, as rootless podman
# needs, because Fedora's file capabilities on them don't reach the image.
RUN busybox="$(command -v busybox)" \
  && for tool in $(busybox --list); do command -v "$tool" >/dev/null || ln -s "$busybox" "/usr/bin/$tool"; done \
  && echo 'export NODE_OPTIONS="--use-openssl-ca${NODE_OPTIONS:+ $NODE_OPTIONS}"' > /etc/profile.d/node-ca.sh \
  && esc="$(printf '\033')" \
  && sed -i \
    -e "s|@PYTHON@|$(python3 -c 'import platform; print(platform.python_version())')|" \
    -e "s|@NODE@|$(node --version | cut -c2-)|" \
    -e "s|@DOCKER@|$(docker --version | cut -d' ' -f3 | tr -d ,)|" \
    -e "s|@PODMAN@|$(podman --version | cut -d' ' -f3)|" \
    -e "s|@OS@|Fedora $(. /etc/os-release && echo "$VERSION_ID")|" \
    -e "s|@ARCH@|$TARGETARCH|" \
    -e "s|@INSTALL@|dnf install|" \
    -e "s|{B}|$esc[1m|g" -e "s|{D}|$esc[2m|g" -e "s|{C}|$esc[36m|g" -e "s|{G}|$esc[32m|g" -e "s|{R}|$esc[0m|g" \
    /etc/motd \
  && printf '\n. /etc/shrc\n' >> /etc/bashrc \
  && for entry in node:1000 python:1001 docker:1002; do \
    user="${entry%:*}" id="${entry#*:}" \
    && groupadd -g "$id" "$user" \
    && useradd -u "$id" -g "$user" -s /bin/bash -m "$user" \
    && chmod 711 "/home/$user" \
    && install -d -o "$user" -g "$user" -m 755 "/home/$user/.local" "/home/$user/.local/bin"; \
  done \
  && usermod -aG docker node \
  && usermod -aG docker python \
  && chmod u+s /usr/bin/newuidmap /usr/bin/newgidmap

# smoke tests
RUN python3 --version | grep -q '^Python 3\.15\.' \
  && python --version | grep -q '^Python 3\.15\.' \
  && pip --version | grep -q 'python 3\.15' \
  && pip --version \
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
  && test ! -s /etc/machine-id \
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
  && criu --version \
  && pasta --version \
  && test -u /usr/bin/newuidmap \
  && test -u /usr/bin/newgidmap \
  && for user in node python docker; do grep -q "^$user:" /etc/subuid && grep -q "^$user:" /etc/subgid; done \
  && systemctl --version \
  && test "$(readlink -f /sbin/init)" = /usr/lib/systemd/systemd \
  && test -x /usr/bin/dbus-broker \
  && test -e /usr/lib64/libcriu.so.2 \
  && iptables-legacy --version \
  && grep -qx 'network-lock iptables' /etc/criu/default.conf /etc/criu/crun.conf \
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
  && rm -rf /tmp/node-compile-cache /var/cache/ldconfig/aux-cache /var/lib/lastlog/lastlog2.db

# A single layer. Environment and labels don't carry over from a COPY.
FROM scratch

# revision, version and created are the build's to set. Full license texts: /usr/share/licenses/*, tunneld's
# GPL-2.0-or-later at /usr/share/licenses/tunneld among them, /usr/local/share/doc/node/LICENSE, each package under
# node_modules, and /usr/share/licenses for Docker's Apache-2.0.
LABEL org.opencontainers.image.title="tunneld-it/sandbox-images/sandbox:fedora" \
  org.opencontainers.image.description="Python, Node, Docker, Podman, git, curl, jq, procps, iproute, iptables, nftables, lsof, file, busybox, s3fs and bindfs on Fedora for a tunneld.it sandbox, prebuilt by tunneld-it/sandbox-images" \
  org.opencontainers.image.url="https://tunneld.it" \
  org.opencontainers.image.source="https://github.com/tunneld-it/sandbox-images" \
  org.opencontainers.image.vendor="tunneld.it" \
  org.opencontainers.image.licenses="PSF-2.0 AND MIT AND Artistic-2.0 AND MPL-2.0 AND GPL-2.0-only AND GPL-2.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later AND BSD-2-Clause AND lsof AND curl AND Apache-2.0"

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
