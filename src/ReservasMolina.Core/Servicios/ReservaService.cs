using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Comun;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Servicios;

/// <summary>
/// Casos de uso de la reserva. Valida la solicitud y delega la operación crítica en SQL Server
/// (usp_CrearReserva), que bloquea los asientos en orden fijo y garantiza el "todo o nada".
/// Si SQL Server elige la transacción como víctima de un deadlock, la operación se reintenta.
/// </summary>
public sealed class ReservaService
{
    public const int MaximoAsientos = 2;

    private readonly IReservasRepositorio _reservas;
    private readonly ExpiracionService _expiracion;
    private readonly PoliticaReintento _reintento;

    public ReservaService(IReservasRepositorio reservas, ExpiracionService expiracion, PoliticaReintento reintento)
    {
        _reservas = reservas;
        _expiracion = expiracion;
        _reintento = reintento;
    }

    public async Task<ReservaCreada> CrearAsync(SolicitudReserva solicitud, CancellationToken ct = default)
    {
        Validar(solicitud);
        await _expiracion.ExpirarVencidasAsync(ct);
        return await _reintento.EjecutarAsync(c => _reservas.CrearAsync(solicitud, c), ct);
    }

    /// <summary>Paga una retención (pago simulado). La base calcula los montos; la web nunca los envía.</summary>
    public Task PagarAsync(long reservaId, ModalidadPago modalidad, CancellationToken ct = default) =>
        _reintento.EjecutarAsync(c => _reservas.ConfirmarAsync(reservaId, modalidad, c), ct);

    /// <summary>Cobra el saldo de una reserva separada (solo boletería).</summary>
    public Task<decimal> CobrarSaldoAsync(long reservaId, CancellationToken ct = default) =>
        _reintento.EjecutarAsync(c => _reservas.PagarSaldoAsync(reservaId, c), ct);

    public Task CancelarAsync(long reservaId, CancellationToken ct = default) =>
        _reintento.EjecutarAsync(c => _reservas.CancelarAsync(reservaId, c), ct);

    public Task<IReadOnlyList<ReservaResumen>> ListarAsync(int? salidaId = null, CancellationToken ct = default) =>
        _reservas.ListarAsync(salidaId, ct);

    public Task<Boleto?> ObtenerBoletoAsync(long reservaId, CancellationToken ct = default) =>
        reservaId <= 0 ? Task.FromResult<Boleto?>(null) : _reservas.ObtenerBoletoAsync(reservaId, ct);

    /// <summary>Reglas que se comprueban antes de abrir una conexión.</summary>
    public static void Validar(SolicitudReserva solicitud)
    {
        ArgumentNullException.ThrowIfNull(solicitud);

        if (solicitud.SalidaId <= 0)
            throw new ValidacionException("Debe elegir una salida válida.");
        if (solicitud.Asientos is null || solicitud.Asientos.Count == 0)
            throw new ValidacionException("Seleccione al menos un asiento.");
        if (solicitud.Asientos.Count > MaximoAsientos)
            throw new ValidacionException($"Solo se pueden reservar hasta {MaximoAsientos} asientos por operación.");
        if (solicitud.Asientos.Any(a => a.Numero <= 0))
            throw new ValidacionException("El número de asiento no es válido.");
        if (solicitud.Asientos.Select(a => a.Numero).Distinct().Count() != solicitud.Asientos.Count)
            throw new ValidacionException("No puede elegir dos veces el mismo asiento.");
        if (solicitud.Asientos.Any(a => a.PasajeroId <= 0) || solicitud.SolicitanteId <= 0)
            throw new ValidacionException("Indique el pasajero de cada asiento.");
    }
}
