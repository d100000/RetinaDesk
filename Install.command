#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
action="${1:-install}"
case "$action" in install|uninstall|update-live) ;; *) exit 64 ;; esac
fail() { echo "$*" >&2; exit 1; }
[[ "$EUID" != 0 ]] || fail "请使用需要运行 RetinaDesk 的普通用户账户打开此脚本。"

label=local.retinadesk.app
app="$HOME/Applications/RetinaDesk.app"
binary="$app/Contents/MacOS/RetinaDesk"
agent="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$UID"
job="$domain/$label"
user_temp="$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)"
exec 9>>"${user_temp%/}/$label.install.lock"
if [[ -x /usr/bin/lockf ]]; then
    /usr/bin/lockf -t 30 9
else
    # Sonoma ships Perl. Lock the same open file description held by this shell.
    /usr/bin/perl -MFcntl=:flock -e 'open(my $fd, ">&=9") or die $!; alarm 30; flock($fd, LOCK_EX) or die $!;'
fi || fail "无法取得安装锁，请稍后重试。"

read_key() { /usr/bin/plutil -extract "$2" raw "$1" 2>/dev/null; }
owns_app() {
    [[ ! -L "$1" && -d "$1" && "$(read_key "$1/Contents/Info.plist" CFBundleIdentifier)" == "$label" &&
       "$(read_key "$1/Contents/Info.plist" CFBundleExecutable)" == RetinaDesk ]]
}
owns_agent() {
    [[ ! -L "$1" && -f "$1" && "$(read_key "$1" Label)" == "$label" &&
       "$(read_key "$1" ProgramArguments.0)" == "$binary" ]]
}
if [[ -e "$app" || -L "$app" ]]; then
    owns_app "$app" || fail "目标位置已有其他项目，请检查 $app"
fi
if [[ -e "$agent" || -L "$agent" ]]; then
    owns_agent "$agent" || fail "登录项路径已有其他项目，请检查 $agent"
fi

/bin/launchctl print "$domain" >/dev/null 2>&1 || fail "请先登录 macOS 桌面，再运行此操作。"
loaded=false
if job_info="$(/bin/launchctl print "$job" 2>/dev/null)"; then
    owns_agent "$agent" || fail "系统中已有同名任务，请先检查 $job"
    loaded=true
fi
if [[ "$action" == update-live ]]; then
    [[ "$loaded" == true ]] && owns_app "$app" || fail "请先使用 Install.command 安装并启动 RetinaDesk。"
    /usr/bin/awk -v executable="$binary" -v plist="$agent" '
        /^\tstate = running$/ { running = 1 }
        $0 == "\tprogram = " executable { ownedProgram = 1 }
        $0 == "\tpath = " plist { ownedAgent = 1 }
        END { exit !(running && ownedProgram && ownedAgent) }
    ' <<< "$job_info" || fail "请通过当前用户的 RetinaDesk 登录项启动应用后再更新。"
    /usr/bin/codesign --verify --strict "$app"
fi
if [[ "$action" == uninstall && ! -e "$app" && ! -e "$agent" ]]; then
    echo "当前用户尚未安装 RetinaDesk。"
    exit 0
fi
if [[ "$loaded" == false && -n "$(/usr/bin/lsappinfo find "bundleid=$label" 2>/dev/null)" ]]; then
    fail "请从菜单栏退出正在手动运行的 RetinaDesk，然后重新打开本脚本。"
fi
if [[ "$action" != uninstall ]]; then
    os_version="$(/usr/bin/sw_vers -productVersion)"
    [[ "${os_version%%.*}" -ge 14 ]] || fail "RetinaDesk 需要 macOS 14 或更高版本。"
    if [[ -e "$PWD/RetinaDesk.app" || -L "$PWD/RetinaDesk.app" ]]; then
        source_app="$PWD/RetinaDesk.app"
    else
        source_app="$PWD/build/RetinaDesk.app"
        if [[ "$action" == update-live || ! -x "$source_app/Contents/MacOS/RetinaDesk" ]]; then
            [[ -x ./build.command ]] || fail "请从完整的 RetinaDesk 安装包打开 Install.command。"
            ./build.command
        fi
    fi
    owns_app "$source_app" && [[ -x "$source_app/Contents/MacOS/RetinaDesk" ]] ||
        fail "应用文件不完整或标识不符，请从完整的 RetinaDesk 安装包重试。"
    /usr/bin/codesign --verify --all-architectures --strict "$source_app"
fi

mkdir -p "$(dirname "$app")" "$(dirname "$agent")"
stage="$(mktemp -d "$(dirname "$app")/.retinadesk.XXXXXXXX")"
agent_stage=""
stopped=false
placed_app=false
placed_agent=false
started=false
finished=false
cleanup() {
    local result=$?
    trap - EXIT HUP INT TERM
    set +e
    if [[ "$finished" == false ]]; then
        local restored=true
        if [[ "$started" == true ]]; then /bin/launchctl bootout "$job" || restored=false; fi
        if [[ "$placed_agent" == true && -e "$agent" ]]; then mv "$agent" "$agent_stage/new.plist" || restored=false; fi
        if [[ "$placed_app" == true && -e "$app" ]]; then mv "$app" "$stage/new.app" || restored=false; fi
        if [[ -n "$agent_stage" && -f "$agent_stage/previous.plist" ]]; then mv "$agent_stage/previous.plist" "$agent" || restored=false; fi
        if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$app" || restored=false; fi
        if [[ "$stopped" == true ]]; then /bin/launchctl bootstrap "$domain" "$agent" || restored=false; fi
        if [[ "$restored" == false ]]; then
            echo "恢复旧版本时遇到错误，请检查 $stage 和 $agent_stage" >&2
            exit 1
        fi
    fi
    rm -rf "$stage"
    if [[ -n "$agent_stage" ]]; then rm -rf "$agent_stage"; fi
    exit "$result"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
if [[ "$action" != uninstall ]]; then
    /usr/bin/ditto "$source_app" "$stage/new.app"
    /usr/bin/codesign --verify --all-architectures --strict "$stage/new.app"
fi
if [[ "$action" == update-live ]]; then
    mv "$app" "$stage/previous.app"
    placed_app=true
    mv "$stage/new.app" "$app"
    finished=true
    echo "已更新应用文件，当前虚拟屏继续运行。新版菜单会在应用下次启动时生效。"
    exit 0
fi

agent_stage="$(mktemp -d "$(dirname "$agent")/.retinadesk.XXXXXXXX")"
if [[ "$action" == install ]]; then
    plist="$agent_stage/new.plist"
    /usr/bin/plutil -create xml1 "$plist"
    /usr/bin/plutil -insert Label -string "$label" "$plist"
    /usr/bin/plutil -insert ProgramArguments -array "$plist"
    /usr/bin/plutil -insert ProgramArguments.0 -string "$binary" "$plist"
    /usr/bin/plutil -insert RunAtLoad -bool true "$plist"
    /usr/bin/plutil -insert KeepAlive -dictionary "$plist"
    /usr/bin/plutil -insert KeepAlive.SuccessfulExit -bool false "$plist"
    /usr/bin/plutil -insert LimitLoadToSessionType -string Aqua "$plist"
    chmod 644 "$plist"
fi
if [[ "$loaded" == true ]]; then
    /bin/launchctl bootout "$job"
    stopped=true
fi
if [[ -e "$app" ]]; then mv "$app" "$stage/previous.app"; fi
if [[ -e "$agent" ]]; then mv "$agent" "$agent_stage/previous.plist"; fi
if [[ "$action" == install ]]; then
    mv "$stage/new.app" "$app"
    placed_app=true
    mv "$agent_stage/new.plist" "$agent"
    placed_agent=true
    /bin/launchctl bootstrap "$domain" "$agent"
    started=true
fi
finished=true
if [[ "$action" == install ]]; then
    printf 'RetinaDesk 已安装到 %s，并已设置为在登录桌面后启动。\n' "$app"
else
    echo "已移除当前用户的 RetinaDesk 应用和登录项。"
fi
