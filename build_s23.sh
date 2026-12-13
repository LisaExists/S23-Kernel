#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${OUT_DIR:-${ROOT_DIR}/out}"
JOBS="${JOBS:-$(nproc)}"
DEFCONFIG="${DEFCONFIG:-gki_defconfig}"
FRAGMENT="${FRAGMENT:-arch/arm64/configs/s23_dm1q.fragment}"
TARGET="${TARGET:-Image}"

KSU_SETUP_URL="${KSU_SETUP_URL:-https://raw.githubusercontent.com/KernelSU-Next/KernelSU-Next/next/kernel/setup.sh}"
KSU_DIR="${KSU_DIR:-${ROOT_DIR}/KernelSU-Next}"
KSU_REF="${KSU_REF:-latest}"
SKIP_KSU_FETCH="${SKIP_KSU_FETCH:-0}"
FETCH_KSU_ONLY=0

for arg in "$@"; do
    case "${arg}" in
        --fetch-ksu-only)
            FETCH_KSU_ONLY=1
            ;;
        -h|--help)
            cat <<EOF
Usage: $(basename "$0") [--fetch-ksu-only]

Environment variables:
  OUT_DIR          Build output directory (default: ./out)
  JOBS             Parallel make jobs (default: nproc)
  TARGET           Kernel make target (default: Image)
  CLANG_BIN_DIR    Optional path prepended to PATH for Clang/LLD
  KSU_REF          KernelSU-Next ref passed to official setup.sh (default: latest release)
  SKIP_KSU_FETCH   Set to 1 to skip running KernelSU-Next setup.sh (offline rebuilds)
EOF
            exit 0
            ;;
        *)
            echo "Unknown option: ${arg}" >&2
            exit 2
            ;;
    esac
done

fetch_kernelsu_next() {
    if [[ "${SKIP_KSU_FETCH}" == "1" ]]; then
        if [[ ! -d "${KSU_DIR}/kernel" ]]; then
            echo "ERROR: SKIP_KSU_FETCH=1 was set, but ${KSU_DIR}/kernel does not exist." >&2
            exit 1
        fi
        echo "==> Skipping KernelSU-Next setup.sh (SKIP_KSU_FETCH=1)"
    else
        echo "==> Running official KernelSU-Next setup.sh (ref: ${KSU_REF})"
        (
            cd "${ROOT_DIR}"
            if [[ -z "${KSU_REF}" || "${KSU_REF}" == "latest" ]]; then
                curl -LSs "${KSU_SETUP_URL}" | bash -
            else
                curl -LSs "${KSU_SETUP_URL}" | bash -s "${KSU_REF}"
            fi
        )
    fi

    local ksu_desc ksu_sha
    ksu_desc="$(git -C "${KSU_DIR}" describe --tags --always 2>/dev/null || echo unknown)"
    ksu_sha="$(git -C "${KSU_DIR}" rev-parse --short HEAD 2>/dev/null || echo unknown)"
    echo "==> KernelSU-Next ready: ${ksu_desc} (${ksu_sha})"

    mkdir -p "${OUT_DIR}"
    printf "%s\n" "${ksu_desc}" > "${OUT_DIR}/ksu_version.txt"
}

fetch_kernelsu_next

if [[ "${FETCH_KSU_ONLY}" == "1" ]]; then
    exit 0
fi

MAKE_ARGS=(
    "O=${OUT_DIR}"
    "ARCH=arm64"
    "LLVM=1"
    "LLVM_IAS=1"
    "CROSS_COMPILE=aarch64-linux-gnu-"
    "CROSS_COMPILE_COMPAT=arm-linux-gnueabi-"
    "KBUILD_BUILD_USER=${KBUILD_BUILD_USER:-builder}"
    "KBUILD_BUILD_HOST=${KBUILD_BUILD_HOST:-s23-dm1q}"
)

if [[ -n "${CLANG_BIN_DIR:-}" ]]; then
    export PATH="${CLANG_BIN_DIR}:${PATH}"
fi

echo "==> Configuring kernel (${DEFCONFIG} + ${FRAGMENT})"
make -C "${ROOT_DIR}" "${MAKE_ARGS[@]}" "${DEFCONFIG}"

"${ROOT_DIR}/scripts/kconfig/merge_config.sh" \
    -m -O "${OUT_DIR}" \
    "${OUT_DIR}/.config" \
    "${ROOT_DIR}/${FRAGMENT}"

make -C "${ROOT_DIR}" "${MAKE_ARGS[@]}" olddefconfig

echo "==> Verifying critical S23 (dm1q) One UI 8.5 + KernelSU-Next config flags"
grep -E "^(CONFIG_LOCALVERSION|CONFIG_LOCALVERSION_AUTO|CONFIG_KSU|CONFIG_ZRAM|CONFIG_ZSMALLOC|CONFIG_RELR|CONFIG_LRU_GEN_ENABLED|CONFIG_WQ_POWER_EFFICIENT_DEFAULT|CONFIG_RCU_LAZY|CONFIG_TCP_CONG_BBR3|CONFIG_DEFAULT_BBR3|CONFIG_DEFAULT_TCP_CONG|CONFIG_NTSYNC|CONFIG_LTO_CLANG_THIN)=" "${OUT_DIR}/.config" || true
grep -E "^# CONFIG_(UBSAN|MODULE_SIG|LTO_CLANG_FULL|RCU_LAZY_DEFAULT_OFF|WERROR) is not set" "${OUT_DIR}/.config" || true

echo "==> Building ${TARGET} with ${JOBS} parallel jobs"
make -C "${ROOT_DIR}" -j"${JOBS}" "${MAKE_ARGS[@]}" "${TARGET}"

KERNEL_IMAGE="${OUT_DIR}/arch/arm64/boot/Image"
if [[ -f "${KERNEL_IMAGE}" ]]; then
    echo "==> Build succeeded: ${KERNEL_IMAGE}"
    ls -lh "${KERNEL_IMAGE}"
    echo "==> Kernel release: $(cat "${OUT_DIR}/include/config/kernel.release")"
fi
