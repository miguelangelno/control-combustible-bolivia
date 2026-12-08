"""Pruebas funcionales y de control de acceso de la API."""
from __future__ import annotations

from datetime import date, timedelta

import pytest
from fastapi.testclient import TestClient

from app.main import app
from conftest import CSRF, _numero

HOY = date.today()


# ----------------------------------------------------------------------
# Autenticación y sesión
# ----------------------------------------------------------------------
def test_salud(servidor):
    r = servidor.get("/api/salud")
    assert r.status_code == 200 and r.json()["bd"] == "ok"
    assert r.headers["X-Content-Type-Options"] == "nosniff"


def test_sin_sesion(servidor):
    assert TestClient(app).get("/api/estaciones").status_code == 401


def test_login_sin_cabecera_anti_csrf(servidor):
    r = TestClient(app).post("/api/auth/login", json={"username": "admin", "clave": "x"})
    assert r.status_code == 403


def test_usuario_inexistente_y_clave_erronea_responden_igual(fabrica):
    cuenta = fabrica.cuenta("ANALISTA")
    c = TestClient(app, headers=CSRF)
    mala = c.post("/api/auth/login", json={"username": cuenta["username"], "clave": "incorrecta"})
    nadie = c.post("/api/auth/login", json={"username": "no.existe", "clave": "incorrecta"})
    assert mala.status_code == nadie.status_code == 401
    assert mala.json() == nadie.json()


def test_cinco_fallos_bloquean_la_cuenta(fabrica):
    cuenta = fabrica.cuenta("ANALISTA")
    c = TestClient(app, headers=CSRF)
    for _ in range(5):
        c.post("/api/auth/login", json={"username": cuenta["username"], "clave": "incorrecta"})
    r = c.post("/api/auth/login", json={"username": cuenta["username"], "clave": cuenta["clave"]})
    assert r.status_code == 401, "con la cuenta bloqueada ni la contraseña correcta debe entrar"


def test_clave_temporal_obliga_a_cambiarla(fabrica):
    cuenta = fabrica.cuenta("ADMIN")
    c = TestClient(app, headers=CSRF)
    r = c.post("/api/auth/login", json={"username": cuenta["username"], "clave": cuenta["clave"]})
    assert r.status_code == 200 and r.json()["usuario"]["debe_cambiar_clave"] is True
    r = c.get("/api/estaciones")
    assert r.status_code == 403 and r.json()["codigo"] == "CAMBIO_CLAVE_REQUERIDO"
    r = c.post("/api/auth/cambiar-clave", json={"actual": cuenta["clave"], "nueva": "corta-sin-dig"})
    assert r.status_code == 422


def test_cerrar_sesion_revoca_el_token(fabrica):
    c = fabrica.cliente("ANALISTA")
    token = c.cookies.get("sesion_comb")
    assert c.get("/api/auth/yo").status_code == 200
    assert c.post("/api/auth/logout").status_code == 200
    otro = TestClient(app, headers=CSRF, cookies={"sesion_comb": token})
    assert otro.get("/api/auth/yo").status_code == 401


def test_cuenta_desactivada_pierde_la_sesion(fabrica, admin):
    c = fabrica.cliente("ANALISTA")
    assert c.get("/api/auth/yo").status_code == 200
    r = admin.put(f"/api/usuarios/{c.cuenta['id_usuario']}", json={"rol": "ANALISTA", "activo": False})
    assert r.status_code == 200, r.text
    assert c.get("/api/auth/yo").status_code == 401


# ----------------------------------------------------------------------
# Matriz de acceso por rol
# ----------------------------------------------------------------------
@pytest.mark.parametrize("rol,url,esperado", [
    ("admin", "/api/usuarios", 200),
    ("analista", "/api/usuarios", 403),
    ("inspector", "/api/usuarios", 403),
    ("operador", "/api/usuarios", 403),
    ("admin", "/api/personas", 200),
    ("inspector", "/api/personas", 200),
    ("analista", "/api/personas", 403),
    ("operador", "/api/personas", 403),
    ("analista", "/api/vehiculos", 200),
    ("operador", "/api/vehiculos", 403),
    ("operador", "/api/operaciones", 200),
    ("operador", "/api/alertas", 403),
    ("analista", "/api/alertas", 200),
    ("analista", "/api/dashboard", 200),
    ("operador", "/api/dashboard", 403),
    ("admin", "/api/auditoria/bitacora", 200),
    ("inspector", "/api/auditoria/bitacora", 200),
    ("analista", "/api/auditoria/bitacora", 403),
    ("operador", "/api/auditoria/bitacora", 403),
])
def test_matriz_de_roles(request, rol, url, esperado):
    r = request.getfixturevalue(rol).get(url)
    assert r.status_code == esperado, r.text


def test_enmascaramiento_para_el_analista(analista, admin):
    anonimo = analista.get("/api/vehiculos", params={"tamano": 5}).json()["filas"][0]
    completo = admin.get("/api/vehiculos", params={"placa": anonimo["placa"]}).json()["filas"][0]
    assert anonimo["propietario_ci"].startswith("****")
    assert anonimo["propietario"] != completo["propietario"] and len(anonimo["propietario"]) <= 5
    assert not completo["propietario_ci"].startswith("****")


# ----------------------------------------------------------------------
# Cargas de combustible
# ----------------------------------------------------------------------
def test_operador_solo_ve_su_estacion(operador):
    estaciones = operador.get("/api/catalogos").json()["estaciones"]
    assert [e["id_sucursal"] for e in estaciones] == [operador.cuenta["id_sucursal"]]
    r = operador.get("/api/operaciones", params={"id_sucursal": operador.cuenta["id_sucursal"] + 1})
    assert r.status_code == 403


def test_cotizar_y_registrar_carga(operador, inspector, surtidores, vehiculo_de_prueba):
    propio, ajeno = surtidores
    datos = {"id_surtidor": propio, "ci": vehiculo_de_prueba["propietario_ci"],
             "placa": vehiculo_de_prueba["placa"], "litros": 5}
    r = operador.post("/api/operaciones/cotizar", json=datos)
    assert r.status_code == 200, r.text
    cotizado = r.json()
    assert cotizado["litros_subvencionados"] + cotizado["litros_internacionales"] == 5
    r = operador.post("/api/operaciones", json=datos)
    assert r.status_code == 201, r.text
    carga = r.json()
    assert carga["estado"] == "APROBADA"
    detalle = operador.get(f"/api/operaciones/{carga['id_transaccion']}").json()
    assert detalle["monto_total"] == pytest.approx(cotizado["monto_total"])
    assert "historial" not in detalle
    # Otra estación y fecha diferida: prohibidas para el operador
    assert operador.post("/api/operaciones", json={**datos, "id_surtidor": ajeno}).status_code == 403
    r = operador.post("/api/operaciones", json={**datos, "fecha_hora": f"{HOY}T00:00:01"})
    assert r.status_code == 403
    # Anulación: la hace el inspector, no el operador
    url = f"/api/operaciones/{carga['id_transaccion']}/anular"
    motivo = {"motivo": "Anulación ejecutada por las pruebas automáticas"}
    assert operador.post(url, json=motivo).status_code == 403
    assert inspector.post(url, json=motivo).status_code == 200
    detalle = inspector.get(f"/api/operaciones/{carga['id_transaccion']}").json()
    assert detalle["estado"] == "ANULADA" and detalle["historial"]


def test_pedido_mayor_que_el_tanque_se_rechaza_y_alerta(operador, surtidores, vehiculo_de_prueba):
    r = operador.post("/api/operaciones", json={
        "id_surtidor": surtidores[0], "ci": vehiculo_de_prueba["propietario_ci"],
        "placa": vehiculo_de_prueba["placa"], "litros": vehiculo_de_prueba["capacidad_tanque_litros"] * 1.5})
    assert r.status_code == 201, r.text
    assert r.json()["estado"] == "RECHAZADA" and r.json()["alertas"] >= 1


def test_carga_en_bidon(operador, surtidores, vehiculo_de_prueba):
    base = {"id_surtidor": surtidores[0], "ci": vehiculo_de_prueba["propietario_ci"], "litros": 15}
    assert operador.post("/api/operaciones", json=base).status_code == 422
    r = operador.post("/api/operaciones", json={**base, "capacidad_bidon_litros": 20, "cantidad_bidones": 1,
                                                 "uso_declarado": "Generador"})
    assert r.status_code == 201, r.text
    detalle = operador.get(f"/api/operaciones/{r.json()['id_transaccion']}").json()
    assert detalle["tipo_carga"] == "BIDON" and detalle["motivo_precio_internacional"] == "CARGA_EN_BIDON"


# ----------------------------------------------------------------------
# Datos maestros
# ----------------------------------------------------------------------
def test_alta_de_persona_huella_vehiculo_y_cupo(admin):
    persona = {"ci": _numero(8), "nombres": "Alta", "apellidos": "Desde Pruebas", "telefono": "70000000",
               "correo": "alta@example.com"}
    r = admin.post("/api/personas", json=persona)
    assert r.status_code == 201, r.text
    id_persona = r.json()["id_persona"]
    assert admin.post("/api/personas", json=persona).status_code == 409
    assert admin.post(f"/api/personas/{id_persona}/huellas", json={"dedo": "INDICE_DERECHO"}).status_code == 201
    modelo = admin.get("/api/catalogos").json()["modelos"][0]
    r = admin.post("/api/vehiculos", json={"placa": f"{_numero(4)}PRB", "id_modelo": modelo["id_modelo"],
                                           "id_persona": id_persona, "color": "Blanco"})
    assert r.status_code == 201, r.text
    id_vehiculo = r.json()["id_vehiculo"]
    inicio = HOY.replace(day=1)
    r = admin.post("/api/subvenciones", json={"id_vehiculo": id_vehiculo, "id_persona": id_persona,
                                              "periodo_inicio": str(inicio),
                                              "periodo_fin": str(inicio + timedelta(days=27))})
    assert r.status_code == 201, r.text
    ficha = admin.get(f"/api/personas/{id_persona}").json()
    assert len(ficha["lista_huellas"]) == 1 and len(ficha["lista_vehiculos"]) == 1 and ficha["subvenciones"]
    ficha_v = admin.get(f"/api/vehiculos/{id_vehiculo}").json()
    assert ficha_v["subvenciones"] and ficha_v["consumo"]["real_30d"] == 0


def test_entrada_invalida(admin):
    r = admin.post("/api/personas", json={"ci": "abc", "nombres": "X", "apellidos": "Y"})
    assert r.status_code == 422 and r.json()["codigo"] == "VALIDACION"
    assert admin.get("/api/vehiculos/999999999").status_code == 404


# ----------------------------------------------------------------------
# Estaciones y control volumétrico
# ----------------------------------------------------------------------
def test_estaciones_y_movimientos(admin, operador):
    sucursal = operador.cuenta["id_sucursal"]
    assert len(admin.get("/api/estaciones").json()) >= 20
    assert len(operador.get("/api/estaciones").json()) == 1
    detalle = operador.get(f"/api/estaciones/{sucursal}").json()
    tanque = next(t for t in detalle["tanques"] if t["saldo_estimado"] > 100)
    assert detalle["surtidores"]
    r = operador.post("/api/mediciones", json={"id_tanque": tanque["id_tanque"],
                                               "litros_medidos": tanque["saldo_estimado"]})
    assert r.status_code == 201, r.text
    planta = admin.get("/api/catalogos").json()["plantas"][0]
    despacho = {"id_sucursal": sucursal, "id_planta": planta["id_planta"], "litros": 100,
                "tipo_combustible": tanque["tipo_combustible"], "nro_lote": f"LT-{_numero(8)}",
                "placa_cisterna": "1234CST"}
    assert operador.post("/api/despachos", json=despacho).status_code == 201
    assert operador.post("/api/despachos", json={**despacho, "id_sucursal": sucursal + 1}).status_code == 403
    for url in ("/api/despachos", "/api/mediciones"):
        assert operador.get(url).json()["total"] >= 1


def test_reclamo_e_inspeccion(operador, inspector):
    sucursal = operador.cuenta["id_sucursal"]
    r = operador.post("/api/reclamos", json={"id_sucursal": sucursal,
                                             "descripcion": "Combustible con sedimentos (prueba)"})
    assert r.status_code == 201, r.text
    url = f"/api/reclamos/{r.json()['id_reclamo']}/estado"
    assert operador.post(url, json={"estado": "EN_ANALISIS"}).status_code == 403
    assert inspector.post(url, json={"estado": "RESUELTO"}).status_code == 422      # transición no permitida
    assert inspector.post(url, json={"estado": "EN_ANALISIS"}).status_code == 200
    assert inspector.post(url, json={"estado": "RESUELTO"}).status_code == 200
    r = inspector.post("/api/inspecciones", json={"id_sucursal": sucursal, "inspector": "Inspector de prueba",
                                                  "resultado": "CONFORME", "observaciones": "Sin observaciones"})
    assert r.status_code == 201, r.text
    assert inspector.get("/api/inspecciones", params={"id_sucursal": sucursal}).json()["total"] >= 1


# ----------------------------------------------------------------------
# Alertas
# ----------------------------------------------------------------------
def test_seguimiento_de_alerta(inspector, analista):
    r = inspector.get("/api/alertas", params={"estado": "ABIERTA", "desde": str(HOY - timedelta(days=230))})
    assert r.status_code == 200 and r.json()["filas"], r.text
    id_alerta = r.json()["filas"][0]["id_alerta"]
    url = f"/api/alertas/{id_alerta}/estado"
    assert analista.post(url, json={"estado": "EN_REVISION"}).status_code == 403
    assert inspector.post(url, json={"estado": "EN_REVISION"}).status_code == 200
    assert inspector.post(url, json={"estado": "ATENDIDA"}).status_code == 422
    r = inspector.post(url, json={"estado": "ATENDIDA", "resolucion": "Verificada por las pruebas"})
    assert r.status_code == 200, r.text
    alerta = inspector.get(f"/api/alertas/{id_alerta}").json()
    assert alerta["estado"] == "ATENDIDA" and alerta["revisor"] == inspector.cuenta["username"]
    assert alerta["seguimiento"], "el seguimiento debe quedar en la bitácora"
    assert inspector.post(url, json={"estado": "ABIERTA"}).status_code == 422
    assert analista.get("/api/alertas/resumen").status_code == 200
    assert inspector.get("/api/usuarios/revisores").status_code == 200


def test_analisis_a_demanda(inspector):
    r = inspector.post("/api/alertas/analisis", json={"desde": str(HOY - timedelta(days=14)), "hasta": str(HOY)})
    assert r.status_code == 200, r.text


# ----------------------------------------------------------------------
# Reportes y dashboard
# ----------------------------------------------------------------------
def test_reportes(analista, vehiculo_de_prueba):
    r = analista.get("/api/reportes/historial", params={"placa": vehiculo_de_prueba["placa"]})
    assert r.status_code == 200 and r.json()["resumen"], r.text
    r = analista.get("/api/reportes/estadistico")
    assert r.status_code == 200 and r.json()["ventas"] and r.json()["ranking"], r.text
    r = analista.get("/api/reportes/alertas")
    assert r.status_code == 200 and r.json()["por_tipo"], r.text
    assert analista.post("/api/reportes/refrescar").status_code == 200
    assert analista.get("/api/reportes/historial", params={"placa": "0000XXX"}).status_code == 404


SECCIONES = ["consumo", "irregulares", "volumetrico", "operativo", "alertas", "calidad"]


@pytest.mark.parametrize("seccion", SECCIONES)
def test_dashboard(analista, vehiculo_de_prueba, seccion):
    r = analista.get(f"/api/dashboard/{seccion}", params={"desde": str(HOY - timedelta(days=89))})
    assert r.status_code == 200, r.text
    indicadores = r.json()["indicadores"]
    assert len(indicadores) == 3
    categoria = analista.get("/api/catalogos").json()["categorias"][0]["id_categoria"]
    filtrado = analista.get(f"/api/dashboard/{seccion}", params={
        "id_sucursal": 1, "id_categoria": categoria, "placa": vehiculo_de_prueba["placa"]})
    assert filtrado.status_code == 200, filtrado.text


def test_dashboard_declara_18_indicadores(analista):
    secciones = analista.get("/api/dashboard").json()
    assert sorted(s["integrante"] for s in secciones) == [1, 2, 3, 4, 5, 6]
    assert sum(len(s["indicadores"]) for s in secciones) == 18


# ----------------------------------------------------------------------
# Auditoría
# ----------------------------------------------------------------------
@pytest.mark.parametrize("url", ["/api/auditoria/eventos", "/api/auditoria/resumen",
                                 "/api/auditoria/politicas", "/api/auditoria/bitacora",
                                 "/api/auditoria/accesos"])
def test_auditoria(inspector, url):
    r = inspector.get(url)
    assert r.status_code == 200, r.text
    assert r.json()


def test_los_accesos_fallidos_quedan_registrados(fabrica, admin):
    cuenta = fabrica.cuenta("ANALISTA")
    TestClient(app, headers=CSRF).post("/api/auth/login",
                                       json={"username": cuenta["username"], "clave": "incorrecta"})
    r = admin.get("/api/auditoria/accesos", params={"usuario": cuenta["username"]})
    assert [f["resultado"] for f in r.json()["filas"]] == ["FALLO_CLAVE"]


# ----------------------------------------------------------------------
# Administración y parámetros
# ----------------------------------------------------------------------
def test_restablecer_y_desbloquear(fabrica, admin):
    cuenta = fabrica.cuenta("ANALISTA")
    r = admin.post(f"/api/usuarios/{cuenta['id_usuario']}/restablecer-clave")
    assert r.status_code == 200 and r.json()["clave_temporal"] != cuenta["clave"]
    assert admin.post(f"/api/usuarios/{cuenta['id_usuario']}/desbloquear").status_code == 200
    propia = admin.cuenta["id_usuario"]
    r = admin.put(f"/api/usuarios/{propia}", json={"rol": "ANALISTA", "activo": True})
    assert r.status_code == 422, "un administrador no puede quitarse su propio rol"


def test_parametros(admin, analista):
    for url in ("/api/catalogos/precios", "/api/catalogos/reglas", "/api/usuarios/roles"):
        assert admin.get(url).json()
    regla = {"codigo": "MAX_LITROS_BIDON_SEMANA", "valor": 125, "descripcion": "Versión creada por las pruebas"}
    assert analista.post("/api/configuracion/reglas", json=regla).status_code == 403
    assert admin.post("/api/configuracion/reglas", json=regla).status_code == 201
