# Manual técnico

Este manual explica cómo instalar, configurar, ejecutar y desplegar el sistema.

## 1. Requisitos

| Herramienta | Versión | Uso |
|---|---|---|
| SQL Server Express | 2019 o posterior (mínimo 2016 SP1) | Base de datos local y pruebas del laboratorio |
| SQL Server Management Studio (SSMS) | 20 o posterior | Ejecutar los scripts y las pruebas |
| .NET SDK | 10.0 | Compilar y ejecutar la aplicación |
| Git | cualquiera | Control de versiones |
| Docker Desktop | opcional | Probar la imagen antes de desplegarla |
| Cuentas | GitHub, Vercel y Azure (Azure for Students) | Despliegue en la nube |

## 2. Base de datos local

1. En SSMS, conéctese a `.\SQLEXPRESS` con su usuario de Windows.
2. Ejecute en orden (F5): `database/01_crear_base.sql`, `02_programacion_servidor.sql`, `03_seguridad.sql` y `04_datos_demo.sql`.
3. Habilite la autenticación mixta: clic derecho sobre el servidor → **Propiedades → Seguridad → "Modo de autenticación de SQL Server y Windows"** → reinicie el servicio de SQL Server.
4. Abra `database/09_usuarios_aplicacion.sql`, **cambie las seis contraseñas** y ejecútelo.

Las pruebas en SSMS (P-02 a P-10) están en `database/pruebas` y se explican en `database/LEEME.md`.

## 3. Ejecutar la aplicación en local

Las cadenas de conexión se guardan con *user-secrets*, así que no quedan en el repositorio:

```powershell
cd src/ReservasMolina.Web
$base = "Server=localhost\SQLEXPRESS;Database=SistemaReservasMolina;Encrypt=True;TrustServerCertificate=True"
dotnet user-secrets set "ConnectionStrings:Autenticacion" "$base;User Id=app_auth;Password=SU_CLAVE"
dotnet user-secrets set "ConnectionStrings:Boleteria"     "$base;User Id=app_boleteria;Password=SU_CLAVE"
dotnet user-secrets set "ConnectionStrings:Web"           "$base;User Id=app_web;Password=SU_CLAVE"
dotnet user-secrets set "ConnectionStrings:Supervision"   "$base;User Id=app_supervision;Password=SU_CLAVE"
dotnet user-secrets set "ConnectionStrings:Laboratorio"   "$base;User Id=app_laboratorio;Password=SU_CLAVE"
dotnet user-secrets set "ConnectionStrings:Tareas"        "$base;User Id=app_tareas;Password=SU_CLAVE"
cd ../..
dotnet build
dotnet test
dotnet run --project src/ReservasMolina.Web
```

Abra `http://localhost:5080`. Los usuarios de demostración son `boleteria1`, `cliente1`, `cliente2` y `supervisor1`, todos con la clave `Molina#2026`.

> `TrustServerCertificate=True` solo se usa en local, porque SQL Server Express usa un certificado autofirmado. En Azure debe quedar en `False`.

**Cambiar la clave de un usuario de la web:**

```powershell
dotnet run --project src/ReservasMolina.Web -- hash "NuevaClave#2026"
```

Copie el resultado y ejecute en SSMS:
`UPDATE seg.UsuarioApp SET ClaveHash = '<hash>' WHERE Usuario = N'cliente1';`

## 4. Base de datos en Azure SQL

1. En el portal de Azure, cree un **SQL Database** llamado `SistemaReservasMolina`. Si está disponible, use la oferta gratuita (*free offer*). Cree un servidor nuevo con autenticación SQL.

   Notas de la suscripción Azure for Students usada en el proyecto:
   - Solo admite ciertas regiones (directiva *Allowed resource deployment regions*); se consultan en **Directiva → Tareas**. Una región fuera de la lista da el error `RequestDisallowedByAzure`.
   - En las regiones permitidas sin cupo para servidores nuevos, el portal lo avisa al elegir la ubicación.
   - La oferta gratuita no está disponible en **Chile Central** (`ProvisioningDisabled`). Allí se usó el nivel **Básico (5 DTU, 1 GB)**, unos USD 6.86 al mes que se descuentan del crédito de estudiante, sin tarjeta.
   - Servidor del proyecto: `molina-g5-briam.database.windows.net` (Chile Central).
2. En el servidor, vaya a **Redes**: agregue su IP para conectarse con SSMS. Para que Vercel pueda conectarse, agregue la regla `0.0.0.0 – 255.255.255.255`; es un riesgo documentado en `docs/arquitectura.md`, así que retírela después de la defensa.
3. En SSMS, conéctese a `<servidor>.database.windows.net` **seleccionando la base** `SistemaReservasMolina` (Opciones → Conectar a la base de datos).
4. Abra `database/azure/instalar_azure.sql`, cambie las contraseñas de la sección 09 y ejecútelo completo.

Cadena de conexión para Azure (una por usuario):

```
Server=tcp:<servidor>.database.windows.net,1433;Database=SistemaReservasMolina;User ID=app_web;Password=<clave>;Encrypt=True;TrustServerCertificate=False;Connection Timeout=30;
```

## 5. Despliegue en Vercel

1. Suba el repositorio a GitHub (`jhunnior-06/reservas-molina-g5`).
El plan gratuito **Hobby** sirve: el *Container Runtime* de Vercel (en beta) está disponible en todos los planes. Hobby es para uso personal y no comercial, lo que corresponde a un proyecto académico.

1. Suba el repositorio a GitHub (`jhunnior-06/reservas-molina-g5`).
2. En Vercel: **Add New… → Project → Import** el repositorio. Vercel no reconoce otro framework, así que elige el *preset* **Container** y construye el `Dockerfile` de la raíz. Si muestra otro preset, cámbielo a **Container** en *Framework Preset*.
3. En **Settings → Environment Variables**, cree estas variables:
   - `PORT` = `8080`. **Es obligatoria**: Vercel envía el tráfico al puerto 80 si no se indica otro, y la imagen corre con un usuario sin privilegios que no puede abrir el 80.
   - Las seis cadenas de Azure: `ConnectionStrings__Autenticacion`, `ConnectionStrings__Boleteria`, `ConnectionStrings__Web`, `ConnectionStrings__Supervision`, `ConnectionStrings__Laboratorio` y `ConnectionStrings__Tareas`.
4. Pulse **Deploy**. Para comprobarlo, abra `https://<proyecto>.vercel.app/health`: debe responder `Healthy`.

Notas del plan gratuito: sin tráfico durante 5 minutos, la instancia se apaga y la siguiente visita tarda unos segundos más en responder (arranque en frío). Antes de la defensa, abra `/health` una vez para "despertarla".

Si Vercel falla, el mismo `Dockerfile` funciona en **Azure App Service** (Web App para contenedores), con las mismas variables de entorno.

**Probar la imagen en local antes de desplegar (opcional):**

```powershell
docker build -t reservas-molina .
docker run -p 8080:8080 -e PORT=8080 -e ConnectionStrings__Web="..." (las seis variables) reservas-molina
```

## 6. Solución de problemas

| Síntoma | Causa probable | Solución |
|---|---|---|
| "Falta configurar la cadena de conexión…" | No se definió una de las seis cadenas | Revise *user-secrets* o las variables de Vercel |
| `Login failed for user 'app_web'` | Contraseña distinta o autenticación mixta deshabilitada | Vuelva a ejecutar el script 09 y revise el paso 2.3 |
| Error de certificado en local | Express usa un certificado autofirmado | Agregue `TrustServerCertificate=True` (solo en local) |
| Error 1934 (QUOTED_IDENTIFIER) | Script ejecutado con `sqlcmd` sin `-I` | Use SSMS o `sqlcmd -I` |
| El escenario de deadlock no produce el error 1205 | Las sesiones no coincidieron en el tiempo | Vuelva a ejecutarlo |
| Las sesiones se cierran solas en Vercel | Falta la conexión `Autenticacion` (claves de cookies) | Configure `ConnectionStrings__Autenticacion` |
