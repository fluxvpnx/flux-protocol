#!/usr/bin/env bash
# Protocolo Flux / Flux Protocol
set -Eeuo pipefail
umask 077

base=https://raw.githubusercontent.com/fluxvpnx/flux-protocol/refs/heads/main
opt=/opt/flux-protocol
etc=/etc/flux-protocol
units=/etc/systemd/system
bin=/usr/local/bin
lang=pt
for file in "$etc/menu-language" /etc/ztun/menu-language /etc/flux-dnstt/menu-language; do
    if [[ -r $file ]]; then
        read -r lang < "$file" || :
        case "$lang" in pt|en|es) break ;; *) lang=pt ;; esac
    fi
done
msg() { case "$lang" in en) echo "$2" ;; es) echo "$3" ;; *) echo "$1" ;; esac; }
fail() { msg "$@" >&2; exit 1; }
if [[ -n ${FLUX_LANGUAGE:-} ]]; then
    case "$FLUX_LANGUAGE" in pt|en|es) lang=$FLUX_LANGUAGE ;; *) echo 'FLUX_LANGUAGE=pt | en | es' >&2; exit 1 ;; esac
elif { exec 3<>/dev/tty; } 2>/dev/null; then
    echo 'Protocolo Flux / Flux Protocol' >&3
    echo '[1] Português   [2] English   [3] Español' >&3
    while true; do
        printf ' [%s] › ' "$lang" >&3
        read -r choice <&3 || break
        case "$choice" in 1|pt) lang=pt ;; 2|en) lang=en ;; 3|es) lang=es ;; '') ;; *) continue ;; esac
        break
    done
    exec 3>&-
fi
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

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
fetch() { curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 --connect-timeout 15 --max-time 180 "$base/$1?v=$digest" -o "$work/$1"; }
msg "Protocolo Flux · baixando e verificando $arch" "Flux Protocol · downloading and verifying $arch" "Protocolo Flux · descargando y verificando $arch"
# The release build pins the exact six binary entries in their original order.
digest='92451daa4f1e95ac4b335ed53ad0eaa5b41e48eb0a34ea2628a808ee5ba67ca4'
fetch SHA256SUMS.txt
[[ $(head -n 6 "$work/SHA256SUMS.txt" | sha256sum | cut -d' ' -f1) == "$digest" ]] ||
    fail 'Versões divergentes. Tente novamente.' 'Version mismatch. Please retry.' 'Versiones diferentes. Inténtelo de nuevo.'
for name in flux-protocol flux-dnstt menu; do
    file="$name-$arch"
    fetch "$file"
    expected=$(head -n 6 "$work/SHA256SUMS.txt" | awk -v f="$file" '$2 == f {print $1}')
    [[ $expected =~ ^[0-9a-f]{64}$ && $expected == "$(sha256sum "$work/$file" | cut -d' ' -f1)" ]] ||
        fail "SHA-256 incorreto para $file." "SHA-256 mismatch for $file." "SHA-256 incorrecto para $file."
done

# Save all paths we change. Leave the legacy trees intact for recovery.
declare -A active enabled
for svc in ztun flux-protocol flux-dnstt; do
    active[$svc]=0; enabled[$svc]=0
    if systemctl is-active --quiet "$svc.service"; then active[$svc]=1; fi
    if systemctl is-enabled --quiet "$svc.service" 2>/dev/null; then enabled[$svc]=1; fi
done
paths=("$opt" "$etc" "$units/flux-protocol.service" "$units/flux-protocol.service.d"
       "$units/flux-dnstt.service" "$bin/flux-protocol-menu" "$bin/flux-protocol")
old=()
for path in /opt/ztun /etc/ztun /opt/flux-dnstt /etc/flux-dnstt "$units/ztun.service" "$units/ztun.service.d"; do
    if [[ -e $path ]]; then old+=("$path"); fi
done
for link in ztun-menu flux-dnstt-menu flux-dnstt; do
    case "$(readlink "$bin/$link" || :)" in
        /opt/ztun/menu|/opt/flux-dnstt/menu) paths+=("$bin/$link") ;;
    esac
done
if (( ${#old[@]} )) && [[ ! -e $etc/.migrated ]]; then
    msg 'Migrando a instalação anterior.' 'Migrating the previous installation.' 'Migrando la instalación anterior.'
fi
backup=$(mktemp -d /var/backups/flux-protocol.XXXXXXXX 2>/dev/null || mktemp -d /var/flux-protocol.XXXXXXXX)
printf '%s\n' "Backup · $backup"
existing=()
for path in "${paths[@]}" "${old[@]}"; do
    if [[ -e $path || -L $path ]]; then existing+=("${path#/}"); fi
done
printf '%s\n' "${existing[@]}" > "$backup/files"
tar -C / -cpf "$backup/previous.tar" -T "$backup/files"
declare -p active enabled > "$backup/services"
changed=()
rollback() {
    local rc=$? svc path
    trap - ERR INT TERM
    set +e
    msg 'Restaurando a instalação anterior.' 'Restoring the previous installation.' 'Restaurando la instalación anterior.' >&2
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
        if (( enabled[$svc] )); then systemctl enable "$svc.service"; fi
        if (( active[$svc] )); then systemctl start "$svc.service"; fi
    done
    exit "$((rc == 0 ? 1 : rc))"
}
trap rollback ERR INT TERM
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
if [[ ! -e $etc/.migrated ]]; then
    copy_first "$etc/ports.json" 600 /opt/ztun/ztun-ports.json /etc/ztun/ztun-ports.json /etc/ztun/ports.json /opt/ztun/ports.json
    copy_first "$etc/dnstt.env" 600 /etc/flux-dnstt/config.env /opt/flux-dnstt/config.env
    copy_first "$opt/dnstt-server.key" 600 /opt/flux-dnstt/{server,dnstt-server}.key /etc/flux-dnstt/server.key
    copy_first "$opt/dnstt-server.pub" 644 /opt/flux-dnstt/{server,dnstt-server}.pub /etc/flux-dnstt/server.pub
    for file in cert.pem key.pem; do copy_first "$etc/$file" 600 "/etc/ztun/$file" "/opt/ztun/$file"; done
    for file in "$units/ztun.service.d/"*.conf; do
        [[ -f $file && ${file##*/} != 20-workers.conf ]] || continue
        dest="$units/flux-protocol.service.d/${file##*/}"
        if [[ ! -e $dest ]]; then
            sed -e 's|/opt/ztun/ztun\([[:space:]]\|$\)|/opt/flux-protocol/flux-protocol\1|g' \
                -e 's|/opt/ztun/ztun-ports.json|/etc/flux-protocol/ports.json|g' \
                -e 's|/run/ztun/ztun.sock|/run/flux-protocol/core.sock|g' "$file" > "$dest"
        fi
    done
    # Preserve additional command-line options such as --cert and --key.
    if [[ -f $units/ztun.service ]]; then
        args=$(sed -nE 's%^ExecStart=/opt/ztun/(ztun|xhttp)[[:space:]]+(.+)%\2%p' "$units/ztun.service")
        if [[ -n $args && ! -e $units/flux-protocol.service.d/10-options.conf ]]; then
            args=${args//\/opt\/ztun\/ztun-ports.json/\/etc\/flux-protocol\/ports.json}
            args=${args//\/run\/ztun\/ztun.sock/\/run\/flux-protocol\/core.sock}
            printf '[Service]\nExecStart=\nExecStart=%s/flux-protocol %s\n' "$opt" "$args" > "$units/flux-protocol.service.d/10-options.conf"
        fi
    fi
    touch "$etc/.migrated"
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
for name in flux-protocol flux-dnstt menu; do
    install -m 0755 "$work/$name-$arch" "$opt/.$name.new"
    mv -fT "$opt/.$name.new" "$opt/$name"
done
"$opt/menu" install-units
for path in "${paths[@]}"; do
    if [[ $path == "$bin/"* ]]; then ln -sfnT "$opt/menu" "$path"; fi
done
if (( active[ztun] )); then systemctl stop ztun.service; fi
if (( enabled[ztun] )); then systemctl disable ztun.service; systemctl enable flux-protocol.service; fi
if (( active[ztun] || active[flux-protocol] )); then
    changed+=(flux-protocol)
    systemctl restart flux-protocol.service
fi
if (( active[flux-dnstt] )); then
    changed+=(flux-dnstt)
    systemctl restart flux-dnstt.service
fi
trap - ERR INT TERM
msg 'Protocolo Flux instalado. Execute flux-protocol-menu.' 'Flux Protocol installed. Run flux-protocol-menu.' 'Protocolo Flux instalado. Ejecute flux-protocol-menu.'
