# nextui-mupen64plusnx-pak

NextUI emulator pak bundling **mupen64plus-libretro-nx** (mupen64plus-next) as a libretro core for Nintendo 64 emulation.

mupen64plus-next is a cycle-accurate Mupen64Plus fork maintained by the libretro team, featuring the GLideN64 renderer and aarch64 dynamic recompilation for best performance on ARM devices.

## Supported Platforms

| Platform | Device | Toolchain |
|----------|--------|-----------|
| tg5040 | Trimui Smart Pro | `ghcr.io/loveretro/tg5040-toolchain:latest` |
| tg5050 | Trimui Smart Pro S | `ghcr.io/loveretro/tg5050-toolchain:latest` |
| my355 | Miyoo Flip MY355 | `ghcr.io/loveretro/my355-toolchain:latest` |

## Building

Requires Docker.

```sh
# Build for all platforms and create .pakz
make package

# Build for a single platform
make tg5040

# Clean build artifacts (preserves cached source)
make clean

# Clean everything including cached source
make distclean
```

## Installation

Extract `M64.pakz` to the root of your SD card. It will create the correct directory structure:

```
Emus/
├── tg5040/M64.pak/
├── tg5050/M64.pak/
└── my355/M64.pak/
```

Place ROMs in a folder tagged `(M64)`:
```
Roms/Nintendo 64 (M64)/Super Mario 64.z64
```

## Core Version

mupen64plus-libretro-nx is pinned to commit [`58b9daf`](https://github.com/libretro/mupen64plus-libretro-nx/commit/58b9daf940fb43f09c3984c6a7c730f4b4c24861) for reproducible builds.

## License

MIT
