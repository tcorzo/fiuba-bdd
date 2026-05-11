# TP 1: Diseño Estructural y Normalización

**Equipo:** 11
**Fecha de entrega:** 10 de mayo de 2026
**Materia:** Bases de Datos — FIUBA

## Consigna

Dado un esquema de tabla única con datos redundantes de clientes y compras,
realice el proceso de normalización hasta la **Tercera Forma Normal (3NF)**.

## Objetivo

Explicar cómo la eliminación de dependencias transitivas previene la existencia
de "datos fantasmas" y simplifica la auditoría de seguridad.

## Entregables esperados

- Esquema inicial (tabla única no normalizada) con datos de ejemplo.
- Identificación de dependencias funcionales y dependencias transitivas.
- Descomposición paso a paso: 1NF → 2NF → 3NF, justificando cada paso.
- Esquema final en 3NF con claves primarias y foráneas.
- Discusión sobre cómo la 3NF previene "datos fantasmas" (anomalías de
  inserción, actualización y borrado) y cómo facilita la auditoría de
  seguridad (trazabilidad, principio de fuente única de verdad, reducción
  de la superficie de ataque por redundancia).
