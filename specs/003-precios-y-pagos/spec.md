# 003 · Precio del pasaje y pago con adelanto

## Contexto

El mapa de asientos no mostraba cuánto cuesta el pasaje, y la única forma de asegurar un asiento era
confirmarlo dentro de los 10 minutos de la retención. En la práctica, muchos pasajeros prefieren separar el
asiento con una parte del dinero y pagar el resto en la agencia el día del viaje.

## Historias de usuario

- **H1.** Como pasajero, quiero ver el precio de cada asiento y el total antes de retenerlo.
- **H2.** Como pasajero, quiero pagar el pasaje completo desde la web.
- **H3.** Como pasajero, quiero separar el asiento con un adelanto y pagar el saldo en boletería.
- **H4.** Como personal de boletería, quiero cobrar el saldo de una reserva separada.
- **H5.** Como supervisor, quiero ver cuántos asientos están separados en cada salida.

## Reglas

- **R1.** Cada salida tiene un precio para el piso 1 y otro para el piso 2. El total de la reserva es la
  suma de los precios de sus asientos y se fija al retenerlos.
- **R2.** Una retención vigente se puede pagar de dos formas: **pago total** (queda CONFIRMADA) o
  **adelanto** del 30 % del total (queda SEPARADA).
- **R3.** El saldo de una reserva separada se paga en boletería hasta **2 horas antes** de la salida.
  Si no se paga, la reserva expira, el asiento se libera y el adelanto no se devuelve.
- **R4.** No se puede separar con adelanto si faltan menos de 2 horas para la salida: solo pago total.
- **R5.** Solo boletería cobra saldos. El cliente solo paga sus propias reservas.
- **R6.** El pago es **simulado**: no se piden ni se guardan datos de tarjetas.
- **R7.** El porcentaje de adelanto y las horas límite son parámetros (`cat.Parametro`).
- **R8.** Cada pago queda registrado con su tipo, monto, canal, usuario y fecha.

## Criterios de aceptación

- **CA1.** El mapa muestra el precio de cada asiento y el total de los elegidos.
- **CA2.** "Pagar total" deja la reserva CONFIRMADA con el saldo en cero.
- **CA3.** "Separar con adelanto" deja la reserva SEPARADA, cobra el 30 % y muestra el saldo y la hora límite.
- **CA4.** Boletería cobra el saldo y la reserva pasa a CONFIRMADA.
- **CA5.** Una reserva separada sin pagar se libera al pasar la hora límite.
- **CA6.** Un cliente no puede cobrar un saldo ni pagar la reserva de otro.
- **CA7.** El asiento separado aparece ocupado en el mapa y no se puede retener.

## Fuera de alcance

Pasarela de pago real, devoluciones y comprobantes electrónicos.
