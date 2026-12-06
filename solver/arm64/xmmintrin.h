// ARM64 only: <xmmintrin.h> resolves here when solver/arm64 is on the include path (tools/native_flags.sh adds it on
// ARM64 hosts, never on x86). The SSE intrinsics come from sse2neon, fetched by tools/fetch_sse2neon.sh.
#pragma once
#if __has_include("../../third_party/sse2neon/sse2neon.h")
#include "../../third_party/sse2neon/sse2neon.h"
#else
#error "SSE code on ARM64 needs sse2neon: run tools/fetch_sse2neon.sh"
#endif
