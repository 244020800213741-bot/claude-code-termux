# Claude Code en Termux

Instala [Claude Code](https://docs.claude.com/en/docs/claude-code/overview) en Android con Termux y deja el comando `claude` disponible en cualquier carpeta.

Usa Termux de F-Droid o GitHub; la versión de Play Store no sirve.

## Dos modos

| | Modo Ubuntu (por defecto) | Modo nativo (`--native`) |
|---|---|---|
| Cómo funciona | Ubuntu dentro de Termux + instalador oficial | Binario oficial con el cargador glibc de Termux |
| Espacio | ~1–2 GB | ~500 MB |
| Velocidad | Algo más lento (proot) | Rápido |
| Estabilidad | Alta: es Linux normal | Experimental: una versión nueva de Claude Code puede romperlo |
| Requisitos | arm64 o x86_64 | Solo arm64, Android 11+ |

### Modo Ubuntu

```bash
curl -fsSL https://raw.githubusercontent.com/244020800213741-bot/claude-code-termux/main/install.sh | bash
```

### Modo nativo

```bash
curl -fsSL https://raw.githubusercontent.com/244020800213741-bot/claude-code-termux/main/install.sh | bash -s -- --native
```

Después, en cualquiera de los dos:

```bash
cd ~/mi-proyecto
claude
```

La primera vez te pide iniciar sesión con tu cuenta de Claude (Pro, Max, Team o Enterprise) o con una API key de la Console.

## Cómo funciona

Claude Code solo se publica como binario de Linux con glibc, y Android usa Bionic, así que no corre directo en Termux.

**Modo Ubuntu:** instala `proot-distro` y un Ubuntu sin root, corre dentro el instalador **oficial** de Anthropic (`https://claude.ai/install.sh`) y crea `$PREFIX/bin/claude`, que abre Claude Code dentro de Ubuntu en tu carpeta actual. Tu home de Termux se monta en la misma ruta, así que Claude edita tus archivos de Termux directamente. Los comandos que Claude ejecuta corren en Ubuntu: instala ahí lo que necesites con `proot-distro login ubuntu` y `apt install`.

**Modo nativo:**

1. Instala el glibc de Termux (`glibc-repo`, `glibc-runner`), `patchelf`, `jq` y `ripgrep`.
2. Descarga el paquete oficial `@anthropic-ai/claude-code-linux-arm64` de npm y comprueba su SHA-512 contra el registro.
3. Cambia solo el cargador del binario (`patchelf --set-interpreter`) al de glibc de Termux. El resto del archivo queda igual.
4. Enlaza `resolv.conf` y `sh` donde glibc los busca, prueba que arranca y lo guarda en `$PREFIX/share/claude-termux/`.
5. Crea `$PREFIX/bin/claude`, que:
   - quita `LD_PRELOAD` (termux-exec es de Bionic y tumba procesos glibc) y lo devuelve en las shells que abre Claude;
   - pone `BUN_FEATURE_FLAG_DISABLE_EPOLL_PWAIT2=1` (Android 11–14 bloquea esa llamada);
   - usa el `rg` de Termux y apaga el actualizador automático, que pondría un binario sin parchar.

Este repo no incluye ni redistribuye Claude Code: siempre se descarga de Anthropic y se usa bajo [sus términos](https://www.anthropic.com/legal/commercial-terms).

## Versión fijada

El instalador pone **Claude Code 2.1.346**. Las versiones 2.1.347 en adelante traen Bun 1.5.0, que se cae en ARM64 con `panic: malloc: pointer is not the start of an allocated block` ([oven-sh/bun#50912](https://github.com/oven-sh/bun/issues/50912)). Por eso el actualizador automático va apagado. Para probar otra versión:

```bash
curl -fsSL https://raw.githubusercontent.com/244020800213741-bot/claude-code-termux/main/install.sh | CLAUDE_VERSION=latest bash
```

Si la pantalla se queda llena de `65;57;25M` tras un cierre inesperado, escribe `reset` y Enter.

## Actualizar

Vuelve a correr el instalador (con `CLAUDE_VERSION=` si quieres otra versión). En el modo nativo `claude update` hace eso mismo, y solo cambia la versión si la nueva arranca. En el modo Ubuntu no uses `claude update`: subiría a la versión que se cae.

## Desinstalar

Modo Ubuntu:

```bash
rm "$PREFIX/bin/claude"
proot-distro remove ubuntu   # borra también todo lo que haya dentro de Ubuntu
```

Modo nativo:

```bash
rm -rf "$PREFIX/bin/claude" "$PREFIX/share/claude-termux"
```

Tu sesión y ajustes quedan en `~/.claude`; bórralo si quieres quitar todo.

## Problemas conocidos (modo nativo)

- Si el binario no arranca, el instalador se detiene sin tocar lo que ya tenías. Usa el modo Ubuntu.
- Rutas absolutas tipo `/usr/bin/git` no existen en Android; usa los comandos por nombre.
- Servidores MCP o hooks que Claude lanza sin shell no reciben termux-exec, así que scripts con `#!/usr/bin/env` pueden fallar ahí.
- Si tu red bloquea el DNS público, edita `$PREFIX/etc/resolv.conf`.
- En Android 12+, el "phantom process killer" puede cerrar procesos largos. Se desactiva con `adb shell settings put global settings_enable_monitor_phantom_procs false`.
