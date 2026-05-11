# FIUBA — Bases de Datos

Trabajos prácticos de la materia Bases de Datos (FIUBA), equipo 11.

## Trabajos

| Nro | Título | Directorio |
| --- | --- | --- |
| 01 | Análisis comparativo de ORMs y patrones de acceso a SQL | [`01-orms-y-patrones-sql/`](01-orms-y-patrones-sql/) |
| 02 | Diseño estructural y normalización a 3NF | [`02-normalizacion-3nf/`](02-normalizacion-3nf/) |
| 03 | Segregación y capas de abstracción | [`03-segregacion-capas-abstraccion/`](03-segregacion-capas-abstraccion/) |

## Build

Cada TP se compila con [Typst](https://typst.app/) y [mise](https://mise.jdx.dev/):

```sh
cd 02-normalizacion-3nf
mise run build      # produce report.pdf
mise run watch      # recompila on save
```

Los TPs 02 y 03 comparten la carátula vía [`template.typ`](template.typ) en la raíz del repo
(importado como `/template.typ` con `--root ..`).

## Integrantes

- Tomás Corzo (110130)
- Rodrigo Velez (98256)
- Juan Ignacio Brugger (103583)
- Felipe Abad Mustillo (109116)
- Ramiro Gareis (108092)
