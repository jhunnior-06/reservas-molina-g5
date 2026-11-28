# 002 · Plan técnico

## Base de datos

- `seg.UsuarioApp`: nuevas columnas `NombreCompleto`, `Correo`, `TipoDocumento`, `NumeroDocumento`,
  `Telefono`, `FechaNacimiento` y `CreadoUtc`; índice único filtrado en `Correo` (R2).
- `seg.usp_RegistrarCliente`: inserta siempre con perfil `WEB` (R1); traduce duplicados a mensajes 50043/50044.
  Permiso solo para `rol_autenticacion`.
- `seg.usp_ObtenerMisDatos` y `seg.usp_ActualizarMisDatos`: toman el usuario de `SESSION_CONTEXT(N'usuario')`
  y filtran `Perfil = 'WEB'` (R4, CA4). Permiso solo para `rol_web`.
- Script de actualización `10_registro_clientes.sql`, ejecutable más de una vez.

## Lógica

- `AutenticacionService.RegistrarClienteAsync`: valida R2 y R3, crea el hash PBKDF2 y llama al repositorio.
- `ClienteService`: normaliza (espacios, mayúsculas) y valida R5 antes de enviar a la base.

## Web

- `Cuenta/Registrar`: formulario de creación; al terminar abre la sesión (CA1).
- `Cuenta/MisDatos`: protegido por la política **Cliente** (solo perfil Web).
- Enlaces "Crear una cuenta" en Ingresar y "Mis datos" en el menú del cliente.
