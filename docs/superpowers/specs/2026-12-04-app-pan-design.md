# App del pan: diseño

Fecha: 2026-12-04. Estado: borrador para aprobar. Maqueta de referencia: `maqueta/index.html` (aprobada en su versión simplificada).

Las decisiones del usuario van marcadas como **(decidido)**. Las que tomó el agente van marcadas como **(propuesta)**: el usuario las puede corregir al leer este documento.

## 1. Para qué

El usuario hace pan en casa (Madrid) con experiencia: pan de trigo con masa madre, pan de centeno con escaldado, y quiere hacer chapata, focaccia y brioche. Tiene apuntes de un taller (hojas con recetas, porcentaje del panadero, tabla de levadura, esquemas de refresco, notas a mano).

Hasta ahora planifica cada horneada conversando con Claude. En dos conversaciones reales los problemas fueron estos:

| Qué pasó | Qué necesitaba |
|---|---|
| Dudó de las cantidades («¿seguro 610 g de agua?») y Claude se equivocó en una nota («con 5 g no te llega») | Números fiables: la hidratación real contando el agua y la harina de cada refresco |
| «Aclárate», «dame las instrucciones concisas» | Pasos cortos con hora, cantidad y temperatura |
| «¿Está muerta?», «no hay burbujitas» | Saber qué mirar en cada punto de control y qué hacer según lo que ve |
| «Me levanto a las 8:30», «uso dos moldes y no la olla» | Que el plan se ajuste solo cuando la masa va lenta o rápida |
| «¿Agua a 32 °C es mucho?», «¿qué es templada?», «¿por qué 10 g y no todo?» | Una guía corta con los porqués |
| «Se ha aplanado, ¿por qué?»; la masa madre iba más lenta de lo previsto | Que la app aprenda de sus horneadas |

La app sustituye la parte de cálculo y de planificación de esas conversaciones. Los errores de esas conversaciones fueron de cálculo y de cambios de plan, no de criterio: un motor determinista y probado los elimina.

### Principio: el usuario sigue el plan

El usuario no cambia el plan **(decidido)**. Sigue los pasos, los marca y, en cada punto de control, dice cómo ve la masa. Si la masa necesita más o menos tiempo, la app ajusta el plan sola y le enseña qué ha cambiado. La app nunca le pide que decida un cambio.

## 2. Objetivos

1. Dar un plan completo para un pan: refrescos o prefermentos, masa final, fermentaciones, formado y horno, con hora, cantidad y temperatura en cada paso.
2. Ajustar el plan a una restricción: hora de inicio o hora de pan listo, temperatura de casa y huecos en los que el usuario no puede actuar.
3. Acompañar durante la horneada: avisos y puntos de control, con ajuste automático del plan.
4. Explicar: cada paso tiene su porqué y los términos enlazan a una guía.
5. Aprender de las horneadas para mejorar las previsiones de tiempo.

## 3. No objetivos (primera versión)

- IA dentro de la app **(decidido)**. Para dudas o fotos, el usuario copia el plan y lo pega en Claude.
- Chapata, focaccia y brioche **(decidido)**: van después (ver §11).
- Cambios a mitad de horneada hechos por el usuario **(decidido)**: «me he retrasado», cambiar de plan, cambiar de molde o de horno.
- Elegir entre varios planes **(decidido)**: la app da un solo plan.
- Planes solo de masa madre **(decidido)**: activarla desde la nevera, pasar una de trigo a centeno, o apuntar un refresco hecho a mano.
- Enseñar lo que aprende la app (factores, gráficas) **(decidido)**.
- App del reloj **(propuesta)**.
- Editar recetas desde la app **(propuesta)**: las recetas se cambian en el repo.
- Diagnóstico por foto.

## 4. Antiobjetivos

La app fracasa, aunque funcione, si pasa algo de esto:

- Da números que no cuadran con el porcentaje del panadero. Un solo error de cálculo destruye la confianza.
- Pone un paso con manos a las 3:00 o en un hueco marcado.
- Es más lenta que preguntar a Claude: crear un plan normal tiene que costar menos de un minuto.
- Enseña muros de texto. Los pasos son cortos; la explicación va plegada.
- Pierde el estado de una horneada en curso.
- Pide al usuario que decida cómo cambiar el plan.

## 5. Restricciones

- **Despliegue igual que gym-companion-ios** (`carcaret/gym-companion-ios`): SwiftUI, iOS 26, Swift 6 con concurrencia estricta, XcodeGen, GitHub Actions que compila sin firmar y publica la release `latest`, y el NAS (`ios-signer` en `carcaret/home-nas`) que firma con un Apple ID gratuito y la instala por WiFi.
- **Cuenta gratuita de Apple**: sin notificaciones push ni iCloud; 3 apps firmadas a la vez; 10 identificadores de app por semana. Las notificaciones locales sí funcionan.
- **ios-signer solo conoce una app.** Hay que ampliarlo a varias apps. Es trabajo en `home-nas`, fuera de este repo, y bloquea la instalación en el iPhone (no el desarrollo ni el simulador).
- **Repo público** (para que las máquinas macOS de GitHub salgan gratis). Por eso el texto de la guía se escribe con palabras propias, no copiado de las hojas del taller, y cita la fuente. Las cantidades y los porcentajes de las recetas sí se pueden usar.
- Idioma: castellano de España. Unidades: gramos, °C, reloj de 24 h.

## 6. Enfoques considerados

| Enfoque | Qué es | Contra |
|---|---|---|
| **Gemela de gym-companion (elegido)** | Repo nuevo con la misma estructura por capas; datos en JSON local; sincronización con un repo privado de GitHub copiando el adaptador de gym | Código duplicado entre las dos apps |
| Gemela con SwiftData | Igual, pero los datos locales en SwiftData | Hay que traducir a JSON para GitHub; rompe un patrón ya probado; los datos son pocos |
| Paquete común con gym | Las dos apps comparten un paquete de sincronización y utilidades | Un cambio en una app puede romper la otra |

El usuario eligió la gemela **(decidido)**: el patrón ya funciona de punta a punta, incluida la firma en el NAS.

## 7. Qué se construye

### 7.1 Arquitectura **(propuesta, copia de gym)**

- Repo `carcaret/bread-companion-ios` **(propuesta, el nombre se puede cambiar)**.
- `Packages/BreadCore` con las mismas capas que `GymCore`: `Domain` (código puro, sin Foundation de UI, probado en Linux), `Application` (casos de uso y puertos), `ViewModels`, `Presentation`, adaptadores (`Adapters`, `AppleAdapters`).
- El motor va entero en `Domain`: porcentaje del panadero, fermentos, modelo de tiempo y temperatura, planificador y aprendizaje.
- `App/` con SwiftUI, cliente del paquete. Datos de demostración para las capturas, como en gym.
- `CLAUDE.md` del repo nuevo copia las reglas de trabajo de gym (capas, tests de contrato de los adaptadores, CI en paralelo).

### 7.2 Datos

| Qué | Dónde | Cambia |
|---|---|---|
| Recetas, fermentos, guía | JSON en el repo, dentro de la app | Solo con una versión nueva |
| Masas madre (estado) | JSON local + repo privado de datos | Sí |
| Horneadas (plan, eventos, controles, nota final) | JSON local + repo privado de datos | Sí |
| Ajustes (huecos, temperaturas de los sitios) | JSON local + repo privado de datos | Sí |

- Sincronización **(decidido: como gym)**: lo local manda; cada cambio se guarda y se sube; al arrancar baja lo remoto si es distinto; un conflicto lo elige el usuario. Repo privado `carcaret/bread-data` **(decidido)**, rama `master`, fichero `bread-data.json` con el mismo formato que el local. El token va al Llavero. En la app, la sección «Copia en GitHub» de Ajustes.
- Formato local versionado (`version`), escrito de forma atómica, en `Application Support`.

### 7.3 Modelo

**Fórmula y porcentaje del panadero.** Una receta es una fórmula: cada ingrediente en porcentaje sobre la harina total. La harina total incluye la harina de todos los fermentos; el agua total incluye el agua de todos los fermentos. La app calcula cuánto se añade en la masa final restando lo que traen los fermentos. Las cantidades que se enseñan se redondean al gramo; los cálculos intermedios no se redondean.

Caso que tiene que salir exacto (test, de la primera conversación):

- Masa madre de partida: 5 g al 100 % (2,5 g de harina + 2,5 g de agua).
- Refresco 1: los 5 g + 60 g de harina + 36 g de agua → 62,5 g de harina y 38,5 g de agua.
- Refresco 2: todo el refresco 1 + 122 g de harina + 122 g de agua → 184,5 g de harina y 160,5 g de agua (345 g, hidratación 87 %).
- Masa final: 300 g de esa masa madre (160,4 g de harina y 139,6 g de agua) + 1.000 g de harina añadida. Harina total: 1.160,4 g.
- Objetivo 65 % → agua total 754,3 g → agua que se añade: **615 g**. Sal al 2 %: **23 g**.

(En la conversación salieron primero 610 g porque se estimó a ojo; el cálculo correcto da 615 g.)

**Fermentos (decidido: a elegir por receta).** Cada receta lista los fermentos que admite, cada uno con su rango de cantidad **(propuesta)**. Tipos de la primera versión:

- Levadura fresca y seca (la seca, un tercio de la fresca).
- Fermento de levadura («pie»): harina, agua y una pizca de levadura, de víspera o en nevera.
- Masa madre de trigo y masa madre de centeno, con su hidratación.

Biga y poolish entran en el modelo cuando llegue la chapata (§11), pero el modelo de fermento ya los admite.

**Masas madre (decidido: entidades propias, simples).** El usuario solo ve el tipo (trigo o centeno), los gramos y la fecha del último refresco. Por dentro, cada una guarda también su hidratación y su factor de velocidad. El plan parte de ese estado: muchos días en la nevera significa arranque lento o un refresco más. Al terminar, la app dice cuánto guardar en la nevera y actualiza los gramos y la fecha.

**Refrescos.** Cada refresco es un paso con proporción madre:harina:agua, temperatura del agua y tiempo previsto. Esquemas de partida de las hojas: refresco de víspera 1:10:6 (8–12 h) y refresco del mismo día 1:1:1 a 25–28 °C (1,5–4 h). Regla de las conversaciones: si una masa madre no ha arrancado, no se diluye; se espera o se refresca a proporción baja.

### 7.4 Tiempo y temperatura

- **Datos base de levadura**, a 20–22 °C. Las dos tablas de las hojas miden cosas distintas **(propuesta, lectura del agente)**:
  - Tabla de prefermento: tiempo hasta que el fermento de levadura está listo. Por 100 g de harina del fermento: 1,5 g → 3–4 h; 0,5 g → 8 h; 0,1 g → 12 h.
  - Tabla del pan básico: fermentación total de la masa (bloque + fermentación final). Por 500 g de harina: 10 g → 3 h; 5 g → 4,5–5 h; 2 g → 6–7 h.
- **Puntos de referencia de masa madre** (de las conversaciones y las hojas). El constructor los usa para calibrar la curva de partida y los deja como tests de referencia, con tolerancia:

  | Caso | Temperatura | Tiempo observado o esperado |
  |---|---|---|
  | Refresco 1:10:6, de víspera | ambiente | 8–12 h |
  | Refresco 1:1:1, mismo día | 25–28 °C | 1,5–4 h |
  | Refresco firme 1:12 al 60 %, recién salida de la nevera | 20–25 °C | 10–14 h hasta pico |
  | Refresco 1:2 al ~87 % | 25 °C bajando a 19–21 °C | pico en 6–9 h |
  | Masa madre de centeno 1:5 al 100 % | 20–21 °C | 10–12 h |
  | Bloque de trigo, masa madre al 26 % | 25–27 °C | 3–3,5 h (se pasó: llegó a casi 2×) |
  | Fermentación final de trigo | 25–27 °C | ~1 h |
  | Centeno en molde, 540 g de madre por 635 g de harina, sin levadura | ambiente | 2,5–3 h |

  No hay dato para el centeno con 15–25 g de levadura opcional: en la primera versión, el plan de centeno no ofrece esa opción **(propuesta)**.
- **Regla de temperatura**: el constructor elige una regla estándar y la deja documentada con su fuente. Requisitos: la velocidad crece con la temperatura hasta unos 30 °C y la nevera (~4 °C) casi la para. Una masa que entra en la nevera a 20–24 °C sigue fermentando un rato mientras se enfría.
- **La masa se templa poco a poco (decidido, 6 dic 2026)**: la masa no salta a la temperatura del sitio. Se acerca a ella según la ley de enfriamiento de Newton, con una inercia de unas 2 h por kilo de masa (los minutos en que recorre el 63 % de la diferencia), que crece con la raíz cúbica del peso. Es una estimación (calor específico de la masa, convección natural y superficie), no una medida. Vale al mezclar (la masa parte de la temperatura que da el agua), al meterla o sacarla del horno con la luz y al meterla en la nevera; sustituye a las aproximaciones anteriores (2 h a la temperatura de la mezcla, 2 h a la media al entrar en la nevera). La fermentación final parte de la temperatura con que acabó el bloque (el formado, a temperatura ambiente).
- **Lo que le falta a una espera en marcha (decidido, 6 dic 2026)**: al rehacer el plan sin nada observado (un paso marcado tarde, «Sin horno»), la espera acaba cuando diga el modelo contándola entera desde su inicio y con su historia, así que su final no se mueve sin motivo. «Todavía no» sí dice cuánto falta (el 30 %), y se cuenta como lo que tarda el modelo en hacer esa parte desde ahora.
- **Sitios** **(propuesta)**: ambiente (temperatura de día y de noche, que el usuario da por plan), horno apagado con la luz (~26–28 °C, se mide una vez y se guarda) y nevera. La nevera solo existe como sitio con su temperatura **(decidido)**.
- **Temperatura del agua**: la app calcula la temperatura del agua para llegar a la temperatura de masa deseada (24–27 °C según receta), con la fórmula habitual de temperatura de masa deseada. El factor de fricción depende del amasado: por defecto, a mano; es un ajuste **(propuesta)**. Límite: no pasar de 35 °C para levaduras vivas, salvo el agua del escaldado.

### 7.5 Planificador

Entrada: receta, fermento elegido, cantidad final (gramos de masa, número de piezas o molde), ancla (hora de inicio u hora de pan listo), temperaturas, huecos y estado de las masas madre.

- **Equipo** **(propuesta)**: es un ajuste, no va en la receta. Ollas (cuántas), moldes (cuántos y de qué medida) y panes sueltos a la vez. Valores de partida: una olla de hierro, dos moldes de 20 cm y 2 panes sueltos. El equipo se fija al crear el plan y no cambia durante la horneada.
- **Recipiente (decidido, 5 dic 2026)**: se elige en cada plan, entre los que admite la receta: **suelto**, **molde** u **olla**. La receta dice cuáles admite y cuál propone por defecto, y cada uno trae su horneado (los pasos de horno, sus temperaturas, sus tiempos y los textos de cada paso). Cuántas piezas caben a la vez sale del equipo (suelto: los panes sueltos a la vez; molde: los moldes; olla: las ollas); si caben todas, van juntas al horno, y si no, por tandas, y las que esperan lo hacen en la nevera, formadas. Cada recipiente tiene un **peso máximo por pieza: suelto 1 kg, molde 700 g, olla 2 kg**; se puede poner menos, nunca más. El recipiente elegido va en la petición del plan y se guarda con la horneada; una horneada guardada antes de poder elegirlo toma el que tenía su receta (olla para el trigo, molde para el centeno).
- **Horno con la luz (decidido, 5 dic 2026)**: el horno apagado con la luz encendida es un sitio más, para templar una casa fría. Lo elige la app, como el resto (el usuario nunca decide un cambio de plan), y cada espera que va ahí penaliza un poco, para no usarlo sin necesidad. Se puede usar:
  - Para los refrescos del mismo día (el segundo y los siguientes), para acercarse a los 25–28 °C de media; solo si la casa de día está por debajo de esos 25 °C. El primer refresco, el de víspera (unas 12 h), nunca va al horno: siempre a temperatura ambiente; con un solo refresco, ese es el de víspera.
  - Para el bloque, como antes.
  - Para la fermentación final, si la casa de día está por debajo de la temperatura de masa de la receta («sin forzar con calor»). El horno no puede tener nada dentro mientras se precalienta: la masa sale a la encimera 45 min antes de hornear (un paso con manos: «Saca la masa a la encimera y enciende el horno») y ese final fermenta a temperatura ambiente; el horno se usa cuando ya está caliente. Tiene que pasar al menos 30 min dentro; si no, no vale la pena. Con tandas, la pieza que espera va a la nevera, como siempre.
  - Un solo horno: un refresco y la masa pueden estar a la vez en el horno con la luz (un tarro y un bol caben), pero nada mientras se precalienta o se hornea.
  - En «Nuevo plan» se dice, para ese plan, a cuántos grados está el horno con la luz (por defecto, el de Ajustes) y si se puede usar (sección «Horno con luz»: «Usar» y «Temperatura»; si no, ningún paso va ahí). Va en la petición del plan; una horneada de antes se lee como que se podía usar.
  - **Lo decide también el usuario (decidido, 6 dic 2026)**: «Usar» solo da permiso; la app propone dónde va cada fermentación y el usuario manda. En «Tu plan», la sección «Horno con luz» tiene una fila por cada fermentación que puede ir al horno: el segundo refresco y los siguientes (el primero nunca), la primera fermentación y la final. El interruptor sale encendido si la app la lleva al horno. Encendido por el usuario, esa fermentación va al horno con luz aunque la app no la elija (`ovenLightForced`): el segundo refresco, si cuadra con las horas; la fermentación final, con los 45 min fuera para precalentar y al menos 30 min dentro, así que puede tardar más que en la encimera. Apagado, no va (`ovenLightRefused`). Las filas solo salen si el horno con luz calienta: se usa y la casa de día está por debajo de su temperatura. «Sin horno» con el pan en marcha también apaga la que estaba encendida.
  - **La app cuenta a cuántos grados fermenta la masa (decidido, 6 dic 2026)**: la regla «masa a 24–26 °C» vale también mientras fermenta, no solo al amasar: la media del bloque y de la fermentación final fuera de ese rango penaliza como la masa al amasar (5 puntos por °C). Así, con la casa fría, el horno con luz sale a cuenta por dar mejor pan, no solo para cuadrar las horas. La fermentación final en la nevera cuenta como si fermentara a la temperatura de casa de día, para que la nevera no gane a la encimera por no tener grados. (Antes, solo contaba la masa al amasar, que ajusta el agua, y el horno con luz en el bloque o la final solo contaba en contra.)
  - **Por espera (decidido, 6 dic 2026)**: poder usarlo no quiere decir poder usarlo cuando toca. En «Tu plan», la sección «Horno con luz» lista las esperas que van a él, cada una con un interruptor: al apagarlo, el plan se rehace sin ella y la fila queda apagada para volver a ponerla. Con el pan en marcha, cada espera en el horno con luz que no ha acabado lleva «Sin horno», que pregunta «¿Sin horno?»: «Este paso» o «Todo el pan». Si la masa ya está dentro, sale en ese momento: la espera no vuelve a empezar y lo que le falta va enfriándose en la encimera; el paso lo dice («Horno con luz hasta las 10:30»). Antes de empezar es un interruptor (se pone y se quita sin consecuencias); en marcha, un botón (pasa algo y se rehace el plan). Las esperas quitadas van en la petición (`ovenLightRefused`) y las salidas, en la horneada (`ovenLightOut`).
  - **Con Home Assistant (decidido, 8 dic 2026)**: el usuario mantiene el horno a su temperatura a mano, encendiendo y apagando la luz, con un termómetro de Home Assistant dentro y su aviso de temperatura (avisa al llegar a una temperatura —apagar— y al bajar un grado de ella —encender—). La app no cambia ese aviso: lo pone a la temperatura del horno con luz del plan mientras haya algo dentro (desde que se marca el refresco, o el paso con manos de antes del bloque o de la fermentación final, hasta «Sin horno» o el siguiente paso hecho que no sea un pliegue) y lo quita al salir todo; si el usuario lo quita con la masa dentro, no lo vuelve a poner. En «Hoy», la espera que está dentro enseña lo que marca el termómetro, y al acabar cada espera se guarda la temperatura media que marcó (con cada lectura pesando lo que duró), que se guarda con la horneada y sale en el paso y en «Copiar plan para Claude». Esa media aún no la usa el planificador: primero hay que ver qué marca el horno de verdad en unas horneadas. Se configura en Ajustes › Home Assistant (dirección, termómetro, aviso y token); sin configurar o sin conexión, todo sigue igual.
- **Huecos (decidido).** El usuario marca en ajustes sus huecos habituales (dormir, trabajar) y los puede cambiar para un día. Los pasos con manos no caen en un hueco; las esperas sí.
- **Palancas**: cantidad de fermento (dentro del rango de la receta), sitio y temperatura del agua, y hora de inicio.
- **Salida (decidido)**: un solo plan, el mejor que encuentra la app. Se enseña como una línea de tiempo y la lista de pasos con hora: lo que haces y lo que fermenta o espera, con cuánto dura y, en las fermentaciones, dónde (decidido, 6 dic 2026: antes solo salían los pasos con manos). Los pliegues seguidos van en una fila, y los panes que entran juntos al horno también («Meter al horno los 2 panes»). Los controles no salen: son el final de su fermentación.
- **Cómo elige (decidido)**, con reglas fijas y en este orden. No hay ajuste de preferencias.
  1. Descarta los planes con un paso con manos dentro de un hueco, y los que dejan la masa madre (o la masa) pasada en un hueco: una espera de fermentación fuera de la nevera que, por no poder atenderla, se alarga más de un 25 % sobre lo previsto (el margen de la penalización por espera alargada). Para llegar al control dentro de ese margen el planificador mueve la hora de empezar, el inóculo del último refresco o la fermentación final a la nevera. (Primera prueba en el iPhone, 5 dic 2026: un refresco de las 15:00 llegaba a su punto a las 2:15 y nadie lo miraba hasta las 7:30.)
  2. Descarta los planes que no llegan a la hora pedida. **Y la hora pedida es la hora (decidido, 22 dic 2026)**: el pan se quiere a esa hora, no la noche de antes aunque se pueda empezar ya. Cada hora de adelanto penaliza 20 puntos (antes, 1): el plan empieza más tarde o lleva la fermentación final a la nevera, y solo acaba mucho antes si no hay otra forma (listo antes de poder hornear por la mañana). Lo que elige el usuario manda sobre la hora: con la fermentación final encendida en el horno con luz, la nevera solo sale si en el horno no cabe.
  3. Entre los que quedan, elige el que da mejor pan según las reglas de la receta. Reglas de partida para el trigo: masa madre usada en su pico, no pasada; masa madre entre el 15 % y el 20 %; masa a 24–26 °C al amasar y mientras fermenta, sin forzar con calor; refrescos de masa madre a 25–28 °C de media, porque en frío la masa madre se acidifica y a 28–30 °C sale más suave (hoja del taller); nevera para la fermentación final cuando en casa hace calor o cuando sobra mucho tiempo. Cada receta trae sus propias reglas.
  4. Si hay empate, elige el que tiene menos pasos con manos.
- Si ningún plan encaja, la app lo dice y enseña el más cercano con el conflicto marcado: primero uno sin nada pasado en un hueco (un pan que llega tarde aún sale bien; uno pasado, no), después el que tiene menos conflictos y, entre esos, el que menos se retrasa. Si empezando lo antes posible algo se pasa en un hueco, prueba a empezar más tarde, de hora en hora.
- Cómo se buscan los planes candidatos (fuerza bruta sobre las palancas, u otro método) y cómo se puntúa la regla 3 es decisión del constructor. Tiene que responder en menos de un segundo en el iPhone. Caso de prueba: con los datos del 3 de octubre (casa a 24 °C de día, masa madre al 26 %), la app no tiene que elegir el plan que se pasó.

### 7.6 Acompañante (decidido)

- Lista de pasos con estado: hecho, en curso, pendiente, control.
- Cada paso se marca al hacerlo; la hora real queda guardada.
- Notificaciones locales para el siguiente paso con manos y para cada control. Se reprograman al replanificar. Un paso que empieza en menos de 10 minutos no avisa: quien acaba de empezar el plan o de marcar un paso está delante de la app.
- **Actividad en directo** (pantalla de bloqueo y Dynamic Island): solo con la horneada en marcha, desde que se marca el primer paso. Un pan planificado para dentro de días no pone una cuenta atrás en la pantalla de bloqueo hasta entonces: lo que avisa de que toca empezar es la alarma del primer paso (decisión del usuario, 2026-12-06).
- Con varios refrescos, cada uno lleva su número («Primer refresco», «Segundo refresco») y su control pregunta por él («¿Está listo el primer refresco?»); con uno solo, «Refrescar la masa madre» y «¿Está lista la masa madre?».
- **Cancelar un pan**: «Cancelar este pan», con confirmación, quita la horneada en curso sin guardarla en el historial ni aprender de ella; las masas madre no cambian. Con ella se van sus avisos y la actividad en directo.
- **Puntos de control (decidido)**: la app pregunta «¿Está lista?», enseña dos o tres señales cortas y ofrece tres respuestas: «Sí», «Todavía no», «Se ha pasado». Cada receta define, por control, las señales y lo que hace la app con cada respuesta. Señales de partida:
  - Masa madre de trigo: crece 2× o más (una firme, 2–2,5× ya es pico), techo abombado, burbujas en el cristal, huele a yogur.
  - Masa madre de centeno: no crece mucho; la superficie se abomba, se agrieta y tiene agujeritos; huele claramente ácida.
  - Bloque de trigo: crece 50–75 %, bordes abombados, burbujas, tiembla al mover el recipiente.
  - Centeno en molde: casi llega al borde, la superficie empieza a agrietarse.
  - Horneado: el centro llega a 98 °C (centeno).
- **Ajuste automático (decidido)**: con «Todavía no» o «Se ha pasado», la app rehace sola lo que queda, respetando los huecos, y enseña un aviso corto con lo que ha cambiado (lo viejo tachado, lo nuevo al lado) y un único botón «Vale». Ejemplos: «todavía no» en un refresco → más masa madre y agua más templada en el siguiente; «todavía no» sin tiempo → no refrescar, nuevo control más tarde; «se ha pasado» → usarla igual y enfriar el agua del paso siguiente.
- **Red de seguridad**: si la masa madre va muy lenta y el horario no da, la app puede añadir 2–3 g de levadura fresca a la masa final, como un paso más del plan.
- **Pasos marcados tarde (propuesta)**: si el usuario marca un paso más tarde de lo previsto, la app recalcula sola las horas siguientes desde la hora real. No hay ningún botón para esto.
- **Copiar plan para Claude (decidido)**: un botón copia en texto la receta, las cantidades, el plan, los eventos reales y los controles, para pegarlo en una conversación.

### 7.7 Aprendizaje (decidido)

- Cada horneada guarda el plan elegido, las horas reales, lo que se marcó en cada control, las temperaturas y una nota final libre.
- En cada control, la app compara el tiempo previsto con el real y actualiza el factor de velocidad del fermento: uno por masa madre y uno para la levadura **(propuesta)**.
- La siguiente previsión usa la regla de temperatura multiplicada por ese factor. Cómo se suaviza la actualización (media móvil u otro método) es decisión del constructor; no tiene que saltar por una sola horneada rara.
- El factor no se enseña en la app **(decidido)**. Sí va en el texto de «copiar plan para Claude» y en los datos sincronizados.

### 7.8 Guía

- Pantalla de guía con entradas cortas: términos («templada» = 26–28 °C; «trabajar en el bol»), porcentaje del panadero, el triángulo temperatura–tiempo–fermento, comportamiento de la masa madre, el horno con sus tres recipientes, conservación del pan (tela de algodón o lino, no plástico).
- Cada paso del plan tiene un «¿por qué?» plegado, y sus términos enlazan a la guía.
- Fuentes: las hojas del taller y las notas a mano del usuario. Texto con palabras propias (ver §5).

## 8. Recetas de la primera versión (decidido)

**Pan básico de trigo** (fórmula de las hojas: harina 100 %, agua 60–65 %, sal 2 %), con estos fermentos:

- Levadura directa (2–10 g por 500 g de harina, según el tiempo).
- Fermento de víspera: 200 g de harina + 120 g de agua + 1 g de levadura por 500 g de harina total, 12–14 h, o nevera.
- Masa madre de trigo: 15–40 % de la harina **(propuesta, de las conversaciones: 26 % se pasó con calor)**.
- Recipiente: suelto (por defecto), molde u olla. Los tres, unos 10 min a 250 °C y unos 30 a 200 °C, 40 min en total **(decidido, el usuario, 5 dic 2026: «eso lo iré viendo yo, pero al menos para las alarmas»)**. (Antes la olla iba 20 min con tapa a 250 °C + 25 sin tapa a 220–230 °C; ese dato salía de las conversaciones que pegó el usuario, no de las hojas del taller.)
  - Suelto, con vapor (bandeja con agua o agua en la bandeja caliente) la primera fase y sin vapor la segunda.
  - Olla: con tapa la primera fase y sin tapa la segunda. Con una olla, la segunda pieza espera en la nevera.
  - Molde: está hecho si suena hueco al golpear la base al desmoldar (es el control del horno).

**Pan de centeno con escaldado** (hoja de Ibán Yarza):

- Escaldado de víspera: 160 g de centeno integral + 360 g de agua a 90 °C (especias opcionales).
- Masa final: escaldado + 540 g de centeno blanco + 95 g de trigo + 540 g de masa madre de centeno + 400–500 g de agua a 40 °C + 50 g de sirope o miel de caña + 22 g de sal (levadura opcional, 15–25 g).
- Pasos: mezclar, 15 min de reposo, trabajar 5–10 min en el bol con la mano mojada, molde hasta algo más de la mitad (molde de 20 cm ≈ 700 g), fermentar hasta casi el borde (2,5–3 h sin levadura), 250 °C 10 min y 200 °C hasta unos 70 min en total, centro a 98 °C, desmoldar, 24 h envuelto en papel antes de cortar. El horno (tiempos, temperaturas y los 98 °C) sale de una conversación que pegó el usuario sobre la receta de broa de Ibán Yarza, no de la hoja.
- Cantidad por número de moldes (la receta entera da unos 2,2 kg).
- Recipiente: solo molde (la masa es casi líquida y no se sostiene suelta), con el horno de arriba. **700 g por pieza** (decidido, el usuario, 5 dic 2026: el máximo del molde; antes, 740 g).


## 9. Pantallas (decidido, según la maqueta)

- **Hoy**: la horneada en curso con su lista de pasos (hecho, ahora, pendiente, control) y el hueco de la noche marcado. Cada paso se despliega con sus cantidades y su «¿por qué?». Debajo, «Copiar plan para Claude», «Terminar» (a partir de la hora de listo) y «Cancelar este pan». Sin horneada, botón para empezar una.
- **Nuevo plan**, en tres pasos: el pan → el fermento y la cantidad → cuándo (hora de listo o de inicio, temperatura de casa de día y de noche, el horno con luz (si se usa y a cuántos grados está), huecos). Después, el plan con «Empezar» y, si el horno con luz calienta, cada fermentación que puede ir a él con su interruptor. En «Fermento y cantidad», debajo de piezas y peso, «Cómo lo horneas»: los recipientes de la receta (Suelto, Molde, Olla), cada uno con cuántas piezas caben a la vez y su peso máximo («2 a la vez · hasta 1 kg»). El peso por pieza no pasa del máximo del recipiente; al cambiar a uno con menos máximo, baja a ese máximo.
- **Masas madre**: lista con gramos y fecha del último refresco. Sin botones.
- **Historial**: horneadas pasadas con su nota, lo previsto frente a lo real y qué cambiar la próxima vez.
- **Guía**: términos e ideas.
- **Ajustes**: huecos, sitios, equipo (panes sueltos a la vez, ollas y moldes), amasado y sincronización. **Por pantallas (decidido, 8 dic 2026)**, como los Ajustes del iPhone, para no bajar por una lista larga: la principal tiene una fila por pantalla con su resumen debajo del nombre. «Casa»: «Cuándo no puedo» («Dormir», «2 huecos»), «Temperaturas» (casa de día y de noche y el horno con luz: «21 / 19 °C · horno 27 °C») y «Equipo» («2 sueltos · 1 olla · 2 moldes de 20 cm»). «Conexiones»: «Copia en GitHub» y «Home Assistant», con su estado (en naranja si hay algo que mirar; el conflicto, con globo). Dentro de cada conexión, arriba el estado y lo que se puede pedir; una vez configurada, los campos van plegados en «Conexión».

El aspecto final se decide más adelante; la maqueta solo fija qué hay en cada pantalla.

## 10. Qué queda al constructor

- La regla de temperatura y su fuente.
- El método de búsqueda del planificador.
- El suavizado del aprendizaje.
- El formato exacto de los JSON de recetas, fermentos y guía.
- La estructura interna de los módulos, siguiendo `gym-companion-ios/CLAUDE.md`.
- El orden de los cortes de trabajo, con una condición: el motor (§7.3–7.5) va primero, con tests, antes de la interfaz.
- La interfaz no espera a las maquetas **(propuesta)**: primero pantallas funcionales con componentes estándar de SwiftUI; el aspecto se cambia después, con maquetas que el agente propone y el usuario elige.

## 11. Después de la primera versión

1. Ampliar `ios-signer` a varias apps (en `home-nas`). Hace falta para instalar en el iPhone. Antes, comprobar si la app del reloj de gym cuenta como una de las 3 apps firmadas.
2. Chapata y focaccia, con biga y poolish (hoja: biga de víspera, 14–18 h; masa final muy hidratada; focaccia con patata cocida).
3. Brioche (amasado en fases: primero la masa, después el azúcar en tres partes, después la mantequilla fría; madre joven a 40 °C para la versión con masa madre).
4. Esquema Detmold de tres fases para el centeno.
5. App del reloj.
