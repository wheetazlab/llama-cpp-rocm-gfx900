# Build stage: the full ROCm SDK, compilers and headers. Nothing from here
# ships except what the runtime stage copies out.
FROM docker.io/library/archlinux:base-devel AS build
RUN pacman -Syu --noconfirm rocm-hip-sdk rocblas hipblas rocm-smi-lib patchelf cmake git && pacman -Scc --noconfirm
ENV ROCM_PATH=/opt/rocm HIP_PATH=/opt/rocm
ENV PATH="/opt/rocm/bin:${PATH}"

# rocm-bandwidth-test, installed into /stage so the runtime stage can copy
# exactly its files (same paths under /opt/rocm).
ARG RBT_COMMIT=ad32506a7a64c7f25c063e04b5e0d3df6780eb2c
RUN git clone https://github.com/ROCm/rocm_bandwidth_test /rbt && git -C /rbt checkout "$RBT_COMMIT" && git -C /rbt submodule update --init --recursive && \
    cmake -S /rbt -B /rbt/build -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH=/opt/rocm \
      -DAMD_APP_STANDALONE_BUILD_PACKAGE=OFF -DAMD_APP_ROCM_BUILD_PACKAGE=ON && \
    cmake --build /rbt/build -j"$(nproc)" && DESTDIR=/stage cmake --install /rbt/build --prefix /opt/rocm

ARG LLAMA_COMMIT=aa16847d7c49c1094d076dc8e1cdd2413b485a98
RUN git clone https://github.com/ggml-org/llama.cpp /llama.cpp && git -C /llama.cpp checkout "$LLAMA_COMMIT"
WORKDIR /llama.cpp
# GGML_NATIVE=OFF: the CPU code is built for talos1-5's i5-9500T (AVX2, FMA,
# F16C, BMI2; no AVX-512), not for the build machine. Native builds on the
# GitHub runner used AVX-512 and llama-server died with SIGILL (exit 132).
RUN HIPCXX="$(hipconfig -l)/clang" cmake -B build -DGGML_HIP=ON -DAMDGPU_TARGETS=gfx900 -DCMAKE_BUILD_TYPE=Release \
      -DGGML_NATIVE=OFF -DGGML_AVX=ON -DGGML_AVX2=ON -DGGML_FMA=ON -DGGML_F16C=ON -DGGML_BMI2=ON && \
    cmake --build build -j"$(nproc)" --target llama-server llama-bench

# Runtime stage: only the ROCm runtime libraries. rocBLAS ships precompiled
# kernels for every GPU family; it loads only the files for the GPU it finds,
# so everything but gfx900 (Vega 10, the Radeon Pro V340) is deleted in the
# same RUN that installs it, or the files would stay in the layer.
FROM docker.io/library/archlinux:base
RUN pacman -Syu --noconfirm hip-runtime-amd rocblas hipblas rocm-smi-lib && pacman -Scc --noconfirm && \
    lib=/opt/rocm/lib/rocblas/library && du -sh "$lib" && \
    find "$lib" -type f -name '*gfx*' ! -name '*gfx900*' -delete && \
    du -sh "$lib" && ls "$lib" | grep -q gfx900
COPY --from=build /stage/ /
# Same path as in the build stage: the binaries find libllama/libggml* there.
COPY --from=build /llama.cpp/build/bin/ /llama.cpp/build/bin/
ENV ROCM_PATH=/opt/rocm PATH="/llama.cpp/build/bin:/opt/rocm/bin:${PATH}"
# ldconfig: rocm-bandwidth-test's libraries were copied into /opt/rocm/lib
# (on the library path via rocm-core's /etc/ld.so.conf.d/rocm.conf) after
# pacman last rebuilt the cache. Then fail the build if any binary is
# missing a shared library.
RUN ldconfig && for b in llama-server llama-bench rocm_bandwidth_test rocm-smi; do \
      p=$(command -v "$b") || { echo "$b: not on PATH"; exit 1; }; \
      head -c4 "$p" | grep -q ELF || continue; \
      if ldd "$p" | grep "not found"; then echo "$b: missing libraries"; exit 1; fi; \
    done
EXPOSE 8080
ENTRYPOINT ["llama-server"]
