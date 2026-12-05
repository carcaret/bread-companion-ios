# Guía para continuar (sesión del 4–5 dic 2026)

Para otra instancia de Claude sin contexto. No es un plan: es lo que hay que saber para seguir sin romper nada ni volver a preguntar lo ya decidido. **Fichero temporal**: el usuario lo borrará. Lo técnico estable está en `CLAUDE.md` y en el diseño (`docs/superpowers/specs/2026-12-04-app-pan-design.md`): léelos primero; aquí va lo que no está ahí o lo que cuesta encontrar.

## Qué es

App nativa de iOS (SwiftUI, iOS 26, Swift 6) para planificar y seguir horneadas de pan, gemela de `carcaret/gym-companion-ios`. Repo público `carcaret/bread-companion-ios`. El usuario hace pan en casa (Madrid) con experiencia y apuntes de un taller (Ibán Yarza). La app está instalada en su **iPhone Air** (su único dispositivo) y ya la ha probado.

## Cómo quiere el usuario que se trabaje

- **Español de España, respuestas cortas**: veredicto arriba, tablas o viñetas, sin párrafos largos ni jerga. Se enfada si no entiende un mensaje («no he entendido nada»): explica lo técnico en palabras de usuario, con lo que nota él.
- **Autonomía**: no quiere aprobar nada salvo lo importante. Rama y PR por cambio, CI en verde, revisar y **fusionar sin preguntar**. Pregunta solo decisiones de producto que no se deducen, de una en una.
- **Todo en local, un solo push al final** (lo pidió muy enfadado tras horas de esperas al CI): el paquete con `Packages/BreadCore/test.sh` (Docker) y la app con Xcode local (`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`, simulador «iPhone Air», **todos** los tests de interfaz en verde) antes de subir. El CI de GitHub es la comprobación final, no la herramienta de iterar. Nada del proyecto puede depender de Xcode en el Mac.
- **Ramas `master`, nunca `main`**, en todos sus repos (`gh repo create` crea `main`: renombrar al momento).
- **Nunca push directo a `master`** (un hook lo bloquea): rama + PR.
- **Un test no se borra ni se debilita sin su aprobación.** Cambiar el escenario de un test para que siga probando lo mismo está bien si se explica.
- El usuario **sigue el plan y nunca decide un cambio**: la app elige un solo plan con reglas fijas y se ajusta sola con las respuestas a los controles (Sí / Todavía no / Se ha pasado). No ofrecer opciones de replanificar en la interfaz.
- Cuestionar su criterio cuando no sea correcto (lo agradece), pero con una recomendación clara.
- Cambios que tocan datos (sincronización, formato del fichero): **revisión adversaria antes de fusionar** buscando pérdida de datos. Encontró fallos reales en la PR #7.

## Estado (5 dic 2026, ~18:15)

| Pieza | Estado |
|---|---|
| Motor (planificador, horneada, aprendizaje) | PR #1, fusionada |
| App (Hoy, Nuevo plan, Masas madre, Historial, Guía, Ajustes, accesibilidad) | PR #2–#3 |
| Icono (pan de molde), alarmas AlarmKit, CI en 3 partes + gate | PR #5 |
| Live Activity (pantalla de bloqueo y Dynamic Island) | PR #6 |
| Copia de los datos en GitHub (`carcaret/bread-data`, privado) | PR #7 (+ arreglos de la revisión) y #8 (rama `master`) |
| Arreglos de la primera prueba en el iPhone | PR #9 |
| **Recipiente en cada plan + horno con luz** | **PR #10, abierta, CI en rojo** (ver abajo) |
| `ios-signer` en el NAS para varias apps | `carcaret/home-nas` PR #1, fusionada y desplegada (la app ya llega al iPhone) |
| Gym: la sincronización no pisa GitHub | `gym-companion-ios` PR #121, fusionada (Build 328) |

Última release publicada del pan: **Build 39** (PR #9). La instala sola el NAS.

## En curso: PR #10 (rama `recipiente`)

Lo hace un subagente en `/Users/ccarboet/git/bread-companion-ios` (puede tener cambios sin commit; mira `git status` antes de tocar nada).

- **Recipiente** (decidido por el usuario): en «Nuevo plan › Fermento y cantidad» se elige **Suelto / Molde / Olla**. Trigo: suelto por defecto, molde y olla; centeno: solo molde. Cuántas piezas caben a la vez: olla = nº de ollas (Ajustes, 1), molde = nº de moldes (2–3), **suelto = «Panes sueltos a la vez», nuevo, 2**. Si no caben, por tandas y la que espera a la nevera. **Peso máximo por pieza: suelto 1 kg, molde 700 g, olla 2 kg** (se puede poner menos; al cambiar de recipiente se recorta). Un `bread-data.json` v1 sin recipiente toma el de la receta (el test del fichero v1 no se toca).
- **Tiempos de horno de suelto y molde para el trigo**: son **propuesta**, no vienen de sus hojas. Hay que enseñárselos al usuario para que los corrija.
- **Horno apagado con la luz** (`Place.ovenLight`, 27 °C en Ajustes): hoy solo para la primera fermentación. La PR lo amplía al **segundo refresco** (el de víspera, ~12 h, nunca) y a la **fermentación final**, con la regla del precalentado (la masa sale a la encimera antes de encender el horno). Un tarro y un bol caben a la vez; nada dentro mientras se precalienta. En «¿Cuándo?», la temperatura del horno con luz y un interruptor «Puedo usar el horno con la luz».
- **El fallo del CI**: `PlannerTests` «casa a 12 °C y a 31 °C: hay plan o noFit, en menos de 2 s» tarda 2,5 s en el runner de Linux. Más opciones (recipientes, horno con luz) multiplican las combinaciones del planificador. El arreglo correcto es podar combinaciones, **no subir el límite** (sería debilitar un test; además es lo que espera en el iPhone al abrir «Tu plan»).
- Al terminar: revisar, fusionar, y darle al usuario los tiempos de horno propuestos.

## Decisiones de producto que no están claras en otro sitio

- **Refrescos**: cuántos depende del estado de la masa madre (gramos y fecha del último refresco). Al añadir una masa madre, la fecha por defecto es hoy, y entonces sale un solo refresco; el usuario lo entiende y pidió **no tocar ese valor por defecto**. Al «Terminar» un pan, la masa madre se actualiza sola (gramos de reserva y fecha del último refresco); al «Cancelar», no.
- **Masa pasada en un hueco**: una espera fuera de la nevera que, por un hueco (dormir, trabajo), se alarga más de un 25 % se descarta (conflicto `overfermentsInGap`). Por eso «Nuevo plan» dice más a menudo «No llega a la hora» y ofrece el plan más cercano.
- **Alarmas** (AlarmKit, `App/Alarms/`): una por paso con manos o control; ninguna si el paso empieza en menos de 10 min. Sin permiso, notificaciones normales. **En el simulador AlarmKit deniega siempre sin preguntar**: la alarma real solo se prueba en el iPhone.
- **Live Activity**: cuenta atrás hasta el siguiente paso con manos o control (no hasta el fin de una espera). Sin push (cuenta gratuita): solo la actualiza la app; iOS la quita a las 8 h.
- **Sincronización**: repo privado `carcaret/bread-data`, rama `master`, `bread-data.json` con el mismo formato que el local. Nunca se sube encima de un `sha` desconocido; el conflicto se guarda en `sync.json` y lo elige el usuario. El usuario tiene que crear un token fine-grained (solo `bread-data`, *Contents: Read and write*) y pegarlo en Ajustes › Copia en GitHub: **no consta que lo haya hecho**. Que el token sobreviva a cerrar la app no tiene test automático.
- **Cancelar este pan**: quita la horneada sin historial ni aprendizaje.
- Fuera por ahora: «qué cambiar la próxima vez» en Historial y el ajuste del tipo de amasado (§9 del diseño); sin IA.

## Infraestructura

- **CI** (`.github/workflows/build.yml`): `core-linux`, `app (1|2|3)` (tests de interfaz repartidos con `PART_1`/`PART_2`), `release-build`, y en `master` el **gate** (`scripts/ci-gate.sh`): si la PR fusionada pasó con el mismo árbol, publica en ~3 min sin repetir tests. Por eso **la rama tiene que estar al día con `master` antes de fusionar**. Límite de 40 min en `app`. El CI usa iOS 26.4; en local solo hay iOS 27.2 (el usuario no quiere bajar 26.4): tests de interfaz robustos (sin coordenadas ni portapapeles; `waitForExistence`).
- **Instalación**: `master` publica la release `latest` («Build N», `.ipa` sin firmar); `ios-signer` en el NAS (repo `carcaret/home-nas`, carpeta `ios-signer/`, variable `APPS=Gym=…,Pan=…`) la firma con un Apple ID gratuito y la instala por WiFi. La extensión de widget gasta un identificador más de la cuenta gratuita (límite de 3 apps firmadas y 10 identificadores por semana).
- **home-nas** pasó de `main` a `master` en GitHub. El clon del NAS (`/volume1/docker`) quizá siga en `main`: se arregla allí con `git branch -m main master && git fetch origin && git branch -u origin/master master && git remote set-head origin -a`. Desde el Mac no hay acceso al NAS (ni SSH ni red): lo hace el Claude del NAS, con un texto que se le pasa al usuario.
- **Gym**: tenía los mismos fallos de sincronización; arreglados en su PR #121 (con un test portado de la PWA, «Canónico M», cambiado con aprobación del usuario). Tiene un test que **ya fallaba en `master`**: `KeyboardTests.testDesplazarCierraElTecladoEnAjustes` (sin mirar). Su CI tiene ahora `timeout-minutes: 30`.

## Trampas que costaron tiempo

- Leer el portapapeles desde XCUITest cuelga el CI en iOS 26.4: la demo escribe lo copiado en un fichero (`PAN_DEMO_COPIADO`).
- Tras «Empezar», «Hoy» existe bajo la hoja antes de que se cierre: esperar a que la hoja desaparezca (`waitForNonExistence`), no mirar en el mismo instante.
- Dos agentes en el mismo checkout se pisan: para trabajo en paralelo, `git worktree add` en otra carpeta.
- `AlarmManager` no es `Sendable`: usarlo dentro de funciones `nonisolated`.
- AlarmKit pide un `Color` de SwiftUI: el adaptador va en `App/`, no en `AppleAdapters`.

## Memoria y ficheros útiles

- Memoria del usuario: `/Users/ccarboet/.claude/projects/-Users-ccarboet-git/memory/` (autonomía, todo en local, ramas `master`, iPhone Air, Xcode opcional).
- Informes de los subagentes de esta sesión (temporales, pueden haber desaparecido): `/private/tmp/claude-504/s/725601918030/scratchpad/*-report.md`.
