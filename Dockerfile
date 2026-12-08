# llama.cpp (https://github.com/ggml-org/llama.cpp) built with ROCm/HIP for
# gfx900 (Vega 10: Radeon Pro V340, MI25). llama.cpp's own ROCm image doesn't
# build gfx900; Arch Linux still ships rocBLAS kernels for it.
FROM docker.io/library/archlinux:base-devel

RUN pacman -Syu --noconfirm rocm-hip-sdk rocblas hipblas rocm-smi-lib patchelf cmake git && pacman -Scc --noconfirm

# Arch installs ROCm in /opt/rocm and adds it to PATH only in login shells.
ENV ROCM_PATH=/opt/rocm HIP_PATH=/opt/rocm
ENV PATH="/llama.cpp/build/bin:/opt/rocm/bin:${PATH}"

# rocm-bandwidth-test (https://github.com/ROCm/rocm_bandwidth_test): not an
# Arch package. develop, because its newest tag is for ROCm 7.2.
ARG RBT_COMMIT=ad32506a7a64c7f25c063e04b5e0d3df6780eb2c
RUN git clone https://github.com/ROCm/rocm_bandwidth_test /rbt && git -C /rbt checkout "$RBT_COMMIT" && git -C /rbt submodule update --init --recursive && \
    cmake -S /rbt -B /rbt/build -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH=/opt/rocm \
      -DAMD_APP_STANDALONE_BUILD_PACKAGE=OFF -DAMD_APP_ROCM_BUILD_PACKAGE=ON && \
    cmake --build /rbt/build -j"$(nproc)" && cmake --install /rbt/build --prefix /opt/rocm && rm -rf /rbt

# llama.cpp master with Qwen4 (ggml-org/llama.cpp#33626) and --ple (#31185).
ARG LLAMA_COMMIT=aa16847d7c49c1094d076dc8e1cdd2413b485a98
RUN git clone https://github.com/ggml-org/llama.cpp /llama.cpp && git -C /llama.cpp checkout "$LLAMA_COMMIT"
WORKDIR /llama.cpp
RUN HIPCXX="$(hipconfig -l)/clang" cmake -B build -DGGML_HIP=ON -DAMDGPU_TARGETS=gfx900 -DCMAKE_BUILD_TYPE=Release && \
    cmake --build build -j"$(nproc)" --target llama-server llama-bench

EXPOSE 8080
ENTRYPOINT ["llama-server"]
