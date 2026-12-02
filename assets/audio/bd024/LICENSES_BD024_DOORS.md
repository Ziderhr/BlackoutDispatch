# Inventario de Licencias y Procedencia — BD-024 (Puertas Metálicas)

Los dos efectos de puerta integrados en *Blackout Dispatch* se rigen por la
[Pixabay Content License](https://pixabay.com/service/terms/). Los WAV de
`props/` se usan como parte de la experiencia audiovisual del juego. Se
retiraron los MP3 de origen y las variantes de puerta BD-023 sin uso del
árbol de BD-026. El historial anterior aún contiene esos archivos. Evitar
publicar ese historial, o distribuir cualquiera de los efectos por separado.

Para reproducir la preparación local, descargar ambas fuentes de sus fichas y
ejecutar `python3 orig/prepare_bd024_doors.py DIRECTORIO_MP3 DIRECTORIO_SALIDA`
desde este directorio. El script requiere FFmpeg y NumPy. Mantener los
directorios de trabajo fuera del repositorio.

| ID en proyecto | Archivo original conservado | Autor | Enlace original | Licencia publicada | Fecha de descarga | Modificaciones aplicadas |
|---|---|---|---|---|---|---|
| `SFX_Door_Metal_Open` | `freesound_community-opening-metal-door-98518.mp3` | **Fabrizio84** (Freesound, publicado vía `freesound_community` en Pixabay) | https://pixabay.com/sound-effects/household-opening-metal-door-98518/ | **Pixabay Content License** (No CC0) | `2026-11-29` | Conversión de MP3 24 kHz estéreo a **WAV PCM 16-bit mono 48 kHz** vía [prepare_bd024_doors.py](orig/prepare_bd024_doors.py); recorte de silencios muertos (`0,420–2,350 s`, duración `1,93 s`), HPF subsónico `30 Hz`, fades (`8 ms / 220 ms`) y ajuste lineal transparente (`+1,10 dB` → `-21,3 LUFS`, `-3,00 dBTP`). |
| `SFX_Door_Metal_Close` | `freesound_community-closing-metal-door-44280.mp3` | **Fabrizio84** (Freesound, publicado vía `freesound_community` en Pixabay) | https://pixabay.com/sound-effects/household-closing-metal-door-44280/ | **Pixabay Content License** (No CC0) | `2026-11-29` | Conversión de MP3 24 kHz estéreo a **WAV PCM 16-bit mono 48 kHz** vía [prepare_bd024_doors.py](orig/prepare_bd024_doors.py); recorte de ruido previo de sala y cola residual (`0,650–3,250 s`, duración `2,60 s`), HPF subsónico `30 Hz`, fades (`10 ms / 260 ms`) y ajuste lineal transparente (`-0,40 dB` → `-20,3 LUFS`, `-3,00 dBTP`). |
