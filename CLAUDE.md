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
  Sources/RecipeCatalog/     las recetas de la primera versión, como JSON en Resources/. Depende de Domain
  Tests/<Módulo>Tests/       Swift Testing
  test.sh                    los tests en Linux (Docker)
docs/superpowers/specs/      el diseño; docs/superpowers/plans/, los planes
maqueta/                     la maqueta HTML de referencia
```

- `Domain` no depende de nada y **no importa Foundation** (ni Apple ni Linux): así sus reglas son puras y los tests corren igual en Linux. Lo que necesite Foundation va en un adaptador.
- Las capas que faltan (`Application` con los puertos, `ViewModels`, `Presentation`, adaptadores) se añaden como en gym, cada una con las dependencias mínimas; solo las apps conocen los adaptadores concretos.
- Sin reloj: el "ahora" y las fechas llegan como parámetro (`Instant`, `LocalDate`), nunca se leen dentro del dominio.

## Tests

`Packages/BreadCore/test.sh` (Docker, imagen `swift:6.3.3`; admite los argumentos de `swift test`, p. ej. `--filter InstantTests`; el filtro es por nombre de tipo o función, no por el texto del `@Test`). El `swift test` nativo del Mac puede no compilar el manifiesto (`.v26`) con las Command Line Tools, así que el camino fiable es Docker.

En CI (`.github/workflows/build.yml`), en cada PR y en `master`: el job `core-linux` con la misma imagen. Si cambia la versión de Swift, cambiarla en `test.sh` y en `build.yml`.

## Reglas

- El repo es público: nada de secretos ni datos personales en el código.
- `.superpowers/` (notas de trabajo de los agentes) nunca se versiona.
