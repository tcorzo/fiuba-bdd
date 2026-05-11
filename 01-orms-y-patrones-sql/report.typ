#set document(
  title: "Análisis comparativo de Object-Relational Mappers y patrones de acceso a SQL",
  author: (
    "Tomás Corzo",
    "Rodrigo Velez",
    "Juan Ignacio Brugger",
    "Felipe Abad Mustillo",
    "Ramiro Gareis",
  ),
)

#set text(font: "New Computer Modern", size: 10.5pt, lang: "es", region: "AR")
#set par(justify: true, leading: 0.6em, first-line-indent: 0pt)

#show raw: set text(font: "DejaVu Sans Mono", size: 9pt)

#set table(
  stroke: 0.4pt + luma(120),
  inset: (x: 6pt, y: 5pt),
)
#show table.cell.where(y: 0): set text(weight: "bold")

// ---------------------------------------------------------------------------
// Carátula
// ---------------------------------------------------------------------------

#set page(
  paper: "a4",
  margin: (x: 2.3cm, top: 2.3cm, bottom: 2.5cm),
  numbering: none,
)

#align(center)[
  #v(1cm)

  #text(13pt)[Universidad de Buenos Aires]

  #text(13pt)[Facultad de Ingeniería]

  #v(0.6cm)

  #line(length: 60%, stroke: 0.6pt)

  #v(2.5cm)

  #text(11pt, weight: "bold")[Bases de Datos]

  #v(0.4em)

  #text(10.5pt)[Trabajo Práctico N°#h(0.15em)1]

  #v(2.5cm)

  #text(19pt, weight: "bold")[
    Análisis comparativo de \
    Object-Relational Mappers y \
    patrones de acceso a SQL
  ]

  #v(2.5cm)

  #grid(
    columns: (auto, auto),
    column-gutter: 0.6cm,
    row-gutter: 0.5em,
    align: (right, left),
    text(weight: "bold")[Profesor:], [Hernán Daniel Merlino],
  )

  #v(1.2cm)

  #text(weight: "bold")[Integrantes]

  #v(0.4em)

  #grid(
    columns: (auto, auto),
    column-gutter: 1.2cm,
    row-gutter: 0.45em,
    align: (left, right),
    [Tomás Corzo], [Padrón 110130],
    [Rodrigo Velez], [Padrón 98256],
    [Juan Ignacio Brugger], [Padrón 103583],
    [Felipe Abad Mustillo], [Padrón 109116],
    [Ramiro Gareis], [Padrón 108092],
  )

  #v(1fr)

  #text(10pt)[Buenos Aires, 5 de mayo de 2026]
]

#pagebreak()

// ---------------------------------------------------------------------------
// Índice
// ---------------------------------------------------------------------------

#set page(numbering: "i")
#counter(page).update(1)

#set heading(numbering: "1.")
#show heading.where(level: 1): it => block(above: 1.4em, below: 0.8em)[
  #set text(size: 13pt, weight: "bold")
  #it
]
#show heading.where(level: 2): it => block(above: 1em, below: 0.5em)[
  #set text(size: 11pt, weight: "bold")
  #it
]

#align(center)[
  #text(15pt, weight: "bold")[Índice]
]

#v(0.5em)

#outline(
  title: none,
  indent: 1em,
  depth: 2,
)

#pagebreak()

// ---------------------------------------------------------------------------
// Cuerpo
// ---------------------------------------------------------------------------

#set page(numbering: "1")
#counter(page).update(1)

#align(center)[
  #text(15pt, weight: "bold")[
    Análisis comparativo de Object-Relational Mappers \
    y patrones de acceso a SQL
  ]
]

#v(0.6em)

#block(
  fill: luma(245),
  inset: 10pt,
  radius: 3pt,
  width: 100%,
)[
  *Resumen.* El presente informe compara ocho herramientas y patrones
  representativos para el acceso a bases de datos relacionales desde código
  de aplicación: ActiveRecord, Hibernate/JPA, SQLAlchemy, Entity Framework
  Core, Prisma, GORM, Diesel y sqlc. Se las contrasta a lo largo de cinco
  ejes —ecosistema de lenguaje, patrón de diseño, garantías de tipado,
  superficie de funcionalidades y rendimiento en tiempo de ejecución— y se
  cierra con una guía de selección para las cargas de trabajo típicas de un
  proyecto de cátedra. El objetivo no es coronar un ganador sino clarificar
  las contrapartidas que las y los desarrolladores efectivamente enfrentan.
]

= Consigna

Investigar el panorama actual de herramientas para el acceso a bases de datos relacionales desde código de aplicación y elaborar un informe que ahonde en sus características y diferencias

= Introducción y definiciones

Un Object-Relational Mapper (ORM) traduce entre grafos de objetos en
memoria y filas relacionales. Martin Fowler, en _Patterns of Enterprise
Application Architecture_, identifica los dos diseños dominantes:

- *Active Record* — cada clase de entidad está vinculada a una tabla; los
  métodos de persistencia (`save`, `update`, `destroy`) viven sobre la
  propia instancia. El patrón es productivo para aplicaciones con forma
  CRUD porque requiere muy poco código de unión, pero acopla la lógica de
  dominio a las cuestiones de persistencia.
- *Data Mapper* — una capa de mapeo separada media entre entidades
  ignorantes de la persistencia y la base de datos. El desacoplamiento
  habilita modelos de dominio más ricos a cambio de una mayor cantidad de
  configuración.

Dos familias adicionales conviven hoy con los ORMs clásicos:

- *Herramientas schema-first con cliente generado*, como Prisma, leen un
  DSL de esquema y emiten un cliente tipado. No hay jerarquía de clases
  ni mapa de identidad; la salida son registros tipados planos.
- *Generadores de código a partir de SQL y DSLs verificados en tiempo de
  compilación*, como sqlc, Diesel, SQLx y jOOQ, leen SQL escrito por la
  persona usuaria o bien embeben SQL dentro del sistema de tipos del
  lenguaje anfitrión. El resultado es un rendimiento cercano al SQL crudo
  con garantías comprobadas en compilación, a costa de ergonomía y
  portabilidad.

= Herramientas analizadas

== ActiveRecord (Ruby on Rails)

La implementación canónica del patrón que lleva su nombre. Convención
sobre configuración: una tabla `users` se mapea a un modelo `User` sin
código boilerplate. El DSL encadenable —`User.active.joins(:orders)
.where(total: 10..)`— ha sido ampliamente imitado. Se apoya intensivamente
en reflexión y dinamismo, ya que las consultas se construyen y envían en
tiempo de ejecución. Las asociaciones lazy hacen que el problema N+1 sea
un tropiezo frecuente, mitigado mediante `includes`, `preload` y
`eager_load`.

== Hibernate / JPA (Java)

Implementa la especificación JPA. Se centra en el _persistence context_:
un mapa de identidad de alcance de sesión con _dirty checking_ y proxies
lazy para asociaciones. Las consultas pueden escribirse en HQL/JPQL, en la
API Criteria o directamente en SQL nativo. El caché de primer nivel
(sesión) y un caché de segundo nivel opcional reducen los viajes a la
base. Es una herramienta poderosa, pero la curva de aprendizaje y la
superficie de tropiezos —`LazyInitializationException`, productos
cartesianos por _fetching_ excesivamente eager— resulta considerable.

== SQLAlchemy (Python)

Dos capas que cooperan: _Core_, un lenguaje de expresiones SQL y _toolkit_
de esquema; y _ORM_, una capa de _unit of work_ y mapa de identidad por
encima. Esta dualidad permite descender hasta la construcción tipada de
consultas cuando el ORM no es la herramienta correcta. Posee soporte async
desde la versión 1.4 y una API completamente tipada de estilo 2.0 a partir
de la versión 2.0. Es elogiada con frecuencia por ser explícita allí donde
ActiveRecord es implícita.

== Entity Framework Core (.NET / C\#)

El ORM principal de Microsoft. Las consultas se escriben en LINQ y se
traducen a SQL en tiempo de ejecución, con soporte de _compiled queries_
que amortiza el costo de la traducción. Ofrece seguimiento de cambios,
migraciones a través de `dotnet ef` y un pipeline de interceptores. EF
Core es notoriamente más rápido que su predecesor EF6 y compite con
ADO.NET ajustado a mano en muchas cargas de trabajo.

== Prisma (TypeScript / Node)

Schema-first: un DSL `schema.prisma` constituye la fuente de verdad, a
partir del cual se generan un cliente tipado y las migraciones. El cliente
devuelve objetos tipados planos en lugar de instancias de entidad; no hay
mapa de identidad. Hasta la versión 6 un motor de consultas escrito en
Rust se interponía entre el cliente y la base de datos; las versiones
recientes mueven ese motor al runtime de TypeScript.

== GORM (Go)

El ORM más popular del ecosistema Go. API de sabor Active Record, _hooks_
basados en reflexión, auto-migraciones y consultas encadenables. El costo
de la reflexión es real y suele citarse como la razón por la que muchos
equipos migran a sqlc, sqlx o pgx en los caminos calientes.

== Diesel (Rust)

Un DSL de consultas verificado en tiempo de compilación. El esquema se
genera a partir de las migraciones; las consultas que referencian columnas
inexistentes o tipos incompatibles fallan al compilar. Originalmente
sincrónico; `diesel-async` agrega soporte async sobre `tokio-postgres` y
`deadpool`. Es macro-intensivo y empinado los primeros días, pero
extremadamente seguro una vez que el esquema vive en `schema.rs`.

== sqlc (Go)

Un «anti-ORM»: la persona desarrolladora escribe SQL en archivos `.sql`
anotados con directivas `-- name: GetUserByID :one`, y `sqlc generate`
produce funciones Go idiomáticas con argumentos tipados y filas de
retorno. No hay ORM en tiempo de ejecución; el código generado utiliza
`database/sql` o `pgx` directamente. Combina muy bien con herramientas
externas de migración (`goose`, `golang-migrate`) que sqlc deliberadamente
no reemplaza.

= Tablas comparativas

Las tres tablas siguientes resumen las herramientas relevadas a lo largo
de los ejes más relevantes para una asignatura de bases de datos:
ecosistema y patrón (Tabla~@tbl-overview), superficie de funcionalidades
(Tabla~@tbl-features) y características de rendimiento
(Tabla~@tbl-perf).

#figure(
  caption: [Resumen de lenguaje, patrón y tipado.],
  table(
    columns: (1.3fr, 1fr, 1.45fr, 1.25fr, 0.7fr),
    align: (left, left, left, left, center),
    table.header([Herramienta], [Lenguaje], [Patrón], [Tipado], [Desde]),
    [ActiveRecord], [Ruby], [Active Record], [Dinámico, en runtime], [2004],
    [Hibernate/JPA], [Java], [Data Mapper], [Estático, queries en runtime], [2001],
    [SQLAlchemy], [Python], [Core + Data Mapper], [Gradual (PEP 484)], [2006],
    [EF Core], [C\# / .NET], [Data Mapper + LINQ], [Estático, LINQ compilado], [2016],
    [Prisma], [TypeScript], [Schema-first generado], [Estático, generado], [2019],
    [GORM], [Go], [Pseudo Active Record], [Estático, queries en runtime], [2013],
    [Diesel], [Rust], [DSL en compilación], [Estático, en compilación], [2016],
    [sqlc], [Go], [SQL-first, codegen], [Estático, generado], [2019],
  ),
) <tbl-overview>

#figure(
  caption: [Superficie de funcionalidades. «Escape» indica una vía idiomática hacia SQL crudo.],
  table(
    columns: (1.2fr, 1.1fr, 1fr, 1.1fr, 1fr, 1.05fr),
    align: (left, center, center, center, center, center),
    table.header([Herramienta], [Migraciones], [Async], [Constructor de queries], [Escape a SQL], [Carga eager]),
    [ActiveRecord], [Integradas], [Limitado¹], [Sí], [Sí], [`includes`],
    [Hibernate/JPA], [Flyway/Liquibase²], [Ext. Reactive], [Criteria], [Sí], [`fetch join`],
    [SQLAlchemy], [Alembic], [Sí (1.4+)], [Sí (Core)], [Sí], [`selectinload`],
    [EF Core], [Integradas], [Sí], [LINQ], [Sí], [`Include`],
    [Prisma], [Integradas], [Sí], [API fluida], [`$queryRaw`], [`include`],
    [GORM], [Auto + manuales], [Por goroutines], [Encadenable], [Sí], [`Preload`],
    [Diesel], [Integradas], [`diesel-async`], [DSL tipado], [`sql_query`], [`belonging_to`],
    [sqlc], [Externas³], [En el driver], [No (se escribe SQL)], [Nativo], [N/A — explícita],
  ),
) <tbl-features>

#par(leading: 0.5em)[
  #text(size: 9pt)[
    ¹ Existe Async ActiveRecord en Rails 7.1+, pero es opcional y limitado.
    ² JPA no especifica migraciones; los equipos suelen combinar Hibernate con Flyway o Liquibase.
    ³ sqlc deliberadamente no provee migraciones; se combina con `goose` o `golang-migrate`.
  ]
]

#figure(
  caption: [Características de rendimiento. «Costo de mapeo» refiere a la materialización por fila.],
  table(
    columns: (1.2fr, 1.45fr, 1fr, 1.2fr, 1.15fr),
    align: (left, left, center, center, center),
    table.header(
      [Herramienta], [Construcción de query], [Costo de mapeo], [Verif. en compilación], [Caché de prep. stmts]
    ),
    [ActiveRecord], [Reflexión en runtime], [Alto], [No], [En el driver],
    [Hibernate/JPA], [Reflexión + proxies], [Alto], [No], [Sí],
    [SQLAlchemy ORM], [Reflexión + caché], [Medio], [No], [Sí],
    [SQLAlchemy Core], [Expr. precompiladas], [Bajo], [No], [Sí],
    [EF Core], [LINQ → IL, cacheado], [Medio-bajo], [Compiled queries], [Sí],
    [Prisma], [Cliente generado], [Bajo-medio], [En generación], [Sí],
    [GORM], [Reflexión en runtime], [Alto], [No], [En el driver],
    [Diesel], [Código expandido por macros], [Bajo], [Sí (compilación)], [Sí],
    [sqlc], [Funciones generadas], [El más bajo], [En generación], [En el driver],
  ),
) <tbl-perf>

= Consideraciones de rendimiento

Las diferencias de rendimiento entre estas herramientas provienen de
cuatro fuentes razonablemente independientes, resumidas en la
Tabla~@tbl-perf y discutidas a continuación.

*Construcción de consultas.* Los ORMs basados en reflexión (ActiveRecord,
GORM, Hibernate) inspeccionan los metadatos de las clases en cada
consulta. Las herramientas con generación o verificación en tiempo de
compilación (sqlc, Diesel, Prisma, _compiled queries_ de EF Core) pagan
ese costo una sola vez al construir el proyecto, dejando el camino en
runtime cercano a las llamadas crudas al driver. Benchmarks públicos
como los escenarios _Fortunes_ y _Multiple queries_ de TechEmpower
muestran consistentemente uno o dos órdenes de magnitud entre los
extremos de este eje cuando las demás variables se mantienen constantes.

*Materialización de objetos.* Hidratar una fila en una entidad rastreada
(Hibernate, EF Core con tracking, ActiveRecord) resulta más caro que
producir una struct plana. SQLAlchemy Core, Diesel y sqlc mapean directo
a registros y se saltean la contabilidad del mapa de identidad. EF Core
ofrece `AsNoTracking()` por la misma razón; SQLAlchemy 2.0 expone
`execution_options(yield_per=...)` junto con resultados de fila
explícitos.

*El problema N+1.* Las asociaciones lazy son cómodas, pero producen una
consulta por fila padre cuando se las recorre dentro de un bucle.
ActiveRecord, GORM, Hibernate y EF Core son por defecto lazy y requieren
que la persona desarrolladora recuerde el _hint_ eager. El `include` de
Prisma es explícito en el sitio de la llamada, y sqlc no posee carga
implícita en absoluto: la cura consiste, sencillamente, en escribir el
join. En código de producción con mucho CRUD, el N+1 figura
consistentemente entre los bugs de rendimiento más reportados.

*Modelo de concurrencia.* Para cargas de trabajo atadas a I/O el driver
de la base suele ser el cuello de botella y, por ende, el soporte async
importa. SQLAlchemy 2.0, EF Core, Prisma y `diesel-async` soportan
`async/await`. Hibernate es fundamentalmente sincrónico (existe Hibernate
Reactive, pero permanece de nicho). Las herramientas en Go (GORM, sqlc)
se apoyan en goroutines más un driver sincrónico, lo cual compone bien
con el lenguaje pero bloquea un hilo del sistema operativo por consulta
en vuelo.

*Una nota sobre los micro-benchmarks.* El orden de la Tabla~@tbl-perf es
ampliamente consistente con los benchmarks publicados, pero cuenta
únicamente parte de la historia. El _batch insert_ de Hibernate,
debidamente ajustado, puede igualar a JDBC crudo. Las _compiled queries_
de EF Core pueden igualar a Dapper. Las operaciones _bulk_ de
ActiveRecord (`insert_all`, `upsert_all`) saltean los callbacks y se
aproximan al INSERT crudo. La pregunta correcta rara vez es «¿cuál ORM
es más rápido?» sino «¿cuál configuración de cuál herramienta resulta lo
suficientemente rápida para la carga de trabajo en cuestión?».

= Criterios de selección

Los criterios de selección están dominados por el ecosistema del
lenguaje: rara vez vale la pena pelearse con el runtime para utilizar una
herramienta fuera del ecosistema. Dentro de un mismo ecosistema, la
contrapartida se da entre productividad (ActiveRecord, Django ORM, EF
Core, Prisma), explicitud con red de seguridad de ORM (SQLAlchemy,
Diesel) y control SQL-first (sqlc, jOOQ, drivers crudos). Para un
proyecto de cátedra de bases de datos donde el SQL en sí mismo forma
parte de lo que se estudia, sqlc, SQLAlchemy Core y Diesel resultan
particularmente atractivos: preservan la fidelidad SQL completa al
tiempo que verifican los tipos en la frontera entre la base de datos y
la aplicación.

= Conclusiones

Las ocho herramientas relevadas se agrupan a lo largo de dos ejes: cómo
se construyen las consultas (reflexión en runtime versus generación en
tiempo de build) y cómo se materializan las filas (en entidades
rastreadas versus registros planos). Los ORMs estilo Active Record
—ActiveRecord, GORM, y en menor medida Hibernate y EF Core cuando se los
emplea de manera ingenua— optimizan la productividad y lo pagan en
runtime mediante reflexión y contabilidad de mapa de identidad. Los
generadores SQL-first (sqlc) y los DSLs verificados en compilación
(Diesel) se ubican en el extremo opuesto, resignando el CRUD libre de
boilerplate a cambio de un rendimiento cercano al SQL crudo y consultas
que fallan al compilar en lugar de fallar en producción. Prisma, EF Core
con _compiled queries_ y SQLAlchemy Core ocupan un punto medio
productivo, donde el esquema se conoce estáticamente y, sin embargo, la
API del día a día sigue siendo de alto nivel.

No existe un ganador universal y los benchmarks publicados lo confirman:
cualquiera de estas herramientas puede volverse rápida o lenta en un
orden de magnitud según cómo se la configure. La elección defendible
consiste, entonces, en seleccionar primero por ecosistema de lenguaje,
luego por dónde sobre la curva productividad-versus-seguridad necesita
situarse el equipo, y finalmente invertir en el trabajo de configuración
—_hints_ de eager loading, _compiled queries_, caché de prepared
statements, escrituras por lotes— que la herramienta elegida recompensa.
La tendencia industrial clara, encarnada por Prisma, sqlc y Diesel, va
de la reflexión en runtime hacia las garantías en tiempo de compilación;
para un contexto de cátedra donde el SQL constituye en sí mismo el
objeto de estudio, esa dirección se alinea naturalmente con el objetivo
pedagógico de la materia.
