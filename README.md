# Claude Code en Termux

Instala [Claude Code](https://docs.claude.com/en/docs/claude-code/overview) en Android con Termux y deja el comando `claude` disponible en cualquier carpeta.

## Instalación

En Termux (versión de F-Droid o GitHub, no la de Play Store):

```bash
curl -fsSL https://raw.githubusercontent.com/244020800213741-bot/claude-code-termux/main/install.sh | bash
```

Después:

```bash
cd ~/mi-proyecto
claude
```

La primera vez te pide iniciar sesión con tu cuenta de Claude (Pro, Max, Team o Enterprise) o con una API key de la Console.

## Cómo funciona

Claude Code solo se publica como binario de Linux con glibc, y Android usa Bionic, así que no corre directo en Termux. El instalador:

1. Instala `proot-distro` y un Ubuntu dentro de Termux (sin root).
2. Dentro de Ubuntu ejecuta el instalador **oficial** de Anthropic (`https://claude.ai/install.sh`).
3. Crea `$PREFIX/bin/claude`, que abre Claude Code dentro de Ubuntu en tu carpeta actual. Tu home de Termux se monta en la misma ruta, así que Claude ve y edita tus archivos de Termux directamente.

Este repo no incluye ni modifica el código de Claude Code: siempre se descarga de Anthropic y se usa bajo [sus términos](https://www.anthropic.com/legal/commercial-terms).

## Actualizar

Claude Code se actualiza solo. Para forzarlo: `claude update`.

## Desinstalar

```bash
rm "$PREFIX/bin/claude"
proot-distro remove ubuntu   # borra también todo lo que haya dentro de Ubuntu
```

## Notas

- Ocupa ~1–2 GB por el Ubuntu.
- Los comandos que Claude ejecuta corren dentro de Ubuntu: usa `apt install` ahí si necesitas herramientas (Node, Python, etc.). Entra con `proot-distro login ubuntu`.
- Para trabajar en el almacenamiento compartido, corre antes `termux-setup-storage` y luego `cd ~/storage/shared/...`.
