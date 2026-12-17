#!/data/data/com.termux/files/usr/bin/bash
# Instala Claude Code en Termux y deja un comando global `claude`.
#   bash install.sh            -> modo Ubuntu (proot-distro + instalador oficial). Estable.
#   bash install.sh --native   -> modo nativo (binario oficial + cargador glibc de Termux). Ligero, experimental.
set -euo pipefail

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
REPO_RAW="https://raw.githubusercontent.com/244020800213741-bot/claude-code-termux/main"
DISTRO=ubuntu
# shortcut: 2.1.347+ trae Bun 1.5.0, que se cae en arm64 (oven-sh/bun#50912); subirlo cuando Bun lo arregle.
CLAUDE_VERSION="${CLAUDE_VERSION:-2.1.346}"

if [ ! -d "$PREFIX/bin" ] || ! command -v pkg >/dev/null; then
  echo "Este instalador es para Termux (de F-Droid o GitHub)." >&2
  exit 1
fi

install_proot() {
  case "$(uname -m)" in
    aarch64|x86_64) ;;
    *) echo "Claude Code solo tiene builds para arm64 y x86_64; este equipo es $(uname -m)." >&2; exit 1 ;;
  esac

  echo "==> Instalando proot-distro"
  pkg install -y proot-distro

  if proot-distro login "$DISTRO" -- true >/dev/null 2>&1; then
    echo "==> $DISTRO ya está instalado, lo reutilizo"
  else
    echo "==> Instalando $DISTRO (descarga de unos cientos de MB)"
    proot-distro install "$DISTRO"
  fi

  echo "==> Instalando Claude Code dentro de $DISTRO con el instalador oficial"
  proot-distro login "$DISTRO" -- bash -c '
    set -e
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y curl ca-certificates git ripgrep
    curl -fsSL https://claude.ai/install.sh | bash -s "$1"
  ' _ "$CLAUDE_VERSION"

  echo "==> Creando el comando global: $PREFIX/bin/claude"
  cat > "$PREFIX/bin/claude" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
# claude para Termux (modo Ubuntu): corre Claude Code oficial dentro de Ubuntu, en la carpeta actual.
# Tu home de Termux se monta en la misma ruta, así que los archivos se ven igual en ambos lados.
binds=(--bind "$HOME:$HOME")
case "$PWD/" in
  "$HOME"/*|/) ;;
  *) binds+=(--bind "$PWD:$PWD") ;;
esac
proot-distro login ubuntu --shared-tmp "${binds[@]}" --work-dir "$PWD" -- \
  /usr/bin/env DISABLE_AUTOUPDATER=1 /root/.local/bin/claude "$@"
rc=$?
printf '\e[?1000l\e[?1002l\e[?1003l\e[?1006l\e[?25h'  # si Claude se cae, apaga el modo ratón que deja la terminal
exit $rc
EOF
  chmod 755 "$PREFIX/bin/claude"
}

install_native() {
  # x86_64 Android bloquea glibc con seccomp antes de arrancar; solo arm64 funciona.
  [ "$(uname -m)" = aarch64 ] || { echo "El modo nativo solo funciona en arm64. Usa el modo Ubuntu (sin --native)." >&2; exit 1; }

  local dir="$PREFIX/share/claude-termux"
  local meta_url="https://registry.npmjs.org/@anthropic-ai/claude-code-linux-arm64/$CLAUDE_VERSION"
  local loader="$PREFIX/glibc/lib/ld-linux-aarch64.so.1"

  echo "==> Instalando glibc de Termux y herramientas"
  if ! pkg install -y glibc-repo; then
    echo "No existe glibc-repo en tus repositorios. Suele pasar con el Termux de Google Play (repo termux.net)," >&2
    echo "que no trae glibc. Instala Termux de F-Droid o GitHub, o usa el modo Ubuntu: bash install.sh" >&2
    exit 1
  fi
  pkg install -y glibc-runner patchelf curl jq ripgrep

  echo "==> Consultando Claude Code $CLAUDE_VERSION en npm"
  local meta version tarball integrity
  meta="$(curl -fsSL "$meta_url")"
  version="$(jq -r .version <<<"$meta")"
  tarball="$(jq -r .dist.tarball <<<"$meta")"
  integrity="$(jq -r .dist.integrity <<<"$meta")"
  case "$tarball" in https://registry.npmjs.org/@anthropic-ai/*) ;; *) echo "URL de descarga inesperada: $tarball" >&2; exit 1 ;; esac
  echo "    versión $version"

  work="$(mktemp -d "${TMPDIR:-$PREFIX/tmp}/claude-termux.XXXXXX")"
  trap 'rm -rf "$work"' EXIT

  echo "==> Descargando (~160 MB) y verificando SHA-512"
  curl -fL --retry 3 -o "$work/pkg.tgz" "$tarball"
  local want got
  want="$(printf %s "${integrity#sha512-}" | base64 -d | od -An -v -tx1 | tr -d ' \n')"
  got="$(sha512sum "$work/pkg.tgz" | cut -d' ' -f1)"
  [ "$want" = "$got" ] || { echo "La suma SHA-512 no coincide; no instalo nada." >&2; exit 1; }
  tar -xzf "$work/pkg.tgz" -C "$work" package/claude

  echo "==> Apuntando el binario al cargador glibc de Termux"
  patchelf --set-interpreter "$loader" "$work/package/claude"

  # glibc de Termux redirige /etc y /bin a $PREFIX/glibc/...; ahí faltan el DNS y sh.
  mkdir -p "$PREFIX/glibc/etc" "$PREFIX/glibc/bin"
  [ -e "$PREFIX/glibc/etc/resolv.conf" ] || ln -s "$PREFIX/etc/resolv.conf" "$PREFIX/glibc/etc/resolv.conf"
  [ -e "$PREFIX/glibc/bin/sh" ] || ln -s "$PREFIX/bin/sh" "$PREFIX/glibc/bin/sh"

  echo "==> Probando que arranca"
  if ! env -u LD_PRELOAD BUN_FEATURE_FLAG_DISABLE_EPOLL_PWAIT2=1 "$work/package/claude" --version; then
    echo "El binario no arranca en este teléfono. Usa el modo Ubuntu: bash install.sh" >&2
    exit 1
  fi

  mkdir -p "$dir"
  mv -f "$work/package/claude" "$dir/claude"

  # Lo cargan las shells que abre Claude: devuelve termux-exec a sus comandos y quita
  # los atajos grep/find/rg que reejecutan el binario glibc (fallarían con termux-exec cargado).
  cat > "$dir/env.sh" <<'EOF'
[ -n "${CLAUDE_TERMUX_LD_PRELOAD:-}" ] && export LD_PRELOAD="$CLAUDE_TERMUX_LD_PRELOAD"
unset -f grep egrep fgrep find rg 2>/dev/null || true
EOF

  echo "==> Creando el comando global: $PREFIX/bin/claude"
  cat > "$PREFIX/bin/claude" <<EOF
#!/data/data/com.termux/files/usr/bin/bash
# claude para Termux (modo nativo): binario oficial de Anthropic con el cargador glibc de Termux.
if [ "\${1:-}" = update ]; then
  exec bash -c "curl -fsSL $REPO_RAW/install.sh | CLAUDE_VERSION=\${CLAUDE_VERSION:-$CLAUDE_VERSION} bash -s -- --native"
fi
# termux-exec (LD_PRELOAD) es de Bionic y tumba procesos glibc; se guarda y se devuelve en las shells de Claude.
export CLAUDE_TERMUX_LD_PRELOAD="\${LD_PRELOAD:-}"
unset LD_PRELOAD
export BASH_ENV="$dir/env.sh" CLAUDE_ENV_FILE="$dir/env.sh"
export SHELL="$PREFIX/bin/bash"
export BUN_FEATURE_FLAG_DISABLE_EPOLL_PWAIT2=1  # Android 11-14 bloquea epoll_pwait2
export USE_BUILTIN_RIPGREP=0                    # usa el rg de Termux
export DISABLE_AUTOUPDATER=1                    # el actualizador pondría un binario sin parchar; usa: claude update
export CLAUDE_CODE_TMPDIR="\${TMPDIR:-$PREFIX/tmp}"
"$dir/claude" "\$@"
rc=\$?
printf '\e[?1000l\e[?1002l\e[?1003l\e[?1006l\e[?25h'  # si Claude se cae, apaga el modo ratón que deja la terminal
exit \$rc
EOF
  chmod 755 "$PREFIX/bin/claude"
}

case "${1:-}" in
  --native) install_native ;;
  "") install_proot ;;
  *) echo "Uso: bash install.sh [--native]" >&2; exit 1 ;;
esac

echo
echo "Listo. Escribe:  claude"
echo "La primera vez te pedirá iniciar sesión con tu cuenta de Claude o una API key."
