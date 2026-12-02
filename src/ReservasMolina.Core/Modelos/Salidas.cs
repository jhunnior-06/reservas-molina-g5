namespace ReservasMolina.Core.Modelos;

public enum EstadoAsiento
{
    Libre,
    Retenido,
    Separado,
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
    int Separados,
    int Confirmados,
    decimal PrecioDesde);

/// <summary>Un asiento del mapa de una salida.</summary>
public sealed record AsientoMapa(
    short Numero,
    byte Piso,
    string Tipo,
    decimal Precio,
    EstadoAsiento Estado,
    DateTime? VenceUtc);

public sealed record MapaSalida(SalidaResumen Salida, IReadOnlyList<AsientoMapa> Asientos);
