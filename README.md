# sandbox-images

MicroVM images for tunneld.it sandboxes, prebuilt so a sandbox can start from
one instead of building its own image first.

Each directory holds a Dockerfile. [`prebuild.yml`](.github/workflows/prebuild.yml)
builds it with [rowdy](https://github.com/scaffoldly/rowdy)'s Action, for
`linux/amd64` and `linux/arm64` at 512, 1024 and 2048 MiB. Each build pushes
the image by digest to `ghcr.io/tunneld-it/prebuild/<name>`, makes its microVM
image in tunneld.it's AWS account, and then tags `:latest` once both platforms
are in. It runs daily, on every push to `main`, and on demand.

| Image | Dockerfile |
| --- | --- |
| `ghcr.io/tunneld-it/prebuild/sandbox` | [`sandbox/`](sandbox), a copy of `scaffoldly/sandbox` from rowdy, built reproducibly |

To add an image, add `<name>/Dockerfile` and put `<name>` in the workflow's
`matrix.name`. The build has to be reproducible: every memory cell of a
platform has to push the same digest, or `:latest` is left as it was.
