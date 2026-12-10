# IS-382 – Proyecto final, Grupo 5

Implementación en SQL Server del sistema de reservas de asientos de Transportes Molina Perú (salidas Ayacucho–Lima).
Los nombres de tablas, procedimientos y pruebas coinciden con el informe final.

**Requisitos:** SQL Server 2016 SP1 o posterior (incluida la edición Express) y SQL Server Management Studio (SSMS).

## 1. Instalación (en este orden)

| Script | Qué hace |
|---|---|
| `01_crear_base.sql` | Crea la base `SistemaReservasMolina`, los esquemas `cat`, `venta` y `aud`, las tablas, las restricciones y los índices (incluido el índice único filtrado). **Si la base ya existe, la borra y la vuelve a crear.** |
| `02_programacion_servidor.sql` | Vistas, función `fn_TiempoRestante`, procedimientos almacenados y trigger de auditoría. |
| `03_seguridad.sql` | Roles `rol_boleteria`, `rol_web` y `rol_supervision`, los permisos de cada uno y los usuarios de laboratorio `u_boleteria`, `u_web`, `u_web2` y `u_supervisor`. |
| `04_datos_demo.sql` | Terminales, rutas, buses con su croquis de 40 asientos, pasajeros ficticios, dos salidas (la del bus B-07 queda reservada para el laboratorio de la web) y los usuarios de demostración de la web. |
| `09_usuarios_aplicacion.sql` | Usuarios de SQL Server para la aplicación web (`app_auth`, `app_boleteria`, `app_web`, `app_supervision`, `app_laboratorio` y `app_tareas`), cada uno con un solo rol. **Cambie las contraseñas antes de ejecutarlo.** |

**Azure SQL Database:** use `azure/instalar_azure.sql`, que reúne los scripts 01, 02, 03, 04 y 09 en un solo archivo, sin las instrucciones que Azure no admite. Si modifica alguno de esos scripts, vuelva a generarlo con `python azure/generar_instalar_azure.py`.

En SSMS: abra cada archivo y pulse **F5**, uno tras otro.

## 2. Pruebas (carpeta `pruebas`)

Antes de cada ensayo ejecute `00_preparar_prueba.sql`, que libera los asientos de la salida de prueba.

| Prueba del informe | Archivos | Cómo se ejecuta |
|---|---|---|
| P-02 Expiración | `P02_expiracion.sql` | Una ventana (dura algo más de 1 minuto). |
| P-04 Exclusividad | `P04_exclusividad_sesion_A.sql` y `..._B.sql` | Dos ventanas: inicie A y, antes de 15 s, ejecute B. |
| P-03 Atomicidad | `P03_atomicidad.sql` | Una ventana, justo después de P-04. |
| P-05 Seguridad | `P05_seguridad.sql` | Una ventana. Muestra la tabla de accesos permitidos y denegados. |
| P-06 Aislamiento (escenario 1) | `P06_aislamiento_sesion_A.sql`, `..._B.sql` y `diagnostico_bloqueos.sql` | Tres ventanas. A: paso 1 → B: paso 1 y paso 2 (queda esperando) → diagnóstico, sección 1 → A: `ROLLBACK`. |
| P-07 Deadlock y mitigación (escenario 2) | `P07_deadlock_sesion_A.sql`, `P07_deadlock_sesion_B_orden_inverso.sql`, `P07_deadlock_sesion_B_orden_fijo.sql` | Ensayo 1: A y, antes de 10 s, B en orden inverso → error 1205. Ensayo 2: A y B en orden fijo → sin error. Después, diagnóstico, sección 3, para ver el gráfico. |
| P-08 Restauración | `../05_respaldo_completo.sql`, `../06_respaldo_diferencial.sql`, `../07_ensayo_restauracion.sql` | Haga un respaldo completo, algunos cambios, un diferencial y luego el ensayo. |
| P-09 Auditoría | `P09_auditoria.sql` | Una ventana. |
| P-10 Rendimiento | `../08_mantenimiento_rendimiento.sql` | Active el plan real (Ctrl + M) y compare las lecturas lógicas en la pestaña Mensajes. |

Las capturas de cada resultado se registran con el formato del Anexo B del informe.

## 3. Tareas programadas (carpeta `tareas`)

SQL Server Express no incluye el Agente SQL Server, así que se usa el Programador de tareas de Windows:

- `expirar_retenciones.cmd`: ejecuta `venta.usp_ExpirarReserva` cada minuto.
- `respaldo_completo.cmd`: respaldo completo diario a las 02:00 y borrado de copias con más de 7 días.
- `respaldo_diferencial.cmd`: respaldo diferencial cada 4 horas (04:00, 08:00, 12:00, …).
- `registrar_tareas.cmd`: registra las tres tareas. Ejecútelo **como administrador**.

Antes de usarlas, revise:

1. El nombre de la instancia: los archivos usan `.\SQLEXPRESS`.
2. La carpeta de respaldos: `C:\RespaldosIS382\`, en los scripts 05 y 06 y en `respaldo_completo.cmd`. Debe existir y, de preferencia, estar en otro disco.
3. La cuenta de Windows que ejecuta las tareas: debe tener permiso sobre la base. En el laboratorio basta con la cuenta administradora del equipo.

## 4. Objetos para la aplicación web

- `seg.UsuarioApp`: usuarios de la web con la clave como hash PBKDF2. `seg.ClaveProteccion`: claves que cifran las cookies de sesión.
- `seg.usp_ObtenerCredencial`, `seg.usp_RegistrarAcceso`: inicio de sesión con bloqueo tras 5 intentos fallidos.
- `venta.usp_ListarReservas`, `venta.v_PasajerosActivos`: listado de reservas por usuario y códigos de pasajeros para elegir.
- `lab.*`: procedimientos de la página "Laboratorio de concurrencia" (reiniciar, reservar con espera, leer con un nivel de aislamiento, bloquear en orden).
- Identidad: la web envía el usuario con `sp_set_session_context N'usuario'`. Los procedimientos usan `COALESCE(SESSION_CONTEXT(N'usuario'), USER_NAME())`, así que las pruebas en SSMS siguen funcionando igual.

## 5. Notas

- Todos los cambios de los clientes pasan por los procedimientos. Los perfiles no tienen permisos sobre las tablas.
- Los procedimientos bloquean los asientos con `UPDLOCK` y siempre en orden ascendente; ese orden fijo es lo que evita el deadlock.
- Si ejecuta algún script con `sqlcmd`, use la opción `-I` (QUOTED_IDENTIFIER ON), necesaria por el índice filtrado.
- Para la aplicación con autenticación de Windows, complete y quite los comentarios del bloque final de `03_seguridad.sql`.

## Actualización: cuentas de cliente y "Mis datos"

`10_registro_clientes.sql` agrega la creación de cuentas desde la web y la página **Mis datos**
a una base que ya está instalada (local o Azure). Se puede ejecutar más de una vez. En Azure,
conéctese a la base `SistemaReservasMolina` (no a `master`) y pulse F5. Las instalaciones nuevas
ya lo incluyen en los scripts 01, 02 y 03.

## Actualización: precio del pasaje y pago con adelanto

`11_precios_y_pagos.sql` agrega el precio por piso de cada salida, el total y lo pagado de cada
reserva, el estado **SEPARADA** (asiento asegurado con un adelanto del 30 %), la tabla `venta.Pago` y
el cobro del saldo en boletería (`venta.usp_PagarSaldo`) hasta 2 horas antes de la salida. Los pagos
son simulados. Se puede ejecutar más de una vez; en Azure, conéctese a `SistemaReservasMolina` y pulse
F5. Las instalaciones nuevas ya lo incluyen en los scripts 01 a 04.

## Actualización: datos del pasajero, boleto de viaje y asientos

`12_boletos_y_asientos.sql` agrega a `cat.Pasajero` los apellidos, el tipo y número de documento
(DNI, carné de extranjería o pasaporte, sin repetirse), el teléfono y la fecha de nacimiento (la edad
se calcula). `venta.usp_GestionarPasajero` registra esos datos, genera el código `P-n` si no se indica
y busca por código o por número de documento. También agrega `venta.usp_ObtenerBoleto` (boleto que la
web muestra y permite descargar en PDF) y `venta.usp_ListarAsientosPasajeros` (en qué salida y asiento
está cada pasajero, para Boletería). El cliente web solo ve el boleto de sus propias reservas y sin el
nombre ni el documento de los pasajeros. Se puede ejecutar más de una vez. En Azure, conéctese a
`SistemaReservasMolina` y pulse F5. **Ejecútelo antes de publicar la versión de la aplicación que lo usa.**

## Actualización: edad del pasajero

`13_edad_pasajero.sql` reemplaza la fecha de nacimiento del pasajero por su **edad** (0 a 120 años):
agrega `cat.Pasajero.Edad`, la calcula para los pasajeros que ya tenían fecha de nacimiento, elimina
esa columna y actualiza `venta.usp_GestionarPasajero`. Ejecútelo después del script 12 y antes de
publicar la versión de la aplicación que lo usa.

## Actualización: "Mis datos" y "Crear cuenta" como en Boletería

`14_mis_datos_cliente.sql` hace que el cliente web registre lo mismo que Boletería pide de un pasajero:
apellidos, nombres, tipo y número de documento (DNI, carné de extranjería o pasaporte), teléfono y edad,
además de su correo. Agrega `Apellidos`, `Nombres` y `Edad` a `seg.UsuarioApp`, pasa el nombre completo
anterior a `Nombres`, convierte la fecha de nacimiento en edad y la elimina, y cambia el tipo `PASAPORTE`
por `PAS`. Ejecútelo después del script 13 y antes de publicar la versión de la aplicación que lo usa.

## Actualización: triggers de protección y trazabilidad

`15_triggers.sql` agrega tres triggers al de auditoría de reservas: `aud.tr_EventoReserva_Proteger`
(el historial de auditoría no se modifica ni se borra), `venta.tr_Pago_Proteger` (un pago registrado
no se modifica ni se borra) y `cat.tr_Pasajero_Auditar` (registra en `aud.CambioPasajero` cada cambio
de los datos de un pasajero, con el valor anterior, el nuevo, el actor y la fecha). La prueba
`pruebas/P14_triggers.sql` demuestra los rechazos y el registro, y revierte todo al terminar.
