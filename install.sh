#!/usr/bin/env bash
# Install the addons in ./AddOns into a World of Warcraft installation.
#
#   ./install.sh          symlink each addon into the game (edits here show
#                         up in game after a /reload; `git pull` updates them)
#   ./install.sh --copy   copy the addons instead of symlinking them
#
# The script asks for the WoW folder: the one holding "World of Warcraft
# Launcher.exe" and the _retail_ / _classic_ / ... game folders. It can
# remember folders you enter; they are kept in .wow-paths (not committed),
# and you can pick or delete them from the menu on later runs.
#
# Only the addons in this repo are touched; every other addon is left alone.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
src="$repo/AddOns"
paths_file="$repo/.wow-paths"

mode=link
case ${1:-} in
    --copy) mode=copy ;;
    "") ;;
    -h|--help) sed -n '2,13s/^# \{0,1\}//p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--copy]" >&2; exit 1 ;;
esac

die() { echo "error: $*" >&2; exit 1; }

# ask PROMPT -> sets $REPLY; exits cleanly if input runs out.
ask() {
    read -r -p "$1" REPLY || { echo; die "no input, giving up"; }
}

load_paths() {
    saved=()
    [[ -f $paths_file ]] || return 0
    local line
    while IFS= read -r line || [[ -n $line ]]; do
        [[ -n $line ]] && saved+=("$line")
    done < "$paths_file"
}

write_paths() {
    if (( ${#saved[@]} )); then
        printf '%s\n' "${saved[@]}" > "$paths_file"
    else
        rm -f -- "$paths_file"
    fi
}

# The game folders (_retail_, _classic_, _forever_, ...) inside a WoW folder.
game_dirs() {
    local d
    for d in "$1"/_*_/; do
        [[ -d $d ]] && basename "$d"
    done
}

# Turn what the user typed into a WoW folder, or fail. Accepts the WoW
# folder itself, or a game folder / Interface / AddOns folder inside it.
normalize_root() {
    local p=${1/#\~/$HOME}
    p=${p%/}
    p=${p%/AddOns}
    p=${p%/Interface}
    [[ $(basename -- "$p") == _*_ ]] && p=$(dirname -- "$p")
    [[ -d $p ]] || { echo "  '$p' does not exist" >&2; return 1; }
    p=$(cd -- "$p" && pwd)
    if [[ -z $(game_dirs "$p") ]]; then
        echo "  '$p' has no game folders (_retail_, _classic_, ...) in it" >&2
        return 1
    fi
    printf '%s\n' "$p"
}

new_path() {
    local p
    while :; do
        ask 'WoW folder (the one with "World of Warcraft Launcher.exe"): '
        [[ -n $REPLY ]] || continue
        p=$(normalize_root "$REPLY") && break
    done
    local s
    for s in "${saved[@]}"; do
        if [[ $s == "$p" ]]; then root=$p; return; fi
    done
    ask "Save this folder for next time? [Y/n] "
    if [[ ! $REPLY =~ ^[Nn] ]]; then
        saved+=("$p")
        write_paths
        echo "  saved to $(basename -- "$paths_file")"
    fi
    root=$p
}

delete_path() {
    local n=${#saved[@]}
    ask "Delete which one? [1-$n] "
    if [[ $REPLY =~ ^[0-9]+$ ]] && (( REPLY >= 1 && REPLY <= n )); then
        echo "  deleted ${saved[REPLY-1]}"
        unset 'saved[REPLY-1]'
        saved=("${saved[@]}")
        write_paths
    else
        echo "  not a valid choice"
    fi
}

choose_root() {
    load_paths
    root=
    while [[ -z $root ]]; do
        local n=${#saved[@]}
        if (( n == 0 )); then
            new_path
            return
        fi
        echo "Saved WoW folders:"
        local i
        for i in "${!saved[@]}"; do
            local mark=""
            [[ -d ${saved[i]} ]] || mark="  (missing)"
            printf '  %d) %s%s\n' $((i + 1)) "${saved[i]}" "$mark"
        done
        ask "Choose [1-$n], n = new folder, d = delete a saved one, q = quit: "
        case $REPLY in
            [nN]) new_path ;;
            [dD]) delete_path ;;
            [qQ]) exit 0 ;;
            *)
                if [[ $REPLY =~ ^[0-9]+$ ]] && (( REPLY >= 1 && REPLY <= n )); then
                    root=$(normalize_root "${saved[REPLY-1]}") || root=
                else
                    echo "  not a valid choice"
                fi
                ;;
        esac
    done
}

choose_games() {
    local all=()
    mapfile -t all < <(game_dirs "$root")
    if (( ${#all[@]} == 1 )); then
        games=("${all[0]}")
        return
    fi
    echo "Game versions in $root:"
    local i
    for i in "${!all[@]}"; do
        printf '  %d) %s\n' $((i + 1)) "${all[i]}"
    done
    while :; do
        ask "Install into which? [1-${#all[@]}, a = all] "
        if [[ $REPLY =~ ^[aA]$ ]]; then
            games=("${all[@]}")
            return
        elif [[ $REPLY =~ ^[0-9]+$ ]] && (( REPLY >= 1 && REPLY <= ${#all[@]} )); then
            games=("${all[REPLY-1]}")
            return
        fi
        echo "  not a valid choice"
    done
}

install_into() {
    local dest="$1/Interface/AddOns" d name target
    mkdir -p -- "$dest"
    echo "$dest:"
    for d in "$src"/*/; do
        name=$(basename -- "$d")
        target="$dest/$name"
        # No trailing slash, so an old symlink is removed, not followed.
        rm -rf -- "$target"
        if [[ $mode == link ]]; then
            ln -s -- "$src/$name" "$target"
            echo "  linked  $name -> $src/$name"
        else
            cp -R -- "$src/$name" "$target"
            echo "  copied  $name"
        fi
    done
}

[[ -d $src ]] && compgen -G "$src/*/" > /dev/null || die "no addons in $src"

choose_root
choose_games
for g in "${games[@]}"; do
    install_into "$root/$g"
done
