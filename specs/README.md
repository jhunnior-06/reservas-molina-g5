# Especificaciones (Spec-Driven Development)

El proyecto se trabaja con **Spec-Driven Development (SDD)**: primero se define qué se va a construir y
por qué, después cómo, luego se divide en tareas y recién al final se programa. La especificación es la
fuente de verdad; el código se revisa contra ella.

| Carpeta | Funcionalidad | Estado |
|---|---|---|
| `001-reservas-asientos` | Reserva de asientos con control de concurrencia, perfiles y laboratorio | Implementada |
| `002-cuentas-de-cliente` | Crear cuenta, iniciar sesión con ella y completar "Mis datos" | Implementada |
| `003-precios-y-pagos` | Precio del pasaje, pago total o separación con adelanto y cobro del saldo | Implementada |

Cada carpeta tiene tres archivos:

1. **spec.md**: historias de usuario, reglas y criterios de aceptación (qué y por qué).
2. **plan.md**: decisiones técnicas por capa: base de datos, lógica y web (cómo).
3. **tasks.md**: tareas pequeñas y ordenadas, marcadas al completarse.

Para una funcionalidad nueva: copie la estructura en `specs/00N-nombre/`, escriba y revise `spec.md` con el
grupo antes de pasar al plan, y no programe tareas que no estén en `tasks.md`.
