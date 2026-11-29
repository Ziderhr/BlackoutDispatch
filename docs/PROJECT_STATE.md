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

## Verificación

En BD-006, la copia restaurada del árbol original pasó la importación y el arranque con cero errores y advertencias. Las pruebas de IA, movimiento, ritmo y ENet local reportaron `failures=0`. Se comprobó también que los archivos fuente conservaron sus sumas SHA-256 después de las pruebas.

Ejecuta estos comandos desde una copia aislada del proyecto. Importa antes de ejecutar las escenas o pruebas para reconstruir la caché de Godot.

```sh
godot --headless --import
godot --headless --quit
godot --headless --script tests/test_ai_headless.gd
godot --headless --script tests/test_entity_motion.gd
godot --headless --script tests/test_pacing_headless.gd
```

Para la prueba ENet, inicia primero el host y luego el cliente en otro proceso de la misma copia. La prueba usa `127.0.0.1:7777`.

```sh
godot --headless --script tests/network_sync.gd -- host
godot --headless --script tests/network_sync.gd -- client
```

Cada prueba reporta `failures=0` cuando pasa. La cobertura headless incluye rutas del greybox, el paso por la puerta del generador, estados de IA y ritmo, y replicación ENet de objetivos, Entidad y extracción. La revisión gráfica de una partida completa en solo y cooperativo sigue pendiente. BD-003 dejó pendientes los destinos sin ruta, la persecución tras perder de vista al objetivo y las incorporaciones o desconexiones durante una cacería.

## Respaldo y siguiente tarea

El respaldo de BD-006 se guarda fuera del repositorio. Contiene el historial y los archivos fuente previos a la consolidación, el bundle de la línea base y un manifiesto SHA-256. Los archivos `.uid` y `.import` acompañan a sus fuentes. Godot reconstruye `.godot/` a partir de ellos.

Desde el directorio del respaldo, valida los artefactos con `sha256sum -c SHA256SUMS`. Restaura la línea base con `git clone linea-base.bundle /ruta/aislada`. Para restaurar el estado previo, clona `historial-original.bundle` y extrae `estado-original.tar.gz` en esa copia. Desde la copia original restaurada, comprueba los archivos con `sha256sum -c /ruta/del/respaldo/archivos-originales.sha256`.

Queda pendiente registrar la procedencia y las licencias de los recursos de audio antes de su publicación.

La rama `fase2/bd-007` debe partir del commit de BD-006. El trabajo de BD-007 queda pendiente de autorización de Producción.
