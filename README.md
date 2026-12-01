# sandbox-images

MicroVM images for tunneld.it sandboxes, prebuilt so a sandbox can start from
one instead of building its own image first.

Each OS under `sandbox/` has a Dockerfile, and they share `sandbox/common`: the
MOTD, the shell hook that prints it, Podman's registry and engine settings, and
the `dockerd` and `podman` shims that hand cgroup v2 controllers down to
containers. [`prebuild.yml`](.github/workflows/prebuild.yml) builds each
for `linux/amd64` and `linux/arm64`, pushes each by digest to
`ghcr.io/tunneld-it/sandbox-images/sandbox`, makes its microVM images at
512, 1024 and 2048 MiB in tunneld.it's AWS account with
[rowdy](https://github.com/scaffoldly/rowdy)'s Action, and then tags it `:<os>`
once both platforms are in, and `:latest` for Debian. It runs daily, on every push to `main`, and on demand.

| Image | Dockerfile |
| --- | --- |
| `ghcr.io/tunneld-it/sandbox-images/sandbox:debian`, also `:latest` | [`sandbox/debian/`](sandbox/debian), started from rowdy's `scaffoldly/sandbox`: Debian 13 with Python, Node, Docker and common tools |
| `ghcr.io/tunneld-it/sandbox-images/sandbox:fedora` | [`sandbox/fedora/`](sandbox/fedora): the same tools, users, PATH, MOTD, Docker and Podman on Fedora 44 |

Both have root, `node` and `python` users (the last two in a `docker` group),
each user's `~/.local/bin` on `PATH`, a MOTD in interactive shells, Docker, whose
daemon a command starts with `dockerd`, and Podman, each from its distro.

To add an OS, add `sandbox/<os>/Dockerfile` and put `<os>` in the workflow's
`matrix.os`. The build has to be reproducible: every memory cell of a platform
has to push the same digest, or its tags are left as they were.
