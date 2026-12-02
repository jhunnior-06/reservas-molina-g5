namespace ReservasMolina.Core.Modelos;

/// <summary>Asiento pedido dentro de una solicitud de reserva.</summary>
public sealed record AsientoSolicitado(short Numero, int PasajeroId);

/// <summary>Solicitud de retención de uno o dos asientos de la misma salida.</summary>
public sealed record SolicitudReserva(int SalidaId, int SolicitanteId, IReadOnlyList<AsientoSolicitado> Asientos);

public sealed record ReservaCreada(long ReservaId, DateTime VenceUtc);

/// <summary>Forma de pagar una retención (el pago es simulado).</summary>
public enum ModalidadPago
{
    /// <summary>Se paga todo y la reserva queda confirmada.</summary>
    Total,

    /// <summary>Se paga un adelanto y la reserva queda separada; el saldo se paga en boletería.</summary>
    Adelanto
}

public sealed record ReservaResumen(
    long ReservaId,
    int SalidaId,
    string Ruta,
    DateTime SaleUtc,
    string Canal,
    string Estado,
    string CreadaPor,
    DateTime CreadaUtc,
    DateTime VenceUtc,
    DateTime? ConfirmadaUtc,
    int SegundosRestantes,
    string Asientos,
    decimal MontoTotal,
    decimal MontoPagado,
    decimal Saldo,
    decimal MontoAdelanto,
    bool AdmiteAdelanto)
{
    public bool EstaRetenida => Estado == "RETENIDA" && SegundosRestantes > 0;

    /// <summary>Separada con adelanto y todavía dentro del plazo para pagar el saldo.</summary>
    public bool EstaSeparada => Estado == "SEPARADA" && VenceUtc > DateTime.UtcNow;
}
