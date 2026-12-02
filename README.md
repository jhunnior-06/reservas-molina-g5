# reservas-molina-g5

Sistema de reservas de asientos con control de concurrencia en SQL Server. Proyecto final del curso **IS-382 Gestión de Entornos de Bases de Datos** (UNSCH, 2026-II), Grupo 5.

**Caso:** salidas Ayacucho–Lima de Transportes Molina Perú (Huamanga). Boletería y la venta por internet comparten el mismo inventario de asientos, y el sistema debe impedir que un asiento se asigne dos veces aunque ambos canales lo pidan al mismo tiempo.

**Especialización del grupo:** concurrencia, aislamiento, bloqueos y deadlocks. Se demuestra en vivo desde la propia aplicación, en la página **Laboratorio de concurrencia**.

## Funcionalidades

| Perfil | Qué puede hacer |
|---|---|
| Boletería | Ver salidas y el mapa de asientos con sus precios, retener 1 o 2 asientos, cobrar el total o el **saldo** de una reserva separada, cancelar, ver todas las reservas y administrar los pasajeros (CRUD) |
| Cliente web | **Crear su cuenta**, completar **Mis datos** (documento, celular, fecha de nacimiento), ver salidas y el mapa con precios, retener, **pagar el total o separar con un adelanto del 30 %** y cancelar **solo sus** reservas |
| Supervisión | Ver el reporte de ocupación, la auditoría (exportable a CSV) y el laboratorio de concurrencia |

**Pagos:** son simulados (no se piden datos de tarjeta). Un asiento separado con adelanto debe pagar el saldo en boletería hasta 2 horas antes de la salida; si no, se libera.

**Laboratorio de concurrencia:** dos conexiones simultáneas a SQL Server que reproducen tres escenarios: el mismo asiento pedido por dos personas, READ UNCOMMITTED frente a READ COMMITTED, y un deadlock con orden inverso frente a su mitigación con orden fijo.

## Tecnologías

- **Base de datos:** SQL Server (Express en local y Azure SQL Database en la nube), con vistas, procedimientos almacenados, función, trigger, roles e índice único filtrado.
- **Aplicación:** .NET 10, ASP.NET Core Razor Pages, ADO.NET (`Microsoft.Data.SqlClient`) y Bootstrap 5.
- **Pruebas:** xUnit para la capa de negocio y scripts T-SQL para la base de datos.
- **Despliegue:** Docker en Vercel, con la base en Azure SQL.

## Estructura del repositorio

```
reservas-molina-g5/
├── src/
│   ├── ReservasMolina.Web/    Capa de presentación: Razor Pages, login, políticas por perfil
│   ├── ReservasMolina.Core/   Capa de negocio: modelos, reglas, servicios, reintento ante el error 1205
│   └── ReservasMolina.Data/   Capa de acceso a datos: ADO.NET, conexión por perfil, SESSION_CONTEXT
├── tests/
│   └── ReservasMolina.Tests/  Pruebas unitarias (xUnit)
├── database/                  Scripts SQL 01–10, pruebas P-02…P-10, tareas programadas, instalación en Azure
├── specs/                     Especificaciones (Spec-Driven Development): spec, plan y tareas por funcionalidad
├── docs/
│   ├── arquitectura.md        Diagramas de arquitectura, despliegue y secuencia; seguridad y justificación
│   └── manual-tecnico.md      Instalación, configuración, despliegue y solución de problemas
├── Dockerfile
└── ReservasMolina.sln
```

## Inicio rápido (local)

1. Cree la base en SQL Server Express con los scripts `database/01`, `02`, `03`, `04` y `09` (o ejecute `10` sobre una base ya instalada) (vea `database/LEEME.md`).
2. Configure las seis cadenas de conexión con `dotnet user-secrets` (vea `docs/manual-tecnico.md`, sección 3).
3. Ejecute:

```bash
dotnet build
dotnet test
dotnet run --project src/ReservasMolina.Web
```

4. Abra `http://localhost:5080` e ingrese con `boleteria1`, `cliente1`, `cliente2` o `supervisor1`. En una instalación local, la contraseña de demostración está en `database/04_datos_demo.sql`. En la versión publicada esas cuentas tienen otras contraseñas, que el grupo comparte solo entre sus integrantes.

## Forma de trabajo: Spec-Driven Development

Cada funcionalidad se define antes de programarla, en `specs/<funcionalidad>/`:

1. `spec.md`: qué se construye y por qué (historias de usuario y criterios de aceptación).
2. `plan.md`: cómo se construye (decisiones técnicas en la base, la lógica y la web).
3. `tasks.md`: lista ordenada de tareas; el código se escribe siguiendo esa lista.

## Despliegue

Siga `docs/manual-tecnico.md`: la sección 4 cubre Azure SQL y la sección 5, Vercel. La aplicación lee las cadenas de conexión de variables de entorno (`ConnectionStrings__Web`, etc.) y nunca se guardan en el repositorio.

## Buenas prácticas aplicadas

- Arquitectura en capas con dependencias en un solo sentido: Web → Core ← Data.
- La lógica crítica vive en SQL Server: el asiento único (índice único filtrado), los bloqueos en orden fijo y la transacción "todo o nada".
- Mínimo privilegio: un usuario de SQL por perfil, con permisos solo sobre vistas y procedimientos.
- Claves con PBKDF2-SHA512, bloqueo de la cuenta por intentos fallidos y cookies `HttpOnly`.
- Formularios protegidos contra falsificación (antiforgery) y comandos parametrizados.
- Secretos fuera del código; endpoint `/health`; imagen Docker multietapa que se ejecuta sin privilegios de root.
- Pruebas automatizadas de la capa de negocio.

---
Proyecto académico. Los pasajeros y usuarios son ficticios; los datos de la empresa provienen de su información pública.

## Créditos de imágenes

- Pampa de la Quinua (Ayacucho), foto de Rodrigo Alomía Díaz, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.es), vía [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Pampa_de_la_Quinua.jpg).
