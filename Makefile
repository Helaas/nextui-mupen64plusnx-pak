###########################################################
# NextUI M64 Pak — mupen64plus-libretro-nx libretro core
###########################################################

# Core source
MPN_REPO    := https://github.com/libretro/mupen64plus-libretro-nx.git
# Pin to a specific commit for reproducible builds.
# Update this hash to track a newer release.
MPN_HASH    := 58b9daf940fb43f09c3984c6a7c730f4b4c24861
CORE_SONAME := mupen64plus_libretro.so
UPSTREAM_CORE_SONAME := mupen64plus_next_libretro.so

# Pak metadata
PAK_NAME := M64

# Directories
BUILD_DIR   := build
DIST_DIR    := $(BUILD_DIR)/release
STAGING_DIR := $(BUILD_DIR)/staging
CACHE_DIR   := .cache/mupen64plus-nx
SENTINEL    := .cache/.mpn-$(MPN_HASH)

# Toolchain images
TG5040_TOOLCHAIN := ghcr.io/loveretro/tg5040-toolchain:latest
TG5050_TOOLCHAIN := ghcr.io/loveretro/tg5050-toolchain:latest
MY355_TOOLCHAIN  := ghcr.io/loveretro/my355-toolchain:latest

# Platform-specific CPU tuning flags
# +crc enables ARMv8 hardware CRC32 instructions (used by GLideN64 texture hashing).
TG5040_CPU := -mcpu=cortex-a53+crc -mtune=cortex-a53
TG5050_CPU := -mcpu=cortex-a55+crc -mtune=cortex-a55
MY355_CPU  := -mcpu=cortex-a55+crc -mtune=cortex-a55

# ARM64 architecture defines for mupen64plus-nx dynarec/CPU code.
MPN_CPUFLAGS := -DARM -DARM64

# Common build flags passed to the mupen64plus-libretro-nx Makefile.
# WITH_DYNAREC=aarch64 enables the aarch64 dynamic recompiler.
# HAVE_NEON=0 because the stock HAVE_NEON path pulls in armv7-only .S
# assembly; a separate patch (0004) enables the aarch64-compatible NEON
# intrinsics (3DMathNeon.cpp, gSPNeon.cpp) via NEON_INTRINSICS_ONLY.
# FORCE_GLES3=1 selects OpenGL ES 3.x (-DGLES3) which gives GLideN64
# separate read/draw framebuffers, glBlitFramebuffer, PBOs, and other
# features it needs for proper framebuffer emulation on Mali-G31.
# HAVE_THR_AL=1 enables the Angrylion software renderer (CPU-based, most accurate).
# LLE=1 enables CXD4 low-level RSP emulation.
# HAVE_PARALLEL_RSP=1 enables ParaLLEl JIT-compiled LLE RSP.
# HAVE_LTCG=1 enables link-time optimization across compilation units.
# NEON_INTRINSICS_ONLY=1 compiles NEON math .cpp files without armv7 .S asm.
COMMON_FLAGS := platform=unix \
                WITH_DYNAREC=aarch64 \
                HAVE_NEON=0 \
                FORCE_GLES3=1 \
                HAVE_THR_AL=1 \
                LLE=1 \
                HAVE_PARALLEL_RSP=1 \
                HAVE_LTCG=1 \
                NEON_INTRINSICS_ONLY=1

# Sysroot fixups for tg5050/my355 toolchains:
# - Missing Khronos headers for EGL/GLES (`EGL/*.h`, `KHR/khrplatform.h`)
# - tg5050 lacks libEGL in the sysroot
# - libGLESv2.so is an empty stub on both platforms
# We provide the headers via sysroot-fix/ and relax GL/EGL symbol
# resolution so the device GPU stack can satisfy them at runtime.
SYSROOT_FIX_CFLAGS := -I/workspace/sysroot-fix
TG5050_GL_FIX      := EGL_LIB= GL_LIB="-lGLESv2 -Wl,--unresolved-symbols=ignore-all"
MY355_GL_FIX       := GL_LIB="-lGLESv2 -Wl,--unresolved-symbols=ignore-all"

# Parallel jobs inside container (auto-detect)
JOBS := $$(nproc)

###########################################################
# Phony targets
###########################################################

.PHONY: all package package-tg5040 package-tg5050 package-my355 \
        tg5040 tg5050 my355 checkout clean distclean help

all: package

help:
	@echo "NextUI M64 Pak build system"
	@echo ""
	@echo "Targets:"
	@echo "  make package          Build all platforms and create .pakz"
	@echo "  make tg5040           Build core for TG5040 only"
	@echo "  make tg5050           Build core for TG5050 only"
	@echo "  make my355            Build core for MY355 only"
	@echo "  make package-tg5040   Build + package .pak for TG5040"
	@echo "  make package-tg5050   Build + package .pak for TG5050"
	@echo "  make package-my355    Build + package .pak for MY355"
	@echo "  make checkout         Clone/update mupen64plus-libretro-nx source"
	@echo "  make clean            Remove build artifacts"
	@echo "  make distclean        Remove build artifacts and cached source"

###########################################################
# Source checkout — pinned to MPN_HASH for reproducibility
###########################################################

checkout: $(SENTINEL)

$(SENTINEL):
	@echo "==> Checking out mupen64plus-libretro-nx @ $(MPN_HASH)"
	@mkdir -p .cache
	@if [ ! -d "$(CACHE_DIR)/.git" ]; then \
		git clone --depth 1 $(MPN_REPO) $(CACHE_DIR); \
	fi
	@cd $(CACHE_DIR) && \
		git fetch --depth=1 origin $(MPN_HASH) && \
		git checkout -f $(MPN_HASH)
	@echo "==> Applying patches"
	@cd $(CACHE_DIR) && \
		for p in $(CURDIR)/patches/*.patch; do \
			echo "  Applying $$(basename $$p)"; \
			git apply --whitespace=nowarn "$$p" || exit 1; \
		done
	@touch $(SENTINEL)

###########################################################
# Platform builds — cross-compile inside Docker
###########################################################

# Usage: $(call docker_build,<toolchain-image>,<cpu-flags>,<output-dir>,<extra-cflags>,<extra-make-args>)
define docker_build
	@echo "==> Building $(CORE_SONAME) for $(3)"
	@mkdir -p $(BUILD_DIR)/$(3)
	docker run --rm \
		-v "$(CURDIR)":/workspace \
		-w /workspace/$(CACHE_DIR) \
		$(1) \
		/bin/bash -c '\
			make clean && \
			make \
				$(COMMON_FLAGS) \
				CPUFLAGS="$(MPN_CPUFLAGS) $(2) $(4) -fomit-frame-pointer -ffast-math -funroll-loops" \
				$(5) \
				-j$(JOBS) && \
			$${CROSS_COMPILE}strip $(UPSTREAM_CORE_SONAME) \
		'
	@cp $(CACHE_DIR)/$(UPSTREAM_CORE_SONAME) $(BUILD_DIR)/$(3)/$(CORE_SONAME)
	@echo "==> Built: $(BUILD_DIR)/$(3)/$(CORE_SONAME)"
endef

# tg5040: full GLES sysroot — no fixups needed
tg5040: $(SENTINEL)
	$(call docker_build,$(TG5040_TOOLCHAIN),$(TG5040_CPU),tg5040,,)

# tg5050/my355: need KHR header fix + linker override for empty GLES stubs
tg5050: $(SENTINEL)
	$(call docker_build,$(TG5050_TOOLCHAIN),$(TG5050_CPU),tg5050,$(SYSROOT_FIX_CFLAGS),$(TG5050_GL_FIX))

my355: $(SENTINEL)
	$(call docker_build,$(MY355_TOOLCHAIN),$(MY355_CPU),my355,$(SYSROOT_FIX_CFLAGS),$(MY355_GL_FIX))

###########################################################
# Packaging — assemble .pak directories
###########################################################

# Usage: $(call assemble_pak,<platform>)
define assemble_pak
	@echo "==> Assembling $(PAK_NAME).pak for $(1)"
	@rm -rf "$(BUILD_DIR)/$(1)/$(PAK_NAME).pak"
	@mkdir -p "$(BUILD_DIR)/$(1)/$(PAK_NAME).pak"
	@cp launch.sh      "$(BUILD_DIR)/$(1)/$(PAK_NAME).pak/"
	@cp default.cfg    "$(BUILD_DIR)/$(1)/$(PAK_NAME).pak/"
	@cp "$(BUILD_DIR)/$(1)/$(CORE_SONAME)" "$(BUILD_DIR)/$(1)/$(PAK_NAME).pak/"
	@if [ -f LICENSE ]; then cp LICENSE "$(BUILD_DIR)/$(1)/$(PAK_NAME).pak/"; fi
endef

package-tg5040: tg5040
	$(call assemble_pak,tg5040)

package-tg5050: tg5050
	$(call assemble_pak,tg5050)

package-my355: my355
	$(call assemble_pak,my355)

###########################################################
# Final .pakz — multi-platform archive
###########################################################

package: package-tg5040 package-tg5050 package-my355
	@echo "==> Creating $(PAK_NAME).pakz"
	@rm -rf $(STAGING_DIR)
	@mkdir -p $(STAGING_DIR)/Emus/tg5040
	@mkdir -p $(STAGING_DIR)/Emus/tg5050
	@mkdir -p $(STAGING_DIR)/Emus/my355
	@cp -a "$(BUILD_DIR)/tg5040/$(PAK_NAME).pak" $(STAGING_DIR)/Emus/tg5040/
	@cp -a "$(BUILD_DIR)/tg5050/$(PAK_NAME).pak" $(STAGING_DIR)/Emus/tg5050/
	@cp -a "$(BUILD_DIR)/my355/$(PAK_NAME).pak"  $(STAGING_DIR)/Emus/my355/
	@mkdir -p $(DIST_DIR)
	@cd $(STAGING_DIR) && zip -9 -r "$(CURDIR)/$(DIST_DIR)/$(PAK_NAME).pakz" . \
		-x '.DS_Store' '**/.DS_Store'
	@echo "==> Done: $(DIST_DIR)/$(PAK_NAME).pakz"

###########################################################
# Cleanup
###########################################################

clean:
	rm -rf $(BUILD_DIR)

distclean: clean
	rm -rf .cache
