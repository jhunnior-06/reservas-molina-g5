using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Servicios;

/// <summary>
/// Laboratorio de concurrencia (especialización del Grupo 5). Cada escenario abre dos
/// conexiones independientes contra SQL Server y las ejecuta al mismo tiempo, igual que
/// boletería y el canal web compitiendo por el mismo asiento. Trabaja sobre la salida
/// reservada para el laboratorio y no reintenta los deadlocks: el objetivo es mostrarlos.
/// </summary>
public sealed class LaboratorioService
{
    public const short AsientoA = 12;
    public const short AsientoB = 13;

    private static readonly TimeSpan Desfase = TimeSpan.FromMilliseconds(500);

    private readonly ILaboratorioRepositorio _lab;

    public LaboratorioService(ILaboratorioRepositorio lab) => _lab = lab;

    public Task ReiniciarAsync(CancellationToken ct = default) => _lab.ReiniciarAsync(ct);

    /// <summary>Escenario 1: dos sesiones piden el mismo asiento; solo una puede obtenerlo.</summary>
    public async Task<ResultadoEscenario> MismoAsientoAsync(CancellationToken ct = default)
    {
        await _lab.ReiniciarAsync(ct);

        var a = _lab.ReservarConEsperaAsync("A (boletería)", AsientoA, esperaMs: 3000, confirmar: true, ct);
        await Task.Delay(Desfase, ct);
        var b = _lab.ReservarConEsperaAsync("B (web)", AsientoA, esperaMs: 0, confirmar: true, ct);
        var sesiones = await Task.WhenAll(a, b);

        var ganadoras = sesiones.Count(s => s.ReservaId is not null && s.Error is null);
        var conclusion = ganadoras == 1
            ? $"Solo una sesión obtuvo el asiento {AsientoA}. La sesión B esperó {sesiones[1].DuracionMs} ms por el bloqueo " +
              "UPDLOCK de A; cuando A confirmó, B volvió a validar, encontró el asiento ocupado y recibió el conflicto " +
              "controlado 50001. No hubo doble asignación."
            : $"Resultado inesperado: {ganadoras} sesiones registraron el asiento. Revise los scripts de la base.";

        return new ResultadoEscenario(
            "Escenario 1 – Dos personas piden el mismo asiento",
            $"A reserva el asiento {AsientoA} con usp_CrearReserva y mantiene su transacción abierta 3 s. " +
            $"Medio segundo después, B pide el mismo asiento.",
            sesiones,
            conclusion);
    }

    /// <summary>Escenario 2: lectura sucia con READ UNCOMMITTED frente a la espera de READ COMMITTED.</summary>
    public async Task<ResultadoEscenario> AislamientoAsync(CancellationToken ct = default)
    {
        await _lab.ReiniciarAsync(ct);

        var a = _lab.ReservarConEsperaAsync("A (venta sin confirmar)", AsientoB, esperaMs: 4000, confirmar: false, ct);
        await Task.Delay(Desfase, ct);
        var bRu = await _lab.LeerAsientoAsync("B1 (lectura)", AsientoB, "READ UNCOMMITTED", ct);
        var bRc = await _lab.LeerAsientoAsync("B2 (lectura)", AsientoB, "READ COMMITTED", ct);
        var resA = await a;

        var sucia = bRu.ReservaId is not null;
        var conclusion =
            (sucia
                ? $"Con READ UNCOMMITTED, B vio el asiento {AsientoB} como retenido (reserva {bRu.ReservaId}), aunque A nunca confirmó: es una lectura sucia. "
                : $"Con READ UNCOMMITTED, B no llegó a ver la retención provisional (A pudo haber terminado antes). ") +
            $"Con READ COMMITTED basado en bloqueos, B esperó {bRc.DuracionMs} ms hasta que A hizo ROLLBACK y entonces leyó el estado real: " +
            $"{bRc.Resultado.ToLowerInvariant()}.";

        return new ResultadoEscenario(
            "Escenario 2 – Niveles de aislamiento: lectura sucia y bloqueo",
            $"A retiene el asiento {AsientoB} dentro de una transacción que dura 4 s y termina con ROLLBACK. " +
            "Mientras tanto, B lee el asiento primero con READ UNCOMMITTED y luego con READ COMMITTED (READCOMMITTEDLOCK).",
            [resA, bRu, bRc],
            conclusion);
    }

    /// <summary>
    /// Escenario 3: deadlock con orden inverso (A: 12→13, B: 13→12) o mitigación con orden fijo (ambas 12→13).
    /// </summary>
    public async Task<ResultadoEscenario> DeadlockAsync(bool ordenFijo, CancellationToken ct = default)
    {
        var a = _lab.BloquearEnOrdenAsync("A", AsientoA, AsientoB, esperaMs: 3000, prioridadBaja: false, ct);
        await Task.Delay(Desfase, ct);
        var b = ordenFijo
            ? _lab.BloquearEnOrdenAsync("B", AsientoA, AsientoB, esperaMs: 1000, prioridadBaja: true, ct)
            : _lab.BloquearEnOrdenAsync("B", AsientoB, AsientoA, esperaMs: 3000, prioridadBaja: true, ct);
        var sesiones = await Task.WhenAll(a, b);

        var victima = sesiones.FirstOrDefault(s => s.Error == 1205);
        string conclusion;
        if (ordenFijo)
        {
            conclusion = victima is null
                ? $"Con el mismo orden de bloqueo (12 → 13) no hubo deadlock. B esperó a que A liberara el asiento {AsientoA} " +
                  $"(espera lineal) y terminó en {sesiones[1].DuracionMs} ms sin error 1205."
                : "Se produjo un deadlock inesperado con orden fijo; revise el escenario.";
        }
        else
        {
            conclusion = victima is not null
                ? $"Cada sesión retenía un asiento y esperaba el otro: espera circular. SQL Server detectó el ciclo, eligió a la " +
                  $"sesión {victima.Sesion} como víctima (SET DEADLOCK_PRIORITY LOW), revirtió su transacción y devolvió el error 1205. " +
                  "La otra sesión continuó. En la aplicación real, la operación víctima se reintenta automáticamente."
                : "No se produjo el deadlock (las sesiones no coincidieron en el tiempo). Vuelva a ejecutar el escenario.";
        }

        return new ResultadoEscenario(
            ordenFijo ? "Escenario 3b – Mitigación: orden fijo de bloqueos" : "Escenario 3a – Deadlock: orden inverso de bloqueos",
            ordenFijo
                ? "A y B bloquean primero el asiento 12 y después el 13 (UPDLOCK). Ninguna modifica datos: terminan con ROLLBACK."
                : "A bloquea el asiento 12 y luego pide el 13; B bloquea el 13 y luego pide el 12 (UPDLOCK). Ninguna modifica datos.",
            sesiones,
            conclusion);
    }
}
