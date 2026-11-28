# 002 · Cuentas de cliente y "Mis datos"

## Contexto

Hasta ahora solo existían cuentas creadas por el administrador. Los clientes deben poder crear su propia
cuenta, iniciar sesión con ella y guardar sus datos personales para reservar más rápido.

## Historias de usuario

- **H1.** Como visitante, quiero crear una cuenta con mi nombre, correo, usuario y clave.
- **H2.** Como cliente, quiero iniciar sesión con la cuenta que creé.
- **H3.** Como cliente, quiero completar y corregir mis datos: documento, celular y fecha de nacimiento.

## Reglas

- **R1.** Una cuenta creada desde la web siempre es de perfil **Cliente web**; nadie puede crearse una
  cuenta de boletería o supervisión.
- **R2.** El usuario (4 a 30 caracteres: minúsculas, números, punto o guion bajo) y el correo no se repiten.
- **R3.** La clave tiene al menos 8 caracteres, con mayúsculas, minúsculas y números, y se guarda solo como hash.
- **R4.** Un cliente solo puede ver y cambiar **sus propios** datos.
- **R5.** El DNI tiene 8 dígitos; el tipo y el número de documento van juntos; el celular solo tiene números.

## Criterios de aceptación

- **CA1.** Al crear la cuenta, la sesión queda abierta y se muestra "Mis datos".
- **CA2.** Un usuario o correo repetido muestra un mensaje claro y no crea la cuenta.
- **CA3.** La cuenta creada inicia sesión desde "Ingresar" con su usuario y clave.
- **CA4.** "Mis datos" no recibe el usuario como parámetro: la base lo toma de la sesión, así no se puede
  editar la cuenta de otro.
- **CA5.** Los datos inválidos se rechazan en la web y también en la base.

## Fuera de alcance

Recuperación de clave por correo y verificación del correo.
