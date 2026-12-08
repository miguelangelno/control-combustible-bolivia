# =====================================================================
#  Imagen de base de datos del proyecto
#  Deriva de la imagen OFICIAL Oracle AI Database 26ai Free, fijada por
#  digest para que la reconstrucción sea reproducible (CIS Docker 4.x).
#  Agrega únicamente:
#    * /opt/oracle/backup  -> punto de montaje del volumen de respaldos,
#                             con dueño oracle (un volumen nuevo hereda
#                             estos permisos al montarse por primera vez);
#    * scripts de arranque  -> endurecimiento de red (sqlnet.ora);
#    * scripts operativos   -> respaldo y restauración.
#  No contiene contraseñas: se reciben como secretos de Docker en
#  /run/secrets al ejecutar el contenedor.
# =====================================================================
ARG ORACLE_IMAGE=container-registry.oracle.com/database/free@sha256:f5a1791bf5628fd1a97e07584ff5ac5537da5021c23e70f5083f48c8fcd6476e
FROM ${ORACLE_IMAGE}

LABEL org.opencontainers.image.title="tbd-combustible-oracle" \
      org.opencontainers.image.description="Oracle AI Database 26ai Free - Sistema de control de abastecimiento de combustibles (UMSS TBD)"

USER root
RUN mkdir -p /opt/oracle/backup/datapump /opt/oracle/backup/rman /opt/oracle/backup/logs /opt/proyecto/bin \
 && chown -R oracle:oinstall /opt/oracle/backup /opt/proyecto \
 && chmod -R 750 /opt/oracle/backup

COPY --chown=oracle:oinstall startup/ /opt/oracle/scripts/startup/
COPY --chown=oracle:oinstall bin/     /opt/proyecto/bin/
RUN chmod 750 /opt/proyecto/bin/*.sh && chmod 640 /opt/oracle/scripts/startup/*

USER oracle
