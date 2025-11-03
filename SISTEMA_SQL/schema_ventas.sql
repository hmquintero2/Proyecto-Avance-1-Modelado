

-- CREATE DATABASE techstore_sales;
-- \c techstore_sales;

CREATE TABLE IF NOT EXISTS Clientes (
  id_cliente SERIAL PRIMARY KEY,
  nombre VARCHAR(100) NOT NULL,
  email VARCHAR(120),
  ciudad VARCHAR(80)
  -- Sugerencia de control adicional:
  -- , CONSTRAINT email_formato_chk CHECK (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')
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
  sku_producto VARCHAR(20) NOT NULL, -- Conexión lógica con MongoDB.products.sku
  cantidad INT NOT NULL CHECK (cantidad > 0),
  precio_venta_momento NUMERIC(10,2) NOT NULL CHECK (precio_venta_momento >= 0)
);

-- Índices sugeridos
CREATE INDEX IF NOT EXISTS idx_ventas_cliente ON Ventas(id_cliente);
CREATE INDEX IF NOT EXISTS idx_ventas_sucursal ON Ventas(id_sucursal);
CREATE INDEX IF NOT EXISTS idx_detalle_venta ON Detalle_Ventas(id_venta);
CREATE INDEX IF NOT EXISTS idx_detalle_sku ON Detalle_Ventas(sku_producto);
