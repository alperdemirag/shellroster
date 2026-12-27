# ShellRoster for Codex CLI

[English](README.md) · [Français](README.fr.md) · **Español** · [简体中文](README.zh-CN.md) · [日本語](README.ja.md) · [Türkçe](README.tr.md)

**Elige una cuenta de Codex para cada terminal.** Ejecuta `codex`, selecciona un perfil guardado con las flechas y pulsa Intro. Puedes abrir otro proyecto en una segunda pestaña con una cuenta distinta. La primera pestaña mantiene su sesión.

![Menú de ShellRoster con tres cuentas ficticias, la cuota semanal disponible y las horas locales de renovación](assets/terminal.svg)

*Imagen ilustrativa con datos ficticios. El menú está en inglés. ShellRoster es un proyecto independiente para [OpenAI Codex CLI](https://developers.openai.com/codex/cli/).*

## Instalación

Instala Codex CLI en la terminal que vayas a usar. Comprueba la instalación y la sesión con `codex --version` y `codex login status`. Si hace falta, ejecuta `codex login` una vez antes de instalar ShellRoster. Descarga el repositorio en formato ZIP, descomprímelo y abre una terminal en la carpeta donde se encuentra este README.

Antes de usar el selector en macOS o de compartir el historial en Windows, comprueba que `codex --help` incluya `--no-daemon`.

### macOS · zsh

Revisa [ShellRoster.zsh](macos/ShellRoster.zsh) y cárgalo en una sesión interactiva de zsh.

```zsh
source ./macos/ShellRoster.zsh
codex
```

El instalador usa el Perl del sistema, guarda el menú en `~/.codex-menu.zsh` y añade una línea al archivo de inicio de zsh. La vista experimental del historial compartido en `/resume` requiere Python 3.9 o posterior.

### Windows · PowerShell

Usa Windows PowerShell 5.1 o PowerShell 7 con la versión nativa de Codex CLI para Windows. Revisa [ShellRoster.ps1](windows/ShellRoster.ps1). Si Windows bloquea el archivo que has verificado, ejecuta `Unblock-File -LiteralPath .\windows\ShellRoster.ps1` solo para ese archivo.

```powershell
& .\windows\ShellRoster.ps1 -Mode Check
& .\windows\ShellRoster.ps1
codex
```

El instalador añade el menú al perfil del usuario actual para la aplicación de PowerShell que estés usando. Las copias de seguridad, el diagnóstico y el historial compartido requieren Python 3.11 o posterior en Windows. WSL tiene su propio entorno.

## Uso del menú

| Tecla | Acción |
| --- | --- |
| ↑ / ↓ · Intro | Seleccionar un perfil o una acción y confirmar |
| E · Intro | Añadir una cuenta desde la página de inicio de sesión que abre Codex |
| S · Intro | Reordenar las cuentas si hay al menos dos visibles |
| R · Intro | Consultar la cuota actual y la hora local de renovación |
| G · Intro | Ver el historial de todas las carpetas de proyectos |
| O · Intro | Abrir el historial compartido. En Windows, activa antes el uso compartido |
| Esc | Salir del selector o cancelar el cambio de posición |

**Para mover la cuarta cuenta al segundo lugar**, elige **Reorder**, selecciona la cuarta cuenta y pulsa Intro. Sube dos posiciones y vuelve a pulsar Intro. El nuevo orden será 1, 4, 2, 3. El perfil principal seguirá en `~/.codex`.

Solo aparecen los periodos de cuota que comunica Codex. Al actualizar, se vuelven a consultar los valores. Usa `/exit` para salir sin cerrar la sesión. El comando `/logout` puede afectar a otras pestañas que usen el mismo perfil.

## Historial compartido opcional · experimental

Los perfiles empiezan separados. Mantén las cuentas personales y profesionales separadas si no tienes permiso para compartir sus datos. Esta opción afecta a los perfiles locales de este equipo, incluidos los que añadas más adelante. No sincroniza los datos entre un Mac y un equipo Windows.

> [!WARNING]
> Al continuar una conversación con otra cuenta, el contenido anterior podría enviarse a esa cuenta. Se comparten las conversaciones, los archivos históricos, las bases de datos locales, las habilidades y la caché de complementos. Editar o borrar archivos compartidos puede afectar a todos los perfiles vinculados. Las credenciales y la configuración de las conexiones MCP se mantienen separadas.

Añade una segunda cuenta y cierra todas las sesiones activas de Codex con `/exit`. Vuelve a la terminal, revisa qué se compartirá y confirma con `Y` e Intro. Antes de vincular los perfiles, la herramienta crea una copia de los archivos locales de conversaciones y de las bases de datos seleccionadas.

```shell
codex profiles share
codex profiles status
```

Ejecuta `codex` y escribe `/resume` dentro de Codex. Si falta una conversación, comprueba los filtros de carpeta y de conversaciones archivadas. Cierra la sesión original antes de retomar la misma conversación en otra terminal. Si la vista integrada no funciona, prueba `codex profiles history`. Si tienes problemas con los complementos o la terminal, usa `codex profiles plain` para abrir Codex sin el puente local.

## Mantenimiento

| Comando | Función |
| --- | --- |
| `codex profiles help` | Mostrar los comandos disponibles para tu plataforma |
| `codex profiles status` | Comprobar los perfiles y el estado del historial compartido |
| `codex profiles backup` | Crear y verificar una copia local del historial |
| `codex profiles diagnose` · `codex profiles compare` | Consultar las diferencias entre perfiles que admita tu plataforma |
| `codex profiles unshare` | Restaurar las carpetas originales. El historial del periodo compartido permanece en el perfil principal |
| `codex profiles disable` | Desactivar el selector y abrir Codex CLI directamente |
| `codex profiles enable` | Volver a activar el selector sin reinstalarlo |
| `codex profiles uninstall` | Restaurar las carpetas independientes y quitar el menú del archivo de inicio del intérprete actual |

**Actualización desde la versión 5.4.** Repite los pasos de instalación anteriores con el script 5.5 para tu sistema. Abre otra terminal y verifica que `codex profiles help` muestre los tres comandos nuevos.

**Desactivar el menú temporalmente.** Ejecuta `codex profiles disable` en la terminal. A partir de ese momento, `codex` y `codex resume` usan la configuración predeterminada de Codex en esa terminal, incluso en pestañas nuevas. Las sesiones activas y las carpetas compartidas se mantienen. Para volver a mostrar el selector, ejecuta `codex profiles enable`.

**Quitar el menú.** Cierra todas las sesiones de Codex con `/exit`. Si quieres una copia actualizada del historial, ejecuta `codex profiles backup`. Ejecuta `codex profiles uninstall`, escribe `Y` y pulsa Intro para confirmar. Pulsa solo Intro para cancelar. Se conservan las cuentas guardadas, las conversaciones y las copias de seguridad. Las conversaciones del periodo compartido permanecen en el perfil principal. Vuelve a abrir las terminales. Para usar ShellRoster de nuevo, repite la instalación.

En Windows, repite la desinstalación en cada aplicación de PowerShell donde hayas instalado el menú. Si sigue desactivado tras volver a instalarlo, ejecuta `codex profiles enable`.

Consulta las [notas por plataforma](docs/behavior.md) antes de cambiar la configuración y la [lista de privacidad](SECURITY.md) antes de informar de un problema. [Pruebas y contribuciones](CONTRIBUTING.md) · Aún no se ha añadido una licencia.
