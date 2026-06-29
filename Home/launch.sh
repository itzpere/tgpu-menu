#!/bin/bash
set -u

# ---- Interactive check ----
if [ ! -t 0 ]; then
    echo "ERROR: This script must be run interactively from a terminal." >&2
    exit 1
fi

# ---- Prevent Infinite Logger Loops ----
if [ "${LAUNCHER_LOGGING:-0}" -eq 1 ]; then
    LOGGING_INTERNAL=1
else
    LOGGING_INTERNAL=0
fi

# ---- Trap Ctrl+C ----
trap 'echo -e "\n\nExiting gracefully..."; exit 0' INT TERM

# ---- Color Palette ----
CLR_RESET="\033[0m"
CLR_TITLE="\033[1;36m"     # Bold Cyan
CLR_BORDER="\033[34m"     # Blue
CLR_PROFILE="\033[1;32m"    # Bold Green
CLR_DIR="\033[1;33m"        # Bold Yellow
CLR_ALERT="\033[1;31m"      # Bold Red
CLR_HIGHLIGHT="\033[1;35m"  # Bold Magenta

# ---- Path Configuration ----
ORIGINAL_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$ORIGINAL_ROOT"
cd "$ROOT_DIR" || exit 1

TITLE="─ GPU Test Launcher ─"
TMP_CMD_FILE="$ORIGINAL_ROOT/.launcher-cmd"
FAN_SPEED_TARGET="85"      # Default target speed percentage for automatic overrides

# Directory where your sequential terminal logs will save
SESSION_LOG_DIR="$ORIGINAL_ROOT/session_logs"

show_msg() {
    echo -e "${CLR_BORDER}──────────────────────────────────────────────────────────────${CLR_RESET}"
    echo -e "  ${CLR_TITLE}$TITLE${CLR_RESET}"
    echo -e "${CLR_BORDER}──────────────────────────────────────────────────────────────${CLR_RESET}"
    echo -e "$1"
    echo -e "${CLR_BORDER}──────────────────────────────────────────────────────────────${CLR_RESET}"
    echo -e "\n Press [Enter] to return..."
    read -r
}

confirm() {
    echo -e "\n$1"
    read -r -p " Are you sure? (y/N): " choice
    case "$choice" in [yY]) return 0 ;; *) return 1 ;; esac
}

gpu_summary() {
    echo -e "${CLR_HIGHLIGHT}[+] Active PCIe Layout Info:${CLR_RESET}"
    lspci -nnv 2>/dev/null | grep -Ei 'VGA compatible controller|3D controller|Display controller|NVIDIA' -A 2 || true
}

detect_gpu_profile() {
    local gpu_text
    gpu_text="$(lspci -nn 2>/dev/null | grep -Ei 'VGA compatible controller|3D controller|Display controller|NVIDIA' || true)"
    if echo "$gpu_text" | grep -qi "NVIDIA"; then
        case "$gpu_text" in
            *"RTX 40"*|*"RTX 30"*|*"Ada"*|*"Ampere"*|*"GA10"*|*"GB20"*) echo "NVMT - 3000-4090" ;;
            *"RTX 20"*|*"Turing"*|*"TU1"*|*"GTX 16"*|*"GeForce GTX 1660"*) echo "NVMT - 3000-4090" ;;
            *"GTX 10"*|*"Pascal"*|*"GP10"*) echo "nvmt_pascal" ;;
            *"GTX 9"*|*"GM20"*|*"Maxwell"*) echo "gtx980i" ;;
            *) echo "NVIDIA (Generic/Newer)" ;;
        esac
    else
        echo ""
    fi
}

apply_fan_override() {
    local speed="${1:-$FAN_SPEED_TARGET}"
    if [ -f "$ROOT_DIR/set_fan.sh" ]; then
        bash "$ROOT_DIR/set_fan.sh" "$speed" >/dev/null 2>&1 || true
    elif [ -f "$ORIGINAL_ROOT/set_fan.sh" ]; then
        bash "$ORIGINAL_ROOT/set_fan.sh" "$speed" >/dev/null 2>&1 || true
    elif [ -f "$ROOT_DIR/setfan" ]; then
        "$ROOT_DIR/setfan" "$speed" >/dev/null 2>&1 || true
    elif [ -f "$ORIGINAL_ROOT/setfan" ]; then
        "$ORIGINAL_ROOT/setfan" "$speed" >/dev/null 2>&1 || true
    fi
}

parse_vram_errors() {
    local log_file=""
    if [ -f "$ROOT_DIR/mats.log" ]; then log_file="$ROOT_DIR/mats.log";
    elif [ -f "$ROOT_DIR/mods.log" ]; then log_file="$ROOT_DIR/mods.log"; fi

    if [ -n "$log_file" ] && [ -f "$log_file" ]; then
        if grep -q "Read    Error Count:" "$log_file"; then
            local errors=$(grep -E "Error Count:[[:space:]]*[1-9]" "$log_file" || true)
            if [ -n "$errors" ]; then
                echo -e "\n${CLR_ALERT}⚠️  VRAM ERRORS DETECTED:${CLR_RESET}"
                grep -E "Error Count:" "$log_file"
                echo -e "\n${CLR_HIGHLIGHT}Failing Bits/Channels Summary:${CLR_RESET}"
                grep -A 10 "=== MEMORY ERRORS BY SUBPARTITION ===" "$log_file" | grep -v "0            0            0" || true
            fi
        fi
    fi
}

view_latest_logs() {
    local log_file="mods.log"
    if [ -f "$ROOT_DIR/mods.log" ]; then log_file="$ROOT_DIR/mods.log";
    elif [ -f "$ROOT_DIR/mats.log" ]; then log_file="$ROOT_DIR/mats.log"; fi

    parse_vram_errors

    if [ -f "$log_file" ]; then
        if confirm "${CLR_HIGHLIGHT}Would you like to open the full log output file?${CLR_RESET}"; then
            # Fully safe for BusyBox limited environments
            if command -v less >/dev/null 2>&1; then 
                less "$log_file"
            else 
                tail -n 120 "$log_file" | more
            fi
        fi
    fi
}

run_target() {
    local target_name="$1"
    shift
    if [ -z "$target_name" ]; then return 0; fi
    
    local final_bin=""
    if [ -f "$ROOT_DIR/$target_name" ]; then
        final_bin="$ROOT_DIR/$target_name"
    elif [ -f "$ORIGINAL_ROOT/$target_name" ]; then
        final_bin="$ORIGINAL_ROOT/$target_name"
    elif [[ "$target_name" == mods* ]] && [ -f "$ROOT_DIR/mods" ]; then
        final_bin="$ROOT_DIR/mods"
    elif [[ "$target_name" == mods* ]] && [ -f "$ORIGINAL_ROOT/mods" ]; then
        final_bin="$ORIGINAL_ROOT/mods"
    fi

    if [ -z "$final_bin" ] || [ ! -f "$final_bin" ]; then
        echo -e "${CLR_ALERT}ERROR: Binary variant '$target_name' could not be resolved in path.${CLR_RESET}"
        echo -e "\n Press [Enter] to return..."
        read -r
        return 1
    fi

    echo -e "${CLR_PROFILE}Ramping up graphics card cooling fan array to ${FAN_SPEED_TARGET}%...${CLR_RESET}"
    apply_fan_override "$FAN_SPEED_TARGET"

    if head -n1 "$final_bin" | grep -q "^#!"; then
        bash "$final_bin" "$@"
    else
        "$final_bin" "$@"
    fi
    
    echo -e "\n Done Execution."
    view_latest_logs
    echo -e "\n Press [Enter] to return to main menu..."
    read -r
}

edit_command() {
    local command_text="$1" edited_command prompt
    printf '%s\n' "$command_text" > "$TMP_CMD_FILE"
    if command -v nano >/dev/null 2>&1; then
        nano "$TMP_CMD_FILE"
    else
        read -r -p "Enter command: " edited_command
        printf '%s\n' "$edited_command" > "$TMP_CMD_FILE"
    fi
    edited_command="$(tr -d '\r' < "$TMP_CMD_FILE" | sed '/^[[:space:]]*$/d' | tail -n 1)"
    rm -f "$TMP_CMD_FILE"
    if [ -n "$edited_command" ]; then
        if confirm " Run command: $edited_command?"; then
            apply_fan_override "$FAN_SPEED_TARGET"
            bash -lc "cd \"$ROOT_DIR\" && $edited_command"
            view_latest_logs
            echo -e "\n Press [Enter] to return..."
            read -r
        fi
    fi
}

# ---- Sub‑menus ----
run_mats_menu() {
    PS3=$(echo -e "${CLR_HIGHLIGHT}Choose a MATS preset (1-5): ${CLR_RESET}")
    select opt in "Default MATS (-e 10)" "MATS 50 MB" "MATS fallback with -no_scan_out" "Edit raw MATS command" "Back"; do
        case $REPLY in
            1) run_target "mats" -e 10 ; break ;;
            2) run_target "mats" -e 50 ; break ;;
            3) run_target "mats" -e 50 -no_scan_out ; break ;;
            4) edit_command "./mats -e 10" ; break ;;
            5) return 0 ;;
            *) echo "Invalid choice. Try again." ;;
        esac
    done
}

run_mods_menu() {
    PS3=$(echo -e "${CLR_HIGHLIGHT}Choose a MODS preset (1-6): ${CLR_RESET}")
    select opt in "Standard Short Diagnostic (gputest.js -short)" "Quick Status Check (modsinit)" "Multi-Test Continuous Loop (Stress Testing)" "Advanced Quality Assurance Run (gputest.js -oqa)" "Edit raw MODS command" "Back"; do
        case $REPLY in
            1) run_target "mods" gputest.js -run_on_error -short ;;
            2) run_target "modsinit" ;;
            3) 
                read -r -p "How many test loop cycles to run? (e.g. 5): " loops
                loops=${loops:-1}
                apply_fan_override "$FAN_SPEED_TARGET"
                for ((i=1; i<=loops; i++)); do
                    echo -e "\n${CLR_TITLE}--- Starting Loop Iteration $i of $loops ---${CLR_RESET}"
                    if [ -f "$ROOT_DIR/mods" ]; then "$ROOT_DIR/mods" gputest.js -run_on_error -short;
                    else "$ORIGINAL_ROOT/mods" gputest.js -run_on_error -short; fi
                    [ $? -ne 0 ] && echo -e "${CLR_ALERT}Loop broke early due to structural failure at index $i${CLR_RESET}" && break
                done
                parse_vram_errors
                read -r -p "Press [Enter] to continue..."
                ;;
            4) run_target "mods" gputest.js -run_on_error -oqa ;;
            5) edit_command "./mods gputest.js -run_on_error -short" ;;
            6) return 0 ;;
            *) echo "Invalid choice. Try again." ;;
        esac
        break
    done
}

run_nvmt_menu() {
    PS3=$(echo -e "${CLR_HIGHLIGHT}Choose an NVMT option (1-4): ${CLR_RESET}")
    select opt in "NVMT 3000-4090 info run" "NVMT Pascal info run" "Edit raw NVMT command" "Back"; do
        case $REPLY in
            1) run_target "NVMT - 3000-4090/mt-out.sh" ; break ;;
            2) run_target "nvmt_pascal/info-nvmt.sh" ; break ;;
            3) edit_command "./nvmt p" ; break ;;
            4) return 0 ;;
            *) echo "Invalid choice. Try again." ;;
        esac
    done
}

run_profile_browser() {
    local profile_dirs=() dir_names=()
    local dir_path dir_name

    for dir_path in "$ORIGINAL_ROOT"/*/; do
        [ -d "$dir_path" ] || continue
        dir_path="${dir_path%/}"
        dir_name="$(basename "$dir_path")"

        case "$dir_name" in
            reports|modslogs|copy|s|.git|.vscode|__pycache__|session_logs) continue ;;
            *) if [[ "$dir_name" == *.log ]]; then continue; fi ;;
        esac

        profile_dirs+=("$dir_path")
        dir_names+=("$dir_name")
    done

    if [ "${#profile_dirs[@]}" -eq 0 ]; then
        show_msg "${CLR_ALERT}No version directories found in $ORIGINAL_ROOT${CLR_RESET}"
        return 0
    fi

    PS3=$(echo -e "${CLR_HIGHLIGHT}Select active testing folder (1-$(( ${#profile_dirs[@]} + 2 ))): ${CLR_RESET}")
    select opt in "${dir_names[@]}" "Reset to Default Root" "Back"; do
        if [ "$REPLY" -eq $(( ${#profile_dirs[@]} + 1 )) ]; then
            ROOT_DIR="$ORIGINAL_ROOT"
            cd "$ROOT_DIR"
            show_msg "${CLR_PROFILE}Working environment reset to default root.${CLR_RESET}"
            break
        elif [ "$REPLY" -eq $(( ${#profile_dirs[@]} + 2 )) ]; then
            return 0
        elif [ "$REPLY" -ge 1 ] && [ "$REPLY" -le "${#profile_dirs[@]}" ]; then
            ROOT_DIR="${profile_dirs[$((REPLY-1))]}"
            cd "$ROOT_DIR"
            show_msg "${CLR_PROFILE}Environment changed successfully!${CLR_RESET}\nActive Path: ${CLR_DIR}$ROOT_DIR${CLR_RESET}"
            break
        else
            echo "Invalid choice. Try again."
        fi
    done
}

clean_active_logs() {
    if confirm "${CLR_ALERT}Wipe out logs (.log, .eng, maps) in $(basename "$ROOT_DIR")?${CLR_RESET}"; then
        rm -f "$ROOT_DIR"/*.log "$ROOT_DIR"/*.eng "$ROOT_DIR"/set_fan.log
        echo -e "${CLR_PROFILE}Logs cleared clean.${CLR_RESET}"
        sleep 1
    fi
}

main_menu() {
    local detected_profile="$(detect_gpu_profile)"
    echo -e "${CLR_BORDER}──────────────────────────────────────────────────────────────${CLR_RESET}"
    echo -e "  ${CLR_TITLE}$TITLE${CLR_RESET}"
    echo -e "${CLR_BORDER}──────────────────────────────────────────────────────────────${CLR_RESET}"
    echo -e "  System Profile:   ${CLR_PROFILE}${detected_profile:-unknown}${CLR_RESET}"
    echo -e "  Active Directory: ${CLR_DIR}$(basename "$ROOT_DIR")${CLR_RESET}"
    echo -e "${CLR_BORDER}──────────────────────────────────────────────────────────────${CLR_RESET}"
    
    PS3=$(echo -e "${CLR_HIGHLIGHT}Enter your choice (1-10): ${CLR_RESET}")
    select opt in "Show GPU and PCI link info" "Run MATS presets" "Run MODS presets" "Browse & Switch GPU/version folders" "NVMT tools" "Custom command" "Clear directory test logs" "Exit System" "Reboot system" "Shutdown system"; do
        case $REPLY in
            1) gpu_summary; echo ""; read -r -p "Press [Enter]..." ;;
            2) run_mats_menu ; break ;;
            3) run_mods_menu ; break ;;
            4) run_profile_browser ; break ;;
            5) run_nvmt_menu ; break ;;
            6) edit_command "./mats -e 10" ; break ;;
            7) clean_active_logs ; break ;;
            8) return 1 ;;
            9) if confirm "Reboot system?"; then reboot; fi; break ;;
            10) if confirm "Shutdown system?"; then poweroff; fi; break ;;
            *) echo "Invalid choice. Try again." ;;
        esac
    done
    return 0
}

# ---- CORE EXECUTION WRAPPER ----
if [ "$LOGGING_INTERNAL" -eq 1 ]; then
    while main_menu; do :; done
else
    mkdir -p "$SESSION_LOG_DIR"
    
    NEXT_NUM=1
    for f in "$SESSION_LOG_DIR"/session_[0-9][0-9][0-9].log; do
        if [ -e "$f" ]; then
            filename=$(basename "$f")
            num=$(echo "$filename" | grep -o -E '[0-9]+' | sed 's/^0*//')
            if [ -n "$num" ] && [ "$num" -ge "$NEXT_NUM" ]; then
                NEXT_NUM=$((num + 1))
            fi
        fi
    done

    SESSION_PAD=$(printf "%03d" "$NEXT_NUM")
    TARGET_LOG_FILE="$SESSION_LOG_DIR/session_${SESSION_PAD}.log"

    echo -e "\033[1;32m[+] Starting Master Offline Session Log: $TARGET_LOG_FILE\033[0m"
    
    export LAUNCHER_LOGGING=1
    script -q -c "bash \"$0\"" "$TARGET_LOG_FILE"
fi

exit 0