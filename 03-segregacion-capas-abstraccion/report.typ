#import "/template.typ": tp-report, resumen

#show: tp-report.with(
  tp-number: 2,
  short-title: "Segregación y capas de abstracción en RRHH",
  title-display: [Segregación y \ Capas de Abstracción],
  fecha: "10 de mayo de 2026",
)

#resumen[
  Este informe diseña una arquitectura de _interfaz controlada_ para la
  base de datos de una aplicación de recursos humanos. La premisa es que
  ninguna cuenta aplicativa debe poder leer ni escribir directamente sobre
  las tablas base: todo acceso de lectura se canaliza a través de *vistas
  restringidas* que filtran columnas y filas según el rol, y toda
  operación de escritura se media a través de *procedimientos almacenados*
  que validan entradas, atan transacciones y registran auditoría. Se
  presenta el modelo de datos normalizado, la matriz de acceso por rol, el
  DDL completo de la capa de vistas y procedimientos, la política de
  permisos asociada, y un análisis exhaustivo de superficie de ataque que
  contrasta este enfoque con el acceso directo a tablas base. Se cierra
  con una discusión franca de las contrapartidas —mantenimiento,
  rendimiento, portabilidad— que el patrón impone.
]

= Consigna

Diseñar una arquitectura de _interfaz controlada_ para una aplicación de
recursos humanos. El objetivo es justificar el uso de vistas restringidas
y procedimientos almacenados para ocultar la estructura interna de las
tablas base ante un posible atacante. Los entregables comprenden el
modelo de datos base de la aplicación, el catálogo de roles aplicativos y
la matriz de qué información debe ver cada uno, el diseño de la capa de
abstracción —vistas restringidas y procedimientos que median las
escrituras—, la política de permisos asociada (`REVOKE` sobre tablas
base, `GRANT` únicamente sobre vistas y procedimientos), un análisis de
superficie de ataque que contrasta lo que se revela ante el compromiso de
una cuenta aplicativa con esquema directo versus con la interfaz
controlada, y una discusión de las contrapartidas del enfoque.

= Introducción

La seguridad de una base de datos suele discutirse en términos de
autenticación y cifrado en tránsito, ítems que ciertamente importan pero
que dejan intacta la pregunta más delicada: una vez que la conexión se
estableció y la sesión se autenticó, ¿qué le es lícito hacer a ese
usuario? El _principio de menor privilegio_ (least privilege) responde
que cada principal debe poseer únicamente los privilegios estrictamente
necesarios para cumplir su función legítima, y ninguno más. Aplicado a la
capa de datos, esto significa que el acceso directo a las tablas base
—aquellas que materializan el esquema lógico— constituye un
*anti-patrón*: viola encapsulamiento, expone columnas sensibles que no
hacen falta para la operación, y le entrega al atacante un mapa completo
del modelo de dominio en el instante en que una cuenta aplicativa se
compromete.

La alternativa que estudiamos en este trabajo es la *interfaz
controlada*, también llamada en la literatura _contract-mediated database
access_. La idea es construir, encima de las tablas base, una capa de
*vistas restringidas* que constituyen la única superficie de lectura, y
una capa de *procedimientos almacenados* que constituyen la única
superficie de escritura. Las cuentas aplicativas reciben permisos
únicamente sobre esa capa; las tablas base permanecen invisibles para
ellas a través de un `REVOKE ALL ... FROM PUBLIC` agresivo y una política
de `GRANT` quirúrgica. Esta arquitectura se entiende mejor por analogía
con la programación orientada a objetos: las tablas base son los
atributos privados de la clase y la capa de vistas y procedimientos es
la interfaz pública. Un cliente del módulo no puede inspeccionar ni
mutar el estado interno; debe ir por los métodos que el módulo expone, y
esos métodos imponen las invariantes.

La aplicación elegida —un sistema de recursos humanos— es un dominio
particularmente fértil para este patrón porque combina datos
intensamente sensibles (sueldos, evaluaciones de desempeño, datos
bancarios, domicilios particulares) con un conjunto rico de roles cuyos
permisos legítimos son muy distintos entre sí. Un sistema de tickets
puede tolerar una matriz de acceso ingenua; un sistema que liquida
sueldos no.

= Dominio: aplicación de RRHH

La aplicación que vamos a modelar es un sistema integral de gestión de
personal para una empresa mediana, con liquidación de sueldos, gestión
de licencias, evaluaciones de desempeño y autoservicio para la persona
empleada. El sistema lo consumen cinco categorías de usuarias y usuarios
distintos, cada una con necesidades genuinamente diferentes:

- *Rol RRHH / Liquidación de sueldos.* El equipo que gestiona altas y
  bajas, mantiene los legajos, configura los conceptos de liquidación y
  corre la liquidación mensual. Necesita lectura amplia sobre todos los
  empleados, escritura controlada sobre legajos y liquidaciones, y nunca
  ve la información de evaluaciones cualitativas a menos que se hayan
  cerrado y publicado.
- *Rol Gerencia de área.* La persona que tiene reportes directos.
  Necesita ver la información operativa de su equipo: quiénes están a
  cargo, qué puesto ocupan, su antigüedad, evaluaciones que ella misma
  cargó. *No* necesita ver el sueldo individual del subordinado —ese
  dato lo administra RRHH—, aunque sí puede consumir agregados
  presupuestarios del área.
- *Rol Empleado (autoservicio).* La persona empleada que accede al
  portal para consultar su propio legajo, recibo de sueldo, saldo de
  licencias y datos personales, y para iniciar trámites acotados (cambio
  de domicilio, pedido de licencia). Su acceso de lectura está
  rigurosamente limitado a la fila que le pertenece.
- *Rol Auditoría / Compliance.* Lectura amplia, escritura nula. Necesita
  trazabilidad: quién modificó qué, cuándo, qué valor anterior se
  reemplazó. Trabaja sobre tablas de bitácora, no sobre las tablas
  operativas.
- *Rol Administrador de sistema.* Mantenimiento técnico del esquema y de
  los catálogos. Es la única cuenta que toca tablas base, y se reserva
  para tareas de DBA. La aplicación nunca se conecta como administrador.

Esta enumeración importa porque cada rol va a recibir su propia familia
de vistas y procedimientos, calibrados a sus necesidades reales y
exclusivamente a esas necesidades.

= Modelo de datos base

A continuación presentamos el DDL de las tablas centrales. El modelo
está normalizado a tercera forma normal (3NF), con claves primarias
sustitutivas (`SERIAL` / `BIGSERIAL`), claves foráneas explícitas,
restricciones `CHECK` para enumeraciones de estado, `NOT NULL` donde
corresponde, y `UNIQUE` para las claves de negocio. El motor de
referencia es PostgreSQL 15; las diferencias con Oracle y SQL Server las
discutimos en la sección de política de permisos.

```sql
-- Catálogo de departamentos.
CREATE TABLE rrhh.departamentos (
    id              SERIAL PRIMARY KEY,
    nombre          VARCHAR(80) NOT NULL UNIQUE,
    centro_costos  VARCHAR(20) NOT NULL,
    activo          BOOLEAN NOT NULL DEFAULT TRUE
);

-- Catálogo de puestos, independiente del departamento concreto.
CREATE TABLE rrhh.puestos (
    id              SERIAL PRIMARY KEY,
    titulo          VARCHAR(80) NOT NULL UNIQUE,
    categoria       VARCHAR(20) NOT NULL
                    CHECK (categoria IN ('JR','SSR','SR','LEAD','MGR','DIR')),
    descripcion     TEXT
);

-- Datos identificatorios y de contacto del empleado.
-- La columna `dni` es UNIQUE; el `email_corporativo` también.
CREATE TABLE rrhh.empleados (
    id                  BIGSERIAL PRIMARY KEY,
    dni                 VARCHAR(15) NOT NULL UNIQUE,
    apellido            VARCHAR(80) NOT NULL,
    nombre              VARCHAR(80) NOT NULL,
    fecha_nacimiento    DATE NOT NULL,
    email_corporativo   VARCHAR(120) NOT NULL UNIQUE,
    email_personal      VARCHAR(120),
    telefono            VARCHAR(40),
    domicilio_calle     VARCHAR(120),
    domicilio_numero    VARCHAR(10),
    domicilio_ciudad    VARCHAR(80),
    domicilio_provincia VARCHAR(80),
    estado              VARCHAR(20) NOT NULL DEFAULT 'ACTIVO'
                        CHECK (estado IN ('ACTIVO','LICENCIA','EGRESADO')),
    fecha_alta          DATE NOT NULL,
    fecha_baja          DATE,
    CHECK (fecha_baja IS NULL OR fecha_baja >= fecha_alta)
);

-- Información laboral sensible. Se separa del resto del empleado a
-- propósito: muy poca gente puede leer esta tabla.
CREATE TABLE rrhh.legajos (
    empleado_id         BIGINT PRIMARY KEY
                        REFERENCES rrhh.empleados(id),
    legajo_numero       VARCHAR(20) NOT NULL UNIQUE,
    cuil                VARCHAR(15) NOT NULL UNIQUE,
    cbu                 VARCHAR(22) NOT NULL,
    banco               VARCHAR(80) NOT NULL,
    obra_social         VARCHAR(80),
    sueldo_basico       NUMERIC(12,2) NOT NULL CHECK (sueldo_basico > 0),
    modalidad           VARCHAR(20) NOT NULL
                        CHECK (modalidad IN ('RELACION_DEP','MONOTRIB','CONTRATO')),
    fecha_ingreso       DATE NOT NULL
);

-- Historial de puestos: empleado, puesto, departamento, gerente,
-- rango de vigencia. Es la fuente de verdad para «quién reporta a
-- quién en tal fecha».
CREATE TABLE rrhh.historial_puestos (
    id              BIGSERIAL PRIMARY KEY,
    empleado_id     BIGINT NOT NULL REFERENCES rrhh.empleados(id),
    puesto_id       INT NOT NULL REFERENCES rrhh.puestos(id),
    departamento_id INT NOT NULL REFERENCES rrhh.departamentos(id),
    gerente_id      BIGINT REFERENCES rrhh.empleados(id),
    desde           DATE NOT NULL,
    hasta           DATE,
    CHECK (hasta IS NULL OR hasta > desde),
    CHECK (gerente_id IS NULL OR gerente_id <> empleado_id)
);
CREATE INDEX ix_hist_emp_vig ON rrhh.historial_puestos(empleado_id, desde, hasta);

-- Conceptos de liquidación: básico, antigüedad, presentismo, premios,
-- descuentos, aportes. Es un catálogo configurable por RRHH.
CREATE TABLE rrhh.conceptos_liquidacion (
    id          SERIAL PRIMARY KEY,
    codigo      VARCHAR(20) NOT NULL UNIQUE,
    descripcion VARCHAR(120) NOT NULL,
    signo       CHAR(1) NOT NULL CHECK (signo IN ('+','-')),
    tipo        VARCHAR(20) NOT NULL
                CHECK (tipo IN ('REMUN','NO_REMUN','APORTE','RETENCION'))
);

-- Liquidación mensual: cabecera por empleado y período.
CREATE TABLE rrhh.liquidaciones (
    id              BIGSERIAL PRIMARY KEY,
    empleado_id     BIGINT NOT NULL REFERENCES rrhh.empleados(id),
    periodo         CHAR(6) NOT NULL CHECK (periodo ~ '^[0-9]{6}$'),
    fecha_emision   DATE NOT NULL,
    total_bruto     NUMERIC(12,2) NOT NULL,
    total_aportes   NUMERIC(12,2) NOT NULL,
    total_neto      NUMERIC(12,2) NOT NULL,
    estado          VARCHAR(20) NOT NULL DEFAULT 'BORRADOR'
                    CHECK (estado IN ('BORRADOR','APROBADA','PAGADA','ANULADA')),
    UNIQUE (empleado_id, periodo)
);

-- Detalle por concepto.
CREATE TABLE rrhh.liquidaciones_detalle (
    liquidacion_id  BIGINT NOT NULL REFERENCES rrhh.liquidaciones(id),
    concepto_id     INT NOT NULL REFERENCES rrhh.conceptos_liquidacion(id),
    importe         NUMERIC(12,2) NOT NULL,
    PRIMARY KEY (liquidacion_id, concepto_id)
);

-- Evaluaciones cualitativas, cargadas por el gerente directo.
CREATE TABLE rrhh.evaluaciones_desempenho (
    id              BIGSERIAL PRIMARY KEY,
    empleado_id     BIGINT NOT NULL REFERENCES rrhh.empleados(id),
    evaluador_id    BIGINT NOT NULL REFERENCES rrhh.empleados(id),
    periodo         CHAR(6) NOT NULL CHECK (periodo ~ '^[0-9]{6}$'),
    nota            NUMERIC(3,1) NOT NULL CHECK (nota BETWEEN 1.0 AND 5.0),
    comentarios     TEXT,
    estado          VARCHAR(20) NOT NULL DEFAULT 'BORRADOR'
                    CHECK (estado IN ('BORRADOR','PUBLICADA','OBJETADA')),
    fecha_carga     TIMESTAMP NOT NULL DEFAULT now(),
    UNIQUE (empleado_id, periodo)
);

-- Licencias (vacaciones, enfermedad, estudio, sin goce).
CREATE TABLE rrhh.licencias (
    id              BIGSERIAL PRIMARY KEY,
    empleado_id     BIGINT NOT NULL REFERENCES rrhh.empleados(id),
    tipo            VARCHAR(20) NOT NULL
                    CHECK (tipo IN ('VACACIONES','ENFERMEDAD','ESTUDIO','SIN_GOCE')),
    desde           DATE NOT NULL,
    hasta           DATE NOT NULL,
    estado          VARCHAR(20) NOT NULL DEFAULT 'SOLICITADA'
                    CHECK (estado IN ('SOLICITADA','APROBADA','RECHAZADA','TOMADA')),
    aprobada_por    BIGINT REFERENCES rrhh.empleados(id),
    fecha_decision  TIMESTAMP,
    motivo          TEXT,
    CHECK (hasta >= desde)
);

-- Usuarios del sistema. La asociación empleado_id es opcional porque
-- existen cuentas técnicas (auditoría, integraciones) sin contraparte
-- humana en `empleados`.
CREATE TABLE rrhh.usuarios_sistema (
    id              BIGSERIAL PRIMARY KEY,
    username        VARCHAR(80) NOT NULL UNIQUE,
    empleado_id     BIGINT UNIQUE REFERENCES rrhh.empleados(id),
    rol_aplicativo  VARCHAR(40) NOT NULL
                    CHECK (rol_aplicativo IN
                          ('EMPLEADO','GERENTE','RRHH','AUDITOR','ADMIN')),
    activo          BOOLEAN NOT NULL DEFAULT TRUE
);

-- Bitácora inmutable de cambios sensibles.
CREATE TABLE rrhh.auditoria_eventos (
    id              BIGSERIAL PRIMARY KEY,
    ts              TIMESTAMP NOT NULL DEFAULT now(),
    actor_username  VARCHAR(80) NOT NULL,
    accion          VARCHAR(60) NOT NULL,
    tabla_objetivo  VARCHAR(80),
    id_objetivo     BIGINT,
    detalle         JSONB
);
```

Un comentario sobre la separación entre `empleados` y `legajos`. Es
posible discutir si esta partición vertical es estrictamente necesaria
desde el punto de vista de la normalización —ambas tablas comparten la
misma clave y, en una vista 3NF rígida, podrían vivir juntas—. La
elección de mantenerlas separadas es deliberada: los datos del legajo
(CUIL, CBU, sueldo) son intensamente sensibles y rara vez se consultan
junto con el resto del perfil. Separarlos físicamente facilita aplicar
permisos diferenciales a nivel de tabla, simplifica las vistas de
directorio, y reduce la superficie ante consultas exploratorias. Es un
caso donde la normalización dura cede frente al diseño de seguridad.

= Matriz de acceso por rol

La Tabla~@tbl-acceso resume, antes de cualquier discusión de
implementación, qué necesita cada rol legítimamente sobre cada
familia de columnas sensibles. La notación es la siguiente: *R* lectura,
*W* escritura, *—* sin acceso, *R-propio* lectura restringida a las
filas que pertenecen a la propia persona usuaria, *R-equipo* lectura
restringida a las filas que pertenecen a su equipo a cargo.

#figure(
  caption: [Matriz de acceso por rol y dato sensible.],
  table(
    columns: (1.4fr, 1fr, 1fr, 1fr, 1fr, 1fr),
    align: (left, center, center, center, center, center),
    table.header(
      [Dato], [Empleado], [Gerente], [RRHH], [Auditor], [Admin]
    ),
    [Nombre, puesto, depto.], [R], [R], [R], [R], [R/W],
    [Email corporativo], [R], [R], [R], [R], [R/W],
    [Domicilio particular], [R-propio / W-propio], [—], [R/W], [R], [R/W],
    [Teléfono personal], [R-propio / W-propio], [—], [R/W], [R], [R/W],
    [CUIL / CBU / banco], [R-propio], [—], [R/W], [R], [R/W],
    [Sueldo básico], [R-propio], [—], [R/W], [R], [R/W],
    [Liquidación mensual], [R-propio], [—], [R/W], [R], [R/W],
    [Eval. desempeño propia], [R-propio (publicada)], [—], [R], [R], [R/W],
    [Eval. desempeño equipo], [—], [R-equipo / W-equipo], [R], [R], [R/W],
    [Saldo de licencias], [R-propio], [R-equipo], [R/W], [R], [R/W],
    [Bitácora de auditoría], [—], [—], [—], [R], [R/W],
  ),
) <tbl-acceso>

La matriz tiene dos observaciones de diseño. La primera es que ningún
rol —ni siquiera RRHH— recibe `R/W` directo sobre las tablas base: lo
que la tabla anuncia como `R/W` para RRHH se va a materializar como
permisos sobre la vista `v_legajo_completo` y el procedimiento
`sp_actualizar_legajo`. La segunda es que el rol de Gerente *no* ve el
sueldo individual de su subordinado. Es una decisión política
controvertida —algunas organizaciones le dan al gerente esa
visibilidad— y la mantenemos así porque ilustra de manera nítida cómo
la capa de vistas puede ocultar columnas que sería tentador exponer.
Para los gerentes que necesiten información presupuestaria, se ofrece un
agregado en `v_equipo_a_cargo_resumen` (suma total del área, sin
desglose por persona) en lugar de la columna individual.

= Capa de abstracción: vistas restringidas

Las vistas componen la única superficie de *lectura* expuesta a las
cuentas aplicativas. A continuación detallamos las vistas centrales,
organizadas por rol consumidor. El esquema lógico es el siguiente: todas
las vistas viven en un esquema separado llamado `app`, mientras las
tablas base permanecen en `rrhh`. La cuenta aplicativa tiene `USAGE`
sobre `app` y carece de `USAGE` sobre `rrhh`, lo cual de por sí oculta
incluso la existencia del esquema base.

== Directorio público

```sql
CREATE VIEW app.v_directorio_empleados AS
SELECT
    e.id                    AS empleado_id,
    e.apellido,
    e.nombre,
    e.email_corporativo,
    p.titulo                AS puesto,
    d.nombre                AS departamento
FROM rrhh.empleados e
JOIN rrhh.historial_puestos hp
     ON hp.empleado_id = e.id
    AND hp.hasta IS NULL
JOIN rrhh.puestos p          ON p.id = hp.puesto_id
JOIN rrhh.departamentos d    ON d.id = hp.departamento_id
WHERE e.estado = 'ACTIVO';
```

Esta es la vista que todos los roles autenticados pueden consultar. Sirve
de directorio corporativo: nombre, puesto, departamento, email. *No
contiene* sueldo, dirección particular, CUIL, ni teléfono personal. Si
una persona empleada simplemente quiere saber quién es el gerente de
finanzas, esta es la única tabla que necesita ver.

== Legajo propio del empleado

```sql
CREATE VIEW app.v_legajo_propio AS
SELECT
    e.id                    AS empleado_id,
    e.dni,
    e.apellido,
    e.nombre,
    e.email_corporativo,
    e.email_personal,
    e.telefono,
    e.domicilio_calle,
    e.domicilio_numero,
    e.domicilio_ciudad,
    e.domicilio_provincia,
    l.legajo_numero,
    l.cuil,
    l.cbu,
    l.banco,
    l.obra_social,
    l.sueldo_basico,
    l.modalidad,
    l.fecha_ingreso
FROM rrhh.empleados e
JOIN rrhh.legajos   l ON l.empleado_id = e.id
JOIN rrhh.usuarios_sistema u ON u.empleado_id = e.id
WHERE u.username = current_user;
```

Aquí aparece el patrón fundamental para el escalamiento horizontal: el
filtro por `current_user`. La función `current_user` de PostgreSQL
devuelve el nombre del rol con el cual la sesión actual se autenticó.
Como ese rol es individual por persona empleada —`emp_acorzo`,
`emp_bgomez`, etc.—, la vista no devuelve más que la propia fila. Si la
persona acorzo se conecta y ejecuta `SELECT * FROM app.v_legajo_propio`,
obtiene exactamente un registro. Si intenta forzar `SELECT *` esperando
ver al resto del padrón, no obtiene nada: la cláusula `WHERE` se aplica
de manera ineludible.

Una alternativa equivalente y más portable es utilizar una variable de
sesión seteada por la aplicación, del estilo `WHERE u.username =
current_setting('app.user')`. Tiene ventajas (permite a la aplicación
conectarse con un único pool y rotar usuarios lógicos por sesión) y
desventajas (la variable la setea la aplicación, no la base, así que el
modelo de amenazas debe asumir que la aplicación es de confianza). En el
diseño de este trabajo asumimos cuentas individuales mapeadas
uno-a-uno con personas empleadas y empleamos `current_user` directamente.

== Equipo a cargo (gerente)

```sql
CREATE VIEW app.v_equipo_a_cargo AS
SELECT
    e_sub.id                AS empleado_id,
    e_sub.apellido,
    e_sub.nombre,
    e_sub.email_corporativo,
    p.titulo                AS puesto,
    d.nombre                AS departamento,
    hp.desde                AS desde_en_puesto
FROM rrhh.empleados        e_sub
JOIN rrhh.historial_puestos hp ON hp.empleado_id = e_sub.id
                              AND hp.hasta IS NULL
JOIN rrhh.empleados        e_jefe ON e_jefe.id = hp.gerente_id
JOIN rrhh.usuarios_sistema u      ON u.empleado_id = e_jefe.id
JOIN rrhh.puestos          p      ON p.id = hp.puesto_id
JOIN rrhh.departamentos    d      ON d.id = hp.departamento_id
WHERE u.username = current_user
  AND e_sub.estado <> 'EGRESADO';
```

El gerente que se conecta sólo ve los empleados cuyo `gerente_id`
apunta a su propio `empleado_id`. *No hay columna `sueldo_basico`*, lo
cual es deliberado. Si la persona gerente se quedara con la planilla
abierta y alguien le sacara una foto al monitor desde el pasillo, lo
único que se ve es el organigrama. El presupuesto consolidado lo provee
una vista distinta:

```sql
CREATE VIEW app.v_equipo_a_cargo_resumen AS
SELECT
    d.nombre                       AS departamento,
    COUNT(*)                       AS cantidad_empleados,
    SUM(l.sueldo_basico)           AS masa_salarial_mensual,
    AVG(l.sueldo_basico)::NUMERIC(12,2) AS promedio_sueldo
FROM rrhh.empleados        e_sub
JOIN rrhh.legajos          l  ON l.empleado_id = e_sub.id
JOIN rrhh.historial_puestos hp ON hp.empleado_id = e_sub.id
                              AND hp.hasta IS NULL
JOIN rrhh.empleados        e_jefe ON e_jefe.id = hp.gerente_id
JOIN rrhh.usuarios_sistema u      ON u.empleado_id = e_jefe.id
JOIN rrhh.departamentos    d      ON d.id = hp.departamento_id
WHERE u.username = current_user
GROUP BY d.nombre
HAVING COUNT(*) >= 5;
```

La cláusula `HAVING COUNT(*) >= 5` es una protección contra la
*deanonimización por reducción*: si una persona gerente sólo tiene a
una persona a cargo, el «promedio» y la «masa salarial del equipo»
revelan trivialmente el sueldo individual. Imponer un mínimo de cinco
para reportar agregados es una técnica básica pero efectiva.

== Recibos propios

```sql
CREATE VIEW app.v_recibos_propios AS
SELECT
    li.id            AS liquidacion_id,
    li.periodo,
    li.fecha_emision,
    li.total_bruto,
    li.total_aportes,
    li.total_neto,
    li.estado
FROM rrhh.liquidaciones li
JOIN rrhh.usuarios_sistema u
       ON u.empleado_id = li.empleado_id
WHERE u.username = current_user
  AND li.estado IN ('APROBADA','PAGADA');
```

Sólo se exponen liquidaciones que ya fueron aprobadas. Una liquidación
en estado `BORRADOR` representa un valor en proceso de cálculo por parte
de RRHH y se mantiene fuera del autoservicio hasta que esté firme.

== Vistas para el equipo de RRHH

```sql
CREATE VIEW app.v_legajo_completo AS
SELECT
    e.id, e.dni, e.apellido, e.nombre, e.fecha_nacimiento,
    e.email_corporativo, e.email_personal, e.telefono,
    e.domicilio_calle, e.domicilio_numero,
    e.domicilio_ciudad, e.domicilio_provincia,
    e.estado, e.fecha_alta, e.fecha_baja,
    l.legajo_numero, l.cuil, l.cbu, l.banco, l.obra_social,
    l.sueldo_basico, l.modalidad, l.fecha_ingreso
FROM rrhh.empleados e
JOIN rrhh.legajos   l ON l.empleado_id = e.id;

CREATE VIEW app.v_liquidaciones_resumen AS
SELECT
    li.id,
    e.apellido || ', ' || e.nombre   AS empleado,
    li.periodo,
    li.total_bruto,
    li.total_neto,
    li.estado
FROM rrhh.liquidaciones li
JOIN rrhh.empleados     e ON e.id = li.empleado_id
ORDER BY li.periodo DESC, e.apellido;
```

Estas vistas le sirven al equipo de payroll para consultas operativas.
Es importante notar que aunque RRHH «ve todo», igualmente lo hace a
través de vistas y no contra las tablas base: si mañana la columna `cbu`
se rota a una tabla aparte cifrada con `pgcrypto`, la migración cambia
el SELECT que arma `v_legajo_completo` y *ningún* consumidor se entera.

== Bitácora para auditoría

```sql
CREATE VIEW app.v_auditoria_cambios AS
SELECT
    ts,
    actor_username,
    accion,
    tabla_objetivo,
    id_objetivo,
    detalle
FROM rrhh.auditoria_eventos
ORDER BY ts DESC;
```

Trivial pero importante: el rol auditor recibe `SELECT` sobre esta vista
y nada más. No tiene acceso a las tablas operativas, sólo a la bitácora.
La bitácora es _append-only_ por convención y se protegerá con un
`BEFORE UPDATE OR DELETE` que dispara `RAISE EXCEPTION`.

== `WITH CHECK OPTION`, vistas materializadas y RLS

Tres comentarios sobre construcciones complementarias.

*`WITH CHECK OPTION`.* En una vista actualizable, esta cláusula obliga a
que las filas insertadas o modificadas a través de la vista satisfagan
el `WHERE` de la propia vista. Para `v_legajo_propio`, si se la hiciera
actualizable, `WITH CHECK OPTION` impediría que la persona acorzo
intente cambiar el `empleado_id` de la fila para apuntar a otra persona.
En nuestro diseño preferimos *no* hacer las vistas actualizables y
canalizar toda escritura a través de procedimientos almacenados, lo cual
da más control sobre validaciones y auditoría; aun así, `WITH CHECK
OPTION` es una segunda red de seguridad útil si se opta por vistas
actualizables.

*Vistas materializadas.* PostgreSQL permite vistas materializadas
(`CREATE MATERIALIZED VIEW`) que almacenan físicamente el resultado.
Tentadoras para reportes agregados pesados (`v_equipo_a_cargo_resumen`
sobre toda la compañía, por ejemplo), tienen un problema fundamental en
nuestro contexto: el resultado materializado *no* aplica el filtro de
seguridad por sesión, porque se calcula una vez con privilegios elevados
y se sirve igual a todo el mundo. Si se usan, debe hacerse para
estadísticas no sensibles o agregadas hasta un nivel que sea seguro
publicar al universo entero.

*Row-Level Security (RLS) como complemento.* PostgreSQL ofrece desde la
versión 9.5 un mecanismo de _Row-Level Security_ que aplica políticas
directamente sobre las tablas base. Por ejemplo:

```sql
ALTER TABLE rrhh.empleados ENABLE ROW LEVEL SECURITY;
CREATE POLICY emp_propio ON rrhh.empleados
    FOR SELECT TO rol_empleado
    USING (id IN (
        SELECT empleado_id FROM rrhh.usuarios_sistema
        WHERE username = current_user));
```

RLS y vistas restringidas no son mutuamente excluyentes; al contrario,
componen bien. Sin embargo, RLS por sí solo no oculta la *estructura* de
la tabla —la persona usuaria todavía ve qué columnas existen, incluida
`sueldo_basico`—. Por eso en este trabajo el patrón principal es vistas,
con RLS opcional como defensa en profundidad para los casos donde
queremos asegurarnos de que una persona desarrolladora distraída no
exponga la tabla base por error.

*`SECURITY DEFINER` vs `SECURITY INVOKER`.* Una sutileza importante: por
defecto las vistas se ejecutan con los permisos del usuario que las
consulta (`SECURITY INVOKER`), lo cual obligaría a darle al rol empleado
acceso de lectura a las tablas base subyacentes (paradoja que rompería
todo el modelo). PostgreSQL en versiones recientes permite declarar
vistas con `WITH (security_invoker = false)` o equivalentemente
funciones SQL `SECURITY DEFINER`. En nuestro diseño asumimos esta última
forma o, alternativamente, marcamos las vistas como _security barrier_
y otorgamos al rol propietario de las vistas (`app_owner`) los permisos
sobre `rrhh.*`, mientras los roles aplicativos sólo reciben `SELECT`
sobre las vistas. La cadena queda: `emp_acorzo` → vista de `app_owner` →
tabla `rrhh.empleados`, con `emp_acorzo` ciego al último eslabón.

= Capa de abstracción: procedimientos almacenados

Toda escritura pasa por procedimientos almacenados. La razón es triple:
permiten validar de manera coordinada antes de tocar nada, permiten
encerrar varias operaciones en una transacción atómica, y permiten
registrar auditoría de manera no opcional dentro de la misma transacción
que aplica el cambio. Mostramos a continuación los procedimientos
representativos de cada categoría de escritura.

== `sp_alta_empleado`

```sql
CREATE OR REPLACE FUNCTION app.sp_alta_empleado(
    p_dni               VARCHAR,
    p_apellido          VARCHAR,
    p_nombre            VARCHAR,
    p_fecha_nacimiento  DATE,
    p_email_corp        VARCHAR,
    p_puesto_id         INT,
    p_departamento_id   INT,
    p_gerente_id        BIGINT,
    p_sueldo_basico     NUMERIC,
    p_modalidad         VARCHAR,
    p_cuil              VARCHAR,
    p_cbu               VARCHAR,
    p_banco             VARCHAR
) RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = rrhh, pg_temp
AS $$
DECLARE
    v_empleado_id   BIGINT;
    v_legajo_num    VARCHAR(20);
    v_actor         VARCHAR := current_user;
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM rrhh.usuarios_sistema
        WHERE username = v_actor AND rol_aplicativo = 'RRHH' AND activo
    ) THEN
        RAISE EXCEPTION 'Operacion reservada al rol RRHH';
    END IF;

    IF p_sueldo_basico <= 0 THEN
        RAISE EXCEPTION 'Sueldo basico invalido: %', p_sueldo_basico;
    END IF;

    INSERT INTO rrhh.empleados (
        dni, apellido, nombre, fecha_nacimiento,
        email_corporativo, fecha_alta
    ) VALUES (
        p_dni, p_apellido, p_nombre, p_fecha_nacimiento,
        p_email_corp, CURRENT_DATE
    ) RETURNING id INTO v_empleado_id;

    v_legajo_num := 'L' || LPAD(v_empleado_id::TEXT, 7, '0');

    INSERT INTO rrhh.legajos (
        empleado_id, legajo_numero, cuil, cbu, banco,
        sueldo_basico, modalidad, fecha_ingreso
    ) VALUES (
        v_empleado_id, v_legajo_num, p_cuil, p_cbu, p_banco,
        p_sueldo_basico, p_modalidad, CURRENT_DATE
    );

    INSERT INTO rrhh.historial_puestos (
        empleado_id, puesto_id, departamento_id, gerente_id, desde
    ) VALUES (
        v_empleado_id, p_puesto_id, p_departamento_id,
        p_gerente_id, CURRENT_DATE
    );

    INSERT INTO rrhh.auditoria_eventos (
        actor_username, accion, tabla_objetivo, id_objetivo, detalle
    ) VALUES (
        v_actor, 'ALTA_EMPLEADO', 'empleados', v_empleado_id,
        jsonb_build_object(
            'apellido', p_apellido, 'nombre', p_nombre,
            'puesto_id', p_puesto_id, 'sueldo', p_sueldo_basico
        )
    );

    RETURN v_empleado_id;
END;
$$;
```

Algunas observaciones. El procedimiento se declara `SECURITY DEFINER`,
lo cual significa que se ejecuta con los privilegios del rol
propietario (`app_owner`), no con los de quien lo invoca. Eso es lo que
le permite tocar las tablas en `rrhh` aunque el rol de RRHH carezca de
permisos directos. El `SET search_path = rrhh, pg_temp` previene un
ataque clásico contra funciones `SECURITY DEFINER`: que la persona
atacante cree un objeto homónimo en un esquema que aparezca antes en
`search_path` y consiga ejecución arbitraria con privilegios elevados.
La validación inicial verifica que `current_user` efectivamente tenga
rol `RRHH` —no se confía en el filtro de permisos como única defensa,
porque alguien podría haber otorgado `EXECUTE` por error—. Por último,
el último `INSERT` deja huella en `auditoria_eventos` dentro de la
misma transacción: la auditoría no es opcional.

== `sp_cargar_evaluacion`

```sql
CREATE OR REPLACE FUNCTION app.sp_cargar_evaluacion(
    p_empleado_id   BIGINT,
    p_periodo       CHAR(6),
    p_nota          NUMERIC(3,1),
    p_comentarios   TEXT
) RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = rrhh, pg_temp
AS $$
DECLARE
    v_evaluador_id  BIGINT;
    v_eval_id       BIGINT;
BEGIN
    SELECT u.empleado_id INTO v_evaluador_id
    FROM rrhh.usuarios_sistema u
    WHERE u.username = current_user
      AND u.rol_aplicativo IN ('GERENTE','RRHH');

    IF v_evaluador_id IS NULL THEN
        RAISE EXCEPTION 'Operacion reservada a gerentes o RRHH';
    END IF;

    -- Verificacion crucial: el subordinado debe estarlo siendo
    -- *al momento de evaluar*. Esto previene escalamiento horizontal.
    IF NOT EXISTS (
        SELECT 1 FROM rrhh.historial_puestos
        WHERE empleado_id = p_empleado_id
          AND gerente_id  = v_evaluador_id
          AND hasta IS NULL
    ) THEN
        RAISE EXCEPTION
          'El empleado % no es subordinado directo del evaluador %',
          p_empleado_id, v_evaluador_id;
    END IF;

    IF p_nota < 1.0 OR p_nota > 5.0 THEN
        RAISE EXCEPTION 'Nota fuera de rango: %', p_nota;
    END IF;

    INSERT INTO rrhh.evaluaciones_desempenho (
        empleado_id, evaluador_id, periodo, nota, comentarios, estado
    ) VALUES (
        p_empleado_id, v_evaluador_id, p_periodo,
        p_nota, p_comentarios, 'BORRADOR'
    )
    ON CONFLICT (empleado_id, periodo)
        DO UPDATE SET
            evaluador_id = EXCLUDED.evaluador_id,
            nota         = EXCLUDED.nota,
            comentarios  = EXCLUDED.comentarios
        WHERE rrhh.evaluaciones_desempenho.estado = 'BORRADOR'
    RETURNING id INTO v_eval_id;

    IF v_eval_id IS NULL THEN
        RAISE EXCEPTION
          'No se puede modificar una evaluacion ya publicada';
    END IF;

    INSERT INTO rrhh.auditoria_eventos (
        actor_username, accion, tabla_objetivo, id_objetivo, detalle
    ) VALUES (
        current_user, 'EVAL_CARGADA', 'evaluaciones_desempenho', v_eval_id,
        jsonb_build_object('empleado', p_empleado_id, 'periodo', p_periodo,
                           'nota', p_nota)
    );

    RETURN v_eval_id;
END;
$$;
```

El núcleo de este procedimiento, desde el punto de vista de seguridad,
es la verificación contra `historial_puestos`: el evaluador *debe* ser
el gerente actual del evaluado. Aunque la aplicación cliente decida
enviar el `p_empleado_id` de cualquiera —porque la maneja un atacante,
porque hay un bug en el front, porque alguien armó un curl a mano—, la
base de datos rechaza la operación. La regla de negocio vive donde es
verificable: en la base.

== `sp_actualizar_datos_personales`

```sql
CREATE OR REPLACE FUNCTION app.sp_actualizar_datos_personales(
    p_telefono            VARCHAR,
    p_email_personal      VARCHAR,
    p_domicilio_calle     VARCHAR,
    p_domicilio_numero    VARCHAR,
    p_domicilio_ciudad    VARCHAR,
    p_domicilio_provincia VARCHAR
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = rrhh, pg_temp
AS $$
DECLARE
    v_empleado_id  BIGINT;
BEGIN
    SELECT empleado_id INTO v_empleado_id
    FROM rrhh.usuarios_sistema
    WHERE username = current_user AND activo;

    IF v_empleado_id IS NULL THEN
        RAISE EXCEPTION 'Sesion no asociada a un empleado activo';
    END IF;

    UPDATE rrhh.empleados SET
        telefono            = COALESCE(p_telefono, telefono),
        email_personal      = COALESCE(p_email_personal, email_personal),
        domicilio_calle     = COALESCE(p_domicilio_calle, domicilio_calle),
        domicilio_numero    = COALESCE(p_domicilio_numero, domicilio_numero),
        domicilio_ciudad    = COALESCE(p_domicilio_ciudad, domicilio_ciudad),
        domicilio_provincia = COALESCE(p_domicilio_provincia,
                                        domicilio_provincia)
    WHERE id = v_empleado_id;

    INSERT INTO rrhh.auditoria_eventos (
        actor_username, accion, tabla_objetivo, id_objetivo, detalle
    ) VALUES (
        current_user, 'DATOS_PERSONALES_AUTOSERV',
        'empleados', v_empleado_id, jsonb_build_object('campos','varios')
    );
END;
$$;
```

Observar que esta función *no recibe* el `empleado_id` por parámetro: lo
deriva de `current_user`. Es estructuralmente imposible para la persona
empleada usar este procedimiento para modificar los datos de otra
persona, porque no hay manera de pasarle un `empleado_id` distinto al
suyo propio. Ese es el patrón de defensa contra escalamiento horizontal
llevado a su forma más pura.

== `sp_aprobar_licencia`

```sql
CREATE OR REPLACE FUNCTION app.sp_aprobar_licencia(
    p_licencia_id   BIGINT,
    p_decision      VARCHAR,
    p_motivo        TEXT
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = rrhh, pg_temp
AS $$
DECLARE
    v_aprobador_id  BIGINT;
    v_empleado_id   BIGINT;
    v_estado_actual VARCHAR;
BEGIN
    SELECT u.empleado_id INTO v_aprobador_id
    FROM rrhh.usuarios_sistema u
    WHERE u.username = current_user
      AND u.rol_aplicativo IN ('GERENTE','RRHH');

    IF v_aprobador_id IS NULL THEN
        RAISE EXCEPTION 'Solo gerentes o RRHH aprueban licencias';
    END IF;

    IF p_decision NOT IN ('APROBADA','RECHAZADA') THEN
        RAISE EXCEPTION 'Decision invalida: %', p_decision;
    END IF;

    SELECT li.empleado_id, li.estado
      INTO v_empleado_id, v_estado_actual
    FROM rrhh.licencias li WHERE li.id = p_licencia_id FOR UPDATE;

    IF v_empleado_id IS NULL THEN
        RAISE EXCEPTION 'Licencia % no existe', p_licencia_id;
    END IF;

    IF v_estado_actual <> 'SOLICITADA' THEN
        RAISE EXCEPTION
          'Solo se puede decidir licencias en estado SOLICITADA';
    END IF;

    -- Si es gerente, debe ser el gerente directo del solicitante.
    IF NOT EXISTS (
        SELECT 1 FROM rrhh.usuarios_sistema
        WHERE username = current_user AND rol_aplicativo = 'RRHH'
    ) AND NOT EXISTS (
        SELECT 1 FROM rrhh.historial_puestos
        WHERE empleado_id = v_empleado_id
          AND gerente_id  = v_aprobador_id
          AND hasta IS NULL
    ) THEN
        RAISE EXCEPTION
          'El gerente no esta a cargo del empleado solicitante';
    END IF;

    UPDATE rrhh.licencias SET
        estado          = p_decision,
        aprobada_por    = v_aprobador_id,
        fecha_decision  = now(),
        motivo          = COALESCE(p_motivo, motivo)
    WHERE id = p_licencia_id;

    INSERT INTO rrhh.auditoria_eventos (
        actor_username, accion, tabla_objetivo, id_objetivo, detalle
    ) VALUES (
        current_user, 'LICENCIA_' || p_decision, 'licencias',
        p_licencia_id, jsonb_build_object('motivo', p_motivo)
    );
END;
$$;
```

Este procedimiento ilustra el _workflow_ con transiciones de estado
verificadas: la licencia debe estar en `SOLICITADA` para ser aprobada o
rechazada, y el lock `FOR UPDATE` previene condiciones de carrera si dos
gerentes pulsan «aprobar» simultáneamente.

== `sp_liquidar_periodo`

Por motivos de espacio sintetizamos el procedimiento de liquidación
mensual, pero el patrón completo es el mismo: recorre `rrhh.legajos`
para los empleados activos en el período, calcula los conceptos
remunerativos y no remunerativos a partir del `sueldo_basico` y de los
parámetros de `conceptos_liquidacion`, e inserta una fila en
`liquidaciones` y N filas en `liquidaciones_detalle` por cada empleado.
La función chequea que `current_user` sea de rol `RRHH`, valida que el
período tenga el formato `AAAAMM`, abre una transacción serializable, y
deja una entrada de auditoría por cada empleado liquidado. La operación
es idempotente: si el período ya fue liquidado, retorna sin error y sin
duplicar filas.

= Política de permisos

El esquema queda blindado mediante una secuencia de `REVOKE` y `GRANT`
ejecutados como `app_owner` (el rol propietario del esquema). Esta
sección presenta el bloque consolidado.

```sql
-- 1. Cerrar el esquema base ante el mundo.
REVOKE ALL ON ALL TABLES IN SCHEMA rrhh FROM PUBLIC;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA rrhh FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA rrhh FROM PUBLIC;
REVOKE USAGE ON SCHEMA rrhh FROM PUBLIC;

-- 2. Crear roles aplicativos.
CREATE ROLE rol_empleado NOLOGIN;
CREATE ROLE rol_gerente  NOLOGIN;
CREATE ROLE rol_rrhh     NOLOGIN;
CREATE ROLE rol_auditor  NOLOGIN;

-- 3. Los roles aplicativos solo ven el esquema `app`.
GRANT USAGE ON SCHEMA app TO
    rol_empleado, rol_gerente, rol_rrhh, rol_auditor;

-- 4. Permisos de lectura sobre vistas, segun rol.
GRANT SELECT ON app.v_directorio_empleados TO
    rol_empleado, rol_gerente, rol_rrhh, rol_auditor;

GRANT SELECT ON app.v_legajo_propio       TO rol_empleado;
GRANT SELECT ON app.v_recibos_propios     TO rol_empleado;

GRANT SELECT ON app.v_equipo_a_cargo          TO rol_gerente;
GRANT SELECT ON app.v_equipo_a_cargo_resumen  TO rol_gerente;

GRANT SELECT ON app.v_legajo_completo         TO rol_rrhh;
GRANT SELECT ON app.v_liquidaciones_resumen   TO rol_rrhh;

GRANT SELECT ON app.v_auditoria_cambios       TO rol_auditor;

-- 5. Permisos de ejecucion sobre procedimientos, segun rol.
GRANT EXECUTE ON FUNCTION app.sp_actualizar_datos_personales(
    VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR
) TO rol_empleado;

GRANT EXECUTE ON FUNCTION app.sp_cargar_evaluacion(
    BIGINT, CHAR, NUMERIC, TEXT
) TO rol_gerente, rol_rrhh;

GRANT EXECUTE ON FUNCTION app.sp_aprobar_licencia(
    BIGINT, VARCHAR, TEXT
) TO rol_gerente, rol_rrhh;

GRANT EXECUTE ON FUNCTION app.sp_alta_empleado(
    VARCHAR, VARCHAR, VARCHAR, DATE, VARCHAR, INT, INT, BIGINT,
    NUMERIC, VARCHAR, VARCHAR, VARCHAR, VARCHAR
) TO rol_rrhh;

-- 6. Las cuentas individuales heredan de los roles funcionales.
CREATE ROLE emp_acorzo LOGIN PASSWORD '...';
GRANT rol_empleado TO emp_acorzo;
CREATE ROLE ger_mfernandez LOGIN PASSWORD '...';
GRANT rol_empleado, rol_gerente TO ger_mfernandez;
```

Esta política tiene dos propiedades importantes. La primera es que
*deniega por defecto*: el `REVOKE ALL ... FROM PUBLIC` inicial garantiza
que cualquier objeto nuevo creado en el esquema `rrhh` queda
inaccesible hasta que explícitamente se le otorgue acceso. La segunda
es que la *jerarquía de roles* permite componer permisos: una persona
gerente es también empleada de la empresa, así que `ger_mfernandez`
hereda de `rol_empleado` (puede ver su propio legajo y recibos) y de
`rol_gerente` (puede ver su equipo). No hace falta duplicar permisos.

*Diferencias con otros motores.* En Oracle, el concepto equivalente son
los `ROLE` con `GRANT ... TO role`, y los procedimientos se crean con
`AUTHID DEFINER` en lugar de `SECURITY DEFINER`. En SQL Server se
utilizan _roles de base de datos_ con `EXECUTE AS OWNER` en cada
procedimiento. La forma del bloque cambia, la idea no: cerrar el
esquema base, otorgar sólo sobre la capa de abstracción. Una diferencia
notable es que Oracle distingue entre _system privileges_ y _object
privileges_ con un grano más fino que PostgreSQL, lo cual permite, por
ejemplo, restricciones como «este rol puede leer todas las tablas del
esquema excepto `legajos`», más difíciles de expresar en PostgreSQL sin
RLS.

= Análisis de superficie de ataque

Esta es la sección que justifica todo lo anterior. La pregunta
operativa es: si una cuenta aplicativa se compromete —contraseña
filtrada, token robado, sesión secuestrada— ¿qué puede hacer la persona
atacante? La respuesta cambia drásticamente entre el esquema con acceso
directo a tablas y la interfaz controlada. La Tabla~@tbl-superficie
resume vector por vector; los párrafos posteriores desarrollan cada uno.

#figure(
  caption: [Comparación de superficie de ataque por vector.],
  table(
    columns: (1.6fr, 1.6fr, 1.6fr),
    align: (left, left, left),
    table.header(
      [Vector], [Acceso directo a tablas], [Interfaz controlada]
    ),
    [Inyección SQL con `SELECT *`],
    [Exfiltración de todas las columnas, incluida `sueldo`, `cbu`],
    [Sólo columnas de la vista; resto invisible aun con `SELECT *`],

    [Cuenta aplicativa comprometida],
    [Atacante hereda todos los permisos sobre tablas base],
    [Atacante hereda sólo el set acotado de vistas y SPs del rol],

    [Insider que exfiltra sueldos],
    [`SELECT sueldo_basico FROM legajos` trivial],
    [No hay vista con sueldo; sólo agregados con umbral mínimo],

    [Modificación no autorizada de evaluación propia],
    [`UPDATE evaluaciones SET nota = 5 WHERE empleado = self`],
    [No hay `UPDATE` directo; SP valida que el actor sea el gerente],

    [Escalamiento horizontal (datos de otro empleado)],
    [`SELECT * FROM legajos WHERE id = otro` directo],
    [Vista filtra por `current_user`; SP no toma `empleado_id` ajeno],

    [Escalamiento vertical (empleado → gerente)],
    [Modificación de `historial_puestos` para auto-asignarse jefatura],
    [Tabla invisible; ningún SP de empleado escribe en ella],

    [Enumeración de esquema (`information_schema`)],
    [Modelo completo visible: nombres de tablas, columnas, FKs],
    [Sólo el esquema `app` es legible; `rrhh` ni se entera que existe],
  ),
) <tbl-superficie>

*Inyección SQL en query con `SELECT *`.* El caso clásico: una consulta
mal parametrizada concatena un parámetro de usuario dentro de un
`WHERE`. Contra acceso directo a tablas, la persona atacante puede
disparar `' OR 1=1; SELECT * FROM legajos --` y obtener la totalidad de
los sueldos. Contra la interfaz controlada, la consulta inyectada sigue
ejecutándose, pero contra `v_legajo_propio`: el filtro por
`current_user` se aplica de todos modos, porque está embebido en la
definición de la vista, no en el SQL del cliente. La condición `OR 1=1`
amplía a «todas las filas que `current_user` *podría* ver», que es
exactamente una. El impacto se reduce de exfiltración masiva a una
no-operación. Por supuesto, la mejor defensa contra inyección sigue
siendo prepared statements; la interfaz controlada es una segunda red,
no un sustituto.

*Cuenta aplicativa comprometida (credenciales robadas).* Asumamos que
la contraseña de `emp_acorzo` aparece en un dump filtrado. Contra
esquema directo, la persona atacante hereda todos los privilegios
otorgados a la cuenta de la aplicación, lo cual típicamente incluye
`SELECT` y a veces `INSERT/UPDATE` sobre tablas operativas. Contra la
interfaz controlada, hereda lo que pertenece a `rol_empleado`: cuatro
vistas filtradas a la propia persona y un procedimiento para actualizar
los datos de la propia persona. No puede listar empleados ajenos, no
puede consultar sueldos, no puede modificar evaluaciones, ni siquiera
puede saber qué tablas existen en el esquema base.

*Insider con acceso de lectura intentando exfiltrar sueldos.* Este es el
escenario menos visible pero tal vez el más probable en la práctica.
Una persona que trabaja en RRHH y que tiene acceso legítimo de lectura
podría querer ver el sueldo de un compañero específico fuera de su
ámbito de trabajo. Bajo acceso directo a tablas, no hay rastro: un
simple `SELECT sueldo_basico FROM rrhh.legajos WHERE empleado_id = X`
no deja huella ni dispara alarma. Bajo la interfaz controlada, el
mismo `SELECT` falla porque `rol_rrhh` no tiene permiso sobre
`rrhh.legajos`; lo que sí puede consultar es `app.v_legajo_completo`, y
si esa vista se acompaña de un _trigger_ sobre la auditoría que registre
los accesos a filas particulares, el patrón sale a la luz en revisiones
periódicas. Más importante aún: si la organización decide que ni
siquiera RRHH puede ver sueldos individuales sin un proceso explícito,
basta con remover esa columna de la vista y exponerla únicamente vía un
procedimiento `sp_consultar_sueldo(empleado_id, motivo)` que registre
el motivo de la consulta. La separación vistas/SPs habilita ese tipo
de control fino.

*Modificación no autorizada de evaluación propia.* Una persona empleada
quiere mejorar su nota de desempeño antes de la revisión salarial. Con
acceso directo: `UPDATE rrhh.evaluaciones_desempenho SET nota = 5
WHERE empleado_id = (SELECT empleado_id FROM rrhh.usuarios_sistema
WHERE username = current_user)`. Bajo interfaz controlada, ese `UPDATE`
falla porque el rol no tiene permiso sobre la tabla; el único camino
es `sp_cargar_evaluacion`, que verifica explícitamente que el actor
sea gerente directo del evaluado. La regla de negocio se vuelve
inviolable en la base, no opcional en la aplicación.

*Escalamiento horizontal.* Por defecto, la persona acorzo no debería
poder ver datos de la persona bgomez. Bajo acceso directo, alcanza con
saber el `empleado_id` ajeno y poner ese identificador en el `WHERE`.
Bajo interfaz controlada, las vistas filtran por `current_user` y los
procedimientos no aceptan `empleado_id` como parámetro cuando la
operación es sobre datos propios (caso `sp_actualizar_datos_personales`).
Cuando sí lo aceptan (caso `sp_cargar_evaluacion`), el procedimiento
verifica la relación gerente-subordinado contra `historial_puestos`. El
escalamiento horizontal queda obstruido en cada superficie.

*Escalamiento vertical (empleado → gerente o admin).* El escalamiento
vertical implica modificar el rol propio o la jerarquía de reportes
para ganar privilegios. Bajo acceso directo, un `UPDATE
historial_puestos SET gerente_id = NULL WHERE empleado_id = self`
podría dejar a la persona sin supervisor; un `INSERT` para auto-asignarse
subordinados podría darle visibilidad sobre el equipo de otra persona.
Bajo interfaz controlada, `rol_empleado` ni siquiera ve la tabla
`historial_puestos`, no tiene permiso sobre `usuarios_sistema`, y los
procedimientos a los que tiene acceso —`sp_actualizar_datos_personales`—
no contienen lógica que toque jerarquía. El vector simplemente se
extingue.

*Enumeración de esquema (`information_schema`).* `information_schema` y
`pg_catalog` son los metadatos que listan tablas, columnas y
restricciones. Una persona atacante que consigue lectura mínima
típicamente empieza por ahí: «¿qué hay para robar?». PostgreSQL aplica a
estos catálogos un filtrado automático que restringe la información a
los objetos sobre los cuales la persona usuaria tiene algún privilegio.
Bajo acceso directo a tablas, la atacante ve `legajos`, `liquidaciones`,
`evaluaciones_desempenho` —el mapa entero del modelo de dominio—. Bajo
interfaz controlada, sólo ve el esquema `app` con sus vistas y
funciones: no llega a saber que la base tiene una tabla `legajos` ni
una tabla `auditoria_eventos`. La superficie cognitiva del ataque se
colapsa.

= Contrapartidas

El patrón no es gratuito. Antes de adoptarlo en producción conviene ser
honesto con los costos que impone.

*Mantenimiento de la capa.* Cada cambio en el esquema base que afecte
columnas expuestas obliga a tocar la vista correspondiente. Si se
agrega `e.nacionalidad` a `empleados` y se quiere mostrar en
`v_legajo_propio`, alguien tiene que recordar editarla. En proyectos
medianos esto se convierte en una segunda capa de esquema que vive en
paralelo. La mitigación habitual es generar las vistas a partir de un
DSL declarativo o de anotaciones en el modelo, pero introduce
herramienta adicional. La regla de oro es tratar las definiciones de
vistas y procedimientos como código bajo control de versiones, con sus
propias migraciones y revisión de pares.

*Versionado y migración.* Cuando una columna cambia de nombre, se
divide en dos, o se mueve a otra tabla, las vistas absorben la
diferencia: el cliente sigue viendo la misma columna. Esto convierte a
la capa de abstracción en una herramienta poderosa para refactor de
esquema sin romper la aplicación. Pero requiere que la capa esté bien
versionada, idealmente con una herramienta de migraciones que entienda
la dependencia entre vistas (Liquibase, Sqitch, `pg_migrate`,
herramientas internas). El típico régimen de migraciones lineales
estilo Rails no maneja bien la reconstrucción condicional de vistas
encadenadas.

*Rendimiento.* Las vistas son construcciones lógicas; PostgreSQL las
expande en tiempo de planificación, así que normalmente el costo es
idéntico al de la consulta cruda equivalente. Hay dos casos
patológicos. El primero son las vistas anidadas profundas, donde el
planificador a veces no puede empujar el predicado del cliente a través
de la vista, generando un plan que materializa intermedios. El segundo
son las funciones `STABLE` o `VOLATILE` dentro de la vista, que
bloquean optimizaciones. La solución es la disciplina: vistas planas,
funciones marcadas como `IMMUTABLE` cuando es seguro, y `EXPLAIN
ANALYZE` periódico sobre la capa de vistas para detectar regresiones.
Para reportes pesados que no toleran el costo, vistas materializadas
con `REFRESH` programado son la salida correcta, asumiendo que el
contenido no es sensible o se restringe el acceso al resultado
materializado.

*Lógica de negocio en la base vs. en la aplicación.* Esta es la tensión
clásica del diseño. Encerrar reglas como «sólo el gerente directo puede
evaluar» dentro de procedimientos almacenados las hace inviolables y
duraderas (sobreviven a una reescritura del backend en otro lenguaje),
pero las saca del lenguaje principal del equipo. Personas
desarrolladoras que viven en TypeScript o Python típicamente no quieren
revisar PL/pgSQL ni tienen herramientas maduras para hacerlo. La
posición razonable es: las reglas de _integridad de datos_ y _control
de acceso_ viven en la base (porque son la última línea de defensa);
las reglas de _flujo de trabajo_ y _orquestación_ viven en la
aplicación (porque cambian más y son más fáciles de testear ahí). El
ejemplo del SP de evaluaciones encaja en la primera categoría; la
decisión de a quién mostrarle un correo de notificación, en la segunda.

*Testing.* Probar PL/pgSQL es perfectamente factible pero requiere
herramientas distintas (`pgTAP`, `pytest-pg`) que el equipo tal vez no
tenga incorporadas. El patrón típico es montar una base de datos
efímera en CI, correr las migraciones, ejecutar cada procedimiento con
combinaciones de entrada y observar resultados y estado. Es importante
no quedarse sólo con pruebas de aplicación que pasan por la API: si la
lógica vive en la base, sus pruebas deben vivir cerca de ella.

*Portabilidad entre motores.* Las construcciones que utilizamos en este
trabajo —vistas, procedimientos, `SECURITY DEFINER`, RLS— existen en
todos los motores serios (PostgreSQL, Oracle, SQL Server, DB2), pero
con sintaxis y semántica sutilmente distintas. Una capa escrita en
PL/pgSQL no migra automáticamente a PL/SQL ni a T-SQL. Si la
organización es agnóstica de motor, la portabilidad pesa; si está
casada con PostgreSQL —escenario por lejos el más común en cátedra y en
proyectos modernos—, no es preocupación práctica. Mantener la lógica
parametrizada y bien documentada mitiga el costo de una eventual
migración.

= Conclusiones

La _interfaz controlada_ —vistas restringidas más procedimientos
almacenados— transforma la base de datos de un repositorio
inspeccionable en un servicio con contrato. Las cuentas aplicativas
dejan de heredar acceso al modelo de dominio en bruto y pasan a
consumir una API SQL diseñada para cada rol. La inversión inicial es
considerable, los pasos de mantenimiento se duplican parcialmente, y la
lógica de negocio se reparte entre dos lugares; a cambio, la base se
vuelve robusta contra clases enteras de ataques que ningún parche
de aplicación puede eliminar: inyección SQL exfiltrativa, escalamiento
horizontal por bug de filtro, modificación no autorizada de datos
sensibles, enumeración de esquema. En un dominio como recursos humanos
—donde el costo de una filtración de sueldos o de domicilios particulares
es alto en lo legal y en lo humano—, la ecuación cierra holgadamente.

La lección más amplia es de diseño: la base de datos no tiene por qué
ser un detalle de implementación expuesto al primer cliente que
consiga una conexión. Puede, y suele convenir, comportarse como un
módulo encapsulado con interfaz pública declarada, invariantes
verificadas y auditoría intrínseca. Es la misma idea que la
programación orientada a objetos exporta a las clases de aplicación,
trasladada al lugar donde efectivamente vive el dato.
