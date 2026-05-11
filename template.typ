// Plantilla compartida para los TPs de Bases de Datos.
// Extraída del TP de ORMs (mayo 2026, equipo 11).
//
// Uso típico:
//
//   #import "../template.typ": tp-report, resumen
//
//   #show: tp-report.with(
//     tp-number: 1,
//     short-title: "Normalización a 3NF",
//     title-display: [Diseño Estructural y \ Normalización a 3NF],
//     fecha: "10 de mayo de 2026",
//   )
//
//   #resumen[Texto del resumen ...]
//
//   = Consigna
//   ...

#let integrantes = (
  ("Tomás Corzo", "110130"),
  ("Rodrigo Velez", "98256"),
  ("Juan Ignacio Brugger", "103583"),
  ("Felipe Abad Mustillo", "109116"),
  ("Ramiro Gareis", "108092"),
)

#let autores = integrantes.map(i => i.at(0))

// ---------------------------------------------------------------------------
// Bloque de resumen (caja gris)
// ---------------------------------------------------------------------------

#let resumen(body) = block(
  fill: luma(245),
  inset: 10pt,
  radius: 3pt,
  width: 100%,
)[
  *Resumen.* #body
]

// ---------------------------------------------------------------------------
// Plantilla principal: aplica vía `#show: tp-report.with(...)`
// ---------------------------------------------------------------------------

#let tp-report(
  tp-number: 1,
  short-title: "Trabajo Práctico",
  title-display: [Título del trabajo],
  fecha: "10 de mayo de 2026",
  profesor: "Hernán Daniel Merlino",
  equipo: 11,
  body,
) = {
  set document(title: short-title, author: autores)
  set text(font: "New Computer Modern", size: 10.5pt, lang: "es", region: "AR")
  set par(justify: true, leading: 0.6em, first-line-indent: 0pt)

  show raw: set text(font: "DejaVu Sans Mono", size: 9pt)

  set table(
    stroke: 0.4pt + luma(120),
    inset: (x: 6pt, y: 5pt),
  )
  show table.cell.where(y: 0): set text(weight: "bold")

  // -------- Carátula --------
  set page(
    paper: "a4",
    margin: (x: 2.3cm, top: 2.3cm, bottom: 2.5cm),
    numbering: none,
  )

  align(center)[
    #v(1cm)

    #text(13pt)[Universidad de Buenos Aires]

    #text(13pt)[Facultad de Ingeniería]

    #v(0.6cm)

    #line(length: 60%, stroke: 0.6pt)

    #v(2.5cm)

    #text(11pt, weight: "bold")[Bases de Datos]

    #v(0.4em)

    #text(10.5pt)[Trabajo Práctico N°#h(0.15em)#str(tp-number)]

    #v(2.5cm)

    #text(19pt, weight: "bold")[
      #title-display
    ]

    #v(2.5cm)

    #grid(
      columns: (auto, auto),
      column-gutter: 0.6cm,
      row-gutter: 0.5em,
      align: (right, left),
      text(weight: "bold")[Profesor:], [#profesor],
      text(weight: "bold")[Equipo:], [#str(equipo)],
    )

    #v(1.2cm)

    #text(weight: "bold")[Integrantes]

    #v(0.4em)

    #grid(
      columns: (auto, auto),
      column-gutter: 1.2cm,
      row-gutter: 0.45em,
      align: (left, right),
      ..integrantes.map(i => ([#i.at(0)], [Padrón #i.at(1)])).flatten()
    )

    #v(1fr)

    #text(10pt)[Buenos Aires, #fecha]
  ]

  pagebreak()

  // -------- Estilos de heading para el resto del documento --------
  set heading(numbering: "1.")
  show heading.where(level: 1): it => block(above: 1.4em, below: 0.8em)[
    #set text(size: 13pt, weight: "bold")
    #it
  ]
  show heading.where(level: 2): it => block(above: 1em, below: 0.5em)[
    #set text(size: 11pt, weight: "bold")
    #it
  ]

  // -------- Índice (numeración romana) --------
  set page(numbering: "i")
  counter(page).update(1)

  align(center)[
    #text(15pt, weight: "bold")[Índice]
  ]

  v(0.5em)

  outline(
    title: none,
    indent: 1em,
    depth: 2,
  )

  pagebreak()

  // -------- Cuerpo (numeración arábiga, reinicia en 1) --------
  set page(numbering: "1")
  counter(page).update(1)

  body
}
