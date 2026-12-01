// 로컬 추가 파일 — Jetson AGX Xavier(sm_72) + CUDA 11.4 에서 sd.cpp CUDA 확장을 컴파일하기 위한 호환 헤더.
// CUDA 11.4 의 cuda_bf16.h 는 아래 bfloat16 도우미를 __CUDA_ARCH__ >= 800 일 때만 선언한다.
// 같은 헤더가 모든 아키텍처에 제공하는 함수(__floats2bfloat162_rn, __low2float, __high2float)로 같은 동작을 낸다.
#pragma once
#if defined(__CUDACC__)
#include <cuda_runtime.h>
#include <cuda_fp16.h>
#include <cuda_bf16.h>
#if defined(__CUDA_ARCH__) && (__CUDA_ARCH__ < 800) && (CUDART_VERSION < 12000)
static __host__ __device__ __inline__ __nv_bfloat162 __float22bfloat162_rn(const float2 a) {
    return __floats2bfloat162_rn(a.x, a.y);
}
static __host__ __device__ __inline__ float2 __bfloat1622float2(const __nv_bfloat162 a) {
    return make_float2(__low2float(a), __high2float(a));
}
static __host__ __device__ __inline__ __nv_bfloat16 __low2bfloat16(const __nv_bfloat162 a) {
    return a.x;
}
static __host__ __device__ __inline__ __nv_bfloat16 __high2bfloat16(const __nv_bfloat162 a) {
    return a.y;
}
#endif
#endif
