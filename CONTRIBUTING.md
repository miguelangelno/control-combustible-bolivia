# Trabajo colaborativo

Guía para mantener el proyecto en GitHub con contribuciones individuales
verificables (sección 4 del enunciado).

## 1. Publicación inicial (una persona)

```bash
git init -b main
git config core.autocrlf false          # los finales de línea los fija .gitattributes
git add .
git status                              # revisar: NO deben aparecer secrets/ ni .env
bash scripts/verificar_seguridad_host.sh   # H16 y H17 conformes (con la solución en ejecución)
git commit -m "Base del proyecto: base de datos, aplicación, despliegue y documentación"
git remote add origin https://github.com/<organizacion>/<repositorio>.git
git push -u origin main
```

Después, en GitHub:

1. Añadir a cada integrante como colaborador.
2. Proteger `main`: exigir *pull request* con al menos una aprobación y sin
   envíos directos.
3. Activar *Secret scanning* y *Push protection*.

> Cada integrante usa **su propia cuenta** y su propio nombre y correo en Git
> (`git config user.name`, `git config user.email`; se puede usar el correo
> `@users.noreply.github.com` para no publicar el personal). No se comparten
> cuentas ni se hacen commits en nombre de otra persona.

## 2. Estrategia de ramas

| Rama | Uso |
|------|-----|
| `main` | Versión estable, siempre instalable |
| `develop` | Integración del equipo |
| `feature/<tema>` | Funcionalidad o indicador nuevo |
| `fix/<tema>` | Corrección |
| `docs/<tema>` | Documentación |

```bash
git switch develop && git pull
git switch -c feature/indicador-consumo
# ... cambios y commits pequeños ...
git push -u origin feature/indicador-consumo
# abrir pull request hacia develop
```

Para entregar: *pull request* de `develop` a `main` y una etiqueta
(`git tag -a v1.0 -m "Entrega final" && git push --tags`).

## 3. Mensajes de commit

`tipo(área): qué cambia`, en español y en presente. Tipos: `feat`, `fix`, `docs`,
`test`, `refactor`, `chore`. Ejemplo:
`feat(dashboard): agrega ranking de estaciones con variación`.

## 4. Revisión

Antes de pedir revisión:

* La base se reconstruye sin errores (`instalar.sh --reconstruir`).
* Las pruebas pasan (manual técnico, sección 4).
* Si cambió el esquema: se actualizaron comentarios, diccionario y diagramas. El
  modelo de 23 tablas ([DBML](db/modelo/control_combustible_v2.dbml)) es la
  referencia y `05_verificacion_modelo.sql` debe seguir conforme.
* Anotó el cambio en [CHANGELOG.md](CHANGELOG.md).
* No hay contraseñas, claves, volcados ni datos reales.

## 5. Resolución de conflictos

```bash
git switch feature/mi-tema
git fetch origin
git merge origin/develop          # aparecen los conflictos
git status                        # lista los archivos en conflicto
# editar cada archivo: decidir qué queda y borrar las marcas <<<<<<< ======= >>>>>>>
git add <archivo>
git commit                        # conserva el commit de fusión como evidencia
git push
```

* Resuélvalo conversando con quien escribió la otra versión.
* Los documentos generados (diccionario, diagramas, tableros) no se editan a
  mano: se vuelven a generar.
* Pruebe de nuevo antes de enviar.
* No use `git push --force` en `main` ni en `develop`.

## 6. Reparto sugerido

Cada integrante mantiene su sección del dashboard (tres indicadores) y un área
transversal: modelo y datos, PL/SQL, seguridad y auditoría, Docker y nube,
monitoreo y rendimiento, aplicación. **Todos deben dominar el modelo completo**
para la defensa individual.

## 7. Si se publica un secreto por error

1. Cambie de inmediato la contraseña afectada (manual técnico, sección 8).
2. Retire el archivo y reescriba el historial con ayuda de la persona
   responsable del repositorio.
3. Considere comprometido el valor aunque se haya borrado.
