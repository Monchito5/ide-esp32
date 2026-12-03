-- Esquema SQL para historial de ejecuciones del modulo Compilador ESP-IDF.
CREATE TABLE IF NOT EXISTS compilador_ejecuciones (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    fecha_utc TEXT NOT NULL DEFAULT (datetime('now')),
    tipo TEXT NOT NULL,
    proyecto TEXT NOT NULL,
    target TEXT,
    puerto TEXT,
    exito INTEGER NOT NULL DEFAULT 0,
    resumen TEXT,
    errores_json TEXT
);

CREATE INDEX IF NOT EXISTS idx_compilador_ejecuciones_fecha
    ON compilador_ejecuciones(fecha_utc DESC);
