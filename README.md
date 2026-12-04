# Bread Companion (iOS)

App nativa (SwiftUI) para planificar y seguir las horneadas de pan en casa: da el plan completo con hora, cantidad y temperatura en cada paso, lo ajusta sola cuando la masa va lenta o rápida y aprende de cada horneada. Gemela de [gym-companion-ios](https://github.com/carcaret/gym-companion-ios).

- Diseño: [`docs/superpowers/specs/2026-12-04-app-pan-design.md`](docs/superpowers/specs/2026-12-04-app-pan-design.md). Maqueta de referencia: `maqueta/index.html`.
- Plan del motor: `docs/superpowers/plans/2026-12-04-motor.md`.
- `Packages/BreadCore`: el motor, un módulo por capa (`Domain`, `RecipeCatalog`, y las demás capas conforme se construyan). Tests: `Packages/BreadCore/test.sh` (Docker, Linux). Cómo se trabaja, en `CLAUDE.md`.
