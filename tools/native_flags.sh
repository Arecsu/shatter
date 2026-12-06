# Sourced by the native solver tools. Sets NATIVE_ARCH_FLAGS (a bash array) for the host:
#   x86: empty, so x86 builds are unchanged.
#   ARM64: solver/arm64 on the include path, so SSE headers resolve to sse2neon (tools/fetch_sse2neon.sh) if SSE code
#   is compiled, and -ffp-contract=off, because clang fuses a * b + c into FMA on ARM64 by default and that changes
#   the results (x86 SSE2 has no FMA).
# Use as ${NATIVE_ARCH_FLAGS[@]+"${NATIVE_ARCH_FLAGS[@]}"} (safe with set -u and bash 3.2).
NATIVE_ARCH_FLAGS=()
case "$(uname -m)" in
  arm64|aarch64) NATIVE_ARCH_FLAGS=(-I"$ROOT/solver/arm64" -ffp-contract=off) ;;
esac
