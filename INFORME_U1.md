# INFORME_U1.md — TechStore (Unidad 1, OLTP SQL/NoSQL)

## 1) Justificación del Modelo Dual (SQL para Ventas, NoSQL para Productos)

En un entorno minorista como **TechStore**, las **ventas** requieren propiedades **ACID** (atomicidad, consistencia, aislamiento y durabilidad), trazabilidad, **claves foráneas** y auditoría. Por ello, el **modelo relacional (SQL)** es idóneo para registrar **transacciones críticas** (tickets de venta, relación con cliente y sucursal, detalle con cantidades y precios del momento). Estas operaciones transaccionales se benefician de **integridad referencial**, **restricciones** y **consultas normalizadas**, con garantías de consistencia al cerrar cada venta.

El **catálogo de productos**, en cambio, presenta atributos **flexibles y cambiantes** (variantes, especificaciones técnicas, colores, RAM, batería, etc.). Usar **NoSQL (MongoDB)** permite **documentos** con esquema **evolutivo**, anidado y heterogéneo; así se agregan o modifican campos sin migraciones costosas. Además, la lectura del catálogo es frecuente y **orientada a consulta**, sin requerimientos estrictos de transaccionalidad entre productos.

En la arquitectura propuesta, el **enlace lógico** entre ambos mundos se realiza a través de `sku`/`sku_producto`:  
- **SQL (techstore_sales)** usa `Detalle_Ventas.sku_producto` para referenciar el producto vendido.  
- **NoSQL (techstore_inventory)** mantiene el documento maestro `productos.sku`.  

Esta **separación de responsabilidades** maximiza la **consistencia** donde se necesita (ventas) y la **flexibilidad** donde aporta más valor (catálogo), preparando el terreno para un **Data Mart de Ventas** en fases siguientes (ETL/ELT).


---

## 2) Código ejecutado — NoSQL (MongoDB)


```js
// TechStore - Catálogo (MongoDB)
db = db.getSiblingDB("techstore_inventory");

// 1) Crear colección con validador (idempotente)
if (!db.getCollectionInfos({ name: "productos" }).length) {
  db.createCollection("productos", {
    validator: {
      $jsonSchema: {
        bsonType: "object",
        required: ["sku", "nombre", "precio_unitario", "stock", "especificaciones"],
        properties: {
          sku: { bsonType: "string", description: "Identificador único del producto (string)" },
          nombre: { bsonType: "string", description: "Nombre del producto" },
          precio_unitario: { bsonType: ["double","decimal","int","long"], minimum: 0, description: "Precio >= 0" },
          stock: { bsonType: ["int","long"], minimum: 0, description: "Stock >= 0" },
          especificaciones: { bsonType: "object", description: "Documento flexible con atributos técnicos" }
        }
      }
    },
    validationLevel: "moderate",
    validationAction: "error"
  });
}

// 2) Índice único en sku (evita duplicados)
db.productos.createIndex({ sku: 1 }, { unique: true, name: "ux_sku" });

// 3) Inserciones de ejemplo (idempotente mediante índice)
try {
  db.productos.insertMany([
    {
      sku: "TV123",
      nombre: "Smart TV 55” Samsung",
      precio_unitario: 799.99,
      stock: 10,
      especificaciones: { resolucion: "4K UHD", panel: "OLED", garantia_meses: 24, hdmi: 3 }
    },
    {
      sku: "LAP456",
      nombre: "Laptop HP 15” Core i7",
      precio_unitario: 999.50,
      stock: 5,
      especificaciones: { ram_gb: 16, almacenamiento: "512GB SSD", so: "Windows 11", pantalla: "15.6\"" }
    },
    {
      sku: "CEL789",
      nombre: "Smartphone Xiaomi Redmi Note 13",
      precio_unitario: 285.00,
      stock: 25,
      especificaciones: { camara_mp: 108, bateria_mah: 5000, so: "Android 14", dual_sim: true }
    }
  ], { ordered: false });
} catch (e) {
  print("InsertMany: ya existen documentos o el índice impidió duplicados.");
}

// 4) Consultas de verificación
print("-- Conteo de productos:");
printjson(db.productos.countDocuments({}));

print("-- Productos con stock <= 10:");
db.productos.find({ stock: { $lte: 10 } }).pretty();

print("-- Promedio de precio por prefijo SKU:");
db.productos.aggregate([
  { $project: { sku_prefix: { $substrCP: ["$sku", 0, 3] }, precio_unitario: 1 } },
  { $group: { _id: "$sku_prefix", avg_precio: { $avg: "$precio_unitario" } } }
]).forEach(printjson);

// 5) Actualizaciones y upsert
db.productos.updateOne({ sku: "CEL789" }, { $inc: { stock: -2 } });
db.productos.updateOne({ sku: "CEL789" }, { $set: { "especificaciones.color": "Negro" } });
db.productos.updateOne(
  { sku: "AUD111" },
  { $set: {
      nombre: "Audífonos Bluetooth XYZ",
      precio_unitario: 49.90,
      stock: 50,
      especificaciones: { bluetooth: "5.3", microfono: true, autonomia_horas: 30 }
    } },
  { upsert: true }
);
```


---

## 3) Código ejecutado — SQL (PostgreSQL)

> Ejecutar conectado a tu servidor (pgAdmin/DBeaver/psql).  
> Si lo necesitas, crea la base primero: `CREATE DATABASE techstore_sales; \c techstore_sales`

```sql
-- Esquema OLTP de Ventas para TechStore (PostgreSQL)

CREATE TABLE IF NOT EXISTS Clientes (
  id_cliente SERIAL PRIMARY KEY,
  nombre VARCHAR(100) NOT NULL,
  email VARCHAR(120),
  ciudad VARCHAR(80)
);

CREATE TABLE IF NOT EXISTS Sucursales (
  id_sucursal SERIAL PRIMARY KEY,
  nombre_sucursal VARCHAR(120) NOT NULL,
  ciudad VARCHAR(80)
);

CREATE TABLE IF NOT EXISTS Ventas (
  id_venta SERIAL PRIMARY KEY,
  id_cliente INT NOT NULL REFERENCES Clientes(id_cliente) ON UPDATE CASCADE ON DELETE RESTRICT,
  id_sucursal INT NOT NULL REFERENCES Sucursales(id_sucursal) ON UPDATE CASCADE ON DELETE RESTRICT,
  fecha_venta DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE IF NOT EXISTS Detalle_Ventas (
  id_detalle SERIAL PRIMARY KEY,
  id_venta INT NOT NULL REFERENCES Ventas(id_venta) ON UPDATE CASCADE ON DELETE CASCADE,
  sku_producto VARCHAR(20) NOT NULL, -- referencia lógica a MongoDB.productos.sku
  cantidad INT NOT NULL CHECK (cantidad > 0),
  precio_venta_momento NUMERIC(10,2) NOT NULL CHECK (precio_venta_momento >= 0)
);

-- Índices útiles
CREATE INDEX IF NOT EXISTS idx_ventas_cliente ON Ventas(id_cliente);
CREATE INDEX IF NOT EXISTS idx_ventas_sucursal ON Ventas(id_sucursal);
CREATE INDEX IF NOT EXISTS idx_detalle_venta ON Detalle_Ventas(id_venta);
CREATE INDEX IF NOT EXISTS idx_detalle_sku ON Detalle_Ventas(sku_producto);
```


---

## 4) Informe de Calidad de Datos (detección + mitigación en código)

### Problema 1 — `sku_producto` huérfano en SQL (no existe en MongoDB)
**Riesgo:** se registran ventas de un SKU que no está en el catálogo real.  
**Detección (estrategia práctica):** exportar SKUs de MongoDB a una tabla puente `Catalogo_SKU` en SQL y comparar:

```sql
-- Tabla puente para conciliación (cargar desde extracción de MongoDB)
CREATE TABLE IF NOT EXISTS Catalogo_SKU (
  sku VARCHAR(20) PRIMARY KEY
);

-- Detección de "huérfanos" en Detalle_Ventas
SELECT dv.sku_producto, COUNT(*) AS ocurrencias
FROM Detalle_Ventas dv
LEFT JOIN Catalogo_SKU c ON c.sku = dv.sku_producto
WHERE c.sku IS NULL
GROUP BY dv.sku_producto;
```

**Mitigación:** incorporar esta verificación en el **ETL** (rechazar o corregir), y/o exponer el catálogo MongoDB como **FDW** (postgres_fdw) o mediante un servicio API antes de insertar el detalle.

---

### Problema 2 — Duplicados de `sku` en MongoDB
**Riesgo:** inconsistencias de stock/precio.  
**Prevención:** índice único (incluido arriba).  
**Detección histórica (si el índice no existía):**

```js
// Buscar posibles duplicados de sku (antes de poner el índice único)
db.productos.aggregate([
  { $group: { _id: "$sku", count: { $sum: 1 }, ids: { $push: "$_id" } } },
  { $match: { count: { $gt: 1 } } }
]).forEach(printjson);
```

**Mitigación:** consolidar documentos duplicados y **colocar el índice único** para impedir reincidencia.

---

### Problema 3 — `email` nulo o mal formado en Clientes (SQL)
**Riesgo:** afecta segmentación y campañas.  
**Detección:**

```sql
-- Nulos
SELECT * FROM Clientes WHERE email IS NULL OR email = '';

-- Formato simple con regex (PostgreSQL)
SELECT * FROM Clientes
WHERE email IS NOT NULL
  AND email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$';
```

**Mitigación (a futuro):** si tu app lo permite, agrega `CHECK` de formato o valida en capa de aplicación/ETL.  
> Nota: los `CHECK` rígidos pueden bloquear correcciones; muchas veces conviene validar en entrada y limpiar en ETL.

```sql
-- Ejemplo de CHECK (coméntalo si prefieres validar en ETL)
-- ALTER TABLE Clientes
-- ADD CONSTRAINT email_formato_chk
-- CHECK (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$');
```


---

## 5) Cómo ejecutar

**MongoDB (mongosh):**
```bash
mongosh
load("AVANCE_UNIDAD_1/SISTEMA_NOSQL/operaciones_productos.mongodb")
```

**PostgreSQL (psql):**
```bash
CREATE DATABASE techstore_sales;
\c techstore_sales
\i AVANCE_UNIDAD_1/SISTEMA_SQL/schema_ventas.sql
\dt
```

Con esto cumples el **Avance 1**: código reproducible, justificación del modelo dual y control de calidad con detección + mitigación.
