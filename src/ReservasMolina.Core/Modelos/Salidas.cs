namespace ReservasMolina.Core.Modelos;

public enum EstadoAsiento
{
    Libre,
    Retenido,
    Confirmado
}

/// <summary>Resumen de una salida programada con su ocupación.</summary>
public sealed record SalidaResumen(
    int SalidaId,
    string Ruta,
    DateTime SaleUtc,
    string EstadoSalida,
    int TotalAsientos,
    int Libres,
    int Retenidos,
    int Confirmados);

/// <summary>Un asiento del mapa de una salida.</summary>
public sealed record AsientoMapa(
    short Numero,
    byte Piso,
    string Tipo,
    EstadoAsiento Estado,
    DateTime? VenceUtc);

public sealed record MapaSalida(SalidaResumen Salida, IReadOnlyList<AsientoMapa> Asientos);
