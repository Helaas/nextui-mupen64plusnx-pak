#!/bin/sh

EMU_EXE=mupen64plus
CORES_PATH=$(dirname "$0")

###############################

EMU_TAG=$(basename "$(dirname "$0")" .pak)
ROM="$1"
mkdir -p "$BIOS_PATH/$EMU_TAG"
mkdir -p "$SAVES_PATH/$EMU_TAG"
mkdir -p "$CHEATS_PATH/$EMU_TAG"
HOME="$USERDATA_PATH"
cd "$HOME"

# --- CPU boost for N64 emulation ---
# Platform-specific paths and max frequencies sourced from NextUI.
# TG5040: Cortex-A53 quad-core, single cluster, max 2000 MHz
# TG5050: big.LITTLE — big Cortex-A55 (cpu4) max 2160 MHz, little (cpu0) max 1416 MHz
# MY355:  Cortex-A55, single policy, max 1992 MHz

CPU_SAVE="/tmp/m64_cpu_save"

save_cpu_state() {
    rm -f "$CPU_SAVE"
    for cpudir in /sys/devices/system/cpu/cpu[0-9]*/cpufreq; do
        [ -d "$cpudir" ] || continue
        cpu=$(echo "$cpudir" | grep -o 'cpu[0-9]*')
        gov=$(cat "$cpudir/scaling_governor" 2>/dev/null)
        if [ "$gov" = "userspace" ] && [ -f "$cpudir/scaling_setspeed" ]; then
            speed=$(cat "$cpudir/scaling_setspeed" 2>/dev/null)
            echo "$cpu $gov $speed" >> "$CPU_SAVE"
        else
            min=$(cat "$cpudir/scaling_min_freq" 2>/dev/null)
            max=$(cat "$cpudir/scaling_max_freq" 2>/dev/null)
            echo "$cpu $gov $min $max" >> "$CPU_SAVE"
        fi
    done
    # Also save per-policy state (my355 uses policy0)
    for poldir in /sys/devices/system/cpu/cpufreq/policy[0-9]*; do
        [ -d "$poldir" ] || continue
        pol=$(basename "$poldir")
        gov=$(cat "$poldir/scaling_governor" 2>/dev/null)
        if [ "$gov" = "userspace" ] && [ -f "$poldir/scaling_setspeed" ]; then
            speed=$(cat "$poldir/scaling_setspeed" 2>/dev/null)
            echo "$pol $gov $speed" >> "$CPU_SAVE"
        else
            min=$(cat "$poldir/scaling_min_freq" 2>/dev/null)
            max=$(cat "$poldir/scaling_max_freq" 2>/dev/null)
            echo "$pol $gov $min $max" >> "$CPU_SAVE"
        fi
    done
}

boost_cpu() {
    case "$PLATFORM" in
        tg5050)
            # Big core (cpu4): set to max 2160 MHz
            if [ -d /sys/devices/system/cpu/cpu4/cpufreq ]; then
                echo userspace > /sys/devices/system/cpu/cpu4/cpufreq/scaling_governor
                echo 2160000 > /sys/devices/system/cpu/cpu4/cpufreq/scaling_setspeed
            fi
            # Little cores (cpu0-1): set to max 1416 MHz
            if [ -d /sys/devices/system/cpu/cpu0/cpufreq ]; then
                echo userspace > /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
                echo 1416000 > /sys/devices/system/cpu/cpu0/cpufreq/scaling_setspeed
            fi
            # Enable extra cores for threaded renderer
            for c in 1 2 3 5; do
                [ -f /sys/devices/system/cpu/cpu$c/online ] && echo 1 > /sys/devices/system/cpu/cpu$c/online 2>/dev/null
            done
            # GPU performance mode
            GPU_GOV="/sys/devices/platform/soc@3000000/1800000.gpu/devfreq/1800000.gpu/governor"
            [ -f "$GPU_GOV" ] && echo performance > "$GPU_GOV"
            ;;
        my355)
            # Single policy, max 1992 MHz
            if [ -d /sys/devices/system/cpu/cpufreq/policy0 ]; then
                echo userspace > /sys/devices/system/cpu/cpufreq/policy0/scaling_governor
                echo 1992000 > /sys/devices/system/cpu/cpufreq/policy0/scaling_setspeed
            fi
            ;;
        *)
            # TG5040 and fallback: single cluster, max 2000 MHz
            if [ -f /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor ]; then
                echo userspace > /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
                echo 2000000 > /sys/devices/system/cpu/cpu0/cpufreq/scaling_setspeed
            fi
            ;;
    esac
}

restore_cpu() {
    [ -f "$CPU_SAVE" ] || return
    while IFS=' ' read -r id gov val1 val2; do
        case "$id" in
            cpu[0-9]*)
                base="/sys/devices/system/cpu/$id/cpufreq"
                ;;
            policy[0-9]*)
                base="/sys/devices/system/cpu/cpufreq/$id"
                ;;
            *) continue ;;
        esac
        [ -d "$base" ] || continue
        echo "$gov" > "$base/scaling_governor" 2>/dev/null
        if [ "$gov" = "userspace" ] && [ -n "$val1" ]; then
            echo "$val1" > "$base/scaling_setspeed" 2>/dev/null
        elif [ -n "$val1" ] && [ -n "$val2" ]; then
            echo "$val1" > "$base/scaling_min_freq" 2>/dev/null
            echo "$val2" > "$base/scaling_max_freq" 2>/dev/null
        fi
    done < "$CPU_SAVE"
    rm -f "$CPU_SAVE"
}

save_cpu_state
boost_cpu

minarch.elf "$CORES_PATH/${EMU_EXE}_libretro.so" "$ROM" &> "$LOGS_PATH/$EMU_TAG.txt"

restore_cpu
