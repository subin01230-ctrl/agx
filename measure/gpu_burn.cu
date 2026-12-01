// agx GPU 부하: FP16 텐서 코어 GEMM(cuBLAS)을 지정한 초 동안 반복
// 사용법: ./gpu_burn <초> [행렬 크기, 기본 4096]
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cublas_v2.h>
#include <cuda_fp16.h>
#include <cuda_runtime.h>

#define CK(x) do { cudaError_t e = (x); if (e != cudaSuccess) { printf("CUDA error %s line %d\n", cudaGetErrorString(e), __LINE__); return 1; } } while (0)
#define CB(x) do { cublasStatus_t s = (x); if (s != CUBLAS_STATUS_SUCCESS) { printf("cuBLAS error %d line %d\n", (int)s, __LINE__); return 1; } } while (0)

__global__ void fill(__half* p, size_t n, float v) {
    size_t i = blockIdx.x * (size_t)blockDim.x + threadIdx.x;
    if (i < n) p[i] = __float2half(v * ((i % 7) + 1) * 0.01f);
}

int main(int argc, char** argv) {
    int secs = argc > 1 ? atoi(argv[1]) : 60;
    int n = argc > 2 ? atoi(argv[2]) : 4096;
    size_t elems = (size_t)n * n;
    __half *A, *B, *C;
    CK(cudaMalloc(&A, elems * sizeof(__half)));
    CK(cudaMalloc(&B, elems * sizeof(__half)));
    CK(cudaMalloc(&C, elems * sizeof(__half)));
    fill<<<(elems + 255) / 256, 256>>>(A, elems, 1.0f);
    fill<<<(elems + 255) / 256, 256>>>(B, elems, 2.0f);
    CK(cudaDeviceSynchronize());

    cublasHandle_t h;
    CB(cublasCreate(&h));
    CB(cublasSetMathMode(h, CUBLAS_TENSOR_OP_MATH));
    __half alpha = __float2half(1.0f), beta = __float2half(0.0f);

    auto t0 = std::chrono::steady_clock::now();
    long iters = 0;
    double el = 0;
    while (el < secs) {
        for (int k = 0; k < 4; k++) {
            CB(cublasGemmEx(h, CUBLAS_OP_N, CUBLAS_OP_N, n, n, n, &alpha, A, CUDA_R_16F, n, B, CUDA_R_16F, n,
                            &beta, C, CUDA_R_16F, n, CUBLAS_COMPUTE_16F, CUBLAS_GEMM_DEFAULT_TENSOR_OP));
        }
        CK(cudaDeviceSynchronize());
        iters += 4;
        el = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
    }
    double tflops = 2.0 * n * (double)n * n * iters / el / 1e12;
    printf("gpu_burn: %ld GEMM(%d) in %.1fs = %.2f TFLOPS (FP16 tensor)\n", iters, n, el, tflops);
    cublasDestroy(h);
    cudaFree(A); cudaFree(B); cudaFree(C);
    return 0;
}
