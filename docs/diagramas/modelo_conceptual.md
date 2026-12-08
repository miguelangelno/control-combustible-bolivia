<!-- Generado por scripts/generar_documentacion_modelo.py a partir del diccionario de Oracle. No editar a mano. -->

# Modelo conceptual (Entidad-Relación)

Entidades y relaciones con su cardinalidad, sin detalle de implementación.
Notación: `||` exactamente uno · `|o` cero o uno · `o{` cero o muchos.

## Vista general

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
    PRECIO_COMBUSTIBLE
    AUDITORIA_OPERACION
```

`AUDITORIA_OPERACION` no tiene relaciones a propósito: la bitácora debe sobrevivir a los registros que describe.

## Cardinalidades

| Relación | Lectura | Cardinalidad | Participación de la hija |
|---|---|---|---|
| persona — huella_digital | persona *registra* huella_digital (`id_persona`) | 1 : N | obligatoria |
| persona — usuario_sistema | persona *tiene cuenta* usuario_sistema (`id_persona`) | 1 : 1 | obligatoria |
| rol — usuario_sistema | rol *clasifica* usuario_sistema (`id_rol`) | 1 : N | obligatoria |
| sucursal — usuario_sistema | sucursal *emplea* usuario_sistema (`id_sucursal`) | 1 : N | opcional |
| categoria_vehiculo — modelo_vehiculo | categoria_vehiculo *agrupa* modelo_vehiculo (`id_categoria`) | 1 : N | obligatoria |
| modelo_vehiculo — vehiculo | modelo_vehiculo *describe* vehiculo (`id_modelo`) | 1 : N | obligatoria |
| persona — vehiculo | persona *es propietaria de* vehiculo (`id_persona`) | 1 : N | obligatoria |
| persona — subvencion_vehiculo | persona *es titular de* subvencion_vehiculo (`id_persona`) | 1 : N | obligatoria |
| regla_negocio — subvencion_vehiculo | regla_negocio *fija litros de* subvencion_vehiculo (`id_regla`) | 1 : N | opcional |
| vehiculo — subvencion_vehiculo | vehiculo *recibe* subvencion_vehiculo (`id_vehiculo`) | 1 : N | obligatoria |
| localidad — sucursal | localidad *ubica* sucursal (`id_localidad`) | 1 : N | obligatoria |
| sucursal — surtidor | sucursal *dispone de* surtidor (`id_sucursal`) | 1 : N | obligatoria |
| sucursal — tanque_estacion | sucursal *almacena en* tanque_estacion (`id_sucursal`) | 1 : N | obligatoria |
| tanque_estacion — medicion_tanque | tanque_estacion *se mide con* medicion_tanque (`id_tanque`) | 1 : N | obligatoria |
| usuario_sistema — medicion_tanque | usuario_sistema *registra* medicion_tanque (`id_usuario`) | 1 : N | opcional |
| planta_ypfb — despacho_ypfb | planta_ypfb *envía* despacho_ypfb (`id_planta`) | 1 : N | obligatoria |
| sucursal — despacho_ypfb | sucursal *recibe* despacho_ypfb (`id_sucursal`) | 1 : N | obligatoria |
| sucursal — inspeccion_anh | sucursal *es inspeccionada en* inspeccion_anh (`id_sucursal`) | 1 : N | obligatoria |
| despacho_ypfb — reclamo_calidad | despacho_ypfb *es cuestionado en* reclamo_calidad (`id_despacho`) | 1 : N | opcional |
| persona — reclamo_calidad | persona *presenta* reclamo_calidad (`id_persona`) | 1 : N | opcional |
| sucursal — reclamo_calidad | sucursal *recibe* reclamo_calidad (`id_sucursal`) | 1 : N | obligatoria |
| vehiculo — reclamo_calidad | vehiculo *es afectado en* reclamo_calidad (`id_vehiculo`) | 1 : N | opcional |
| huella_digital — transaccion_carga | huella_digital *autoriza* transaccion_carga (`id_huella`) | 1 : N | obligatoria |
| subvencion_vehiculo — transaccion_carga | subvencion_vehiculo *se consume en* transaccion_carga (`id_subvencion`) | 1 : N | opcional |
| surtidor — transaccion_carga | surtidor *despacha* transaccion_carga (`id_surtidor`) | 1 : N | obligatoria |
| vehiculo — transaccion_carga | vehiculo *es abastecido en* transaccion_carga (`id_vehiculo`) | 1 : N | opcional |
| transaccion_carga — carga_bidon | transaccion_carga *se detalla en* carga_bidon (`id_transaccion`) | 1 : 1 | obligatoria |
| persona — alerta_fraude | persona *acumula* alerta_fraude (`id_persona`) | 1 : N | opcional |
| regla_negocio — alerta_fraude | regla_negocio *es incumplida en* alerta_fraude (`id_regla`) | 1 : N | opcional |
| usuario_sistema — alerta_fraude | usuario_sistema *revisa* alerta_fraude (`id_usuario_revisor`) | 1 : N | opcional |
| sucursal — alerta_fraude | sucursal *acumula* alerta_fraude (`id_sucursal`) | 1 : N | opcional |
| transaccion_carga — alerta_fraude | transaccion_carga *origina* alerta_fraude (`id_transaccion`) | 1 : N | opcional |
| vehiculo — alerta_fraude | vehiculo *acumula* alerta_fraude (`id_vehiculo`) | 1 : N | opcional |
