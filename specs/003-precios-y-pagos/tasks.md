# 003 · Tareas

## Base de datos
- [x] T01 Precios en `venta.Salida` y parámetro en `usp_ProgramarSalida`
- [x] T02 Montos y estado SEPARADA en `venta.Reserva`; tabla `venta.Pago`
- [x] T03 Total en `usp_CrearReserva`; modalidad en `usp_ConfirmarReserva`; `usp_PagarSaldo`
- [x] T04 Expiración de separaciones vencidas; vistas, listados y trigger
- [x] T05 Permisos y parámetros `PORCENTAJE_ADELANTO` y `HORAS_LIMITE_SALDO`
- [x] T06 Script `11_precios_y_pagos.sql` y regenerar `azure/instalar_azure.sql`
- [x] T07 Ejecutar `11_precios_y_pagos.sql` en Azure SQL

## Lógica
- [x] T08 Modelos, repositorios y `ReservaService` (pagar y cobrar saldo)
- [x] T09 Pruebas unitarias del servicio y del formato de montos

## Web
- [x] T10 Precio en Salidas y en el mapa, con total de la selección
- [x] T11 Pagar total, separar con adelanto y cobrar saldo en Reservas
- [x] T12 Asientos separados en Supervisión

## Verificación
- [ ] T13 Pagar total y separar con adelanto desde una cuenta de cliente (CA2, CA3)
- [ ] T14 Cobrar el saldo desde boletería (CA4) y comprobar que el cliente no puede (CA6)
