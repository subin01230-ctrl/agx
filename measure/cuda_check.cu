// agx CUDA 동작 확인: 장치 정보, cudaMemGetInfo, 벡터 덧셈 검증
#include <cstdio>
#include <cuda_runtime.h>

#define CK(x) do { cudaError_t e = (x); if (e != cudaSuccess) { printf("CUDA error %s at %s:%d\n", cudaGetErrorString(e), __FILE__, __LINE__); return 1; } } while (0)

__global__ void add(const float* a, const float* b, float* c, int n) {
    int i = blockIdx.x * blockDim.x + threadIdx.x;
    if (i < n) c[i] = a[i] + b[i];
}

int main() {
    int drv = 0, rt = 0, count = 0;
    CK(cudaDriverGetVersion(&drv));
    CK(cudaRuntimeGetVersion(&rt));
    CK(cudaGetDeviceCount(&count));
    printf("driver %d.%d, runtime %d.%d, devices %d\n", drv / 1000, (drv % 1000) / 10, rt / 1000, (rt % 1000) / 10, count);
    cudaDeviceProp p;
    CK(cudaGetDeviceProperties(&p, 0));
    printf("name: %s\ncompute capability: %d.%d\nSMs: %d\nmax clock: %d MHz\nintegrated: %d\ntotalGlobalMem: %.0f MiB\n",
           p.name, p.major, p.minor, p.multiProcessorCount, p.clockRate / 1000, p.integrated, p.totalGlobalMem / 1048576.0);
    size_t fr = 0, tot = 0;
    CK(cudaMemGetInfo(&fr, &tot));
    printf("cudaMemGetInfo: free %.0f MiB / total %.0f MiB\n", fr / 1048576.0, tot / 1048576.0);

    const int n = 1 << 24;
    float *a, *b, *c;
    CK(cudaMallocManaged(&a, n * sizeof(float)));
    CK(cudaMallocManaged(&b, n * sizeof(float)));
    CK(cudaMallocManaged(&c, n * sizeof(float)));
    for (int i = 0; i < n; i++) { a[i] = i * 0.5f; b[i] = 1.0f; }
    add<<<(n + 255) / 256, 256>>>(a, b, c, n);
    CK(cudaGetLastError());
    CK(cudaDeviceSynchronize());
    int bad = 0;
    for (int i = 0; i < n; i++) if (c[i] != i * 0.5f + 1.0f) { bad++; }
    printf("vector add (%d elements): %s (%d mismatches)\n", n, bad ? "FAIL" : "PASS", bad);
    cudaFree(a); cudaFree(b); cudaFree(c);
    return bad ? 1 : 0;
}
