#import "/template.typ": tp-report, resumen

#show: tp-report.with(
  tp-number: 1,
  short-title: "Normalización a 3NF",
  title-display: [Diseño Estructural y \ Normalización a 3NF],
  fecha: "10 de mayo de 2026",
)

#resumen[
  El presente informe documenta el proceso de normalización de un esquema
  de tabla única que mezcla datos de clientes y compras hasta la *Tercera
  Forma Normal* (3NF). Partiendo de una relación universal con
  redundancias evidentes, se identifican las dependencias funcionales
  presentes, se enumeran las anomalías de inserción, actualización y
  borrado que aquéllas habilitan, y se aplican secuencialmente las reglas
  de 1NF, 2NF y 3NF para derivar un esquema relacional en el que cada
  hecho del dominio se almacena en un único lugar. El eje conductor del
  trabajo es la noción de *datos fantasmas* —filas inconsistentes,
  contradictorias u huérfanas que sobreviven a actualizaciones parciales
  o a borrados incompletos— y cómo cada paso de la normalización elimina
  una clase específica de estos fantasmas. Sobre esa base se argumenta
  por qué un esquema normalizado simplifica la auditoría de seguridad:
  permite definir privilegios por tabla, reduce la superficie de
  escritura, hace de la integridad referencial un invariante chequeable
  por el motor y acota lo que un atacante puede manipular en una única
  fila sin contaminar el resto del histórico.
]

= Consigna

Dado un esquema de tabla única con datos redundantes de clientes y
compras, realizar el proceso de normalización hasta la *Tercera Forma
Normal*. El trabajo debe partir de un esquema sin normalizar con datos
de ejemplo, identificar las dependencias funcionales y transitivas que
allí conviven, descomponer paso a paso de 1NF a 3NF justificando cada
movimiento, y entregar el esquema final con sus claves primarias y
foráneas. Como discusión transversal se pide explicar cómo la
eliminación de dependencias transitivas previene la aparición de
"datos fantasmas" y cómo facilita la auditoría de seguridad del sistema
resultante: trazabilidad, principio de fuente única de verdad y
reducción de la superficie de ataque asociada a la redundancia.

= Introducción

La *normalización* es el procedimiento sistemático mediante el cual un
esquema relacional se descompone en relaciones de menor tamaño con el
objetivo de eliminar redundancias y prevenir anomalías de actualización.
El procedimiento fue formulado por Edgar F. Codd a partir de su artículo
fundacional de 1970, _A Relational Model of Data for Large Shared Data
Banks_, y refinado en publicaciones posteriores que introdujeron de
forma progresiva la Primera, Segunda y Tercera Forma Normal, antes de
que Raymond Boyce coautorase con Codd la conocida BCNF a mediados de la
década siguiente. Las cuatro y quinta formas normales —que tratan
dependencias multivaluadas y de unión— quedaron formalizadas hacia
finales de los años setenta. Para la enorme mayoría de los esquemas
operacionales reales, llegar hasta 3NF resulta a la vez necesario y
suficiente: los pasos posteriores atacan patologías que pocas veces se
manifiestan en la práctica, y muchas veces se decide deliberadamente
quedarse en 3NF, o incluso retroceder mediante *denormalización
controlada*, por motivos de rendimiento.

El motor de toda la teoría es la noción de *dependencia funcional*. Se
dice que el atributo $B$ depende funcionalmente del atributo $A$, y se
escribe $A arrow.r B$, cuando para cada valor de $A$ existe a lo sumo un
valor de $B$ asociado. Por ejemplo, el número de DNI de un cliente
determina su nombre y apellido; la concatenación
la concatenación `(id_compra, id_producto)` determina la cantidad
comprada de ese producto en esa compra. Las formas normales son condiciones que un
esquema debe satisfacer sobre el conjunto de dependencias funcionales
que rigen su dominio.

== Anomalías y datos fantasmas

Cuando un esquema mezcla en una misma relación hechos que dependen de
claves distintas, aparecen tres clases de anomalías clásicamente
identificadas:

- *Anomalía de inserción.* No es posible registrar un hecho nuevo
  porque depende de la presencia de otro. Si la tabla única almacena
  conjuntamente clientes y compras, no se puede dar de alta a un
  cliente que aún no realizó ninguna compra sin recurrir a valores
  nulos espurios.
- *Anomalía de actualización.* Un mismo hecho se almacena replicado en
  múltiples filas. Si cambia la dirección del cliente, hay que
  modificar cada una de las filas donde figura. Una actualización
  parcial deja al esquema en un estado contradictorio: el cliente vive
  simultáneamente en dos direcciones distintas según qué fila se
  consulte.
- *Anomalía de borrado.* Al eliminar la última compra de un cliente se
  pierden también los datos del cliente. El hecho "este cliente existe"
  estaba implícitamente atado al hecho "este cliente compró algo".

Cuando una actualización es parcial —porque falló a mitad de camino,
porque alguien escribió por una vía y no por otra, o porque el sistema
nunca exigió que las filas se mantuvieran sincronizadas— el esquema
queda poblado de filas que afirman cosas distintas sobre la misma
entidad. Llamamos a estas filas *datos fantasmas* porque persisten
afirmando un estado del mundo que ya no es vigente, o que nunca lo fue,
y porque pueden coexistir con la versión "correcta" del dato sin que
ningún chequeo del motor las contradiga. Los datos fantasmas degradan
silenciosamente la calidad del repositorio, falsean reportes y, lo
que es central para este trabajo, abren ventanas explotables desde el
punto de vista de seguridad: un atacante o un proceso defectuoso puede
modificar la versión de un dato sin que la contradicción con sus
duplicados haga saltar ninguna alarma.

= Esquema inicial sin normalizar

Para tornar concreto el análisis se parte del siguiente escenario.
Una pequeña empresa de venta minorista decide arrancar registrando
sus operaciones en una única tabla, `ventas_brutas`, donde cada fila
corresponde a un *ítem comprado*: cada vez que un cliente adquiere $n$
productos distintos en la misma compra, se insertan $n$ filas que
comparten el `id_compra` y la cabecera (cliente, fecha, total). El DDL
inicial es el siguiente:

```sql
CREATE TABLE ventas_brutas (
    id_compra          INTEGER,
    fecha_compra       DATE,
    monto_total        NUMERIC(10, 2),
    id_cliente         INTEGER,
    nombre_cliente     VARCHAR(80),
    email_cliente      VARCHAR(120),
    telefonos_cliente  VARCHAR(120),
    direccion_cliente  VARCHAR(120),
    ciudad_cliente     VARCHAR(60),
    provincia_cliente  VARCHAR(60),
    codigo_postal      VARCHAR(8),
    id_producto        INTEGER,
    nombre_producto    VARCHAR(80),
    categoria_producto VARCHAR(40),
    precio_unitario    NUMERIC(10, 2),
    cantidad           INTEGER,
    subtotal           NUMERIC(10, 2)
);
```

La Tabla~@tbl-inicial muestra una porción representativa de los datos
acumulados durante una semana de operaciones.

#figure(
  caption: [Muestra de la tabla única `ventas_brutas`. La columna `telefonos_cliente` agrega varios valores separados por coma.],
  table(
    columns: (auto, auto, auto, auto, auto, auto, auto, auto),
    align: (center, center, center, left, left, left, left, center),
    table.header(
      [`id_compra`], [`id_cliente`], [`nombre_cliente`], [`ciudad_cliente`], [`telefonos_cliente`], [`id_producto`], [`nombre_producto`], [`cant.`],
    ),
    [1001], [42], [Ana Pérez], [La Plata], [221-555-1010, 221-555-2020], [7], [Yerba 1kg], [2],
    [1001], [42], [Ana Pérez], [La Plata], [221-555-1010, 221-555-2020], [12], [Bizcochuelo], [1],
    [1002], [42], [Ana Perez], [La Plata], [221-555-1010, 221-555-2020], [7], [Yerba 1kg], [1],
    [1003], [88], [Bruno Díaz], [Quilmes], [11-4000-0001], [7], [Yerba 1kg], [3],
    [1003], [88], [Bruno Díaz], [Quilmes], [11-4000-0001], [22], [Café molido], [1],
    [1004], [42], [Ana Pérez], [Berisso], [221-555-1010, 221-555-3030], [22], [Café molido], [2],
    [1005], [101], [Carla Suárez], [La Plata], [221-700-7777], [12], [Bizcochuelo], [4],
    [1006], [88], [Bruno Díaz], [Quilmes], [11-4000-0001], [12], [Bizcochuelo], [2],
  ),
) <tbl-inicial>

La sola inspección de la Tabla~@tbl-inicial alcanza para detectar las
patologías que motivan el resto del trabajo. El nombre de Ana Pérez
aparece tres veces, una de ellas sin tilde: ya hay un *dato fantasma*
declarando que existen dos clientes distintos cuando, en rigor, hay una
sola persona. Su dirección cambió de "La Plata" a "Berisso" entre la
compra 1003 y la 1004, pero las filas anteriores siguen exhibiendo el
valor viejo, dejando al esquema en un estado que es a la vez correcto
para el pasado e incorrecto para el presente, sin manera de
distinguirlo. La columna `telefonos_cliente` viola directamente la
*atomicidad* exigida por 1NF: dos teléfonos conviven en una misma
celda, separados por una coma. El nombre del producto "Yerba 1kg" se
repite literalmente en cuatro filas distintas; una corrección a "Yerba
mate 1kg" requeriría tocarlas todas. Y si quisiéramos dar de alta a un
cliente potencial que aún no compró nada, no tendríamos cómo hacerlo
sin completar campos de compra con `NULL`, deformando el significado de
la tabla.

== Dependencias funcionales del esquema inicial

El conjunto de dependencias funcionales que rige el dominio es el
siguiente. Se las lista con su lectura informal entre paréntesis:

- `id_cliente` $arrow.r$ `nombre_cliente, email_cliente, telefonos_cliente,
  direccion_cliente, ciudad_cliente, provincia_cliente, codigo_postal`
  (el cliente determina todos sus datos personales y de domicilio).
- `codigo_postal` $arrow.r$ `ciudad_cliente, provincia_cliente` (el
  código postal determina la localidad y la provincia, asumiendo el
  modelo postal argentino).
- `id_producto` $arrow.r$ `nombre_producto, categoria_producto,
  precio_unitario` (el producto determina su nombre, su categoría y
  —para simplificar el ejemplo— su precio vigente).
- `id_compra` $arrow.r$ `fecha_compra, id_cliente, monto_total` (la
  compra determina su fecha, su cliente y el monto total).
- `(id_compra, id_producto)` $arrow.r$ `cantidad, subtotal` (el ítem
  identificado por compra y producto determina la cantidad comprada y
  el subtotal asociado).

La *clave candidata* de la tabla, surgida de la última dependencia, es
el par compuesto `(id_compra, id_producto)`: es el conjunto mínimo de
atributos que identifica unívocamente cada fila, dado que una misma
compra puede contener varios productos distintos pero nunca dos veces
el mismo producto. La tomamos como *clave primaria* para el resto del
análisis. Todo el resto de los atributos es dependiente —directa o
transitivamente— de esa clave.

= Primera Forma Normal (1NF)

Un esquema está en *Primera Forma Normal* cuando todos sus atributos
son *atómicos*, es decir, cuando ninguna celda contiene una colección
de valores ni una estructura interna que haga falta parsear. En
términos más formales: el dominio de cada atributo está compuesto por
valores indivisibles desde la perspectiva del modelo relacional.

El esquema inicial *no* está en 1NF a causa del campo
`telefonos_cliente`, que almacena varios teléfonos separados por coma.
Esta práctica —común en bases artesanales— rompe propiedades centrales
del modelo relacional: no se puede indexar por teléfono individual, no
se puede pedir "todas las personas cuyo teléfono empieza por 221" sin
recurrir a funciones de cadenas frágiles, y la cardinalidad real
("¿cuántos teléfonos tiene Ana?") queda escondida detrás de una
representación textual. Peor todavía: cualquier coma agregada por
error transforma silenciosamente un teléfono en dos, sin que ningún
chequeo del motor pueda detectarlo.

La descomposición clásica para alcanzar 1NF consiste en *extraer la
multiplicidad* a una nueva relación donde cada elemento ocupa su propia
fila. En este caso, se reemplaza la columna `telefonos_cliente` por
una tabla `cliente_telefonos` que vincula cada teléfono con su cliente:

```sql
CREATE TABLE cliente_telefonos (
    id_cliente INTEGER,
    telefono   VARCHAR(30),
    PRIMARY KEY (id_cliente, telefono)
);
```

Con esta transformación cada celda contiene un único valor escalar y
el esquema queda en 1NF. Antes de pasar a 2NF resulta cómodo asumir,
sin pérdida de generalidad, que el resto de los atributos del esquema
inicial ya cumplen 1NF: el nombre, la dirección y demás se almacenan
como cadenas únicas y son tratados como atómicos para los fines de
este trabajo, aunque en un diseño más exigente bien podrían a su vez
descomponerse (calle, número, piso, departamento, etcétera).

= Segunda Forma Normal (2NF)

Una relación está en *Segunda Forma Normal* cuando está en 1NF y,
además, todos sus atributos no clave dependen *funcionalmente
completos* de la clave primaria. La 2NF está pensada específicamente
para esquemas con *clave compuesta*: ataca el caso en el que algún
atributo no clave depende sólo de una *parte* de la clave, configurando
una llamada *dependencia parcial*.

Nuestra tabla `ventas_brutas` tiene clave compuesta
`(id_compra, id_producto)`. Si la inspeccionamos a la luz de las
dependencias funcionales enumeradas antes, encontramos varias
dependencias parciales:

- `id_compra` $arrow.r$ `fecha_compra, id_cliente, monto_total` y de
  ahí todos los atributos del cliente. Estos atributos dependen
  únicamente de `id_compra`, no del par completo: para una misma
  compra, su fecha es la misma sin importar cuál de sus ítems estemos
  mirando.
- `id_producto` $arrow.r$ `nombre_producto, categoria_producto,
  precio_unitario`. El nombre del producto no depende de la compra
  particular en la que aparece.

Para alcanzar 2NF se *descomponen* esas dependencias parciales hacia
relaciones propias. Cada subconjunto de la clave compuesta del que
dependen atributos no clave se promueve a clave primaria de una nueva
tabla, llevándose consigo a sus dependientes. El esquema intermedio en
2NF queda así:

```sql
CREATE TABLE compras (
    id_compra      INTEGER PRIMARY KEY,
    fecha_compra   DATE NOT NULL,
    monto_total    NUMERIC(10, 2) NOT NULL,
    id_cliente     INTEGER NOT NULL,
    -- atributos del cliente, aún sin descomponer
    nombre_cliente     VARCHAR(80) NOT NULL,
    email_cliente      VARCHAR(120),
    direccion_cliente  VARCHAR(120),
    ciudad_cliente     VARCHAR(60),
    provincia_cliente  VARCHAR(60),
    codigo_postal      VARCHAR(8)
);

CREATE TABLE productos (
    id_producto        INTEGER PRIMARY KEY,
    nombre_producto    VARCHAR(80) NOT NULL,
    categoria_producto VARCHAR(40) NOT NULL,
    precio_unitario    NUMERIC(10, 2) NOT NULL
);

CREATE TABLE items_compra (
    id_compra    INTEGER NOT NULL REFERENCES compras (id_compra),
    id_producto  INTEGER NOT NULL REFERENCES productos (id_producto),
    cantidad     INTEGER NOT NULL CHECK (cantidad > 0),
    subtotal     NUMERIC(10, 2) NOT NULL,
    PRIMARY KEY (id_compra, id_producto)
);
```

La tabla `cliente_telefonos` introducida en 1NF acompaña sin
modificaciones. Con esta descomposición ya no se repiten los datos de
la compra una vez por cada ítem, ni los datos del producto una vez por
cada vez que aparece vendido. Sin embargo, el esquema aún no está en
3NF: en `compras` persisten atributos del *cliente*, que no dependen
de `id_compra` sino de `id_cliente`. Esa es la dependencia transitiva
que 3NF se propone eliminar.

= Tercera Forma Normal (3NF)

Una relación está en *Tercera Forma Normal* cuando está en 2NF y,
además, *ningún atributo no clave depende transitivamente de la clave
primaria*. La formulación equivalente, debida a Zaniolo, exige que
para toda dependencia funcional $X arrow.r A$ no trivial se cumpla al
menos una de las siguientes: $X$ es una superclave, o bien $A$ es parte
de alguna clave candidata. Informalmente: cada atributo no clave debe
depender de *la clave, la clave entera y nada más que la clave* —la
fórmula mnemónica acuñada por Bill Kent.

En la tabla `compras` resultante de 2NF, los atributos del cliente
dependen de `id_cliente`, y `id_cliente` depende de `id_compra`.
Estamos exactamente ante una *dependencia transitiva*:

$ "id_compra" arrow.r "id_cliente" arrow.r "nombre_cliente, direccion_cliente, ..." $

Adicionalmente, dentro de los datos del cliente persiste una segunda
dependencia transitiva entre el código postal y la ciudad/provincia:

$ "id_cliente" arrow.r "codigo_postal" arrow.r "ciudad, provincia" $

Cada dependencia transitiva se elimina extrayendo el determinante
intermedio y los atributos que lo siguen hacia una relación propia, y
reemplazando esos atributos en la relación original por una *clave
foránea* hacia la nueva tabla. Aplicado el procedimiento, el esquema
final en 3NF queda:

```sql
CREATE TABLE codigos_postales (
    codigo_postal  VARCHAR(8) PRIMARY KEY,
    ciudad         VARCHAR(60) NOT NULL,
    provincia      VARCHAR(60) NOT NULL
);

CREATE TABLE clientes (
    id_cliente     INTEGER PRIMARY KEY,
    nombre         VARCHAR(80) NOT NULL,
    email          VARCHAR(120) UNIQUE,
    direccion      VARCHAR(120),
    codigo_postal  VARCHAR(8)
                   REFERENCES codigos_postales (codigo_postal)
);

CREATE TABLE cliente_telefonos (
    id_cliente  INTEGER NOT NULL REFERENCES clientes (id_cliente),
    telefono    VARCHAR(30) NOT NULL,
    PRIMARY KEY (id_cliente, telefono)
);

CREATE TABLE categorias (
    id_categoria  SERIAL PRIMARY KEY,
    nombre        VARCHAR(40) NOT NULL UNIQUE
);

CREATE TABLE productos (
    id_producto      INTEGER PRIMARY KEY,
    nombre           VARCHAR(80) NOT NULL,
    id_categoria     INTEGER NOT NULL REFERENCES categorias (id_categoria),
    precio_unitario  NUMERIC(10, 2) NOT NULL CHECK (precio_unitario >= 0)
);

CREATE TABLE compras (
    id_compra     INTEGER PRIMARY KEY,
    fecha_compra  DATE NOT NULL,
    id_cliente    INTEGER NOT NULL REFERENCES clientes (id_cliente),
    monto_total   NUMERIC(10, 2) NOT NULL CHECK (monto_total >= 0)
);

CREATE TABLE items_compra (
    id_compra    INTEGER NOT NULL REFERENCES compras (id_compra),
    id_producto  INTEGER NOT NULL REFERENCES productos (id_producto),
    cantidad     INTEGER NOT NULL CHECK (cantidad > 0),
    subtotal     NUMERIC(10, 2) NOT NULL CHECK (subtotal >= 0),
    PRIMARY KEY (id_compra, id_producto)
);
```

Se decidió además promover la *categoría* del producto a su propia
tabla `categorias`. Estrictamente, mientras una categoría sea una
cadena libre, dejarla como columna en `productos` no viola 3NF; sin
embargo, en cuanto la categoría adquiera atributos propios (descripción,
margen sugerido, responsable comercial), o se quiera prevenir
ortografías inconsistentes —la diferencia silenciosa entre "Almacén" y
"Almacen"—, su extracción se vuelve mandatoria. Adelantarla aquí es un
movimiento defensivo barato.

La Tabla~@tbl-resumen-3nf sintetiza qué información vive en cada
relación del esquema final.

#figure(
  caption: [Distribución de hechos del dominio entre las relaciones del esquema en 3NF.],
  table(
    columns: (1fr, 1.1fr, 2fr),
    align: (left, left, left),
    table.header([Relación], [Clave primaria], [Hechos que almacena]),
    [`codigos_postales`], [`codigo_postal`], [Localización geográfica asociada a un CP.],
    [`clientes`], [`id_cliente`], [Datos personales del cliente y su CP.],
    [`cliente_telefonos`], [`(id_cliente, telefono)`], [Teléfonos múltiples por cliente.],
    [`categorias`], [`id_categoria`], [Catálogo de categorías de producto.],
    [`productos`], [`id_producto`], [Datos del producto y su precio vigente.],
    [`compras`], [`id_compra`], [Cabecera de la compra: cliente, fecha, total.],
    [`items_compra`], [`(id_compra, id_producto)`], [Detalle de productos por compra.],
  ),
) <tbl-resumen-3nf>

= Comparación antes y después

La Tabla~@tbl-antes-despues resume las propiedades del esquema antes y
después del proceso de normalización, en términos de redundancia,
anomalías y trazabilidad.

#figure(
  caption: [Comparación entre el esquema inicial y el esquema final en 3NF.],
  table(
    columns: (1.1fr, 1.4fr, 1.4fr),
    align: (left, left, left),
    table.header([Dimensión], [Esquema inicial], [Esquema en 3NF]),
    [Cantidad de tablas], [1], [7],
    [Redundancia de cliente], [Repetida por ítem comprado], [Una fila por cliente],
    [Redundancia de producto], [Repetida por compra], [Una fila por producto],
    [Anomalía de inserción], [No se puede insertar cliente sin compra], [Resuelta: tablas independientes],
    [Anomalía de actualización], [Cambio de dirección requiere $N$ filas], [Una sola fila por dato],
    [Anomalía de borrado], [Borrar compra borra cliente], [No: tablas separadas],
    [Atomicidad (1NF)], [Violada en `telefonos`], [Garantizada por diseño],
    [Integridad referencial], [Inexistente], [Chequeada por FKs del motor],
    [Datos contradictorios], [Posibles (Ana Pérez vs. Ana Perez)], [Imposibles si las FKs apuntan al mismo cliente],
    [Auditoría], [Granularidad de tabla única], [Granularidad por relación],
  ),
) <tbl-antes-despues>

= Datos fantasmas y auditoría de seguridad

Llamamos *datos fantasmas* a aquellas filas que, por construcción del
esquema, pueden afirmar algo que el resto del sistema contradice sin
que la base de datos tenga manera de notarlo. La normalización a 3NF
ataca este fenómeno de forma estructural, no cosmética: el objetivo
deja de ser "cuidar de no introducir inconsistencias" para pasar a ser
"hacer imposible introducirlas". La diferencia entre un esquema en 3NF
y uno sin normalizar no es estética sino de *invariantes verificables
por el motor*.

== Tipología de fantasmas y cómo los elimina cada paso

Conviene distinguir tres tipos de datos fantasmas, asociables uno a
uno con los pasos de la normalización:

- *Fantasmas de multiplicidad escondida.* Surgen cuando un atributo
  agrupa varios valores en una celda. La cadena
  `"221-555-1010, 221-555-2020"` puede convertirse, por un error de
  edición, en `"221-555-10102215552020"`, fusionando silenciosamente
  dos teléfonos en uno. La 1NF los elimina al exigir atomicidad: cada
  teléfono ocupa una fila, no hay manera de fusionarlos sin violar la
  PK compuesta.
- *Fantasmas de dependencia parcial.* Surgen cuando un hecho que
  depende de parte de la clave se repite junto a cada ítem. Si el
  monto total de la compra 1003 se almacena en cada ítem y un proceso
  modifica sólo una de las filas, los dos ítems quedan con totales
  diferentes para la misma compra. La 2NF los elimina al promover
  `compras` a tabla propia: el total vive en una sola fila y, por la
  unicidad de la clave, no admite contradicción posible.
- *Fantasmas de dependencia transitiva.* Surgen cuando un atributo
  depende de otro atributo no clave. Si la dirección del cliente
  aparece duplicada en cada cabecera de compra, una actualización
  parcial deja al cliente "viviendo en dos lugares". La 3NF los
  elimina al extraer el cliente: la dirección se actualiza en una sola
  fila y todas las compras existentes apuntan automáticamente a la
  versión vigente vía `id_cliente`.

La trayectoria es acumulativa. Cada forma normal cierra una clase de
ambigüedad. Lo notable es que las tres se traducen, dentro de la base
de datos relacional, en *restricciones declarativas* —claves primarias,
claves foráneas, restricciones `UNIQUE`, `CHECK`— que el motor verifica
en cada transacción, sin depender de la disciplina del código de
aplicación.

== Auditoría de seguridad: por qué la 3NF la simplifica

Una *auditoría de seguridad* de una base de datos persigue dos
preguntas a la vez: ¿quién pudo haber escrito qué?, y ¿qué garantías
tenemos de que lo escrito es coherente? La normalización a 3NF
contribuye sustancialmente a ambas. Enumeramos los argumentos.

*Fuente única de verdad por hecho.* En el esquema en 3NF, cada hecho
del dominio —el nombre de un cliente, su dirección, el precio actual
de un producto, la fecha de una compra— vive en exactamente una fila.
Auditar la veracidad de un dato no requiere reconciliar copias: hay
una y sólo una a inspeccionar. El concepto de "dato contradictorio
entre filas que deberían acordar" deja de existir como categoría
posible, no por convención, sino porque las redundancias que lo
habilitaban fueron eliminadas en origen.

*Granularidad de privilegios.* Con un esquema normalizado, el modelo
de privilegios SQL puede aprovecharse plenamente. Es perfectamente
viable ejecutar:

```sql
GRANT SELECT ON clientes TO rol_marketing;
GRANT SELECT, INSERT ON compras, items_compra TO rol_ventas;
REVOKE UPDATE ON clientes FROM rol_ventas;
```

En la tabla cajón-de-sastre original, *cualquier* privilegio de
escritura sobre `ventas_brutas` habilitaba a actualizar el nombre o la
dirección del cliente como efecto colateral, simplemente porque esas
columnas estaban repetidas en cada fila. Al normalizar, la sustancia
informacional queda particionada de forma que el control de acceso
sobre tablas se traduce sin pérdida en control de acceso sobre
*hechos*. Una auditoría puede aseverar con confianza que un rol que
no tiene `UPDATE` sobre `clientes` no pudo haber modificado datos
personales, mientras que en el esquema original la misma afirmación
era estrictamente falsa.

*Trazabilidad de origen.* En un esquema normalizado, la lectura de un
dato del cliente atraviesa siempre el mismo camino: `clientes.nombre`
para el padrón actual, eventualmente combinado con tablas de versiones
o historial si se llevan. Los logs de auditoría —ya sea pgAudit,
disparadores propios, o réplicas WAL— terminan vinculando
modificaciones a tablas con responsabilidades semánticas claras: una
fila modificada en `clientes` es una modificación al padrón de
clientes, sin ambigüedad. En el esquema original, en cambio, una
modificación a una fila de `ventas_brutas` podía cambiar un detalle de
compra, la dirección del cliente, o ambos a la vez, con un mismo
`UPDATE` que el log no distinguiría.

*Reducción de la superficie de tampering.* Supongamos que un atacante
gana acceso de escritura limitado a la base —por ejemplo, vía una
inyección SQL en una pantalla de carga de compras. En el esquema
original puede modificar la dirección o el email del cliente
incidentalmente, en cada fila de compra a la que tenga acceso,
contaminando 200 filas con datos manipulados. En el esquema en 3NF,
la pantalla de compras opera sobre `compras` e `items_compra`; la
tabla `clientes` simplemente *no está en su alcance*. El radio de
contaminación queda físicamente limitado al subgrafo de tablas
involucrado en la operación atacada. Esta forma de
*compartimentación* es directamente un beneficio del modelado
normalizado: no requiere herramientas extra, sólo aprovechar que cada
hecho vive en una sola tabla.

*Integridad referencial como invariante chequeable.* Las claves
foráneas del esquema en 3NF son afirmaciones formales del estilo
"toda compra registrada pertenece a un cliente existente". El motor
las hace cumplir en cada transacción. Esto convierte una propiedad
deseada del dominio en un *invariante verificable*, que un auditor
puede comprobar consultando el catálogo (`information_schema`,
`pg_constraint`) en lugar de inspeccionando datos. La tabla original
no admite siquiera la formulación de esta afirmación: no existe un
"padrón de clientes" sobre el cual definirla.

*Detección de anomalías post-hoc.* Cuando aparece un dato extraño —un
nombre con caracteres raros, una dirección sospechosa— en un esquema
normalizado, hay una sola fila a inspeccionar y un solo cliente a
investigar. En un esquema con redundancia, la misma anomalía debería
detectarse al mismo tiempo en todas sus copias para no ser ambigua,
y una copia disidente puede ser, indistintamente, el ataque o la
filtración o el error de migración o simplemente una fila vieja.
Con una sola fuente de verdad, la afirmación "este dato es anómalo"
tiene un denotado unívoco.

== Un ejemplo concreto

Volviendo a la Tabla~@tbl-inicial: la coexistencia de "Ana Pérez" y
"Ana Perez" para `id_cliente = 42` es un dato fantasma del esquema sin
normalizar. Un auditor que recorra el listado debería decidir si se
trata de dos clientes distintos, de un error de tipeo en una fila, o
de una manipulación deliberada para escapar a un filtro por nombre
exacto. En el esquema en 3NF, la fila correspondiente a `id_cliente =
42` aparece una sola vez en `clientes`; sus 18 compras la referencian
vía clave foránea. No hay ambigüedad posible: el nombre está donde
debe estar, hay un solo nombre, y modificar el nombre del cliente es
una operación rastreable a una única tabla, no un efecto secundario
de 18 escrituras en una tabla operativa.

= Limitaciones y contrapartidas

Sería deshonesto presentar a la 3NF como una panacea. La
descomposición tiene costos reales, y las decisiones de diseño
robustas exigen ponderarlos.

*Costo en consultas.* Cada `JOIN` adicional tiene un costo de planning
y ejecución. Reportes que en el esquema original eran un `SELECT *
FROM ventas_brutas WHERE ...` ahora requieren cuatro o cinco joins
para reconstituir la información equivalente. En la enorme mayoría de
los esquemas operacionales con cardinalidades razonables, los joins
con índices apropiados resultan baratos; pero en cargas analíticas
pesadas, donde se barren millones de filas, la diferencia se hace
notar. Esto motiva la *denormalización deliberada* hacia esquemas de
data warehouse (star schema, snowflake schema), donde se aceptan
redundancias controladas a cambio de minimizar joins en consultas
agregadas. La cuestión clave es que la denormalización en estos
contextos es *consciente*, derivada de un esquema normalizado de
partida, y suele aislarse a réplicas analíticas separadas del OLTP.

*Complejidad de transacciones.* Operaciones que antes eran un `INSERT`
único hoy involucran varias tablas. Una venta nueva implica insertar
en `compras` y en `items_compra`, posiblemente dar de alta al cliente
en `clientes` si es nuevo, y vincularlo a un código postal existente.
Estas escrituras deben envolverse en una transacción para preservar
la atomicidad lógica, lo cual no es ningún problema —es para lo que
las transacciones existen—, pero impone disciplina en el código de
aplicación.

*Más allá de 3NF.* La Forma Normal de Boyce-Codd (BCNF) refuerza la
3NF exigiendo que *todo* determinante sea superclave, eliminando
ciertas patologías residuales que 3NF tolera cuando intervienen claves
candidatas superpuestas. La 4NF ataca dependencias multivaluadas no
triviales; la 5NF, dependencias de unión. En la práctica industrial,
el rendimiento decreciente de cada paso adicional, junto con la
infrecuencia de las patologías que cada uno ataca, hace que 3NF sea
el destino canónico. La regla mnemotécnica clásica —"the key, the
whole key, and nothing but the key, so help me Codd"— resume la
ambición: una vez alcanzada, los pasos posteriores se aplican
quirúrgicamente sólo donde el esquema lo amerite.

*Cuándo conviene quedarse en 3NF.* En síntesis: cuando el esquema es
operacional, las consultas son predominantemente puntuales (apuntadas
por clave), las cardinalidades son moderadas, y la prioridad es la
integridad de los datos antes que el throughput analítico. Cuando se
necesita alta performance en agregaciones masivas, la solución no es
no normalizar el OLTP sino mantenerlo normalizado y desnormalizar
hacia una réplica analítica.

= Conclusiones

El recorrido desde una tabla única hasta un esquema en 3NF muestra que
la normalización es, antes que un ejercicio teórico, una técnica
*reductora de varianza*: cada paso elimina una categoría completa de
estados inconsistentes que el esquema anterior toleraba. La 1NF
elimina la multiplicidad escondida en cadenas; la 2NF elimina las
dependencias parciales que duplican atributos junto a cada ítem; la
3NF elimina las dependencias transitivas que cosifican como redundancia
relaciones que pertenecen a otra entidad. Tras los tres pasos, el
esquema resultante tiene la propiedad de que *cada hecho del dominio
vive en una sola fila*, propiedad que se traduce en cuatro
consecuencias operativas directas: imposibilidad estructural de
ciertos datos contradictorios, granularidad de privilegios alineada
con la granularidad semántica, compartimentación física del radio de
impacto de cualquier escritura, e invariantes de integridad
verificables por el motor.

Para una auditoría de seguridad, estas propiedades cambian
cualitativamente lo que es posible afirmar sobre el sistema. La
pregunta "¿pudo este rol haber alterado los datos del cliente X?"
deja de requerir un análisis exhaustivo del log para volverse una
inferencia del modelo de privilegios. La pregunta "¿qué tan
contaminado está el repositorio después del incidente?" deja de
involucrar reconciliación de copias para volverse acotada a un
subconjunto identificable de filas. La pregunta "¿este dato anómalo
es el real o uno fantasma?" deja de tener sentido, porque sólo hay
uno.

El precio se paga en joins, en complejidad transaccional y en una
curva de aprendizaje inicial para diseñar el esquema. Para los
sistemas operacionales típicos, ese precio es ampliamente menor que el
costo crónico de auditar un esquema sin normalizar. La 3NF no es un
fin estético, sino la forma de mover invariantes del dominio desde la
disciplina del código de aplicación hacia el motor de la base de
datos, donde —garantizados por el sistema— pueden, finalmente, ser
auditados como tales.
