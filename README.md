# S23-Kernel (`dm1q` / SM-S911B EUX — One UI 8.5)

Custom **GKI 2.0 (`android13-5.15`)** Linux **5.15.227** common kernel tailored for the **Samsung Galaxy S23 (`dm1q`, SM-S911B EUX, Snapdragon 8 Gen 2 / SM8550)** running **One UI 8.5**, with the **latest stable KernelSU-Next** fetched dynamically at build time and KMI-safe security & performance backports from newer Linux kernels.

---

## Features & Backports

### Base & Security Backports
- **Samsung SM8550 Minimal OEM Common Kernel Base**: Rebased on [`samsung-sm8550/kernel_samsung_sm8550-common`](https://github.com/samsung-sm8550/kernel_samsung_sm8550-common) (Edgars Cirulis's clean, known-booting minimal OEM `android13-5.15` GKI base) preserving Samsung's GKI KMI ABI so stock One UI 8.5 `vendor_dlkm` modules load cleanly.
- **AOSP `android13-5.15-lts` through Linux `5.15.227` (Dec 2026)**: Synced upstream Linux 5.15.y LTS and Android security/CVE fixes from `5.15.209` through `5.15.227`.
- **GKI KMI-Safe Kernel Hardening**: Preserves `CONFIG_SLAB_FREELIST_RANDOM`, `CONFIG_SLAB_FREELIST_HARDENED`, `CONFIG_HARDENED_USERCOPY`, `CONFIG_INIT_ON_ALLOC_DEFAULT_ON`, `CONFIG_BPF_JIT_ALWAYS_ON`, and `CONFIG_RELR=y`.
- **Clean Boot-Safe Configuration**: Minimal surgical `arch/arm64/configs/s23_dm1q.fragment` built on top of `gki_defconfig` with `CONFIG_ZRAM=y`, `CONFIG_ZSMALLOC=y`, `CONFIG_RELR=y`, `CONFIG_LTO_CLANG_THIN=y`, and zero Samsung anti-root/FIPS/UBSAN/MODULE_SIG traps.

### Root Integration
- **KernelSU-Next (latest release, built-in, no SUSFS)**: Integrated via the official [KernelSU-Next `setup.sh`](https://kernelsu-next.github.io/webpage/pages/installation.html) script (`curl -LSs "https://raw.githubusercontent.com/KernelSU-Next/KernelSU-Next/next/kernel/setup.sh" | bash -`) on every local (`./build_s23.sh`) and GitHub Actions build. On GKI 5.15+, KernelSU-Next v3.x uses native arm64 syscall tracepoint and LSM hooks without intrusive legacy VFS patches.

### Battery & Power Efficiency (KMI-Safe, SM8550-Tailored)
- **Power-Efficient Workqueues Enabled by Default (`CONFIG_WQ_POWER_EFFICIENT_DEFAULT=y`)**: Unbinds `WQ_POWER_EFFICIENT` workqueues across core kernel and stock QCOM/Samsung `vendor_dlkm` modules so background tasks pack onto already-awake efficiency cores instead of waking deep-idle big cores.
- **RCU Lazy Enabled by Default (`CONFIG_RCU_LAZY=y`, `CONFIG_RCU_LAZY_DEFAULT_OFF=n`)**: Activates Google/Android RCU callback lazy batching at boot to cut idle/light-load power draw.
- **Power-Efficient Background Pollers**: Routed `mm/vmstat` 1 Hz shepherd, `fs/fs-writeback` `dirtytime_work`, `drivers/pci` `pci_pme_work`, `drivers/scsi/ufs` `rpm_dev_flush_recheck_work`, and Samsung's 5-second `cdev_print_work` (converted to deferrable work) onto power-efficient workqueues.
- **Suspend & Idle Wakeup Reduction**: Tightened `alarmtimer_suspend()` post-wake hold from fixed 2s to exact remaining alarm delta (`clamp(min + 1ms, 1ms..2000ms)`), cut failed suspend process-freeze timeout (`20s -> 1s`), and increased PCIe PME scan interval (`1s -> 4s`).

### Performance Backports (from Linux 6.x / Upstream)
- **Google BBRv3 + TCP PLB**: Backported with Android KABI compliance (`CONFIG_TCP_CONG_BBR3=y`, default congestion control) alongside `FQ`, `FQ_CODEL`, `CAKE`, `PIE`, and `FQ_PIE` qdiscs.
- **MGLRU Enabled by Default**: Multi-Gen LRU (`CONFIG_LRU_GEN_ENABLED=y`) active from boot with LZ4 / LZ4HC / ZSTD compression support.
- **Linux 6.14+ NTSync**: Backported `drivers/misc/ntsync.c` (`CONFIG_NTSYNC=y`) for low-overhead Wine/Proton/Winlator synchronization.
- **ARM64 Memory Alignment**: 16-byte aligned `clear_page()` for `CONFIG_INIT_ON_ALLOC_DEFAULT_ON` (stock scalar `memcmp.S` preserved for EL1 FP/SIMD safety).
- **Scheduler & Power Management**: Backported Linux 6.2 `select_idle_capacity()` CPU scan order (`20e508d375c0`), disabled `CACHE_HOT_BUDDY` for SM8550's DynamIQ Shared Unit (DSU) shared L3, and eliminated redundant `s2idle_wake()` calls in `pm_system_wakeup()`.
- **Storage, VFS & Networking Tuning**: Reduced F2FS uncongestion wait timeout (`20ms -> 6ms`), enlarged `DEF_MIN_FSYNC_BLOCKS` (`8 -> 20`), tuned `sysctl_vfs_cache_pressure` (`100 -> 50`), and increased `_SK_MEM_PACKETS` (`256 -> 1024`).

---

## Building Locally

### Prerequisites
- Clang/LLVM + LLD (tested with Clang 18–23 & LLD)
- `aarch64-linux-gnu-` and `arm-linux-gnueabi-` binutils/cross-compilers
- `bc`, `bison`, `flex`, `libssl-dev`, `libelf-dev`, `pahole` (`dwarves`), `cpio`, `lz4`, `zstd`

### Clone & Compile
```bash
git clone https://github.com/LisaExists/S23-Kernel.git
cd S23-Kernel
./build_s23.sh
```

`build_s23.sh` automatically runs the official KernelSU-Next `setup.sh` script to fetch/update to the latest tagged release before configuring and compiling. Useful options:
- `KSU_REF=dev ./build_s23.sh` or `KSU_REF=v3.4.2 ./build_s23.sh` — pass a specific tag/branch to `setup.sh` (default: latest release)
- `SKIP_KSU_FETCH=1 ./build_s23.sh` — skip running `setup.sh` for offline rebuilds
- `./build_s23.sh --fetch-ksu-only` — run `setup.sh` without starting a build

Output kernel image: `out/arch/arm64/boot/Image` (`5.15.227-android13-8-g<shortsha>`).

---

## Flashing (AnyKernel3)

1. Download the `S23-Kernel-*-KSUN-*.zip` artifact from **GitHub Actions** (or **Releases**).
2. Flash via a GKI-compatible custom recovery (TWRP) or kernel flasher app (e.g., Horizon Kernel Flasher / Franco Kernel Manager) on an unlocked **Galaxy S23 (`dm1q` / SM-S911B EUX)** running **One UI 8.5**.
3. Install the matching **KernelSU-Next Manager** APK from [`KernelSU-Next/KernelSU-Next` Releases](https://github.com/KernelSU-Next/KernelSU-Next/releases/latest).

> **Note:** Always back up your stock `boot.img` before flashing any custom kernel.

---

## Credits

- [Android Common Kernel (`android13-5.15-lts`)](https://android.googlesource.com/kernel/common/)
- [samsung-sm8550/kernel_samsung_sm8550-common (Edgars Cirulis minimal OEM base)](https://github.com/samsung-sm8550/kernel_samsung_sm8550-common)
- [KernelSU-Next](https://github.com/KernelSU-Next/KernelSU-Next)
- [Google BBR](https://github.com/google/bbr)
- [AnyKernel3](https://github.com/osm0sis/AnyKernel3)
