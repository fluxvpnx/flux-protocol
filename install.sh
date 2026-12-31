#!/usr/bin/env bash
# flux
set -Eeuo pipefail
umask 077

base=https://raw.githubusercontent.com/fluxvpnx/flux-protocol/refs/heads/main
opt=/opt/flux-protocol
etc=/etc/flux-protocol
units=/etc/systemd/system
bin=/usr/local/bin
version='2.3.0'
if [[ "$version" == *FLUX_VERSION* || -z "$version" ]]; then version='2.3.0'; fi

# ── Terminal UI (matches the Flux menu visual language) ──────────────────────
UI_TTY=0
if [[ -t 1 ]]; then UI_TTY=1; fi
UI_COLOR=0
if (( UI_TTY )) && [[ -z "${NO_COLOR:-}" && "${TERM:-}" != "dumb" ]]; then UI_COLOR=1; fi
UI_UNI=0
if [[ "${TERM:-}" != "dumb" ]]; then
    _loc="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
    if [[ "$_loc" == *[Uu][Tt][Ff]-8* || "$_loc" == *[Uu][Tt][Ff]8* ]] || { (( UI_TTY )) && [[ -z "$_loc" ]]; }; then
        UI_UNI=1
    fi
fi
UI_W=60
_cols=''
if [[ -t 1 ]]; then
    _cols="$(stty size </dev/tty 2>/dev/null | awk '{print $2}' || true)"
fi
if [[ "$_cols" =~ ^[0-9]+$ ]] && (( _cols > 0 )); then
    UI_W=$_cols
elif [[ "${COLUMNS:-}" =~ ^[0-9]+$ ]] && (( COLUMNS > 0 )); then
    UI_W=$COLUMNS
fi
if (( UI_W > 60 )); then UI_W=60; fi
if (( UI_W < 36 )); then UI_W=36; fi
UI_MARGIN='  '
if (( UI_W < 48 )); then UI_MARGIN=' '; fi
UI_INNER=$(( UI_W - 2 - 2 * ${#UI_MARGIN} ))

if (( UI_COLOR )); then
    C_RST=$'\033[0m'; C_BRD=$'\033[90m'; C_TTL=$'\033[1;36m'; C_VAL=$'\033[1m'
    C_MUT=$'\033[90m'; C_OK=$'\033[32m'; C_WRN=$'\033[33m'; C_BAD=$'\033[31m'
else
    C_RST=''; C_BRD=''; C_TTL=''; C_VAL=''; C_MUT=''; C_OK=''; C_WRN=''; C_BAD=''
fi
if (( UI_UNI )); then
    B_TL='╭'; B_TR='╮'; B_BL='╰'; B_BR='╯'; B_ML='├'; B_MR='┤'; B_H='─'; B_V='│'
    I_OK='✓'; I_RUN='◌'; I_DOT='●'; I_BUL='·'; I_ARR='›'; I_WRN='!'; I_BAD='✗'
else
    B_TL='+'; B_TR='+'; B_BL='+'; B_BR='+'; B_ML='+'; B_MR='+'; B_H='-'; B_V='|'
    I_OK='+'; I_RUN='*'; I_DOT='*'; I_BUL='-'; I_ARR='>'; I_WRN='!'; I_BAD='x'
fi

ui_len() {
    LC_ALL=C awk -v s="$1" 'BEGIN{ gsub(/\033\[[0-9;]*m/, "", s); gsub(/[\200-\277]/, "", s); print length(s) }'
}
ui_rep() {
    local ch="$1" n="$2" out=''
    if (( n <= 0 )); then printf '%s' ''; return 0; fi
    LC_ALL=C awk -v ch="$ch" -v n="$n" 'BEGIN{ for (i=0; i<n; i++) printf "%s", ch }'
}
ui_rule() {
    local l="$1" r="$2" title="${3:-}" fd="${4:-1}"
    local span=$(( UI_W - 2 )) mlen=${#UI_MARGIN}
    if [[ -z "$title" ]]; then
        printf '%s%s%s%s%s\n' "$C_BRD" "$l" "$(ui_rep "$B_H" "$span")" "$r" "$C_RST" >&"$fd"
        return 0
    fi
    local tlen end_n
    tlen=$(ui_len "$title")
    end_n=$(( span - mlen - tlen - 2 ))
    if (( end_n < 1 )); then
        printf '%s%s%s%s%s\n' "$C_BRD" "$l" "$(ui_rep "$B_H" "$span")" "$r" "$C_RST" >&"$fd"
        return 0
    fi
    printf '%s%s%s%s %s%s%s %s%s%s%s\n' \
        "$C_BRD" "$l" "$(ui_rep "$B_H" "$mlen")" "$C_RST" \
        "$C_TTL" "$title" "$C_RST" \
        "$C_BRD" "$(ui_rep "$B_H" "$end_n")" "$r" "$C_RST" >&"$fd"
}
ui_row_split() {
    local left="$1" lc="$2" right="$3" rc="$4" fd="${5:-1}"
    local ll rl gap
    ll=$(ui_len "$left")
    rl=$(ui_len "$right")
    gap=$(( UI_INNER - ll - rl ))
    if (( gap < 1 )); then
        # Stack cleanly when too narrow
        ui_row "$left" "$lc" "$fd"
        if [[ -n "$right" ]]; then ui_row "$right" "$rc" "$fd"; fi
        return 0
    fi
    printf '%s%s%s%s%s%s%s%s%s%s%s%s%s%s\n' \
        "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
        "$lc" "$left" "$C_RST" "$(ui_rep ' ' "$gap")" \
        "$rc" "$right" "$C_RST" "$UI_MARGIN" "$C_BRD" "$B_V$C_RST" >&"$fd"
}
ui_row() {
    local text="$1" tc="${2:-}" fd="${3:-1}"
    local line ll pad
    if [[ -z "$text" ]]; then
        printf '%s%s%s%s%s%s%s%s\n' \
            "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" "$(ui_rep ' ' "$UI_INNER")" "$UI_MARGIN" "$C_BRD" "$B_V$C_RST" >&"$fd"
        return 0
    fi
    while IFS= read -r line; do
        ll=$(ui_len "$line")
        pad=$(( UI_INNER - ll ))
        if (( pad < 0 )); then pad=0; fi
        printf '%s%s%s%s%s%s%s%s%s%s%s\n' \
            "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
            "$tc" "$line" "$C_RST" "$(ui_rep ' ' "$pad")" \
            "$UI_MARGIN" "$C_BRD" "$B_V$C_RST" >&"$fd"
    done < <(LC_ALL=C awk -v s="$text" -v w="$UI_INNER" '
        function ulen(t,   c) { c=t; gsub(/[\200-\277]/, "", c); return length(c) }
        function flush_long(tok,   i, ch, acc, n) {
            acc=""; n=length(tok)
            for (i=1; i<=n; i++) {
                ch=substr(tok, i, 1)
                if (ch !~ /[\200-\277]/ && ulen(acc) >= w) { print acc; acc=ch }
                else { acc=acc ch }
            }
            return acc
        }
        BEGIN {
            n=split(s, words, /[[:space:]]+/)
            line=""
            for (i=1; i<=n; i++) {
                if (words[i] == "") continue
                if (ulen(words[i]) > w) {
                    if (line != "") { print line; line="" }
                    line=flush_long(words[i])
                } else if (line == "") {
                    line=words[i]
                } else if (ulen(line) + 1 + ulen(words[i]) <= w) {
                    line=line " " words[i]
                } else {
                    print line
                    line=words[i]
                }
            }
            if (line != "") print line
        }')
}
ui_field() {
    local label="$1" val="$2" vc="${3:-$C_VAL}" fd="${4:-1}"
    local lw=15
    if (( UI_INNER < 34 )); then lw=0; fi
    local ll
    ll=$(ui_len "$label")
    if (( lw == 0 || ll + 2 > lw )); then
        ui_row "$label" "$C_MUT" "$fd"
        ui_row "  $val" "$vc" "$fd"
        return 0
    fi
    local vw=$(( UI_INNER - lw )) first=1 part pl pad lpad
    lpad=$(( lw - ll ))
    while IFS= read -r part; do
        pl=$(ui_len "$part")
        pad=$(( vw - pl ))
        if (( pad < 0 )); then pad=0; fi
        if (( first )); then
            printf '%s%s%s%s%s%s%s%s%s%s%s%s%s%s\n' \
                "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
                "$C_MUT" "$label" "$C_RST" "$(ui_rep ' ' "$lpad")" \
                "$vc" "$part" "$C_RST" "$(ui_rep ' ' "$pad")" \
                "$UI_MARGIN" "$C_BRD$B_V$C_RST" >&"$fd"
            first=0
        else
            printf '%s%s%s%s%s%s%s%s%s%s%s\n' \
                "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
                "$(ui_rep ' ' "$lw")" \
                "$vc" "$part" "$C_RST" "$(ui_rep ' ' "$pad")" \
                "$UI_MARGIN" "$C_BRD$B_V$C_RST" >&"$fd"
        fi
    done < <(LC_ALL=C awk -v s="$val" -v w="$vw" '
        function ulen(t,   c) { c=t; gsub(/[\200-\277]/, "", c); return length(c) }
        BEGIN {
            if (ulen(s) <= w) { print s; exit }
            acc=""; n=length(s)
            for (i=1; i<=n; i++) {
                ch=substr(s, i, 1)
                if (ch !~ /[\200-\277]/ && ulen(acc) >= w) { print acc; acc=ch }
                else { acc=acc ch }
            }
            if (acc != "") print acc
        }')
}
ui_opt() {
    local num="$1" label="$2" tag="${3:-}" fd="${4:-1}"
    local left="[$num] $label"
    local ll tl gap
    ll=$(ui_len "$left")
    tl=$(ui_len "$tag")
    gap=$(( UI_INNER - ll - tl ))
    if [[ -n "$tag" ]] && (( gap >= 2 )); then
        printf '%s%s%s%s%s[%s]%s %s%s%s%s%s%s%s%s%s%s\n' \
            "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
            "$C_TTL" "$num" "$C_RST" "$C_VAL" "$label" "$C_RST" \
            "$(ui_rep ' ' "$gap")" "$C_OK" "$tag" "$C_RST" \
            "$UI_MARGIN" "$C_BRD" "$B_V$C_RST" >&"$fd"
    else
        local pad=$(( UI_INNER - ll ))
        if (( pad < 0 )); then pad=0; fi
        printf '%s%s%s%s%s[%s]%s %s%s%s%s%s%s%s\n' \
            "$C_BRD" "$B_V" "$C_RST" "$UI_MARGIN" \
            "$C_TTL" "$num" "$C_RST" "$C_VAL" "$label" "$C_RST" \
            "$(ui_rep ' ' "$pad")" "$UI_MARGIN" "$C_BRD" "$B_V$C_RST" >&"$fd"
    fi
}
ui_step_begin() {
    if (( UI_TTY )); then
        printf '\r\033[2K  %s%s%s  %s...' "$C_TTL" "$I_RUN" "$C_RST" "$1"
    fi
}
ui_step_ok() {
    local text="$1" detail="${2:-}"
    if (( UI_TTY )); then printf '\r\033[2K'; fi
    if [[ -n "$detail" ]]; then
        printf '  %s%s%s  %s %s%s%s\n' "$C_OK" "$I_OK" "$C_RST" "$text" "$C_MUT" "$detail" "$C_RST"
    else
        printf '  %s%s%s  %s\n' "$C_OK" "$I_OK" "$C_RST" "$text"
    fi
}
ui_step_sub() {
    local name="$1" size="$2" tag="$3"
    printf '       %s%s%s %-22s %s%-8s%s %s%s %s%s\n' \
        "$C_MUT" "$I_BUL" "$C_RST" "$name" "$C_MUT" "$size" "$C_RST" "$C_OK" "$I_OK" "$tag" "$C_RST"
}
ui_step_info() {
    if (( UI_TTY )); then printf '\r\033[2K'; fi
    printf '  %s%s%s  %s%s%s\n' "$C_MUT" "$I_BUL" "$C_RST" "$C_MUT" "$1" "$C_RST"
}
ui_step_warn() {
    if (( UI_TTY )); then printf '\r\033[2K'; fi
    printf '  %s%s%s  %s%s%s\n' "$C_WRN" "$I_WRN" "$C_RST" "$C_WRN" "$1" "$C_RST" >&2
}
ui_fmt_size() {
    local b="$1"
    LC_ALL=C awk -v b="$b" 'BEGIN{
        if (b >= 1048576) printf "%.1f MB", b/1048576
        else if (b >= 1024) printf "%.0f KB", b/1024
        else printf "%d B", b
    }'
}

# ── Language detection & interactive selector ────────────────────────────────
lang=pt
for file in "$etc/menu-language" /etc/ztun/menu-language; do
    if [[ -r $file ]]; then
        read -r lang < "$file" || :
        case "$lang" in pt|en|es) break ;; *) lang=pt ;; esac
    fi
done
msg() { case "$lang" in en) printf '%s' "$2" ;; es) printf '%s' "$3" ;; *) printf '%s' "$1" ;; esac; }
fail() {
    if (( UI_TTY )); then printf '\r\033[2K' >&2; fi
    printf '  %s%s%s  %s\n' "$C_BAD" "$I_BAD" "$C_RST" "$(msg "$@")" >&2
    exit 1
}

if [[ -n ${FLUX_LANGUAGE:-} ]]; then
    case "$FLUX_LANGUAGE" in pt|en|es) lang=$FLUX_LANGUAGE ;; *) printf 'FLUX_LANGUAGE=pt | en | es\n' >&2; exit 1 ;; esac
elif { exec 3<>/dev/tty; } 2>/dev/null; then
    printf '\n' >&3
    ui_rule "$B_TL" "$B_TR" "" 3
    ui_row_split "PROTOCOLO FLUX" "$C_TTL" "v$version" "$C_MUT" 3
    ui_row "Binary $I_BUL Xhttp $I_BUL Dnstt" "$C_MUT" 3
    ui_rule "$B_ML" "$B_MR" "Idioma / Language" 3
    _t_pt=''; _t_en=''; _t_es=''
    case "$lang" in pt) _t_pt="$I_DOT atual" ;; en) _t_en="$I_DOT current" ;; es) _t_es="$I_DOT actual" ;; esac
    ui_opt 1 "Português" "$_t_pt" 3
    ui_opt 2 "English"   "$_t_en" 3
    ui_opt 3 "Español"   "$_t_es" 3
    ui_rule "$B_BL" "$B_BR" "" 3
    printf '\n' >&3
    while true; do
        printf '  %s [%s] %s%s%s ' \
            "$(msg 'Escolha (Enter: manter)' 'Choose (Enter: keep)' 'Elija (Enter: conservar)')" \
            "$lang" "$C_TTL" "$I_ARR" "$C_RST" >&3
        read -r choice <&3 || break
        case "$choice" in 1|pt) lang=pt ;; 2|en) lang=en ;; 3|es) lang=es ;; '') ;; *) continue ;; esac
        break
    done
    exec 3>&-
fi

# ── Environment validation ───────────────────────────────────────────────────
(( EUID == 0 )) || fail 'Execute como root.' 'Run as root.' 'Ejecute como root.'
[[ $(uname -s) == Linux ]] || fail 'Requer Linux.' 'Linux required.' 'Se requiere Linux.'
case "$(uname -m)" in
    x86_64|amd64) arch=x86_64 ;;
    arm64|aarch64) arch=arm64 ;;
    *) fail 'Arquitetura incompatível.' 'Unsupported architecture.' 'Arquitectura incompatible.' ;;
esac
for tool in curl sha256sum systemctl openssl tar install flock awk; do
    command -v "$tool" >/dev/null || fail "Instale $tool." "Install $tool." "Instale $tool."
done
[[ -d /run/systemd/system ]] || fail 'Requer systemd ativo.' 'Running systemd required.' 'Se requiere systemd activo.'
exec 9>/run/flux-protocol-install.lock
flock -n 9 || fail 'Instalação em andamento.' 'Installation in progress.' 'Instalación en curso.'

# ── Installation header card ─────────────────────────────────────────────────
printf '\n'
ui_rule "$B_TL" "$B_TR" "$(msg 'Instalação' 'Installation' 'Instalación')"
ui_field "$(msg 'Pacote' 'Package' 'Paquete')" "Protocolo Flux v$version" "$C_TTL"
ui_field "$(msg 'Sistema' 'System' 'Sistema')" "Linux $I_BUL $arch" "$C_VAL"
ui_field "$(msg 'Destino' 'Target' 'Destino')" "$opt" "$C_MUT"
ui_rule "$B_BL" "$B_BR"
printf '\n'

ui_step_ok "$(msg 'Dependências e systemd verificados' 'Dependencies and systemd verified' 'Dependencias y systemd verificados')"

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
fetch() { curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 --connect-timeout 15 --max-time 180 "$base/$1?v=$digest" -o "$work/$1"; }

# The release build pins the exact six binary entries in their original order.
digest='f6d7d29900d1044a0a5e2843499db52665ce04224f0dfa5e631c996108aeffe0'
ui_step_begin "$(msg 'Verificando manifesto SHA-256' 'Verifying SHA-256 manifest' 'Verificando manifiesto SHA-256')"
fetch SHA256SUMS.txt
[[ $(head -n 6 "$work/SHA256SUMS.txt" | sha256sum | cut -d' ' -f1) == "$digest" ]] ||
    fail 'Versões divergentes. Tente novamente.' 'Version mismatch. Please retry.' 'Versiones diferentes. Inténtelo de nuevo.'
ui_step_ok "$(msg 'Baixando e validando binários' 'Downloading and verifying binaries' 'Descargando y validando binarios')" "($arch)"

for name in flux-protocol flux-dnstt menu; do
    file="$name-$arch"
    ui_step_begin "$(msg "Baixando $file" "Downloading $file" "Descargando $file")"
    fetch "$file"
    expected=$(head -n 6 "$work/SHA256SUMS.txt" | awk -v f="$file" '$2 == f {print $1}')
    [[ $expected =~ ^[0-9a-f]{64}$ && $expected == "$(sha256sum "$work/$file" | cut -d' ' -f1)" ]] ||
        fail "SHA-256 incorreto para $file." "SHA-256 mismatch for $file." "SHA-256 incorrecto para $file."
    fbytes=$(wc -c < "$work/$file")
    if (( UI_TTY )); then printf '\r\033[2K'; fi
    ui_step_sub "$file" "$(ui_fmt_size "$fbytes")" "SHA-256"
done

# ── Backup & legacy detection ────────────────────────────────────────────────
declare -A active enabled
for svc in ztun flux-protocol flux-dnstt; do
    active[$svc]=0; enabled[$svc]=0
    if systemctl is-active --quiet "$svc.service"; then active[$svc]=1; fi
    if systemctl is-enabled --quiet "$svc.service" 2>/dev/null; then enabled[$svc]=1; fi
done
paths=("$opt" "$etc" "$units/flux-protocol.service" "$units/flux-protocol.service.d"
       "$units/flux-dnstt.service" "$units/flux-dnstt.service.d" "$bin/flux")
if [[ -e $bin/flux && ! -L $bin/flux ]]; then
    fail "$bin/flux já existe e não é um link." "$bin/flux already exists and is not a symlink." "$bin/flux ya existe y no es un enlace."
fi
old=()
for path in /opt/ztun /etc/ztun "$units/ztun.service" "$units/ztun.service.d"; do
    if [[ -e $path || -L $path ]]; then old+=("$path"); fi
done
if [[ -L $bin/ztun-menu ]]; then old+=("$bin/ztun-menu"); fi
if (( ${#old[@]} )); then
    ui_step_info "$(msg 'Migrando instalação anterior (Ztun)' 'Migrating previous installation (Ztun)' 'Migrando instalación anterior (Ztun)')"
fi

ui_step_begin "$(msg 'Criando cópia de segurança' 'Creating backup' 'Creando copia de seguridad')"
backup=$(mktemp -d /var/backups/flux-protocol.XXXXXXXX 2>/dev/null || mktemp -d /var/flux-protocol.XXXXXXXX)
existing=()
for path in "${paths[@]}" "${old[@]}"; do
    if [[ -e $path || -L $path ]]; then existing+=("${path#/}"); fi
done
printf '%s\n' "${existing[@]}" > "$backup/files"
tar -C / -cpf "$backup/previous.tar" -T "$backup/files"
declare -p active enabled > "$backup/services"
ui_step_ok "$(msg 'Cópia de segurança criada' 'Backup created' 'Copia de seguridad creada')" "($backup)"

changed=()
rollback() {
    local rc=$? svc path
    trap - ERR INT TERM
    set +e
    ui_step_warn "$(msg 'Erro detectado — restaurando instalação anterior...' 'Error detected — restoring previous installation...' 'Error detectado — restaurando instalación anterior...')"
    for svc in "${changed[@]}"; do systemctl stop "$svc.service"; done
    for svc in flux-protocol flux-dnstt; do
        if (( ! enabled[$svc] )); then systemctl disable "$svc.service" 2>/dev/null; fi
    done
    for path in "${paths[@]}"; do
        if [[ -e $path || -L $path ]]; then mv -T -- "$path" "$backup/failed-${path//\//_}"; fi
        if grep -Fxq "${path#/}" "$backup/files"; then tar -C / -xpf "$backup/previous.tar" "${path#/}"; fi
    done
    systemctl daemon-reload
    for svc in ztun flux-protocol flux-dnstt; do
        if (( enabled[$svc] )); then systemctl --quiet enable "$svc.service"; fi
        if (( active[$svc] )); then systemctl start "$svc.service"; fi
    done
    exit "$((rc == 0 ? 1 : rc))"
}
trap rollback ERR INT TERM

ui_step_begin "$(msg 'Preparando certificados e configurações' 'Preparing certificates and configuration' 'Preparando certificados y configuraciones')"
install -d -m 0755 "$opt" "$bin" "$units/flux-protocol.service.d"
install -d -m 0700 "$etc"
copy_first() {
    local dest=$1 mode=$2 source
    shift 2
    [[ ! -e $dest ]] || return 0
    for source in "$@"; do
        if [[ -f $source ]]; then install -m "$mode" "$source" "$dest"; return 0; fi
    done
}
if (( ${#old[@]} )); then
    copy_first "$etc/ports.json" 600 /opt/ztun/ztun-ports.json /etc/ztun/ztun-ports.json /etc/ztun/ports.json /opt/ztun/ports.json
    for file in cert.pem key.pem; do copy_first "$etc/$file" 600 "/etc/ztun/$file" "/opt/ztun/$file"; done
    for file in "$units/ztun.service.d/"*.conf; do
        [[ -f $file && ${file##*/} != 20-workers.conf ]] || continue
        dest="$units/flux-protocol.service.d/${file##*/}"
        if [[ ! -e $dest ]]; then
            install -m 0600 "$file" "$dest"
        fi
    done
    if [[ -f $units/ztun.service ]]; then
        args=$(sed -nE 's%^ExecStart=/opt/ztun/(ztun|xhttp)[[:space:]]+(.+)%\2%p' "$units/ztun.service")
        if [[ -n $args && ! -e $units/flux-protocol.service.d/10-options.conf ]]; then
            printf '[Service]\nExecStart=\nExecStart=%s/flux-protocol %s\n' "$opt" "$args" > "$units/flux-protocol.service.d/10-options.conf"
        fi
    fi
    for file in "$units/flux-protocol.service.d/"*.conf; do
        [[ -f $file && ! -L $file ]] || continue
        sed -E -e 's#/opt/ztun/(ztun|xhttp)([[:space:]]|$)#/opt/flux-protocol/flux-protocol\2#g' \
            -e 's#/(opt|etc)/ztun/(ztun-)?ports\.json#/etc/flux-protocol/ports.json#g' \
            -e 's#/(opt|etc)/ztun/(cert|key)\.pem#/etc/flux-protocol/\2.pem#g' \
            -e 's#/run/ztun/ztun\.sock#/run/flux-protocol/core.sock#g' "$file" > "$work/override"
        if ! cmp -s "$file" "$work/override"; then cat "$work/override" > "$file"; fi
        if grep -Eq '/(opt|etc|run)/ztun/' "$file"; then
            ui_step_warn "$(msg "Revise os caminhos ztun em $file." "Review ztun paths in $file." "Revise las rutas de ztun en $file.")"
            false
        fi
    done
fi
if [[ -f /etc/flux-dnstt/config.env && ! -e $etc/dnstt.env ]]; then
    copy_first "$etc/dnstt.env" 600 /etc/flux-dnstt/config.env
    copy_first "$opt/dnstt-server.key" 600 /opt/flux-dnstt/server.key
    copy_first "$opt/dnstt-server.pub" 644 /opt/flux-dnstt/server.pub
    if [[ -f $units/flux-dnstt.service.d/10-protecao.conf ]] && grep -q 'ProtectSystem=strict' "$units/flux-dnstt.service.d/10-protecao.conf"; then
        rm -f "$units/flux-dnstt.service.d/10-protecao.conf"
    fi
fi
if [[ ! -e $etc/cert.pem && ! -e $etc/key.pem ]]; then
    openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 825 -subj /CN=flux-protocol \
        -keyout "$etc/key.pem" -out "$etc/cert.pem" 2>"$work/openssl.log" || { cat "$work/openssl.log" >&2; false; }
fi
openssl x509 -in "$etc/cert.pem" -pubkey -noout > "$work/cert.pub"
openssl pkey -in "$etc/key.pem" -passin pass: -pubout > "$work/key.pub"
cmp "$work/cert.pub" "$work/key.pub"
chmod 600 "$etc/key.pem"
printf '%s\n' "$lang" > "$etc/menu-language"
ui_step_ok "$(msg 'Certificados TLS e idioma configurados' 'TLS certificates and language configured' 'Certificados TLS e idioma configurados')"

ui_step_begin "$(msg 'Instalando binários e serviços systemd' 'Installing binaries and systemd units' 'Instalando binarios y unidades systemd')"
for name in flux-protocol flux-dnstt menu; do
    install -m 0755 "$work/$name-$arch" "$opt/.$name.new"
    mv -fT "$opt/.$name.new" "$opt/$name"
done
FLUX_LANGUAGE_FILE="$etc/menu-language" "$opt/menu" install-units
ln -sfnT "$opt/menu" "$bin/flux"
if [[ -w /proc/sys/net/ipv4/tcp_fastopen ]]; then
    printf '3\n' > /proc/sys/net/ipv4/tcp_fastopen 2>/dev/null || :
fi
if [[ -d /etc/sysctl.d ]]; then
    printf 'net.ipv4.tcp_fastopen = 3\n' > /etc/sysctl.d/99-flux-tfo.conf 2>/dev/null || :
fi
if (( active[ztun] )); then systemctl stop ztun.service; fi
if (( enabled[ztun] )); then systemctl --quiet disable ztun.service; systemctl --quiet enable flux-protocol.service; fi
if (( ${#old[@]} )); then
    for path in "${old[@]}"; do
        paths+=("$path")
        mv -T -- "$path" "$backup/legacy-${path//\//_}"
    done
    systemctl daemon-reload
fi
ui_step_ok "$(msg 'Binários e unidades systemd instalados' 'Binaries and systemd units installed' 'Binarios y unidades systemd instalados')"

restarted=()
if (( active[ztun] || active[flux-protocol] )); then
    changed+=(flux-protocol)
    systemctl restart flux-protocol.service
    restarted+=(flux-protocol)
fi
if (( active[flux-dnstt] )); then
    changed+=(flux-dnstt)
    systemctl restart flux-dnstt.service
    restarted+=(flux-dnstt)
fi
if (( ${#restarted[@]} )); then
    ui_step_ok "$(msg 'Serviços ativos atualizados' 'Active services restarted' 'Servicios activos reiniciados')" "(${restarted[*]})"
else
    ui_step_info "$(msg 'Nenhum serviço iniciado automaticamente' 'No service started automatically' 'Ningún servicio iniciado automáticamente')"
fi

trap - ERR INT TERM

# ── Completion summary card ──────────────────────────────────────────────────
printf '\n'
ui_rule "$B_TL" "$B_TR"
ui_row_split "PROTOCOLO FLUX" "$C_TTL" "$I_DOT $(msg 'Instalado' 'Installed' 'Instalado')" "$C_OK"
ui_rule "$B_ML" "$B_MR"
ui_field "$(msg 'Versão' 'Version' 'Versión')" "v$version ($arch)" "$C_VAL"
ui_field "$(msg 'Comando' 'Command' 'Comando')" "flux" "$C_TTL"
ui_field "$(msg 'Binários' 'Binaries' 'Binarios')" "$opt" "$C_MUT"
ui_field "$(msg 'Configuração' 'Config' 'Configuración')" "$etc" "$C_MUT"
ui_field "$(msg 'Backup' 'Backup' 'Respaldo')" "$backup" "$C_MUT"
ui_rule "$B_ML" "$B_MR" "$(msg 'Próximo passo' 'Next step' 'Siguiente paso')"
ui_row "$(msg 'Execute flux para abrir o menu e gerenciar suas portas.' 'Run flux to open the menu and manage your ports.' 'Ejecute flux para abrir el menú y administrar sus puertos.')" "$C_VAL"
ui_rule "$B_BL" "$B_BR"
printf '\n'
