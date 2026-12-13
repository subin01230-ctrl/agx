#!/bin/sh
set -eu
patch_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd /data/src/llama.cpp
export PATH=/data/tools/cmake/bin:/usr/local/cuda/bin:$PATH
. "$patch_dir/idle-exit.sh"
agx_apply_idle_patch
cmake -B build -DGGML_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=72 -DCMAKE_BUILD_TYPE=Release -DLLAMA_CURL=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF
cmake --build build -j4 --target llama-server llama-cli llama-bench
