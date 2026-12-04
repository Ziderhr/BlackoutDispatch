# Estado de Blackout Dispatch

## Canon aprobado

| Elemento | Nombre aprobado |
|---|---|
| Juego | Blackout Dispatch |
| Instalación | Erebus Complex |
| Mapa | The Grid |
| Misión | Mission 01: Blackout |
| Entidad | The Relay |
| Estética | Industrial realista |

El canon se aplica a la presentación. Los identificadores internos existentes, como `LevelGreybox`, `Entity` y `PacingDirector`, siguen siendo los que usa el proyecto.

## Línea base BD-006

BD-006 consolida el árbol funcional auditado en BD-003 y añade la documentación compartida. Su padre es `bad7bf28d98d3a1a82dabbf0a219d241a723f95c`, el checkpoint anterior a Fase 1.

- Godot `4.7.2.stable.official.ed1daf0bf`, GDScript, Forward Plus y Jolt. La escena de entrada es [main.tscn](../scenes/main.tscn).
- El host ENet escucha en el puerto 7777. El servidor `peer 1` controla la Entidad, las puertas, los interruptores y la misión. Cada jugador tiene autoridad sobre su avatar. [Inicio de sesión](../scripts/main.gd) · [Misión y reinicio](../scripts/game_manager.gd)
- Se activan tres interruptores para habilitar la extracción. Todos los supervivientes deben permanecer en la zona durante la cuenta regresiva. El host puede reiniciar la partida.
- La Entidad usa `NavigationAgent3D` y regiones manuales para patrulla, investigación, persecución, búsqueda, ataque y regreso. [Entidad](../scripts/entity.gd) · [Regiones de navegación](../scripts/level_navigation.gd)
- `PacingDirector` activa la Entidad según la calma, los hitos y el ruido de jugadores y puertas. Mantiene la gracia de entrada, el respiro y el balance solo/cooperativo. También quedan incorporados los eventos ambientales, los registros y sus recursos de audio. [Director de ritmo](../scripts/pacing_director.gd) · [Ruido](../scripts/noise_system.gd) · [Eventos ambientales](../scripts/ambient_event_director.gd)

## BD-007 · Integrada en master

Producción autorizó la integración tras informar que Antigravity completó la validación técnica independiente de BD-008 Etapa B. `master` avanzó por fast-forward desde la línea base oficial `5fe7fec54df15630ad52d49d0a1298d4bfb08e7c` hasta el commit aprobado `4887e10eaa0992342773c5605cf508944f5a3d31`. La rama `fase2/bd-007` conserva ese punto de referencia.

| Incidencia | Reproducción previa a la corrección | Comportamiento en BD-007 |
|---|---|---|
| INC-01 | Con UDP 7777 reservado, **Un jugador** intentaba abrir un host ENet y la partida quedaba sin jugador. | **Un jugador** usa `OfflineMultiplayerPeer` con autoridad local `peer 1`. El anfitrión cooperativo sigue usando ENet. [Prueba de modo solo](../tests/test_solo_regression.gd) |
| INC-03 | El director ambiental se programaba en el menú inicial y mantenía efectos activos al regresar al menú. | Volver al menú cancela los temporizadores, el audio, el segundo golpe, el parpadeo de evento y la silueta. La partida siguiente empieza un calendario nuevo. [Prueba de eventos ambientales](../tests/test_ambient_regression.gd) |
| NAV-01 | En BD-006, el extremo de una ruta parcial hacia una región aislada contaba como llegada. Una ruta vacía tampoco agotaba los reintentos de retirada. | La IA comprueba el extremo de la ruta y la cercanía al destino real. Reintenta dos veces por destino antes de avanzar, buscar o retirarse según el estado. Sigue usando `NavigationAgent3D` y las regiones existentes. [Prueba de navegación](../tests/test_navigation_regression.gd) |
| AI-01 | En BD-006, una pared cortaba la visión, pero The Relay seguía actualizando el destino con la posición del jugador detrás de ella. | La persecución usa la última posición observada durante el plazo previo a `SEARCH`. Recuperar la visión permite actualizarla. Los ruidos siguen proporcionando pistas. [Prueba de percepción](../tests/test_perception_regression.gd) |
| INC-04 | Al vencer el límite de retirada, The Relay desaparecía aunque un jugador lo tuviera delante. | El host comprueba si algún jugador vivo ve el cuerpo. Requiere 0,2 s fuera de vista para ocultarlo. En una salida alcanzada, una ruta agotada o al vencer el plazo, una retirada observada reduce la opacidad y la luz durante 0,9 s antes del respiro. El efecto se replica a los clientes. [Prueba de retirada](../tests/test_retreat_regression.gd) · [Prueba ENet](../tests/network_sync.gd) |

## BD-020 y BD-021 · Integradas en master

Producción aceptó la validación independiente de Antigravity y autorizó el fast-forward de `master` desde `a14ddc438e6f5dccd688a5349e45fd095ff29067` hasta `bc72d2ce4ce7f558ce0f60ef79ccdbb5b086b00b`. La rama `integracion/bd-020-bd-021` conserva el candidato validado.

- **BD-020** incorpora el indicador de conexión, la cancelación, el tiempo de espera y los errores traducidos. El formulario conserva la dirección y el puerto para reintentar.
- **BD-021** difiere el cierre durante la replicación y comprueba que el destinatario sigue conectado antes de enviarle el estado inicial.

La revisión previa a la integración confirmó que **Salir** y el cierre de ventana ejecutan `cleanup_session()` antes de terminar el juego. Volver al menú también limpia la sesión y mantiene `Main` en el árbol. La regresión con dos clientes confirmó que el cierre de ventana detiene la red antes de destruir la escena. [Cierre de sesión](../scripts/main.gd) · [Regresión de cierre](../tests/test_session_shutdown.gd)

## Verificación

En BD-006, la copia restaurada del árbol original pasó la importación y el arranque con cero errores y advertencias. Las pruebas de IA, movimiento, ritmo y ENet local reportaron `failures=0`. Se comprobó también que los archivos fuente conservaron sus sumas SHA-256 después de las pruebas.

En BD-007, la importación y el arranque headless terminaron con cero errores y advertencias en Godot 4.7.2. Las cinco regresiones nuevas, las pruebas existentes de IA, movimiento y ritmo, y los dos procesos de ENet local reportaron `failures=0`. UDP 7777 se reservó durante la regresión de solo. El host y el cliente de la prueba cooperativa se ejecutaron en un espacio de red aislado.

Tras el fast-forward a `master`, se repitió la suite desde una copia aislada del commit integrado con Godot 4.7.2. La importación y el arranque headless terminaron con cero errores y advertencias. Las ocho pruebas individuales y ambos procesos ENet reportaron `failures=0`.

Tras integrar BD-020 y BD-021 se ejecutó la suite completa desde una copia aislada del commit integrado en `master`. Los 20 resultados de la suite anterior y de las nuevas regresiones reportaron `failures=0`. La importación y el arranque headless terminaron con cero errores y advertencias en Godot 4.7.2.

Ejecuta estos comandos desde una copia aislada del proyecto. Importa antes de ejecutar las escenas o pruebas para reconstruir la caché de Godot.

```sh
godot --headless --import
godot --headless --quit
godot --headless --script tests/test_ai_headless.gd
godot --headless --script tests/test_entity_motion.gd
godot --headless --script tests/test_pacing_headless.gd
godot --headless --script tests/test_solo_regression.gd
godot --headless --script tests/test_ambient_regression.gd
godot --headless --script tests/test_navigation_regression.gd
godot --headless --script tests/test_perception_regression.gd
godot --headless --script tests/test_retreat_regression.gd
```

Para la prueba ENet, inicia primero el host y luego el cliente en otro proceso de la misma copia. La prueba usa `127.0.0.1:7777`.

```sh
godot --headless --script tests/network_sync.gd -- host
godot --headless --script tests/network_sync.gd -- client
```

La prueba de modo solo reserva UDP 7777 para reproducir la incidencia. Ejecuta esa prueba antes del host ENet o en otro espacio de red.

Ejecuta `godot --headless --script tests/test_client_connection.gd -- ui` sin anfitrión para comprobar cancelación, timeout y traducciones. Para comprobar la conexión y el aviso al desconectarse, ejecuta el mismo script con los roles `host` y `client` en procesos separados.

La prueba `godot --headless --script tests/test_session_shutdown.gd -- <rol>` usa tres escenarios. Inicia los roles de cada escenario en procesos separados y en este orden:

- Cierre y reconexión con dos clientes mediante `host`, `client` y `observer`.
- Cierre durante la replicación mediante `delta-host` y `delta-client`.
- Cierre durante la incorporación mediante `early-host` y `early-client`.

Cada prueba reporta `failures=0` cuando pasa. La cobertura incluye el paso por la puerta del generador, estados de IA y ritmo, inicio y cancelación de efectos ambientales, y replicación ENet de objetivos, Entidad, retirada y extracción.

### Casos de comprobación para QA

1. En solo, abre una partida con UDP 7777 ocupado, interactúa con una puerta, usa **Reiniciar Partida** y vuelve al menú durante un efecto ambiental. Comprueba que el efecto se detiene y que puedes empezar otra partida.
2. Durante una cacería, corta la visión en una esquina y desplázate en silencio. Comprueba que The Relay va hacia el último punto visible, busca alrededor y vuelve a seguirte cuando recupera la visión.
3. En dos ventanas, mantén a The Relay a la vista de un jugador durante la retirada aunque el otro se gire. Comprueba el desvanecimiento si al menos uno sigue observando hasta el plazo o hasta una salida. Repite perdiendo la vista en ambas ventanas para comprobar la retirada fuera de cámara.

### Estado registrado por Producción

- **INC-06** — Corregida. Indicador de conexión y timeout incluidos en BD-020.
- **INC-07** — Corregida en los flujos normales de cierre de clientes.
- **INC-08** — Pendiente. Limpieza residual durante la destrucción directa de `Main`.
- **T-15** — Aprobada gráficamente por QA.
- **T-14** — Pendiente de prueba gráfica manual.

También queda por comprobar la incorporación y desconexión durante una cacería o una retirada.

## Respaldo y siguiente tarea

El respaldo de BD-006 se guarda fuera del repositorio. Contiene el historial y los archivos fuente previos a la consolidación, el bundle de la línea base y un manifiesto SHA-256. Los archivos `.uid` y `.import` acompañan a sus fuentes. Godot reconstruye `.godot/` a partir de ellos.

Desde el directorio del respaldo, valida los artefactos con `sha256sum -c SHA256SUMS`. Restaura la línea base con `git clone linea-base.bundle /ruta/aislada`. Para restaurar el estado previo, clona `historial-original.bundle` y extrae `estado-original.tar.gz` en esa copia. Desde la copia original restaurada, comprueba los archivos con `sha256sum -c /ruta/del/respaldo/archivos-originales.sha256`.

Queda pendiente registrar la procedencia y las licencias de los recursos de audio antes de su publicación.

## Dirección BD-038 · Campaña individual

Producción define Blackout Dispatch como exclusivamente para un jugador.
El plan y las sondas de auditoría viven en `plan/bd-038`. El laboratorio
BD-035 aceptado, sus pruebas cooperativas y las ramas anteriores se conservan
bajo referencias históricas y en un respaldo local verificado. INC-08 y
T-14 siguen registrados. [Plan BD-038](BD-038.md) · [Contratos](BD-038-CONTRATOS.md)

## BD-041 · Fundación individual

`solitario/bd-041` implementa la entrada individual, el port selectivo de BD-026
y el ciclo de dos capítulos provisionales con guardado recuperable. La nueva
meta de campaña es 4–6 horas. INC-08 quedó corregida en la variante individual
y T-14 se ejecutó en Forward+ con el actor provisional. Las ramas históricas
quedan disponibles. [Implementación y reversión](BD-041.md) ·
[Contrato A+B entregado a Antigravity](BD-041-THE-RELAY.md)

## BD-043 · Vertical Slice 0.1

`vertical-slice/bd-043` entrega el primer blockout individual con dos objetivos,
Resonancia de Retorno, silencio contextual, voz provisional y guardado separado.
El capítulo base sigue disponible con tres objetivos. INC-09 queda abierta a la
escucha independiente de Antigravity. [Recorrido y pruebas](BD-043.md)

## BD-044 · Profundidad jugable

Candidato aislado para el Director con sala auxiliar, mapa de campo, agachamiento,
ocultamiento, Resonancia progresiva y cierre de Z5. Mantiene la geometría de
referencia BD-043 y un ramal provisional hasta cotejar el plano final BD-040.
[Diseño, medición y ejecución](BD-044.md)

## BD-044 · Revisión de geometría y preparación

`revision/bd-044` conserva el prototipo aprobado en
`a31de306eb3bb730116ced7f70802e3758c023ac` y añade documentación y una
sonda de levantamiento. El trazado actual y los anclajes están medidos. El
cotejo definitivo requiere el plano acotado BD-040 y el ritmo requiere una
partida humana. Las 38 comprobaciones reportaron cero fallos de aserción.
Se reprodujo la fuga de recursos al finalizar el host ENet histórico.
[Informe](BD-044-REVISION.md) · [Contratos de arte](BD-044-INTEGRACION-ARTE.md) ·
[Ficha humana](BD-044-EVALUACION-HUMANA.md) · [Relevo a BD-045.2](BD-045.2-HANDOFF.md)

## BD-046 · Geometría de The Grid

`vertical-slice/bd-046` desarrolla un candidato independiente desde `fec65ce`
con la planta BD-040, recepción, Hub, Transformadores, Oficina de Control y el
túnel Z5-NE por ambos extremos. La extracción pasa al Hub. Las escenas modulares
separan colisión, anclajes y visuales para la integración audiovisual posterior.
[Geometría, contratos y pruebas](BD-046.md).

## BD-048 · Z3 integrada y verificación de movimiento

`vertical-slice/bd-048` incorpora la selección visual de BD-047 sobre BD-046.
El auxiliar, Resonancia, puertas y guardado conservan la lógica de campaña.
La orden BD-048.1 confirma las asignaciones de teclado y conserva el
controlador de campaña. [Entrega y pruebas](BD-048.md).

## BD-051 · Integración gráfica y prólogo

`vertical-slice/bd-051` monta una selección de BD-049 en Z3 y abre una
introducción provisional que guarda en Z0 al llegar u omitir. Conserva
la partida integrada y las funciones de BD-048. [Ejecución y entrega](BD-051.md).

## BD-052 · Montaje cinematográfico y estabilidad

`vertical-slice/bd-052` separa los módulos visuales, la colisión, el avatar,
las pistas de movimiento y el banco sonoro del prólogo. Conserva la misión
integrada y recupera los guardados previos.
[Contratos para Antigravity, ejecución y validación](BD-052.md).

## BD-055 · Interfaz y experiencia de usuario

`vertical-slice/bd-055` aplica el Theme Erebus a la entrada de campaña,
ajustes, pausa, mapa, expedientes y carga. Conserva el sistema de guardado
y prepara texturas opcionales para BD-054.
[Guía de evaluación e integración](BD-055.md).

## BD-056 · Vertical Slice audiovisual

`vertical-slice/bd-056` integra las mallas y la atmósfera BD-053 en el
prólogo de campaña, el montaje visual del menú y una escucha aislada de
BD-050.8. Conserva interfaz, checkpoints y flujo de The Grid.
[Evaluación, procedencia y benchmark](BD-056.md).
