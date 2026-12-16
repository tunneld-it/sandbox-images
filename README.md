# sandbox-images

MicroVM images for tunneld.it sandboxes, prebuilt so a sandbox can start from
one instead of building its own image first.

Each OS under `sandbox/` has a Dockerfile, and they share `sandbox/common`: the
MOTD, the shell hook that prints it, Podman's registry and engine settings, and
the `dockerd` and `podman` shims that hand cgroup v2 controllers down to
containers. [`prebuild.yml`](.github/workflows/prebuild.yml) builds each OS in
its `matrix.os` for `linux/amd64` and `linux/arm64`, pushes each by digest to
`ghcr.io/tunneld-it/sandbox-images/sandbox`, makes its microVM images at 512,
1024 and 2048 MiB in tunneld.it's AWS account with
[rowdy](https://github.com/scaffoldly/rowdy)'s Action, and then tags it `:<os>`
once both platforms are in. It runs daily, on every push to `main`, and on
demand.

| Image | Dockerfile |
| --- | --- |
| `ghcr.io/tunneld-it/sandbox-images/sandbox:fedora` | [`sandbox/fedora/`](sandbox/fedora): Fedora 45 with Python, Node, Docker, Podman, common tools and systemd |
| `ghcr.io/tunneld-it/sandbox-images/sandbox:ubuntu` | [`sandbox/ubuntu/`](sandbox/ubuntu): a minimal Ubuntu 26.04 with Python, Node, Docker, Podman, common tools and systemd |

Each has root, `node`, `python` and `docker` users (`node` and `python` in the `docker` group), each
user's `~/.local/bin` on `PATH`, a MOTD in interactive shells, Docker, whose
daemon a command starts with `dockerd`, and Podman, whose containers get a bridge
network with outbound access, and on Fedora can be checkpointed and restored
with CRIU.

On tunneld.it's microVMs every process runs with `no_new_privs` set, so a
setuid or file-capability binary can't raise a non-root user's privileges,
whatever the image sets: `newuidmap` and `newgidmap` (and so rootless Podman as
`node`, `python` or `docker`), `sudo` and `ping` fail for them there. Root is
unaffected, an unprivileged user namespace (`unshare -U`, `unshare -Ur`) still
works, and `/dev/fuse` is `0666`.

Each runs tunneld, copied in from `ghcr.io/tunneld-it/tunneld:latest` when the
image builds, as its entrypoint. It answers the microVM's lifecycle hooks with
the scripts in `/etc/tunneld/hooks.d/`, and hands PID 1 to the image's `CMD`,
`/usr/local/bin/sandbox`, which runs tini over `sleep infinity` and never exits.
`docker run -it <image> bash` hands it an interactive shell instead.

A script in `/etc/tunneld/hooks.d/` can't count on `terminate` after `suspend`:
`suspend` may be the last hook a microVM sends it. A script that fails or times
out on `suspend` or `resume` ends the sandbox: the microVM is terminated, with no
`terminate` hook.

Every pull request runs [`check.yml`](.github/workflows/check.yml): actionlint and
BuildKit's Dockerfile check, then each image built on amd64 and arm64 with its
smoke tests and [`check-image.sh`](.github/check-image.sh), which runs it as a
microVM does and answers the ready hook without minting a tunnel. It pushes
nothing.

With [Nix](https://nixos.org), `nix develop` has podman, actionlint and
shellcheck, and `nix flake check` runs check.yml's actionlint
([`flake.nix`](flake.nix)).

To add an OS, add `sandbox/<os>/Dockerfile` and put `<os>` in both workflows'
`matrix.os`. The build has to be reproducible: every memory cell of a platform
has to push the same digest, or its tags are left as they were.
