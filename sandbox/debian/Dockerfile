# scaffoldly/sandbox, rowdy's default sandbox image, from the sandbox branch of
# scaffoldly/rowdy at 6da313a, with its org.opencontainers.image labels
# naming this repository, and SOURCE_DATE_EPOCH, ldconfig's aux-cache and the
# smoke tests' Node compile cache handled so that every build gives one digest.
# Copyright 2023 FoundryLabs, Inc. Apache-2.0: see LICENSE.e2b. Started from templates/base/e2b.Dockerfile of e2b-dev/E2B
# at 73a784dcb5159a7a3e5449e50c45b5a05dda5c9e.
# Copyright (c) 2015 Joyent, Inc. MIT: see LICENSE.docker-node. The node stage comes from nodejs/docker-node at
# 4730c96eda1aefbf7b952fd725d6b37e9e531a8c.
# Modifications copyright 2026 Scaffoldly.
# Modified: rebuilt on debian-slim from only the files Python, Node, git, curl, jq, procps, iproute2, lsof, file,
# busybox, s3fs, bindfs, iptables, podman and nftables need, plus Docker's static binaries, so without compilers, -dev
# libraries, gh, Yarn or Node's headers; Python, Node and the Node release keys are bumped; ca-certificates, the pip and certifi upgrade,
# and NODE_OPTIONS come from e2bdev/base's image history. Its removal of the emSign ECC G3 and Comodo AAA roots is
# left out, as trixie's ca-certificates no longer ships them.

# From https://github.com/nodejs/docker-node/blob/4730c96eda1aefbf7b952fd725d6b37e9e531a8c/26/trixie/Dockerfile
FROM debian:trixie-slim AS node

ENV NODE_VERSION=26.13.0

RUN DEBIAN_FRONTEND=noninteractive apt-get update && apt-get install -y --no-install-recommends \
  ca-certificates curl dirmngr gnupg xz-utils

RUN ARCH= && dpkgArch="$(dpkg --print-architecture)" \
  && case "${dpkgArch##*-}" in \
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
FROM docker:29.10.1-dind AS docker

# Python, Node, git, curl, jq, procps, iproute2, lsof, file, busybox, s3fs, bindfs, iptables, podman and nftables,
# each with only the shared libraries it links, in a tree for the final image.
FROM python:3.15.2-slim AS rootfs

# The final image is assembled by COPY, so its SBOM needs this stage scanned too.
ARG BUILDKIT_SBOM_SCAN_STAGE=true

# With it set, pip compiles .pyc files hash-based rather than stamped with the
# install time, so two builds of the same inputs give the same digest.
ARG SOURCE_DATE_EPOCH

RUN DEBIAN_FRONTEND=noninteractive apt-get update && apt-get install -y --no-install-recommends \
  aardvark-dns bindfs busybox ca-certificates catatonit curl file git iproute2 iptables jq libatomic1 libstdc++6 lsof \
  netavark nftables podman procps s3fs

RUN pip install --no-cache-dir --upgrade "pip>=26.2.2" "certifi>=2026.10.19"

COPY --from=node /opt/node/ /usr/local/

# /lib is a symlink on Debian, so each library lands under its resolved directory, as its soname link and the file
# that link resolves to. libc comes from the final base. iptables loads its xtables extensions at run time, so ldd
# can't find them, and update-alternatives, not the package, makes iptables itself. Podman's packages come whole,
# but only under /usr and /etc, and without docs or systemd units.
RUN set -eu \
  && mkdir /rootfs \
  && cp -a --parents \
    /etc/ca-certificates.conf /etc/ssl \
    /etc/fuse.conf /etc/magic /etc/magic.mime /etc/mime.types /etc/protocols /etc/services /etc/ethertypes \
    /etc/alternatives/*tables* /usr/sbin/*tables /usr/sbin/*tables-restore /usr/sbin/*tables-save \
    /usr/bin/busybox /usr/bin/curl /usr/bin/file /usr/bin/git /usr/bin/ip /usr/bin/jq /usr/bin/lsof /usr/bin/ss \
    /usr/lib/git-core /usr/lib/ssl /usr/share/ca-certificates /usr/share/git-core /usr/share/iproute2 \
    /usr/local/bin/node /usr/local/bin/nodejs /usr/local/bin/npm /usr/local/bin/npx \
    /usr/local/bin/pip /usr/local/bin/pip3 /usr/local/bin/python /usr/local/bin/python3 /usr/local/bin/python3.15 \
    /usr/local/lib/libpython3.15.so.1.0 /usr/local/lib/libpython3.so \
    /usr/local/lib/node_modules/npm /usr/local/lib/python3.15 /usr/local/share/doc/node \
    /rootfs \
  && dpkg -L bindfs fuse3 iptables procps s3fs | grep -E '^/usr/s?bin/|/xtables/' | xargs cp -a --parents -t /rootfs \
  && dpkg -L libmagic-mgc | grep 'magic\.mgc$' | xargs cp -a --parents -t /rootfs \
  && for p in aardvark-dns catatonit conmon crun golang-github-containers-common golang-github-containers-image \
      netavark nftables podman; do dpkg -L "$p"; done \
    | grep -E '^/(usr|etc)/' \
    | grep -vE '^/usr/share/(doc|man|lintian|bash-completion|fish|zsh)/|/systemd/' \
    | while read -r f; do if [ -f "$f" ] || [ -L "$f" ]; then echo "$f"; fi; done \
    | xargs cp -a --parents -t /rootfs \
  && find /usr/share/doc -name copyright -exec cp -a --parents {} /rootfs \; \
  && find /rootfs -type f -perm /111 -o -type f -name '*.so*' \
    | xargs ldd 2>/dev/null \
    | awk '$2 == "=>" && $3 ~ /^\// { print $3 }' \
    | sort -u \
    | grep -vE '/lib(c|m|dl|pthread|rt|util|resolv|nsl|nss_[a-z]+)\.so' \
    | while read -r lib; do \
        echo "$(readlink -f "$(dirname "$lib")")/$(basename "$lib")"; \
        readlink -f "$lib"; \
      done \
    | sort -u \
    | xargs cp -a --parents -t /rootfs

FROM debian:trixie-slim AS assembled

# With it set, useradd stamps /etc/shadow with it rather than the build's date.
ARG SOURCE_DATE_EPOCH

ENV LANG=C.UTF-8

ENV NODE_OPTIONS=--use-openssl-ca

COPY --from=rootfs /rootfs/ /

COPY --from=docker \
  /usr/local/bin/containerd-shim-runc-v2 /usr/local/bin/docker /usr/local/bin/docker-init /usr/local/bin/docker-proxy \
  /usr/local/bin/runc \
  /usr/local/bin/

# Off PATH: common/dockerd, as dockerd, runs it.
COPY --from=docker /usr/local/bin/dockerd /usr/local/libexec/docker/dockerd

COPY --from=docker /usr/local/libexec/docker/cli-plugins/ /usr/local/libexec/docker/cli-plugins/

COPY common/motd common/shrc /etc/

COPY common/containers/ /etc/containers/

COPY --chmod=755 common/dockerd common/podman /usr/local/bin/

COPY --chmod=755 common/delegate-cgroups /usr/local/libexec/sandbox/delegate-cgroups

# busybox fills in only the tools nothing on PATH provides. Its own --install would put some in /usr/sbin, ahead of
# the real ones in /usr/bin.
RUN ! ldconfig 2>&1 | grep . \
  && rm -f /var/cache/ldconfig/aux-cache \
  && for tool in $(busybox --list); do command -v "$tool" >/dev/null || ln -s busybox "/usr/bin/$tool"; done \
  && echo 'export NODE_OPTIONS="--use-openssl-ca${NODE_OPTIONS:+ $NODE_OPTIONS}"' > /etc/profile.d/node-ca.sh \
  && esc="$(printf '\033')" \
  && sed -i \
    -e "s|@PYTHON@|$(python3 -c 'import platform; print(platform.python_version())')|" \
    -e "s|@NODE@|$(node --version | cut -c2-)|" \
    -e "s|@DOCKER@|$(docker --version | cut -d' ' -f3 | tr -d ,)|" \
    -e "s|@PODMAN@|$(podman --version | cut -d' ' -f3)|" \
    -e "s|@OS@|Debian $(cat /etc/debian_version)|" \
    -e "s|@ARCH@|$(dpkg --print-architecture)|" \
    -e "s|@INSTALL@|apt-get install|" \
    -e "s|{B}|$esc[1m|g" -e "s|{D}|$esc[2m|g" -e "s|{C}|$esc[36m|g" -e "s|{G}|$esc[32m|g" -e "s|{R}|$esc[0m|g" \
    /etc/motd \
  && printf '\n. /etc/shrc\n' >> /etc/bash.bashrc \
  && for user in node python; do \
    groupadd -r "$user" \
    && useradd -r -g "$user" -s /bin/bash -m "$user" \
    && chmod 711 "/home/$user" \
    && install -d -o "$user" -g "$user" -m 755 "/home/$user/.local" "/home/$user/.local/bin"; \
  done \
  && groupadd -r docker \
  && usermod -aG docker node \
  && usermod -aG docker python

# smoke tests
RUN python3 --version \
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
  && s3fs --version \
  && bindfs --version \
  && fusermount3 --version \
  && test -u /usr/bin/fusermount3 \
  && id -nG node | grep -qw docker \
  && id -nG python | grep -qw docker \
  && iptables --version | grep -q nf_tables \
  && ip6tables --version \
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
  && rm -rf /tmp/node-compile-cache

# A single layer. Environment and labels don't carry over from a COPY.
FROM scratch

# revision, version and created are the build's to set. Full license texts: /usr/share/doc/*/copyright,
# /usr/local/share/doc/node/LICENSE, /usr/local/lib/python3.15/LICENSE.txt, each package under node_modules
# and site-packages, and /usr/share/common-licenses/Apache-2.0 for Docker's binaries.
LABEL org.opencontainers.image.title="tunneld-it/sandbox-images/sandbox:debian" \
  org.opencontainers.image.description="Python, Node, Docker, Podman, git, curl, jq, procps, iproute2, iptables, nftables, lsof, file, busybox, s3fs and bindfs for a rowdy sandbox, prebuilt by tunneld-it/sandbox-images" \
  org.opencontainers.image.url="https://tunneld.it" \
  org.opencontainers.image.source="https://github.com/tunneld-it/sandbox-images" \
  org.opencontainers.image.vendor="tunneld.it" \
  org.opencontainers.image.licenses="PSF-2.0 AND MIT AND Artistic-2.0 AND MPL-2.0 AND GPL-2.0-only AND GPL-2.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later AND BSD-2-Clause AND lsof AND curl AND Apache-2.0"

# Each user's ~/.local/bin, where pipx, uv and pip --user put tools. node's and python's come after the system
# directories, so a tool installed as either can't shadow a system one when root runs it.
ENV PATH=/root/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/home/node/.local/bin:/home/python/.local/bin

ENV LANG=C.UTF-8

ENV NODE_OPTIONS=--use-openssl-ca

ENV DEBIAN_FRONTEND=noninteractive

# Read by interactive sh for the MOTD.
ENV ENV=/etc/shrc

COPY --from=assembled / /

# Experiment: whether running dockerd at build time makes its first run in a new sandbox faster.
RUN /usr/local/libexec/docker/dockerd --help >/dev/null

CMD ["/bin/bash"]
