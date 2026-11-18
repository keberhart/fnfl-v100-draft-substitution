// lab compat (2026-11-18, branch lab): Ubuntu's nvidia-cuda-dev 12.4.127
// headers lack cudaGetDriverEntryPointByVersion (the dev machine uses CUDA 12.8).
// The unversioned cudaGetDriverEntryPoint has identical semantics for our uses; we
// ignore the requested version. If this file makes the build FAIL with a redefinition
// on a newer cudart (>= the one that ships ByVersion), delete the three includes and
// this file - the engine then needs no patch.
#pragma once
#include <cuda_runtime.h>
#if !defined(FNFL_CUDART_HAS_ENTRYPOINT_BY_VERSION)
inline cudaError_t cudaGetDriverEntryPointByVersion(const char * symbol, void ** funcPtr,
                                                    unsigned long long cudaVersion,
                                                    unsigned long long flags,
                                                    enum cudaDriverEntryPointQueryResult * driverStatus) {
    (void)cudaVersion;
    return cudaGetDriverEntryPoint(symbol, funcPtr, flags, driverStatus);
}
#endif
