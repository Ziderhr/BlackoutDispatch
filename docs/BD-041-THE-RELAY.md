# Entrega dimensional a Antigravity · The Relay A+B

Referencia técnica de Codex para BD-039 y BD-041. Evidencia de los laboratorios BD-035 y BD-038. Motor Godot 4.7.2 Forward+ con Jolt.

| Elemento | Contrato para el blockout |
| --- | --- |
| Proxy de The Relay | Cápsula de 2,45 m de alto y Ø0,90 m. Centro Y=1,225 m. Raíz unitaria con pies en origen, −Z frontal en Godot. |
| Pasillos y techos | 2,80 m entre colisiones laterales. 3,60 m hasta la cara inferior del techo. Verificar giros de 90° y 180° con puertas y utilería. |
| Entrada principal | 2,00 × 2,80 m libres. |
| Generadores, Oficina y ductos transitables | 1,50 × 2,80 m libres como partida. Verificar toda la trayectoria oblicua con herrajes y hoja en movimiento. Los ductos usados como punto de aparición pueden usar otra sección si el actor jamás cruza físicamente el hueco. |
| Navegación | Mantener `NavigationAgent3D`. Para horneado, empezar con la envolvente del cuerpo y validar erosión, paso libre vertical, uniones, extremos parciales y puertas. En la malla de rectángulos manual el gálibo se comprueba mediante física. |

**Entrega de arte.** GLB y escena de inspección con `EyeAnchor`, `CoreAnchor`, `LeftFoot` y `RightFoot` o un mapeo explícito. Entregar mínimos y máximos XYZ y volumen barrido por clip y transición, con resolución temporal. Incluir acecho, caminar, búsqueda, persecución, ataque, retirada y giros. Documentar root motion, zancada y contactos. La locomoción queda gobernada por el cuerpo y la navegación. Mantener como referencia el rayo de percepción actual a Y=1,65 m hasta medir el efecto de reubicarlo en el rig.

**Evidencia.** La cápsula activa atravesó el codo y el acceso de Generadores en ambos sentidos en 4,77 s y 4,75 s. El ensayo acredita el proxy de colisión. El rig y sus clips deben acreditar su propia envolvente. Revisar los márgenes con linterna, colisiones Jolt, puerta abierta, cerrada e invirtiéndose, y retirada visible y fuera de vista.

[Contrato completo BD-038](BD-038-CONTRATOS.md)
