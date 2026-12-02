# 003 · Plan técnico

## Base de datos

- `venta.Salida`: columnas `PrecioPiso1` y `PrecioPiso2` (decimal(8,2), mayores que cero).
  `usp_ProgramarSalida` recibe ambos precios (con valores de prueba por defecto: S/ 90 y S/ 70).
- `venta.Reserva`: columnas `MontoTotal` y `MontoPagado`, estado nuevo `SEPARADA`.
  Para una reserva separada, `VenceUtc` pasa a ser la hora límite del saldo (salida − 2 h); así
  `usp_ExpirarReserva` libera retenciones y separaciones con la misma lógica.
- Tabla nueva `venta.Pago` (tipo TOTAL, ADELANTO o SALDO; monto; canal; usuario; fecha).
- `usp_CrearReserva` calcula `MontoTotal` con los cupos ya bloqueados.
- `usp_ConfirmarReserva @Modalidad = 'TOTAL' | 'ADELANTO'` registra el pago en la misma transacción.
- `usp_PagarSaldo` (solo `rol_boleteria`) cobra el saldo y confirma. Sigue el mismo orden de bloqueo de
  cupos que el resto de operaciones.
- Vistas: precio y estado `SEPARADO` en `v_DisponibilidadSalida`; columna `Separados` en `v_OcupacionSalida`.
- `usp_ConsultarReserva` y `usp_ListarReservas` devuelven montos, saldo y hora límite.
- Trigger: acciones `SEPARAR` y `PAGAR_SALDO`.
- Script de actualización `11_precios_y_pagos.sql` (idempotente) y regenerar `azure/instalar_azure.sql`.

## Lógica

- Modelos: `EstadoAsiento.Separado`, precio en `AsientoMapa`, `PrecioDesde` y `Separados` en
  `SalidaResumen`, montos en `ReservaResumen`, enum `ModalidadPago`.
- `ReservaService.PagarAsync(id, modalidad)` y `CobrarSaldoAsync(id)`, con la política de reintento.
- El monto del adelanto lo calcula la base con el parámetro `PORCENTAJE_ADELANTO` y lo devuelve en el
  listado de reservas; la web nunca envía montos.

## Web

- Salidas: columna "Desde S/".
- Mapa: precio por asiento, total de la selección y estado "Separado".
- Reservas: botones "Pagar total" y "Separar con adelanto" para retenciones; "Cobrar saldo" para
  boletería; columnas Total, Pagado y Saldo.
- Supervisión: columna de asientos separados.
