# BD-044 · Revisión del blockout para Producción

**Base** `vertical-slice/bd-044` · `a31de306eb3bb730116ced7f70802e3758c023ac`. **Rama de revisión** `revision/bd-044`. Evidencia tomada con Godot `4.7.2.stable.official.ed1daf0bf`, Jolt y verificación gráfica en Forward+.

## Cotejo arquitectónico

El repositorio de juego, la rama de arte y las referencias disponibles contienen el prototipo, la transformación métrica y el piloto de voz BD-040. El plano definitivo con norte, cotas y conexiones sigue sin localizarse. Los 64 × 50 m son la dimensión de referencia indicada por Producción. El piso físico medido es de **40 × 40 m** con X y Z dentro de [−20, 20] y superficie Y=0. Los 14 rectángulos manuales de navegación ocupan una envolvente X/Z de [−14,30, 15,20] × [−17,30, 19,30]. Esta diferencia establece el alcance del prototipo. La revisión de coincidencia por sala, posición y ruta BD-040 queda pendiente.

La transformación provisional parte de la esquina suroeste en `(-32, 0, 25)`. Planta `(u, v)` en metros hacia el este y el norte equivale a Godot `(u−32, h, 25−v)`. El norte apunta a −Z. La sonda existente comprueba las esquinas y la inversa con rotación. Al recibir el plano, verificar edición y norte, escoger tres referencias comunes no colineales (por ejemplo, centro del acceso, eje del vano de generadores y compuerta), ajustar origen y giro con escala unitaria y contrastar la tercera de forma independiente. Comparar luego caras libres, alturas y centros contra las cotas. Registrar el desplazamiento de cada anclaje, conexiones que cambian y cualquier ajuste de navegación, mapa de campo o guardado. Las dimensiones aprobadas y el paso físico se verifican por separado.

### Anclajes actuales

Las coordenadas corresponden al nodo o punto de aparición, en metros. Los valores U/V usan el marco provisional. Las cotas BD-040 están pendientes para todas las filas.

| Zona / hito | Nodo o ID | Godot X / Y / Z | U / V |
|---|---|---|---|
| Z0 · Entrada | `entry` | −2,00 / 0,20 / 14,00 | 30,00 / 11,00 |
| Z0–Z1 · Puerta | `MainEntranceDoor` | 0,00 / 0,00 / 5,00 | 32,00 / 20,00 |
| Z1 · Punto seguro | `reception` | −2,20 / 0,20 / 1,70 | 29,80 / 23,30 |
| Z1 · Registro de Recepción | `ArchiveRecord` | −4,10 / 0,00 / 0,10 | 27,90 / 24,90 |
| Z1 · Plano de campo | `FieldMap` | −1,85 / 1,18 / −2,75 | 30,15 / 27,75 |
| Z1 · B-01 | `BreakerHallway` | −4,00 / 1,40 / −2,80 | 28,00 / 27,80 |
| Z1 · Cabina | `RadioRecord` | 9,50 / 0,00 / 0,80 | 41,50 / 24,20 |
| Z2 · Auxiliar de B-02 | `B02Auxiliary` | −8,75 / 1,15 / −9,78 | 23,25 / 34,78 |
| Z2 · Punto tras calibrar | `calibrated` | −4,90 / 0,20 / −7,55 | 27,10 / 32,55 |
| Z2 · Registro de Distribución | `IncidentRecord` | 7,50 / 0,00 / −12,75 | 39,50 / 37,75 |
| Z2–Z3 · Puerta | `GeneratorDoor` | 5,00 / 0,00 / −13,10 | 37,00 / 38,10 |
| Z3 · Registro de Subestación | `GeneratorRecord` | 7,30 / 0,00 / −16,10 | 39,30 / 41,10 |
| Z3 · B-02 | `Breaker` | 5,00 / 1,40 / −17,79 | 37,00 / 42,79 |
| Z2–Z5 · Compuerta | `SliceGate` | 9,00 / 0,00 / −11,70 | 41,00 / 36,70 |
| Z5 · Mando de cierre | `ExitSeal` | 10,15 / 1,15 / −12,90 | 42,15 / 37,90 |
| Z5 · Punto seguro | `powered` | 11,80 / 0,20 / −11,70 | 43,80 / 36,70 |
| Z5 · Extracción | `ExtractionZone` | 14,15 / 1,10 / −11,70 | 46,15 / 36,70 |

Los seis `Waypoint*`, los extremos de los dos enlaces y los CSG medidos quedan en el inventario JSON. La cápsula A+B de 2,45 × Ø0,90 m pasa por el vano de servicio de 1,50 × 2,80 m en ambos sentidos y a sesgo. La sonda existente verifica que una cápsula de 2,90 m queda bloqueada. El paso A y el B conservan 2,80 m entre las caras de los muros y techos de 3,60 m. El trazado detallado debe preservar el gálibo de las caras libres al montar utilería y herrajes.

### Conexiones verificadas

| Tramo | Evidencia del prototipo |
|---|---|
| Z0 → Z1 → pasillo A | Extremos alcanzables en la malla manual. La regresión de recorrido abre la puerta de entrada y cruza por física. |
| Recepción ↔ cabina | Ruta de navegación reversible de 10,72 m desde el punto de recepción. Desvío de exploración con vuelta a recepción. |
| A ↔ auxiliar | Ruta reversible de 8,58 m y enlace en el vano. Ramal obligatorio para el canal II. La repisa y el baffle permiten desviarse para evadir y regresar al mismo umbral. |
| A → B y registro oriental | La malla llega al codo y al registro. El recorrido exploratorio usa el registro y vuelve al acceso de Z3. |
| B ↔ Z3 | Extremos alcanzables en ambos sentidos. El recorrido abre `GeneratorDoor` y regresa por el mismo paso. |
| B → Z5 | Con la compuerta abierta, 9,02 m al objetivo de consulta. Cerrada o resellada, la malla devuelve una ruta parcial que acaba 5,30 m antes. Desde cabina y auxiliar se repite el resultado parcial al sellar. |

La malla es manual y los caminos de entrada y generadores cruzan la zona de sus hojas. Sólo Z5 tiene enlace que cambia con la compuerta. La sonda de navegación acredita extremos dentro de 0,20 m. La validez física de las hojas se comprueba al recorrer e interactuar, y el gálibo de A+B se prueba con Jolt. En la escena inspeccionada hay desvíos para explorar y evadir, y un único acceso a Z5. El cotejo debe comprobar si el plano definitivo exige otra conexión y dónde.

## Pruebas repetidas

| Grupo | Resultados | Salida |
|---|---|---:|
| Suite histórica de IA, ritmo, movimiento, navegación y cooperativo | 20/20 resultados de aserción con `failures=0`, en dos ejecuciones. El host de `shutdown-session` imprimió un aviso de ObjectDB y un error de recursos en uso al salir en ambas. El mismo patrón consta en `final-core` del candidato original. | 1 en ambas |
| Audio BD-026 | 6/6, estrés poslimitador −1,8 dBTP. | 0 |
| Campaña y guardado BD-041 | 6/6, con descarga y recuperación. | 0 |
| Vertical Slice BD-043 | 3/3. | 0 |
| Contrato y recorridos BD-044 | 3/3. Directa 23,421 s / 74,42 m. Exploratoria 26,121 s / 88,24 m. | 0 |
| Sonda adicional de conexiones | 15/15. | 0 |
| Arranque y recorrido gráfico guionizado | Forward+ Vulkan en RTX 4060 Laptop. Exploratoria 26,293 s / 88,24 m. | 0 |

`--headless --import` y `--headless --quit` terminaron con cero errores y advertencias. La suite histórica conserva sus pruebas y su criterio de fallo según las líneas de salida. La fuga intermitente del host se registra para el historial cooperativo. INC-09 sigue pendiente de escucha y las mediciones de duración, comprensión y encuentros humanos siguen pendientes de evaluación.

Para reproducir las 38 comprobaciones, usar los cinco comandos de [BD-044](BD-044.md#jugar-y-reproducir). La sonda y la figura se reproducen desde este worktree con un perfil de datos aislado. La figura requiere Matplotlib.

```bash
salida_bd044=$(mktemp -d /tmp/bd044-planta.XXXXXX)
godot --headless --import
env XDG_CONFIG_HOME="$salida_bd044/config" XDG_DATA_HOME="$salida_bd044/data" \
  XDG_CACHE_HOME="$salida_bd044/cache" XDG_STATE_HOME="$salida_bd044/state" \
  godot --headless --script tests/bd044/probe_survey.gd -- "$salida_bd044/planta.json"
python3 tests/bd044/plot_survey.py "$salida_bd044/planta.json" "$salida_bd044/planta.png"
```

[Integración artística y actores](BD-044-INTEGRACION-ARTE.md) · [Evaluación humana](BD-044-EVALUACION-HUMANA.md) · [Interfaz y secuencias BD-045.2](BD-045.2-HANDOFF.md).
