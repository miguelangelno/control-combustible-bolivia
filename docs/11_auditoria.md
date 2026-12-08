# Auditoría de la base de datos

Entregable 13 (sección 3.10 del enunciado).

## 1. Dos registros complementarios

| | Auditoría unificada de Oracle | Bitácora funcional (`auditoria_operacion`) |
|---|---|---|
| Nivel | Sentencia | Fila |
| Responde | Quién ejecutó qué, cuándo, desde dónde y si tuvo éxito | Qué fila cambió y con qué valores antes y después |
| La escribe | El motor | Triggers y paquetes |
| Dónde vive | `AUDSYS`, en `TS_COMB_AUD` | Tabla del modelo |
| Quién la lee | `AUD_LECTOR`, `SEC_AUDITADMIN`, DBA | `R_AUDITOR` |
| Se puede alterar | No con DML; depuración solo con `DBMS_AUDIT_MGMT` | No: trigger `trg_auditoria_inmutable` |

## 2. Políticas habilitadas

Definidas en [02_auditoria_unificada.sql](../db/04_seguridad/02_auditoria_unificada.sql)
y administradas por `SEC_AUDITADMIN`.

| Política | Registra |
|----------|----------|
| `POL_COMB_SESIONES` | Inicios y cierres de sesión, incluidos los fallidos (salvo `SYS`, para no registrar el control de salud) |
| `POL_COMB_DML_CRITICO` | `INSERT`, `UPDATE`, `DELETE` en las tablas críticas; intentos de alterar la bitácora |
| `POL_COMB_ESQUEMA_DDL` | Creación, cambio y borrado de objetos |
| `POL_COMB_ADMINISTRACION` | Base, tablespaces, directorios y Data Pump |
| `POL_COMB_PRIVILEGIOS_ANY` | Uso de privilegios de sistema de alto impacto |
| `POL_COMB_DBA` | Toda acción directa de `DBA_ADMIN` y del esquema propietario |
| `POL_COMB_LECTURA_SENSIBLE` | Lectura de vistas con datos personales o cuentas y ejecución de `pkg_seguridad` |
| `POL_COMB_DENEGACIONES` | Intentos rechazados sobre objetos del proyecto |
| `ORA_ACCOUNT_MGMT`, `ORA_CIS_RECOMMENDATIONS`, `ORA_DATABASE_PARAMETER` | Usuarios, roles, privilegios y parámetros |

Retención: 365 días, con purga diaria automática.

## 3. Cobertura del enunciado

| Evento exigido | Fuente | Consulta de ejemplo (en `auditoria.sh`) |
|----------------|--------|------------------------------------------|
| Inicios y cierres de sesión | `POL_COMB_SESIONES` | punto 1 |
| Intentos de autenticación fallidos | Igual, `return_code <> 0`; en la web, bitácora de accesos | punto 2 |
| Inserciones, actualizaciones y eliminaciones | `POL_COMB_DML_CRITICO` y bitácora | punto 3 |
| Cambios sobre tablas críticas | `POL_COMB_ESQUEMA_DDL` y `DML_CRITICO` | puntos 3 y 4 |
| Usuarios y privilegios | `ORA_ACCOUNT_MGMT` | punto 5 |
| Actividad administrativa | `POL_COMB_ADMINISTRACION`, `POL_COMB_DBA` | punto 6 |
| Acceso a información sensible | `POL_COMB_LECTURA_SENSIBLE` | punto 7 |

Prueba reproducible, que genera cada evento y luego lo localiza:

```bash
docker compose exec oracle bash /opt/proyecto/db/pruebas/auditoria.sh
```

Resultado: [../evidencias/auditoria/evidencias.txt](../evidencias/auditoria/evidencias.txt).
La prueba no deja cambios en los datos.

## 4. Cómo responder las cinco preguntas

| Pregunta | `unified_audit_trail` | `v_auditoria_operacion` |
|----------|-----------------------|--------------------------|
| ¿Quién? | `dbusername`, `dbproxy_username` (persona detrás del *proxy*), `client_identifier` (usuario final web), `os_username`, `userhost` | `usuario_bd`, `usuario_app`, `terminal` |
| ¿Cuándo? | `event_timestamp` | `fecha_hora` |
| ¿Sobre qué objeto? | `object_schema`, `object_name` | `tabla_afectada`, `id_registro` |
| ¿Qué operación? | `action_name`, `sql_text`, `return_code` | `operacion`, `valores_anteriores`, `valores_nuevos` |
| ¿Qué más hay? | `unified_audit_policies`, `sessionid`, `authentication_type`, `program_name` | Marca de intento bloqueado |

### Consultas útiles (como `aud_lector`)

```sql
-- Quién tocó una tabla en las últimas 24 horas
SELECT event_timestamp, dbusername, dbproxy_username, client_identifier, action_name, return_code
  FROM unified_audit_trail
 WHERE object_schema = 'COMBUSTIBLE' AND object_name = 'PRECIO_COMBUSTIBLE'
   AND event_timestamp >= SYSTIMESTAMP - INTERVAL '1' DAY
 ORDER BY event_timestamp DESC;

-- Intentos de ingreso fallidos por cuenta y equipo
SELECT dbusername, userhost, COUNT(*) AS intentos, MAX(event_timestamp) AS ultimo
  FROM unified_audit_trail
 WHERE action_name = 'LOGON' AND return_code <> 0
 GROUP BY dbusername, userhost
 ORDER BY intentos DESC;

-- Historia de una carga concreta
SELECT fecha_hora, operacion, usuario_bd, usuario_app, valores_anteriores, valores_nuevos
  FROM combustible.v_auditoria_operacion
 WHERE tabla_afectada = 'transaccion_carga' AND id_registro = '1'
 ORDER BY id_auditoria;
```

La aplicación fija el usuario final como `CLIENT_IDENTIFIER` y en el contexto
`CTX_COMBUSTIBLE`, de modo que una operación hecha con la cuenta de servicio sigue
atribuida a la persona que la pidió. El módulo **Auditoría** de la interfaz
(administrador e inspector) muestra eventos, resumen, políticas, bitácora y
accesos.

## 5. Protección de los registros

| Intento | Resultado | Prueba |
|---------|-----------|--------|
| El DBA borra el rastro unificado | Rechazado | S22 |
| El lector de auditoría intenta depurar | Rechazado | S23 |
| El operador intenta desactivar una política | Rechazado (`ORA-01031`) | S24 |
| El dueño del esquema modifica o borra la bitácora | Rechazado (`ORA-20050`) | S25, S26 |
| El DBA desactiva una política | **Posible**, pero queda registrado | S27, S28 |

La última fila es un riesgo residual declarado (R1 en
[10_seguridad.md](10_seguridad.md#5-riesgos-residuales)): ningún control interno
protege por completo contra un administrador total de la base. La mejora sería
retirar `AUDIT SYSTEM` del DBA y enviar el rastro a un sistema externo.

## 6. Límites

* La auditoría unificada registra la sentencia; el detalle por fila lo aporta la
  bitácora.
* La carga inicial de datos sintéticos no genera bitácora fila por fila.
* `Fine-Grained Auditing` no se utiliza: la lectura sensible se canaliza por
  vistas, que sí se auditan.
