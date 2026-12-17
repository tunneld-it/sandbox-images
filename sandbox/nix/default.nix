# The tunneld.it sandbox on nixpkgs: Python, Node, Docker, Podman and common tools, every one a Nix package, with
# nix itself to add more, sandbox/common's files and the users node, python and docker. tunneld is tunneld's flake's,
# the entrypoint, which hands PID 1 to CMD, /usr/local/bin/sandbox, which runs tini over sleep infinity. No systemd:
# nothing here runs it.
{
  lib,
  stdenv,
  dockerTools,
  buildEnv,
  fetchFromGitHub,
  fetchurl,
  runCommand,
  tunneld,
  nixpkgsRev,
  bashInteractive,
  bindfs,
  busybox,
  cacert,
  coreutils,
  criu,
  curl,
  diffutils,
  docker,
  docker-buildx,
  docker-compose,
  file,
  findutils,
  fuse3,
  gawk,
  git,
  gnugrep,
  gnused,
  gnutar,
  gzip,
  iproute2,
  iptables,
  jq,
  less,
  lsof,
  ncurses,
  nftables,
  nix,
  nodejs_26,
  passt,
  podman,
  procps,
  python3,
  s3fs,
  shadow,
  tini,
  util-linux,
  which,
  xz,
}:
let
  common = ../common;

  # libfuse 2, which nixpkgs no longer has, for s3fs 1.95: the library alone, so root mounts with it and a user can't
  # (libfuse 2 runs fusermount, which this leaves out). On tunneld.it's microVMs no_new_privs refuses a user's setuid
  # fusermount anyway.
  libfuse2 = stdenv.mkDerivation {
    pname = "libfuse";
    version = "2.9.9";
    src = fetchurl {
      url = "https://github.com/libfuse/libfuse/releases/download/fuse-2.9.9/fuse-2.9.9.tar.gz";
      sha256 = "1ddlq6kzxilccgbvxjfx80jx6kamgw4sv49phks2zhlcc1frvrnh";
    };
    configureFlags = [
      "--disable-util"
      "--disable-example"
    ];
    # Its kernel header #defines __u64 and the rest over stdint's types, which the kernel's own typedefs then clash
    # with: those types from the kernel instead.
    postPatch = ''
      sed -i -e '/^#define __[us][0-9]* u\?int[0-9]*_t$/d' -e 's|^#include <sys/types.h>$|#include <linux/types.h>|' \
        include/fuse_kernel.h
    '';
  };

  # 1.96 and later won't mount an empty prefix: 1.95's release, a FUSE 2 program.
  s3fs_1_95 = s3fs.overrideAttrs (s3fsAttrs: {
    version = "1.95";
    src = fetchurl {
      url = "https://github.com/s3fs-fuse/s3fs-fuse/archive/refs/tags/v1.95.tar.gz";
      sha256 = "0c97b8922f005500d36f72aee29a1345c94191f61d795e2a7b79fb7e3e6f5517";
    };
    buildInputs = lib.filter (input: (input.pname or "") != "fuse") s3fsAttrs.buildInputs ++ [
      libfuse2
    ];
  });

  python = python3.withPackages (pythonPackages: [ pythonPackages.pip ]);

  # Every program in the image, each a nixpkgs package.
  toolPackages = [
    bashInteractive
    bindfs
    cacert
    coreutils
    criu
    curl
    diffutils
    docker
    docker-buildx
    docker-compose
    file
    findutils
    fuse3
    gawk
    git
    gnugrep
    gnused
    gnutar
    gzip
    iproute2
    iptables
    jq
    less
    lsof
    ncurses
    nftables
    nix
    nodejs_26
    passt
    podman
    procps
    python
    s3fs_1_95
    tini
    util-linux
    which
    xz
  ];

  # Everything on PATH, in /bin.
  tools = buildEnv {
    name = "sandbox-tools";
    paths = toolPackages;
    pathsToLink = [
      "/bin"
      "/share/terminfo"
    ];
  };

  # Each package's licenses, as nixpkgs' meta.license names them, with their texts from SPDX's license list: the
  # programs, the C library and libfuse 2 under them, and tunneld's GPL-2.0-or-later, whose own LICENSE is there too.
  spdxLicenseList = fetchFromGitHub {
    owner = "spdx";
    repo = "license-list-data";
    rev = "v3.29.0";
    hash = "sha256-HFwaQ6iCK/h8fLPKV0dwPJJnqNiE1Cb5lqjflCbLVeU=";
  };
  licensedPackages = toolPackages ++ [
    stdenv.cc.libc
    libfuse2
  ];
  # A license nixpkgs names by SPDX id is that id, a deprecated GNU one (GPL-3.0, LGPL-2.1+) as SPDX replaces it
  # (-only, -or-later); any other, a LicenseRef- of its name.
  currentSpdxId =
    spdxId:
    if builtins.match "(A?L?GPL|GFDL)-[0-9.]+" spdxId != null then
      "${spdxId}-only"
    else if builtins.match "(A?L?GPL|GFDL)-[0-9.]+\\+" spdxId != null then
      "${lib.removeSuffix "+" spdxId}-or-later"
    else
      spdxId;
  spdxIdOf =
    license:
    if builtins.isAttrs license && license ? spdxId then
      currentSpdxId license.spdxId
    else
      "LicenseRef-"
      + lib.strings.sanitizeDerivationName (
        if builtins.isAttrs license then
          license.shortName or license.fullName or "unknown"
        else
          toString license
      );
  # A compound license (util-linux's) is each of its licenses.
  simpleLicensesOf =
    license:
    if builtins.isAttrs license && (license.licenseType or "") == "compound" then
      lib.concatMap simpleLicensesOf license.licenses
    else
      [ license ];
  spdxIdsOf =
    package: map spdxIdOf (lib.concatMap simpleLicensesOf (lib.toList (package.meta.license or [ ])));
  spdxIds = lib.unique (lib.concatMap spdxIdsOf licensedPackages ++ [ "GPL-2.0-or-later" ]);
  licenseTexts = runCommand "sandbox-licenses" { } (
    ''
      mkdir -p $out/spdx
    ''
    + lib.concatMapStrings (spdxId: ''
      if [ -f ${spdxLicenseList}/text/${spdxId}.txt ]; then
        cp ${spdxLicenseList}/text/${spdxId}.txt $out/spdx/
      else
        echo "${spdxId}: not in SPDX's license list; see the package's source." > $out/spdx/${spdxId}.txt
      fi
    '') spdxIds
    + lib.concatMapStrings (
      package:
      let
        packageName = package.pname or (lib.getName package);
      in
      "mkdir -p $out/${packageName}\n"
      + lib.concatMapStrings (
        spdxId: "ln -sf ../spdx/${spdxId}.txt $out/${packageName}/${spdxId}.txt\n"
      ) (spdxIdsOf package)
    ) licensedPackages
  );

  arch = if stdenv.hostPlatform.isAarch64 then "arm64" else "amd64";
  esc = builtins.fromJSON ''"\u001b"'';

  motd = runCommand "sandbox-motd" { } ''
    sed \
      -e 's|@PYTHON@|${python3.version}|' \
      -e 's|@NODE@|${nodejs_26.version}|' \
      -e 's|@DOCKER@|${docker.version}|' \
      -e 's|@PODMAN@|${podman.version}|' \
      -e 's|@OS@|nixpkgs ${lib.trivial.release}|' \
      -e 's|@ARCH@|${arch}|' \
      -e 's|@INSTALL@ <package>|nix profile add nixpkgs#<package>|' \
      -e 's|{B}|${esc}[1m|g' -e 's|{D}|${esc}[2m|g' -e 's|{C}|${esc}[36m|g' -e 's|{G}|${esc}[32m|g' -e 's|{R}|${esc}[0m|g' \
      ${common}/motd > $out
  '';

  # The users: node, python and docker, node and python in docker's group.
  passwd = ''
    root:x:0:0:root:/root:/bin/bash
    node:x:1000:1000::/home/node:/bin/bash
    python:x:1001:1001::/home/python:/bin/bash
    docker:x:1002:1002::/home/docker:/bin/bash
    nobody:x:65534:65534:nobody:/var/empty:/bin/false
  '';
  group = ''
    root:x:0:
    node:x:1000:
    python:x:1001:
    docker:x:1002:node,python
    nobody:x:65534:
  '';
  shadowFile = ''
    root:!:1::::::
    node:!:1::::::
    python:!:1::::::
    docker:!:1::::::
    nobody:!:1::::::
  '';
  subordinateIds = ''
    node:524288:65536
    python:589824:65536
    docker:655360:65536
  '';
  # policy.json as containers-common gives it on a distribution; common/containers adds tunneld's registries and engine
  # settings.
  containersPolicy = builtins.toJSON { default = [ { type = "insecureAcceptAnything"; } ]; };
  # nix inside the sandbox: one user's store, no build users and no sandbox, as in a container.
  nixConf = ''
    experimental-features = nix-command flakes
    build-users-group =
    sandbox = false
  '';
  # nixpkgs, as `nix profile add nixpkgs#<package>` names it, is the image's own: the same glibc and every package the
  # binary cache has for it, instead of the global registry's moving nixpkgs-unstable.
  nixRegistry = builtins.toJSON {
    version = 2;
    flakes = [
      {
        from = {
          type = "indirect";
          id = "nixpkgs";
        };
        to = {
          type = "github";
          owner = "NixOS";
          repo = "nixpkgs";
          rev = nixpkgsRev;
        };
      }
    ];
  };
in
dockerTools.buildLayeredImage {
  name = "sandbox";
  tag = "nix";
  contents = [ tools ];
  includeNixDB = true;
  # The directories a distribution's root has, which a machine's init mounts on and programs expect: outside
  # fakeRootCommands, whose fakechroot binds this machine's /proc and /sys over the image's.
  extraCommands = ''
    mkdir -p dev proc sys mnt media opt srv var/lib var/cache var/spool usr/lib usr/share
  '';
  enableFakechroot = true;
  fakeRootCommands = ''
    set -eu
    install -d -m 1777 tmp var/tmp
    install -d var/log run usr/bin usr/sbin usr/local/bin usr/local/sbin usr/local/libexec/sandbox \
      usr/local/libexec/docker/cli-plugins etc/ssl/certs etc/tunneld etc/containers etc/criu etc/nix etc/profile.d

    printf '%s' ${lib.escapeShellArg passwd} > etc/passwd
    printf '%s' ${lib.escapeShellArg group} > etc/group
    printf '%s' ${lib.escapeShellArg shadowFile} > etc/shadow
    chmod 600 etc/shadow
    printf '%s' ${lib.escapeShellArg subordinateIds} > etc/subuid
    printf '%s' ${lib.escapeShellArg subordinateIds} > etc/subgid
    printf '%s\n' ${lib.escapeShellArg containersPolicy} > etc/containers/policy.json
    printf '%s' ${lib.escapeShellArg nixConf} > etc/nix/nix.conf
    printf '%s\n' ${lib.escapeShellArg nixRegistry} > etc/nix/registry.json
    echo 'hosts: files dns' > etc/nsswitch.conf
    : > etc/machine-id

    ln -s ${cacert}/etc/ssl/certs/ca-bundle.crt etc/ssl/certs/ca-bundle.crt
    ln -s ${cacert}/etc/ssl/certs/ca-bundle.crt etc/ssl/certs/ca-certificates.crt

    cp ${motd} etc/motd
    cp ${common}/shrc etc/shrc
    # bash reads /etc/bashrc in an interactive shell, and /etc/profile in a login one: each shows the MOTD once.
    printf '. /etc/shrc\n' > etc/bashrc
    printf 'for script in /etc/profile.d/*.sh; do [ -r "$script" ] && . "$script"; done\n. /etc/shrc\n' > etc/profile
    echo 'export NODE_OPTIONS="--use-openssl-ca''${NODE_OPTIONS:+ $NODE_OPTIONS}"' > etc/profile.d/node-ca.sh

    cp -r ${common}/containers/. etc/containers/
    cp -r ${common}/criu/. etc/criu/
    install -d etc/tunneld/hooks.d
    install -m 755 ${common}/tunneld/hooks.d/* etc/tunneld/hooks.d/

    install -d usr/share/licenses
    cp -r ${licenseTexts}/. usr/share/licenses/
    chmod -R u+w usr/share/licenses

    # tunneld, the entrypoint, and its license; the CMD it hands PID 1 to.
    install -m 755 ${lib.getExe tunneld} usr/local/bin/tunneld
    install -D -m 644 ${tunneld.src}/LICENSE usr/share/licenses/tunneld/LICENSE
    install -m 755 ${common}/sandbox usr/local/bin/sandbox

    # The dockerd and podman shims on PATH, ahead of the real ones, which they run once the cgroups are handed down.
    install -m 755 ${common}/dockerd ${common}/podman usr/local/bin/
    install -m 755 ${common}/delegate-cgroups ${common}/podman-network usr/local/libexec/sandbox/
    ln -s ${docker}/bin/dockerd usr/local/libexec/docker/dockerd
    ln -s ${docker-buildx}/bin/docker-buildx usr/local/libexec/docker/cli-plugins/docker-buildx
    ln -s ${docker-compose}/bin/docker-compose usr/local/libexec/docker/cli-plugins/docker-compose
    ln -s ${podman}/bin/podman usr/bin/podman

    # busybox fills in only the tools nothing on PATH provides.
    for tool in $(${busybox}/bin/busybox --list); do
      [ -e "bin/$tool" ] || ln -s ${busybox}/bin/busybox "bin/$tool"
    done

    # What scripts and the shims name by path.
    ln -s ${coreutils}/bin/env usr/bin/env
    ln -s ${tini}/bin/tini usr/bin/tini

    # setuid, as rootless podman and FUSE as a user need: copies, since a store path can't be.
    install -m 4755 ${shadow}/bin/newuidmap ${shadow}/bin/newgidmap usr/bin/
    install -m 4755 ${fuse3}/bin/fusermount3 usr/bin/

    # /usr/bin names every /bin tool, as a merged /usr does, for scripts and #! lines that name them there.
    for tool in bin/*; do
      [ -e "usr/$tool" ] || [ -L "usr/$tool" ] || ln -s "/$tool" "usr/$tool"
    done

    install -d -m 700 root
    install -d -m 755 root/.local root/.local/bin
    # The store is root's, with no daemon, so only root installs with nix: into the default profile, which every
    # user's PATH has, as root's ~/.nix-profile.
    install -d nix/var/nix/profiles
    ln -s /nix/var/nix/profiles/default root/.nix-profile
    install -d -m 755 home
    for entry in node:1000 python:1001 docker:1002; do
      user=''${entry%:*} id=''${entry#*:}
      install -d -o "$id" -g "$id" -m 711 "home/$user"
      install -d -o "$id" -g "$id" -m 755 "home/$user/.local" "home/$user/.local/bin"
    done
  '';
  config = {
    Entrypoint = [
      "/usr/local/bin/tunneld"
      "--"
    ];
    Cmd = [ "/usr/local/bin/sandbox" ];
    # ENV: read by interactive sh for the MOTD. PATH: root's ~/.local/bin first, what pip --user installs; then
    # /usr/local's, the dockerd and podman shims among them, ahead of anything installed; then the default nix
    # profile, root's nix profile add, by its own path since a user can't read /root, ahead of the image's own; each
    # other user's ~/.local/bin and nix profile after the system's, so a tool installed as one of them can't shadow a
    # system one when root runs it. SHELL: the shell for programs that ask, tunneld among them. The certificates' path:
    # nixpkgs' OpenSSL, curl, git and nix read it from these. TUNNELD_*: tunneld answers the microVM's lifecycle hooks
    # on 32768, serves no origin until one is added, and runs the shell as its agent shell.
    Env = [
      "ENV=/etc/shrc"
      "LANG=C.UTF-8"
      "NODE_OPTIONS=--use-openssl-ca"
      "PATH=/root/.local/bin:/usr/local/sbin:/usr/local/bin:/nix/var/nix/profiles/default/bin:/usr/sbin:/usr/bin:/sbin:/bin:/home/node/.local/bin:/home/node/.nix-profile/bin:/home/python/.local/bin:/home/python/.nix-profile/bin:/home/docker/.local/bin:/home/docker/.nix-profile/bin"
      "SHELL=/bin/bash"
      "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
      "NIX_SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
      "TUNNELD_HOOKS_ADDR=0.0.0.0:32768"
      "TUNNELD_LOG=debug"
      "TUNNELD_ORIGINS=-"
      "TUNNELD_SILENT=1"
    ];
    Labels = {
      "org.opencontainers.image.title" = "tunneld-it/sandbox-images/sandbox:nix";
      "org.opencontainers.image.description" =
        "Python, Node, Docker, Podman, nix, git, curl, jq, procps, iproute, iptables, nftables, lsof, file, busybox, s3fs and bindfs on nixpkgs for a tunneld.it sandbox, prebuilt by tunneld-it/sandbox-images";
      "org.opencontainers.image.url" = "https://tunneld.it";
      "org.opencontainers.image.source" = "https://github.com/tunneld-it/sandbox-images";
      "org.opencontainers.image.vendor" = "tunneld.it";
      # The texts are under /usr/share/licenses: spdx/<id>.txt, and <package>/ naming its own.
      "org.opencontainers.image.licenses" = lib.concatStringsSep " AND " spdxIds;
    };
  };
}
