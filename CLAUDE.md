# CLAUDE.md

App nativa de iOS (SwiftUI) para planificar y seguir horneadas de pan, gemela de [gym-companion-ios](https://github.com/carcaret/gym-companion-ios). Responde en español de España. El diseño está en [`docs/superpowers/specs/2026-12-04-app-pan-design.md`](docs/superpowers/specs/2026-12-04-app-pan-design.md) (léelo antes de tocar nada) y la maqueta de referencia en `maqueta/index.html`. El plan del motor, en `docs/superpowers/plans/2026-12-04-motor.md`.

## Cómo se trabaja

- **Autonomía**: el usuario no quiere aprobar nada. Una rama y un PR por cambio; con el CI en verde, Claude revisa el diff y fusiona él mismo. **Nunca push directo a `master`**, salvo que el usuario lo pida de forma explícita para ese cambio (el commit inicial del repo es la excepción). Antes de fusionar, la rama al día con `master`. Solo se pregunta lo imprescindible (borrar o debilitar un test, decisiones de producto no deducibles), de una en una.
- **Sin guarradas**: arquitectura hexagonal por capas (un módulo por capa), cada regla con su test, y cuestionar el criterio del usuario cuando no sea el correcto.
- **TDD**: primero el test, verlo fallar y luego implementar. Un test no se borra ni se debilita sin aprobación.
- Identificadores en inglés; comentarios, nombres de test y documentación en español.

## Estructura y capas

```
Packages/BreadCore/          paquete Swift, un módulo por capa (las dependencias las impone el compilador)
  Sources/Domain/            modelo y reglas puras (porcentaje del panadero, fermentos, tiempo y
                             temperatura, planificador, aprendizaje); Time/ tiene LocalDate e Instant. No importa Foundation
  Sources/RecipeCatalog/     las recetas y la guía, como JSON en Resources/. Depende de Domain
  Sources/Application/       los datos de la app (BreadData, PlanDraft, DemoSeed: los de la demo), los puertos (Ports/: almacén, reloj,
                             avisos, portapapeles, actividad, los de la copia en GitHub: remoto, Llavero, sync.json, segundo plano,
                             y los de Home Assistant: su API y home-assistant.json), Sync/: BreadRepository, el actor que guarda y
                             sincroniza con GitHub, y OvenLight/: OvenThermostat, el horno con la luz con Home Assistant
  Sources/Presentation/      los textos de las pantallas, en español
  Sources/ViewModels/        el estado de cada pantalla (@Observable): AppModel, TodayModel, NewPlanModel, SyncModel…
  Sources/Adapters/          el fichero JSON (StoredBreadData: el formato, el mismo en el iPhone y en GitHub), sync.json,
                             home-assistant.json, el reloj del sistema (SystemClock), GitHub/ (la API de contenidos, sobre
                             HTTPTransport) y HomeAssistant/ (su API REST, sobre HTTPTransport)
  Sources/AppleAdapters/     avisos locales, portapapeles, el Llavero, la vuelta de la red y la tarea en segundo plano,
                             tras `#if canImport` (en Linux compila vacío)
  Sources/BreadCoreTesting/  dobles de los puertos, tests de contrato y el arnés de la sincronización (SyncHarness, SyncFixtures)
  Tests/<Módulo>Tests/       Swift Testing
  test.sh                    los tests en Linux (Docker)
App/                         la app SwiftUI: BreadCompanionApp, CompositionRoot (el único sitio que conoce
                             los adaptadores), RootView (las pestañas), Demo/ (datos y reloj de la demo), Shared/
Widgets/                     la extensión de widget: solo la actividad en directo (Live Activity) de la horneada
UITests/                     tests de interfaz (XCUITest) y capturas
project.yml                  el proyecto de Xcode, con XcodeGen (el .xcodeproj y App/Info.plist no se versionan)
scripts/                     los del CI (copiados de gym) y app_icon.swift (el icono: `swift scripts/app_icon.swift`, sin nada que instalar)
docs/superpowers/specs/      el diseño; docs/superpowers/plans/, los planes
maqueta/                     la maqueta HTML de referencia
```

- `Domain` no depende de nada y **no importa Foundation** (ni Apple ni Linux): así sus reglas son puras y los tests corren igual en Linux. Lo que necesite Foundation va en un adaptador.
- Cada capa con las dependencias mínimas (ver `Package.swift`); solo la app (`CompositionRoot`) conoce los adaptadores concretos. UIKit y UserNotifications, solo en `AppleAdapters`; SwiftUI, solo en `App/`. Las alarmas (AlarmKit, `App/Alarms/AlarmReminders.swift`) van en `App/` porque AlarmKit pide un `Color` de SwiftUI; si no hay permiso, los avisos salen como notificaciones (`UserNotificationReminders`), que con el iPhone en silencio no suenan: la fila «Avisos» de Ajustes lo dice (`Reminders.delivery()`). Cada alarma lleva un id sacado de su aviso: al reprogramar (cada guardado, sincronización o arranque) las que no cambian se quedan y las nuevas se crean antes de quitar las viejas. La actividad en directo (ActivityKit) de la pantalla de bloqueo y la Dynamic Island: el puerto `BakeActivity` (Application), lo que enseña `BakeStatusPlanner` (ViewModels) con los textos de `LiveActivityText`, el adaptador `App/LiveActivity/LiveBakeActivity.swift` y la vista en `Widgets/`; los dos comparten `App/Shared/BakeActivityAttributes.swift`. Solo sale con la horneada en marcha (`Bake.hasStarted`: el primer paso marcado; decisión del usuario, para no tener días de cuenta atrás en la pantalla de bloqueo con un pan planificado de antemano): hasta entonces, solo los avisos. Solo la actualiza la app (sin push), e iOS la quita a las 8 horas: la app crea otra al ponerla al día.
- Copia en GitHub (de gym, `TrainingRepository`): `BreadRepository` guarda en el iPhone y sincroniza con `bread-data.json` del repo privado `carcaret/bread-data` (rama `master`; el usuario quiere `master` en todos sus repos, nunca `main`), con el mismo formato que el fichero local. Lo local manda; cada cambio se guarda y se sube a los 500 ms; al arrancar, al volver a la app y al volver la red, sube lo pendiente o aplica lo remoto si es distinto; un 409/422 es un conflicto que elige el usuario (`.alert` en Ajustes; la pestaña lleva un globo) solo si lo que hay en GitHub no lo subió este iPhone: cada subida apunta antes en `sync.json` el `sha` que tendrá (`GitBlob`, `SyncSettings.sentVersions`), porque puede llegar sin que vuelva la respuesta, y entonces lo siguiente se sube encima sin preguntar (falso conflicto del 2026-12-23); con la app vacía (sin masas madre ni horneadas), configurar GitHub baja los datos. Solo se sube encima del `sha` conocido, que se guarda en `sync.json` junto con el conflicto abierto (sobreviven a cerrar la app); sin `sha` conocido se mira GitHub: sin fichero se crea, con lo mismo no se sube, con otra cosa es un conflicto, también al «Guardar y conectar». «Al día» solo tras bajar o subir de verdad; si no se pudo comparar, «Sin comprobar». (Revisión de la PR #7: gym pedía el `sha` actual y subía encima.) `sync.json` va al lado de `bread-data.json` y el token, al Llavero. `AppModel` sigue siendo la única puerta: lo que trae GitHub entra por `AppModel.syncing`, en la cola de los guardados, y no sustituye lo que se ve si alguien ha cambiado algo mientras tanto. La pantalla es la sección «Copia en GitHub» de Ajustes (`App/Settings/SyncSection.swift`, `SyncModel`, textos en `SyncText`). El adaptador se prueba contra `FakeGitHubServer`, nunca contra GitHub.
- Home Assistant (el horno con la luz; decisión del usuario, 8 dic 2026): el usuario hace de termostato a mano (enciende y apaga la luz del horno) y el aviso de temperatura de su Home Assistant (integración propia `aviso_temperatura` de la casa: avisa al llegar a una temperatura y al bajar un grado de ella) le dice cuándo. Cuándo hay algo dentro y a qué temperatura, en el dominio (`BakeEngine.ovenLightStays`, `ovenLightTarget`); `OvenThermostat` (Application) pone el aviso con `aviso_temperatura.poner` al entrar algo al horno con luz y lo quita al salir todo, solo si lo puso él (`armedCelsius` en `home-assistant.json`: si el usuario lo quita con la masa dentro, no lo vuelve a poner), y guarda en la horneada la media que marcó el termómetro en cada espera (`Bake.ovenLightCelsius`, del historial de Home Assistant). `AppModel` se lo encarga tras cada cambio, en su propia cola (la red no retrasa los guardados), y otra vez al volver a la app; «Hoy» enseña lo que marca el termómetro con algo dentro, cada minuto. Sin configurar o sin conexión (fuera de casa sin la VPN), no hace nada y el pan sigue igual. La sección es «Home Assistant» de Ajustes (`HomeAssistantSection`, `HomeAssistantModel`, textos en `HomeAssistantText`); el token, al Llavero con su propio servicio. El adaptador se prueba contra un servidor falso, nunca contra Home Assistant. **La app no avisa ella** (sin push con la cuenta gratuita): avisa Home Assistant, y el aviso no se cambia desde aquí.
- Sin reloj: el "ahora" y las fechas llegan como parámetro (`Instant`, `LocalDate`), nunca se leen dentro del dominio.

## Tests

`Packages/BreadCore/test.sh` (Docker, imagen `swift:6.3.3`; admite los argumentos de `swift test`, p. ej. `--filter InstantTests`; el filtro es por nombre de tipo o función, no por el texto del `@Test`). El `swift test` nativo del Mac puede no compilar el manifiesto (`.v26`) con las Command Line Tools, así que el camino fiable es Docker.

### La app

**Se trabaja con GitHub y su CI, con el menor número de PR posible** (decisión del usuario): los cambios relacionados van juntos en una PR (mejor un commit más en la PR abierta que otra PR), no una PR por tarea. La referencia es el CI: la app, `AppleAdapters` y los tests de interfaz se dan por buenos con el job `app` en verde, y **todo tiene que funcionar sin Xcode en el Mac** (nada del proyecto puede depender de él). Para leer el resultado del CI (`gh run list --branch <rama> --limit 1` para el id y `gh run watch <id> --exit-status`; si falla, `gh run view <id> --log-failed`). Las capturas: `gh run download <id> -n capturas -D <carpeta>`; el log entero y el `.xcresult` (con el vídeo de los fallos), en los artefactos `diagnostico-app-1`, `-2` y `-3`, uno por parte.

Si el Mac tiene Xcode, se puede iterar en local antes de subir para ahorrar runs (compilar, pasar los tests de interfaz en el simulador del iPhone Air), siempre con `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` delante de cada comando (`xcodebuild`, `xcrun simctl`), sin cambiar `xcode-select` ni usar `sudo`. Es opcional: no es la regla.

### CI

`.github/workflows/build.yml`, en cada PR y en `master`:

- `core-linux`: los tests del paquete con la misma imagen que `test.sh`. Si cambia la versión de Swift, cambiarla en `test.sh` y en `build.yml`.
- `gate`: en `master`, si el commit es una PR fusionada con el mismo árbol que pasó su run, no se repiten los tests ni se espera a recompilar: se publica la `.ipa` de la PR (`scripts/ci-gate.sh`, igual que en gym).
- `app (1|2|3)` (`macos-26`, tres máquinas a la vez): los tests de interfaz repartidos por clases (`PART_1` y `PART_2` en `build.yml`, la 3 corre las demás; `scripts/ci-ui-selection.sh`). Si una parte tarda mucho más, se mueve una clase. Cada una: XcodeGen (`scripts/ci-xcodegen.sh`), el simulador del iPhone Air, el del usuario (o el primer iPhone si el runner no lo tiene, con un aviso en el log; de la caché si ya está migrado, `scripts/ci-simulator.sh`), `build-for-testing` y `test-without-building` (un test que falla se repite una vez). Las capturas de los tests (`capture(app, "nombre")` en `UITests`) de las tres partes van juntas en el artefacto `capturas`.
- `release-build`: la app en Release sin firmar, `BreadCompanion.ipa` y su `.sha256`.
- `publish`: solo en `push` a `master` y con todo lo anterior en verde, la release `latest` («Build N»), que firma e instala el NAS; `publish-from-pr`, lo normal al fusionar: la `.ipa` del run de la PR, con su número; `publish-tested`, si los tests ya pasaron en la PR pero GitHub ya no guarda su `.ipa` (7 días): se compila y se publica sin esperar a los tests.

### Arranques de demo

Los tests de interfaz arrancan la app con argumentos (`App/Shared/LaunchArgument.swift`, compartido con `UITests`):

- `-demo`: el reloj parado el vie 2 oct 2026 a las 22:55 (+2 h) y datos de ejemplo en una carpeta temporal (`Application/DemoSeed.swift`, con su test en Linux; la app los pide en `App/Demo/DemoData.swift`): masas madre de trigo (15 g, 23 sep) y de centeno (10 g, 29 sep), el pan de trigo (suelto, el recipiente por defecto) para el sáb 3 a las 16:00 en curso, hecho con el planificador y con `refresh-1` marcado, y una horneada en el historial con la nota «Se aplanó al sacarla». Sin avisos del iPhone. Si el test arranca con la variable `PAN_DEMO_COPIADO` (`LaunchEnvironment`), lo que copia «Copiar plan para Claude» va también a ese fichero (`App/Demo/DemoClipboard.swift`): los tests de interfaz no pueden leer el portapapeles (en iOS 26.4 se quedan esperando el permiso de pegar).
- `-demo -sin-datos`: el primer arranque, sin nada guardado.
- `-demo -datos-ilegibles`: el fichero de datos estropeado (la pantalla de error).
- La demo no tiene sincronización de verdad: la copia en GitHub va en memoria y sin red (`App/Demo/DemoSync.swift`), sin Llavero. `-demo -github-conflicto`: configurada, con cambios sin subir y un GitHub en memoria con otros datos; al arrancar, la subida ve que GitHub tiene otra cosa (el conflicto).
- `-demo -guardar-falla`: ningún cambio se guarda (el aviso «No se pudo guardar», que sale también encima de una hoja: `App/Shared/SaveErrorAlert.swift`). Sin test de interfaz: en iOS 26.4 el aviso se ve, pero XCUITest no consigue tocar su «Vale» (pendiente).

## Reglas

- El repo es público: nada de secretos ni datos personales en el código.
- `.superpowers/` (notas de trabajo de los agentes) nunca se versiona.
