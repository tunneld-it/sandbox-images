# sandbox-images

MicroVM images for tunneld.it sandboxes, prebuilt so a sandbox can start from
one instead of building its own image first.

Each directory holds a Dockerfile. [`prebuild.yml`](.github/workflows/prebuild.yml)
builds it for `linux/amd64` and `linux/arm64`, pushes each by digest to
`ghcr.io/tunneld-it/sandbox-images/<name>`, makes its microVM images at 512,
1024 and 2048 MiB in tunneld.it's AWS account with
[rowdy](https://github.com/scaffoldly/rowdy)'s Action, and then tags `:latest`
once both platforms are in. It runs daily, on every push to `main`, and on demand.

| Image | Dockerfile |
| --- | --- |
| `ghcr.io/tunneld-it/sandbox-images/sandbox` | [`sandbox/`](sandbox), started from rowdy's `scaffoldly/sandbox`: Python, Node, Docker and common tools on Debian, built reproducibly |

To add an image, add `<name>/Dockerfile` and put `<name>` in the workflow's
`matrix.name`. The build has to be reproducible: every memory cell of a
platform has to push the same digest, or `:latest` is left as it was.
