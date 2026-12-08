<!-- Generado por scripts/generar_documentacion_modelo.py a partir del diccionario de Oracle. No editar a mano. -->

# Modelo lógico relacional

Atributos con tipos lógicos y claves. PK primaria · FK foránea · UK única
(en claves compuestas la marca aparece en cada columna).

## Modelo completo (todas las tablas y relaciones)

```mermaid
erDiagram
    PERSONA ||--o{ HUELLA_DIGITAL : "registra"
    PERSONA ||--o| USUARIO_SISTEMA : "tiene cuenta"
    ROL ||--o{ USUARIO_SISTEMA : "clasifica"
    SUCURSAL |o--o{ USUARIO_SISTEMA : "emplea"
    CATEGORIA_VEHICULO ||--o{ MODELO_VEHICULO : "agrupa"
    MODELO_VEHICULO ||--o{ VEHICULO : "describe"
    PERSONA ||--o{ VEHICULO : "es propietaria de"
    PERSONA ||--o{ SUBVENCION_VEHICULO : "es titular de"
    REGLA_NEGOCIO |o--o{ SUBVENCION_VEHICULO : "fija litros de"
    VEHICULO ||--o{ SUBVENCION_VEHICULO : "recibe"
    LOCALIDAD ||--o{ SUCURSAL : "ubica"
    SUCURSAL ||--o{ SURTIDOR : "dispone de"
    SUCURSAL ||--o{ TANQUE_ESTACION : "almacena en"
    TANQUE_ESTACION ||--o{ MEDICION_TANQUE : "se mide con"
    USUARIO_SISTEMA |o--o{ MEDICION_TANQUE : "registra"
    PLANTA_YPFB ||--o{ DESPACHO_YPFB : "envía"
    SUCURSAL ||--o{ DESPACHO_YPFB : "recibe"
    SUCURSAL ||--o{ INSPECCION_ANH : "es inspeccionada en"
    DESPACHO_YPFB |o--o{ RECLAMO_CALIDAD : "es cuestionado en"
    PERSONA |o--o{ RECLAMO_CALIDAD : "presenta"
    SUCURSAL ||--o{ RECLAMO_CALIDAD : "recibe"
    VEHICULO |o--o{ RECLAMO_CALIDAD : "es afectado en"
    HUELLA_DIGITAL ||--o{ TRANSACCION_CARGA : "autoriza"
    SUBVENCION_VEHICULO |o--o{ TRANSACCION_CARGA : "se consume en"
    SURTIDOR ||--o{ TRANSACCION_CARGA : "despacha"
    VEHICULO |o--o{ TRANSACCION_CARGA : "es abastecido en"
    TRANSACCION_CARGA ||--o| CARGA_BIDON : "se detalla en"
    PERSONA |o--o{ ALERTA_FRAUDE : "acumula"
    REGLA_NEGOCIO |o--o{ ALERTA_FRAUDE : "es incumplida en"
    USUARIO_SISTEMA |o--o{ ALERTA_FRAUDE : "revisa"
    SUCURSAL |o--o{ ALERTA_FRAUDE : "acumula"
    TRANSACCION_CARGA |o--o{ ALERTA_FRAUDE : "origina"
    VEHICULO |o--o{ ALERTA_FRAUDE : "acumula"
    PERSONA {
        numero id_persona PK
        texto ci UK
        texto nombres
        texto apellidos
        fecha fecha_nacimiento
        texto telefono
        texto correo
        numero activa
        fecha_hora fecha_registro
    }
    HUELLA_DIGITAL {
        numero id_huella PK
        numero id_persona FK, UK
        texto dedo UK
        binario plantilla_cifrada
        fecha_hora fecha_registro
        numero activa
    }
    ROL {
        numero id_rol PK
        texto codigo UK
        texto descripcion
    }
    USUARIO_SISTEMA {
        numero id_usuario PK
        numero id_persona FK, UK
        numero id_rol FK
        numero id_sucursal FK
        texto username UK
        texto password_hash
        numero activo
        numero intentos_fallidos
        fecha_hora bloqueado_hasta
        fecha_hora ultimo_acceso
        fecha_hora fecha_creacion
    }
    CATEGORIA_VEHICULO {
        numero id_categoria PK
        texto nombre UK
        texto descripcion
        numero consumo_esperado_litros_dia
    }
    MODELO_VEHICULO {
        numero id_modelo PK
        numero id_categoria FK
        texto marca UK
        texto nombre UK
        numero anio_modelo UK
        numero cilindrada_cc UK
        texto tipo_combustible
        numero capacidad_tanque_litros
        numero consumo_km_por_litro
        numero autonomia_horas_tanque_lleno
    }
    VEHICULO {
        numero id_vehiculo PK
        numero id_modelo FK
        numero id_persona FK
        texto placa UK
        texto codigo_rfid UK
        texto nro_chasis UK
        texto color
        numero activo
    }
    REGLA_NEGOCIO {
        numero id_regla PK
        texto codigo UK
        texto descripcion
        texto tipo_combustible UK
        numero valor_numerico
        fecha_hora vigente_desde UK
        fecha_hora vigente_hasta
        numero activa
    }
    PRECIO_COMBUSTIBLE {
        numero id_precio PK
        texto tipo_combustible UK
        texto tipo_precio UK
        numero precio_unidad
        fecha_hora vigente_desde UK
        fecha_hora vigente_hasta
    }
    SUBVENCION_VEHICULO {
        numero id_subvencion PK
        numero id_persona FK
        numero id_vehiculo FK, UK
        numero id_regla FK
        fecha periodo_inicio UK
        fecha periodo_fin
        numero litros_asignados
        numero litros_consumidos
        texto estado
        fecha_hora fecha_asignacion
        fecha_hora fecha_agotamiento
    }
    LOCALIDAD {
        numero id_localidad PK
        texto departamento UK
        texto ciudad UK
    }
    SUCURSAL {
        numero id_sucursal PK
        numero id_localidad FK
        texto codigo_anh UK
        texto nombre
        texto empresa
        texto zona
        texto direccion
        numero latitud
        numero longitud
        numero activa
    }
    SURTIDOR {
        numero id_surtidor PK
        numero id_sucursal FK, UK
        numero numero UK
        texto tipo_combustible
        numero activo
    }
    TANQUE_ESTACION {
        numero id_tanque PK
        numero id_sucursal FK, UK
        texto tipo_combustible UK
        numero capacidad_litros
        numero stock_inicial_litros
        fecha_hora fecha_stock_inicial
        numero activo
    }
    MEDICION_TANQUE {
        numero id_medicion PK
        numero id_tanque FK
        numero id_usuario FK
        numero litros_medidos
        fecha_hora fecha_hora
        texto observaciones
    }
    PLANTA_YPFB {
        numero id_planta PK
        texto nombre UK
        texto ubicacion
    }
    DESPACHO_YPFB {
        numero id_despacho PK
        numero id_sucursal FK
        numero id_planta FK
        texto tipo_combustible
        texto nro_lote
        numero litros
        texto placa_cisterna
        fecha_hora fecha_hora
    }
    INSPECCION_ANH {
        numero id_inspeccion PK
        numero id_sucursal FK
        texto inspector
        fecha_hora fecha_hora
        texto resultado
        texto_largo observaciones
    }
    RECLAMO_CALIDAD {
        numero id_reclamo PK
        numero id_sucursal FK
        numero id_despacho FK
        numero id_persona FK
        numero id_vehiculo FK
        texto descripcion
        texto estado
        fecha_hora fecha_reclamo
        fecha_hora fecha_resolucion
    }
    TRANSACCION_CARGA {
        numero id_transaccion PK
        numero id_surtidor FK
        numero id_huella FK
        numero id_vehiculo FK
        numero id_subvencion FK
        texto tipo_carga
        numero litros_total
        numero litros_subvencionados
        numero litros_internacionales
        numero precio_subvencionado
        numero precio_internacional
        numero monto_total
        numero tanque_lleno
        texto motivo_precio_internacional
        texto estado
        fecha_hora fecha_hora
    }
    CARGA_BIDON {
        numero id_carga_bidon PK
        numero id_transaccion FK, UK
        numero capacidad_bidon_litros
        numero cantidad_bidones
        numero litros_cargados
        texto uso_declarado
    }
    ALERTA_FRAUDE {
        numero id_alerta PK
        numero id_transaccion FK
        numero id_sucursal FK
        numero id_persona FK
        numero id_vehiculo FK
        numero id_regla FK
        numero id_usuario_revisor FK
        texto tipo_alerta
        texto severidad
        texto descripcion
        numero distancia_km
        numero tiempo_transcurrido_min
        texto estado
        texto resolucion
        fecha_hora fecha_alerta
        fecha_hora fecha_revision
    }
    AUDITORIA_OPERACION {
        numero id_auditoria PK
        texto tabla_afectada
        texto id_registro
        texto operacion
        texto usuario_bd
        texto usuario_app
        texto terminal
        fecha_hora fecha_hora
        texto_largo valores_anteriores
        texto_largo valores_nuevos
    }
```

Debajo, el mismo modelo dividido por áreas.

## Personas y seguridad de la aplicación

```mermaid
erDiagram
    PERSONA ||--o{ HUELLA_DIGITAL : "registra"
    PERSONA ||--o| USUARIO_SISTEMA : "tiene cuenta"
    ROL ||--o{ USUARIO_SISTEMA : "clasifica"
    SUCURSAL |o--o{ USUARIO_SISTEMA : "emplea"
    PERSONA {
        numero id_persona PK
        texto ci UK
        texto nombres
        texto apellidos
        fecha fecha_nacimiento
        texto telefono
        texto correo
        numero activa
        fecha_hora fecha_registro
    }
    HUELLA_DIGITAL {
        numero id_huella PK
        numero id_persona FK, UK
        texto dedo UK
        binario plantilla_cifrada
        fecha_hora fecha_registro
        numero activa
    }
    ROL {
        numero id_rol PK
        texto codigo UK
        texto descripcion
    }
    USUARIO_SISTEMA {
        numero id_usuario PK
        numero id_persona FK, UK
        numero id_rol FK
        numero id_sucursal FK
        texto username UK
        texto password_hash
        numero activo
        numero intentos_fallidos
        fecha_hora bloqueado_hasta
        fecha_hora ultimo_acceso
        fecha_hora fecha_creacion
    }
```

## Vehículos

```mermaid
erDiagram
    CATEGORIA_VEHICULO ||--o{ MODELO_VEHICULO : "agrupa"
    MODELO_VEHICULO ||--o{ VEHICULO : "describe"
    PERSONA ||--o{ VEHICULO : "es propietaria de"
    CATEGORIA_VEHICULO {
        numero id_categoria PK
        texto nombre UK
        texto descripcion
        numero consumo_esperado_litros_dia
    }
    MODELO_VEHICULO {
        numero id_modelo PK
        numero id_categoria FK
        texto marca UK
        texto nombre UK
        numero anio_modelo UK
        numero cilindrada_cc UK
        texto tipo_combustible
        numero capacidad_tanque_litros
        numero consumo_km_por_litro
        numero autonomia_horas_tanque_lleno
    }
    VEHICULO {
        numero id_vehiculo PK
        numero id_modelo FK
        numero id_persona FK
        texto placa UK
        texto codigo_rfid UK
        texto nro_chasis UK
        texto color
        numero activo
    }
```

## Reglas, precios y subsidio

```mermaid
erDiagram
    PERSONA ||--o{ SUBVENCION_VEHICULO : "es titular de"
    REGLA_NEGOCIO |o--o{ SUBVENCION_VEHICULO : "fija litros de"
    VEHICULO ||--o{ SUBVENCION_VEHICULO : "recibe"
    REGLA_NEGOCIO {
        numero id_regla PK
        texto codigo UK
        texto descripcion
        texto tipo_combustible UK
        numero valor_numerico
        fecha_hora vigente_desde UK
        fecha_hora vigente_hasta
        numero activa
    }
    PRECIO_COMBUSTIBLE {
        numero id_precio PK
        texto tipo_combustible UK
        texto tipo_precio UK
        numero precio_unidad
        fecha_hora vigente_desde UK
        fecha_hora vigente_hasta
    }
    SUBVENCION_VEHICULO {
        numero id_subvencion PK
        numero id_persona FK
        numero id_vehiculo FK, UK
        numero id_regla FK
        fecha periodo_inicio UK
        fecha periodo_fin
        numero litros_asignados
        numero litros_consumidos
        texto estado
        fecha_hora fecha_asignacion
        fecha_hora fecha_agotamiento
    }
```

## Estaciones de servicio

```mermaid
erDiagram
    LOCALIDAD ||--o{ SUCURSAL : "ubica"
    SUCURSAL ||--o{ SURTIDOR : "dispone de"
    SUCURSAL ||--o{ TANQUE_ESTACION : "almacena en"
    TANQUE_ESTACION ||--o{ MEDICION_TANQUE : "se mide con"
    USUARIO_SISTEMA |o--o{ MEDICION_TANQUE : "registra"
    LOCALIDAD {
        numero id_localidad PK
        texto departamento UK
        texto ciudad UK
    }
    SUCURSAL {
        numero id_sucursal PK
        numero id_localidad FK
        texto codigo_anh UK
        texto nombre
        texto empresa
        texto zona
        texto direccion
        numero latitud
        numero longitud
        numero activa
    }
    SURTIDOR {
        numero id_surtidor PK
        numero id_sucursal FK, UK
        numero numero UK
        texto tipo_combustible
        numero activo
    }
    TANQUE_ESTACION {
        numero id_tanque PK
        numero id_sucursal FK, UK
        texto tipo_combustible UK
        numero capacidad_litros
        numero stock_inicial_litros
        fecha_hora fecha_stock_inicial
        numero activo
    }
    MEDICION_TANQUE {
        numero id_medicion PK
        numero id_tanque FK
        numero id_usuario FK
        numero litros_medidos
        fecha_hora fecha_hora
        texto observaciones
    }
```

## YPFB y ANH

```mermaid
erDiagram
    PLANTA_YPFB ||--o{ DESPACHO_YPFB : "envía"
    SUCURSAL ||--o{ DESPACHO_YPFB : "recibe"
    SUCURSAL ||--o{ INSPECCION_ANH : "es inspeccionada en"
    DESPACHO_YPFB |o--o{ RECLAMO_CALIDAD : "es cuestionado en"
    PERSONA |o--o{ RECLAMO_CALIDAD : "presenta"
    SUCURSAL ||--o{ RECLAMO_CALIDAD : "recibe"
    VEHICULO |o--o{ RECLAMO_CALIDAD : "es afectado en"
    PLANTA_YPFB {
        numero id_planta PK
        texto nombre UK
        texto ubicacion
    }
    DESPACHO_YPFB {
        numero id_despacho PK
        numero id_sucursal FK
        numero id_planta FK
        texto tipo_combustible
        texto nro_lote
        numero litros
        texto placa_cisterna
        fecha_hora fecha_hora
    }
    INSPECCION_ANH {
        numero id_inspeccion PK
        numero id_sucursal FK
        texto inspector
        fecha_hora fecha_hora
        texto resultado
        texto_largo observaciones
    }
    RECLAMO_CALIDAD {
        numero id_reclamo PK
        numero id_sucursal FK
        numero id_despacho FK
        numero id_persona FK
        numero id_vehiculo FK
        texto descripcion
        texto estado
        fecha_hora fecha_reclamo
        fecha_hora fecha_resolucion
    }
```

## Operaciones de abastecimiento

```mermaid
erDiagram
    HUELLA_DIGITAL ||--o{ TRANSACCION_CARGA : "autoriza"
    SUBVENCION_VEHICULO |o--o{ TRANSACCION_CARGA : "se consume en"
    SURTIDOR ||--o{ TRANSACCION_CARGA : "despacha"
    VEHICULO |o--o{ TRANSACCION_CARGA : "es abastecido en"
    TRANSACCION_CARGA ||--o| CARGA_BIDON : "se detalla en"
    TRANSACCION_CARGA {
        numero id_transaccion PK
        numero id_surtidor FK
        numero id_huella FK
        numero id_vehiculo FK
        numero id_subvencion FK
        texto tipo_carga
        numero litros_total
        numero litros_subvencionados
        numero litros_internacionales
        numero precio_subvencionado
        numero precio_internacional
        numero monto_total
        numero tanque_lleno
        texto motivo_precio_internacional
        texto estado
        fecha_hora fecha_hora
    }
    CARGA_BIDON {
        numero id_carga_bidon PK
        numero id_transaccion FK, UK
        numero capacidad_bidon_litros
        numero cantidad_bidones
        numero litros_cargados
        texto uso_declarado
    }
```

## Control y auditoría

```mermaid
erDiagram
    PERSONA |o--o{ ALERTA_FRAUDE : "acumula"
    REGLA_NEGOCIO |o--o{ ALERTA_FRAUDE : "es incumplida en"
    USUARIO_SISTEMA |o--o{ ALERTA_FRAUDE : "revisa"
    SUCURSAL |o--o{ ALERTA_FRAUDE : "acumula"
    TRANSACCION_CARGA |o--o{ ALERTA_FRAUDE : "origina"
    VEHICULO |o--o{ ALERTA_FRAUDE : "acumula"
    ALERTA_FRAUDE {
        numero id_alerta PK
        numero id_transaccion FK
        numero id_sucursal FK
        numero id_persona FK
        numero id_vehiculo FK
        numero id_regla FK
        numero id_usuario_revisor FK
        texto tipo_alerta
        texto severidad
        texto descripcion
        numero distancia_km
        numero tiempo_transcurrido_min
        texto estado
        texto resolucion
        fecha_hora fecha_alerta
        fecha_hora fecha_revision
    }
    AUDITORIA_OPERACION {
        numero id_auditoria PK
        texto tabla_afectada
        texto id_registro
        texto operacion
        texto usuario_bd
        texto usuario_app
        texto terminal
        fecha_hora fecha_hora
        texto_largo valores_anteriores
        texto_largo valores_nuevos
    }
```

## Esquema relacional

Clave primaria en **negrita**, foráneas en *cursiva*.

* `PERSONA` (**id_persona**, ci, nombres, apellidos, fecha_nacimiento, telefono, correo, activa, fecha_registro)
* `HUELLA_DIGITAL` (**id_huella**, *id_persona*, dedo, plantilla_cifrada, fecha_registro, activa)
* `ROL` (**id_rol**, codigo, descripcion)
* `USUARIO_SISTEMA` (**id_usuario**, *id_persona*, *id_rol*, *id_sucursal*, username, password_hash, activo, intentos_fallidos, bloqueado_hasta, ultimo_acceso, fecha_creacion)
* `CATEGORIA_VEHICULO` (**id_categoria**, nombre, descripcion, consumo_esperado_litros_dia)
* `MODELO_VEHICULO` (**id_modelo**, *id_categoria*, marca, nombre, anio_modelo, cilindrada_cc, tipo_combustible, capacidad_tanque_litros, consumo_km_por_litro, autonomia_horas_tanque_lleno)
* `VEHICULO` (**id_vehiculo**, *id_modelo*, *id_persona*, placa, codigo_rfid, nro_chasis, color, activo)
* `REGLA_NEGOCIO` (**id_regla**, codigo, descripcion, tipo_combustible, valor_numerico, vigente_desde, vigente_hasta, activa)
* `PRECIO_COMBUSTIBLE` (**id_precio**, tipo_combustible, tipo_precio, precio_unidad, vigente_desde, vigente_hasta)
* `SUBVENCION_VEHICULO` (**id_subvencion**, *id_persona*, *id_vehiculo*, *id_regla*, periodo_inicio, periodo_fin, litros_asignados, litros_consumidos, estado, fecha_asignacion, fecha_agotamiento)
* `LOCALIDAD` (**id_localidad**, departamento, ciudad)
* `SUCURSAL` (**id_sucursal**, *id_localidad*, codigo_anh, nombre, empresa, zona, direccion, latitud, longitud, activa)
* `SURTIDOR` (**id_surtidor**, *id_sucursal*, numero, tipo_combustible, activo)
* `TANQUE_ESTACION` (**id_tanque**, *id_sucursal*, tipo_combustible, capacidad_litros, stock_inicial_litros, fecha_stock_inicial, activo)
* `MEDICION_TANQUE` (**id_medicion**, *id_tanque*, *id_usuario*, litros_medidos, fecha_hora, observaciones)
* `PLANTA_YPFB` (**id_planta**, nombre, ubicacion)
* `DESPACHO_YPFB` (**id_despacho**, *id_sucursal*, *id_planta*, tipo_combustible, nro_lote, litros, placa_cisterna, fecha_hora)
* `INSPECCION_ANH` (**id_inspeccion**, *id_sucursal*, inspector, fecha_hora, resultado, observaciones)
* `RECLAMO_CALIDAD` (**id_reclamo**, *id_sucursal*, *id_despacho*, *id_persona*, *id_vehiculo*, descripcion, estado, fecha_reclamo, fecha_resolucion)
* `TRANSACCION_CARGA` (**id_transaccion**, *id_surtidor*, *id_huella*, *id_vehiculo*, *id_subvencion*, tipo_carga, litros_total, litros_subvencionados, litros_internacionales, precio_subvencionado, precio_internacional, monto_total, tanque_lleno, motivo_precio_internacional, estado, fecha_hora)
* `CARGA_BIDON` (**id_carga_bidon**, *id_transaccion*, capacidad_bidon_litros, cantidad_bidones, litros_cargados, uso_declarado)
* `ALERTA_FRAUDE` (**id_alerta**, *id_transaccion*, *id_sucursal*, *id_persona*, *id_vehiculo*, *id_regla*, *id_usuario_revisor*, tipo_alerta, severidad, descripcion, distancia_km, tiempo_transcurrido_min, estado, resolucion, fecha_alerta, fecha_revision)
* `AUDITORIA_OPERACION` (**id_auditoria**, tabla_afectada, id_registro, operacion, usuario_bd, usuario_app, terminal, fecha_hora, valores_anteriores, valores_nuevos)
