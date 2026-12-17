# sandbox-images

MicroVM images for tunneld.it sandboxes, prebuilt so a sandbox can start from
one instead of building its own image first.

`sandbox:nix` is built by Nix, from [`flake.nix`](flake.nix)'s `sandbox-nix`
([`sandbox/nix/default.nix`](sandbox/nix/default.nix)): every program in it is
a nixpkgs package at `flake.lock`'s revision, and tunneld is tunneld's own
flake's, an input locked there too, so the same lock gives the same image.
[`sandbox/common`](sandbox/common) has its files: the MOTD, the shell hook that
prints it, Podman's registry and engine settings, the lifecycle hook scripts,
and the `dockerd` and `podman` shims that hand cgroup v2 controllers down to
containers.

[`prebuild.yml`](.github/workflows/prebuild.yml) builds it for `linux/amd64`
and `linux/arm64`, pushes each by digest to
`ghcr.io/tunneld-it/sandbox-images/sandbox`, makes its microVM images at 512,
1024 and 2048 MiB in tunneld.it's AWS account with
[rowdy](https://github.com/scaffoldly/rowdy)'s Action, which takes the image
itself, and then tags it `:nix` once every one is in. It runs on every push to
`main` and on demand.

| Image                                         | What                                                                                              |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| `ghcr.io/tunneld-it/sandbox-images/sandbox:nix` | nixpkgs with Python, Node, Docker, Podman, nix, git, curl, jq, iptables, s3fs, bindfs, lsof and busybox |

It has root, `node`, `python` and `docker` users (`node` and `python` in the
`docker` group), each user's `~/.local/bin` on `PATH`, a MOTD in interactive
shells, Docker, whose daemon a command starts with `dockerd`, Podman, whose
containers get a bridge network with outbound access, CRIU, and nix, which adds
anything else: `nix profile add nixpkgs#<package>`, as root, into the default
profile, which every user's `PATH` has. It has no systemd.

Each package's license texts are in `/usr/share/licenses`: `spdx/<id>.txt` from
SPDX's license list, by the ids nixpkgs' `meta.license` names, and `<package>/`
naming its own, with tunneld's LICENSE. The image's
`org.opencontainers.image.licenses` label is all of them.

On tunneld.it's microVMs every process runs with `no_new_privs` set, so a
setuid or file-capability binary can't raise a non-root user's privileges,
whatever the image sets: `newuidmap` and `newgidmap` (and so rootless Podman as
`node`, `python` or `docker`) and `fusermount3` fail for them there. Root is
unaffected, an unprivileged user namespace (`unshare -U`, `unshare -Ur`) still
works, and `/dev/fuse` is `0666`.

It runs tunneld as its entrypoint. It answers the microVM's lifecycle hooks
with the scripts in `/etc/tunneld/hooks.d/`, and hands PID 1 to the image's
`CMD`, `/usr/local/bin/sandbox`, which runs tini over `sleep infinity` and never
exits. `docker run -it <image> bash` hands it an interactive shell instead.

A script in `/etc/tunneld/hooks.d/` can't count on `terminate` after `suspend`:
`suspend` may be the last hook a microVM sends it. A script that fails or times
out on `suspend` or `resume` ends the sandbox: the microVM is terminated, with no
`terminate` hook.

Every pull request runs [`check.yml`](.github/workflows/check.yml): actionlint
through `nix flake check`, then the image built on amd64 and arm64, checked by
[`check-image.sh`](.github/check-image.sh), which runs it as a microVM does and
answers the ready hook without minting a tunnel, and by
[`smoke-image.sh`](.github/smoke-image.sh), which runs in it: each tool, the
users, the setuid helpers and the MOTD. It pushes nothing. Another repository
calls it as a reusable workflow, with `working-directory` naming this one's
folder in its checkout.

```sh
nix develop                  # podman, skopeo, actionlint and shellcheck
nix flake check              # check.yml's actionlint
nix build .#sandbox-nix      # on Linux: the image, for docker load < result
```

A change to tunneld reaches the image when `flake.lock` moves:
[`update-flake-lock.yml`](.github/workflows/update-flake-lock.yml) opens a pull
request whenever tunneld's `main` has, hourly, after running Check on it itself
(the pull request links that run), and Prebuild runs once it merges. nixpkgs moves only by hand, `nix flake update nixpkgs`, since it
changes every package in the image.
