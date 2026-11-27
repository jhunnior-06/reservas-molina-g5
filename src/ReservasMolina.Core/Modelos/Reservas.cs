namespace ReservasMolina.Core.Modelos;

/// <summary>Asiento pedido dentro de una solicitud de reserva.</summary>
public sealed record AsientoSolicitado(short Numero, int PasajeroId);

/// <summary>Solicitud de retención de uno o dos asientos de la misma salida.</summary>
public sealed record SolicitudReserva(int SalidaId, int SolicitanteId, IReadOnlyList<AsientoSolicitado> Asientos);

public sealed record ReservaCreada(long ReservaId, DateTime VenceUtc);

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
    string Asientos)
{
    public bool EstaRetenida => Estado == "RETENIDA" && SegundosRestantes > 0;
}
