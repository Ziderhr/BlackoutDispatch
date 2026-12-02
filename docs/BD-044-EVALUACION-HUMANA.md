# BD-044 · Evaluación humana

**Estado del registro** · 0 partidas humanas recibidas. Se dispone de recorridos automatizados completos y de un ensayo parcial con entrada de teclado y ratón inyectada. La comprensión de objetivos, los tiempos humanos y la meta de 25–40 min permanecen abiertos.

## Inicio de una evaluación

Desde el worktree de revisión, usar una carpeta nueva por sesión. Godot conserva el guardado y ajustes en el perfil creado para esa sesión. El mismo comando reabre ese perfil para comprobar **Continuar** y mantiene el historial en el mismo registro.

```bash
sesion_bd044=$(mktemp -d /tmp/bd044-humana.XXXXXX)
printf 'Registros de la sesión en %s\n' "$sesion_bd044"
env XDG_CONFIG_HOME="$sesion_bd044/config" XDG_DATA_HOME="$sesion_bd044/data" \
  XDG_CACHE_HOME="$sesion_bd044/cache" XDG_STATE_HOME="$sesion_bd044/state" \
  BD044_METRICS_PATH="$sesion_bd044/partida.jsonl" \
  godot --path . --rendering-method forward_plus 2>&1 | tee "$sesion_bd044/godot.log"
```

1. Para una partida inicial, seleccionar **Nueva partida**, usar controles normales y evitar consultar la solución del recorrido. Controles WASD, ratón, Shift, C mantenida, F, E, M y Esc. Registrar ajustes que afecten visibilidad o escucha.
2. Cronometrar desde que se puede mover a Daniel hasta victoria, derrota, abandono o vuelta al menú. Separar pausas externas, tiempo fuera del mundo y tramos posteriores a **Reintentar** o **Continuar**. Una sesión puede incluir varios tramos. Mantener el reloj de sesión al anotar un reintento para poder unir los tramos.
3. Anotar la primera acción en cada hito y cada desvío con zona, motivo y resultado. Anotar por separado cuándo se oyó una señal de amenaza, cuándo se vio a The Relay, la reacción y si hubo persecución o contacto. Registrar también si se confundió una señal con la interferencia de INC-09.
4. Antes de mostrar la solución, pedir al participante que explique de memoria la misión, qué habilitó cada paso, qué hizo en Z2 y qué señal le indicó salir. Anotar la explicación y cualquier ayuda, incluido el momento en que se ofreció. Usar las respuestas para valorar comprensión junto con las acciones de partida.

## Ficha por sesión

| Campo | Registro |
|---|---|
| ID de sesión, fecha, commit, idioma y dispositivo | |
| Primera partida o familiaridad previa | |
| Tiempo total y tiempo de control activo | |
| Tiempo de pausas externas / menú / reintento | |
| Resultado y cantidad de intentos | |
| Plano encontrado y uso posterior | |
| Zonas inspeccionadas, tiempo y motivo | |
| Objetivo recordado en palabras del participante | |
| Paso bloqueado, cuándo pidió ayuda y qué se le dijo | |
| Identificación de la Resonancia y señales de amenaza | |

| Intento / tiempo de sesión | Hito o zona | Acción, decisión o encuentro | Resultado observado |
|---|---|---|---|
| | Entrada y primera orientación | | |
| | B-01 | | |
| | Auxiliar, canal I o II | | |
| | Preparación y confirmación B-02 | | |
| | Z5, cierre y extracción | | |
| | Muerte, abandono, reintento o continuación | | |

Cada encuentro adicional puede ocupar su propia fila. Incluir señal inicial (sonido, visión u otra), zona, reacción, pérdida de contacto y resultado. Para los desvíos, distinguir búsqueda voluntaria, espera, regreso y confusión. El tiempo humano de exploración se obtiene de la observación y las respuestas. Los campos del juego sirven para contrastarlo.

## Lectura del registro automático

`begin` abre un tramo y guarda su checkpoint. `end.s` mide el tiempo de reloj del tramo, con posibles pausas y una causa `victory`, `defeat`, `unload` o `tree_exit`. Una salida forzada puede dejar el último tramo sin cierre. Las posiciones se muestrean cada 0,25 s. Los eventos `interaction` marcan mapa, circuitos, canal, registro y sellado.

`movement_s` filtra pasos por el desplazamiento del cuerpo y `meters` mide desplazamiento horizontal. `pre_extraction_s` equivale al tiempo de simulación con controles disponibles antes de completar los circuitos. `inspection_s` estima quietud apuntando a un interactivo. `phase_exposure_s` suma acecho y cacería globales. `pursuit_s` suma `CHASE` y `ATTACK` con The Relay visible para el motor. `map_s` cuenta el plano en pantalla. Son duraciones que pueden solaparse. La telemetría no registra lo que vio, oyó o entendió una persona. [Implementación de métricas](../scripts/depth_slice/field_metrics.gd)

El ensayo original con teclado y ratón inyectados recorrió unos 53,70 m hasta la salida del ramal a 41,95 s y quedó incompleto. El avance de funciones se evalúa con las regresiones. La duración deseada y la facilidad para comprender el recorrido se evalúan con las fichas humanas, sin añadir espera de relleno.
