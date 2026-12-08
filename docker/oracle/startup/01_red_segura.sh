# ---------------------------------------------------------------------
#  Ejecutado (con ".") por runUserScripts.sh de la imagen oficial en CADA
#  arranque, con la base ya abierta. Un estado distinto de cero detendría
#  el contenedor, por eso: (1) no se usa "exit" y (2) el script real corre
#  en un proceso aparte y sus fallos solo se informan.
# ---------------------------------------------------------------------
bash /opt/proyecto/bin/configurar_red.sh \
  || echo "[proyecto] ADVERTENCIA: no se pudo aplicar la configuración de red segura (ver mensajes previos)."
