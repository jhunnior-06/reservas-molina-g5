namespace ReservasMolina.Core.Modelos;

public sealed record OcupacionSalida(
    int SalidaId,
    string Ruta,
    DateTime SaleUtc,
    int TotalAsientos,
    int Libres,
    int Retenidos,
    int Separados,
    int Confirmados,
    decimal PorcentajeOcupacion);

public sealed record EventoAuditoria(
    long EventoId,
    long ReservaId,
    int SalidaId,
    string Canal,
    string Actor,
    DateTime FechaUtc,
    string Accion,
    string? EstadoAnterior,
    string EstadoNuevo);

public sealed record FiltroAuditoria(int? SalidaId, DateTime? DesdeUtc, DateTime? HastaUtc);
