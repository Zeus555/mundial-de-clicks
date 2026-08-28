# Mundial de Clicks · Auto Clicker

[![Licencia MIT](https://img.shields.io/badge/licencia-MIT-blue.svg)](LICENSE)
[![AutoHotkey v1.1](https://img.shields.io/badge/AutoHotkey-v1.1-334455.svg)](#requisitos)
[![Windows 10 y 11](https://img.shields.io/badge/Windows-10%20%C2%B7%2011-0078D4.svg)](#requisitos)

Auto-clicker de escritorio (AutoHotkey v1.1) para el reto **[Mundial de Clicks](https://mucho.click)** de [midudev](https://github.com/midudev/mundial-de-clicks): un *stress-test* público y consentido donde se invita a la comunidad a saturar el sitio a base de clics y superar sus protecciones anti-bot.

Vota de forma continua por una selección (por defecto **Suiza**), resuelve las verificaciones del juego (penalti y "¿qué selección es?") y renueva la sesión cuando el sitio la bloquea — todo por reconocimiento de imagen en pantalla.

> [!NOTE]
> **Alcance.** Ejercicio educativo de automatización de UI y resiliencia web, exclusivo para el reto **público y consentido** de midudev. Automatiza la interfaz como un usuario muy rápido; **no** incluye flooding distribuido ni denegación de servicio, y **no** resuelve CAPTCHAs de terceros. Este alcance también va declarado en la cabecera de `click_suiza.ahk` y en la primera línea de `click_suiza.log`, para que viaje con el script y con el log aunque se separen de este README.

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
| 🎯 **Detección anclada y con caché** | Cada plantilla se recorta a partir de un píxel **distintivo** (saturado y, a ser posible, abundante en la imagen) y solo se busca ese recorte (`*_det.png`), lo que acota la búsqueda de ImageSearch. Un chequeo rápido sobre la posición cacheada cuesta **~10 ms**; el escaneo completo de la ventana cuesta **más de un orden de magnitud más**, y por eso **solo se lanza cuando hace falta** — ver [Cómo funciona](#cómo-funciona). |
| 🥅 **Resuelve las pruebas** | Penalti (tiro entre 3 zonas) y "¿qué selección es?". |
| 🧩 **Aprende las banderas** | La 1ª vez que sale un país lo resuelve por recorrido y **memoriza** el par (línea del reto ↔ bandera correcta); luego lo reconoce y hace **clic directo**. Todo con `ImageSearch` + captura nativa GDI+ (sin OCR). |
| 🔄 **Sesión InPrivate** | Abre una ventana limpia y maximizada; la renueva (sin cookies) al detectar bloqueo. |
| 🛑 **Detección de bloqueo por IP** | Si tras renovar la sesión el contador sigue sin moverse, concluye que es un bloqueo por IP (reabrir tabs no ayuda): avisa y se detiene. |
| 🙋 **Pausa ante Cloudflare** | Si aparece la verificación "No soy un robot", se pausa y avisa; **no la resuelve** (CAPTCHA de terceros). |
| 🧪 **Modo seco** | `--dry-run`: detecta, decide y registra todo en el log **sin emitir ni un clic**. |
| ⏸️ **Controles y log** | Ocho atajos (`ESC`, `F8`, `Shift+F8`, `F9`-`F12`, `Ctrl+Alt+Esc`) y log con tiempos en pantalla y en `click_suiza.log` — ver [Atajos](#atajos). |

---

## Requisitos

- **Windows 10 / 11**
- **[AutoHotkey v1.1](https://www.autohotkey.com/)** 1.1.33+ · *no* compatible con v2 — es la primera causa de que el script no arranque
- **Microsoft Edge** — el reinicio de sesión usa `msedge.exe -inprivate`

> El bot no necesita nada más: la captura de pantalla, los recortes y el hash de zona son GDI+ nativo llamado desde AutoHotkey. (Solo el montaje del video de demo pide [ffmpeg](https://ffmpeg.org/) aparte — ver [Herramientas](#herramientas-tools).)

---

## Estructura

```
├── click_suiza.ahk        Script principal (el clicker)
├── capturar_suiza.ahk     Captura las imágenes de referencia
├── config.ini.ejemplo     Plantilla de configuración (cópiala a config.ini)
├── lib/                   Módulos del clicker (se cargan con #Include al final)
│   ├── gdi.ahk               captura GDI+, hash de zona, recortes y medición
│   ├── deteccion.ahk         ImageSearch anclado (*_det.png) y búsqueda cacheada
│   ├── retos.ahk             penalti y reto "¿qué selección es?"
│   ├── sesion.ahk            ventanas de Edge, InPrivate y reinicio de sesión
│   ├── bandit.ahk            elección de estrategia (epsilon-greedy)
│   └── log.ahk               log a fichero y panel en pantalla
├── docs/
│   ├── demo.mp4              Video de demostración
│   └── demo.gif              Vista previa (para el README)
├── images/                Plantillas de reconocimiento (según pantalla/DPI)
│   ├── suiza_btn.png         celda del país a votar
│   ├── penalti.png           portería del penalti
│   ├── prueba_bandera.png    card completo del reto "¿qué selección es?"
│   └── captura.ini           huella (resolución/DPI) de esas tres plantillas
└── tools/
    ├── banco.ahk             banco de regresión de la detección (sin navegador)
    ├── diagnostico_edge.ahk  lista las ventanas de Edge (debug)
    └── grabar_demo.ahk       graba frames del video demo (área de trabajo)
```

> Se generan solos en ejecución (excluidos en `.gitignore`): `*_det.png`, `*_det.ini`, `*_geo.ini`, `images/aprendidas/`, `ultima_pos.ini`, `click_suiza.log` y `click_suiza.prev.log` (el log rota: la ejecución anterior se conserva) y `tools/banco.log`. `config.ini` también está excluido — es **tuyo**, y el script funciona sin él porque cada valor cae a su defecto.
>
> **`images/captura.ini` es la excepción y sí está versionado.** También lo genera el capturador, pero acompaña a las tres plantillas del repo: guarda la resolución y el DPI con que se tomaron, que es lo que permite el aviso útil al arrancar (ver [Si no encuentra nada](#si-no-encuentra-nada)).

---

## Puesta en marcha

El orden importa: **capturar → validar → ejecutar**.

**1 · Captura las imágenes de referencia.** Abre [mucho.click](https://mucho.click) en Edge **maximizado** y ejecuta `capturar_suiza.ahk`. Marca cada región con dos pulsaciones de `F8` (o con dos clics, pero el clic izquierdo **vota de verdad** y su animación puede quedar horneada en la plantilla):

| Opción | Captura |
|:---:|---|
| `1` | Celda/botón de la selección (Suiza) |
| `2` | Portería del penalti |
| `3` | Card completo del reto de banderas (encabezado + las 3 banderas) |

**2 · Valida.** El propio `capturar_suiza.ahk` busca lo que acaba de guardar y te dice si lo encuentra, además de anotar tu resolución, tamaño de ventana y DPI en `images/captura.ini` (que pasa a describir **tu** equipo; ver [Si no encuentra nada](#si-no-encuentra-nada)). Va subiendo la tolerancia — `*0` en **todo el escritorio virtual**, y luego `*40` y `*90` **acotados a la zona que acabas de marcar** — así que también te dice si casó clavada o por los pelos.

> [!NOTE]
> Dos matices para leer bien ese resultado:
>
> - **No es la misma prueba que hace el bot.** Aquí se busca la **imagen completa** y el bot busca solo su **recorte anclado** (`*_det.png`). Si aquí falla, lo más probable es que la captura esté mal —y por eso no tiene sentido pasar al paso 3 sin mirarlo—, pero un cambio en la página **fuera** del recorte (el contador, una animación) puede tumbar esta comprobación y no al bot. Por eso el aviso de fallo no afirma que el bot tampoco la vaya a encontrar. El tope `*90` está elegido para no ser *más estricto* que el bot, que llega hasta ahí (`tolBoton` 50 + reintento 40).
> - **Las pasadas con tolerancia van acotadas a propósito.** `ImageSearch` con tolerancia compara píxel a píxel, y si el píxel ancla de la plantilla es poco distintivo (el de `suiza_btn.png` es casi negro) medio escritorio entra en la banda y cada candidato dispara la comparación completa: medido en la máquina de referencia, esa misma pasada `*40` sobre la pantalla entera tarda **143 segundos**. Acotada a la zona marcada es inmediata — y es la pregunta correcta, porque la plantilla se acaba de capturar justo ahí.

**3 · Ejecuta el bot.** Con mucho.click abierto en Edge **maximizado**, ejecuta `click_suiza.ahk`. Arranca solo, localiza el botón y gestiona pruebas y bloqueos.

> [!WARNING]
> Mientras el bot corre **te toma el ratón y el foco**: no podrás usar el PC para otra cosa. **`F9` es la válvula** (pausa/reanuda desde cualquier ventana) y `Ctrl+Alt+Esc` lo detiene. Para una primera pasada que no toca nada, arráncalo con [`--dry-run`](#modo-seco---dry-run).

---

## Si no encuentra nada

Casi todos los fallos de un clicker basado en `ImageSearch` son el mismo: **las plantillas de `images/` no son las tuyas**. `ImageSearch` compara píxeles y **no escala las imágenes**, así que una plantilla capturada en otra resolución o a otra escala de Windows simplemente no casa.

- **Las plantillas incluidas en el repo se capturaron en 3840×2160 al 150 % (144 DPI).** Son solo un ejemplo. Si tu pantalla o tu escala son otras, **recaptúralas** con `capturar_suiza.ahk` (paso 1 de arriba). El bot lo avisa en el log al arrancar comparando **resolución y DPI** con la huella de esas plantillas, que viaja versionada en `images/captura.ini`. Se comparan las dos cosas porque AutoHotkey es *DPI-aware*: `A_ScreenWidth` son píxeles físicos y no cambia con la escala, así que la resolución sola no distingue un 4K al 100 % de uno al 150 % — y a distinta escala la página se dibuja a otro tamaño y **ninguna** plantilla casa.
  > **Por qué está versionado ese `.ini`** (y por qué luego te aparecerá como modificado): lo escribe el capturador, pero acompaña a las plantillas del repo. Sin él, en un clon recién hecho el fichero no existe y el aviso solo puede ser el genérico *"las plantillas no traen metadatos"*, nunca el accionable *"capturadas en 3840×2160 y tu pantalla es 1920×1080: NO casarán"* — que es justo para quien clona. En cuanto recaptures, `capturar_suiza.ahk` lo reescribe con **tu** entorno y git lo marcará como modificado: es lo correcto (a partir de ahí compara contra tu equipo). Si prefieres que no aparezca en tus diffs: `git update-index --skip-worktree images/captura.ini`.
- **El juego debe estar maximizado**, tanto al capturar como al ejecutar: el bot abre sus sesiones InPrivate maximizadas y la maquetación del sitio cambia con el ancho de la ventana.
- **Respeta el orden** capturar → validar → ejecutar. La validación del paso 2 es la primera pista para distinguir "la plantilla está mal" de "el bot no la busca donde toca" — con la salvedad de que valida la imagen completa y el bot busca el recorte, así que un fallo ahí es un indicio fuerte, no una sentencia.
- **Borra los derivados si cambiaste de pantalla**: `images/*_det.png`, `images/*_det.ini`, `images/*_geo.ini` y `images/aprendidas/`. Se regeneran solos y son la caché más antigua del sistema.
- **¿Ve el bot la ventana del juego?** Ejecuta [`tools/diagnostico_edge.ahk`](tools/diagnostico_edge.ahk): lista las ventanas de Edge con su título y su `hwnd`. Si la del juego no aparece, el problema es de ventana (perfil, otra instancia, ventana no maximizada), no de plantillas.
- **¿Son las plantillas o es el detector?** `tools/banco.ahk` repinta cada plantilla de `images/` a escala 1:1 y le pasa por encima el **mismo** código de detección que usa el bot, sin abrir Edge ni esperar a que salga un reto. Si el banco encuentra la plantilla y el bot no, el problema está en la ventana o en la escala, no en la imagen.
- **Lee `click_suiza.log`.** Cada fase, cada búsqueda fallida y cada aviso de entorno quedan ahí con su marca de tiempo, y el fichero **siempre** lo recibe todo (`nivelLog` solo decide si el diagnóstico se ve además en el panel de pantalla). El log **rota**: la ejecución anterior queda en `click_suiza.prev.log`, así que no la pierdes al reintentar.
- **Arráncalo con [`--dry-run`](#modo-seco---dry-run)** para depurar la detección sin emitir un solo clic.
- **Fuérzalo a mano con los [atajos](#atajos)**: `F10` fuerza un re-escaneo completo e invalida las cachés de posición; si el botón está a la vista pero el bot no lo reconoce, `F8` (dos pulsaciones: esquina superior-izquierda y esquina inferior-derecha, con `Shift+F8` para cancelar a medias) lo marca a mano y el bot sigue trabajando sin plantilla; `F12` vuelca las estadísticas al log; `F11` alterna el auto-ajuste. Recuerda que `ESC`, `F8`, `Shift+F8` y `F10`-`F12` **solo responden con Edge en primer plano**: si no pasa nada al pulsarlos, es que el foco está en otra ventana.
- Si nada de lo anterior lo arregla, abre un issue con la plantilla **"No detecta"**: pide exactamente los cinco datos con los que se puede diagnosticar sin ida y vuelta.

> [!WARNING]
> Depurar esto no es como depurar un programa normal: el bot **te toma el ratón y el foco** mientras corre — mueve el puntero él mismo y devuelve Edge al primer plano cada vuelta —, así que no puedes ir probando cosas en el PC a la vez. Ten a mano las dos salidas **globales**, que funcionan aunque el foco esté en otra ventana: **`F9`** pausa y reanuda, y **`Ctrl+Alt+Esc`** lo detiene.

---

## Atajos

`ESC`, `F8`, `Shift+F8` y `F10`-`F12` funcionan **solo con Edge activo**: si fueran globales, `F12` le robaría DevTools a cualquier navegador y `F10` el menú a cualquier aplicación.

| Atajo | Ámbito | Acción |
|---|---|---|
| `ESC` | Edge activo | Detiene y cierra. |
| `Ctrl+Alt+Esc` | **Global** | Igual, desde cualquier ventana. |
| `F9` | **Global** | Pausa / reanuda. Es la válvula para recuperar el PC. |
| `F8` | Edge activo | Re-marca el botón a mano, con **dos** pulsaciones (esquina superior-izquierda y esquina inferior-derecha). La primera esquina **caduca a los 20 s** —así una pulsación olvidada no se empareja con otra de minutos después— y las dos tienen que estar separadas al menos 20 px. Una vez marcado manda tu marca: el bot **deja de reubicar el botón por imagen**. |
| `Shift+F8` | Edge activo | Cancela un marcado a medias (con la esquina 1/2 ya fijada). |
| `F10` | Edge activo | Fuerza un re-escaneo completo e invalida las cachés de posición (retos **y** botón). |
| `F11` | Edge activo | Alterna el auto-ajuste. |
| `F12` | Edge activo | Vuelca las estadísticas al log (clics, índice por estrategia, banderas aprendidas, reinicios). |

En `tools/grabar_demo.ahk` la salida es **`F6`** (y `F7` graba / para): `ESC` está reservado para el bot, que suele correr a la vez.

---

## Modo seco (`--dry-run`)

```
AutoHotkeyU64.exe click_suiza.ahk --dry-run
```

El bot hace **todo** menos clicar: localiza el botón, muestrea, detecta penaltis y retos de banderas, decide qué haría y lo registra en el log y en el panel (`MODO SECO`). Es la forma de comprobar que tus plantillas casan y que la detección funciona sin emitir un solo clic al sitio. `-n` es el alias corto.

---

## Configuración

Todos los parámetros se pueden sobreescribir desde un `config.ini` junto al script. **Copia [`config.ini.ejemplo`](config.ini.ejemplo) a `config.ini`** y edita lo que quieras: cada clave que falte (o el fichero entero) cae a su valor por defecto, así que el arranque sigue siendo inmediato y sin interacción. El script nunca escribe `config.ini`; los defectos viven en el bloque `CONFIGURACION` de `click_suiza.ahk`.

Los más útiles:

| Sección | Parámetro | Def. | Descripción |
|---|---|:---:|---|
| `[clicks]` | `paisObjetivo` | `Suiza` | Selección a votar (solo rótulo en pantalla). |
| `[clicks]` | `intraClick` | `35` | ms entre clics dentro de una ráfaga. |
| `[clicks]` | `jitterPct` | `35` | Variación aleatoria de los tiempos (%). |
| `[clicks]` | `tolBoton` | `50` | Tolerancia de ImageSearch del botón (0-255). |
| `[clicks]` | `maxClicksTotal` | `0` | Tope de clics (`0` = infinito). |
| `[autoajuste]` | `autoAjuste` | `true` | Activa el auto-ajuste adaptativo de estrategia. |
| `[autoajuste]` | `ventanaEvalMs` | `30000` | **ms** por ventana de evaluación (antes se medía en clics). |
| `[autoajuste]` | `epsilonExplor` | `0.25` | Probabilidad inicial de explorar otra estrategia (decae). |
| `[bloqueo]` | `clicksPorCheck` | `100` | Clics entre cada comparación del recorte de la etiqueta. |
| `[bloqueo]` | `tolCrop` | `15` | Tolerancia de esa comparación (0 = idéntico). |
| `[bloqueo]` | `maxResetsBloqueo` | `2` | Reinicios de sesión a intentar; si sigue congelado → bloqueo por IP y sale. |
| `[banderas]` | `maxAprendidas` | `0` | Tope de pares aprendidos (`0` = sin tope). |
| `[sesion]` | `resetActivo` | `true` | Gestión de sesión InPrivate (reinicio al bloquear). |
| `[interfaz]` | `nivelLog` | `info` | Detalle del **panel** en pantalla: `info` (solo lo importante) o `debug` (también el diagnóstico). El fichero recibe todo siempre. |

> Las pruebas de penalti y banderas tienen sus propios parámetros (`tolPenalti`, `esperaPenalti`, `tolBandera`, `maxIntentosBandera`, …). Están todos, con su comentario, en `config.ini.ejemplo`.

---

## Cómo funciona

**Reconocimiento anclado.** Para cada plantilla se genera un recorte anclado en un píxel **distintivo** —saturado y, a ser posible, abundante dentro de la imagen— (`*_det.png` + desfase en `.ini`); así ImageSearch descarta casi toda la pantalla en el primer píxel comparado. Lo distintivo que sea ese píxel es lo que decide el coste de la búsqueda, y `tools/banco.ahk` lo dice por plantilla en su log (`ancla RGB(...) saturacion N -> ...`).

**Cuándo se escanea la pantalla entera.** Lo caro no es *una* búsqueda: son **dos por iteración** (penalti y quiz) haya reto o no. Medido en una sesión real, el chequeo rápido sobre la mini-región cacheada cuesta **~10 ms** y el escaneo completo **acertó 0 de 262 veces**: los 6 retos que aparecieron los cazó el chequeo rápido. Y el escaneo completo cuesta **más de un orden de magnitud más** que ese chequeo cacheado. Por eso va **condicionado**: solo se lanza si el contador lleva rato quieto (6 muestras seguidas sin cambio), si el auto-ajuste está apagado (sin él no hay señal de quietud), cada 40 vueltas como red de seguridad, o si lo pides con `F10`. El resto del tiempo se dedica a clicar.

> [!NOTE]
> **Honestidad sobre esas cifras.** Aquí se publicaban tres números concretos (~450 ms penalti, ~160 ms quiz, ~420 ms botón), medidos en una sesión real con el anclaje anterior. Como el anclaje ha cambiado y esa cifra **no está re-medida en sesión**, este README ya no afirma ninguna: lo que se sostiene es el orden de magnitud (~10 ms el chequeo cacheado, cientos de ms el escaneo completo).
>
> Y conviene desmontar una explicación que parecía obvia y **no resiste la medición**: se atribuyó esa diferencia de 450 vs 160 ms al color del píxel ancla (blanco contra saturado). Midiendo el mismo recorte de 160×36 de `penalti.png` sobre el escritorio completo, 5 repeticiones cada uno:
>
> | ancla | color | media |
> |---|---|---:|
> | marco de la portería (estable) | `RGB(244,246,248)` | **200 ms** |
> | guante (saturado, pero **se mueve**) | `RGB(128,71,175)` | **194 ms** |
> | campo verde (oscuro) | `RGB(15,60,35)` | **15 259 ms** |
>
> O sea: entre un ancla casi blanca y una saturada hay un **3 %**, no un factor de tres. Lo que sí es catastrófico es un ancla **oscura**, y tiene sentido — mucho.click es una página **oscura**, así que un píxel oscuro no descarta nada. La regla útil no es "saturado", es **"raro en lo que haya en pantalla"**, y eso depende del sitio.
>
> Por eso el criterio de anclaje prioriza **estabilidad** sobre saturación cuando hay conflicto: en `penalti.png` los únicos píxeles saturados están en el **guante del portero**, que es justo lo que se anima durante la prueba. Anclar ahí haría la detección intermitente a cambio de un 3 % de velocidad. Se ancla en el marco de la portería.
>
> Y una advertencia sobre el único número que **sí** puedes reproducir tú: el de `tools/banco.ahk`. En la máquina de referencia (3840×2160, 144 DPI) encuentra las tres plantillas (**3 ok, 0 fallos**) y anota tiempos de `0`–`15 ms`, pero eso **no es una medida fina**: `A_TickCount` avanza a saltos de ~16 ms, así que ese `0` solo significa "menos de un tick". Y aunque lo fuera, **no sería comparable** con el escaneo del bot: el banco repinta la plantilla y busca en una **región acotada** a su tamaño más 20 px por lado, no en la ventana entera. Sirve para comprobar que el recorte se genera, que se encuentra y qué saturación tiene su ancla — no para estimar el coste del escaneo, que crece con el **área** de la región y con lo **poco distintivo** que sea ese píxel ancla frente a lo que haya en pantalla en ese momento.

**Auto-ajuste (medición local).** El conteo exacto no es accesible por HTTP (Cloudflare responde `403` fuera del navegador), así que la efectividad se mide **localmente**: se muestrea por *checksum* GDI la zona donde se anima la etiqueta "+1 xN". La puntuación es `clics/s × fracción de tiempo con animación`, invariante a la densidad de muestreo. Cada `ventanaEvalMs` (30 s) se cierra la ventana de evaluación y un bandit *epsilon-greedy*, con epsilon decreciente, explota la mejor ráfaga.

**Detección de bloqueo (por congelamiento).** Independiente del auto-ajuste, cada `clicksPorCheck` (100) clics el bot toma —justo tras una ráfaga, con la etiqueta recién dibujada— un recorte de la zona de la etiqueta "+1 xN" y lo compara (`ImageSearch`, tolerancia `tolCrop`) contra el del periodo anterior. Si sale **idéntico dos veces seguidas**, el contador no cambió = **congelado** = bloqueo. Exigir persistencia evita el falso positivo de un único chequeo sobre una zona mayoritariamente estática.

**Pruebas antes que bloqueo.** Un penalti o el quiz también congelan el contador. Por eso, si el recorte sale congelado, primero se comprueba y **resuelve** cualquier prueba en pantalla; solo si no hay prueba se concluye bloqueo real y se **renueva la sesión** en una ventana InPrivate limpia (sin cerrar tus ventanas normales).

**Bloqueo por cookies vs. por IP.** Una sesión InPrivate nueva resuelve el bloqueo *por cookies*. El **bloqueo por IP** (temporal, ~1 h) es distinto: reabrir tabs o reejecutar no ayuda. Por eso, al detectar congelamiento el bot **reinicia la sesión** (`maxResetsBloqueo`, por defecto 2 intentos); si tras esos reinicios la etiqueta **sigue congelada**, concluye bloqueo por IP, muestra un aviso y **se detiene** (cambiar la IP queda fuera del alcance de esta versión de demostración). Una recuperación sostenida (2 chequeos con cambio) limpia el contador, por si el reinicio sí resolvió un bloqueo por cookies.

**Aprendizaje del reto de banderas.** El reto muestra "Toca la bandera de X" con 3 banderas barajadas. Sin leer el texto (nada de OCR), el bot usa la **imagen de esa línea** como clave: si ya la conoce (`ImageSearch` contra las aprendidas), localiza su bandera entre los 3 slots y hace clic directo. Si no, la resuelve por recorrido —un clic errado solo hace *shake*, no re-baraja— y al acertar **guarda el par** (línea ↔ bandera del slot ganador) capturando la pantalla con GDI+. A partir de ahí lo normal es **acertar al primer clic**; si el reconocimiento falla (repintado, animación a medias, la línea con otro aspecto), cae al **recorrido secuencial** de siempre y sigue funcionando. Un par que falle **dos veces seguidas** se borra solo y se vuelve a aprender (un acierto reinicia la cuenta). No hay tope fijo de países: `maxAprendidas` es configurable y vale `0` (sin tope) por defecto. Los pares viven en `images/aprendidas/` (regenerables, en `.gitignore`).

**Cloudflare.** Tras un reinicio, el sitio puede mostrar la verificación "No soy un robot". El bot la **detecta, se pausa y te avisa** para que des ese clic, y continúa solo al reaparecer el botón. No automatiza ese CAPTCHA.

> [!TIP]
> **Nota para quien quiera optimizar.** Cambiar `Click` por `SendInput` o `ControlClick` es una vía muerta, y está medido: de los ~118 ms que cuesta un clic completo, el comando `Click` en sí son **0,002 ms**. El presupuesto está en el `Sleep` entre clics (`intraClick`), en el muestreo del hash y en los escaneos, no en la emisión del evento.

---

## Herramientas (`tools/`)

- **`banco.ahk`** — banco de regresión de la **detección**, sin navegador. Pinta cada plantilla de `images/` a escala 1:1 en una ventana sin bordes y ejecuta contra ella el mismo código que usa el bot (`PrepararRecorte`, `DetectarPlantilla`): comprueba que el recorte anclado se genera, dónde cae el píxel ancla y si la plantilla se encuentra en la posición exacta en que se pintó. Deja el resultado en `tools/banco.log`.
- **`diagnostico_edge.ahk`** — lista los títulos de las ventanas de Edge; el primer sitio donde mirar si el bot no encuentra la del juego.
- **`grabar_demo.ahk`** — grabador de demo nativo (GDI+): captura el **área de trabajo** (sin la barra de tareas) a resolución nativa y la reduce a ~1080p limpia, sin la pixelación de un grabador común, y **superpone un rótulo con la fase actual** (Votando / Reto de banderas RECONOCIDA o aprendiendo / Penalti / Renovando sesión / Bloqueo por IP…). Ejecútalo **junto** con `click_suiza.ahk` (que publica la fase en un archivo temporal que el grabador lee):
  - `F7` inicia / detiene la grabación (frames PNG en `demo_frames/`).
  - `F6` sale y escribe `demo_frames/montar.bat`. *(Antes era `ESC`, que chocaba con la salida del bot.)*
  - Ejecuta `demo_frames/montar.bat` (requiere **[ffmpeg](https://ffmpeg.org/)** en el PATH). Genera **los dos** ficheros: `demo.mp4` (H.264, `anchoSalida` px, ~8 fps) y `demo.gif` (`anchoGif` px, `fpsGif`, con paleta en dos pasadas — `palettegen` + `paletteuse` — que es lo que evita el bandeado de color típico de un GIF). Los cuatro parámetros están al inicio del script, junto a `intervaloMs`.
  - `demo_frames/` está en `.gitignore`: para publicar, copia los dos ficheros a `docs/` (en **minúscula**, que es como está en el repo — GitHub sí distingue mayúsculas). El README muestra `docs/demo.gif`.
  - Pon `panelInvisibleParaCaptura` en `false` antes de grabar, o el panel de log no saldrá en el video.

---

## Licencia

[MIT](LICENSE) © 2026 Ariel Mairena

Software con fines **educativos y de investigación**: es un ejercicio de automatización de UI sobre el reto **público y consentido** de midudev, sin flooding distribuido ni denegación de servicio, y sin resolver CAPTCHAs de terceros. Úsalo bajo tu responsabilidad y respeta los términos de cualquier sitio con el que interactúes.
