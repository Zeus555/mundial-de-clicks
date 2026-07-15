# Mundial de Clicks · Auto Clicker

Auto-clicker de escritorio (AutoHotkey v1.1) para el reto **[Mundial de Clicks](https://mucho.click)** de [midudev](https://github.com/midudev/mundial-de-clicks): un *stress-test* público y consentido donde se invita a la comunidad a saturar el sitio a base de clics y superar sus protecciones anti-bot.

Vota de forma continua por una selección (por defecto **Suiza**), resuelve las verificaciones del juego (penalti y "¿qué selección es?") y renueva la sesión cuando el sitio la bloquea — todo por reconocimiento de imagen en pantalla.

> [!NOTE]
> **Alcance.** Ejercicio educativo de automatización de UI y resiliencia web, exclusivo para el reto abierto de midudev. Automatiza la interfaz como un usuario muy rápido; **no** incluye flooding distribuido ni denegación de servicio, y **no** resuelve CAPTCHAs de terceros.

---

## Demo

![Demostración del auto-clicker en mucho.click](docs/demo.gif)

*Vista previa acelerada (×5): el bot vota por Suiza sin descanso, resuelve los retos de banderas y penalti y renueva la sesión — con el rótulo de la fase actual superpuesto.*

▶️ **[Ver el video completo (MP4)](docs/demo.mp4)** · **[También en YouTube](https://www.youtube.com/watch?v=4iS9lwZinyY)**

> Para grabar tu propia demo, usa `tools/grabar_demo.ahk` (captura el área de trabajo a resolución nativa, sin la barra de tareas) y ensámblala con ffmpeg — ver [Herramientas](#herramientas-tools).

---

## Características

| | |
|---|---|
| ⚡ **Clics humanizados** | Posición e intervalo aleatorios dentro del botón. |
| 🧠 **Auto-ajuste adaptativo** | Prueba ráfagas corta / media / larga (1-4, 20-30, 50-70 clics) y explota la más efectiva con un bandit *epsilon-greedy*. |
| 🎯 **Detección en milisegundos** | Cada plantilla se ancla en su primer píxel distintivo (`*_det.png`), acotando la búsqueda de ImageSearch. |
| 🥅 **Resuelve las pruebas** | Penalti (tiro entre 3 zonas) y "¿qué selección es?". |
| 🧩 **Aprende las banderas** | La 1ª vez que sale un país lo resuelve por recorrido y **memoriza** el par (línea del reto ↔ bandera correcta); luego lo reconoce y hace **clic directo**. Todo con `ImageSearch` + captura nativa GDI+ (sin OCR). |
| 🔄 **Sesión InPrivate** | Abre una ventana limpia y maximizada; la renueva (sin cookies) al detectar bloqueo. |
| 🛑 **Detección de bloqueo por IP** | Si tras renovar la sesión el contador sigue sin moverse, concluye que es un bloqueo por IP (reabrir tabs no ayuda): avisa y se detiene. |
| 🙋 **Pausa ante Cloudflare** | Si aparece la verificación "No soy un robot", se pausa y avisa; **no la resuelve** (CAPTCHA de terceros). |
| ⏸️ **Controles y log** | `ESC` detiene · `F9` pausa/reanuda · log con tiempos en pantalla y en `click_suiza.log`. |

---

## Requisitos

- **Windows 10 / 11**
- **[AutoHotkey v1.1](https://www.autohotkey.com/)** 1.1.33+ · *no* compatible con v2
- **Microsoft Edge** — el reinicio de sesión usa `msedge.exe -inprivate`
- **PowerShell** (incluido en Windows) — captura de imágenes *DPI-aware*

---

## Estructura

```
├── click_suiza.ahk       Script principal (el clicker)
├── capturar_suiza.ahk    Captura las imágenes de referencia
├── docs/
│   ├── demo.mp4             Video de demostración
│   └── demo.gif             Vista previa (para el README)
├── images/               Plantillas de reconocimiento (según pantalla/DPI)
│   ├── suiza_btn.png        celda del país a votar
│   ├── penalti.png          portería del penalti
│   └── prueba_bandera.png   card completo del reto "¿qué selección es?"
└── tools/
    ├── medir_slots.ps1      calibra las 3 banderas del quiz
    ├── diagnostico_edge.ahk lista las ventanas de Edge (debug)
    └── grabar_demo.ahk      graba frames del video demo (área de trabajo)
```

> `*_det.*`, `*_geo.ini`, `ultima_pos.ini` y `click_suiza.log` se generan solos en ejecución (excluidos en `.gitignore`).

---

## Puesta en marcha

**1 · Captura las imágenes de referencia.** Abre [mucho.click](https://mucho.click) en Edge **maximizado** y ejecuta `capturar_suiza.ahk`. Marca cada región con dos clics (o `F8`):

| Opción | Captura |
|:---:|---|
| `1` | Celda/botón de la selección (Suiza) |
| `2` | Portería del penalti |
| `3` | Card completo del reto de banderas (encabezado + las 3 banderas) |
| `5` | Pantalla de bloqueo *(opcional)* |

> [!IMPORTANT]
> Las plantillas dependen de tu **resolución y escala**, y deben capturarse con la ventana **maximizada** (el bot abre las sesiones InPrivate maximizadas). Las imágenes incluidas son solo de ejemplo: recaptúralas en tu equipo.

**2 · Ejecuta el bot.** Con mucho.click abierto en Edge, ejecuta `click_suiza.ahk`. Arranca solo, localiza el botón y gestiona pruebas y bloqueos. `ESC` para salir, `F9` para pausar.

---

## Configuración

Parámetros al inicio de `click_suiza.ahk` (bloque `CONFIGURACION`):

| Parámetro | Def. | Descripción |
|---|:---:|---|
| `paisObjetivo` | `"Suiza"` | Selección a votar (rótulo en pantalla). |
| `autoAjuste` | `true` | Activa el auto-ajuste adaptativo de estrategia. |
| `ventanaEval` | `300` | Clics por ventana de evaluación. |
| `epsilonExplor` | `0.25` | Probabilidad de explorar otra estrategia. |
| `intraClick` | `35` | ms entre clics dentro de una ráfaga. |
| `jitterPct` | `35` | Variación aleatoria de los tiempos (%). |
| `clicksPorCheck` | `100` | Clics entre cada comparación del recorte de la etiqueta. |
| `tolCrop` | `15` | Tolerancia de la comparación del recorte (0 = idéntico). |
| `tolerance` | `50` | Tolerancia de ImageSearch (0–255). |
| `resetActivo` | `true` | Gestión de sesión InPrivate (reinicio al bloquear). |
| `maxResetsBloqueo` | `1` | Reinicios de sesión a intentar; si sigue congelado → bloqueo por IP y sale. |
| `maxClicksTotal` | `0` | Tope de clics (`0` = infinito). |

> Las pruebas de penalti y banderas tienen sus propios parámetros (`tolPenalti`, `esperaPenalti`, `tolBandera`, …) en el mismo bloque.

---

## Cómo funciona

**Reconocimiento rápido.** Para cada plantilla se genera un recorte anclado en su primer píxel distintivo (`*_det.png` + desfase en `.ini`); así ImageSearch descarta casi toda la pantalla en el primer píxel y la búsqueda toma milisegundos.

**Auto-ajuste (medición local).** El conteo exacto no es accesible por HTTP (Cloudflare responde `403` fuera del navegador), así que la efectividad se mide **localmente**: se muestrea por *checksum* GDI la zona donde se anima la etiqueta "+1 xN". Más actividad = más clics contabilizados. Cada `ventanaEval` clics se compara la ráfaga en uso y un bandit *epsilon-greedy* explota la mejor.

**Detección de bloqueo (por congelamiento).** Independiente del auto-ajuste, cada `clicksPorCheck` (100) clics el bot toma —justo tras una ráfaga, con la etiqueta recién dibujada— un recorte de la zona de la etiqueta "+1 xN" y lo compara (`ImageSearch`, tolerancia `tolCrop`) contra el del periodo anterior. Si es **idéntico**, el contador no cambió = **congelado** = bloqueo. Es más rápido y directo que medir un ratio de actividad.

**Pruebas antes que bloqueo.** Un penalti o el quiz también congelan el contador. Por eso, si el recorte sale congelado, primero se comprueba y **resuelve** cualquier prueba en pantalla; solo si no hay prueba se concluye bloqueo real y se **renueva la sesión** en una ventana InPrivate limpia (sin cerrar tus ventanas normales).

**Bloqueo por cookies vs. por IP.** Una sesión InPrivate nueva resuelve el bloqueo *por cookies*. El **bloqueo por IP** (temporal, ~1 h) es distinto: reabrir tabs o reejecutar no ayuda. Por eso, al detectar congelamiento el bot **reinicia la sesión** (`maxResetsBloqueo`, por defecto 1 intento); si tras ese reinicio la etiqueta **sigue congelada**, concluye bloqueo por IP, muestra un aviso y **se detiene** (cambiar la IP queda fuera del alcance de esta versión de demostración). Una recuperación sostenida (2 chequeos con cambio) limpia el contador, por si el reinicio sí resolvió un bloqueo por cookies.

**Aprendizaje del reto de banderas.** El reto muestra "Toca la bandera de X" con 3 banderas barajadas. Sin leer el texto (nada de OCR), el bot usa la **imagen de esa línea** como clave: si ya la conoce (`ImageSearch` contra las aprendidas), localiza su bandera entre los 3 slots y hace clic directo. Si no, la resuelve por recorrido —un clic errado solo hace *shake*, no re-baraja— y al acertar **guarda el par** (línea ↔ bandera del slot ganador) capturando la pantalla con GDI+. Tras ver los 16 países, siempre acierta al primer clic. Los pares viven en `images/aprendidas/` (regenerables, en `.gitignore`).

**Cloudflare.** Tras un reinicio, el sitio puede mostrar la verificación "No soy un robot". El bot la **detecta, se pausa y te avisa** para que des ese clic, y continúa solo al reaparecer el botón. No automatiza ese CAPTCHA.

---

## Herramientas (`tools/`)

- **`medir_slots.ps1`** — calibra la fila y las tres columnas de las banderas del quiz (genera `prueba_bandera_geo.ini`); lo invoca el script automáticamente.
- **`diagnostico_edge.ahk`** — lista los títulos de las ventanas de Edge; útil si no encuentra la del juego.
- **`grabar_demo.ahk`** — grabador de demo nativo (GDI+): captura el **área de trabajo** (sin la barra de tareas) a resolución nativa y la reduce a ~1080p limpia, sin la pixelación de un grabador común, y **superpone un rótulo con la fase actual** (Votando / Reto de banderas RECONOCIDA o aprendiendo / Penalti / Renovando sesión / Bloqueo por IP…). Ejecútalo **junto** con `click_suiza.ahk` (que publica la fase en un archivo temporal que el grabador lee):
  - `F7` inicia / detiene la grabación (frames PNG en `demo_frames/`).
  - `ESC` sale y escribe `demo_frames/montar.bat`.
  - Ejecuta `demo_frames/montar.bat` (requiere **[ffmpeg](https://ffmpeg.org/)** en el PATH) para ensamblar `demo.mp4` (H.264, ~8 fps). Ajusta `anchoSalida`/`intervaloMs` al inicio del script.

---

## Licencia

[MIT](LICENSE) © 2026 Ariel Mairena

Software con fines **educativos y de investigación**, para uso exclusivo dentro del reto público y consentido de midudev. Úsalo bajo tu responsabilidad y respeta los términos de cualquier sitio con el que interactúes.
