# TP 2: Segregación y Capas de Abstracción

**Equipo:** 11
**Fecha de entrega:** 10 de mayo de 2026
**Materia:** Bases de Datos — FIUBA

## Consigna

Diseñe una arquitectura de "interfaz controlada" para una aplicación de
recursos humanos.

## Objetivo

Justificar el uso de **vistas restringidas** y **procedimientos almacenados**
para ocultar la estructura interna de las tablas base ante un posible atacante.

## Entregables esperados

- Modelo de datos base de la aplicación de RRHH (empleados, sueldos, legajos,
  evaluaciones, etc.) con su DDL.
- Catálogo de roles aplicativos (RRHH, gerencia, empleado, auditoría, etc.)
  y la matriz de qué información debe ver cada uno.
- Diseño de la **capa de abstracción**: vistas restringidas que filtran
  columnas y filas según el rol, y procedimientos almacenados que median
  toda operación de escritura.
- Política de permisos: `REVOKE` sobre tablas base, `GRANT` únicamente sobre
  vistas y procedimientos.
- Análisis de superficie de ataque: qué se le revela a un atacante que
  comprometa una cuenta aplicativa contra el esquema base directo vs. contra
  la interfaz controlada. Casos: inyección SQL, exfiltración, escalamiento
  horizontal y vertical.
- Discusión de las contrapartidas (mantenimiento de la capa, rendimiento,
  evolución del esquema).
