# llama-cpp-rocm-gfx900

[llama.cpp](https://github.com/ggml-org/llama.cpp)'s `llama-server` and
`llama-bench` built with ROCm/HIP for **gfx900** (Vega 10: Radeon Pro V340,
Instinct MI25), on Arch Linux, whose rocBLAS still ships gfx900 kernels.
llama.cpp's own ROCm image doesn't build gfx900.

Also in the image: `rocm-smi` (Arch `rocm-smi-lib`) and
[`rocm_bandwidth_test`](https://github.com/ROCm/rocm_bandwidth_test), built
from source because Arch doesn't package it.

Two stages: the build stage has the full ROCm SDK; the image ships only the
ROCm runtime libraries and the built binaries. rocBLAS's precompiled kernels
for every GPU family except gfx900 are deleted, so the image runs only on
gfx900.

- Image: `ghcr.io/wheetazlab/llama-cpp-rocm-gfx900:llama-<llama.cpp commit>-<this repo's commit>`
- Versions: `LLAMA_COMMIT` and `RBT_COMMIT` in the [Dockerfile](Dockerfile).
  Change one and push to `main`; the [build workflow](.github/workflows/build.yaml)
  builds on GitHub's `ubuntu-24.04` runner and pushes the image.
- Used by the `qwen` app in [omni-talos-gitops](https://github.com/wheetazlab/omni-talos-gitops)
  (`apps/qwen`), on the Radeon Pro V340 of `wheethome-talos1-5`.
