#!/usr/bin/env bash

set -uo pipefail

PROGRAM_NAME=blankweave
SYSTEM_ROOT=${BLANKWEAVE_SYSTEM_ROOT:-}
USER_HOME=${BLANKWEAVE_USER_HOME:-$HOME}
STATE_HOME=${XDG_STATE_HOME:-$USER_HOME/.local/state}
CONFIG_HOME=${XDG_CONFIG_HOME:-$USER_HOME/.config}
REPORT=false
SCAN_MODE=prompt
PASSED=0
WARNED=0
FAILED=0
SKIPPED=0
BOOT_HELPER=${BLANKWEAVE_DOCTOR_BOOT_HELPER:-/usr/lib/blankweave/doctor-boot}
SUDO_COMMAND=${BLANKWEAVE_DOCTOR_SUDO:-sudo}

usage() {
    cat <<'EOF'
Usage: blankweave doctor [--full|--normal] [--report]

Run read-only health checks. Interactive use offers a full scan by default;
only its protected boot-file checks use sudo. Non-interactive use defaults to
a normal scan and never elevates.

  --full   Request sudo and inspect protected boot files
  --normal Never elevate; inaccessible boot-file checks are skipped
  --report Add sanitized system and package versions
EOF
}

# Keep status prefixes stable for CLI and Settings consumers.
remedy() {
    case "$1" in
        firewall) printf 'review listening services and configure a firewall suited to Docker, hotspot and VPN use (ArchWiki: Simple stateful firewall)' ;;
        repository) printf 'inspect the managed checkout and restore missing trusted release files' ;;
        'repository state') printf 'inspect and save local checkout changes before updating' ;;
        'tty1 automatic login'|'tty1 sign-in'|'sign-in policy'|'default keyring'|'root encryption') printf 'review Settings > Accounts > Sign-in; run blankweave update --reapply' ;;
        'Hyprland configuration'|'saved monitor rules') printf 'inspect Hyprland overrides and Settings > Displays' ;;
        'Hyprland runtime'|'UWSM session') printf 'restart the graphical session when ready' ;;
        'Hyprland deprecations') printf 'run hyprctl deprecated-config for migration guidance' ;;
        'temporary installer sudo rule') printf 'sudo rm -f /etc/sudoers.d/blankweave-install' ;;
        'notification daemon') printf 'systemctl --user mask dunst.service, then sign in again' ;;
        'power key policy') printf 'inspect systemd/logind.conf drop-ins; run blankweave update --reapply' ;;
        'privileged boot scan') printf 'run blankweave doctor --full and inspect the boot-helper installation' ;;
        'UEFI boot order'|'bootloader recovery') printf 'inspect firmware boot entries and the Limine menu' ;;
        *) printf 'run blankweave update --reapply' ;;
    esac
}

# Validator messages may contain arbitrary identifiers, not just recognizable
# paths or addresses. Omit raw details entirely in shareable reports.
validator_detail() {
    if [[ $REPORT == true ]]; then
        printf '      validator details omitted for privacy; run blankweave doctor --normal locally\n'
    else
        printf '%s\n' "$1" | head -n 4 | LC_ALL=C tr -d '\000-\010\013-\037\177' | cut -c1-300 | sed 's/^/      /'
    fi
}

emit() {
    local level="$1"
    local label="$2"
    local detail=${3:-}

    if [[ -n "$detail" ]]; then
        printf '%-4s  %-24s %s\n' "$level" "$label" "$detail"
    else
        printf '%-4s  %s\n' "$level" "$label"
    fi
}

pass() {
    PASSED=$((PASSED + 1))
    emit PASS "$1" "${2:-}"
}

warn() {
    WARNED=$((WARNED + 1))
    emit WARN "$1" "${2:-}; remedy: $(remedy "$1")"
}

fail() {
    FAILED=$((FAILED + 1))
    emit FAIL "$1" "${2:-}; remedy: $(remedy "$1")"
}

skip() {
    SKIPPED=$((SKIPPED + 1))
    emit SKIP "$1" "${2:-}"
}

root_path() {
    printf '%s%s\n' "$SYSTEM_ROOT" "$1"
}

boot_files_inspectable() {
    local boot

    [[ ${BLANKWEAVE_TEST_BOOT_ACCESSIBLE:-true} == true ]] || return 1
    boot=$(root_path /boot)
    [[ ! -e $boot || -x $boot ]]
}

trim_space() {
    local value=$1

    value=${value#"${value%%[![:space:]]*}"}
    value=${value%"${value##*[![:space:]]}"}
    printf '%s\n' "$value"
}

short_revision() {
    local repository="$1"
    git -C "$repository" rev-parse --short=12 HEAD 2>/dev/null || printf 'unknown\n'
}

check_repository() {
    local repository="$1"
    local installed_file=$STATE_HOME/blankweave/installed-revision
    local repository_revision installed_revision

    if [[ ! -d "$repository/.git" || ! -f "$repository/install.sh" || ! -x "$repository/bin/blankweave" ]]; then
        fail repository 'managed checkout is incomplete'
        return
    fi

    repository_revision=$(short_revision "$repository")
    pass repository "$repository_revision"

    if [[ -n "$(git -C "$repository" status --porcelain 2>/dev/null)" ]]; then
        warn 'repository state' 'managed checkout has local changes'
    else
        pass 'repository state' 'clean'
    fi

    if [[ ! -r "$installed_file" ]]; then
        warn 'installed revision' 'not recorded; run blankweave update --reapply'
        return
    fi

    IFS= read -r installed_revision < "$installed_file"
    if [[ "$installed_revision" == "$(git -C "$repository" rev-parse HEAD 2>/dev/null)" ]]; then
        pass 'installed revision' "${installed_revision:0:12}"
    else
        warn 'installed revision' "differs from checkout ($repository_revision)"
    fi
}

check_commands() {
    local executable
    local required_value=${BLANKWEAVE_DOCTOR_COMMANDS:-Hyprland uwsm qs hyprlock hypridle awww-daemon ghostty cliphist wl-copy jq playerctl}
    local -a required=()
    local -a missing=()

    read -r -a required <<< "$required_value"
    for executable in "${required[@]}"; do
        command -v "$executable" > /dev/null 2>&1 || missing+=("$executable")
    done

    if (( ${#missing[@]} == 0 )); then
        pass 'runtime commands' 'core desktop commands are available'
    else
        fail 'runtime commands' "missing: ${missing[*]}"
    fi
}

check_user_configuration() {
    local file validation
    local -a required=(
        "$CONFIG_HOME/hypr/hyprland.lua"
        "$CONFIG_HOME/hypr/env.lua"
        "$CONFIG_HOME/hypr/monitors.lua"
        "$CONFIG_HOME/hypr/hypridle.conf"
        "$CONFIG_HOME/hypr/hyprlock.conf"
        "$USER_HOME/.zprofile"
    )
    local -a missing=()

    for file in "${required[@]}"; do
        [[ -r "$file" ]] || missing+=("${file#"$USER_HOME/"}")
    done

    if (( ${#missing[@]} == 0 )); then
        pass 'user configuration' 'managed entry points are readable'
    else
        fail 'user configuration' "missing: ${missing[*]}"
    fi

    if command -v hyprland > /dev/null 2>&1 && [[ -r "$CONFIG_HOME/hypr/hyprland.lua" ]]; then
        if validation=$(hyprland --verify-config --config "$CONFIG_HOME/hypr/hyprland.lua" 2>&1); then
            pass 'Hyprland configuration' 'valid'
        else
            fail 'Hyprland configuration' 'validation failed'
            validator_detail "$validation"
        fi
    else
        skip 'Hyprland configuration' 'validator or configuration unavailable'
    fi

    # The entry point deliberately pcall-loads this optional file so broken
    # saved layouts cannot prevent login. Check its syntax without executing it.
    local saved_monitors=$CONFIG_HOME/blankweave/monitors.lua
    if [[ ! -e $saved_monitors && ! -L $saved_monitors ]]; then
        skip 'saved monitor rules' 'no saved layout'
    elif [[ ! -r $saved_monitors ]]; then
        warn 'saved monitor rules' 'monitors.lua is unreadable; inspect the saved layout before applying display changes'
    elif ! command -v luac > /dev/null 2>&1; then
        skip 'saved monitor rules' 'Lua syntax checker unavailable'
    elif validation=$(luac -p "$saved_monitors" 2>&1); then
        pass 'saved monitor rules' 'Lua syntax valid'
    else
        warn 'saved monitor rules' 'monitors.lua has invalid Lua syntax; startup may ignore this layout. Inspect monitors.lua and monitors.json before reapplying the saved layout in Settings'
        validator_detail "$validation"
    fi
}

check_hyprland_runtime() {
    local running installed version_output notices count notice

    if [[ -z ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] || ! command -v hyprctl > /dev/null 2>&1 \
        || ! command -v jq > /dev/null 2>&1; then
        skip 'Hyprland runtime' 'graphical session or IPC tools unavailable'
        return
    fi
    if ! version_output=$(timeout 5 hyprctl version -j 2>&1) \
        || ! running=$(jq -er '.version | select(type == "string") | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))' <<< "$version_output" 2>&1); then
        skip 'Hyprland runtime' 'running compositor version unavailable'
        validator_detail "${running:-$version_output}"
        return
    fi
    installed=$(timeout 5 hyprland --version 2>/dev/null | sed -nE 's/^Hyprland ([0-9]+\.[0-9]+\.[0-9]+)( .*)?$/\1/p' | head -n 1)
    if [[ -z $installed ]]; then
        pass 'Hyprland runtime' "running $running; installed version unavailable"
    elif [[ $running == "$installed" ]]; then
        pass 'Hyprland runtime' "running and installed $running"
    else
        warn 'Hyprland runtime' "running $running; installed $installed. Restart the graphical session when ready to use the installed version"
    fi

    # Probe the command, not just a version number: older compositors do not
    # expose this channel and development builds may backport it.
    if ! notices=$(timeout 5 hyprctl deprecated-config -j 2>/dev/null); then
        skip 'Hyprland deprecations' 'command unavailable in this session'
    elif ! count=$(jq -er 'select(type == "array") | select(all(.[]; type == "string")) | length' <<< "$notices" 2>&1); then
        skip 'Hyprland deprecations' 'command returned an unsupported response'
        validator_detail "$count"
    elif (( count == 0 )); then
        pass 'Hyprland deprecations' 'none reported'
    else
        warn 'Hyprland deprecations' "$count deprecated options; run hyprctl deprecated-config for migration guidance"
        # Plugin notices can contain arbitrary user data. Keep the shareable
        # report limited to the count; bound and flatten normal terminal output.
        if [[ $REPORT == false ]]; then
            while IFS= read -r notice; do
                emit INFO 'deprecated option' "$notice"
            done < <(jq -r '.[:10][] | gsub("[\u0000-\u001f\u007f]"; " ") | .[:500]' <<< "$notices")
        fi
    fi
}

check_logind_power_key() {
    local config value
    local -a args=()
    [[ -z "$SYSTEM_ROOT" ]] || args+=("--root=$SYSTEM_ROOT")
    if ! config=$(systemd-analyze "${args[@]}" cat-config systemd/logind.conf 2>/dev/null); then
        warn 'power key policy' 'could not read logind configuration'
        return
    fi
    # cat-config applies drop-in precedence; the last assignment in [Login]
    # wins. Do not print arbitrary config values in privacy-safe reports.
    value=$(awk '
        BEGIN { section=""; value="poweroff" }
        /^[[:space:]]*[#;]/ { next }
        /^[[:space:]]*\[/ { section=$0; gsub(/[[:space:]]/, "", section); next }
        section == "[Login]" && /^[[:space:]]*HandlePowerKey[[:space:]]*=/ {
            sub(/^[^=]*=[[:space:]]*/, ""); sub(/[[:space:]]*$/, ""); value=$0
        }
        END { print value }
    ' <<< "$config")
    if [[ "$value" == ignore ]]; then
        pass 'power key policy' 'short press is handled by the power menu'
    else
        warn 'power key policy' 'logind short press is not configured to ignore; it may bypass confirmation'
    fi
}

signin_policy() {
    local policy_file
    policy_file=$(root_path /etc/blankweave/signin.conf)
    # Older installations used automatic sign-in before saving a policy.
    if [[ ! -e $policy_file ]]; then printf 'yes\n'; else cat "$policy_file"; fi
}

check_console_session() {
    local autologin cursor_issue legacy_pam policy

    autologin=$(root_path /etc/systemd/system/getty@tty1.service.d/autologin.conf)
    cursor_issue=$(root_path /etc/issue.d/blankweave-cursor.issue)
    legacy_pam=$(root_path /etc/pam.d/blankweave-lock)

    policy=$(signin_policy)
    if [[ $policy == no ]]; then
        if [[ -e $autologin || -L $autologin ]]; then
            fail 'tty1 sign-in' 'password policy conflicts with the getty override'
        else
            pass 'tty1 sign-in' 'account password required'
        fi
    elif [[ $policy != yes ]]; then
        fail 'sign-in policy' 'saved policy is invalid'
    elif [[ -r "$autologin" ]] && grep -Fq -- '--autologin' "$autologin"; then
        pass 'tty1 automatic login' 'configured'
        # shellcheck source=scripts/root-encryption.sh
        source "$(dirname "${BASH_SOURCE[0]}")/root-encryption.sh"
        if ! root_is_encrypted; then
            warn 'root encryption' 'automatic sign-in is active but root encryption could not be confirmed; select password sign-in in Settings'
        fi
    else
        fail 'tty1 automatic login' 'getty override is missing or invalid'
    fi

    if [[ -r "$cursor_issue" ]]; then
        pass 'recovery console' 'tty cursor restoration is installed'
    else
        warn 'recovery console' 'cursor restoration snippet is missing'
    fi

    if [[ -e "$legacy_pam" || -L "$legacy_pam" ]]; then
        fail 'Hyprlock PAM' 'obsolete blankweave-lock service remains'
    else
        pass 'Hyprlock PAM' 'uses the packaged service'
    fi
}

check_keyring() {
    if [[ $(signin_policy) == no ]]; then
        pass 'default keyring' 'password sign-in selected; passwordless collection is not required'
        return
    fi
    local default_file=$USER_HOME/.local/share/keyrings/default
    local default_name=
    local keyring_file

    if [[ -r "$default_file" ]]; then
        IFS= read -r default_name < "$default_file"
    fi

    if [[ -z "$default_name" ]]; then
        fail 'default keyring' 'selection is missing'
        return
    fi

    if [[ ! "$default_name" =~ ^[A-Za-z0-9_.-]+$ ]]; then
        fail 'default keyring' 'selection contains an invalid collection name'
        return
    fi

    keyring_file=$USER_HOME/.local/share/keyrings/$default_name.keyring
    if [[ -r "$keyring_file" ]] && grep -Fxq '[keyring]' < <(head -n 1 "$keyring_file"); then
        pass 'default keyring' 'passwordless collection is selected'
    else
        fail 'default keyring' 'selected collection is absent or encrypted'
    fi
}

check_plymouth() {
    local dropin hooks

    dropin=$(root_path /etc/systemd/system/plymouth-quit.service.d/blankweave.conf)
    hooks=$(root_path /etc/mkinitcpio.conf)

    if [[ -r "$dropin" ]] && grep -Fq 'quit --retain-splash' "$dropin"; then
        pass 'Plymouth handoff' 'retain-splash override is installed'
    else
        fail 'Plymouth handoff' 'systemd override is missing or invalid'
    fi

    if [[ -r "$hooks" ]]; then
        if grep -E '^[[:space:]]*HOOKS=.*[([:space:]]plymouth[)[:space:]]' "$hooks" > /dev/null; then
            pass 'initramfs Plymouth' 'hook is configured'
        else
            fail 'initramfs Plymouth' 'hook is absent from mkinitcpio.conf'
        fi
        if grep -E '^[[:space:]]*HOOKS=.*[([:space:]]microcode[)[:space:]]' "$hooks" > /dev/null; then
            pass 'initramfs microcode' 'early loading is configured'
        else
            fail 'initramfs microcode' 'hook is absent from mkinitcpio.conf'
        fi
    else
        skip 'initramfs Plymouth' 'mkinitcpio.conf is not readable'
        skip 'initramfs microcode' 'mkinitcpio.conf is not readable'
    fi
}

check_kernel_command_line() {
    local entries entry options
    local entries_checked=0
    local entries_invalid=0

    entries=$(root_path /boot/loader/entries)

    if ! boot_files_inspectable; then
        skip 'kernel command line' '/boot is not accessible to the current user'
    elif [[ -d "$entries" ]]; then
        while IFS= read -r -d '' entry; do
            options=$(grep -E '^[[:space:]]*options[[:space:]]' "$entry" || true)
            [[ -n "$options" ]] || continue
            entries_checked=$((entries_checked + 1))
            if [[ " $options " != *' quiet '* || " $options " != *' splash '* ]]; then
                entries_invalid=$((entries_invalid + 1))
            fi
        done < <(find "$entries" -maxdepth 1 -type f -name '*.conf' -print0 2>/dev/null)

        if (( entries_checked == 0 )); then
            skip 'kernel command line' 'no readable Linux loader entries'
        elif (( entries_invalid == 0 )); then
            pass 'kernel command line' "$entries_checked Linux entries are quiet"
        else
            fail 'kernel command line' "$entries_invalid of $entries_checked Linux entries lack quiet splash"
        fi
    else
        skip 'kernel command line' 'systemd-boot entries are not readable'
    fi
}

consume_check_output() {
    local output=$1 line level seen=false

    while IFS= read -r line; do
        level=${line%% *}
        case "$level" in
            PASS) PASSED=$((PASSED + 1)) ;;
            WARN) WARNED=$((WARNED + 1)) ;;
            FAIL) FAILED=$((FAILED + 1)) ;;
            SKIP) SKIPPED=$((SKIPPED + 1)) ;;
            *)
                [[ $line != '      '* ]] || printf '%s\n' "$line"
                continue ;;
        esac
        seen=true
        printf '%s\n' "$line"
    done <<< "$output"

    [[ $seen == true ]]
}

run_privileged_boot_checks() {
    local output status
    local -a sudo_args=() boot_args=(--boot-only)

    if [[ ! -x $BOOT_HELPER ]]; then
        fail 'privileged boot scan' 'helper is not installed; run blankweave update --reapply'
        check_install_sudoers
        check_kernel_command_line
        check_bootloader
        return
    fi
    if [[ ! -t 0 ]]; then
        sudo_args+=(--non-interactive)
    fi

    [[ $REPORT != true ]] || boot_args+=(--report)
    output=$("$SUDO_COMMAND" "${sudo_args[@]}" "$BOOT_HELPER" "${boot_args[@]}")
    status=$?
    if [[ -n $output ]] && consume_check_output "$output"; then
        return
    fi

    if (( status == 0 )); then
        fail 'privileged boot scan' 'helper returned no check results'
    else
        fail 'privileged boot scan' 'could not inspect protected boot files'
    fi
    check_kernel_command_line
    check_bootloader
}

choose_scan_mode() {
    local answer

    [[ $SCAN_MODE == prompt ]] || return
    if boot_files_inspectable; then
        SCAN_MODE=full
        return
    fi
    if [[ ! -t 0 || ! -t 1 ]]; then
        SCAN_MODE=normal
        return
    fi

    while true; do
        printf 'Run a full scan of protected boot files with sudo? [Y/n] ' >&2
        if ! IFS= read -r answer; then
            SCAN_MODE=normal
            return
        fi
        case ${answer,,} in
            ''|y|yes)
                SCAN_MODE=full
                return
                ;;
            n|no)
                SCAN_MODE=normal
                return
                ;;
            *) printf 'Please answer yes or no.\n' >&2 ;;
        esac
    done
}

run_boot_checks() {
    if boot_files_inspectable || [[ $SCAN_MODE == normal ]]; then
        check_install_sudoers
        check_kernel_command_line
        check_bootloader
    else
        run_privileged_boot_checks
    fi
}

check_bootloader() {
    local executable config entries entry kernel cmdline initrd output order first line prefix label id lower
    local linux_entries=0 recovery_entries=0 source_entries=0 handoff_drift=0 available
    local limine_path_valid=true boot_accessible=true
    local -a limine_ids=() initrds=()

    executable=$(root_path /boot/EFI/blankweave/limine-x64.efi)
    config=$(root_path /boot/EFI/blankweave/limine.conf)
    entries=$(root_path /boot/loader/entries)

    if ! boot_files_inspectable; then
        boot_accessible=false
        skip 'Limine EFI executable' '/boot requires privileged inspection'
        skip 'Limine Linux entries' '/boot requires privileged inspection'
        skip 'Limine BLS handoff' '/boot requires privileged inspection'
    else
        if [[ -r $executable ]]; then
            pass 'Limine EFI executable' 'installed on the EFI System Partition'
        else
            fail 'Limine EFI executable' 'managed loader is missing'
        fi
        if [[ -r $config ]]; then
            linux_entries=$(grep -Ec '^[[:space:]]+protocol:[[:space:]]+linux[[:space:]]*$' "$config" || true)
            if (( linux_entries > 0 )) \
                && grep -Eq '^[[:space:]]+path:[[:space:]]+boot\(\):/' "$config" \
                && grep -Eq '^[[:space:]]+module_path:[[:space:]]+boot\(\):/' "$config" \
                && grep -Eq '^[[:space:]]+cmdline:[[:space:]]+[^[:space:]]' "$config"; then
                pass 'Limine Linux entries' "$linux_entries direct boot entries are configured"
            else
                fail 'Limine Linux entries' 'config lacks a complete direct Linux entry'
            fi
        else
            fail 'Limine Linux entries' 'limine.conf is missing'
        fi

        if [[ -r $config && -d $entries ]]; then
            while IFS= read -r -d '' entry; do
                mapfile -t initrds < <(sed -n -E \
                    's/^[[:space:]]*initrd[[:space:]]+//p' "$entry")
                kernel=$(sed -n -E 's/^[[:space:]]*linux[[:space:]]+//p' "$entry" | head -n 1)
                cmdline=$(sed -n -E 's/^[[:space:]]*options[[:space:]]+//p' "$entry" | head -n 1)
                [[ -n $kernel && -n $cmdline && ${#initrds[@]} -gt 0 ]] || continue
                available=true
                [[ -f "$(root_path "/boot$kernel")" ]] || available=false
                for initrd in "${initrds[@]}"; do
                    [[ -f "$(root_path "/boot$initrd")" ]] || available=false
                done
                [[ $available == true ]] || continue

                source_entries=$((source_entries + 1))
                grep -Fqx -- "    path: boot():$kernel" "$config" \
                    || handoff_drift=$((handoff_drift + 1))
                grep -Fqx -- "    cmdline: $cmdline" "$config" \
                    || handoff_drift=$((handoff_drift + 1))
                for initrd in "${initrds[@]}"; do
                    grep -Fqx -- "    module_path: boot():$initrd" "$config" \
                        || handoff_drift=$((handoff_drift + 1))
                done
            done < <(find "$entries" -maxdepth 1 -type f -name '*.conf' -print0 2>/dev/null)

            if (( source_entries == 0 )); then
                fail 'Limine BLS handoff' 'no complete source Linux entries are available'
            elif (( handoff_drift == 0 )); then
                pass 'Limine BLS handoff' "$source_entries source entries match exactly"
            else
                fail 'Limine BLS handoff' "$handoff_drift generated fields differ from the BLS source"
            fi
        else
            fail 'Limine BLS handoff' 'source or generated boot entries are unreadable'
        fi
    fi

    if ! command -v efibootmgr > /dev/null 2>&1; then
        fail 'UEFI boot order' 'efibootmgr is unavailable'
        return
    fi
    if ! output=$(efibootmgr -v 2>&1); then
        fail 'UEFI boot order' 'firmware entries are unreadable'
        validator_detail "$output"
        return
    fi
    order=$(sed -n 's/^BootOrder:[[:space:]]*//p' <<< "$output" | head -n 1)
    first=${order%%,*}

    while IFS= read -r line; do
        [[ $line =~ ^Boot([0-9A-Fa-f]{4})(\*)?[[:space:]] ]] || continue
        id=${BASH_REMATCH[1]^^}
        prefix=${line%%$'\t'*}
        label=${prefix#Boot????}
        label=${label#\*}
        label=$(trim_space "$label")
        case "$label" in
            'Blankweave Boot Manager')
                limine_ids+=("$id")
                lower=${line,,}
                [[ $lower == *'\efi\blankweave\limine-x64.efi'* ]] \
                    || limine_path_valid=false
                ;;
            'Linux Boot Manager')
                if [[ ",${order^^}," == *",$id,"* ]]; then
                    recovery_entries=$((recovery_entries + 1))
                fi
                ;;
        esac
    done <<< "$output"

    if (( ${#limine_ids[@]} == 1 )) && [[ ${limine_ids[0]} == "${first^^}" ]] \
        && [[ $limine_path_valid == true ]]; then
        if [[ $REPORT == true ]]; then
            pass 'UEFI boot order' 'Blankweave Limine is first'
        else
            pass 'UEFI boot order' "Blankweave Limine is first (Boot${limine_ids[0]})"
        fi
    elif (( ${#limine_ids[@]} == 1 )); then
        fail 'UEFI boot order' 'Blankweave Limine is not first or points to the wrong loader'
    else
        fail 'UEFI boot order' "expected one Blankweave Limine entry, found ${#limine_ids[@]}"
    fi

    if (( recovery_entries == 1 )) && [[ $boot_accessible != true ]]; then
        skip 'bootloader recovery' 'firmware entry exists; /boot requires privileged inspection'
    elif (( recovery_entries == 1 )) && [[ -r $config ]] \
        && grep -Fq '    entry: Linux Boot Manager' "$config"; then
        pass 'bootloader recovery' 'systemd-boot remains available from Limine and firmware'
    elif (( recovery_entries == 1 )); then
        warn 'bootloader recovery' 'systemd-boot remains in firmware but is absent from the Limine menu'
    else
        warn 'bootloader recovery' 'a unique Linux Boot Manager recovery entry was not found'
    fi
}

check_cpu_microcode() {
    local repository=$1 package

    # shellcheck source=scripts/hardware-capabilities.sh
    source "$repository/scripts/hardware-capabilities.sh"
    hardware_capabilities_detect
    if hardware_capability_has cpu-intel; then
        package=intel-ucode
    elif hardware_capability_has cpu-amd; then
        package=amd-ucode
    else
        skip 'CPU microcode package' 'CPU vendor is not Intel or AMD'
        return
    fi

    if ! command -v pacman > /dev/null 2>&1; then
        skip 'CPU microcode package' 'pacman is unavailable'
    elif pacman -Q "$package" > /dev/null 2>&1; then
        pass 'CPU microcode package' "$package is installed"
    else
        fail 'CPU microcode package' "$package is not installed"
    fi
}

check_intel_gpu_monitoring() {
    local repository=$1 intel_gpu_top getcap_command capabilities

    # shellcheck source=scripts/hardware-capabilities.sh
    source "$repository/scripts/hardware-capabilities.sh"
    hardware_capabilities_detect
    if ! hardware_capability_has gpu-intel; then
        skip 'Intel GPU telemetry' 'no Intel GPU detected'
        return
    fi

    intel_gpu_top=${BLANKWEAVE_INTEL_GPU_TOP:-}
    if [[ -z $intel_gpu_top ]]; then
        intel_gpu_top=$(command -v intel_gpu_top 2>/dev/null || true)
    fi
    if [[ -z $intel_gpu_top || ! -x $intel_gpu_top ]]; then
        warn 'Intel GPU telemetry' 'intel_gpu_top is unavailable'
        return
    fi

    getcap_command=${BLANKWEAVE_GETCAP:-getcap}
    if ! command -v "$getcap_command" > /dev/null 2>&1; then
        warn 'Intel GPU telemetry' 'getcap is unavailable; CAP_PERFMON could not be verified'
        return
    fi

    capabilities=$("$getcap_command" "$intel_gpu_top" 2>/dev/null || true)
    if [[ $capabilities =~ cap_perfmon[=+][a-z]*e[a-z]* ]]; then
        pass 'Intel GPU telemetry' 'CAP_PERFMON is configured'
    else
        warn 'Intel GPU telemetry' 'CAP_PERFMON is missing; run blankweave update --reapply'
    fi
}

check_services() {
    local repository=$1 unit validation
    local -a system_units=(NetworkManager.service paccache.timer)

    # shellcheck source=scripts/hardware-capabilities.sh
    source "$repository/scripts/hardware-capabilities.sh"
    hardware_capabilities_detect
    if hardware_capability_has bluetooth; then
        system_units+=(bluetooth.service)
    fi

    if ! command -v systemctl > /dev/null 2>&1; then
        skip services 'systemctl is unavailable'
        return
    fi

    for unit in "${system_units[@]}"; do
        if validation=$(systemctl is-enabled "$unit" 2>&1); then
            pass "$unit" 'enabled'
        else
            warn "$unit" 'not enabled'
            validator_detail "$validation"
        fi
    done

    if validation=$(systemctl --user is-active wayland-session@hyprland.desktop.target 2>&1); then
        pass 'UWSM session' 'active'
    elif [[ "${XDG_SESSION_TYPE:-}" == wayland ]]; then
        warn 'UWSM session' 'Wayland is active but the UWSM target is not'
        validator_detail "$validation"
    else
        skip 'UWSM session' 'not currently in the graphical session'
    fi
}

# The shell shows notifications itself. A daemon the session bus can start on
# demand claims the name first, and then the shell's panel and Do Not Disturb
# do nothing for that login. Read-only: the unit's state, never the bus.
check_notification_daemon() {
    local state

    if ! command -v systemctl > /dev/null 2>&1; then
        skip 'notification daemon' 'systemctl is unavailable'
        return
    fi
    state=$(systemctl --user is-enabled dunst.service 2> /dev/null || true)
    case "$state" in
        ''|masked|masked-runtime|not-found) pass 'notification daemon' 'shown by the shell' ;;
        *) warn 'notification daemon' 'Dunst can still be started in place of the shell' ;;
    esac
}

print_report() {
    local repository="$1"
    local os_release kernel session desktop package version os_file capabilities
    local -a packages=(hyprland hyprlock uwsm quickshell plymouth limine efibootmgr)

    os_file=$(root_path /etc/os-release)
    os_release=unknown
    if [[ -r "$os_file" ]]; then
        os_release=$(sed -n 's/^PRETTY_NAME=//p' "$os_file" | head -n 1)
        os_release=${os_release#\"}
        os_release=${os_release%\"}
    fi
    kernel=$(uname -r 2>/dev/null || printf 'unknown')
    session=${XDG_SESSION_TYPE:-unknown}
    desktop=${XDG_CURRENT_DESKTOP:-unknown}
    # shellcheck source=scripts/hardware-capabilities.sh
    source "$repository/scripts/hardware-capabilities.sh"
    hardware_capabilities_detect
    capabilities=$(hardware_capabilities_list)
    if hardware_capability_has cpu-intel; then
        packages+=(intel-ucode)
    elif hardware_capability_has cpu-amd; then
        packages+=(amd-ucode)
    fi

    printf '\nSanitized report\n'
    printf '  blankweave: %s (%s)\n' "$(head -n 1 "$repository/VERSION" 2>/dev/null || printf unknown)" "$(short_revision "$repository")"
    printf '  operating system: %s\n' "$os_release"
    printf '  kernel: %s\n' "$kernel"
    printf '  session: %s / %s\n' "$session" "$desktop"
    printf '  capabilities: %s\n' "${capabilities:-none}"
    printf '  packages:\n'
    for package in "${packages[@]}"; do
        version=not-installed
        if command -v pacman > /dev/null 2>&1; then
            version=$(pacman -Q "$package" 2>/dev/null | awk '{print $2}' || printf 'not-installed')
        fi
        printf '    %s: %s\n' "$package" "$version"
    done
    printf '  privacy: usernames, hostnames, network addresses, disk identifiers, and serial numbers omitted\n'
}

check_install_sudoers() {
    if [[ -e $(root_path /etc/sudoers.d/blankweave-install) || -L $(root_path /etc/sudoers.d/blankweave-install) ]]; then
        fail 'temporary installer sudo rule' 'remove with: sudo rm -f /etc/sudoers.d/blankweave-install'
    else
        pass 'temporary installer sudo rule' 'absent'
    fi
}

check_firewall() {
    local ports rules
    command -v ss >/dev/null 2>&1 || { skip 'firewall' 'ss unavailable'; return; }
    # An active firewall manager is sufficient. Never elevate to inspect rules.
    if systemctl is-active --quiet firewalld.service || systemctl is-active --quiet ufw.service || systemctl is-active --quiet nftables.service; then
        pass 'firewall' 'firewall service active'
        return
    fi
    # Unknown rules are not evidence that no firewall exists.
    if command -v nft >/dev/null 2>&1; then
        if ! rules=$(nft list ruleset 2>/dev/null); then
            skip 'firewall' 'rules inaccessible; firewall state unknown'
            return
        fi
        if [[ $rules == *'hook input'* || $rules == *'hook ingress'* ]]; then
            pass 'firewall' 'input rules present'
            return
        fi
    else
        skip 'firewall' 'rules tool unavailable; firewall state unknown'
        return
    fi
    ports=$(ss -H -lntu 2>/dev/null | python3 "$(dirname -- "${BASH_SOURCE[0]}")/doctor-firewall.py")
    if [[ -n $ports ]]; then
        warn 'firewall' "no input firewall detected; listening ports: $ports"
    else
        pass 'firewall' 'no non-loopback listeners detected'
    fi
}

main() {
    local repository

    if [[ ${1:-} == --boot-only ]]; then
        shift
        if [[ ${1:-} == --report ]]; then REPORT=true; shift; fi
        (( $# == 0 )) || return 2
        if (( EUID != 0 )) && [[ ${BLANKWEAVE_TEST_ALLOW_BOOT_HELPER:-false} != true ]]; then
            printf '%s doctor: privileged boot helper must run as root\n' "$PROGRAM_NAME" >&2
            return 2
        fi
        check_install_sudoers
        check_kernel_command_line
        check_bootloader
        (( FAILED == 0 ))
        return
    fi

    repository=${1:-}
    [[ -n "$repository" ]] || {
        printf '%s doctor: repository path is required\n' "$PROGRAM_NAME" >&2
        return 2
    }
    shift

    while (( $# > 0 )); do
        case "$1" in
            --report) REPORT=true ;;
            --full)
                [[ $SCAN_MODE != normal ]] || {
                    printf '%s doctor: --full and --normal cannot be combined\n' "$PROGRAM_NAME" >&2
                    return 2
                }
                SCAN_MODE=full
                ;;
            --normal)
                [[ $SCAN_MODE != full ]] || {
                    printf '%s doctor: --full and --normal cannot be combined\n' "$PROGRAM_NAME" >&2
                    return 2
                }
                SCAN_MODE=normal
                ;;
            --help|-h)
                usage
                return 0
                ;;
            *)
                usage >&2
                return 2
                ;;
        esac
        shift
    done

    choose_scan_mode

    printf 'Blankweave doctor\n\n'
    check_repository "$repository"
    check_commands
    check_user_configuration
    check_hyprland_runtime
    check_console_session
    check_logind_power_key
    check_keyring
    check_plymouth
    run_boot_checks
    check_cpu_microcode "$repository"
    check_intel_gpu_monitoring "$repository"
    check_services "$repository"
    check_notification_daemon
    check_firewall

    printf '\nSummary: %d passed, %d warnings, %d failures, %d skipped\n' \
        "$PASSED" "$WARNED" "$FAILED" "$SKIPPED"

    if [[ "$REPORT" == true ]]; then
        print_report "$repository"
    fi

    (( FAILED == 0 ))
}

main "$@"
