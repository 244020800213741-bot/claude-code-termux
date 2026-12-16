#!/data/data/com.termux/files/usr/bin/bash
# Instala Claude Code en Termux: Ubuntu (proot-distro) + instalador oficial de Anthropic
# + un comando global `claude` en Termux que lo ejecuta en la carpeta actual.
set -euo pipefail

DISTRO=ubuntu
PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"

if [ ! -d "$PREFIX/bin" ] || ! command -v pkg >/dev/null; then
  echo "Este instalador es para Termux (de F-Droid o GitHub)." >&2
  exit 1
fi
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
  curl -fsSL https://claude.ai/install.sh | bash
'

echo "==> Creando el comando global: $PREFIX/bin/claude"
cat > "$PREFIX/bin/claude" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
# claude para Termux: corre Claude Code (oficial) dentro de Ubuntu, en la carpeta actual.
# Tu home de Termux se monta en la misma ruta, así que los archivos se ven igual en ambos lados.
binds=(--bind "$HOME:$HOME")
case "$PWD/" in
  "$HOME"/*|/) ;;
  *) binds+=(--bind "$PWD:$PWD") ;;
esac
exec proot-distro login ubuntu --shared-tmp "${binds[@]}" --work-dir "$PWD" -- /root/.local/bin/claude "$@"
EOF
chmod 755 "$PREFIX/bin/claude"

echo
echo "Listo. Escribe:  claude"
echo "La primera vez te pedirá iniciar sesión con tu cuenta de Claude o una API key."
