# 002 · Tareas

## Base de datos
- [x] T01 Columnas de datos del cliente e índice único de correo en `seg.UsuarioApp`
- [x] T02 `seg.usp_RegistrarCliente` con perfil fijo WEB y mensajes de duplicado
- [x] T03 `seg.usp_ObtenerMisDatos` y `seg.usp_ActualizarMisDatos` con `SESSION_CONTEXT`
- [x] T04 Permisos: `rol_autenticacion` (registro) y `rol_web` (Mis datos)
- [x] T05 Script de actualización `10_registro_clientes.sql` y regenerar `azure/instalar_azure.sql`
- [ ] T06 Ejecutar `10_registro_clientes.sql` en Azure SQL

## Lógica
- [x] T07 `NuevoCliente`, `DatosCliente` e `IClienteRepositorio`
- [x] T08 `AutenticacionService.RegistrarClienteAsync` y `ClienteService`
- [x] T09 Repositorios `CredencialesRepositorio` y `ClienteRepositorio`
- [x] T10 Pruebas unitarias de registro y de "Mis datos"

## Web
- [x] T11 Página `Cuenta/Registrar` y apertura de sesión
- [x] T12 Página `Cuenta/MisDatos` con política Cliente
- [x] T13 Enlaces en Ingresar y en el menú

## Verificación
- [ ] T14 Crear una cuenta en Vercel, cerrar sesión e ingresar de nuevo (CA1–CA3)
- [ ] T15 Probar usuario y correo repetidos (CA2)
