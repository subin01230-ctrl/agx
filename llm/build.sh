#!/bin/sh
cd /data/src/llama.cpp
export PATH=/data/tools/cmake/bin:/usr/local/cuda/bin:$PATH
date
cmake -B build -DGGML_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=72 -DCMAKE_BUILD_TYPE=Release -DLLAMA_CURL=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF && cmake --build build -j4 --target llama-server llama-cli llama-bench
echo "exit=$?"; date
