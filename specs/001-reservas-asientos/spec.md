# 001 · Reserva de asientos con control de concurrencia

## Contexto

Transportes Molina (Huamanga) vende pasajes Ayacucho–Lima por boletería y por internet. Ambos canales
usan el mismo inventario de asientos. Si dos personas piden el mismo asiento al mismo tiempo, solo una
debe obtenerlo.

## Historias de usuario

- **H1.** Como cliente web, quiero ver las salidas y el mapa de asientos para elegir dónde viajar.
- **H2.** Como cliente web o boletero, quiero retener 1 o 2 asientos para tener tiempo de confirmar.
- **H3.** Como cliente web o boletero, quiero confirmar o cancelar una reserva.
- **H4.** Como cliente web, quiero ver y gestionar **solo mis** reservas.
- **H5.** Como boletero, quiero administrar los pasajeros (crear, editar, desactivar).
- **H6.** Como supervisor, quiero ver la ocupación por salida y la auditoría, y exportarla a CSV.
- **H7.** Como supervisor, quiero demostrar en vivo problemas de concurrencia (mismo asiento, lecturas
  sucias, deadlock) y cómo se evitan.

## Reglas de negocio

- **R1.** Un asiento de una salida nunca puede estar asignado a dos reservas activas.
- **R2.** Máximo 2 asientos por reserva.
- **R3.** Una retención vence a los 10 minutos si no se confirma; el asiento vuelve a quedar libre.
- **R4.** Cada perfil se conecta a la base con su propio usuario y solo tiene los permisos que necesita.
- **R5.** Toda creación, confirmación, cancelación o vencimiento queda auditada con el usuario real.

## Criterios de aceptación

- **CA1.** Dos solicitudes simultáneas del mismo asiento: una se confirma y la otra recibe "asiento no
  disponible" (prueba P-04 y escenario 1 del laboratorio).
- **CA2.** Un cliente web no puede ver ni cancelar reservas de otro (prueba P-07).
- **CA3.** Un deadlock se resuelve con reintento automático (hasta 3 intentos) y el orden fijo de bloqueo
  lo evita (escenarios 3a y 3b).
- **CA4.** Una retención vencida libera sus asientos al consultar el mapa.
- **CA5.** La auditoría registra quién hizo cada operación y se exporta a CSV sin inyección de fórmulas.

## Fuera de alcance

Pagos en línea, emisión de boletos electrónicos y facturación.
